import 'categories.dart';
import 'json.dart';
import 'ledger.dart';
import 'parser.dart' show clean, isLoginCode;
import 'rows.dart';

// Bills and regular payments: what banks announce, what repeats every month, and what you add. Days are yyyy-MM-dd.

RegExp _p(String s) => RegExp(s, caseSensitive: false);
final _due = _p(r'total (amt|amount)?\.? ?(due|payable)|amount due|payment due|bill (of|amount|for|is)|\bis due\b|due (on|by|date)|statement|will be (auto[- ]?)?(debited|deducted|charged)');
final _notBill = _p(r'declined|failed|overdue charges|pre-?approved|\boffer\b|\bconvert\b.{0,30}\bemi\b|loan (of|upto|up to)');
const _mon = r'(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*';
final _date = _p('\\b(\\d{1,2})[-/. ](\\d{1,2})[-/. ](\\d{4}|\\d{2})\\b|\\b(\\d{1,2})(?:st|nd|rd|th)?[-/ ]?$_mon[-/, ]*(\\d{4}|\\d{2})?\\b|\\b$_mon (\\d{1,2}),? (\\d{4})\\b');
final _amt = _p(r'(?:\bRs\.?|\bINR|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)');
final _for = _p(r'(?:towards|for|to)\s+(?!your\b|rs|inr|₹|payment|bill|the\b)([A-Za-z][^\n.,;]{1,40}?)(?=\s+(?:on|via|from|using|mandate|autopay|with|of|for|is|will|umn)\b|[.,;\n(]|$)');
final _auto = _p(r'will be (auto[- ]?)?(debited|deducted|charged)'), _least = _p(r'min(imum)?\b.{0,20}$'), _left = _p(r'(limit|lmt|avl|avbl|bal)\b.{0,14}$'), _total = _p(r'total\b.{0,20}$'), _payBy = _p(r'(due|by|before|pay|debited|deducted|charged)\b.{0,24}$');

String _before(String s, int at, int n) => s.substring(at < n ? 0 : at - n, at);

/// Reads a due notice, or returns null.
Json? readBill(String title, String body, String account, int when) {
  final all = '${clean(title)}\n${clean(body)}';
  if (!_due.hasMatch(all) || _notBill.hasMatch(all) || isLoginCode(all)) return null;
  final auto = _auto.hasMatch(all), day = dayAt(when);
  var paise = 0, score = 0;
  for (final m in _amt.allMatches(all)) {
    final b = _before(all, m.start, 34), s = _least.hasMatch(b) ? 1 : _left.hasMatch(b) ? 0 : _total.hasMatch(b) ? 4 : 3;
    if (s <= score) continue;
    score = s;
    paise = (double.parse(m[1]!.replaceAll(',', '')) * 100).round();
  }
  if (paise <= 0 || score < 3) return null;
  var due = '';
  for (final m in _date.allMatches(all)) {
    final d = _read(m, day);
    if (d.isEmpty || daysBetween(d, day) < 0 || daysBetween(d, day) > 62) continue;
    if (_payBy.hasMatch(_before(all, m.start, 30))) {
      due = d;
      break;
    }
    if (due.isEmpty) due = d;
  }
  // Only card bills: a bank's other due notices are about loans the regular payments already show.
  if (due.isEmpty || !auto && !account.contains('card')) return null;
  final name = auto ? (_for.firstMatch(clean(body))?.group(1) ?? '').trim() : '$account bill';
  return name.isEmpty ? null : {'name': name, 'account': account, 'paise': paise, 'due': due, 'at': day, 'src': auto ? 'auto' : 'card'};
}

String _read(RegExpMatch m, String near) {
  final d = int.parse(m[1] ?? m[4] ?? m[8]!), word = m[5] ?? m[7], mo = m[2] != null ? int.parse(m[2]!) : 'janfebmaraprmayjunjulaugsepoctnovdec'.indexOf(word!.substring(0, 3).toLowerCase()) ~/ 3 + 1;
  var y = int.parse(m[3] ?? m[6] ?? m[9] ?? '0');
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return '';
  if (y == 0) y = int.parse(near.substring(0, 4)) + (mo < int.parse(near.substring(5, 7)) - 1 ? 1 : 0);
  if (y < 100) y += 2000;
  return '$y-${two(mo)}-${two(d)}';
}

/// Keeps an announced bill, once per card or name and due day.
bool keepBill(Ledger l, Json b) {
  final a = (l.d['bills'] as List).cast<Json>(), same = a.where((x) => x['name'] == b['name'] && x['due'] == b['due']).toList();
  for (final x in same) {
    if (whole(b, 'paise') > whole(x, 'paise')) x['paise'] = b['paise'];
  }
  l.d['bills'] = <dynamic>[for (final x in a) if (daysBetween(str(x, 'due'), str(b, 'at')) > -60) x, if (same.isEmpty) b];
  return same.isEmpty;
}

/// Everything due from 10 days ago to 35 days ahead that is not paid, soonest first.
List<Json> upcomingBills(Ledger l, List<Payment> rows, String today) {
  final out = <Json>[], off = l.box('billsOff'), paid = l.box('billsPaid');
  void add(Json b) {
    final d = daysBetween(str(b, 'due'), today);
    if (d >= -10 && d <= 35 && !off.containsKey(b['key']) && !paid.containsKey('${b['key']}|${b['due']}')) out.add(b..['in'] = d);
  }

  for (final b in (l.d['bills'] as List).cast<Json>()) {
    final card = b['src'] == 'card', n = keyOf(str(b, 'name'));
    bool pays(Payment r) {
      if (daysBetween(r.day, str(b, 'at')) < 0) return false;
      if (card) return !r.out && r.account == b['account'] && r.category.startsWith('Card bill');
      final k = keyOf(r.payee);
      return r.out && r.paise == b['paise'] && daysBetween(r.day, str(b, 'due')) >= -2 && (k.contains(n) || n.contains(k) && r.payee.isNotEmpty);
    }

    if (rows.where(pays).fold(0, (t, r) => t + r.paise) * 100 < whole(b, 'paise') * 99) add({...b, 'key': '${b['src']}|$n'});
  }
  for (final b in (l.d['myBills'] as List).cast<Json>()) {
    if (yes(b, 'gone')) continue;
    var due = str(b, 'due');
    final key = 'me|${b['id']}', dom = int.parse(due.substring(8));
    if (yes(b, 'monthly')) {
      for (var n = 0; n < 1200 && (daysBetween(due, today) < -10 || paid.containsKey('$key|$due')); n++) {
        due = addMonths(due, 1, dom);
      }
    }
    add({'name': b['name'], 'paise': b['paise'], 'due': due, 'account': '', 'src': 'me', 'monthly': yes(b, 'monthly'), 'key': key});
  }
  for (final b in regularPayments(rows, today)) {
    final n = keyOf(str(b, 'name'));
    if (!out.any((x) => daysBetween(str(x, 'due'), str(b, 'due')).abs() <= 7 && (keyOf(str(x, 'name')).contains(n) || n.contains(keyOf(str(x, 'name')))))) add(b);
  }
  return sorted(out, (x, y) {
    final c = str(x, 'due').compareTo(str(y, 'due'));
    return c != 0 ? c : whole(y, 'paise').compareTo(whole(x, 'paise'));
  });
}

final _dayOnly = RegExp(r'^\d{4}-\d\d-\d\d$');

/// Adds a bill of your own, or changes or removes the one with the given id.
void myBill(Ledger l, Json x, int now) {
  final a = l.d['myBills'] as List, id = str(x, 'id');
  final Json b = id.isEmpty ? {'id': newId()} : a.cast<Json>().firstWhere((b) => b['id'] == id, orElse: () => throw const FormatException('no such bill'));
  if (yes(x, 'gone')) {
    b['gone'] = true;
  } else {
    final p = roundUp(real(x, 'amount') * 100), due = str(x, 'due'), n = str(x, 'name').trim();
    if (p <= 0 || p > 100000000000 || n.isEmpty || !_dayOnly.hasMatch(due)) throw const FormatException('bill');
    b.addAll({'name': n, 'paise': p, 'due': due, 'monthly': yes(x, 'monthly')});
  }
  if (id.isEmpty) a.add(b);
  Ledger.touch(b, now);
}

/// Payments that came about once a month for the last three months or more, at about the same amount.
List<Json> regularPayments(List<Payment> rows, String today) {
  final by = <String, List<Payment>>{}, out = <Json>[], first = dayOf(dayNumber(today) - 170);
  for (final r in rows) {
    if (!r.out || r.payee.isEmpty || r.day.compareTo(first) < 0 || groupOf(r.category) == 'transfer' || r.category.startsWith('Card bill')) continue;
    (by[keyOf(r.payee)] ??= []).add(r);
  }
  for (final MapEntry(key: k, value: found) in by.entries) {
    final l = sorted(found, (p, q) => q.day.compareTo(p.day)), used = <Payment>{};
    for (final a in l) {
      if (used.contains(a)) continue;
      final near = [for (final r in l) if (!used.contains(r) && (r.paise - a.paise).abs() * 100 <= a.paise * 12) r];
      var at = a, n = 1;
      used.add(a);
      for (final r in near) {
        final g = daysBetween(at.day, r.day);
        if (identical(r, a) || g < 26 || g > 36) continue;
        at = r;
        n++;
        used.add(r);
      }
      if (n < 3 || near.length > n + 1) continue;
      out.add({'name': a.payee, 'paise': a.paise, 'due': addMonths(a.day, 1, int.parse(a.day.substring(8))), 'account': a.account, 'src': 'seen', 'key': 'seen|$k|${a.paise ~/ 100}'});
    }
  }
  return out;
}
