import 'categories.dart';
import 'json.dart';
import 'ledger.dart';
import 'rows.dart';

// Names that many different payments share, so they say nothing about what a payment was for.
final _shared = RegExp(
  r'^(upi|upi payment|payment|transfer|imps|neft|cash|atm|paytm|phonepe|gpay|google pay|bharatpe|razorpay|payu|cashfree|ezetap|pinelabs|(hdfc|icici|axis|kotak|idfc|yes|sbi|federal|canara|pnb|bob|union|indusind|rbl|au|idbi|indian|uco|iob|boi|bandhan)( first)?( bank)?|kerala|karnataka|maharashtra|telangana|bangalore|bengaluru|mumbai|chennai|hyderabad|money sent|unknown)$',
);
final _noise = RegExp(r'\b(mr|mrs|ms|dr|pvt|private|ltd|limited|llp|india)\b'), _spaces = RegExp(' +');

/// The part of a payee's name that identifies it, or an empty text when nothing does.
String similarName(String payee) {
  final at = payee.indexOf('@'), k = keyOf(at > 0 && !payee.trim().contains(' ') ? payee.substring(0, at) : payee), s = k.replaceAll(_noise, ' ').replaceAll(_spaces, ' ').trim();
  return _shared.hasMatch(k) || _shared.hasMatch(s) || s.replaceAll(' ', '').length < 3 ? '' : s;
}

/// Statements cut names short, so a long name also fits one that starts with it. Short ones must be equal: Swiggy is not Swiggy Instamart.
bool alike(String a, String b) {
  if (a.isEmpty || b.isEmpty) return false;
  if (a.replaceAll(' ', '') == b.replaceAll(' ', '')) return true;
  final (s, l) = a.length < b.length ? (a, b) : (b, a);
  return s.length >= 13 && l.startsWith(s);
}

/// One-off payments are single by nature, so they are not passed on.
bool spreads(String category) => category.isNotEmpty && category != loose && groupOf(category) != 'one_off';

Map<String, List> rawRows(Json? hist) => {for (final a in list(hist, 'rows') ?? const []) a[0] as String: a as List};

/// Gives the category of one payment to the uncategorised ones that look like it, and returns how many.
/// Call it after the payment itself has its category. What was done is kept in "auto" for the count, the list and the undo.
int applySimilar(Json? hist, Ledger l, Json dup, String id, int now) {
  l.d.remove('auto');
  var real = str(dup, id, id);
  if (real.startsWith('h:')) real = real.substring(2);
  final rows = allPayments(hist, l, dup), base = rows.where((r) => r.id == real).lastOrNull;
  if (base == null || !base.out || !spreads(base.category)) return 0;
  final n = similarName(base.payee), was = similarName(base.was);
  if (n.isEmpty && was.isEmpty) return 0;
  final seen = l.box('sorted'), payees = l.box('payees'), raw = rawRows(hist), alert = {for (final x in dup.entries) '${x.value}': x.key}, es = {for (final e in l.entries) e['id']: e}, done = <List<String>>[];
  for (final r in rows) {
    if (identical(r, base) || !r.out || r.category.isNotEmpty && r.category != loose) continue;
    final rid = r.fromFile ? 'h:${r.id}' : r.id;
    if (seen.containsKey(rid) || seen.containsKey(alert[r.id]) || payees[keyOf(r.payee)] == loose) continue;
    if (!r.fromFile && !yes(es[r.id], 'spending')) continue;
    final m = similarName(r.payee), o = similarName(r.was);
    if (!alike(m, n) && !alike(o, n) && !alike(m, was) && !alike(o, was)) continue;
    putCategory(l, raw[r.id], rid, base.category, now);
    done.add([rid, r.category]);
  }
  // New payments like it follow too, in guess().
  final pk = keyOf(base.payee);
  payees[pk] = base.category;
  l.box('exact').remove(pk);
  if (done.isNotEmpty) l.d['auto'] = <String, dynamic>{'of': id, 'payee': base.payee, 'cat': base.category, 'items': done, 'at': now};
  return done.length;
}

/// Gives a payment another category. [a] is its row when it is on a statement.
void putCategory(Ledger l, List? a, String id, String category, int now) {
  if (a == null) return l.edit(id, {'category': category}, false, now);
  final m = a.length > 6 ? a[6] as Json : null, x = map(l.box('hedits'), id), v = a[4] as int;
  final e = x != null && whole(x, 'ut') > whole(m, 'u') ? copyOf(x) : <String, dynamic>{'payee': a[3], 'note': str(m, 'n'), 'tags': ?m?['g'], 'split': ?m?['w']};
  l.edit(id, {...e, 'd': a[1], 'account': a[2], 'was': a[3], 'paise': v.abs(), 'out': v < 0, 'from': str(m, 'o', '${a[5]}'), 'u': whole(m, 'u'), 'category': category}, false, now);
}

/// Puts the last lot back as it was, unless a payment was changed again since. The one you tagged keeps its category.
void undoSimilarIn(Json? hist, Ledger l, Json dup, int now) {
  final a = map(l.d, 'auto');
  if (a == null) return;
  final old = {for (final x in a['items'] as List) x[0] as String: x[1] as String}, raw = rawRows(hist);
  for (final r in allPayments(hist, l, dup)) {
    final id = r.fromFile ? 'h:${r.id}' : r.id;
    if (old.containsKey(id) && r.category == a['cat']) putCategory(l, raw[r.id], id, old[id]!, now);
  }
  l.box('exact')[keyOf(str(a, 'payee'))] = true;
  l.d.remove('auto');
}
