import 'json.dart';
import 'ledger.dart';

// Things with an end date: insurance, certificates, agreements, warranties and IDs. Each is kept as a choice under "renew:<id>", so that it is in the data file like everything else you type in.

/// The parts of the app that can be switched on and off.
enum Part { money, renewals, documents, vehicle }

/// What was switched off. Nothing in it is deleted.
Set<Part> partsOff(dynamic pref) => {if (pref is Map) for (final x in pref['off'] is List ? pref['off'] as List : const []) ?Part.values.asNameMap()['$x']};

const lifeGroups = ['Vehicle', 'Home', 'Health', 'IDs', 'Tax', 'Other'];

/// One kind of thing with an end date, or of document. [months] is how long it usually runs.
class LifeKind {
  const LifeKind(this.id, this.name, this.group, {this.months = 12, this.ends = true, this.paper = ''});
  final String id, name, group;
  final int months;

  /// False for documents that never end, such as a PAN card.
  final bool ends;

  /// What its document is called, where that is something else.
  final String paper;
  String get paperName => paper.isEmpty ? name : paper;

  /// An ID stays locked.
  bool get isId => group == 'IDs';
}

const lifeKinds = [
  LifeKind('car', 'Car insurance', 'Vehicle'),
  LifeKind('bike', 'Two-wheeler insurance', 'Vehicle'),
  LifeKind('puc', 'PUC certificate', 'Vehicle'),
  LifeKind('service', 'Vehicle service', 'Vehicle', months: 6, paper: 'Service bill'),
  LifeKind('rc', 'Vehicle registration (RC)', 'Vehicle', months: 60),
  LifeKind('health', 'Health insurance', 'Health'),
  LifeKind('life', 'Life insurance', 'Health'),
  LifeKind('gym', 'Gym', 'Health', paper: 'Gym receipt'),
  LifeKind('rent', 'Rent agreement', 'Home', months: 11),
  LifeKind('warranty', 'Warranty', 'Home', paper: 'Bill'),
  LifeKind('net', 'Broadband plan', 'Home', paper: 'Broadband bill'),
  LifeKind('water', 'Water filter service', 'Home', months: 6, paper: 'Service bill'),
  LifeKind('plan', 'Yearly subscription', 'Home', paper: 'Receipt'),
  LifeKind('licence', 'Driving licence', 'IDs', months: 120),
  LifeKind('passport', 'Passport', 'IDs', months: 120),
  LifeKind('visa', 'Visa', 'IDs'),
  LifeKind('aadhaar', 'Aadhaar card', 'IDs', ends: false),
  LifeKind('pan', 'PAN card', 'IDs', ends: false),
  LifeKind('voter', 'Voter ID', 'IDs', ends: false),
  LifeKind('form130', 'Salary certificate (Form 130)', 'Tax', ends: false),
  LifeKind('tax', 'Tax paper', 'Tax', ends: false),
  LifeKind('other', 'Something else', 'Other', paper: 'Document'),
];
LifeKind lifeKind(String id) => lifeKinds.where((k) => k.id == id).firstOrNull ?? lifeKinds.last;

/// Days before the end on which the app can remind you, and those it starts with.
const remindDays = [60, 30, 7, 1], usualReminders = [30, 7];

const renewPref = 'renew:';

class Renewal {
  Renewal(this.id, this.x, String today) : days = daysBetween(str(x, 'due'), today);
  final String id;
  final Json x;

  /// Days until it ends. Below zero when it has ended.
  final int days;
  LifeKind get kind => lifeKind(str(x, 'kind'));
  String get name => str(x, 'name', kind.name);
  String get due => str(x, 'due');

  /// What it cost the last time, in paise.
  int get cost => roundUp(real(x, 'cost') * 100);
  int get months => whole(x, 'months', kind.months);

  /// Its document on this device, if there is one.
  String get paper => str(x, 'paper');
  List<int> get remind => [for (final d in list(x, 'remind') ?? usualReminders) if (d is int) d];

  /// Payable once more within the next 12 months.
  bool get thisYear => cost > 0 && days <= 365;
  String get searchText => '$name ${kind.name} ${kind.group} renewal ends'.toLowerCase();
}

/// All of them, the next to end first. Entries without a date that can be read are left out.
List<Renewal> renewalsIn(Json? prefs, String today) => sorted([
  for (final e in (prefs ?? const {}).entries)
    if (e.key.startsWith(renewPref) && e.value is Map && (e.value as Map)['value'] is Map)
      if (_dated((e.value as Map)['value'] as Map)) Renewal(e.key.substring(renewPref.length), ((e.value as Map)['value'] as Map).cast<String, dynamic>(), today),
], (a, b) => a.due != b.due ? a.due.compareTo(b.due) : a.name.compareTo(b.name));

bool _dated(Map x) => isDay('${x['due']}');

/// A day such as 2027-02-28 that is in the calendar.
bool isDay(String s) => RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(s) && dayOf(dayNumber(s)) == s;

/// The end after renewing for [months]. It follows the old end, or today when that is long gone.
String nextEnd(String due, int months, String today) {
  final from = daysBetween(today, due) > 60 ? today : due;
  return addMonths(from, months, int.parse(from.substring(8)));
}

/// What the renewals of the next 12 months will cost at the last prices, in paise. One that comes several times a year counts each time.
int yearCost(List<Renewal> all) {
  var sum = 0;
  for (final r in all.where((r) => r.thisYear)) {
    final step = r.months < 1 ? 12 : r.months;
    sum += r.cost * (1 + (365 - (r.days < 0 ? 0 : r.days)) ~/ (step * 30.5).ceil());
  }
  return sum;
}

/// "12 days", "5 months", "4 years".
String timeLeft(int n) => switch (n) {
  < 0 => 'Ended',
  0 => 'Today',
  1 => 'Tomorrow',
  < 60 => '$n days',
  < 700 => '${(n / 30.4).round()} months',
  _ => '${n ~/ 365.25} years',
};

/// What the morning note says about things that end, and remembers what it said. A reminder that the phone slept through is told up to three days later.
List<String> renewalNews(Ledger l, String today) => [
  for (final r in renewalsIn(l.box('prefs'), today))
    if (_told(l, r)) '${r.name} ends ${r.days == 0 ? 'today' : r.days == 1 ? 'tomorrow' : 'in ${r.days} days'}',
];

bool _told(Ledger l, Renewal r) {
  if (r.days < 0) return false;
  final at = [for (final d in {...r.remind, 0}) if (d >= r.days && d - r.days <= 3) d]..sort();
  if (at.isEmpty) return false;
  final k = '$renewPref${r.id}', v = '${r.due} ${at.first}';
  if (l.box('nudged')[k] == v) return false;
  l.box('nudged')[k] = v;
  return true;
}
