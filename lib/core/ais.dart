import 'dart:math';

import 'json.dart';
import 'invest.dart';
import 'statement.dart';

// Reads the two papers that say what the tax department knows: its own list, the AIS, and the salary certificate, Form 130, which was Form 16.
// Only amounts and the names of banks and companies are kept, never a PAN.

RegExp _p(String s) => RegExp(s, caseSensitive: false);

/// What the AIS says about one year, in rupees.
class AisList {
  AisList({required this.year, this.day = '', this.salary = 0, this.tds = 0, this.sold = 0, this.advance = 0, this.interest = const {}, this.dividends = const {}});

  /// As it was kept. Null when it cannot be read.
  static AisList? from(dynamic x) {
    if (x is! Map) return null;
    final m = x.cast<String, dynamic>();
    Map<String, double> names(String k) => {for (final e in (map(m, k) ?? const {}).entries) if (e.value is num) e.key: (e.value as num).toDouble()};
    return AisList(year: str(m, 'year'), day: str(m, 'day'), salary: real(m, 'salary'), tds: real(m, 'tds'), sold: real(m, 'sold'), advance: real(m, 'advance'), interest: names('interest'), dividends: names('dividends'));
  }

  final String year, day;

  /// Salary before anything comes off, and the tax taken from it.
  final double salary, tds;

  /// Shares and funds sold, by their sale price. Not a gain.
  final double sold;

  /// Advance tax you paid.
  final double advance;
  final Map<String, double> interest, dividends;
  bool get isEmpty => salary + tds + sold + advance == 0 && interest.isEmpty && dividends.isEmpty;
  Json toJson() => {'year': year, 'day': day, 'salary': salary, 'tds': tds, 'sold': sold, 'advance': advance, 'interest': interest, 'dividends': dividends}..removeWhere((_, v) => v == 0 || v is Map && v.isEmpty);
}

enum _Of { salary, interest, dividends, sold, other }

final _row = _p(r'\b(SFT|TDS|TCS|OTH|EXC|PMT)-([A-Z0-9.]{2,10})(?:\s?\((\w+)\))?');
final _total = _p(r'^(?:grand )?total\b');

/// The list as a PDF from the tax website. Null when it is something else.
AisList? readAis(List<TextLine> lines, String today) {
  final head = lines.take(40).map((l) => l.text).join('\n');
  if (!_p('annual information statement').hasMatch(head)) return null;
  final text = lines.map((l) => l.text).join('\n'), y = _p(r'(?:financial|tax) year\W{0,4}(20\d\d)\s?-\s?(?:20)?(\d\d)').firstMatch(text);
  final found = <(_Of, bool), Map<String, double>>{};
  var tds = 0.0, advance = 0.0, sold = 0.0, now = _Of.other, taxes = false;
  for (final (i, l) in lines.indexed) {
    if (_p(r'information regarding payment of taxes|^part b\d?.*payment of taxes').hasMatch(l.text)) taxes = true;
    final m = _row.firstMatch(l.text);
    if (m == null) {
      // Below each salary stand its months: the day, what was paid, the tax taken, and the tax handed in.
      if (now == _Of.salary && _p(r'\d{1,2}[/-]\d{1,2}[/-]20\d\d|\d{1,2}-[a-z]{3}-20\d\d').hasMatch(l.text) && !_p('inactive').hasMatch(l.text)) {
        final n = [for (final p in phrasesOf(l)) ?numberIn(p.text)];
        // The number in front of each line is not an amount.
        final a = n.length > 3 ? n.sublist(n.length - 3) : n;
        if (a.length == 3) tds += a[1];
      }
      if (taxes && _p(r'advance tax').hasMatch(l.text)) advance += _paid(l);
      continue;
    }
    taxes = false;
    final code = m[2]!.toUpperCase(), what = l.text.toLowerCase(), sft = m[1]!.toUpperCase() != 'TDS';
    now = _p(r'^(192|392|ann)').hasMatch(code) || what.contains('salary')
        ? _Of.salary
        : _p(r'dividend').hasMatch(what) || const {'015', '194', '194K'}.contains(code)
        ? _Of.dividends
        : _p(r'interest').hasMatch(what) && !_p(r'refund').hasMatch(what) || const {'016', '194A', '193'}.contains(code)
        ? _Of.interest
        : _p(r'\bsale of (securit|unit|share|mutual)|redemption').hasMatch(what)
        ? _Of.sold
        : _Of.other;
    if (now == _Of.other) continue;
    // The amount is the last cell. A long name can push it a line down.
    double? v;
    for (var k = i; k < lines.length && k < i + 3 && v == null; k++) {
      if (k > i && _row.hasMatch(lines[k].text)) break;
      final cells = phrasesOf(lines[k]);
      if (k > i || cells.length > 2) v = numberIn(cells.lastOrNull?.text ?? '');
    }
    if (v == null || v <= 0) continue;
    if (now == _Of.sold) {
      sold += v;
      continue;
    }
    final by = found[(now, sft)] ??= {}, who = _who(l, now, what);
    by[who] = (by[who] ?? 0) + v;
  }
  // The same income stands under both codes when tax was taken from it.
  Map<String, double> both(_Of o) {
    final reported = found[(o, true)] ?? const <String, double>{}, taxed = found[(o, false)] ?? const <String, double>{};
    String bank(String s) => s.replaceFirst(_p(' (savings|deposit|deposits)\$'), '');
    return {...reported, for (final e in taxed.entries) if (!reported.keys.any((k) => k == e.key || o == _Of.interest && bank(k) == bank(e.key))) e.key: e.value};
  }

  // Salary stands once by month and once by year, with the same amount.
  final pay = [for (final x in [found[(_Of.salary, false)], found[(_Of.salary, true)]]) ...?x?.entries], most = <String, double>{};
  for (final e in pay) {
    most[e.key] = max(most[e.key] ?? 0, e.value);
  }
  return AisList(
    year: y == null ? yearOf(today) : '${y[1]}-${y[2]}',
    day: today,
    salary: most.values.fold(0, (a, b) => a + b),
    tds: tds,
    sold: sold,
    advance: advance,
    interest: both(_Of.interest),
    dividends: both(_Of.dividends),
  );
}

/// The whole amount of one tax payment. Its line has the parts, the total and then the number of the bank.
double _paid(TextLine l) {
  final cells = [for (final p in phrasesOf(l)) p.text.trim()], n = <double>[];
  for (final c in cells.skip(cells.indexWhere((c) => _p('advance').hasMatch(c)) + 1)) {
    if (_p(r'^\d{7}$').hasMatch(c) || _p(r'\d[/-]\w+[/-]\d').hasMatch(c)) break;
    final v = numberIn(c);
    if (v != null) n.add(v);
  }
  return n.isEmpty ? 0 : n.reduce(max);
}

/// The bank or company of a line, without the number of it.
String _who(TextLine l, _Of o, String what) {
  final cells = phrasesOf(l), named = cells.where((c) => _p(r'\([A-Z]{3,5}[A-Z0-9]{4,6}[A-Z]?\)|\([A-Z0-9]{10}\)').hasMatch(c.text)).lastOrNull?.text ?? (cells.length > 2 ? cells[cells.length - (cells.length > 4 ? 3 : 2)].text : '');
  var s = named.replaceAll(_p(r'\([^)]*\)?'), '').replaceAll(_p(r'\b(limited|ltd\.?|private|pvt\.?)(?=\W|$)'), '').replaceAll(_p(r'\b[A-Z]{5}\d{4}[A-Z]\b'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s == s.toUpperCase()) s = s.split(' ').map((w) => w.length < 2 || _short.contains(w) ? w : const {'OF', 'AND'}.contains(w) ? w.toLowerCase() : w[0] + w.substring(1).toLowerCase()).join(' ');
  if (s.isEmpty || numberIn(s) != null) s = 'Not named';
  if (o != _Of.interest) return s;
  return _p(r'term dep|fixed dep|time dep|\bdeposit').hasMatch(what) ? '$s deposit' : _p(r'saving').hasMatch(what) ? '$s savings' : s;
}

const _short = {'HDFC', 'ICICI', 'IDFC', 'IDBI', 'SBI', 'UCO', 'RBL', 'DCB', 'AU', 'ITC', 'TCS', 'NTPC', 'ONGC', 'CSB', 'DBS', 'HSBC', 'LIC'};

/// What a salary certificate says for its year, in rupees. An amount that was not found is 0.
typedef Certificate = ({String year, double gross, double tds});

/// Form 130, or Form 16 before April 2026. Null when it is something else.
Certificate? readCertificate(List<TextLine> lines) {
  final text = lines.map((l) => l.text).join('\n');
  if (!_p(r'form (?:no\.? ?)?(?:16|130)\b').hasMatch(text) || !_p(r'salar').hasMatch(text)) return null;
  final t = _p(r'(?:tax|financial) year\W{0,4}(20\d\d)\s?-\s?(?:20)?(\d\d)').firstMatch(text), a = _p(r'assessment year\W{0,4}(20\d\d)\s?-\s?(?:20)?(\d\d)').firstMatch(text);
  final start = t != null ? int.parse(t[1]!) : a != null ? int.parse(a[1]!) - 1 : 0;
  double after(RegExp what) {
    for (final (i, l) in lines.indexed) {
      if (!what.hasMatch(l.text)) continue;
      for (var k = i; k < lines.length && k < i + 2; k++) {
        final n = [for (final p in phrasesOf(lines[k])) ?numberIn(p.text)].where((v) => v >= 100).toList();
        if (n.isNotEmpty) return n.last;
      }
    }
    return 0;
  }

  // Part A ends with the sums: paid, tax taken, tax handed in.
  var gross = 0.0, tds = 0.0;
  for (final l in lines) {
    if (!_total.hasMatch(l.text.trim())) continue;
    final n = [for (final p in phrasesOf(l)) ?numberIn(p.text)];
    if (n.length >= 3 && n[n.length - 1] <= n[n.length - 3] && n[n.length - 2] <= n[n.length - 3]) {
      (gross, tds) = (n[n.length - 3], n[n.length - 2]);
      break;
    }
  }
  final b = after(_p(r'total amount of salary received from (?:current|other)|salary as per provisions contained in section 1[57]'));
  if (b > 0) gross = b;
  if (tds == 0) tds = after(_p(r'(?:total )?(?:amount of )?tax deducted at source|net tax payable'));
  return (year: start == 0 ? '' : '$start-${two((start + 1) % 100)}', gross: gross, tds: tds);
}
