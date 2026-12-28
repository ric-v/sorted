import 'dart:convert';

import 'categories.dart';
import 'finance_file.dart';
import 'json.dart';
import 'ledger.dart';
import 'statement.dart';
import 'transfers.dart';
import 'wording.dart';

// Turns a statement into rows for finance.json.

/// What an import did. [part] is what to add to the file, and [undo] takes it out again.
typedef Import = ({String part, String undo, int added, int known, double pay});

/// How ids of rows from statements read in the app start.
const statementId = 'st-';

/// Makes the rows of a statement for [account]. [file] is the data as it is now, so that nothing is added twice.
Import importOf(String file, Statement s, String account, bool card, Ledger l, int now) {
  final f = jsonDecode(file) as Json, all = (f['transactions'] as List).cast<Json>(), here = <String, List<Json>>{}, gone = <String, Json>{}, byRef = <String, List<Json>>{}, at = iso(now);
  bool kept(Json t) => str(t, 'status').isEmpty && str(t, 'duplicate_of').isEmpty;
  for (final t in all) {
    if (t['source'] == 'statement' && t['account'] == account) kept(t) ? (here['${t['date']} ${roundUp(real(t, 'amount') * 100)}'] ??= []).add(t) : gone[str(t, 'id')] = t;
    if (kept(t) && t['account'] != account && str(t, 'ref').isNotEmpty) (byRef['${t['ref']} ${roundUp(real(t, 'amount').abs() * 100)}'] ??= []).add(t);
  }
  final cats = {for (final c in (f['categories'] as List).cast<Json>()) c['name'], ...l.d['cats'] as List};
  final rows = <Json>[], changed = <Json>[], seen = <String, int>{}, hasCard = all.any((t) => '${t['account']}'.toLowerCase().contains('card')) || l.accounts.any((a) => a.toLowerCase().contains('card')) || card;
  final mine = ownNames(l);
  var known = 0;
  for (final r in s.rows) {
    final k = '${r.day} ${r.signed}';
    if (here[k]?.isNotEmpty ?? false) {
      here[k]!.removeLast();
      known++;
      continue;
    }
    final w = readWording(r.text, out: r.out!, card: card, names: s.names, printedRef: r.ref), n = seen[k] = (seen[k] ?? 0) + 1;
    // An older file may not have every category that the app knows.
    var c = newerCategories.contains(w.category) && !cats.contains(w.category) ? loose : w.category;
    if (!w.sure || c == loose) {
      final g = l.guess(w.payee, c);
      // What was learned from spending says nothing about money that came in.
      if (r.out! || groupOf(g) != 'everyday') c = g;
    }
    if (c == 'Card bill (itemised)' && !card && !hasCard) c = noDetails;
    // The same reference in two of your accounts is one transfer.
    final pair = w.ref.isEmpty || card ? null : byRef['${w.ref} ${r.paise}']?.where((t) => (real(t, 'amount') < 0) != r.out).firstOrNull;
    if (pair != null && !'${pair['account']}'.toLowerCase().contains('card')) {
      c = 'Own transfer';
      if (!w.sure || pair['category'] == loose || pair['category'] == 'Other money in') changed.add(_change(pair, c, now));
    }
    if (!card && (c == loose || c == 'Other money in') && isOwnName(w.payee, mine)) c = ownTransfer;
    rows.add({
      'id': '$statementId${_hash('$account|$k|$n')}', 'date': r.day, if (r.time.isNotEmpty) 'time': r.time, 'account': account, 'payee': shown(w.payee), 'amount': rupeesOf(r.signed), 'category': c, 'source': 'statement',
      if (w.ref.isNotEmpty) 'ref': w.ref, 'text': mask(r.text), 'updated_at': at,
    });
  }
  // Rows that were taken out before come back newer.
  for (final t in rows) {
    final old = gone[t['id']];
    if (old != null && stamp(str(old, 'updated_at')) >= stamp(at)) t['updated_at'] = iso(stamp(str(old, 'updated_at')) + 1000);
  }
  // With the card's own statement here, what the bank says about paying the bill is no longer the only sign of that spending.
  if (card) {
    for (final p in rows.where((t) => t['category'] == 'Card bill (itemised)')) {
      final t = all.where((t) => kept(t) && t['category'] == noDetails && t['source'] == 'statement' && !changed.any((c) => c['id'] == t['id']) && real(t, 'amount') == -real(p, 'amount') && (dayNumber(str(t, 'date')) - dayNumber(str(p, 'date'))).abs() <= 5).firstOrNull;
      if (t != null) changed.add(_change(t, 'Card bill (itemised)', now));
    }
  }
  final pay = card ? 0.0 : _salary(rows, [for (final t in all) if (t['account'] == account && kept(t)) t]);
  final a = (f['accounts'] as List).cast<Json>().where((a) => a['name'] == account).firstOrNull, end = DateTime.utc(int.parse(s.to.substring(0, 4)), int.parse(s.to.substring(5, 7)), int.parse(s.to.substring(8)), 18, 29).millisecondsSinceEpoch;
  Json file0(List<Json> t, Json account, [Json more = const {}]) => {'format': 'personal-finance', 'version': 1, 'part': true, 'updated_at': at, 'accounts': [account], 'categories': <dynamic>[], ...more, 'transactions': t};
  return (
    part: jsonEncode(
      file0([...rows, ...changed], {
        'name': account, 'type': card ? 'credit_card' : 'bank', if (s.last4.isNotEmpty) 'last4': s.last4, 'statements_from': s.from, 'statements_through': s.to,
        if (!card && s.closing != null && s.doubts.isEmpty) ...{'balance': rupeesOf(s.closing!), 'balance_as_of': iso(end < now ? end : now)},
      }),
    ),
    undo: jsonEncode(
      file0(
        [
          for (final t in rows) {...t, 'status': 'ignored', 'updated_at': iso(stamp(str(t, 'updated_at')) + 1000)},
          for (final t in changed) {...all.firstWhere((o) => o['id'] == t['id']), 'updated_at': iso(stamp(str(t, 'updated_at')) + 1000)},
        ],
        {'name': account, 'was': a == null ? <String, dynamic>{} : {for (final k in _dated) if (a[k] != null) k: a[k]}},
        {'was_full': str(f, 'last_full_month')},
      ),
    ),
    added: rows.length,
    known: known,
    pay: pay,
  );
}

/// The undo of an import with today's time, so that it also wins over a category you gave one of its payments since.
String undoAt(Import r, int now) {
  final f = jsonDecode(r.undo) as Json;
  for (final t in (f['transactions'] as List).cast<Json>()) {
    if (t['status'] == 'ignored') t['updated_at'] = iso(now + 2000);
  }
  return jsonEncode(f);
}

const _dated = ['last4', 'statements_from', 'statements_through', 'balance', 'balance_as_of'];

Json _change(Json t, String c, int now) => {...t, 'category': c, 'original_category': str(t, 'original_category', str(t, 'category')), 'updated_at': iso([now ~/ 1000 * 1000, stamp(str(t, 'updated_at')) + 1000].reduce((a, b) => a > b ? a : b))};

/// Finds the salary, which is the largest sum that one payer sends in most months, and marks it. Returns the latest one in rupees, or 0.
double _salary(List<Json> rows, List<Json> old) {
  double last(Iterable<Json> l) => l.isEmpty ? 0 : real(l.reduce((a, b) => str(b, 'date').compareTo(str(a, 'date')) >= 0 ? b : a), 'amount');
  final said = [...old, ...rows].where((t) => t['category'] == 'Salary');
  if (said.isNotEmpty) return last(said);
  final by = <String, List<Json>>{};
  for (final t in rows) {
    if (t['category'] == 'Other money in' && real(t, 'amount') >= 8000 && _regular.hasMatch(str(t, 'text'))) (by[keyOf(str(t, 'payee')).split(' ').take(2).join(' ')] ??= []).add(t);
  }
  Iterable<Json>? best;
  for (final l in by.values) {
    final months = {for (final t in l) str(t, 'date').substring(0, 7)}, sums = [for (final t in l) real(t, 'amount')]..sort(), mid = sums[sums.length ~/ 2], near = l.where((t) => real(t, 'amount') > mid * .6);
    if (months.length < 2 || l.length > months.length + 1 || near.length < months.length * .7) continue;
    if (best == null || mid > last(best)) best = near;
  }
  for (final t in best ?? const <Json>[]) {
    t['category'] = 'Salary';
  }
  return last(best ?? const []);
}

/// Employers pay by bank transfer, not by UPI.
final _regular = RegExp(r'neft|rtgs|\bach\b|nach|imps|\bift\b|transfer|\bbulk\b', caseSensitive: false);

String _hash(String s) {
  // Two halves, because numbers in a browser hold only 53 bits.
  var a = 0x811c9dc5, b = 0x1000193;
  for (final c in utf8.encode(s)) {
    a = (a ^ c) * 0x193 & 0xffffffff;
    b = (b + c) * 0x1f3 & 0xffffffff;
  }
  return '${a.toRadixString(16).padLeft(8, '0')}${b.toRadixString(16).padLeft(8, '0')}';
}

/// The rows and investments that reports added to [file] in this app, to carry over into another file. Null when there are none.
String? importedIn(String file) {
  final f = jsonDecode(file) as Json, rows = [for (final t in (f['transactions'] as List).cast<Json>()) if (str(t, 'id').startsWith(statementId)) t], names = {for (final t in rows) t['account']}, day = holdingsDay(f);
  final mine = (list(f, 'holdings') ?? const []).cast<Json>().any((h) => str(h, 'source').isNotEmpty);
  if (rows.isEmpty && !mine) return null;
  return jsonEncode({
    'format': 'personal-finance', 'version': 1, 'part': true, 'updated_at': str(f, 'updated_at'),
    'accounts': [for (final a in (f['accounts'] as List).cast<Json>()) if (names.contains(a['name'])) a],
    'categories': <dynamic>[], 'transactions': rows,
    // Investments of the other file stay when they are newer.
    if (mine) ...{'if_newer': true, 'sections': {for (final k in investSections) if (f[k] != null) k: f[k], 'holdings_day': day}},
  });
}

/// The parts of the file that investment reports change.
const investSections = ['holdings', 'holdings_as_of', 'holdings_history', 'realised_results', 'trading_months', 'tax_years'];

/// The latest day of anything in the list of holdings.
String holdingsDay(Json f) => (list(f, 'holdings') ?? const []).cast<Json>().map((h) => str(h, 'as_of')).fold('', (a, b) => b.compareTo(a) > 0 ? b : a);

/// Adds the account and its dates from a part of a file, and says up to which month everything is there.
void takePart(Json f, Json g) {
  final sections = map(g, 'sections');
  // An investment report was worked out against this device's data. Two waiting parts become one.
  if (sections != null && yes(f, 'part')) {
    f['sections'] = {...?map(f, 'sections'), ...sections};
  } else if (sections != null && !(yes(g, 'if_newer') && str(sections, 'holdings_day').compareTo(holdingsDay(f)) <= 0)) {
    for (final MapEntry(:key, :value) in sections.entries) {
      if (key != 'holdings_day') value == null ? f.remove(key) : f[key] = value;
    }
  }
  final accounts = f['accounts'] as List;
  for (final x in (g['accounts'] as List).cast<Json>()) {
    var a = accounts.cast<Json>().where((a) => a['name'] == x['name']).firstOrNull;
    final was = map(x, 'was');
    if (was != null) {
      for (final k in _dated) {
        a?.remove(k);
      }
      a?.addAll(was);
      continue;
    }
    if (a == null) accounts.add(a = <String, dynamic>{'name': x['name'], 'type': x['type']});
    if (str(x, 'last4').isNotEmpty) a['last4'] = x['last4'];
    final from = str(x, 'statements_from'), to = str(x, 'statements_through');
    if (from.isNotEmpty && (str(a, 'statements_from').isEmpty || from.compareTo(str(a, 'statements_from')) < 0)) a['statements_from'] = from;
    if (to.isNotEmpty && to.compareTo(str(a, 'statements_through')) > 0) a['statements_through'] = to;
    if (x['balance'] != null && stamp(str(x, 'balance_as_of')) > stamp(str(a, 'balance_as_of'))) a.addAll({'balance': x['balance'], 'balance_as_of': x['balance_as_of']});
  }
  if (g.containsKey('was_full')) {
    f['last_full_month'] = g['was_full'];
    return;
  }
  final ends = [for (final a in accounts.cast<Json>()) if (str(a, 'statements_through').isNotEmpty) str(a, 'statements_through')]..sort();
  if (ends.isEmpty) return;
  // An account you stopped using does not hold the others back.
  final end = ends.firstWhere((d) => daysBetween(ends.last, d) <= 100), month = dayOf(dayNumber(end) + 1).substring(0, 7), full = addMonths('$month-01', -1, 1).substring(0, 7);
  if (full.compareTo(str(f, 'last_full_month')) > 0) f['last_full_month'] = full;
}
