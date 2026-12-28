import 'categories.dart';
import 'json.dart';
import 'ledger.dart';
import 'rows.dart';
import 'similar.dart';
import 'wording.dart' show isHolder;

// Money that moves between your own accounts is neither spending nor income. This finds it, and keeps what you said about it.

const ownTransfer = 'Own transfer';

/// What you answered, in the settings of the file: your own names and UPI IDs, and what is no transfer between your accounts.
const ownNamesPref = 'ownNames', notOwnPref = 'notOwn';

/// A payment, with what tells whether it went to yourself.
typedef Move = ({String id, String day, int paise, bool out, String account, String payee, String ref, String category});

/// Both sides of one transfer. [sure] when the bank gave them the same reference.
typedef OwnPair = ({Move out, Move into, bool sure});

List<String> _texts(dynamic v) => [for (final x in v is List ? v : const []) '$x'];
List<String> ownNames(Ledger l) => _texts(l.prefOf(ownNamesPref));

/// A name is only worth remembering when it says who it is. A phone number does not go into the file.
bool canBeOwnName(String s) => s.trim().length <= 60 && !RegExp(r'\d{7}').hasMatch(s) && _name(s).isNotEmpty;

final _vague = RegExp(r'^(money in|money received|unknown payee|cash withdrawal|bank charges|own transfer|self|savings?( account)?|(from|to) .*\b(account|bank)|#.*)$');
String _name(String payee) {
  final n = similarName(payee);
  return _vague.hasMatch(n) || _vague.hasMatch(keyOf(payee)) ? '' : n;
}

/// True when a payee is one of your own names or UPI IDs.
bool isOwnName(String payee, List<String> names) {
  final n = _name(payee);
  return n.isNotEmpty && (names.any((x) => alike(n, similarName(x))) || isHolder(payee, names));
}

String _hash(String s) => s.codeUnits.fold(0x811c9dc5, (h, c) => ((h ^ c) * 0x01000193) & 0xffffffff).toRadixString(16);

/// The same for an alert and for the statement row that replaces it.
String moveKey(Move m) => _hash('${m.day}|${m.paise}|${m.out}|${m.account}');
String pairKey(Move out, Move into) => _hash('${moveKey(out)}|${moveKey(into)}');
Set<String> notOwn(dynamic pref) => _texts(pref).toSet();

bool _bank(Move m) => m.account.isNotEmpty && m.account != 'Cash' && !m.account.toLowerCase().contains('card');

/// Nothing better is known about it yet, so it can still turn out to be a transfer.
bool _open(Move m) => _bank(m) && (m.out ? const ['', loose, 'To confirm'] : const ['Money in', 'Other money in']).contains(m.category) && m.payee != 'Cash withdrawal';

/// Money that left one of your accounts and reached another one. Each payment is used once, the closest first.
///
/// [no] has the keys of those you said no to.
List<OwnPair> pairsIn(Iterable<Move> all, Set<String> no) {
  final into = <int, List<Move>>{}, found = <(int, OwnPair)>[], open = [for (final m in all) if (_open(m) && !no.contains(moveKey(m))) m];
  for (final m in open) {
    if (!m.out) (into[m.paise] ??= []).add(m);
  }
  for (final o in open) {
    if (!o.out) continue;
    for (final i in into[o.paise] ?? const <Move>[]) {
      if (i.account == o.account || no.contains(pairKey(o, i))) continue;
      final gap = dayNumber(i.day) - dayNumber(o.day), both = o.ref.length > 11 && i.ref.length > 11;
      if (gap < -1 || gap > 3 || both && o.ref != i.ref) continue;
      final a = _name(o.payee), b = _name(i.payee), same = a.isNotEmpty && b.isNotEmpty && _shareWord(a, b), other = a.isNotEmpty && b.isNotEmpty && !same;
      // Paying one person and getting the same sum from another is common, more so with small sums.
      if (!both && !same && (o.paise < 50000 || other && (gap != 0 || o.paise < 100000))) continue;
      found.add((both ? 0 : gap.abs() * 10 + (same ? 1 : other ? 9 : 5), (out: o, into: i, sure: both)));
    }
  }
  final used = <String>{};
  return [
    for (final (_, p) in sorted(found, (a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : b.$2.out.day.compareTo(a.$2.out.day)))
      if (!used.contains(p.out.id) && !used.contains(p.into.id) && used.add(p.out.id) && used.add(p.into.id)) p,
  ];
}

bool _shareWord(String a, String b) {
  final x = a.split(' ');
  return b.split(' ').any((w) => w.length > 2 && x.contains(w));
}

List<Move> _moves(Json? hist, Ledger l, Json dup) => [
  for (final p in allPayments(hist, l, dup))
    (id: p.fromFile ? 'h:${p.id}' : p.id, day: p.day, paise: p.paise, out: p.out, account: p.account, payee: p.payee, ref: p.ref, category: p.category),
];

/// Changes the category of a payment, and gives back what it was: id, category, whether it counted.
List<Object> _turn(Map<String, List> raw, Ledger l, String id, String was, String category, bool spending, int now) {
  final e = l.entry(id);
  if (e == null) {
    final a = id.startsWith('h:') ? raw[id.substring(2)] : null;
    if (a != null) putCategory(l, a, id, category, now);
    return [id, was, false];
  }
  final old = [id, str(e, 'category'), yes(e, 'spending')];
  if (!e.containsKey('first') && str(e, 'category').isNotEmpty) e['first'] = e['category'];
  e.addAll({'category': category, 'spending': spending});
  if (e['status'] == 'unsure') e['status'] = 'ok';
  Ledger.touch(e, now);
  return old;
}

/// Marks what is surely a transfer between your accounts: one with your own name, or both sides with the same reference. Returns what changed.
List<List<Object>> settleOwn(Json? hist, Ledger l, Json dup, int now) {
  final no = notOwn(l.prefOf(notOwnPref)), names = ownNames(l), all = _moves(hist, l, dup), ids = <String>{}, raw = rawRows(hist), was = {for (final m in all) m.id: m.category};
  if (names.isNotEmpty) ids.addAll([for (final m in all) if (_open(m) && !no.contains(moveKey(m)) && isOwnName(m.payee, names)) m.id]);
  for (final p in pairsIn(all, no)) {
    if (p.sure || ids.contains(p.out.id) || ids.contains(p.into.id)) ids.addAll([p.out.id, p.into.id]);
  }
  return [for (final id in ids) _turn(raw, l, id, was[id]!, ownTransfer, false, now)];
}

/// Takes [name] as your own, or no longer.
void _keepName(Ledger l, String name, bool on, int now) {
  final n = similarName(name), had = ownNames(l), rest = [for (final x in had) if (!alike(n, similarName(x))) x];
  if (on ? !canBeOwnName(name) || rest.length < had.length : rest.length == had.length) return;
  l.pref(ownNamesPref, [...rest.skip(on && rest.length > 19 ? rest.length - 19 : 0), if (on) name.trim()], now);
}

void _refuse(Ledger l, Iterable<String> keys, int now) {
  final old = _texts(l.prefOf(notOwnPref)), all = {...old, ...keys}.toList();
  // A setting holds at most 2,000 letters.
  l.pref(notOwnPref, all.sublist(all.length > 150 ? all.length - 150 : 0), now);
}

/// Says that payments are transfers between your own accounts, or are not. The other side goes along. With a [name], payments with that name follow, now and later.
///
/// Returns how many others changed. What was done is kept in "own", for the undo.
int markOwn(Json? hist, Ledger l, Json dup, List<String> ids, bool on, String name, int now) {
  final all = _moves(hist, l, dup), by = {for (final m in all) m.id: m}, had = l.prefOf(ownNamesPref), refused = l.prefOf(notOwnPref), raw = rawRows(hist), these = {...ids}, done = <List<Object>>[];
  if (on) {
    final no = notOwn(refused), taken = {for (final id in ids) if (by[id] case final m?) moveKey(m)};
    if (no.any(taken.contains)) l.pref(notOwnPref, [for (final x in no) if (!taken.contains(x)) x], now);
    // A payment you had given a category can have its other side here too.
    final as = [for (final m in all) ids.contains(m.id) ? (id: m.id, day: m.day, paise: m.paise, out: m.out, account: m.account, payee: m.payee, ref: m.ref, category: m.out ? '' : 'Money in') : m];
    for (final p in pairsIn(as, no.difference(taken))) {
      if (ids.contains(p.out.id) || ids.contains(p.into.id)) these.addAll([p.out.id, p.into.id]);
    }
    done.addAll([for (final id in these) if (by.containsKey(id) || l.entry(id) != null) _turn(raw, l, id, by[id]?.category ?? '', ownTransfer, false, now)]);
    if (name.isNotEmpty) {
      _keepName(l, name, true, now);
      done.addAll(settleOwn(hist, l, dup, now));
    }
  } else {
    for (final m in [for (final id in ids) ?by[id]]) {
      final o = [for (final x in all) if (x.category == ownTransfer && x.out != m.out && x.paise == m.paise && x.account != m.account && (dayNumber(x.day) - dayNumber(m.day)).abs() <= 3 && !these.contains(x.id) && _before(raw, l, x) != ownTransfer) x];
      if (o.isNotEmpty) these.add(sorted(o, (a, b) => (dayNumber(a.day) - dayNumber(m.day)).abs() - (dayNumber(b.day) - dayNumber(m.day)).abs()).first.id);
    }
    if (name.isNotEmpty) _keepName(l, name, false, now);
    if (ids.isNotEmpty) _refuse(l, [for (final id in these) if (by[id] case final m?) moveKey(m)], now);
    for (final m in [for (final id in these) ?by[id]]) {
      final was = _before(raw, l, m), file = m.id.startsWith('h:'), c = was.isEmpty || was == ownTransfer ? (m.out ? (file ? loose : '') : (file ? 'Other money in' : 'Money in')) : was;
      done.add(_turn(raw, l, m.id, m.category, c, m.out, now));
    }
  }
  l.d['own'] = <String, dynamic>{'items': done, 'names': had, 'not': refused};
  return done.length - ids.length;
}

/// What a payment was before it became a transfer.
String _before(Map<String, List> raw, Ledger l, Move m) {
  final e = l.entry(m.id);
  if (e != null) return str(e, 'first');
  final a = raw[m.id.substring(2)], x = a != null && a.length > 6 ? a[6] as Json : null;
  return a == null ? '' : str(x, 'o', '${a[5]}');
}

/// Two payments of the same sum have nothing to do with each other.
void refusePair(Json? hist, Ledger l, Json dup, String out, String into, int now) {
  final by = {for (final m in _moves(hist, l, dup)) m.id: m};
  if (by[out] != null && by[into] != null) _refuse(l, [pairKey(by[out]!, by[into]!)], now);
}

/// Puts everything back as it was before the last [markOwn].
void undoOwn(Json? hist, Ledger l, int now) {
  final o = map(l.d, 'own');
  if (o == null) return;
  final raw = rawRows(hist);
  for (final x in (o['items'] as List).cast<List>().reversed) {
    _turn(raw, l, x[0] as String, '', x[1] as String, x[2] as bool, now);
  }
  for (final (k, v) in [(ownNamesPref, o['names']), (notOwnPref, o['not'])]) {
    if ('${l.prefOf(k)}' != '$v') l.pref(k, v ?? const [], now);
  }
  l.d.remove('own');
}
