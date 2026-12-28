import 'dart:convert';

import 'categories.dart';
import 'currency.dart';
import 'imports.dart' show takePart;
import 'json.dart';
import 'ledger.dart';

// Reads and writes finance.json, the one file that holds all finance data. The file's own guide and schema explain it.

bool isFinanceFile(Json f) => f['format'] == 'personal-finance';

void _need(Json f) {
  if (!isFinanceFile(f) || f['version'] != 1 || f['transactions'] is! List || f['categories'] is! List || f['accounts'] is! List) throw const FormatException('not a version 1 finance file');
}

/// A finance.json with nothing in it yet, for someone who starts new. [format] is docs/format.json, which holds the guide and the schema.
///
/// Its date is long ago, so that everything in a file you open later counts as newer.
String newFile(String format) {
  final f = <String, dynamic>{
    'format': 'personal-finance', 'version': 1, 'currency': 'INR', 'timezone': 'Asia/Kolkata', 'updated_at': '2000-01-01T00:00:00+00:00', 'last_full_month': '',
    'guide': (jsonDecode(format) as Json)['guide'], 'schema': (jsonDecode(format) as Json)['schema'],
    'accounts': [{'name': 'Cash', 'type': 'cash'}],
    'categories': [for (final c in startCategories) {'name': c, 'group': groupOf(c)}],
    'payee_categories': <String, dynamic>{}, 'budget': <dynamic>[], 'transactions': <dynamic>[],
  };
  f['checks'] = _checks(f);
  return _write(f);
}

/// Holds only what a statement adds.
bool isPart(String file) => yes(jsonDecode(file) as Json, 'part');

bool hasNoPayments(String file) => ((jsonDecode(file) as Json)['transactions'] as List?)?.isEmpty ?? true;

int _paise(Json t) => roundUp((t['amount'] as num) * 100);

/// Payments that live in this app. All others in the file are shown as history.
bool _ours(Json t) => str(t, 'id').startsWith('phone-');
List<Json> _objects(Json f, String k) => (f[k] as List).cast<Json>();

/// The history the screens read: one short row per payment, oldest first.
Json historyOf(Json f) {
  _need(f);
  final used = <String>[], rows = <List>[];
  for (final t in sorted(_objects(f, 'transactions'), (a, b) => str(a, 'date').compareTo(str(b, 'date')))) {
    final p = _paise(t);
    dayNumber(t['date'] as String);
    if (_ours(t)) continue;
    if (str(t, 'duplicate_of').isNotEmpty) {
      used.add(str(t, 'duplicate_of'));
      continue;
    }
    if (str(t, 'status').isNotEmpty) continue;
    final was = t['category'] as String, c = finer(was, t['payee'] as String, str(t, 'text'));
    final x = <String, dynamic>{
      if (c != was) 'o': was, // What you change for a payee is kept under the name in the file.
      for (final (k, from) in [('n', 'note'), ('o', 'original_category'), ('r', 'ref')])
        if (str(t, from).isNotEmpty) k: t[from],
      if (t['source'] != 'statement') 's': str(t, 'source'),
      if (_tags(t).isNotEmpty) 'g': _tags(t),
      'w': ?list(t, 'split'),
      if (stamp(str(t, 'updated_at')) > 0) 'u': stamp(str(t, 'updated_at')),
    };
    rows.add([t['id'], t['date'], t['account'], t['payee'], p, c, if (x.isNotEmpty) x]);
  }
  // Everything the planning pages may need, so that a new section in the file does not need a new app to be read.
  const not = {'transactions', 'schema', 'guide', 'checks', 'payee_categories', 'budget', 'plan', 'bills', 'settings', 'updated_at'};
  return {
    'v': 2,
    'more': {for (final x in f.entries) if (!not.contains(x.key)) x.key: x.value},
    'cats': [for (final c in _objects(f, 'categories')) if (c['group'] == 'everyday' || c['group'] == 'one_off') c['name']],
    'budget': [for (final b in (list(f, 'budget') ?? const []).cast<Json>()) {...b, 'u': stamp(str(b, 'updated_at'))}],
    'plan': map(f, 'plan') ?? <String, dynamic>{},
    'through': {for (final a in _objects(f, 'accounts')) if (str(a, 'statements_through').isNotEmpty) a['name'] as String: a['statements_through']},
    'full': str(f, 'last_full_month'),
    'used': used,
    'rows': rows,
    'learn': map(f, 'payee_categories') ?? <String, dynamic>{},
  };
}

/// Tags are a list in the file and one line of text in the app.
String _tags(Json t) => (list(t, 'tags') ?? const []).join(', ');

void _extras(Json t, Json e) {
  if (e.containsKey('tags')) {
    final a = [for (final s in str(e, 'tags').split(',')) if (s.trim().isNotEmpty) s.trim()];
    a.isEmpty ? t.remove('tags') : t['tags'] = a;
  }
  final split = list(e, 'split');
  if (split != null) split.isEmpty ? t.remove('split') : t['split'] = split;
}

typedef _Row = ({String id, String account, String ref, int day});

/// Finds the captured payments that are already on a statement.
class StatementIndex {
  StatementIndex(Json h) {
    final used = {...?list(h, 'used')};
    for (final a in h['rows'] as List) {
      final x = a.length > 6 ? a[6] as Json : null;
      if (used.contains(a[0]) || x != null && x.containsKey('s')) continue;
      (_by[_whole(a[4] as int)] ??= []).add((id: a[0] as String, account: a[2] as String, ref: str(x, 'r'), day: dayNumber(a[1] as String)));
      _ids.add(a[0] as String);
    }
  }
  final _by = <int, List<_Row>>{}, _ids = <String>{};

  /// Rows that can be a payment in another currency, whose amount in rupees was only a guess.
  Iterable<_Row> _about(int paise) => [for (final x in _by.entries) if (x.key.sign == paise.sign && nearGuess(paise.abs(), x.key.abs() * 100)) ...x.value];

  /// "HDFC Bank" of an alert without a number can be the statement of "HDFC Bank 1234".
  static bool _numberedAs(String a, String b) => b.length > a.length && b.startsWith('$a ') && int.tryParse(b.substring(a.length + 1)) != null;

  static int _whole(int p) => (p.abs() + 50) ~/ 100 * p.sign;

  /// Captured payment id to statement row id. Same reference, or same account and rupee amount with the statement dated 1 day before to 4 days after.
  Json match(Iterable<Json> entries) {
    final es = sorted(entries.where((e) => e['status'] != 'ignored'), (a, b) {
      final x = str(a, 'ref').isEmpty, y = str(b, 'ref').isEmpty;
      return x != y ? (x ? 1 : -1) : whole(a, 'at').compareTo(whole(b, 'at'));
    });
    final out = <String, dynamic>{for (final e in es) if (_ids.contains(e['dup'])) e['id'] as String: e['dup']}, used = {...out.values};
    for (final e in es) {
      if (out.containsKey(e['id']) || yes(e, 'nodup')) continue;
      final ref = str(e, 'ref'), acct = str(e, 'account'), day = dayNumber(dayAt(whole(e, 'at')));
      String? best;
      var score = 1 << 30;
      for (final r in str(e, 'fx').isNotEmpty ? _about(yes(e, 'out') ? -whole(e, 'paise') : whole(e, 'paise')) : _by[_whole(yes(e, 'out') ? -whole(e, 'paise') : whole(e, 'paise'))] ?? const <_Row>[]) {
        if (used.contains(r.id)) continue;
        final both = ref.isNotEmpty && r.ref.isNotEmpty, gap = r.day - day;
        if (both ? ref != r.ref : !(acct.isEmpty || acct == r.account || str(e, 'no').isEmpty && _numberedAs(acct, r.account)) || gap < -1 || gap > 4) continue;
        final s = (both ? 0 : 1000000) + gap.abs();
        if (s < score) {
          best = r.id;
          score = s;
        }
      }
      if (best == null) continue;
      used.add(best);
      out[e['id'] as String] = best;
    }
    return out;
  }
}

/// Takes in payments of this app from the file: those this device does not have, and those changed elsewhere since.
void _pull(Json f, Ledger l) {
  final have = {for (final e in l.entries) e['id'] as String: e};
  for (final t in _objects(f, 'transactions')) {
    if (!_ours(t)) continue;
    final id = str(t, 'id').substring(6), c = t['category'] as String, g = groupOf(c), p = _paise(t), ut = stamp(str(t, 'updated_at')), known = have[id];
    if (known != null && ut <= whole(known, 'ut')) continue;
    final day = dayOf(dayNumber(t['date'] as String)), clock = DateTime.tryParse('$day ${str(t, 'time').isEmpty ? '12:00' : t['time']}');
    if (clock == null) throw const FormatException('date');
    var at = clock.millisecondsSinceEpoch;
    final was = str(known, 'dup'), e = known ?? <String, dynamic>{'id': id, 'text': str(t, 'text'), 'src': <dynamic>[], 'payee': '', if (t['source'] == 'logged') 'manual': true};
    if (known == null) {
      (l.d['entries'] as List).add(e);
    } else if (at ~/ 60000 == whole(e, 'at') ~/ 60000) {
      at = whole(e, 'at');
    }
    if (t['payee'] != shown(str(e, 'payee'))) e['payee'] = t['payee'];
    e.addAll({
      'at': at, 'paise': p.abs(), 'out': p < 0, 'account': t['account'], 'ref': str(t, 'ref'), 'category': c, 'note': str(t, 'note'), 'spending': p < 0 && (g == 'everyday' || g == 'one_off'), 'ut': ut, 'dup': str(t, 'duplicate_of'),
      'status': t['status'] == 'ignored' ? 'ignored' : str(t, 'missing').contains('is this a payment') ? 'unsure' : 'ok',
    });
    setOrDrop(e, 'first', str(t, 'original_category'));
    setOrDrop(e, 'fx', str(t, 'foreign_amount'));
    if (e.containsKey('tags') || _tags(t).isNotEmpty) e['tags'] = _tags(t);
    list(t, 'split') == null ? e.remove('split') : e['split'] = t['split'];
    if (was.isNotEmpty && str(e, 'dup').isEmpty) e['nodup'] = true;
  }
}

final _digits = RegExp(r'\d{7,}'), _links = RegExp(r'https?:\S*', caseSensitive: false), _masks = RegExp(r'[X*]{3,}\d*'), _numbers = RegExp(r'\d{4,}'), _apart = RegExp(r'\d[\d ]{2,}\d'), _gaps = RegExp(r'\s+');

/// A payee as saved: a UPI address can be a phone number.
String shown(String payee) => payee.replaceAll(_digits, '#');

/// Alert wording without links, account numbers or phone numbers, as in the rest of the file.
String mask(String t) => t.replaceAll(_links, '').replaceAll(_masks, '#').replaceAll(_numbers, '#').replaceAll(_apart, '#').replaceAll(_gaps, ' ').trim();

void _category(Json t, String c) {
  final first = str(t, 'original_category').isEmpty ? str(t, 'category') : str(t, 'original_category');
  t['category'] = c;
  setOrDrop(t, 'original_category', first == c ? '' : first);
}

/// The app's own words for money in and card bills, in the file's words.
String _fileCategory(Json e, String c) {
  if (c == 'Money in') return 'Other money in';
  if (c == 'Card bill') return 'Card bill (itemised)';
  if (!yes(e, 'spending') && (c.isEmpty || groupOf(c) == 'everyday')) return yes(e, 'out') ? 'Own transfer' : 'Other money in';
  return c;
}

/// Merges this device's payments and edits into the latest file, and the file's newer changes into the ledger. For the same row the newer updated_at wins.
///
/// Sections, rows and fields the app does not use stay as they were. Returns null when the file needs no change.
/// [loaded] is a version made elsewhere whose changes are not in the latest file yet.
String? mergeFile(String latest, String? loaded, Ledger l, int now) {
  final f = jsonDecode(latest) as Json;
  _need(f);
  final before = _body(f), changed = str(f, 'updated_at');
  // This device's own saves say nothing new about the sections, so they do not count here.
  if (changed != str(l.d, 'wroteAt') && stamp(changed) >= whole(l.d, 'sectionsAt')) l.d['sectionsAt'] = stamp(changed);
  if (loaded != null) {
    final g = jsonDecode(loaded) as Json;
    historyOf(g);
    _take(f, g, l);
  }
  _prefs(f, l);
  readLooks(l.box('prefs'));
  _pull(f, l);
  final dup = StatementIndex(historyOf(f)).match(l.entries), he = l.box('hedits'), hr = l.box('hrules'), ha = l.box('hruleAt'), rows = {for (final t in _objects(f, 'transactions')) t['id'] as String: t};
  for (final t in rows.values) {
    if (_ours(t)) continue;
    final x = map(he, 'h:${t['id']}'), ut = stamp(str(t, 'updated_at'));
    if (x != null) {
      if (whole(x, 'ut') <= ut) continue;
      if (str(x, 'category').isNotEmpty) _category(t, str(x, 'category'));
      if (str(x, 'payee').isNotEmpty) t['payee'] = x['payee'];
      setOrDrop(t, 'note', str(x, 'note'));
      _extras(t, x);
      t['updated_at'] = iso(whole(x, 'ut'));
      continue;
    }
    if (hr.isEmpty) continue;
    final from = str(t, 'original_category').isEmpty ? str(t, 'category') : str(t, 'original_category'), k = '${keyOf(str(t, 'payee'))}|$from';
    if (hr.containsKey(k) && whole(ha, k) > ut && hr[k] != t['category']) {
      _category(t, str(hr, k));
      t['updated_at'] = iso(whole(ha, k));
    }
  }
  for (final e in l.entries) {
    final id = 'phone-${e['id']}', gone = e['status'] == 'ignored', row = str(dup, str(e, 'id')), found = row.isNotEmpty && row != e['dup'], old = rows[id];
    if (found) {
      e['dup'] = row;
      Ledger.touch(e, now);
    }
    if (old != null && stamp(str(old, 'updated_at')) >= whole(e, 'ut')) continue;
    var miss = Ledger.missing(e), c = _fileCategory(e, str(e, 'category'));
    final acct = str(e, 'account');
    if (gone) {
      if (old == null && acct.isEmpty) continue; // Never was a payment, and never reached the file.
      if (c.isEmpty) c = 'To confirm';
    } else if (acct.isEmpty && miss.isEmpty) {
      miss = 'account';
    }
    final t = rows[id] = old ?? <String, dynamic>{'id': id};
    t.addAll({
      'date': dayAt(whole(e, 'at')), 'time': timeAt(whole(e, 'at')), 'account': acct, 'payee': shown(str(e, 'payee')), 'amount': rupeesOf((yes(e, 'out') ? -1 : 1) * whole(e, 'paise')), 'category': c,
      'source': yes(e, 'manual') ? 'logged' : 'phone', 'updated_at': iso(whole(e, 'ut')),
    });
    final first = str(e, 'first').isEmpty ? '' : _fileCategory(e, str(e, 'first'));
    setOrDrop(t, 'original_category', first == c ? '' : first);
    setOrDrop(t, 'ref', str(e, 'ref'));
    setOrDrop(t, 'text', mask(str(e, 'text')));
    setOrDrop(t, 'foreign_amount', str(e, 'fx'));
    setOrDrop(t, 'note', str(e, 'note'));
    setOrDrop(t, 'status', gone ? 'ignored' : miss.isEmpty ? '' : 'needs detail');
    setOrDrop(t, 'missing', gone ? '' : miss);
    setOrDrop(t, 'duplicate_of', row);
    _extras(t, e);
    // What you chose for the alert also counts for the statement row that replaces it.
    final mine = yes(e, 'edited') || yes(e, 'manual');
    if (found && (mine || c == 'Own transfer')) {
      final s = rows[row]!, was = jsonEncode(s), own = he.containsKey('h:$row');
      if (!own && carries(str(e, 'category'), str(s, 'category'), mine, yes(e, 'spending'))) _category(s, c);
      if (mine && str(e, 'note').isNotEmpty && str(s, 'note').isEmpty) s['note'] = e['note'];
      if (mine && list(s, 'tags') == null && list(s, 'split') == null && !own) _extras(s, e);
      if (jsonEncode(s) != was) s['updated_at'] = iso([whole(e, 'ut'), stamp(str(s, 'updated_at')) + 1000].reduce((a, b) => a > b ? a : b));
    }
  }
  _limits(f, l);
  _balances(f, l);
  _bills(f, l);
  _prefs(f, l);
  final cats = f['categories'] as List, accounts = f['accounts'] as List;
  final knownCats = {for (final c in cats) c['name']}, knownAccounts = {for (final a in accounts) a['name']};
  for (final c in l.d['cats'] as List) {
    if (knownCats.add(c)) cats.add(<String, dynamic>{'name': c, 'group': groupOf('$c')});
  }
  for (final c in cats.cast<Json>()) {
    if (ownLook('${c['name']}')?.containsKey('oneOff') ?? false) c['group'] = groupOf('${c['name']}');
  }
  for (final a in l.accounts) {
    if (knownAccounts.add(a)) accounts.add(<String, dynamic>{'name': a, 'type': _kindOf(a)});
  }
  f['transactions'] = sorted(rows.values, (a, b) => str(a, 'date').compareTo(str(b, 'date')));
  for (final t in rows.values) {
    final a = t['account'] as String, c = t['category'] as String;
    if (a.isNotEmpty && knownAccounts.add(a)) accounts.add(<String, dynamic>{'name': a, 'type': _kindOf(a)});
    if (c.isNotEmpty && knownCats.add(c)) cats.add(<String, dynamic>{'name': c, 'group': groupOf(c)});
  }
  // The digits go along, so that another phone tells the accounts apart too.
  for (final a in accounts.cast<Json>()) {
    final n = list(l.box('numbers'), str(a, 'name'));
    if (n != null && n.isNotEmpty && '${a['numbers']}' != '$n' && !(n.length == 1 && n.single == a['last4'])) a['numbers'] = [...n];
  }
  if (l.box('joined').isNotEmpty) {
    final used = {for (final t in rows.values) t['account']};
    accounts.removeWhere((a) => l.box('joined').containsKey((a as Json)['name']) && !used.contains(a['name']));
  }
  l.d['full'] = true;
  if (_body(f) == before) return null;
  l.d['wroteAt'] = iso(now);
  f['checks'] = _checks(f);
  f['updated_at'] = iso(now);
  return _write(f);
}

String _kindOf(String account) => account == 'Cash' ? 'cash' : account.contains('card') ? 'credit_card' : 'bank';

/// Choices made on the planning pages, both ways by the newer updated_at.
void _prefs(Json f, Ledger l) {
  final a = list(f, 'settings'), p = l.box('prefs'), seen = <String>{}, out = <Json>[];
  for (final t in (a ?? const []).cast<Json>()) {
    final id = str(t, 'id'), ut = stamp(str(t, 'updated_at'));
    if (id.isEmpty || !seen.add(id)) continue;
    if (map(p, id) == null || ut > whole(map(p, id), 'ut')) p[id] = <String, dynamic>{'value': t['value'], 'ut': ut};
    final x = map(p, id)!;
    if (ut < whole(x, 'ut')) t.addAll({'value': x['value'], 'updated_at': iso(whole(x, 'ut'))});
    out.add(t);
  }
  for (final MapEntry(key: id, value: x) in p.entries) {
    if (!seen.contains(id)) out.add({'id': id, 'value': x['value'], 'updated_at': iso(whole(x as Json, 'ut'))});
  }
  if (out.isNotEmpty || a != null) f['settings'] = out;
}

/// Bills you added, both ways by the newer updated_at, and bills announced by banks, for others to read.
void _bills(Json f, Ledger l) {
  final a = list(f, 'bills'), mine = l.d['myBills'] as List, said = (l.d['bills'] as List).cast<Json>(), out = <Json>[], have = {for (final b in mine.cast<Json>()) 'phone-bill-${b['id']}': b}, known = {for (final b in said) _announced(b)}, seen = <String>{};
  for (final t in (a ?? const []).cast<Json>()) {
    final id = str(t, 'id');
    if (t['source'] == 'alert') {
      if (!known.contains(id)) out.add(t);
      continue;
    }
    if (!id.startsWith('phone-bill-')) {
      out.add(t);
      continue;
    }
    var b = have[id];
    final ut = stamp(str(t, 'updated_at'));
    if (b == null) mine.add(have[id] = b = <String, dynamic>{'id': id.substring(11)});
    if (!b.containsKey('ut') || ut > whole(b, 'ut')) b.addAll({'name': t['name'], 'paise': _paise(t), 'due': t['due'], 'monthly': yes(t, 'monthly'), 'gone': t['status'] == 'ignored', 'ut': ut});
    seen.add(id);
    out.add(_billRow(t, b));
  }
  for (final b in have.entries) {
    if (!seen.contains(b.key)) out.add(_billRow({'id': b.key}, b.value));
  }
  for (final b in said) {
    out.add({'id': _announced(b), 'name': b['name'], 'account': b['account'], 'amount': rupeesOf(whole(b, 'paise')), 'due': b['due'], 'source': 'alert', 'updated_at': '${b['at']}T00:00:00+00:00'});
  }
  if (out.isNotEmpty || a != null) f['bills'] = out;
}

String _announced(Json b) => 'alert-${keyOf(str(b, 'name')).replaceAll(' ', '-')}-${b['due']}';
Json _billRow(Json t, Json b) {
  t.addAll({'name': b['name'], 'amount': rupeesOf(whole(b, 'paise')), 'due': b['due'], 'monthly': yes(b, 'monthly'), 'source': 'logged', 'updated_at': iso(whole(b, 'ut'))});
  setOrDrop(t, 'status', yes(b, 'gone') ? 'ignored' : '');
  return t;
}

/// Bank balances from alerts, with the time each was true. Card limits stay on the device.
void _balances(Json f, Ledger l) {
  for (final x in _objects(f, 'accounts')) {
    final m = map(l.box('balances'), str(x, 'name'));
    if (m == null || x['type'] == 'credit_card' || stamp(str(x, 'balance_as_of')) >= whole(m, 'at') ~/ 1000 * 1000) continue;
    x.addAll({'balance': rupeesOf(whole(m, 'paise')), 'balance_as_of': iso(whole(m, 'at'))});
  }
}

/// Limits changed on this device, by the same rule as rows: the newer updated_at wins.
void _limits(Json f, Ledger l) {
  final mine = l.box('limits');
  if (mine.isEmpty) return;
  final b = (f['budget'] ??= <dynamic>[]) as List;
  for (final MapEntry(key: line, value: v) in mine.entries) {
    final x = v as Json;
    var row = b.cast<Json>().where((r) => r['category'] == line).lastOrNull;
    if (row != null && stamp(str(row, 'updated_at')) >= whole(x, 'ut')) continue;
    if (row == null) b.add(row = <String, dynamic>{'category': line, 'now': x['now'], 'note': ''});
    row.addAll({'limit': x['limit'], 'updated_at': iso(whole(x, 'ut'))});
  }
}

/// Adds a loaded file to the latest one: its new rows, its newer rows, and its sections unless they are older than the ones here.
void _take(Json f, Json g, Ledger l) {
  final at = stamp(str(g, 'updated_at')), newer = at >= whole(l.d, 'sectionsAt'), a = f['transactions'] as List, where = {for (final (i, t) in a.indexed) t['id']: i};
  for (final t in _objects(g, 'transactions')) {
    final k = where[t['id']];
    if (k == null) {
      a.add(t);
      continue;
    }
    final x = stamp(str(a[k] as Json, 'updated_at')), y = stamp(str(t, 'updated_at'));
    if (y > x || y == x && newer && !yes(g, 'part')) a[k] = t;
  }
  // A statement only adds. Of the sections, only an investment report changes some.
  if (yes(g, 'part')) {
    if (g['sections'] != null && at > whole(l.d, 'sectionsAt')) l.d['sectionsAt'] = at;
    return takePart(f, g);
  }
  if (!newer) return;
  for (final x in g.entries) {
    if (x.key != 'transactions' && x.key != 'checks' && x.key != 'updated_at') f[x.key] = x.value;
  }
  l.d['sectionsAt'] = at;
}

/// Everything but the totals and the time, to see whether a save is needed.
String _body(Json f) => jsonEncode({for (final x in f.entries) if (x.key != 'checks' && x.key != 'updated_at') x.key: x.value});

Json _checks(Json f) {
  final everyday = {for (final c in _objects(f, 'categories')) if (c['group'] == 'everyday') c['name']}, months = <String, int>{};
  var sum = 0;
  for (final t in _objects(f, 'transactions')) {
    final p = _paise(t);
    sum += p;
    if (!everyday.contains(t['category']) || str(t, 'duplicate_of').isNotEmpty || str(t, 'status').isNotEmpty) continue;
    final k = str(t, 'date').substring(0, 7);
    months[k] = (months[k] ?? 0) - p;
  }
  return {'transactions': (f['transactions'] as List).length, 'sum_of_amounts': rupeesOf(sum), 'everyday_spending_by_month': {for (final k in months.keys.toList()..sort()) k: rupeesOf(months[k]!)}};
}

/// One record per line, so the file can be read by eye and by line tools.
String _write(Json f) {
  String value(MapEntry<String, dynamic> x) => switch (x.value) {
    final List a when a.isNotEmpty => '[\n  ${a.map(jsonEncode).join(',\n  ')}\n ]',
    final Map m when x.key == 'guide' || x.key == 'plan' => const JsonEncoder.withIndent('  ').convert(m),
    _ => jsonEncode(x.value),
  };
  return '{\n${f.entries.map((x) => ' ${jsonEncode(x.key)}: ${value(x)}').join(',\n')}\n}\n';
}
