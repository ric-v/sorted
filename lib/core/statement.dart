import 'dart:math';

import 'banks.dart';
import 'json.dart';

// Reads a bank or credit card statement, whatever bank it is from. It looks for a table with dates and amounts, and uses the running balance to tell money in from money out and to check that no line is missing.

/// One letter of a PDF and where it is on the page. y goes up.
typedef Glyph = ({int c, double x0, double x1, double y0, double y1});

/// One line of a page. [x0] and [x1] are the sides of each character in [text].
class TextLine {
  TextLine(this.text, this.x0, this.x1, this.page, this.y, this.height);
  final String text;
  final List<double> x0, x1;
  final int page;

  /// The middle, counted down from the top.
  final double y, height;
}

/// Puts the letters of one page into lines.
List<TextLine> linesOf(List<Glyph> glyphs, int page) {
  final rows = <List<Glyph>>[];
  double mid(Glyph g) => (g.y0 + g.y1) / 2;
  double tall(Glyph g) => max(1, g.y1 - g.y0);
  for (final g in sorted(glyphs, (a, b) => mid(b).compareTo(mid(a)))) {
    final last = rows.lastOrNull?.first;
    last != null && (mid(last) - mid(g)).abs() < min(tall(last), tall(g)) * .45 ? rows.last.add(g) : rows.add([g]);
  }
  return [
    for (final r in rows)
      () {
        r.sort((a, b) => a.x0.compareTo(b.x0));
        final b = StringBuffer(), x0 = <double>[], x1 = <double>[], h = tall(r[r.length ~/ 2]);
        Glyph? before;
        for (final g in r) {
          // Some banks print bold letters twice, a hair apart.
          if (before != null && g.c == before.c && (g.x0 - before.x0).abs() < h * .1) continue;
          if (before != null && g.x0 - before.x1 > h * .13) {
            b.write(' ');
            x0.add(before.x1);
            x1.add(g.x0);
          }
          final s = String.fromCharCode(g.c);
          b.write(s);
          for (var i = 0; i < s.length; i++) {
            x0.add(g.x0);
            x1.add(g.x1);
          }
          before = g;
        }
        return TextLine('$b', x0, x1, page, -mid(r[r.length ~/ 2]), h);
      }(),
  ];
}

/// One payment on a statement. [text] is the bank's wording. [balance] is in paise, where the statement has one.
class Row {
  Row(this.day, this.time, this.text, this.paise, {this.ref = '', this.balance, this.out});
  final String day, time, ref;
  String text;

  /// Always above zero.
  final int paise;
  final int? balance;

  /// Null until something says which way the money went.
  bool? out;

  /// Nothing said so, or it does not fit the balance.
  bool doubtful = false;
  int get signed => out! ? -paise : paise;
}

class Statement {
  Statement(this.rows, this.head, {required this.card, this.bank, this.last4 = '', this.from = '', this.to = '', this.opening, this.closing, this.checked = false, this.names = const []});

  /// Oldest first.
  final List<Row> rows;

  /// What is printed above the payments.
  final String head;
  final bool card;
  final Bank? bank;
  final String last4, from, to;
  final int? opening, closing;

  /// The payments add up to the balances or totals that the statement prints.
  final bool checked;

  /// Lines that may be the name of the account holder.
  final List<String> names;
  int get into => rows.fold(0, (t, r) => t + (r.out! ? 0 : r.paise));
  int get out => rows.fold(0, (t, r) => t + (r.out! ? r.paise : 0));
  List<Row> get doubts => [for (final r in rows) if (r.doubtful) r];
}

RegExp _p(String s) => RegExp(s, caseSensitive: false);

// ---- Dates and amounts ----

const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'], _mon = r'(jan|feb|mar|apr|may|june?|july?|aug|sept?|oct|nov|dec)[a-z]*';
const _dateShape = r'(?:(\d{4})[-/](\d\d?)[-/](\d\d?)|(\d\d?)[-/.](\d\d?)[-/.](\d{4}|\d\d)|(\d\d?)(?:st|nd|rd|th)?[-/ ,]*' + _mon + r"[-/ ,.']*(\d{4}|\d\d(?![\d:/])(?!\s*:))?|" + _mon + r'[ .]*(\d\d?),?[- ]+(\d{4}))';
final _date = _p('$_dateShape(?![\\d])'), _onlyDate = _p('^$_dateShape(?![\\d])'), _time = _p(r'^[\s|·,T-]*(\d\d?):(\d\d)(?::\d\d)?(?:\s*([ap])\.?m\b\.?)?(?:\s*hrs)?[\s|·]*');

/// The day, or empty when it cannot be one. Without a year it is the last such day up to [until].
String _dayOf(Match m, [String until = '']) {
  int n(int i) => int.parse(m[i]!);
  int month(int i) => _months.indexOf(m[i]!.substring(0, 3).toLowerCase()) + 1;
  int y, mo, d;
  if (m[1] != null) {
    (y, mo, d) = (n(1), n(2), n(3));
  } else if (m[4] != null) {
    (d, mo, y) = (n(4), n(5), n(6));
  } else if (m[7] != null) {
    (d, mo, y) = (n(7), month(8), m[9] == null ? -1 : n(9));
  } else {
    (mo, d, y) = (month(10), n(11), n(12));
  }
  if (y < 0) {
    if (until.isEmpty) return '';
    y = int.parse(until.substring(0, 4));
    if ('$y-${two(mo)}-${two(d)}'.compareTo(until) > 0) y--;
  }
  if (y < 100) y += 2000;
  if (y < 1990 || y > 2100 || mo < 1 || mo > 12 || d < 1 || d > DateTime.utc(y, mo + 1, 0).day) return '';
  return '$y-${two(mo)}-${two(d)}';
}

/// The first full date in [s], or empty.
String dayIn(String s) => _date.allMatches(s).map(_dayOf).where((d) => d.isNotEmpty).firstOrNull ?? '';

/// ₹ is often a letter of its own font, so that it reads as C, r or `. A minus with a space after it is an empty cell.
final _money = RegExp(r'(?<![\d.,/:-])(\+|[−–-](?=\S))?\s?(?:₹|Rs\.?|INR|`|(?<![A-Za-z])[Cr](?=\s?\d))?\s?([+−–-]?)(\d{1,3}(?:,\d{2,3})+|\d+)\.(\d\d)(?![\d/:]|\.\d)(?:\s*\(?(CR|DR|Cr|Dr|cr|dr|C|D|M)\)?(?![A-Za-z0-9]))?');

typedef _Sum = ({int at, int end, int paise, String mark});

/// [mark] is "in", "out", "less", "more" or empty.
Iterable<_Sum> _sums(String s) => _money.allMatches(s).map((m) {
  final sign = '${m[1] ?? ''}${m[2]}', k = (m[5] ?? '').toLowerCase();
  return (at: m.start + (m[0]!.length - m[0]!.trimLeft().length), end: m.end, paise: int.parse(m[3]!.replaceAll(',', '') + m[4]!), mark: k.startsWith('c') ? 'in' : k.startsWith('d') ? 'out' : sign.isEmpty ? '' : sign == '+' ? 'more' : 'less');
});

/// A cell that holds one amount and nothing else. "1,234", "1234.5", "(1,234.00)" and "1,234.00 Dr" are fine.
({int paise, String mark})? _cell(String s) {
  final m = RegExp(r'^([+−–(-]?)\s*(?:₹|Rs\.?|INR)?\s*([+−–-]?)(\d[\d,]*)(\.\d+)?\s*\)?\s*\(?(cr|dr|c|d)?\.?\)?$', caseSensitive: false).firstMatch(s.trim());
  if (m == null) return null;
  final v = roundUp(double.parse('${m[3]!.replaceAll(',', '')}${m[4] ?? ''}') * 100), k = (m[5] ?? '').toLowerCase(), sign = '${m[1]}${m[2]}';
  return (paise: v, mark: k.startsWith('c') ? 'in' : k.startsWith('d') ? 'out' : sign.isEmpty ? '' : sign == '+' ? 'more' : 'less');
}

// ---- What a column holds ----

enum _Is { day, valueDay, text, ref, debit, credit, amount, way, balance }

final _roles = [
  (_Is.valueDay, _p(r'^val(ue)?\b.{0,3}(date|dt)')),
  (_Is.day, _p(r'\bdate\b|^dt\.?$|^date')),
  (_Is.balance, _p(r'balance|^bal\b')),
  (_Is.way, _p(r'^(dr|debit|cr|credit)\.? ?[/|] ?(cr|credit|dr|debit)\b|^type$|amount ?sign|^(?:dr ?cr|cr ?dr|sign)$|^(txn|transaction) type')),
  (_Is.debit, _p(r'withdraw|debit|^dr\b|(paid|money) out')),
  (_Is.credit, _p(r'deposit|credit|^cr\b|(paid|money) in\b')),
  (_Is.amount, _p(r'amount|^amt\b')),
  (_Is.text, _p(r'narration|descr|particular|remark|detail|merchant')),
  (_Is.ref, _p(r'\bref|chq|cheque|utr|instrument|\bid\b')),
  (_Is.text, _p(r'^transactions?$')),
];
final _way = _p(r'^\s*(?:dr?|cr?|debit(?:ed)?|credit(?:ed)?|withdraw\w*)\.?\s*$');
final _abroad = _p(r'\b(?:intl|international|foreign|original|fcy|forex)\b');
_Is? _roleOf(String s) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  // Amounts abroad stand next to those in rupees.
  return t.isEmpty || t.length > 45 || _abroad.hasMatch(t) ? null : _roles.where((r) => r.$2.hasMatch(t)).firstOrNull?.$1;
}

bool _isHeader(Iterable<_Is?> l) => l.contains(_Is.day) || l.contains(_Is.valueDay) ? l.contains(_Is.amount) || l.contains(_Is.debit) || l.contains(_Is.credit) || l.contains(_Is.balance) && l.contains(_Is.text) : false;

// ---- Tables: CSV and Excel ----

/// A statement in rows and cells, or null when there is no table with dates and amounts.
Statement? fromTable(List<List<String>> cells, String today) {
  final at = cells.indexWhere((r) => _isHeader(r.map(_roleOf)) && r.where((c) => c.isNotEmpty).length > 2);
  if (at < 0) return null;
  final where = <_Is, int>{}, ways = <int>[];
  for (final (i, c) in cells[at].indexed) {
    final r = _roleOf(c);
    if (r == _Is.way) ways.add(i);
    if (r != null && (!where.containsKey(r) || r == _Is.day && _p('^(tran|txn)').hasMatch(c) && !_p('^(tran|txn)').hasMatch(cells[at][where[r]!]))) where[r] = i;
  }
  // "Transaction type" can say Domestic or UPI: another column that says debit or credit is the better one.
  final said = ways.where((i) => _p(r'^(dr|debit|cr|credit)').hasMatch(cells[at][i].trim())).firstOrNull;
  if (said != null && ways.first != said && !cells.skip(at + 1).any((r) => ways.first < r.length && _way.hasMatch(r[ways.first]))) ways.remove(ways.first);
  final day = where[_Is.day] ?? where[_Is.valueDay]!, head = [for (final r in cells.take(at)) r.where((c) => c.isNotEmpty).join('   ')].join('\n'), rows = <Row>[], rest = <String>[head], until = _period(head).$2;
  for (final r in cells.skip(at + 1)) {
    String cell(int? i) => i != null && i < r.length ? r[i] : '';
    final d = tableDay(cell(day), until.isEmpty ? today : until);
    if (d.isEmpty) {
      final filled = [for (final c in r) if (c.isNotEmpty) c];
      // A long narration can go on in a row of its own.
      if (rows.isNotEmpty && filled.length == 1 && cell(where[_Is.text]).isNotEmpty && cells.indexOf(r) == at + 1 + rows.length) rows.last.text += ' ${filled[0]}';
      rest.add(filled.join('   '));
      continue;
    }
    final debit = _cell(cell(where[_Is.debit])), credit = _cell(cell(where[_Is.credit])), one = _cell(cell(where[_Is.amount])), b = _cell(cell(where[_Is.balance]));
    final way = ways.isEmpty ? '' : cell(ways.first).toLowerCase(), bway = ways.length < 2 ? '' : cell(ways[1]).toLowerCase();
    bool? out;
    var v = 0;
    if ((debit?.paise ?? 0) > 0 && (credit?.paise ?? 0) == 0) {
      (v, out) = (debit!.paise, debit.mark != 'less');
    } else if ((credit?.paise ?? 0) > 0) {
      (v, out) = (credit!.paise, credit.mark == 'less');
    } else if (one != null && one.paise > 0) {
      v = one.paise;
      out = !_way.hasMatch(way) ? switch (one.mark) { 'in' || 'more' => false, 'out' => true, _ => null } : !way.trimLeft().startsWith('c');
    }
    if (v == 0) {
      rest.add(r.join('   '));
      continue;
    }
    final t = _time.firstMatch(cell(day).replaceFirst(_onlyDate, ''));
    rows.add(Row(d, _clock(t), cell(where[_Is.text]), v, ref: cell(where[_Is.ref]), out: out, balance: b == null ? null : b.mark == 'out' || b.mark == 'less' || bway.startsWith('d') ? -b.paise : b.paise)
      ..doubtful = one?.mark == 'less' && out == null);
  }
  // Where only money that came in is marked, the rest went out.
  if (ways.isNotEmpty && rows.any((r) => r.out == false) && !rows.any((r) => r.out == true)) {
    for (final r in rows) {
      r.out ??= true;
    }
  }
  return rows.isEmpty ? null : _finish(rows, head, rest.join('\n'), today, titles: cells[at].join('   '));
}

/// Excel can hold a day as the number of days since 1900.
String tableDay(String s, String until) {
  final t = s.trim(), n = double.tryParse(t);
  if (n != null) return n > 36526 && n < 73050 ? dayOf(n.floor() - 25569) : '';
  final m = _onlyDate.firstMatch(t);
  return m == null ? '' : _dayOf(m, until);
}

String _clock(Match? m) {
  if (m == null) return '';
  var h = int.parse(m[1]!);
  if (m[3] != null) h = h % 12 + (m[3]!.toLowerCase() == 'p' ? 12 : 0);
  return h > 23 || int.parse(m[2]!) > 59 ? '' : '${two(h)}:${m[2]}';
}

// ---- Pages: PDF ----

/// A column of a PDF table, by where its heading stands.
typedef _Column = ({_Is role, double x0, double x1});

/// Splits a line where there is a wide gap.
List<({String text, double x0, double x1})> phrasesOf(TextLine l, [double gap = .7]) {
  final out = <({String text, double x0, double x1})>[];
  var from = 0;
  for (var i = 0; i <= l.text.length; i++) {
    if (i < l.text.length && !(l.text[i] == ' ' && l.x1[i] - l.x0[i] > l.height * gap)) continue;
    if (i > from) out.add((text: l.text.substring(from, i), x0: l.x0[from], x1: l.x1[i - 1]));
    from = i + 1;
  }
  return out;
}

List<_Column> _columns(List<TextLine> lines, int i) {
  for (final gap in const [.7, .35]) {
    final l = [for (final p in phrasesOf(lines[i], gap)) (role: _roleOf(p.text), x0: p.x0, x1: p.x1)];
    if (!_isHeader(l.map((c) => c.role))) continue;
    // A heading can take two lines, such as "Withdrawal" above "Amount".
    for (final j in [i - 1, i + 1]) {
      if (j < 0 || j >= lines.length || lines[j].page != lines[i].page || (lines[j].y - lines[i].y).abs() > lines[i].height * 2) continue;
      for (final p in phrasesOf(lines[j], gap)) {
        final r = _roleOf(p.text), same = l.indexWhere((c) => c.x0 < p.x1 && p.x0 < c.x1);
        if (r == null || r == _Is.text) continue;
        if (same < 0) {
          l.add((role: r, x0: p.x0, x1: p.x1));
        } else if (l[same].role == null || l[same].role == _Is.amount) {
          l[same] = (role: r, x0: min(p.x0, l[same].x0), x1: max(p.x1, l[same].x1));
        }
      }
    }
    return [for (final c in l) if (c.role != null) (role: c.role!, x0: c.x0, x1: c.x1)];
  }
  return const [];
}

class _Dated {
  _Dated(this.line, this.day, this.time, this.text, this.x, this.sums);
  final TextLine line;
  final String day, time, text;

  /// Where the wording starts and must end.
  final (double, double) x;
  final List<_Sum> sums;
  final above = <String>[], below = <String>[];
}

final _noise = _p(r'\bpage\b|opening balance|closing balance|brought forward|carried forward|\b[bc]/f\b|\btotal\b|statement|generated|registered office|customer care|toll ?free|https?:|www\.|\*{4}|={4}|_{4}|-{6}|computer|continued');

/// A statement in lines of text, or null when no line has a date and an amount.
Statement? fromPages(List<TextLine> lines, String today) {
  final text = lines.map((l) => l.text).join('\n'), period = _period(text), until = period.$2.isEmpty ? today : period.$2;
  var columns = const <_Column>[], first = -1;
  final found = <_Dated>[], other = <TextLine>[];
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i], c = _columns(lines, i);
    if (c.isNotEmpty && (columns.isEmpty || c.length >= columns.length - 1)) {
      columns = c;
      if (first < 0) first = i;
      continue;
    }
    final m = _date.firstMatch(l.text), day = m == null || !_early(l, m) ? '' : _dayOf(m, until);
    if (day.isEmpty) {
      other.add(l);
      continue;
    }
    var from = m!.end;
    String time = '';
    // A time, and the value or posting date, can follow.
    for (var again = true; again;) {
      again = false;
      final rest = l.text.substring(from), t = _time.firstMatch(rest), d = _onlyDate.firstMatch(rest.trimLeft());
      if (t != null) {
        time = _clock(t);
        from += t.end;
        again = true;
      } else if (d != null && _dayOf(d, until).isNotEmpty) {
        from += rest.length - rest.trimLeft().length + d.end;
        again = true;
      }
    }
    final sums = [for (final s in _sums(l.text)) if (s.at >= from) s];
    if (sums.isEmpty || first < 0 && _noise.hasMatch(l.text) || _p(r'opening balance|brought forward|\bb/f\b|closing balance').hasMatch(l.text)) {
      other.add(l);
      continue;
    }
    if (first < 0) first = i;
    final left = min(l.text.length - 1, from + (l.text.substring(from).length - l.text.substring(from).trimLeft().length));
    found.add(_Dated(l, day, time, l.text.substring(from, sums.first.at).trim(), (l.x0[left], l.x0[sums.first.at]), sums));
  }
  if (found.isEmpty) return null;
  _attach(found, [for (final l in other) if (l.page > lines[first].page || l.page == lines[first].page && l.y > lines[first].y) l]);
  final head = lines.take(first).map((l) => phrasesOf(l, 1).map((p) => p.text).join('   ')).join('\n'), rest = other.map((l) => l.text).join('\n');
  Statement make(bool hasBalance) => _finish([for (final d in found) ?_row(d, columns, hasBalance)], head, '$head\n$rest', today, all: text);
  if (columns.any((c) => c.role == _Is.balance)) return make(true);
  final plain = make(false);
  if (columns.isNotEmpty || plain.card || found.where((d) => d.sums.length > 1).length * 2 < found.length) return plain;
  final other2 = make(true);
  return other2.doubts.length < plain.doubts.length || other2.checked ? other2 : plain;
}

/// Only a serial number or a reference may stand before the date.
bool _early(TextLine l, Match m) => m.start <= 24 && !RegExp('[A-Za-z]{4}').hasMatch(l.text.substring(0, m.start)) && _sums(l.text.substring(0, m.start)).isEmpty;

/// Gives the lines around each payment to it, because long wordings take more than one line.
void _attach(List<_Dated> found, List<TextLine> other) {
  final pages = <int, List<_Dated>>{};
  for (final d in found) {
    (pages[d.line.page] ??= []).add(d);
  }
  bool fits(TextLine l, _Dated d) => l.x0.first >= d.x.$1 - d.line.height * 1.5 && l.x1.last <= d.x.$2 + d.line.height && !_noise.hasMatch(l.text) && _sums(l.text).isEmpty;
  // Where the date stands in the middle of the wording, the first payment has a line just above it.
  var middle = 0;
  for (final p in pages.values) {
    if (other.any((l) => l.page == p.first.line.page && l.y < p.first.line.y && p.first.line.y - l.y < l.height * 1.7 && fits(l, p.first))) middle++;
  }
  final centred = middle * 2 > pages.length;
  for (final l in sorted(other, (a, b) => a.page != b.page ? a.page - b.page : a.y.compareTo(b.y))) {
    final p = pages[l.page] ?? const <_Dated>[], up = p.where((d) => d.line.y < l.y).lastOrNull, down = p.where((d) => d.line.y > l.y).firstOrNull;
    final to = centred && down != null && (up == null || down.line.y - l.y < l.y - up.line.y) ? down : up;
    if (to == null || (to.line.y - l.y).abs() > l.height * 8 || !fits(l, to)) continue;
    (identical(to, down) ? to.above : to.below).add(l.text);
  }
}

Row? _row(_Dated d, List<_Column> columns, bool hasBalance) {
  final l = d.line, balance = hasBalance && d.sums.length > 1 ? d.sums.last : null;
  var sums = balance == null ? d.sums : d.sums.sublist(0, d.sums.length - 1);
  sums = [for (final s in sums) if (s.paise > 0) s];
  if (sums.isEmpty) return null;
  // Foreign amounts and rates stand before the amount in rupees.
  final s = sums.last, x = (l.x0[s.at] + l.x1[min(s.end, l.x1.length) - 1]) / 2;
  bool? out = switch (s.mark) { 'in' || 'more' => false, 'out' => true, _ => null };
  if (out == null) {
    double far(_Column c) => x < c.x0 ? c.x0 - x : x > c.x1 ? x - c.x1 : 0;
    final near = columns.where((c) => const {_Is.debit, _Is.credit, _Is.amount, _Is.balance}.contains(c.role) && (balance != null || c.role != _Is.balance)).fold<_Column?>(null, (a, c) => a == null || far(c) < far(a) ? c : a);
    if (near?.role == _Is.debit) out = true;
    if (near?.role == _Is.credit) out = false;
    final after = l.text.substring(s.end, balance?.at ?? l.text.length).trim().toLowerCase();
    if (after == 'cr' || after == 'credit') out = false;
    if (after == 'dr' || after == 'debit') out = true;
  }
  final between = sums.length > 1 ? l.text.substring(d.sums.first.at, sums.last.at).replaceAll(_money, ' ') : '';
  final b = balance == null ? null : balance.mark == 'out' || balance.mark == 'less' ? -balance.paise : balance.paise;
  return Row(d.day, d.time, [...d.above, d.text, between, ...d.below].join(' ').replaceAll(RegExp(r'\s+'), ' ').trim(), s.paise, out: out, balance: b)..doubtful = s.mark == 'less' && out == null;
}

// ---- What both have in common ----

(String, String) _period(String s) {
  for (final m in _p('(?:period|from|between|statement (?:date|of account)|for)[^\\n\\d]{0,40}?$_dateShape\\s*(?:to|till|and|-|–|—)?\\s*(?:to|date)?\\s*:?\\s*$_dateShape(?![\\d])').allMatches(s)) {
    final a = _dayOf(_Part(m, 0)), b = _dayOf(_Part(m, 12));
    if (a.isNotEmpty && b.isNotEmpty && a.compareTo(b) < 0 && daysBetween(b, a) < 3700) return (a, b);
  }
  for (final m in _p('$_dateShape\\s*(?:to|-|–|—)\\s*$_dateShape(?![\\d])').allMatches(s)) {
    final a = _dayOf(_Part(m, 0)), b = _dayOf(_Part(m, 12));
    if (a.isNotEmpty && b.isNotEmpty && a.compareTo(b) < 0 && daysBetween(b, a) < 3700) return (a, b);
  }
  return ('', '');
}

/// The groups of one of two dates in the same match.
class _Part implements Match {
  _Part(this.m, this.by);
  final Match m;
  final int by;
  @override
  String? operator [](int i) => m[i + by];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _cardWords = _p(r'credit card|card (?:number|no\b)|minimum (?:amount|payment)? ?due|payment due date|(?:credit|cash) limit'), _bankWords = _p(r'\bifsc\b|\bmicr\b|account statement|statement of (?:account|transactions)|savings|closing balance|a/c no|account (?:no|number)');
final _cardTitles = _p(r'reward|add-?on|\bintl\b|billing ?amount'), _cardPaid = _p(r'payment received|thank ?you');
final _start = _p(r'(?:opening bal|previous bal|brought forward|\bb/f\b|balance forward)'), _inWords = _p(r'\b(?:cr|credit(?:ed)?|deposit|salary|refund|reversal|received|interest paid|int\.? ?pd|cashback)\b|payment received|^payment\b');

Statement _finish(List<Row> rows, String head, String rest, String today, {String? all, String titles = ''}) {
  final text = all ?? '$head\n$rest', hasBalance = rows.where((r) => r.balance != null).length * 2 > rows.length;
  final card = !hasBalance && (_cardTitles.hasMatch(titles) || !_bankWords.hasMatch(text) && rows.any((r) => r.doubtful && _cardPaid.hasMatch(r.text))) || !hasBalance && _cardWords.allMatches(text).length > (_p(r'\bifsc\b').hasMatch(head) ? 3 : 0) || !hasBalance && !_bankWords.hasMatch(text) && _cardWords.hasMatch(text);
  if (rows.length > 1 && rows.first.day.compareTo(rows.last.day) > 0) rows = rows.reversed.toList();
  int? opening, closing;
  if (hasBalance) {
    final printed = _after(rest, _start);
    rows = _follow(rows, printed);
    // Newest first within one day fits only when it is turned round.
    if (rows.first.day == rows.last.day && rows.length > 1) {
      final turned = _follow([for (final r in rows.reversed) Row(r.day, r.time, r.text, r.paise, ref: r.ref, balance: r.balance, out: r.out)], printed);
      if (turned.where((r) => r.doubtful).length < rows.where((r) => r.doubtful).length) rows = turned;
    }
    final a = rows.first;
    if (a.balance != null) opening = a.balance! - a.signed;
    closing = rows.last.balance;
  } else {
    for (final r in rows) {
      // Card statements mark only what comes in. In bank statements a minus is money out.
      if (r.out == null && r.doubtful) {
        r.out = !card;
        r.doubtful = false;
      } else if (r.out == null) {
        r.out = card ? !_p('payment received|payment thank').hasMatch(r.text) : !_inWords.hasMatch(r.text);
        r.doubtful = !card;
      }
    }
  }
  final s = _period(text), from = s.$1.isEmpty || s.$1.compareTo(rows.first.day) > 0 ? rows.first.day : s.$1;
  // A period can end later than the day the file was made.
  final to = s.$2.isEmpty || s.$2.compareTo(rows.last.day) < 0 || s.$2.compareTo(today) > 0 ? rows.last.day : s.$2;
  final done = Statement(rows, head, card: card, bank: _bankOf(head, text), last4: _last4(text, card), from: from, to: to, opening: opening, closing: closing, names: _names(head));
  final fits = hasBalance ? rows.every((r) => !r.doubtful) : _addsUp(done, rest);
  return Statement(rows, head, card: card, bank: done.bank, last4: done.last4, from: from, to: to, opening: opening, closing: closing, checked: fits, names: done.names);
}

/// The amount behind a label, or in the line under it.
int? _after(String s, RegExp label) {
  final m = label.firstMatch(s);
  if (m == null) return null;
  final x = _sums(s.substring(m.end, min(s.length, m.end + 160))).firstOrNull;
  return x == null ? null : x.mark == 'out' || x.mark == 'less' ? -x.paise : x.paise;
}

/// Walks along the running balance. It decides which way each payment went, and marks those that do not lead to the next balance.
List<Row> _follow(List<Row> rows, int? printed) {
  var before = printed;
  for (var i = 0; i < rows.length;) {
    final r = rows[i];
    if (before == null || i == 0 && r.balance != null && (r.balance! - before).abs() != r.paise) {
      // The first line: the column or the wording says it, or else the line after it cannot be wrong.
      if (r.out == null) {
        r.out = r.doubtful || !_inWords.hasMatch(r.text);
        r.doubtful = false;
      }
      before = r.balance;
      i++;
      continue;
    }
    var used = 0;
    // Two charges can share one balance, so up to four lines may be needed to get to the next one.
    for (var n = 1; n <= 4 && i + n <= rows.length && used == 0; n++) {
      final to = rows[i + n - 1].balance;
      if (to == null) continue;
      final ways = [for (var w = 0; w < 1 << n; w++) if ([for (var k = 0; k < n; k++) w >> k & 1 == 1 ? -rows[i + k].paise : rows[i + k].paise].fold<int>(before, (a, b) => a + b) == to) w];
      if (ways.isEmpty) continue;
      int wrong(int w) => [for (var k = 0; k < n; k++) if (rows[i + k].out != null && rows[i + k].out != (w >> k & 1 == 1)) k].length;
      final w = ways.reduce((a, b) => wrong(b) < wrong(a) ? b : a);
      for (var k = 0; k < n; k++) {
        rows[i + k]
          ..out = w >> k & 1 == 1
          ..doubtful = false;
      }
      used = n;
    }
    if (used == 0) {
      r
        ..out ??= r.doubtful || (r.balance == null ? !_inWords.hasMatch(r.text) : r.balance! < before)
        ..doubtful = true;
      used = 1;
    }
    before = rows[i + used - 1].balance ?? before;
    i += used;
  }
  return rows;
}

/// True when an earlier amount plus these payments gives a later one, among the amounts that the statement prints outside its table.
bool _addsUp(Statement s, String rest) {
  final sums = {for (final x in _sums(rest)) x.paise}, change = s.card ? s.out - s.into : s.into - s.out;
  if (sums.length > 400) return false;
  if (s.into > 0 && sums.contains(s.into) && sums.contains(s.out)) return true;
  return change != 0 && sums.any((a) => a > 0 && (sums.contains(a + change) || a + change < 0 && sums.contains(-a - change))) || change > 10000 && sums.contains(change) && s.rows.length > 1;
}

Bank? _bankOf(String head, String text) {
  final code = RegExp(r'\b([A-Z]{4})0[A-Z0-9]{6}\b').allMatches(head).map((m) => ifsc[m[1]]).nonNulls.firstOrNull;
  if (code != null) return banks.where((b) => b.name == code).firstOrNull;
  // The bank whose name comes first, and then the one named most.
  Bank? in_(String s) => banks.map((b) => (b, b.said.firstMatch(s)?.start ?? -1)).where((x) => x.$2 >= 0).fold<(Bank, int)?>(null, (a, x) => a == null || x.$2 < a.$2 ? x : a)?.$1;
  return in_(head) ?? in_(text);
}

final _number = _p(r'(?:card|account|a/c)\s*(?:number|no\.?|#)?[^\d*xX\n]{0,25}((?:[\dxX*][\dxX* -]{4,24})?\d{4})(?!\d)');
String _last4(String text, bool card) {
  final m = _number.firstMatch(text) ?? (card ? RegExp(r'\b(\d{4,6}[ -]?[Xx*]{2,}[Xx* -]*\d{4})\b').firstMatch(text) : null);
  return m == null ? '' : m[1]!.substring(m[1]!.length - 4);
}

final _titles = _p(r'^(?:name|customer name|account name|a/c name|account holder(?: name)?|mr|mrs|ms|miss|dr|shri|smt)\b[\s.:]*');

/// Lines of only letters above the table. One of them is the name of the account holder.
List<String> _names(String head) => [
  for (final line in head.split('\n').take(40))
    for (final c in line.split('   '))
      () {
        var n = c.trim();
        while (_titles.hasMatch(n)) {
          n = n.replaceFirst(_titles, '');
        }
        return RegExp(r"^[A-Za-z][A-Za-z .']{6,40}$").hasMatch(n) && n.contains(' ') && !anyBank.hasMatch(n) && !_p(r'statement|account|branch|address|date|balance|customer|number|bank|nominat|holder|page|period|currency|limit|amount|registered|\bof\b|\bthe\b').hasMatch(n) ? n : '';
      }(),
].where((n) => n.isNotEmpty).toList();
