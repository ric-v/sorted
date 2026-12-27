import 'dart:math';

import 'invest.dart';
import 'statement.dart';

// Reads the papers of savings that no broker keeps, and of the tax office: the EPF passbook, the NPS statement and the annual information statement (AIS). All are PDFs.

RegExp _p(String s) => RegExp(s, caseSensitive: false);
final _number = RegExp(r'(?<![\w/.:,-])-?\d[\d,]*(?:\.\d+)?(?![\w/:%-]|,\d|\.\d)');
List<double> _numbers(String s) => [for (final m in _number.allMatches(s)) double.parse(m[0]!.replaceAll(',', ''))];

/// The statement of a PPF or Sukanya account is a balance that you own, and not spending.
Report? asSavings(Statement? s, String today) {
  final m = s == null || s.card || (s.closing ?? 0) <= 0 ? null : _p(r'public provident fund|\bppf\b|sukanya|\bssy\b').firstMatch(s.head);
  // A line about another account, such as in an ad, stands with other kinds.
  if (m == null || _p(r'\b(?:savings|current) (?:a/?c|account|bank)').hasMatch(s!.head)) return null;
  final girl = _p('sukanya|ssy').hasMatch(m[0]!), name = girl ? 'Sukanya Samriddhi' : 'PPF', at = [name, ?s.bank?.name, if (s.last4.isNotEmpty) s.last4].join(' ');
  return Report(source: girl ? ssy : ppf, day: s.to.isEmpty ? today : s.to, holdings: [Holding(at, type: 'Savings scheme', asset: retirement, units: 0, value: s.closing! / 100)], checked: s.checked);
}

/// Null when the pages are something else.
Report? fromSavings(List<TextLine> lines, String today) {
  final head = lines.where((l) => l.page == 1).map((l) => l.text).join('\n');
  if (_p('annual information statement').hasMatch(head)) return _ais(lines, today);
  if (_p(r'employees.? provident fund|\bepfo?\b|member passbook').hasMatch(head) && _p('passbook').hasMatch(head)) return _epf(lines, today);
  if (_p(r'national pension system|\bPRAN\b').hasMatch(head)) return _nps(lines, today);
  return null;
}

/// The day in [s] that is written as a date, or empty.
String _day(String s, String today) {
  final m = RegExp(r'\d{1,2}[-/. ][\dA-Za-z]{2,9}[-/. ]\d{4}').firstMatch(s), d = m == null ? '' : dayIn(m[0]!);
  return d.compareTo(today) > 0 ? '' : d;
}

/// Your part and your employer's part. The pension part is no savings: it only counts towards a pension.
Report? _epf(List<TextLine> lines, String today) {
  final ends = <(String, double)>[];
  double? open, added, back;
  var pension = 0.0;
  var who = '', last = '', fits = false;
  for (final l in lines) {
    final t = l.text, n = _numbers(t), two = n.length > 1 ? n[n.length > 2 ? n.length - 3 : 0] + n[n.length > 2 ? n.length - 2 : 1] : null;
    final e = _p(r'establishment id\s*/\s*name\s*:?\s*[A-Z0-9]+\s*/\s*(.+)').firstMatch(t);
    if (e != null) who = tidyName(e[1]!);
    final d = _day(t, today);
    if (d.compareTo(last) > 0) last = d;
    if (two == null) continue;
    if (_p('closing balance').hasMatch(t)) {
      ends.add((d, two));
      if (n.length > 2) pension = n.last;
      fits = open != null && (open + (added ?? 0) - (back ?? 0) - two).abs() < 2;
    } else if (_p(r'^\W*(ob int|opening balance)').hasMatch(t)) {
      (open, added, back) = (two, 0, 0);
      pension = n.length > 2 ? n.last : 0;
    } else if (_p('total withdrawal').hasMatch(t)) {
      back = (back ?? 0) + two;
    } else if (_p(r'total (contribution|transfer)|^\W*int\. ?updated').hasMatch(t)) {
      added = (added ?? 0) + two;
      if (n.length > 2) pension += n.last;
    }
  }
  // A year that still runs has no closing line yet.
  final end = ends.isEmpty ? null : ends.reduce((a, b) => b.$1.compareTo(a.$1) >= 0 ? b : a), value = end?.$2 ?? (open == null ? added : open + (added ?? 0) - (back ?? 0));
  if (value == null || value <= 0) return null;
  final day = end != null && end.$1.isNotEmpty ? end.$1 : last;
  return Report(source: epf, day: day.isEmpty ? today : day, holdings: [Holding(who.isEmpty ? 'EPF' : 'EPF, $who', type: 'Provident fund', asset: retirement, units: 0, value: value, pension: pension)], checked: end != null && fits);
}

/// Units times price of each scheme, and what was paid in where a row of the summary proves it.
Report? _nps(List<TextLine> lines, String today) {
  final seen = <String>{}, days = <String>[];
  var sum = 0.0;
  for (final l in lines) {
    final d = _p('as on|as of').hasMatch(l.text) ? _day(l.text, today) : '';
    if (d.isNotEmpty) days.add(d);
    final n = _numbers(l.text);
    for (var i = 0; i + 2 < n.length; i++) {
      final units = n[i], price = n[i + 1], value = n[i + 2];
      if (units > 0 && price > 1 && value > 1 && (units * price - value).abs() <= max(1, value * .002)) {
        // Prices have four decimals, unlike the amounts of other rows.
        if (seen.add('$units $price')) sum += value;
        break;
      }
    }
  }
  final all = [for (final l in lines) _numbers(l.text)];
  if (sum <= 0) return null;
  double? paid;
  for (final n in all) {
    final at = n.indexWhere((v) => (v - sum).abs() <= 1);
    if (at < 0) continue;
    // Value, number of payments, paid in, taken out, gain.
    for (var i = at + 1; i + 2 < n.length; i++) {
      if ((n[i] - n[i + 1] + n[i + 2] - n[at]).abs() <= 2) paid ??= n[i] - n[i + 1];
    }
  }
  days.sort();
  return Report(source: nps, day: days.lastOrNull ?? today, holdings: [Holding('NPS', type: 'Pension', asset: retirement, units: 0, invested: paid, value: sum)], checked: all.any((n) => n.length < 9 && n.any((v) => (v - sum).abs() <= 1)));
}

/// Interest and dividends of one year, as banks and companies reported them to the tax office.
Report? _ais(List<TextLine> lines, String today) {
  final text = lines.map((l) => l.text).join('\n'), y = _p(r'(?:financial|tax) year\W{0,4}(20\d\d)\s?-\s?(?:20)?(\d\d)').firstMatch(text), year = y == null ? yearOf(today) : '${y[1]}-${y[2]}', reported = <Gain, double>{}, taxed = <Gain, double>{};
  for (final (i, l) in lines.indexed) {
    final m = _p(r'\b(SFT|TDS)-(\d{3}[A-Z]{0,2})(?:\(\w+\))?').firstMatch(l.text);
    if (m == null) continue;
    final code = m[2]!.toUpperCase(), gain = code == '015' || code == '194' || code == '194K' ? Gain.dividends : code == '016' || code == '194A' || code == '193' ? Gain.interest : null;
    if (gain == null) continue;
    // The amount is the last cell. A long name can push it a line down.
    double? v;
    for (var k = i; k < lines.length && k < i + 3 && v == null; k++) {
      if (k > i && _p(r'\b(SFT|TDS)-\d').hasMatch(lines[k].text)) break;
      final last = phrasesOf(lines[k]).lastOrNull?.text ?? '';
      if (k > i || phrasesOf(lines[k]).length > 2) v = numberIn(last);
    }
    if (v != null && v > 0) (m[1]!.toUpperCase() == 'SFT' ? reported : taxed).update(gain, (x) => x + v!, ifAbsent: () => v!);
  }
  // The same income stands under both codes when tax was taken from it.
  final end = '${int.parse(year.substring(0, 4)) + 1}-03-31', all = {...taxed, ...reported};
  if (all.isEmpty) return null;
  return Report(source: ais, day: end.compareTo(today) > 0 ? today : end, yearSaid: y != null, results: [
    for (final x in all.entries)
      Result(x.key, year, '')
        ..profit = x.value
        ..trades = 1,
  ]);
}
