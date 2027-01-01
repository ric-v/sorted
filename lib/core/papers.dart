import 'dart:math';

import 'json.dart';
import 'renewals.dart';

// Reads what kind of document a text is from, and its dates, price and number. It only suggests: you see everything before it is saved.

/// What was found. Anything can be missing.
class FoundPaper {
  FoundPaper(this.kind, {this.by = '', this.number = '', this.from = '', this.due = '', this.sure = true, this.why = '', this.others = const [], this.paise = 0});
  final LifeKind kind;

  /// The company behind it, and the number on it.
  final String by, number;

  /// When it was bought or starts, and when it ends.
  final String from, due;

  /// False when the end was guessed. [why] then has the words it comes from, such as "1 year".
  final bool sure;
  final String why;

  /// Other days on the page that could be the end.
  final List<String> others;
  final int paise;
  bool get isEmpty => kind.id == 'other' && due.isEmpty && from.isEmpty && paise == 0;
}

RegExp _p(String s) => RegExp(s, caseSensitive: false);

/// The words that tell each kind, the clearest first. A kind needs a score of 2.
final _signs = <(String, int, RegExp)>[
  ('aadhaar', 3, _p(r'aa?dhaa?r|unique identification authority|uidai')),
  ('pan', 3, _p(r'permanent account number card|income ?tax department')),
  ('voter', 3, _p(r'election commission|elector.?s? photo identity')),
  ('licence', 3, _p(r'driving licen[cs]e|licen[cs]e to drive|form 7\b')),
  ('passport', 3, _p(r'P<IND|passport no|पासपोर्ट')),
  ('passport', 1, _p(r'\bpassport\b')),
  ('visa', 3, _p(r'visa (?:type|no|number|category|class)|type of visa|e-?visa|number of entries')),
  ('puc', 3, _p(r'pollution under control|\bpucc?\b')),
  ('puc', 1, _p(r'emission')),
  ('rc', 3, _p(r'certificate of registration|registration certificate|regn\.? ?validity')),
  ('rent', 3, _p(r'rent(?:al)? agreement|leave (?:and|&) licen[cs]e|lease (?:deed|agreement)|tenancy agreement')),
  ('health', 3, _p(r'health insurance|mediclaim|family floater|health (?:policy|plan|companion|suraksha|optima)|health.{0,20}policy')),
  ('health', 1, _p(r'hospitali[sz]ation|sum insured')),
  ('bike', 4, _p(r'two.?wheeler')),
  ('car', 3, _p(r'private car|motor (?:insurance|policy|package)|car insurance|motor.{0,30}policy')),
  ('car', 1, _p(r'own damage|third.?party|insured.?s? declared value|\bidv\b')),
  ('life', 3, _p(r'life insurance|life assured|sum assured|term (?:insurance|plan)|\blic\b')),
  ('gym', 2, _p(r'\bgym\b|fitness (?:centre|center|club)')),
  ('net', 2, _p(r'broadband|fibernet|\bftth\b')),
  ('service', 2, _p(r'job card|(?:vehicle|car|bike).{0,12}service|next service')),
  ('water', 2, _p(r'water purifier.{0,20}(?:service|amc)|\bro service\b|filter (?:change|replacement)')),
  ('warranty', 2, _p(r'warranty|guarantee')),
  ('warranty', 2, _p(r'tax invoice|retail invoice|cash memo|bill of supply|\binvoice\b')),
];

const _names = ['HDFC ERGO', 'ICICI Lombard', 'Bajaj Allianz', 'Bajaj General', 'Tata AIG', 'Tata AIA', 'ACKO', 'Go Digit', 'Digit', 'Reliance General', 'IndusInd General', 'New India Assurance', 'National Insurance', 'Oriental Insurance', 'United India', 'SBI General', 'SBI Life', 'Kotak General', 'Zurich Kotak', 'Royal Sundaram', 'Cholamandalam MS', 'Chola MS', 'Future Generali', 'Liberty General', 'IFFCO Tokio', 'IFFCO-Tokio', 'Magma', 'Universal Sompo', 'Shriram General', 'Zuno', 'Star Health', 'Niva Bupa', 'Care Health', 'Aditya Birla Health', 'ManipalCigna', 'Galaxy Health', 'HDFC Life', 'ICICI Prudential', 'Max Life', 'Axis Max Life', 'Bajaj Life', 'PNB MetLife', 'Aditya Birla Sun Life', 'LIC', 'Croma', 'Reliance Digital', 'Vijay Sales', 'Amazon', 'Flipkart', 'Samsung', 'Whirlpool', 'Voltas', 'Urban Company', 'Kent', 'Aquaguard', 'JioFiber', 'Airtel', 'ACT Fibernet', 'BSNL', 'Hathway'];

/// The shape of each number that can be told by itself.
final _numbers = {
  'aadhaar': RegExp(r'(?<!\d[ ]?)\b(\d{4} ?\d{4} ?\d{4})\b(?![ ]?\d)'),
  'pan': RegExp(r'\b([A-Z]{5}\d{4}[A-Z])\b'),
  'licence': RegExp(r'\b([A-Z]{2}[- ]?\d{2}[ -]?(?:19|20)\d{2}[ -]?\d{7})\b'),
  'passport': RegExp(r'\b([A-Z][ ]?\d{7})\b'),
  'voter': RegExp(r'\b([A-Z]{3}\d{7})\b'),
  'rc': RegExp(r'\b([A-Z]{2}[ -]?\d{1,2}[ -]?[A-Z]{1,3}[ -]?\d{4})\b'),
  'puc': RegExp(r'\b([A-Z]{2}[ -]?\d{1,2}[ -]?[A-Z]{1,3}[ -]?\d{4})\b'),
};
final _policy = _p(r'(?:policy|certificate|agreement|invoice|bill|receipt)[ /a-z]{0,20}?(?:no|number|num|#)\.?\s*[:#.-]*\s*([A-Z0-9][A-Z0-9/-]{5,28})\b');

const _mon = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
final _dates = _p(
  r'(?<![\d/.-])(?:(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})|(\d{1,2}) ?[-/.] ?(\d{1,2}) ?[-/.] ?(\d{4}|\d{2})|(\d{1,2})(?:st|nd|rd|th)?(?: day of)?[ ,./-]{0,3}(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?[ ,./’-]{0,3}(\d{4}|\d{2})|(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.? (\d{1,2})(?:st|nd|rd|th)?,? (\d{4}))(?![\d/])',
);

/// A day in a text, with the words before it on its line, or on the line above when it starts one.
typedef _Seen = ({String day, String before, int line});

String? _day(int y, int m, int d, int thisYear) {
  // Two figures: 27 is 2027, and 85 is 1985.
  if (y < 100) y += y > (thisYear + 30) % 100 ? 1900 : 2000;
  if (m > 12 && d <= 12) (m, d) = (d, m);
  if (y < 1920 || y > thisYear + 60 || m < 1 || m > 12 || d < 1) return null;
  final s = '$y-${two(m)}-${two(d)}';
  return isDay(s) ? s : null;
}

List<_Seen> _daysIn(List<String> lines, int thisYear) {
  final out = <_Seen>[];
  for (final (i, l) in lines.indexed) {
    var from = 0;
    for (final m in _dates.allMatches(l)) {
      int n(int k) => int.parse(m[k]!);
      final d = m[1] != null
          ? _day(n(1), n(2), n(3), thisYear)
          : m[4] != null
          ? _day(n(6), n(5), n(4), thisYear)
          : m[7] != null
          ? _day(n(9), _mon.indexOf(m[8]!.toLowerCase()) + 1, n(7), thisYear)
          : _day(n(12), _mon.indexOf(m[10]!.toLowerCase()) + 1, n(11), thisYear);
      if (d == null) continue;
      final near = l.substring(from, m.start);
      out.add((day: d, before: RegExp('[A-Za-z]').hasMatch(near.replaceAll(_to, '')) ? near : from > 0 ? '\u0001$near' : i > 0 ? '${lines[i - 1]} $near' : near, line: i));
      from = m.end;
    }
  }
  return out;
}

/// The first day in a line, or empty.
String dayOn(String line, String today) => _daysIn([line], int.parse(today.substring(0, 4))).firstOrNull?.day ?? '';

/// Words between two dates that belong together.
final _to = _p(r'\b(?:to|till|until|up ?to|and)\b');
final _end = _p(r'valid(?:ity)?\b(?!.{0,12}from)|\bup ?to\b|\btill\b|\buntil\b|expir|\bto\b\W*$|\bto midnight|\bthru|through\W*$|end(?:s|ing)? ?(?:date|on)?\W*$|renew(?:al)? (?:date|due|on|by)|due (?:date|on)|next service|period to|policy to');
final _start = _p(r'\bfrom\b|start|commenc|incept|effective|issu(?:e|ed)|\bdoi\b|invoice date|bill date|order date|date of (?:purchase|invoice|registration|regn)|purchase|bought|(?<!expiry |expiration |end |due |renewal |validity )\bdated?\b\W*$|registration date|made (?:on|at)');
final _birth = _p(r'birth|\bdob\b|\bage\b|जन्म');
const _counts = {'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'ten': 10, 'eleven': 11, 'twelve': 12};
final _span = _p(r'\b(\d{1,2}|one|two|three|four|five|six|ten|eleven|twelve)(?: ?\(.{1,8}?\))?[ -]?(year|yr|month)s?\b');

/// A length of time next to words about a warranty or a term: the months, and the words themselves.
(int, String)? _length(String text, RegExp about) {
  for (final m in _span.allMatches(text)) {
    final near = text.substring(max(0, m.start - 45), min(text.length, m.end + 30));
    if (!about.hasMatch(near)) continue;
    final n = int.tryParse(m[1]!) ?? _counts[m[1]!.toLowerCase()]!;
    if (n > 0) return (m[2]!.toLowerCase() == 'month' ? n : n * 12, m[0]!);
  }
  return null;
}

final _money = RegExp(r'(?:₹|rs\.?|inr)?\s*((?:\d{1,3}(?:,\d{2,3})+|\d{2,8})(?:\.\d{1,2})?)(?![\d/%-])', caseSensitive: false);
final _sums = [_p(r'grand total|total premium|premium (?:paid|payable|amount)|amount (?:paid|payable)|net payable|total (?:amount|payable|paid)|final premium|gross premium'), _p(r'^\W*total\b|\btotal\W*(?:₹|rs|inr|\d)'), _p(r'\bfees?\b|\bpremium\b|\brent of\b')];

int _paise(List<String> lines) {
  for (final s in _sums) {
    var most = 0;
    for (final (i, l) in lines.indexed) {
      final at = s.firstMatch(l);
      if (at == null) continue;
      // The amount can stand below its name.
      var got = _money.allMatches(l, max(0, at.end - (at[0]!.contains(RegExp(r'\d$')) ? 1 : 0))).toList();
      if (got.isEmpty && i + 1 < lines.length && !RegExp('[A-Za-z]{4}').hasMatch(lines[i + 1])) got = _money.allMatches(lines[i + 1]).toList();
      for (final m in got) {
        final v = double.parse(m[1]!.replaceAll(',', ''));
        if (v >= 20 && v < 1e7) most = max(most, (v * 100).round());
      }
    }
    if (most > 0) return most;
  }
  return 0;
}

/// Passports carry their dates in the last line, where every figure is checked by another.
String? _machineEnd(String text, int thisYear) {
  final m = RegExp(r'[A-Z0-9<]{9}\d[A-Z<]{3}(\d{6})\d[MFX<](\d{6})(\d)').firstMatch(text.replaceAll(' ', ''));
  if (m == null) return null;
  final s = m[2]!;
  var sum = 0;
  for (var i = 0; i < 6; i++) {
    sum += int.parse(s[i]) * const [7, 3, 1][i % 3];
  }
  return sum % 10 != int.parse(m[3]!) ? null : _day(2000 + int.parse(s.substring(0, 2)), int.parse(s.substring(2, 4)), int.parse(s.substring(4)), thisYear);
}

/// Reads the lines of a document.
FoundPaper readPaper(List<String> lines, String today) {
  final text = lines.join('\n'), year = int.parse(today.substring(0, 4)), score = <String, int>{};
  for (final (k, n, sign) in _signs) {
    if (sign.hasMatch(text)) score[k] = (score[k] ?? 0) + n;
  }
  // The warranty words on a policy or a card are small print.
  final best = sorted(score.entries.where((e) => e.value >= 2), (a, b) => b.value - a.value).firstOrNull, kind = lifeKind(best?.key ?? 'other');
  final number = _numbers[kind.id]?.firstMatch(text)?[1] ?? (kind.isId ? null : _policy.allMatches(text).map((m) => m[1]!).where((s) => RegExp(r'\d{3}').hasMatch(s)).firstOrNull) ?? '';
  final by = _names.where((n) => RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: n.length < 6).hasMatch(text)).firstOrNull ?? '';
  final paise = kind.isId ? 0 : _paise(lines);
  if (!kind.ends) return FoundPaper(kind, number: number);

  final seen = _daysIn(lines, year).where((d) => !_birth.hasMatch(d.before)).toList(), ends = <String>[], starts = <String>[];
  for (final (i, d) in seen.indexed) {
    // "01/01/2027 to 31/12/2027": the second one ends it.
    final pair = d.before.startsWith('\u0001') && i > 0 && d.day.compareTo(seen[i - 1].day) > 0;
    final e = _end.allMatches(d.before).lastOrNull?.start ?? -1, s = _start.allMatches(d.before).lastOrNull?.start ?? -1;
    if (pair || e > s) {
      ends.add(d.day);
      if (pair) starts.add(seen[i - 1].day);
    } else if (s >= 0) {
      starts.add(d.day);
    }
  }
  final all = {for (final d in seen) d.day}.toList()..sort();
  final past = [...starts.where((d) => d.compareTo(today) <= 0)]..sort(), bought = past.lastOrNull ?? (starts.isNotEmpty ? starts.first : kind.id == 'warranty' ? all.where((d) => d.compareTo(today) <= 0).lastOrNull ?? '' : '');
  FoundPaper made(String due, bool sure, [String why = '']) => FoundPaper(
    kind,
    by: by,
    number: number,
    from: bought == due ? '' : bought,
    due: due,
    sure: sure,
    why: why,
    others: [for (final d in all) if (d != due && d.compareTo(today) > 0) d].take(4).toList(),
    paise: paise,
  );

  if (kind.id == 'passport') {
    if (_machineEnd(text, year) case final d?) return made(d, true);
  }
  // A bill says how long the warranty is, and an agreement how long it runs.
  final about = switch (kind.id) { 'warranty' => _p('warrant|guarant'), 'rent' => _p('period|term|tenure|duration|month'), _ => null }, length = about == null || bought.isEmpty ? null : _length(text.replaceAll('\n', ' '), about);
  final later = ({...ends}.toList()..sort()).where((d) => d.compareTo(today) >= 0).toList();
  if (kind.id == 'warranty' && length != null) return made(addMonths(bought, length.$1, int.parse(bought.substring(8))), false, length.$2);
  // A licence ends when its last part ends. The parts of a policy end one by one, and the first one matters.
  if (later.isNotEmpty) return made(kind.isId || kind.id == 'rc' ? later.last : later.first, later.length == 1);
  // Eleven months from 1 March end on 31 January.
  if (length != null) return made(dayOf(dayNumber(addMonths(bought, length.$1, int.parse(bought.substring(8)))) - 1), false, length.$2);
  final ahead = all.where((d) => d.compareTo(today) > 0).toList();
  if (ahead.isNotEmpty) return made(ahead.last, false);
  // It has ended already, which is worth knowing too.
  if (ends.isNotEmpty) return made((ends..sort()).last, {...ends}.length == 1);
  return made('', true);
}

/// Hides all but the last four figures or letters: •••• 4471.
String hiddenNumber(String s) {
  final t = s.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  return t.length <= 4 ? t : '•••• ${t.substring(t.length - 4)}';
}

/// Which letters of a page to cover so that only the last four of [number] show. [letters] has five numbers for each, as the reader gives them.
/// Empty when the number is not on the page.
List<(int, int, int, int)> lettersToHide(List<int> letters, String number) {
  final want = number.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), ''), at = <int>[], b = StringBuffer(), out = <(int, int, int, int)>[];
  if (want.length < 6) return out;
  for (var i = 0; i + 4 < letters.length; i += 5) {
    final c = String.fromCharCode(letters[i]).toUpperCase();
    if (!RegExp('[A-Z0-9]').hasMatch(c)) continue;
    // Letters and figures that the reader mixes up count as the same.
    b.write(_alike(c));
    at.add(i);
  }
  final text = '$b', find = want.split('').map(_alike).join();
  for (var k = text.indexOf(find); k >= 0; k = text.indexOf(find, k + 1)) {
    for (var j = k; j < k + find.length - 4; j++) {
      final i = at[j];
      out.add((letters[i + 1], letters[i + 3], letters[i + 2], letters[i + 4]));
    }
  }
  return out;
}

String _alike(String c) => switch (c) { 'O' || 'Q' || 'D' => '0', 'I' || 'L' => '1', 'S' => '5', 'B' => '8', 'Z' => '2', _ => c };
