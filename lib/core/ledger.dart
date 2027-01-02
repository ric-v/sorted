import 'dart:convert';
import 'dart:math';

import 'banks.dart';
import 'categories.dart';
import 'json.dart';
import 'missing.dart' show joinMarks;
import 'parser.dart';
import 'similar.dart';

const _minute = 60000;
final _other = RegExp('[^a-z0-9@]+');

/// Mail apps. An email can come long after the SMS about the same payment.
final _mail = RegExp(r'android\.gm$|mail|outlook');

/// A name without case, signs or spacing, to compare names by.
String keyOf(String s) => s.toLowerCase().replaceAll(_other, ' ').trim();

final _random = Random.secure();
String newId() => [for (var i = 0; i < 11; i++) _random.nextInt(16).toRadixString(16)].join();

/// All captured payments, edits and settings on this device.
class Ledger {
  Ledger([String? json]) : d = json == null || json.isEmpty ? {} : jsonDecode(json) as Json {
    const maps = ['sources', 'payees', 'hidden', 'stats', 'learn', 'hedits', 'hrules', 'hruleAt', 'limits', 'sorted', 'remind', 'warned', 'balances', 'billsOff', 'billsPaid', 'sms', 'receipts', 'home', 'exact', 'prefs', 'salary', 'nudged', 'numbers', 'joined', 'marks', 'gapsOff'];
    for (final k in maps) {
      d[k] ??= <String, dynamic>{};
    }
    for (final k in ['entries', 'bills', 'myBills', 'cats']) {
      d[k] ??= <dynamic>[];
    }
    const on = {'bills': true, 'ask': true, 'limits': true, 'week': true, 'payday': true, 'shared': true, 'newBill': true, 'renew': true, 'ahead': true, 'tax': true, 'meter': true, 'homeShare': true, 'homeBill': true, 'homeMonth': true, 'on': true, 'h': 22, 'm': 0};
    on.forEach((k, v) => box('remind').putIfAbsent(k, () => v));
    // Older ledgers have no change times.
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final e in [...entries, ...box('hedits').values.cast<Json>()]) {
      if (!e.containsKey('ut')) touch(e, now);
    }
    for (final k in box('hrules').keys) {
      box('hruleAt').putIfAbsent(k, () => now ~/ 1000 * 1000);
    }
  }

  final Json d;

  Json box(String k) => d[k] as Json;
  Iterable<Json> get entries => (d['entries'] as List).cast<Json>();
  List<String> get accounts => {..._names(d['accounts']), ..._names(prefOf('accounts'))}.toList();
  /// SMS sender names that you said are from your bank, with the bank of each.
  Map<String, String> get senders => {if (prefOf('senders') case final Map m) for (final e in m.entries) '${e.key}': '${e.value}'};

  // ---- Accounts by their last digits ----
  static final _tail = RegExp(r' (\d{3,4})$');
  static bool _card(String a) => a.toLowerCase().contains('card');
  static String _root(String a) => a.replaceFirst(_tail, '');

  /// Two names for accounts of the same kind at the same bank.
  static bool _kin(String a, String b) {
    if (a == b) return true;
    if (_card(a) != _card(b)) return false;
    final x = bankOfAccount(a);
    return x == null ? _root(a) == _root(b) : identical(x, bankOfAccount(b));
  }

  static bool _ends(String a, String b) => a.length >= 3 && b.length >= 3 && (a.endsWith(b) || b.endsWith(a));

  /// The last digits that belong to an account: a second card or a renewed one can add more.
  Set<String> numbersOf(String a) => {...?list(box('numbers'), a)?.cast<String>(), ?_tail.firstMatch(a)?[1]};

  /// The account that a message is about, by the last digits it gives. The first number seen belongs to the account that is there already. Another number at the same bank makes a second account, with the number in its name.
  ///
  /// Nothing is remembered unless [keep] is set.
  String numbered(String account, String number, {bool keep = true}) {
    final a = str(box('joined'), account, account);
    // One Scapia card has a RuPay, a Visa and a virtual number, all with one limit and one bill.
    if (a.isEmpty || a == 'Cash' || number.length < 3 || _card(a) && a.toLowerCase().contains('scapia')) return a;
    final kin = [for (final x in {a, ...accounts, ...box('numbers').keys}) if (!box('joined').containsKey(x) && _kin(a, x)) x];
    void add(String x) {
      if (keep) box('numbers')[x] = <dynamic>[...numbersOf(x).where((n) => !number.endsWith(n)), number];
    }

    final same = kin.where((x) => numbersOf(x).any((n) => _ends(n, number))).firstOrNull;
    if (same != null) {
      // Some messages give three digits and some four.
      if (!numbersOf(same).any((n) => n.endsWith(number))) add(same);
      return same;
    }
    final free = kin.where((x) => numbersOf(x).isEmpty).firstOrNull, b = bankOfAccount(a), made = free ?? '${b == null ? _root(a) : _card(a) ? b.card : b.name} $number';
    add(made);
    return made;
  }

  /// What you say is in an account now. The balances it stated before are left out from here on, because one of them may have been read wrong.
  void setBalance(String account, int paise, int now) {
    box('balances')[account] = <String, dynamic>{'paise': paise, 'at': now, 'mine': true};
    box('marks')[account] = <dynamic>[[now, paise, '']];
  }

  /// Two names turned out to be one account, such as a card that was replaced. Everything under [from] moves to [into].
  void joinAccount(String from, String into, int now) {
    if (from == into || from.isEmpty || into.isEmpty) return;
    for (final e in entries) {
      if (e['account'] != from) continue;
      e['account'] = into;
      touch(e, now);
    }
    box('numbers')[into] = <dynamic>{...numbersOf(into), ...numbersOf(from)}.toList();
    final a = map(box('balances'), from), b = map(box('balances'), into);
    if (a != null && whole(a, 'at') > whole(b, 'at')) box('balances')[into] = a;
    joinMarks(box('marks'), from, into);
    for (final k in ['numbers', 'balances']) {
      box(k).remove(from);
    }
    for (final x in (d['bills'] as List).cast<Json>()) {
      if (x['account'] == from) x.addAll({'account': into, 'name': '$into bill'});
    }
    box('joined').updateAll((_, v) => v == from ? into : v);
    box('joined')
      ..remove(into)
      ..[from] = into;
    if (str(box('salary'), 'account') == from) box('salary')['account'] = into;
    final mine = _names(prefOf('accounts'));
    if (mine.contains(from)) pref('accounts', [for (final x in mine) if (x != from) x], now);
  }

  Json? entry(String id) => entries.where((e) => e['id'] == id).firstOrNull;

  /// Card bills announced since this was last emptied, to tell about.
  final fresh = <Json>[];

  /// The payment the last add() made or changed.
  String touched = '';

  /// Stamps a change with a time in whole seconds, always later than the version it replaces.
  static void touch(Json e, int now, [int after = 0]) => e['ut'] = max(now ~/ 1000 * 1000, max(whole(e, 'ut'), after) + 1000);

  /// Money that left one of your accounts and reached another within the hour is a transfer, not spending and income.
  void _pair(Json e) {
    final a = str(e, 'account');
    if (a.isEmpty || yes(e, 'edited')) return;
    for (final o in entries) {
      final b = str(o, 'account');
      if (identical(o, e) || yes(o, 'edited') || yes(o, 'manual') || o['status'] == 'ignored' || o['paise'] != e['paise'] || o['out'] == e['out']) continue;
      if (b.isEmpty || b == a || (whole(o, 'at') - whole(e, 'at')).abs() > 60 * _minute) continue;
      // Paying one person while another one pays you the same is no transfer.
      final x = str(o, 'ref'), y = str(e, 'ref');
      if (x.length == 12 && y.length == 12 ? x != y : _differentNames(str(o, 'payee'), str(e, 'payee'))) continue;
      final (into, from) = yes(e, 'out') ? (o, e) : (e, o);
      if (into['category'] != 'Money in' || a.contains('card') || b.contains('card') || !yes(from, 'spending')) continue;
      for (final x in [o, e]) {
        x['category'] = 'Own transfer';
        x['spending'] = false;
        touch(x, max(whole(o, 'at'), whole(e, 'at')));
      }
      return;
    }
  }

  /// The same number as String.hashCode gives in Java, so that a ledger made by the first app still recognises its alerts.
  static String _hash(String s) => s.codeUnits.fold(0, (h, c) => (h * 31 + c) & 0xffffffff).toRadixString(16);

  /// Adds one alert. Returns true when the ledger changed.
  bool add(String pkg, Alert r, int when) {
    if (r.kind == Kind.drop) return false;
    final h = _hash('${r.text}|${r.paise}');
    Json? match;
    int? best;
    var sure = false;
    for (final e in entries.toList().reversed) {
      // One that you filled in for a gap is this payment, if the alert comes after all.
      final filled = yes(e, 'exact') && when > whole(e, 'since') - 10 * _minute && when < whole(e, 'at') + 10 * _minute;
      final same = (e['src'] as List).where((s) => s is Map && s['p'] == pkg);
      // The same alert shown again, by a refresh or after a restart.
      // This comes first, because its amount may have been put right since.
      if (same.any((s) => s['h'] == h && ((s['w'] as int) - when).abs() < 2 * _minute)) return false;
      if (yes(e, 'manual') && !filled || e['paise'] != r.paise) continue;
      final gap = (whole(e, 'at') - when).abs();
      if (e['out'] != r.out || sure) continue;
      final ref = str(e, 'ref'), acct = str(e, 'account');
      if (ref.isNotEmpty && r.ref.isNotEmpty) {
        if (ref == r.ref) {
          match = e;
          sure = true;
        }
        continue;
      }
      // One of the two may not say which of your accounts at that bank it was.
      final clash = acct.isNotEmpty && r.account.isNotEmpty && acct != r.account && !(_kin(acct, r.account) && (r.number.isEmpty || str(e, 'no').isEmpty));
      // The same payment told by a second app, such as the bank app and an SMS.
      if (same.isEmpty && (filled || gap <= 15 * _minute && !_differentNames(str(e, 'payee'), r.payee) || gap <= 180 * _minute && _mail.hasMatch(pkg) && r.payee.isNotEmpty && keyOf(r.payee) == keyOf(str(e, 'payee'))) && (best == null || gap < best) && !clash) {
        match = e;
        best = gap;
      }
    }
    final source = <String, dynamic>{'p': pkg, 'h': h, 'w': when};
    if (match != null) {
      (match['src'] as List).add(source);
      if (str(match, 'ref').isEmpty) match['ref'] = r.ref;
      if (str(match, 'account').isEmpty || r.number.isNotEmpty && str(match, 'no').isEmpty && !yes(match, 'edited') && _kin(str(match, 'account'), r.account)) {
        match['account'] = r.account;
        setOrDrop(match, 'no', r.number);
      }
      if (str(match, 'payee').isEmpty) match['payee'] = r.payee;
      if (r.kind == Kind.payment && match['status'] == 'unsure') match['status'] = 'ok';
      if (!r.spending && !yes(match, 'edited')) {
        match['spending'] = false;
        match['category'] = r.category;
      }
      if (str(match, 'category').isEmpty) match['category'] = guess(str(match, 'payee'), r.category);
    } else {
      match = <String, dynamic>{
        'id': newId(), 'at': when, 'paise': r.paise, 'out': r.out, 'payee': r.payee, 'account': r.account, 'ref': r.ref, 'spending': r.spending,
        'category': r.spending ? guess(r.payee, r.category) : r.category, 'status': r.kind == Kind.unsure ? 'unsure' : 'ok', 'text': r.text, 'note': '', if (r.number.isNotEmpty) 'no': r.number, if (r.foreign.isNotEmpty) 'fx': r.foreign,
        'src': [source],
      };
      (d['entries'] as List).add(match);
    }
    touch(match, when);
    touched = str(match, 'id');
    _pair(match);
    return true;
  }

  /// True when both alerts name someone and share no word. A UPI address can look nothing like the name, so it never counts as different.
  static bool _differentNames(String a, String b) {
    if (a.isEmpty || b.isEmpty || a.contains('@') || b.contains('@')) return false;
    final x = keyOf(a).split(' ');
    return !keyOf(b).split(' ').any((w) => w.length > 2 && x.contains(w));
  }

  /// What you chose for this payee before wins over the built-in guess.
  String guess(String payee, String builtin) {
    if (!mayGive(builtin, [..._names(d['fileCats']), ..._names(d['cats'])])) builtin = '';
    final k = keyOf(payee);
    if (k.isEmpty) return builtin;
    for (final m in ['payees', 'learn']) {
      // Yes Bank writes UPI_ in front of a name, which older versions kept.
      final c = str(box(m), k, str(box(m), 'upi $k'));
      if (c.isNotEmpty) return finer(c, payee);
    }
    // A name like one you have tagged. "exact" holds the names whose lookalikes were undone.
    final n = similarName(payee);
    if (n.isEmpty) return builtin;
    for (final MapEntry(key: other, value: c) in box('payees').entries) {
      if (!box('exact').containsKey(other) && spreads('$c') && alike(n, similarName(other))) return finer('$c', payee);
    }
    return builtin;
  }

  String addManual(Json x, int now) {
    final paise = roundUp(real(x, 'amount') * 100);
    if (paise <= 0) throw const FormatException('amount');
    final out = x['out'] != false, c = str(x, 'category');
    final e = <String, dynamic>{
      'id': newId(), 'at': whole(x, 'at', now), 'paise': paise, 'out': out, 'payee': str(x, 'payee'), 'account': str(x, 'account', 'Cash'), 'ref': str(x, 'ref'), 'spending': out, if (yes(x, 'exact')) ...{'exact': true, 'since': whole(x, 'since')},
      'category': out || c.isNotEmpty ? c : 'Money in', 'status': 'ok', 'text': '', 'note': str(x, 'note'), 'manual': true, 'src': <dynamic>[], 'tags': str(x, 'tags'), 'split': ?list(x, 'split'),
    };
    touch(e, now);
    (d['entries'] as List).add(e);
    return str(e, 'id');
  }

  /// Applies an edit from the screens. Only these fields can change. Ids of statement rows start with "h:".
  void edit(String id, Json x, bool remember, int now) {
    if (id.startsWith('h:')) return _editHistory(id, x, remember, now);
    final e = entry(id);
    if (e == null) return;
    final old = str(e, 'category');
    if (x.containsKey('category') && old.isNotEmpty && !e.containsKey('first') && old != x['category']) e['first'] = old;
    for (final k in ['payee', 'account', 'category', 'note', 'status', 'tags', 'split', 'spending']) {
      if (x.containsKey(k)) e[k] = x[k];
    }
    // Only the guess for a payment in another currency can be corrected.
    if (str(e, 'fx').isNotEmpty && whole(x, 'paise') > 0 && x['paise'] != e['paise']) {
      e['paise'] = whole(x, 'paise');
      e['fxSure'] = true;
    }
    // What a message said was read wrong, and is put right by hand.
    if (yes(x, 'fix')) {
      if (whole(x, 'paise') > 0) e['paise'] = whole(x, 'paise');
      if (whole(x, 'at') > 0) e['at'] = whole(x, 'at');
      if (x['out'] is bool && x['out'] != yes(e, 'out')) e.addAll({'out': x['out'], 'spending': x['out'], 'category': x['out'] == true ? '' : 'Money in'});
    }
    e['edited'] = true;
    touch(e, now);
    if (!yes(e, 'out') && e['category'] == 'Salary') _salary(e);
    final pk = keyOf(str(e, 'payee')), c = str(e, 'category');
    if (!remember || pk.isEmpty || c.isEmpty || !yes(e, 'spending')) return;
    box('payees')[pk] = c;
    for (final o in entries) {
      if (yes(o, 'spending') && str(o, 'category').isEmpty && keyOf(str(o, 'payee')) == pk) {
        o['category'] = c;
        touch(o, now);
      }
    }
  }

  /// A statement row stays as imported. The change is kept beside it, so a newer import does not lose it.
  void _editHistory(String id, Json x, bool remember, int now) {
    final e = <String, dynamic>{
      for (final k in ['d', 'payee', 'account', 'category', 'note', 'from']) k: str(x, k),
      'paise': x['paise'], 'out': x['out'], if (x.containsKey('tags')) 'tags': x['tags'], if (x.containsKey('split')) 'split': x['split'],
    };
    touch(e, now, whole(x, 'u'));
    box('hedits')[id] = e;
    final pk = keyOf(str(x, 'was')), c = str(x, 'category'), rule = '$pk|${str(x, 'from')}';
    if (!remember || pk.isEmpty || c.isEmpty) return;
    box('hrules')[rule] = c;
    box('hruleAt')[rule] = e['ut'];
    if (yes(x, 'out')) box('payees')[pk] = c;
  }

  /// Gives the payments of one category another one. [rows] has their ids with what [edit] needs. Payees remembered with the old one follow.
  void moveCategory(String from, String to, Map<String, Json> rows, int now) {
    for (final MapEntry(key: id, value: x) in rows.entries) {
      edit(id, {...x, 'category': to}, false, now);
    }
    for (final k in ['payees', 'hrules']) {
      box(k).updateAll((_, c) => c == from ? to : c);
    }
  }

  /// A monthly limit you set for a budget line, or null to take it away. It reaches the shared file with the next save.
  void limit(Json x, int now) {
    final none = x.containsKey('limit') && x['limit'] == null, v = none ? 0.0 : real(x, 'limit', double.nan), line = str(x, 'category');
    if (line.isEmpty || v.isNaN || v.abs() > 1e9) throw const FormatException('limit');
    final e = <String, dynamic>{'limit': none ? null : rupeesOf(roundUp(v * 100)), 'now': rupeesOf(roundUp(real(x, 'now') * 100))};
    touch(e, now, max(whole(x, 'u'), whole(map(box('limits'), line), 'ut')));
    box('limits')[line] = e;
  }

  /// A choice made on the planning pages. Null clears it.
  void pref(String id, dynamic value, int now) {
    if (id.isEmpty || id.length > 80 || jsonEncode(value).length > 2000) throw const FormatException('choice');
    final x = map(box('prefs'), id) ?? <String, dynamic>{};
    x['value'] = value;
    touch(x, now);
    box('prefs')[id] = x;
    if (id == 'inHand') _findSalary(now);
  }

  dynamic prefOf(String id) => map(box('prefs'), id)?['value'];

  /// Your accounts by name: those in the file and those you picked.
  static List<String> _names(dynamic v) => [for (final a in v is List ? v : const []) '$a'];

  void _salary(Json e) => d['salary'] = <String, dynamic>{'account': e['account'], 'paise': e['paise']};

  /// True for money that can be the salary, going by the take-home pay you entered. Only used until a salary is known.
  bool likeSalary(bool out, String category, String account, int paise) {
    final v = prefOf('inHand'), pay = v is num ? v * 100 : 0;
    return !box('salary').containsKey('paise') && pay > 0 && !out && category == 'Money in' && !account.contains('card') && paise >= pay * .7 && paise <= pay * 1.5;
  }

  /// Marks salaries that came in before you entered your take-home pay.
  void _findSalary(int now) {
    final l = [for (final e in entries) if (e['status'] == 'ok' && !yes(e, 'edited') && likeSalary(yes(e, 'out'), str(e, 'category'), str(e, 'account'), whole(e, 'paise'))) e];
    if (l.isEmpty) return;
    final last = l.reduce((a, b) => whole(b, 'at') > whole(a, 'at') ? b : a);
    for (final e in l.where((e) => e['account'] == last['account'])) {
      e['category'] = 'Salary';
      touch(e, now);
    }
    _salary(last);
  }

  /// Marks a payment as looked at, so that one kept as day-to-day does not come up for review again.
  void markSorted(String id, int now) => box('sorted')
    ..[id] = now
    ..removeWhere((_, at) => now - (at as int) > 60 * dayMs);

  /// How much was spent on this day, and how many payments need a look. Until 4 in the morning it is still the day before.
  (int, int) day(int now) {
    final c = DateTime.fromMillisecondsSinceEpoch(now - 4 * 3600000);
    final from = DateTime(c.year, c.month, c.day).millisecondsSinceEpoch, to = DateTime(c.year, c.month, c.day + 1).millisecondsSinceEpoch;
    var spent = 0, look = 0;
    for (final e in entries) {
      if (whole(e, 'at') < from || whole(e, 'at') >= to || e['status'] == 'ignored') continue;
      if (yes(e, 'spending') && yes(e, 'out') && e['status'] == 'ok' && const {'everyday', 'one_off'}.contains(groupOf(str(e, 'category')))) spent += whole(e, 'paise');
      if (needs(e) || isLoose(e)) look++;
    }
    return (spent, look);
  }

  bool isLoose(Json e) => yes(e, 'spending') && e['category'] == loose && !box('sorted').containsKey(e['id']) && box('payees')[keyOf(str(e, 'payee'))] != loose;

  /// The next time the clock shows this hour and minute.
  static int next(int now, int h, int m) {
    final c = DateTime.fromMillisecondsSinceEpoch(now), at = DateTime(c.year, c.month, c.day, h, m).millisecondsSinceEpoch;
    return at > now ? at : DateTime(c.year, c.month, c.day + 1, h, m).millisecondsSinceEpoch;
  }

  /// Takes over what the file teaches about payees, accounts and the salary.
  void history(Json h, int now) {
    final rows = h['rows'] as List;
    d['learn'] = h['learn'];
    d['histAt'] = now;
    names(h);
    final pay = rows.reversed.where((r) => r[5] == 'Salary' && (r[4] as int) > 1000000).firstOrNull;
    if (pay != null) d['salary'] = <String, dynamic>{'account': pay[2], 'paise': pay[4]};
    for (final e in entries) {
      if (!yes(e, 'spending') || str(e, 'category').isNotEmpty) continue;
      final c = guess(str(e, 'payee'), '');
      if (c.isEmpty) continue;
      e['category'] = c;
      if (now > 0) touch(e, now);
    }
  }

  /// Keeps the account and category names of the file, for the alerts that come in next.
  void names(Json h) {
    final all = (list(map(h, 'more'), 'accounts') ?? const []).cast<Json>();
    d['accounts'] = [for (final a in all) str(a, 'name')];
    for (final a in all) {
      final name = str(a, 'name');
      for (final n in [str(a, 'last4'), for (final n in list(a, 'numbers') ?? const []) '$n']) {
        if (n.length < 3 || box('joined').containsKey(name) || box('numbers').keys.followedBy([name]).any((x) => _kin(x, name) && numbersOf(x).any((m) => _ends(m, n)))) continue;
        box('numbers')[name] = <dynamic>[...?list(box('numbers'), name), n];
      }
    }
    d['fileCats'] = _names(h['cats']);
  }

  static bool needs(Json e) => switch (e['status']) {
    'ignored' => false,
    'unsure' => true,
    _ => yes(e, 'spending') && ['category', 'payee', 'account'].any((k) => str(e, k).isEmpty),
  };

  static String missing(Json e) => !needs(e) ? '' : [if (e['status'] == 'unsure') 'is this a payment', for (final k in ['payee', 'category', 'account']) if (str(e, k).isEmpty) k].join('; ');
}
