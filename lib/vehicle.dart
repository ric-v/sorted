import 'dart:math';

import 'book.dart';
import 'core/ahead.dart' show startOf;
import 'core/car_rules.dart';
import 'core/json.dart';
import 'core/renewals.dart';
import 'words.dart';

// The sums behind the page of a car or bike: what it costs, how far a litre takes it, and when it is due for a service.
//
// A vehicle is a choice under "car:<id>". What the meter said is under "km:<payment>", and a service under "served:<id>".

const carPref = 'car:', kmPref = 'km:', servedPref = 'served:';

const vehicleTypes = ['Car', 'Motorbike', 'Scooter'], fuels = ['Petrol', 'Diesel', 'CNG', 'Electric'];

/// "27,960 km"
String kms(num v) => '${number(v.round())} km';

/// "16.0"
String one(double v) => v.toStringAsFixed(1);

/// Litres, kilograms or units: "30", "28.4".
String much(double v) => one(v).replaceFirst(RegExp(r'\.0$'), '');

/// A tank or a charge. It comes from a payment, or was typed in.
class Fill {
  Fill(this.id, this.day, this.at, this.paise, this.x, {this.e});
  final String id, day;
  final int at, paise;
  final Json x;
  final Entry? e;

  /// What the meter said, or 0.
  double get km => real(x, 'km');

  /// The price of a litre that was entered, or 0.
  double get price => real(x, 'price');
  bool get full => x['full'] != false;

  /// False for a payment that nothing was said about.
  bool get said => km > 0;
  String get place => e?.payee ?? '';

  /// Litres, where the price is known.
  double? litres(double usual) => real(x, 'litres') > 0 ? real(x, 'litres') : (price > 0 ? price : usual) > 0 && paise > 0 ? paise / 100 / (price > 0 ? price : usual) : null;
}

/// From one full tank to the next.
typedef Stretch = ({String id, String day, double km, double litres, int paise, double far});

/// A service that was done.
class Served {
  Served(this.id, this.x);
  final String id;
  final Json x;
  String get day => str(x, 'day');
  double get km => real(x, 'km');
  int get paise => (real(x, 'cost') * 100).round();
  String get what => str(x, 'what');
  String get paper => str(x, 'paper');
}

final _road = RegExp(r'fas ?tag|\btolls?\b|\bnetc\b|\bnhai\b|park(?:ing|\+| ?plus)|\bihmcl\b', caseSensitive: false), _tag = RegExp(r'fas ?tag|\btolls?\b|\bnetc\b|\bnhai\b|\bihmcl\b', caseSensitive: false);

class Vehicle {
  Vehicle(this.b, this.id, this.x, {required this.main, required this.onlyOne});
  final Book b;
  final String id;
  final Json x;

  /// Payments that name no vehicle belong to the first one.
  final bool main;

  /// No other vehicle is of the same type, so its papers can be told by their kind.
  final bool onlyOne;

  String get type => vehicleTypes.contains(x['type']) ? '${x['type']}' : 'Car';
  bool get isCar => type == 'Car';
  String get name => str(x, 'name', isCar ? 'Your car' : type == 'Scooter' ? 'Your scooter' : 'Your motorbike');
  String get fuel => str(x, 'fuel', 'Petrol');
  bool get electric => fuel == 'Electric';

  /// "litre", "kg" or "unit".
  String get unit => electric ? 'unit' : fuel == 'CNG' ? 'kg' : 'litre';

  /// The day of the first registration, or empty.
  String get since => str(x, 'since');
  int get everyKm => whole(x, 'everyKm', isCar ? 10000 : 5000);
  int get everyMonths => whole(x, 'everyMonths', isCar ? 12 : 6);
  bool takes(String what) => x['no$what'] != true;
  Json _prefs() => map(b.s, 'prefs') ?? const {};

  Iterable<(String, Json)> _under(String start) sync* {
    for (final e in _prefs().entries) {
      if (e.key.startsWith(start) && e.value is Map && (e.value as Map)['value'] is Map) yield (e.key.substring(start.length), ((e.value as Map)['value'] as Map).cast<String, dynamic>());
    }
  }

  bool _isMine(Json? note) => str(note, 'car', main ? id : '') == id;

  // ---- Fuel ----
  /// All of it, the oldest first.
  late final List<Fill> fills = () {
    final notes = {for (final (k, v) in _under(kmPref)) k: v}, out = <Fill>[], used = <String>{};
    // What was typed in before its payment came joins it.
    String? typed(Entry e) => notes.entries.where((n) => !used.contains(n.key) && isDay(str(n.value, 'day')) && (real(n.value, 'paid') * 100).round() == e.mine && daysBetween(e.day, str(n.value, 'day')).abs() <= 3).firstOrNull?.key;
    for (final e in b.all) {
      if (!e.isOk || !e.out || e.category != 'Fuel') continue;
      final k = [e.id, ?e.alert?.id].where(notes.containsKey).firstOrNull ?? typed(e) ?? e.alert?.id ?? e.id, n = notes[k];
      used.add(k);
      if (n == null ? main && takes('fuel') : _isMine(n)) out.add(Fill(k, e.day, e.at, e.mine, n ?? const {}, e: e));
    }
    for (final e in notes.entries) {
      if (!used.contains(e.key) && _isMine(e.value) && isDay(str(e.value, 'day'))) out.add(Fill(e.key, str(e.value, 'day'), startOf(str(e.value, 'day')) + 12 * 3600000, (real(e.value, 'paid') * 100).round(), e.value));
    }
    return sorted(out, (a, c) => a.day != c.day ? a.day.compareTo(c.day) : a.km > 0 && c.km > 0 ? a.km.compareTo(c.km) : a.at.compareTo(c.at));
  }();

  /// Without those that only say what the meter read.
  late final List<Fill> tanks = [for (final f in fills) if (f.paise > 0 || real(f.x, 'litres') > 0) f];

  /// The price of a litre on a day: the last one entered before it, or else the first one after it.
  double priceOn(String day) {
    var p = 0.0;
    for (final f in fills) {
      if (f.price <= 0) continue;
      if (p == 0 || f.day.compareTo(day) <= 0) p = f.price;
    }
    return p;
  }

  /// A payment without a word from you counts as a part fill: its litres go to the next full tank.
  late final List<Stretch> stretches = () {
    final out = <Stretch>[];
    double? from;
    var litres = 0.0, paid = 0, known = true;
    for (final f in tanks) {
      final l = f.litres(priceOn(f.day));
      litres += l ?? 0;
      paid += f.paise;
      known &= l != null;
      if (!f.said || !f.full) continue;
      if (from != null && known && litres > 0 && f.km > from) {
        final far = (f.km - from) / litres;
        // Anything else is a payment that is missing, or a wrong number.
        if (far > 1.5 && far < 150) out.add((id: f.id, day: f.day, km: f.km - from, litres: litres, paise: paid, far: far));
      }
      from = f.km;
      litres = 0;
      paid = 0;
      known = true;
    }
    return out;
  }();

  /// What a full tank with these numbers would come to, before it is saved.
  ({double km, double litres, double far})? tried(String id, String day, double km, double litres) {
    var sum = litres;
    for (final f in tanks.reversed) {
      if (f.id == id || f.day.compareTo(day) > 0 || f.day == day && f.km > km) continue;
      if (f.said && f.full) return km <= f.km || sum <= 0 ? null : (km: km - f.km, litres: sum, far: (km - f.km) / sum);
      final l = f.litres(priceOn(f.day));
      if (l == null) return null;
      sum += l;
    }
    return null;
  }

  /// Kilometres a litre over the last 12 months, or null.
  late final double? far = () {
    final l = [for (final s in stretches) if (s.day.compareTo(yearAgo) >= 0) s], litres = l.fold(0.0, (t, s) => t + s.litres);
    return litres <= 0 ? null : l.fold(0.0, (t, s) => t + s.km) / litres;
  }();

  /// True when the last three tanks are 15% below the usual and the one before was not. Then there is something to say, once.
  bool get drops => _low(stretches.length) && !_low(stretches.length - 1);

  /// Three in a row that stay low.
  bool get isLow => _low(stretches.length);
  bool _low(int n) {
    if (n < 6) return false;
    final before = [for (final s in stretches.take(n - 3)) s.far]..sort(), usual = before[before.length ~/ 2];
    return stretches.take(n).skip(n - 3).every((s) => s.far < usual * .85);
  }

  /// The newest payments for fuel without a number from the meter.
  List<Fill> get open => [for (final f in fills.reversed) if (!f.said && f.x['skip'] != true && f.e != null && daysBetween(b.today, f.day) <= 14) f];

  // ---- Kilometres ----
  late final List<Served> served = sorted([for (final (k, v) in _under(servedPref)) if (_isMine(v) && isDay(str(v, 'day'))) Served(k, v)], (a, c) => c.day.compareTo(a.day));

  /// What the meter said, and when. It never runs backwards.
  late final List<({String day, double km})> marks = () {
    final all = sorted([
      if (isDay(since)) (day: since, km: 0.0),
      for (final f in fills) if (f.said) (day: f.day, km: f.km),
      for (final s in served) if (s.km > 0) (day: s.day, km: s.km),
      if (real(x, 'km') > 0 && isDay(str(x, 'kmOn'))) (day: str(x, 'kmOn'), km: real(x, 'km')),
    ], (a, c) => a.day != c.day ? a.day.compareTo(c.day) : a.km.compareTo(c.km)), out = <({String day, double km})>[];
    for (final m in all) {
      if (out.isEmpty || m.km >= out.last.km) out.add(m);
    }
    return out;
  }();

  /// The last number that was read, or null.
  ({String day, double km})? get meter => marks.isEmpty || marks.last.km <= 0 ? null : marks.last;

  /// Kilometres a day, going by the last 12 months, or null.
  late final double? daily = () {
    final m = meter;
    if (m == null) return null;
    // The oldest reading of this year, or an older one when that is too near.
    final old = marks.where((x) => x.day.compareTo(yearAgo) >= 0 && daysBetween(m.day, x.day) >= 90).firstOrNull ?? marks.lastWhere((x) => x.day.compareTo(yearAgo) <= 0, orElse: () => marks.first), n = daysBetween(m.day, old.day);
    return n < 21 || m.km <= old.km ? null : (m.km - old.km) / n;
  }();

  /// What the meter says by now.
  double? get kmNow => meter == null ? null : meter!.km + (daily ?? 0) * max(0, daysBetween(b.today, meter!.day));

  /// Why [km] cannot be right on [day], or empty.
  String wrongKm(double km, String day, {String but = ''}) {
    final others = [for (final f in fills) if (f.said && f.id != but) (day: f.day, km: f.km), for (final s in served) if (s.km > 0 && s.id != but) (day: s.day, km: s.km)];
    final low = others.where((m) => m.day.compareTo(day) < 0).fold<({String day, double km})?>(null, (a, m) => a == null || m.km > a.km ? m : a), high = others.where((m) => m.day.compareTo(day) > 0).fold<({String day, double km})?>(null, (a, m) => a == null || m.km < a.km ? m : a);
    if (km <= 0 || km > 2000000) return 'Enter the kilometres on the meter.';
    if (low != null && km < low.km) return 'The meter said ${kms(low.km)} on ${dayMonth(low.day)}. It cannot be less now.';
    if (high != null && km > high.km) return 'The meter said ${kms(high.km)} on ${dayMonth(high.day)}. It cannot have been more before.';
    if (low != null && km - low.km > 3000.0 * max(1, daysBetween(day, low.day))) return 'That is ${kms(km - low.km)} since ${dayMonth(low.day)}. Check the number.';
    return '';
  }

  // ---- What it costs ----
  String get yearAgo => addDays(b.today, -364);

  /// The first day of what is counted: a year ago, or when your payments start, or when you got it.
  late final String from = [yearAgo, for (final e in b.all.reversed.take(1)) e.day, if (isDay(since)) since].reduce((a, c) => a.compareTo(c) > 0 ? a : c);

  /// True when that is the whole year.
  bool get wholeYear => daysBetween(b.today, from) >= 330;
  int get days => daysBetween(b.today, from) + 1;
  bool _in(String day) => day.compareTo(from) >= 0 && day.compareTo(b.today) <= 0;

  late final List<Entry> _other = !main || !takes('rest') ? const [] : [for (final e in b.all) if (e.isOk && e.out && _in(e.day) && (e.category == 'Car' || e.category != 'Fuel' && e.group == Group.spending && _tag.hasMatch('${e.payee} ${e.note}'))) e];
  late final List<Fill> fuelled = [for (final f in fills) if (f.paise > 0 && _in(f.day)) f];
  late final List<Entry> road = [for (final e in _other) if (_road.hasMatch('${e.payee} ${e.note} ${e.tags}')) e], repairs = [for (final e in _other) if (!road.contains(e) && !_insured(e)) e];
  bool _insured(Entry e) => _covers.any((r) => r.cost == e.paise);

  /// Payments that may have been for a service, while none is known. The newest first.
  List<Entry> get maybeServed => served.isNotEmpty ? const [] : [for (final e in repairs) if (e.paise >= 150000) e].take(3).toList();

  /// Services without a payment that is counted already.
  late final List<Served> paidApart = [for (final s in served) if (s.paise > 0 && _in(s.day) && !repairs.any((e) => e.paise == s.paise && daysBetween(e.day, s.day).abs() <= 7)) s];
  int get fuelCost => fuelled.fold(0, (t, f) => t + f.paise);
  int get roadCost => total(road);
  int get tagCost => total(road.where((e) => _tag.hasMatch('${e.payee} ${e.note}')));
  int get serviceCost => total(repairs) + paidApart.fold(0, (t, s) => t + s.paise);

  late final List<Renewal> _covers = [?insurance, ?puc];

  /// Insurance and PUC whose present term began in this time, with that day.
  late final List<(Renewal, String)> covers = [
    for (final r in _covers)
      if (r.cost > 0)
        if (_began(r) case final d when _in(d)) (r, d),
  ];
  static String _began(Renewal r) => isDay(str(r.x, 'from')) && daysBetween(r.due, str(r.x, 'from')) < r.months * 31 + 31 ? str(r.x, 'from') : addMonths(r.due, -max(1, r.months), dayIn(r.due));
  int get coverCost => covers.fold(0, (t, c) => t + c.$1.cost);
  late final int cost = fuelCost + roadCost + serviceCost + coverCost;

  /// What it loses in value in a year, in paise, or null when its value is not known.
  late final int? loss = () {
    final l = b.worth.own.where((o) => o.kind.id == 'vehicle').toList();
    if (l.length != 1 || !onlyOne || !main) return null;
    final rate = real(l.single.x, 'rate');
    return (l.single.paise * (rate < 0 ? min(.5, -rate / 100) : .12)).round();
  }();
  bool get countsLoss => yes(x, 'loss') && loss != null;

  /// Paise for a kilometre, or null. With [lost], what it loses in value counts too.
  double? perKm({bool lost = false}) => daily == null || cost <= 0 ? null : (cost + (lost ? (loss ?? 0) * days / 365 : 0)) / (daily! * days);

  // ---- Service ----
  Served? get last => served.firstOrNull;

  /// The last service, or the day it was new.
  ({String day, double km})? get _base => last != null ? (day: last!.day, km: last!.km) : isDay(since) && daysBetween(b.today, since) < everyMonths * 31 ? (day: since, km: 0) : null;
  double? get nextKm => _base == null || _base!.km <= 0 && last != null ? null : _base!.km + everyKm;
  double? get kmLeft => nextKm == null || meter == null ? null : nextKm! - kmNow!;
  String get byDate => _base == null ? '' : addMonths(_base!.day, everyMonths, dayIn(_base!.day));

  /// The day on which the kilometres are reached, or empty.
  String get byKm => kmLeft == null || (daily ?? 0) <= 0 ? '' : addDays(b.today, min(5000, max(0, (kmLeft! / daily!).floor())));

  /// Whichever comes first, or empty when no service is known.
  String get nextService => byDate.isEmpty ? '' : byKm.isNotEmpty && byKm.compareTo(byDate) < 0 ? byKm : byDate;
  /// Past its day, or past its kilometres.
  bool get late => nextService.isNotEmpty && (nextService.compareTo(b.today) < 0 || (kmLeft ?? 0) < 0);
  bool get kmFirst => nextService.isNotEmpty && nextService != byDate;
  String get serviceId => 'service-$id';

  /// The reminder for it, as it should be now. Null when it stands already, or when there is nothing to say.
  Json? get reminder {
    final due = nextService, r = b.renewal(serviceId);
    // A day that moves by less than a week is no news.
    if (due.isEmpty || r == null && yes(x, 'reminds') || r != null && daysBetween(r.due, due).abs() < 7 && r.name == serviceName) return null;
    return {...?r?.x, 'kind': 'service', 'name': serviceName, 'due': due, 'car': id, 'months': everyMonths};
  }

  String get serviceName => str(x, 'name').isEmpty ? '$type service' : '$name service';

  // ---- Papers ----
  /// The renewal of a kind that belongs to this vehicle.
  Renewal? _renewal(String kind) {
    final l = [for (final r in b.renewals) if (r.kind.id == kind) r];
    return l.where((r) => str(r.x, 'car') == id).firstOrNull ?? (main || onlyOne && kind == cover ? l.where((r) => str(r.x, 'car').isEmpty).firstOrNull : null);
  }

  String get cover => isCar ? 'car' : 'bike';
  late final Renewal? insurance = takes('insurance') ? _renewal(cover) : null, puc = electric ? null : _renewal('puc'), rc = _renewal('rc'), licence = b.renewals.where((r) => r.kind.id == 'licence').firstOrNull;
  late final String rcEnds = rc?.due ?? registeredUntil(since);

  /// The document of a kind: that of its renewal, or the newest one.
  Paper? paper(String kind, [Renewal? r]) => b.paper(r?.paper ?? '') ?? (main || kind == 'licence' ? b.papers.where((p) => p.kind.id == kind).firstOrNull : null);

  // ---- The loan ----
  LoanNow? get loan => str(x, 'loan').isEmpty ? null : b.loans.where((l) => Book.loanId(l.loan) == x['loan']).firstOrNull;
  bool get hasLoan => str(x, 'loan').isNotEmpty;
  bool get loanPaid => yes(x, 'loanPaid') || hasLoan && (loan != null ? loan!.balance < 1 : b.section('loans').any((l) => Book.loanId(l) == x['loan'] && real(l, 'balance') <= 0));
  Json get steps => map(x, 'steps') ?? const {};
  static const loanSteps = ['letter', 'noc', 'rc', 'insurer'];
  int get stepsDone => 1 + loanSteps.where((s) => yes(steps, s)).length;

  /// True while something is left to do after the last payment.
  bool get freeing => loanPaid && stepsDone <= loanSteps.length;

  String get searchText => '$name $type $fuel vehicle car bike mileage service km'.toLowerCase();
}

/// Your vehicles, in the order they were added.
List<Vehicle> vehiclesIn(Book b) {
  final l = sorted([
    for (final e in (map(b.s, 'prefs') ?? const <String, dynamic>{}).entries)
      if (e.key.startsWith(carPref) && e.value is Map && (e.value as Map)['value'] is Map) (e.key.substring(carPref.length), ((e.value as Map)['value'] as Map).cast<String, dynamic>()),
  ], (a, c) => whole(a.$2, 'at') != whole(c.$2, 'at') ? whole(a.$2, 'at') - whole(c.$2, 'at') : a.$1.compareTo(c.$1));
  bool car((String, Json) v) => str(v.$2, 'type', 'Car') == 'Car';
  return [for (final (i, v) in l.indexed) Vehicle(b, v.$1, v.$2, main: i == 0, onlyOne: l.where((o) => car(o) == car(v)).length == 1)];
}

extension Vehicles on Book {
  static final _known = Expando<List<Vehicle>>();
  List<Vehicle> get vehicles => _known[this] ??= vehiclesIn(this);
}

/// The choices to save so that the next service of every vehicle has its reminder, as your kilometres stand now.
Map<String, Json> serviceReminders(Book b) => {
  for (final v in b.vehicles)
    if (v.reminder case final r?) ...{'$renewPref${v.serviceId}': r, if (!yes(v.x, 'reminds')) '$carPref${v.id}': {...v.x, 'reminds': true}},
};

/// What the morning note says about a vehicle. Each is told once, by its key.
List<(String key, String text)> vehicleNews(Book b) => [
  for (final v in b.vehicles)
    if (v.drops) ('far:${v.id}:${v.stretches.last.id}', 'Three tanks in a row took you less far. Check the tyre pressure first'),
];

/// Reads the number in an answer such as "27960", "27,960 km" or "२७९६०".
double? kmOf(String s) {
  final t = s.replaceAllMapped(RegExp('[०-९]'), (m) => '${m[0]!.codeUnitAt(0) - 0x966}'), m = RegExp(r'\d[\d, ]*(?:\.\d)?').firstMatch(t);
  return m == null ? null : double.tryParse(m[0]!.replaceAll(RegExp('[, ]'), ''));
}
