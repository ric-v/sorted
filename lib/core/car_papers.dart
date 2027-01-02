import 'papers.dart';
import 'renewals.dart';

// Reads the meter, a service bill and the registration (RC) from the lines of a photo. It only suggests: you see everything before it is saved.

RegExp _p(String s) => RegExp(s, caseSensitive: false);
final _number = RegExp(r'(?<![\d.,:/-])(\d{1,3}(?:,\d{2,3})+|\d{3,7})(?:\.\d)?(?![\d:/-]|[.,]\d)');

double _of(String s) => double.parse(s.replaceAll(',', ''));

/// The kilometres on a photo of the meter. With [near], what it should say by now, the number closest to it that is possible. Null when there is none.
double? readMeter(List<String> lines, {double near = 0, double least = 0}) {
  final named = <double>[], all = <double>[];
  for (final (i, l) in lines.indexed) {
    // A reader can see gaps between the figures of a meter.
    final t = l.replaceAllMapped(RegExp(r'\b\d(?: \d){3,6}\b'), (m) => m[0]!.replaceAll(' ', ''));
    for (final m in _number.allMatches(t)) {
      final v = _of(m[1]!), around = '${i > 0 && !RegExp(r'\d').hasMatch(lines[i - 1]) ? lines[i - 1] : ''} $t';
      if (v < least || v < 10) continue;
      all.add(v);
      // "trip" and the range left are other numbers on the same display.
      if (_p(r'odo|total|\bkms?\b').hasMatch(around) && !_p(r'trip|range|km/[hl]|rpm').hasMatch(t)) named.add(v);
    }
  }
  final l = named.isNotEmpty ? named : all;
  if (l.isEmpty) return null;
  if (near <= 0) return l.reduce((a, b) => a > b ? a : b);
  final best = l.reduce((a, b) => (a - near).abs() <= (b - near).abs() ? a : b);
  return (best - near).abs() > near * .5 + 5000 ? null : best;
}

/// What a service bill says. Anything can be missing.
typedef ServiceBill = ({String day, double km, int paise, String what});

const _work = {
  'Oil': r'engine oil|oil change|\boil\b', 'oil filter': r'oil filter', 'air filter': r'air (?:filter|cleaner)', 'AC filter': r'(?:ac|cabin|pollen) filter', 'brakes': r'brake', 'tyres': r'tyre|tire\b', 'wheel alignment': r'alignment|balancing',
  'battery': r'battery', 'spark plugs': r'spark plug', 'coolant': r'coolant', 'chain': r'\bchain\b', 'clutch': r'clutch', 'wipers': r'wiper', 'wash': r'\bwash',
};

/// The parts that [text] speaks of: "Oil, oil filter, air filter".
String workIn(String text) => [for (final e in _work.entries) if (_p(e.value).hasMatch(e.key == 'Oil' ? text.replaceAll(_p('oil filter'), '') : text)) e.key].take(5).join(', ');

ServiceBill readService(List<String> lines, String today) {
  final f = readPaper(lines, today), text = lines.join('\n');
  double km = 0;
  final named = _p(r'(?:odo(?:meter)?|mileage|kms?\.?|kilomet\w+|k\.m\.?)(?: ?(?:reading|run|in|covered))?\W{0,6}(\d{1,3}(?:,\d{2,3})+|\d{3,7})\b'), after = _p(r'\b(\d{1,3}(?:,\d{2,3})+|\d{3,7}) ?kms?\b');
  for (final l in lines) {
    // "Next service at 30,200 km" is not what it says now.
    if (_p(r'next|due').hasMatch(l)) continue;
    final m = named.firstMatch(l) ?? after.firstMatch(l);
    if (m != null && _of(m[1]!) > km) km = _of(m[1]!);
  }
  var day = '';
  for (final l in lines) {
    if (_p(r'next|due|valid|expir|sale|regi?s?t?n?\b').hasMatch(l)) continue;
    final d = dayOn(l, today);
    if (d.isNotEmpty && d.compareTo(today) <= 0 && d.compareTo(day) > 0) day = d;
  }
  return (day: day, km: km, paise: f.paise, what: workIn(text));
}

/// What the registration says. Anything can be missing.
typedef Registration = ({String since, String until, String fuel, String type, String name, String number});

const _makes = ['Maruti', 'Suzuki', 'Hyundai', 'Honda', 'Tata', 'Mahindra', 'Toyota', 'Kia', 'Renault', 'Nissan', 'Volkswagen', 'Skoda', 'MG', 'Ford', 'Jeep', 'Citroen', 'BYD', 'BMW', 'Audi', 'Mercedes', 'Volvo', 'Hero', 'Bajaj', 'TVS', 'Yamaha', 'Royal Enfield', 'KTM', 'Ather', 'Ola', 'Vida', 'Jawa'];

Registration readRc(List<String> lines, String today) {
  final f = readPaper(lines, today), text = lines.join('\n');
  var since = '', until = '';
  for (final (i, l) in lines.indexed) {
    final near = '$l ${i + 1 < lines.length && !RegExp('[A-Za-z]{4}').hasMatch(lines[i + 1]) ? lines[i + 1] : ''}';
    final reg = _p(r'(?:date of (?:reg(?:n|istration)|first registration)|reg(?:n|istration)?\.? ?date|regn?\.? ?dt)').firstMatch(near), val = _p(r'(?:valid(?:ity)?|fit(?:ness)?|upto|up to|till)').firstMatch(near);
    if (reg != null && since.isEmpty) {
      final d = dayOn(near.substring(reg.end), today);
      if (d.compareTo(today) <= 0) since = d;
    }
    if (val != null && (reg == null || val.start > reg.end)) {
      final d = dayOn(near.substring(val.end), today);
      if (d.compareTo(until) > 0) until = d;
    }
  }
  if (until.isEmpty && f.kind.id == 'rc') until = f.due;
  final fuel = _p(r'electric|battery|\bbov\b|pure ev').hasMatch(text) ? 'Electric' : _p(r'\bcng\b').hasMatch(text) ? 'CNG' : _p('diesel').hasMatch(text) ? 'Diesel' : _p('petrol').hasMatch(text) ? 'Petrol' : '';
  final type = _p(r'scooter|moped').hasMatch(text) ? 'Scooter' : _p(r'm-?cycle|motor ?cycle|two ?wheeler|\b2wn\b').hasMatch(text) ? 'Motorbike' : _p(r'motor car|\blmv\b|saloon|hatchback|sedan').hasMatch(text) ? 'Car' : '';
  final make = _makes.where((m) => RegExp('\\b${RegExp.escape(m)}\\b', caseSensitive: m.length < 4).hasMatch(text)).firstOrNull ?? '';
  return (since: since, until: isDay(until) ? until : '', fuel: fuel, type: type, name: make, number: f.kind.id == 'rc' ? f.number : '');
}
