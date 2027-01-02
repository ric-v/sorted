import 'dart:math';

import 'core/ahead.dart' hide isBank;
import 'core/banks.dart' show banks;
import 'core/categories.dart';
import 'core/fund_values.dart';
import 'core/home_sums.dart';
import 'core/json.dart';
import 'core/ledger.dart' show keyOf;
import 'core/missing.dart';
import 'core/own_things.dart';
import 'core/renewals.dart';
import 'core/rows.dart' show Payment, lineCategories, others;
import 'core/typed.dart' show categoryOfWords;
import 'core/transfers.dart' show notOwn, notOwnPref, ownNamesPref, pairsIn, ownTransfer;
import 'goals.dart';
import 'words.dart';

export 'core/categories.dart' show loose, subscriptions, internet, rentals, regular, noDetails;

const builtIn = ['Eating out and delivery', 'Shopping', 'Groceries', loose, 'Rent', 'Car loan EMI', 'Insurance', internet, subscriptions, rentals, 'Fuel', 'Car', 'Cabs', 'Public transport', 'Trips', 'Entertainment', 'Health', ...newerCategories, 'Wedding', 'House move', 'One-off purchase', 'Investment'];
const _oneOffs = ['Wedding', 'House move', 'One-off purchase', 'One-off money back', 'To confirm'];
const _in = ['Salary', 'Other money in', 'Interest', 'Money in'], _investing = ['Investment', 'Investment money back'], _moves = ['Own transfer', 'Card bill (itemised)', 'Card bill'];

/// Costs that are the same every month, so daily and weekly figures leave them out.
const fixed = {'Rent', 'Car loan EMI', 'Insurance'};
const noCategory = 'No category yet';

/// The name to show: yours when you changed it.
String categoryName(String c) => switch (str(ownLook(c), 'name')) {
  '' => plainName(c),
  final own => own,
};
String plainName(String c) => switch (c) {
  'Card bill (itemised)' => 'Card bill payment',
  'To confirm' => 'Unidentified',
  'Car loan EMI' => 'Loan EMI',
  _ => c,
};
String shortName(String c) => str(ownLook(c), 'name').isNotEmpty ? categoryName(c) : switch (c) {
  'Eating out and delivery' => 'Eating out',
  internet => 'Internet',
  noDetails => 'Card bills',
  loose => 'Day-to-day',
  taxes => 'Taxes, fees',
  cash => 'Cash',
  homeCare => 'Home care',
  _ => categoryName(c),
};

enum Group { spending, oneOff, moneyIn, investing, family, transfer }

/// One payment as the screens show it.
class Entry {
  Entry({required this.id, required this.day, required this.at, required this.paise, required this.out, required this.payee, required this.was, required this.account, required this.category, this.from = '', this.updated = 0, this.note = '', this.tags = '', this.split = const [], this.status = 'ok', this.text = '', this.onStatement = false, this.spending = true, this.byHand = false, this.touched = false, this.foreign = '', this.ref = '', this.by = ''});
  final String id, day, was, account, from, status, text, ref;

  /// Who sent the message behind it: the name of an SMS sender, or an app.
  final String by;

  /// The amount in another currency. [paise] is a guess until the statement or you say it.
  final String foreign;
  final int at, paise, updated;
  final bool out, onStatement, spending, byHand, touched;
  String payee, category, note, tags;
  List split;

  /// The alert behind a statement row, where the app has one.
  Entry? alert;

  /// What the other one in your home bears of it, and whether it is money between the two of you.
  int away = 0;
  bool between = false;

  bool get isOk => status == 'ok';
  int get owed => others(split);

  /// Moved between your own accounts, so it is neither spending nor income.
  bool get isOwn => category == ownTransfer;

  /// Your own part of a split payment, or of one for the home. Only that counts.
  int get mine => paise - owed - away;
  int get signed => out ? mine : -mine;
  List<String> get tagList => [for (final t in tags.split(',')) if (t.trim().isNotEmpty) t.trim()];

  late final Group group = groupOf(category) == 'one_off'
      ? Group.oneOff
      : isFamily(category)
      ? Group.family
      : _in.contains(category)
      ? Group.moneyIn
      : _investing.contains(category)
      ? Group.investing
      : _moves.contains(category)
      ? Group.transfer
      : onStatement || out && spending
      ? Group.spending
      : out
      ? Group.transfer
      : Group.moneyIn;
  late final bool counts = isOk && !between && group == Group.spending && (onStatement || out && spending);
  late final String searchText = [payee, tags, categoryName(category), account, note, plain(paise / 100)].join(' ').toLowerCase();

  /// What is still missing, in words, or empty.
  String get missing {
    if (onStatement || status == 'ignored') return '';
    if (status == 'unsure') return 'Is this a payment?';
    if (!spending) return '';
    final n = [if (payee.isEmpty) 'payee', if (category.isEmpty) 'category', if (account.isEmpty) 'account'];
    return n.isEmpty ? '' : 'Needs ${n.join(', ')}';
  }

  /// The payment as an edit, to change only some of it.
  Json toEdit() => {
    'payee': payee, 'account': account, 'note': note, 'category': category, 'tags': tags, 'split': split,
    if (onStatement) ...{'d': day, 'paise': paise, 'out': out, 'from': from, 'was': was, 'u': updated},
  };
}

/// A document: a bill, a policy, an ID.
class Paper {
  Paper(this.id, this.x);
  final String id;
  final Json x;
  LifeKind get kind => lifeKind(str(x, 'kind'));
  String get name => str(x, 'name', kind.paperName);

  /// When it ends, or empty.
  String get due => str(x, 'due');
  String get number => str(x, 'number');
  List<String> get pages => [for (final p in list(x, 'pages') ?? const []) '$p'];
  String get searchText => '$name ${kind.name} ${kind.paperName} ${kind.group} ${str(x, 'by')} document'.toLowerCase();
}

int total(Iterable<Entry> l) => l.fold(0, (t, e) => t + e.signed);
/// A bank account or a card, with what moved in one month.
class Pot {
  const Pot(this.name, this.digits, this.flow, {this.balance, this.at = 0, this.due, this.dueIn});
  final String name, digits;
  final Flow flow;

  /// What is in the account, or the limit left on a card, and when that was true.
  final int? balance;
  final int at;

  /// What is due on a card, and in how many days.
  final int? due, dueIn;
  bool get card => isCard(name);

  /// The name without the digits, which are shown beside it.
  String get label => digits.isNotEmpty && name.endsWith(' $digits') ? name.substring(0, name.length - digits.length - 1) : name;
}

bool isCard(String account) => account.toLowerCase().contains('card');

class BudgetRow {
  BudgetRow(this.name, this.own, this.payees, this.net, this.note, this.updated);
  final String name, note;

  /// The categories as the line names them. [categories] also has the parts of a wide one.
  final List<String> own, payees;
  late final List<String> categories = withParts(own);

  /// The limit in the file, in rupees. Null when the line has none.
  final double? net;
  final int updated;

  /// What someone else pays of this line, in rupees.
  double share = 0;
  final entries = <Entry>[];
  int? get limit => net == null ? null : ((net! + share) * 100).round();
  late final int spent = total(entries);
  int? get left => limit == null ? null : limit! - spent;
  bool get isFixed => categories.any(fixed.contains);
  String get title => own.length == 1 && own[0].isNotEmpty && payees.isEmpty ? categoryName(own[0]) : categories.contains('Rent') ? 'Rent and home costs' : name;
}

typedef Flow = ({int into, int out, int movedIn, int movedOut});
typedef Debt = ({Entry entry, int index, Json part});

/// Everything the screens show, worked out from the ledger and the data file. Amounts are in paise unless a name says rupees.
class Book {
  Book(this.s, this.hist) {
    readLooks(map(s, 'prefs'));
    _build();
  }

  /// The ledger with what the device knows, and the history read from finance.json.
  final Json s;
  final Json? hist;
  late final int now = whole(s, 'now', DateTime.now().millisecondsSinceEpoch);
  late final String today = dayAt(now), thisMonth = today.substring(0, 7);
  late final List<Entry> all;

  late final Json more = map(hist, 'more') ?? {}, planned = map(hist, 'plan') ?? {}, through = map(hist, 'through') ?? {};
  List<Json> section(String k) => (list(more, k) ?? const []).cast<Json>();

  /// What you hold, at the newest values. Fund values from AMFI are kept apart from the file, which has what the reports said.
  late final List<Json> holdings = () {
    final f = map(s, 'funds'), l = [for (final h in section('holdings')) atCoinPrice(atValue(h, map(f, 'values')), map(f, 'coins'))], books = [for (final h in l) if (h['source'] == 'EPF') h], told = pfTold;
    // EPFO's message is newer than the passbook. With several employers it is not clear whose it is.
    if (books.length == 1 && told != null && told.day.compareTo(str(books.single, 'as_of')) > 0) l[l.indexOf(books.single)] = {...books.single, 'value': plain(told.paise / 100), 'cost_known': false, 'valued_on': told.day};
    return l;
  }();

  /// The provident fund balance that EPFO sent by SMS, when all its messages are about one account.
  late final ({int paise, String day})? pfTold = () {
    final l = [for (final x in (map(s, 'prefs') ?? const {}).entries) if (x.key.startsWith('epf:')) ?map(x.value as Json?, 'value')];
    return l.length != 1 ? null : (paise: whole(l.single, 'paise'), day: dayAt(whole(l.single, 'at')));
  }();

  void _build() {
    final he = map(s, 'hedits') ?? {}, hr = map(s, 'hrules') ?? {}, ha = map(s, 'hruleAt') ?? {}, dup = map(s, 'dup') ?? {}, by = <String, Entry>{}, rows = <Entry>[];
    for (final r in list(hist, 'rows') ?? const []) {
      final id = r[0] as String, day = r[1] as String, payee = r[3] as String, paise = r[4] as int, c = r[5] as String, m = r.length > 6 ? r[6] as Json : null;
      final x = map(he, 'h:$id'), from = str(m, 'o', c), u = whole(m, 'u'), rule = hr.isEmpty ? '' : '${keyOf(payee)}|$from';
      final e = Entry(id: 'h:$id', day: day, at: DateTime.parse('$day 12:00').millisecondsSinceEpoch, paise: paise.abs(), out: paise < 0, payee: payee, was: payee, account: r[2] as String, from: from, updated: u, category: x == null && hr.containsKey(rule) && whole(ha, rule) > u ? str(hr, rule) : c, note: str(m, 'n'), tags: str(m, 'g'), split: list(m, 'w') ?? const [], ref: str(m, 'r'), onStatement: true);
      if (x != null && whole(x, 'ut') > u) {
        if (x.containsKey('tags')) e.tags = str(x, 'tags');
        e.split = list(x, 'split') ?? e.split;
        if (str(x, 'category').isNotEmpty) e.category = str(x, 'category');
        if (str(x, 'payee').isNotEmpty) e.payee = str(x, 'payee');
        e.note = str(x, 'note');
      }
      e.category = finer(e.category, e.payee);
      rows.add(by[id] = e);
    }
    for (final x in (list(s, 'entries') ?? const []).cast<Json>()) {
      if (x['status'] == 'ignored') continue;
      final e = Entry(id: str(x, 'id'), day: dayAt(whole(x, 'at')), at: whole(x, 'at'), paise: whole(x, 'paise'), out: yes(x, 'out'), payee: str(x, 'payee'), was: str(x, 'payee'), account: str(x, 'account'), category: finer(str(x, 'category'), str(x, 'payee'), str(x, 'text')), note: str(x, 'note'), tags: str(x, 'tags'), split: list(x, 'split') ?? const [], status: str(x, 'status'), text: str(x, 'text'), spending: yes(x, 'spending'), byHand: yes(x, 'manual'), touched: yes(x, 'edited') || yes(x, 'manual'), foreign: yes(x, 'fxSure') ? '' : str(x, 'fx'), ref: str(x, 'ref'), by: str(x, 'by'));
      final m = by[dup[e.id]];
      if (m == null) {
        rows.add(e);
        continue;
      }
      // A captured payment that has reached a statement shows once.
      m.alert = e;
      final own = he.containsKey(m.id);
      if (str(x, 'dup') != m.id.substring(2)) {
        if (!own && carries(e.category, m.category, e.touched, e.spending)) m.category = e.category;
        if (e.touched && e.note.isNotEmpty && m.note.isEmpty) m.note = e.note;
      }
      if (!own && m.tags.isEmpty && m.split.isEmpty) {
        m.tags = e.tags;
        m.split = e.split;
      }
    }
    all = sorted(rows, (a, b) {
      final c = b.day.compareTo(a.day);
      return c != 0 ? c : b.at.compareTo(a.at);
    });
    _home();
  }

  // ---- A home for two ----
  /// The home you share, or null. What the other one bears of your payments is taken off them here.
  OurHome? ours;
  void _home() {
    final x = map(s, 'ours'), doc = map(x, 'doc');
    if (doc == null || yes(x, 'leaving')) return;
    // Asking a payment whether it counts fixes the answer, so this asks without it.
    bool counts(Entry e) => e.isOk && e.group == Group.spending && (e.onStatement || e.out && e.spending);
    final h = ours = OurHome(x!, doc, [for (final e in all) if (e.isOk) (id: e.id, alt: e.alert?.id ?? '', day: e.day, out: e.out, counts: e.out && counts(e), category: e.category, payee: e.payee, paise: max(0, e.paise - e.owed))], pref, today);
    final moves = {for (final r in h.moves) r.id};
    for (final e in all) {
      e.away = h.away[e.id] ?? 0;
      e.between = moves.contains(e.id);
    }
  }

  /// Your part of what the other one paid for the home, as payments that only count. They are in no account.
  final _borne = <String, List<Entry>>{};
  List<Entry> borne(String m) => _borne[m] ??= [
    for (final (p, n) in ours?.bornByMe(m) ?? const <(HomePay, int)>[])
      Entry(id: 'home:${p.id}', day: p.day, at: DateTime.parse('${p.day} 12:00').millisecondsSinceEpoch, paise: n, out: true, payee: p.payee, was: p.payee, account: '', category: p.category, by: ours!.theirName, onStatement: true),
  ];
  bool _isOther(Json x) => ours != null && keyOf(str(x, 'name')).split(' ').any(keyOf(ours!.theirName).split(' ').contains);

  // ---- Choices made on the pages ----
  dynamic pref(String id) => map(map(s, 'prefs'), id)?['value'];
  double prefOr(String id, num or) => (pref(id) as num? ?? or).toDouble();

  // ---- Review ----
  bool _isSorted(Entry e) {
    final o = map(s, 'sorted') ?? {};
    return o.containsKey(e.id) || e.alert != null && o.containsKey(e.alert!.id) || e.category == loose && map(s, 'payees')?[keyOf(e.was)] == loose;
  }

  /// Payments of the last 7 days that are still tagged only as day-to-day. Older ones are left alone.
  bool isLoose(Entry e) => e.category == loose && e.counts && e.out && e.day.compareTo(_weekAgo) > 0 && !_isSorted(e);
  late final String _weekAgo = addDays(today, -7);
  bool needsLook(Entry e) => e.missing.isNotEmpty || isLoose(e);
  late final List<Entry> toReview = () {
    // Those with a question about a transfer wait for its answer.
    final asked = {for (final p in ownPairs) ...[p.out, p.into]};
    return all.where((e) => needsLook(e) && !asked.contains(e)).toList();
  }();

  /// Money that seems to have moved between your own accounts, and that you have not answered about.
  late final List<({Entry out, Entry into})> ownPairs = () {
    final by = {for (final e in all) if (e.isOk && e.split.isEmpty && !(e.out && _isSorted(e))) e.id: e};
    return [
      for (final p in pairsIn([for (final e in by.values) (id: e.id, day: e.day, paise: e.paise, out: e.out, account: e.account, payee: e.payee, ref: e.ref, category: e.category)], notOwn(pref(notOwnPref))))
        (out: by[p.out.id]!, into: by[p.into.id]!),
    ];
  }();

  /// Your names and UPI IDs, as payments to yourself show them.
  List<String> get ownNames => [for (final x in pref(ownNamesPref) is List ? pref(ownNamesPref) as List : const []) '$x'];

  /// The payments that got the category of one like them.
  List<Entry> get autoTagged {
    final ids = {for (final x in list(map(s, 'auto'), 'items') ?? const []) x[0]};
    return all.where((e) => ids.contains(e.id)).toList();
  }

  // ---- Starting out ----
  /// There is no data file yet: the app asks to start new or to open one.
  bool get isNew => hist == null;

  // ---- The parts of the app, and things with an end date ----
  late final Set<Part> off = partsOff(pref('parts'));
  bool on(Part p) => !off.contains(p);
  late final List<Renewal> renewals = renewalsIn(map(s, 'prefs'), today);
  Renewal? renewal(String id) => renewals.where((r) => r.id == id).firstOrNull;

  /// Those that end within 30 days, or have ended and wait for a word from you.
  late final List<Renewal> ending = [for (final r in renewals) if (r.days <= 30) r];

  /// The documents on this device, the newest first.
  late final List<Paper> papers = sorted([for (final e in (map(s, 'papers') ?? const {}).entries) if (e.value is Map) Paper(e.key, (e.value as Map).cast<String, dynamic>())], (a, b) => whole(b.x, 'at') - whole(a.x, 'at'));
  Paper? paper(String id) => papers.where((p) => p.id == id).firstOrNull;

  // ---- Names ----
  /// Built-in categories, then your own, made here or in the file. Those you switched off are left out.
  late final List<String> categories = allCategories.where((c) => c == loose || !hidden.contains(c)).toList();
  /// Those that count as spending, so that a limit makes sense.
  late final List<String> spendingCategories = [for (final c in categories) if (const {'everyday', 'one_off'}.contains(groupOf(c))) c];
  late final Set<String> hidden = {for (final c in pref('hiddenCats') is List ? pref('hiddenCats') as List : const []) '$c'};
  late final List<String> allCategories = [
    ...builtIn.where((c) => !eventCategories.contains(c) || [...?list(hist, 'cats'), ...?list(s, 'cats')].contains(c)),
    ...{for (final c in [...?list(hist, 'cats'), ...?list(s, 'cats')]) '$c'}.where((c) => !builtIn.contains(c) && !wide.containsKey(c) && c != noDetails && !_oneOffs.contains(c) && !_in.contains(c) && !_investing.contains(c) && !_moves.contains(c) && !isFamily(c)),
    sentToFamily,
  ].where((c) => !isGone(c)).toList();
  late final String sentToFamily = [for (final c in section('categories')) str(c, 'name')].where((c) => isFamily(c) && c.startsWith('Sent')).firstOrNull ?? 'Sent to family';

  /// A statement row can also be money in.
  List<String> get statementCategories => [...categories, 'Other money in'];
  /// What money that came in can be.
  List<String> get incomeCategories => ['Salary', 'Interest', 'Other money in', 'From family', 'Investment money back', 'One-off money back'];
  late final List<String> allTags = {for (final e in all) ...e.tagList}.toList();

  /// The accounts you picked in the app.
  late final List<String> myAccounts = [for (final a in pref('accounts') is List ? pref('accounts') as List : const []) '$a'];

  /// The accounts in the file and those you picked, then any other that a payment names.
  late final List<String> accounts = () {
    final l = [for (final a in section('accounts')) str(a, 'name'), ...myAccounts], none = !l.any((a) => a != 'Cash');
    return [
      ...{...l, for (final e in all) e.account, if (none) ...[for (final b in banks) ...[b.name, b.card]]}.where((a) => a.isNotEmpty && a != 'Cash' && !isJoined(a)),
      'Cash',
    ];
  }();

  /// How often each category was used in the last 120 days.
  late final Map<String, int> used = () {
    final n = <String, int>{}, from = addDays(today, -120);
    for (final e in all) {
      if (e.day.compareTo(from) > 0 && e.counts) n[e.category] = (n[e.category] ?? 0) + 1;
    }
    return n;
  }();

  // ---- Months ----
  Iterable<Entry> inMonth(String m) => all.where((e) => e.day.startsWith(m));
  List<Entry> spendingIn(String m) => [...inMonth(m).where((e) => e.counts), ...borne(m)];
  static Map<String, int> byMonth(Iterable<Entry> l) => _sums(l, (e) => e.day.substring(0, 7));
  static Map<String, int> byDay(Iterable<Entry> l) => _sums(l, (e) => e.day);
  static Map<String, int> _sums(Iterable<Entry> l, String Function(Entry) of) {
    final o = <String, int>{};
    for (final e in l) {
      if (e.counts) o[of(e)] = (o[of(e)] ?? 0) + e.signed;
    }
    return o;
  }

  /// Largest categories first.
  static List<(String, int)> byCategory(Iterable<Entry> l) {
    final o = _sums(l, (e) => e.category.isEmpty ? noCategory : e.category);
    return sorted([for (final x in o.entries) if (x.value > 0) (x.key, x.value)], (a, b) => b.$2.compareTo(a.$2));
  }

  /// The last 12 months whose statements are complete.
  late final List<String> usualMonths = () {
    final t = str(hist, 'full'), rows = list(hist, 'rows') ?? const [];
    if (t.isEmpty || rows.isEmpty) {
      // Without statements: the full months since the first payment here.
      if (rows.isNotEmpty || all.isEmpty) return const <String>[];
      final from = addMonth(all.last.day.substring(0, 7), 1);
      return [for (var i = 12; i >= 1; i--) if (addMonth(thisMonth, -i).compareTo(from) >= 0) addMonth(thisMonth, -i)];
    }
    final first = (rows[0][1] as String).substring(0, 7);
    return [for (var i = 11; i >= 0; i--) if (addMonth(t, -i).compareTo(first) >= 0) addMonth(t, -i)];
  }();

  static Flow flow(Iterable<Entry> l) {
    var a = 0, b = 0, c = 0, d = 0;
    for (final e in l) {
      if (!e.isOk) continue;
      if (e.group == Group.transfer) {
        e.out ? d += e.paise : c += e.paise;
      } else {
        e.out ? b += e.paise : a += e.paise;
      }
    }
    return (into: a, out: b, movedIn: c, movedOut: d);
  }

  /// Accounts whose statements stop before the end of the month, and what that means for [what], or null.
  String? late(String m, String what) {
    final end = m == thisMonth ? today : addDays('${addMonth(m, 1)}-01', -1), from = addDays(today, -120);
    final l = sorted([
      for (final x in through.entries)
        if ('${x.value}'.compareTo(end) < 0 && (m != thisMonth || '${x.value}'.compareTo(addDays(today, -3)) < 0) && all.any((e) => e.account == x.key && e.day.compareTo(from) >= 0)) (x.key, '${x.value}'),
    ], (a, b) => a.$2.compareTo(b.$2));
    return l.isEmpty ? null : 'Not final: $what Statements so far: ${l.map((x) => '${x.$1} to ${dayMon(x.$2)}').join(', ')}.';
  }

  // ---- Budget ----
  final _budgets = <String, List<BudgetRow>>{};
  List<BudgetRow> budget(String m) => _budgets[m] ??= _budget(m);
  List<BudgetRow> _budget(String m) {
    final limits = map(s, 'limits') ?? {}, gone = <String>{};
    final rows = <BudgetRow>[
      for (final b in (list(hist, 'budget') ?? const []).cast<Json>())
        ?() {
          final x = map(limits, str(b, 'category')), mine = x != null && whole(x, 'ut') > whole(b, 'u');
          if (isRemoved(mine ? x : b)) {
            gone.add(str(b, 'category'));
            return null;
          }
          return BudgetRow(str(b, 'category'), lineCategories(b), [for (final p in list(b, 'payees') ?? const []) keyOf('$p')], (mine ? x['limit'] : b['limit'] as num?)?.toDouble(), str(b, 'note'), whole(b, 'u'));
        }(),
    ];
    for (final n in limits.keys) {
      if (!gone.contains(n) && !isRemoved(map(limits, n)!) && !rows.any((r) => r.name == n)) rows.add(BudgetRow(n, [n], const [], real(map(limits, n), 'limit'), '', 0));
    }
    rows.removeWhere((r) => r.payees.isEmpty && r.categories.isNotEmpty && r.categories.every(isGone));
    rows.removeWhere((r) => r.payees.isEmpty && isRetired(r.own, r.net));
    // Someone else's share is already taken off the limit, but the full payment leaves the account. So the page shows the full cost.
    final share = (map(planned, 'fixed_costs') ?? const {}).values.fold(0.0, (t, v) => v is num && v < 0 ? t - v : t);
    for (final r in rows) {
      if (r.categories.contains('Rent')) r.share = share;
    }
    final own = [for (final r in rows) r.own], named = rows.where((r) => r.payees.isNotEmpty).toList();
    for (final e in spendingIn(m)) {
      final p = named.isEmpty ? '' : keyOf(e.payee);
      final at = lineOf(own, e.category);
      var r = named.where((r) => r.payees.any(p.contains)).firstOrNull ?? (at < 0 ? null : rows[at]);
      if (r == null) {
        rows.add(r = BudgetRow(e.category.isEmpty ? noCategory : e.category, [e.category], const [], null, '', 0));
        own.add(r.own);
      }
      r.entries.add(e);
    }
    for (final r in rows) {
      // The home takes care of what the other one bears.
      if (r.share > 0 && r.entries.any((e) => e.away > 0)) r.share = 0;
    }
    return rows;
  }

  /// What the limit of a wide category comes to for each of its parts, by what they usually cost. In paise, and empty when it cannot be told.
  List<(String, int)> partLimits(String line) {
    final r = budget(thisMonth).where((r) => r.name == line).firstOrNull, limit = r?.limit ?? 0;
    if (r == null || limit <= 0 || r.payees.isNotEmpty || r.own.length != 1 || !wide.containsKey(r.own.single)) return const [];
    final by = Book.byCategory([for (final m in {...usualMonths, thisMonth}) ...?budget(m).where((x) => x.name == line).firstOrNull?.entries]).where((x) => x.$2 > 0).toList(), sum = by.fold(0, (t, x) => t + x.$2);
    if (by.length < 2) return const [];
    final out = <(String, int)>[for (final (c, v) in by.skip(1)) (c, max<int>(10000, (limit * v / sum / 10000).round() * 10000))], rest = limit - out.fold<int>(0, (t, x) => t + x.$2);
    return rest <= 0 ? const [] : [(by.first.$1, rest), ...out];
  }

  late final String? starts = str(planned, 'starts').isEmpty ? null : str(planned, 'starts');
  bool _before(String m) => starts != null && m.compareTo(starts!) < 0;
  String afterShare([String? v]) => 'After ${_sharer.isEmpty ? 'the shared ' : '$_sharer’s '}${v ?? 'share'}';
  late final String _sharer = str(expected.firstOrNull, 'name');
  String get sharerName => _sharer;

  // ---- Safe to spend ----
  late final int inHand = (prefOr('inHand', real(planned, 'monthly_in_hand')) * 100).round();
  late final double extraLoan = prefOr('extraLoan', real(planned, 'extra_loan_payment'));
  int extraPay(String m) => _before(m) ? 0 : (extraLoan * 100).round();
  late final int goal = (prefOr('saving', (real(planned, 'monthly_in_hand') * real(planned, 'investment_target_share')).round()) * 100).round();
  String _lastCategory(String name) => all.where((e) => e.out && keyOf(e.payee) == keyOf(name)).firstOrNull?.category ?? (RegExp('rent|maintenance', caseSensitive: false).hasMatch(name) ? 'Rent' : '');
  late final List<Json> upcoming = (list(s, 'upcoming') ?? const []).cast<Json>();

  late final Safe? safe = () {
    if (inHand == 0) return null;
    final m = thisMonth, left = daysIn(m) - dayIn(today) + 1, pre = _before(m), rows = budget(m), lines = <(String, int, String)>[('Take-home pay', inHand, '')], home = <Entry>{};
    var costs = 0;
    for (final r in rows.where((r) => r.isFixed)) {
      final share = pre ? 0 : (r.share * 100).round(), v = max((r.limit ?? 0) - share - r.entries.fold<int>(0, (t, e) => t + e.away), r.spent - share);
      costs += v;
      home.addAll(r.entries);
      lines.add((r.title, -v, share > 0 ? afterShare() : ''));
    }
    // An EMI you entered is kept aside until it has gone out, where no budget line does that.
    final emi = mine.isEmpty ? 0 : loans.map((x) => x.loan).fold(0, (t, l) => t + (real(l, 'emi') * 100).round()), kept0 = rows.where((r) => r.categories.contains('Car loan EMI')).fold(0, (t, r) => t + max(r.limit ?? 0, r.spent));
    if (emi > kept0) {
      costs += emi - kept0;
      lines.add(('Loan EMIs', kept0 - emi, ''));
    }
    if (_shared > 0) {
      costs -= _shared;
      lines.add(('Shared costs you get back', _shared, myShares.map((x) => x['name']).join(', ')));
    }
    // What the other one owes you is not here to spend yet.
    final open = max<int>(0, ours?.owed ?? 0);
    if (open > 0) {
      costs += open;
      lines.add(('Still to come from ${ours!.theirName}', -open, 'For the home'));
    }
    final ex = extraPay(m);
    if (ex != 0) lines.add(('Extra loan payment', -ex, ''));
    lines.add(('Savings and investing', -goal, ''));
    var before = 0, now = 0;
    for (final e in spendingIn(m)) {
      if (!home.contains(e)) e.day == today ? now += e.signed : before += e.signed;
    }
    // Card bills are not set aside, because each purchase is already counted.
    final due = upcoming.where((b) => b['src'] != 'card' && whole(b, 'in') >= 0 && str(b, 'due').startsWith(m) && !fixed.contains(_lastCategory(str(b, 'name')))).toList(), kept = due.fold(0, (t, b) => t + whole(b, 'paise'));
    lines.add(('Spent before today', -before, ''));
    if (kept > 0) lines.add(('Bills still to come this month', -kept, due.map((b) => b['name']).join(', ')));
    return Safe(lines: lines, pool: inHand - costs - ex - goal - before - kept, today: now, daysLeft: left, home: costs, savings: goal + ex, spent: before + kept);
  }();

  // ---- Loans ----
  /// The loans you entered in the app. Their rate is a share, such as 0.09.
  late final List<Json> mine = [for (final x in pref('loans') is List ? pref('loans') as List : const []) if (x is Map) x.cast<String, dynamic>()];

  /// The loan in the file first, then yours. The extra payment goes to one of them.
  late final List<LoanNow> loans = () {
    final all = [...section('loans').where((l) => real(l, 'balance') > 0), ...mine], to = str({'v': pref('extraFor')}, 'v'), at = max(0, all.indexWhere((l) => loanId(l) == to));
    return [for (final (i, l) in all.indexed) _loan(l, i == at, i == 0 && !mine.contains(l))];
  }();

  /// The one with the extra payment.
  late final LoanNow? loan = loans.where((l) => l.isTarget).firstOrNull;
  static String loanId(Json l) => str(l, 'id', str(l, 'name'));

  /// [first] is the loan in the file whose rate and balance can be set on the page.
  LoanNow _loan(Json l, bool target, bool first) {
    final mine = first ? pref('loanBalance') : null, own = mine is Map && '${mine['date']}'.compareTo(str(l, 'balance_as_of')) > 0;
    final amount = own ? (mine['amount'] as num).toDouble() : real(l, 'balance'), date = own ? '${mine['date']}' : str(l, 'balance_as_of');
    final rate = (first ? prefOr('loanRate', real(l, 'yearly_rate') * 100) : real(l, 'yearly_rate') * 100) / 100, emi = l['emi_credited'] == null ? real(l, 'emi') : real(l, 'emi_credited'), day = whole(l, 'emi_day', 1);
    var b = amount, m = date.substring(0, 7), past = 0;
    if (dayIn(date) >= day) m = addMonth(m, 1);
    final paid = [
      if (target) for (final x in (map(s, 'prefs') ?? const {}).entries)
        if (_extraKey.hasMatch(x.key) && x.value['value'] is Map && '${x.value['value']['date']}'.compareTo(date) > 0) ('${x.value['value']['date']}'.substring(0, 7), (x.value['value']['amount'] as num).toDouble()),
    ];
    double off(bool Function(String) at) => paid.where((x) => at(x.$1)).fold(0.0, (t, x) => t + x.$2);
    while ('$m-${two(day)}'.compareTo(today) < 0 && b > 0) {
      b = max(0, b * (1 + rate / 12) - emi - off((x) => x == m));
      m = addMonth(m, 1);
      past++;
    }
    b = max(0, b - off((x) => x.compareTo(m) >= 0));
    return LoanNow(l, rate: rate, emi: emi, balance: b, extra: off((_) => true), first: m, from: (amount, date), past: past, extraFrom: starts != null && starts!.compareTo(m) > 0 ? starts! : m, isTarget: target, fromFile: first);
  }
  static final _extraKey = RegExp(r'^pay:.*:extra$');

  // ---- Payday ----
  /// From this day on, a salary pays for the month after.
  late final int payFrom = prefOr('payFrom', 20).round();
  late final Payday payday = () {
    final e = all.where((e) => !e.out && e.category == 'Salary' && e.mine > inHand * .5).firstOrNull;
    return Payday(e, e == null ? thisMonth : dayIn(e.day) >= payFrom ? addMonth(e.day.substring(0, 7), 1) : e.day.substring(0, 7), e != null && daysBetween(today, e.day) <= 10);
  }();

  /// The month that the payday page plans.
  String get paydayMonth => payday.fresh ? payday.month : dayIn(today) >= payFrom ? addMonth(thisMonth, 1) : payday.month.compareTo(thisMonth) > 0 ? payday.month : thisMonth;

  /// The account that its note in the file calls the main one.
  String get mainAccount => str(section('accounts').where((a) => str(a, 'note').toLowerCase().contains('main spending')).firstOrNull, 'name');

  // ---- Look ahead ----
  /// Each bank account up to payday.
  late final Ahead ahead = () {
    final times = <String, int>{}, rows = <Payment>[];
    for (final e in all) {
      if (!e.isOk) continue;
      times[e.id] = e.onStatement ? startOf(e.day) : e.at;
      rows.add(Payment(id: e.id, day: e.day, payee: e.payee, was: e.was, account: e.account, category: e.category, paise: e.paise, out: e.out, fromFile: e.onStatement, ref: e.ref, everyday: e.counts && groupOf(e.category) == 'everyday'));
    }
    return look(rows, balances: balances, bills: upcoming, emis: emisOf(hist, mine, today), timeOf: (id) => times[id] ?? 0, pref: pref, today: today, ms: now);
  }();

  /// What you save for, with the loan that you pay off early.
  late final List<Goal> goals = goalsOf(this);

  double get fund => prefOr('fund', 0);
  late final int fundTarget = (prefOr('fundTarget', real(planned, 'emergency_fund_target')) * 100).round();
  Steps steps(String m) {
    final rows = budget(m);
    int limits(Set<String> c) => rows.where((r) => r.categories.any(c.contains)).fold(0, (t, r) => t + (r.limit ?? 0));
    final share = _before(m) ? 0 : rows.fold(0, (t, r) => t + (r.share * 100).round()), ex = extraPay(m);
    final target = fundTarget, have = (fund * 100).round(), gave = pref('pay:$m:fund');
    final aims = [
      for (final g in goals)
        if (!g.isFixed)
          if (pref('pay:$m:goal:${g.id}') case final Map x?) (g, ((x['amount'] as num) * 100).round()) else if (!g.reached && g.monthly > 0) (g, min(g.monthly, g.want - g.have)),
    ], aside = aims.fold(0, (t, x) => t + x.$2);
    final safety = gave is Map ? ((gave['amount'] as num) * 100).round() : max(0, min(fundMonthly(this, aside), target - have)), home = limits({'Rent'}) - share + limits({'Insurance'});
    final out = <Step>[
      for (final (i, x) in loans.indexed)
        if (real(x.loan, 'emi') > 0) Step(i == 0 ? 'emi' : 'emi:${loanId(x.loan)}', 'Keep in ${str(x.loan, 'paid_from').isEmpty ? 'your salary account' : str(x.loan, 'paid_from')} for the ${loans.length > 1 ? '${str(x.loan, 'name')} ' : ''}EMI', (real(x.loan, 'emi') * 100).round(), 'It goes out on the ${ordinal(whole(x.loan, 'emi_day', 1))}'),
      if (ex > 0 && loan != null) Step('extra', 'Pay extra on the ${loans.length > 1 ? str(loan!.loan, 'name') : 'loan'}', ex, 'Once your bank confirms there is no charge'),
      if (safety > 0) Step('fund', 'Move to the emergency fund', safety, '${r0(have)} of ${r0(target)} so far'),
      for (final (g, v) in aims) Step('goal:${g.id}', 'Put aside for ${g.name}', v, '${r0(g.have)} of ${r0(g.want)} so far'),
      if (goal - safety - aside > 0) Step('invest', 'Invest', goal - safety - aside, 'Mutual funds and stocks'),
      if (home > 0) Step('rent', 'Rent, home costs and insurance', home, share > 0 ? afterShare(r0(share)) : ''),
    ];
    final int rest = inHand + _shared - out.fold<int>(0, (t, x) => t + x.paise);
    out.add(Step('spend', 'Everyday spending${mainAccount.isEmpty ? '' : ' in $mainAccount'}', rest, rest > 0 ? 'About ${r0(rest / daysIn(m))} a day${_shared > 0 ? ', with ${r0(_shared)} from others' : ''}' : 'Your plan is more than your pay'));
    return Steps(m, out, {for (final x in out) if (pref('pay:$m:${x.id}') != null) x.id});
  }

  // ---- Bank accounts and cards ----
  late final Json _numbers = map(s, 'numbers') ?? const {}, _joined = map(s, 'joined') ?? const {};

  /// The last digits of an account's number, or empty.
  String digitsOf(String a) => RegExp(r' (\d{3,4})$').firstMatch(a)?[1] ?? [for (final n in list(_numbers, a) ?? const []) '$n'].lastOrNull ?? str(section('accounts').where((x) => x['name'] == a).firstOrNull, 'last4');

  /// Other names for the accounts, given up because they turned out to be the same.
  bool isJoined(String a) => _joined.containsKey(a) && !all.any((e) => e.account == a);

  /// Your accounts and cards, those with the most in them or due on them first, with what moved in month [m].
  List<Pot> pots(String m) {
    final es = <String, List<Entry>>{}, names = {for (final a in section('accounts')) str(a, 'name'), ...myAccounts, ...balances.keys, ...cardDues.keys, for (final e in all) e.account}..remove('');
    for (final e in inMonth(m)) {
      (es[e.account] ??= []).add(e);
    }
    final bills = {for (final b in upcoming.reversed) if (b['src'] == 'card') str(b, 'account').isEmpty ? str(b, 'name') : str(b, 'account'): whole(b, 'in')};
    return sorted([
      for (final a in names)
        if (!isJoined(a) && (a != 'Cash' || es.containsKey(a))) Pot(a, digitsOf(a), flow(es[a] ?? const []), balance: balances[a]?.paise, at: balances[a]?.at ?? 0, due: cardDues[a], dueIn: bills[a]),
    ], (x, y) {
      final c = (x.name == 'Cash' ? 1 : 0) - (y.name == 'Cash' ? 1 : 0), d = (y.card ? y.due ?? 0 : y.balance ?? -1).compareTo(x.card ? x.due ?? 0 : x.balance ?? -1);
      return c != 0 ? c : d != 0 ? d : y.flow.out.compareTo(x.flow.out);
    });
  }

  /// Payments that are missing here, by the balances that the banks state. The newest first.
  late final List<Gap> gaps = map(s, 'marks') == null ? const [] : findGaps(map(s, 'marks')!, map(s, 'gapsOff') ?? const {}, list(hist, 'rows') ?? const [], (list(s, 'entries') ?? const []).cast<Json>(), map(s, 'dup') ?? const {}, now - 30 * 86400000);

  /// What is in all bank accounts together, or null when no balance is known.
  int? get inAccounts => balances.keys.any((a) => !isCard(a)) ? worth.inBanks : null;

  /// What is due on all cards, or null when no bill was seen.
  int? get onCards => cardDues.isEmpty ? null : cardDues.values.fold<int>(0, (t, x) => t + x);

  // ---- Investments and net worth ----
  /// True when you entered this balance, and no alert has told another one since.
  bool myBalance(String account) => yes(map(map(s, 'balances'), account), 'mine') && balances[account]?.at == whole(map(map(s, 'balances'), account), 'at');

  /// Balances read here, and those another writer put in the file, whichever is newer.
  late final Map<String, Told> balances = balancesOf(hist, map(s, 'balances'));


  /// What each card owes: a bill from an alert, or the latest statement less what was paid since. Statements older than 45 days say nothing about today.
  late final Map<String, int> cardDues = () {
    final o = <String, int>{for (final b in upcoming) if (b['src'] == 'card') str(b, 'account').isEmpty ? str(b, 'name') : str(b, 'account'): whole(b, 'paise')}, last = <String, Json>{};
    for (final b in section('card_bills')) {
      final a = str(b, 'account'), to = str(b, 'to');
      if (b['total_due'] != null && to.isNotEmpty && (last[a] == null || to.compareTo(str(last[a], 'to')) > 0)) last[a] = b;
    }
    for (final MapEntry(key: a, value: b) in last.entries) {
      if (o.containsKey(a) || daysBetween(today, str(b, 'to')) > 45) continue;
      final paid = all.where((e) => !e.out && e.account == a && e.day.compareTo(str(b, 'to')) > 0 && e.category.startsWith('Card bill')).fold(0, (t, e) => t + e.paise);
      o[a] = max(0, (real(b, 'total_due') * 100).round() - paid);
    }
    return o;
  }();

  late final Worth worth = () {
    final by = <String, List<Json>>{};
    for (final x in holdings) {
      (by[holdingGroup(x)] ??= []).add(x);
    }
    int sumOf(List<Json> l, String k) => l.fold(0.0, (t, x) => t + real(x, k) * 100).round();
    final groups = sorted([for (final g in by.entries) HoldingGroup(g.key, g.value, sumOf(g.value, 'value'), sumOf(g.value, 'invested'), sumOf(g.value, 'pledged_value'))], (a, b) => b.value.compareTo(a.value));
    final banks = [for (final b in balances.entries) if (!isCard(b.key)) (b.key, b.value.paise, b.value.at)], hist = sorted(section('net_worth_history'), (a, b) => str(a, 'date').compareTo(str(b, 'date')));
    final missing = [for (final n in list(hist.lastOrNull, 'missing') ?? const []) if (!balances.containsKey(n) && !cardDues.containsKey(n)) '$n'], own = [for (final x in section('other_assets')) Owned(x, kindOf(x), (real(x, 'value') * 100).round(), str(x, 'as_of')), ...myThings];
    return Worth(groups: groups, banks: banks, history: hist, missing: missing, own: own, things: own.fold(0, (t, x) => t + x.paise), loan: loans.fold(0.0, (t, x) => t + x.balance * 100).round(), cards: cardDues.values.fold(0, (a, b) => a + b));
  }();

  /// What you own and entered in the app. Each is a choice of its own, so that two devices can add at once. Older versions kept one list.
  late final List<Json> myAssets = [
    for (final x in pref('assets') is List ? pref('assets') as List : const []) if (x is Map) x.cast<String, dynamic>(),
    for (final x in (map(s, 'prefs') ?? const {}).entries)
      if (x.key.startsWith('own:') && x.value is Map && (x.value as Map)['value'] is Map) {...((x.value as Map)['value'] as Map).cast<String, dynamic>(), 'id': x.key},
  ];
  Prices get prices => (metals: map(map(s, 'funds'), 'metals'), coins: map(map(s, 'funds'), 'coins'));

  /// The same, at what it is worth today, with the provident fund that EPFO told about.
  late final List<Owned> myThings = () {
    final kinds = [for (final x in myAssets) kindOf(x).id], told = pfTold, out = <Owned>[];
    var used = section('holdings').any((h) => h['source'] == 'EPF');
    for (final (i, x) in myAssets.indexed) {
      final k = kindOf(x), only = kinds.where((o) => o == k.id).length == 1, as = str(x, 'as_of');
      if (k.id == 'epf' && only && !used && told != null) {
        used = true;
        if (told.day.compareTo(as) >= 0) {
          out.add(Owned(x, k, told.paise, told.day, from: 'EPFO'));
          continue;
        }
      }
      // What you pay into a scheme shows in your payments, so it can be added by itself.
      final since = only && const {'ppf', 'ssy', 'nps'}.contains(kinds[i]) && real(x, 'monthly') <= 0 ? [for (final e in intoThings[k.id] ?? const <Entry>[]) if (e.day.compareTo(as) > 0) e] : const <Entry>[];
      final w = worthOf(x, today, prices, paid: since.fold(0, (t, e) => t + (e.out ? e.paise : -e.paise)) / 100);
      out.add(Owned(x, k, (w.value * 100).round(), w.day, priced: w.priced, added: since.length));
    }
    if (!used && !kinds.contains('epf') && told != null) out.add(Owned(const {'name': 'EPF', 'kind': 'epf'}, ownKinds.firstWhere((k) => k.id == 'epf'), told.paise, told.day, from: 'EPFO'));
    return out;
  }();

  /// Payments into savings schemes, gold, coins and deposits, by kind.
  late final Map<String, List<Entry>> intoThings = () {
    final o = <String, List<Entry>>{};
    for (final e in all) {
      final k = !e.isOk || e.group == Group.spending && e.byHand ? '' : paidInto('${e.payee} ${e.text}');
      if (k.isNotEmpty) (o[k] ??= []).add(e);
    }
    return o;
  }();

  /// Things that your payments and loans speak of, and that are not on the list yet.
  late final List<({OwnKind kind, int paise, int count, String from})> notListed = () {
    final have = {for (final x in worth.own) x.kind.id, for (final h in holdings) ...switch (h['asset']) { 'crypto' => const ['coin'], 'retirement' => [str(h, 'source').toLowerCase() == 'sukanya' ? 'ssy' : str(h, 'source').toLowerCase()], _ => isMetal(h) ? const ['gold'] : const <String>[] }}, no = pref('notMine') is List ? pref('notMine') as List : const [];
    OwnKind kind(String id) => ownKinds.firstWhere((k) => k.id == id);
    bool open(String id) => !have.contains(id) && !no.contains(id);
    return [
      for (final MapEntry(key: id, value: l) in intoThings.entries)
        if (open(id) && l.any((e) => e.out)) (kind: kind(id), paise: max(0, l.fold(0, (t, e) => t + (e.out ? e.paise : -e.paise))), count: l.where((e) => e.out).length, from: l.map((e) => e.day).reduce((a, b) => a.compareTo(b) < 0 ? a : b)),
      for (final (id, word) in const [('vehicle', r'\b(?:car|bike|vehicle|auto|two.?wheeler|scooter)\b'), ('home', r'\b(?:home|house|housing)\b')])
        if (open(id) && loans.any((x) => RegExp(word, caseSensitive: false).hasMatch(str(x.loan, 'name')))) (kind: kind(id), paise: 0, count: 0, from: ''),
    ];
  }();

  /// Schemes that stand here from a report and typed in as well, so that they count twice.
  late final List<String> doubled = [for (final (id, source) in const [('epf', 'EPF'), ('ppf', 'PPF'), ('nps', 'NPS'), ('ssy', 'Sukanya')]) if (myAssets.any((x) => kindOf(x).id == id) && section('holdings').any((h) => h['source'] == source)) source];
  static String holdingGroup(Json x) => switch (str(x, 'group').replaceFirst(RegExp(r'\s*\(.*\)'), '')) { 'EPF and NPS' => 'EPF, PPF and NPS', final g => g };

  /// Profit booked by selling, after charges, by kind for each financial year. Newest year first.
  late final List<(String, Map<String, int>)> booked = () {
    final o = <String, Map<String, int>>{};
    for (final x in section('realised_results')) {
      final g = str(x, 'group'), n = g.contains('F&O') ? 'Futures and options' : g.startsWith('Mutual') ? 'Mutual funds' : g.startsWith('Intraday') ? 'Intraday shares' : g.startsWith('US') ? 'US shares' : g == 'Crypto' ? 'Crypto' : g.startsWith('Account fees') ? 'Account fees' : 'Shares and ETFs';
      for (final MapEntry(key: y, :value) in (map(x, 'by_year') ?? const {}).entries) {
        final by = o[y.substring(0, min(7, y.length))] ??= {};
        by[n] = (by[n] ?? 0) + ((value as num) * 100).round();
      }
    }
    return sorted([for (final x in o.entries) (x.key, x.value)], (a, b) => b.$1.compareTo(a.$1));
  }();

  /// Money moved into investments, less what came back.
  int investedIn(String m) => inMonth(m).where((e) => e.isOk && e.group == Group.investing).fold(0, (t, e) => t + (e.out ? e.paise : -e.paise));

  // ---- Subscriptions ----
  /// Payments of about the same amount to one payee in at least two of the last five months, the latest within about a month of what is known of that account.
  late final List<Subscription> subs = () {
    final by = <String, List<Entry>>{}, out = <Subscription>[], from = addDays(today, -400), recent = addDays(today, -150);
    for (final e in all) {
      if (e.out && e.isOk && e.payee.isNotEmpty && e.day.compareTo(from) > 0 && regular.contains(e.category)) (by[keyOf(e.payee)] ??= []).add(e);
    }
    for (final MapEntry(key: key, value: es) in by.entries) {
      final used = <Entry>{}, active = <(Entry, List<Entry>)>[];
      for (final a in es) {
        if (used.contains(a) || a.paise < 3000) continue;
        final g = [for (final e in es) if (!used.contains(e) && (e.paise - a.paise).abs() <= a.paise * .12) e], thr = str(through, a.account);
        used.addAll(g);
        final months = {for (final e in g) if (e.day.compareTo(recent) > 0) e.day.substring(0, 7)}, seen = !yes(s, 'smsOn') && thr.isNotEmpty && thr.compareTo(today) < 0 ? thr : today;
        if (months.length >= 2 && daysBetween(seen, a.day) <= 45) active.add((a, g));
      }
      for (final (a, g) in active) {
        final near = addDays(a.day, -55), far = addDays(a.day, -250);
        final old = [for (final e in active.length == 1 ? es : g) if (e.day.compareTo(near) <= 0 && (active.length > 1 || e.day.compareTo(far) > 0 && e.paise > 3000)) e.paise]..sort();
        final usual = old.isEmpty ? 0 : old[old.length >> 1];
        out.add(Subscription('sub:$key${active.length > 1 ? ':${(a.paise / 5e4).round()}' : ''}', a, usual > 0 && a.paise > usual * 1.03 ? usual : 0));
      }
    }
    return sorted(out, (a, b) => b.paise.compareTo(a.paise));
  }();

  // ---- Weekly summary ----
  static String weekOf(String d) => addDays(d, -weekday(d));
  Week _week(String from) {
    final to = addDays(from, 6), l = [for (final e in all) if (e.day.compareTo(from) >= 0 && e.day.compareTo(to) <= 0 && e.counts && !fixed.contains(e.category)) e];
    return Week(from, l, total(l), _sums(l, (e) => e.category.isEmpty ? noCategory : e.category));
  }

  late final Weekly weekly = () {
    final from = addDays(weekOf(today), -7), to = addDays(from, 6), w = _week(from), prev = [for (var i = 1; i <= 4; i++) _week(addDays(from, -7 * i))], avg = prev.fold(0, (t, x) => t + x.spent) / 4;
    final ups = sorted([
      for (final x in w.by.entries)
        () {
          final usual = prev.fold(0, (t, p) => t + (p.by[x.key] ?? 0)) / 4;
          return (category: x.key, spent: x.value, more: x.value - usual);
        }(),
    ], (a, b) => b.more.compareTo(a.more));
    final day = dayIn(today), dim = daysIn(thisMonth), risk = <(BudgetRow, double)>[
      for (final r in budget(thisMonth))
        if ((r.limit ?? 0) > 0 && !r.isFixed && (r.spent > r.limit! || day >= 7 && r.spent / day * dim > r.limit! * 1.05)) (r, max(r.spent.toDouble(), r.spent / day * dim)),
    ];
    // Statements come late. Where they cover too little of the week, a comparison would only show the gap.
    final captured = (list(s, 'entries') ?? const []).cast<Json>(), late = {for (final x in through.entries) if ('${x.value}'.compareTo(to) < 0 && !captured.any((e) => e['account'] == x.key && dayAt(whole(e, 'at')).compareTo(from) >= 0)) x.key};
    final gone = prev.fold(0, (t, x) => t + total(x.entries.where((e) => late.contains(e.account)))), part = avg > 0 && gone > avg * 4 * .2;
    var tip = '';
    final big = ups.where((x) => x.more > 30000), top = big.where((x) => x.category != loose).firstOrNull ?? big.firstOrNull;
    if (top != null && !part) {
      final by = _sums(w.entries.where((e) => (e.category.isEmpty ? noCategory : e.category) == top.category), (e) => e.payee.isEmpty ? 'Unknown payee' : e.payee), b = sorted(by.entries, (a, b) => b.value.compareTo(a.value)).firstOrNull;
      tip = '${categoryName(top.category)} was ${r0(top.more)} more than your usual week.${b == null ? '' : ' ${b.key} was the biggest part, at ${r0(b.value)}.'}';
    }
    return Weekly(from, to, w, prev, avg, part ? const [] : ups, risk, tip, part ? late.toList() : const [], avg > 0 && !part ? (w.spent / avg - 1) * 100 : null);
  }();

  // ---- Shared money ----
  /// Money someone else sends each month. It may come from the 25th of the month before.
  late final List<Json> expected = [...section('expected_money').where((x) => yes(x, 'monthly') && real(x, 'amount') > 0 && !_isOther(x)), ...myShares];

  /// What others pay you each month, as entered in the app.
  late final List<Json> myShares = [for (final x in pref('shares') is List ? pref('shares') as List : const []) if (x is Map && !_isOther(x.cast<String, dynamic>())) x.cast<String, dynamic>()];
  late final int _shared = myShares.fold(0, (t, x) => t + (real(x, 'amount') * 100).round());
  bool _started(Json x) => str(x, 'starts').length < 7 || thisMonth.compareTo(str(x, 'starts').substring(0, 7)) >= 0;
  late final List<Json> laterShares = expected.where((x) => !_started(x)).toList();
  late final List<Share> shares = [
    for (final x in expected.where(_started))
      () {
        final from = '${addMonth(thisMonth, -1)}-25', who = keyOf(str(x, 'name')).split(' '), l = all.where((e) => !e.out && e.isOk && e.day.compareTo(from) >= 0 && who.every(keyOf(e.payee).split(' ').contains)).toList();
        return Share(str(x, 'name'), (real(x, 'amount') * 100).round(), l);
      }(),
  ];

  /// What each person still owes you, by name.
  late final Map<String, List<Debt>> debts = () {
    final o = <String, List<Debt>>{};
    for (final e in all) {
      for (final (i, p) in e.split.cast<Json>().indexed) {
        if (!yes(p, 'settled')) (o[str(p, 'name').trim()] ??= []).add((entry: e, index: i, part: p));
      }
    }
    return o;
  }();
  /// What you owe others for bills they paid. Each is a choice of its own, so that two devices can add at once.
  late final List<Json> owing = [
    for (final x in (map(s, 'prefs') ?? const {}).entries)
      if (x.key.startsWith('owe:') && x.value is Map && (x.value as Map)['value'] is Map) {...((x.value as Map)['value'] as Map).cast<String, dynamic>(), 'id': x.key},
  ]..sort((a, b) => str(a, 'day').compareTo(str(b, 'day')));
  /// What others owe you apart from a payment, such as from a home you left.
  late final List<Json> dues = [
    for (final x in (map(s, 'prefs') ?? const {}).entries)
      if (x.key.startsWith('due:') && x.value is Map && (x.value as Map)['value'] is Map) {...((x.value as Map)['value'] as Map).cast<String, dynamic>(), 'id': x.key},
  ];
  late final int owingAll = owing.fold(0, (t, x) => t + (real(x, 'amount') * 100).round());
  static int owes(List<Debt> l) => l.fold(0, (t, x) => t + (real(x.part, 'amount') * 100).round());

  // ---- F&O ----
  late final List<Json> _fo = section('realised_results').where((x) => str(x, 'group').contains('F&O')).toList();
  late final List<String> foYears = {for (final x in _fo) ...?map(x, 'by_year')?.keys}.toList()..sort();
  double foNet(String y) => _fo.fold(0.0, (t, x) => t + real(map(x, 'by_year'), y) * 100);
  double foCharges(String y) => _fo.where((x) => x['kind'] == 'charges').fold(0.0, (t, x) => t + real(map(x, 'by_year'), y) * 100);
  List<(String, double)> foParts(String y) => [for (final x in _fo) if (real(map(x, 'by_year'), y) != 0) (str(x, 'item'), real(map(x, 'by_year'), y) * 100)];

  /// Results by month, after charges, newest first. Intraday shares are kept apart, because tax treats them differently.
  late final List<FoMonth> foMonths = () {
    const segments = {'index_stock_options', 'index_stock_futures', 'commodity_options', 'commodity_futures'};
    final o = <String, FoMonth>{};
    for (final x in section('trading_months')) {
      if (!segments.contains(x['segment'])) continue;
      final m = o[str(x, 'month')] ??= FoMonth(str(x, 'month'));
      m.net += (real(x, 'net') * 100).round();
      m.charges += (real(x, 'charges') * 100).round();
      m.trades += whole(x, 'trades');
    }
    return sorted(o.values, (a, b) => b.month.compareTo(a.month));
  }();

  // ---- Setup ----
  bool get _apps => (map(s, 'sources') ?? const {}).isNotEmpty;

  /// The app finds payments by itself: from bank SMS, or from the alerts of apps. One of them is enough.
  bool get reads => yes(s, 'smsOn') || yes(s, 'allowed') && _apps;
  /// Alerts of apps, which apps, bank SMS, the file in a cloud, battery, notifications.
  List<bool> get ready => [yes(s, 'allowed'), _apps, yes(s, 'smsOn'), str(s, 'cloud').isNotEmpty && str(s, 'syncError').isEmpty, yes(s, 'battery'), yes(s, 'notify') || !yes(map(s, 'remind'), 'on')];
}

String ordinal(int n) => '$n${n % 100 >= 11 && n % 100 <= 13 ? 'th' : switch (n % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' }}';

class Safe {
  Safe({required this.lines, required this.pool, required this.today, required this.daysLeft, required this.home, required this.savings, required this.spent});
  final List<(String, int, String)> lines;
  final int pool, today, daysLeft, home, savings, spent;
  double get day => pool / daysLeft;
  double get now => day - today;
  bool get over => pool < 0;

  /// What each later day has if nothing more is spent today.
  double get after => daysLeft > 1 ? (pool - today) / (daysLeft - 1) : 0;
}

class LoanRun {
  LoanRun(this.months, this.end, this.interest, this.points);
  final int months;
  final String end;
  final double interest;
  final List<double> points;
}

/// Where the loan stands today. Rupees.
class LoanNow {
  LoanNow(this.loan, {required this.rate, required this.emi, required this.balance, required this.extra, required this.first, required this.from, required this.past, required this.extraFrom, this.isTarget = true, this.fromFile = true});

  /// It gets the extra payment, and it is the loan of the file whose figures the page can change.
  final bool isTarget, fromFile;
  final Json loan;
  final double rate, emi, balance, extra;
  final String first, extraFrom;
  final (double, String) from;
  final int past;
  double get paidShare => real(loan, 'original_amount') <= 0 ? 0 : (1 - balance / real(loan, 'original_amount')).clamp(0, 1).toDouble();

  /// The same after paying [amount] once, now.
  LoanNow after(double amount) => LoanNow(loan, rate: rate, emi: emi, balance: max(0, balance - amount), extra: extra, first: first, from: from, past: past, extraFrom: extraFrom, isTarget: isTarget, fromFile: fromFile);

  /// Months until the loan is paid with [extra] on top of each EMI. Null when it would never end.
  LoanRun? run(double extra) {
    var b = balance, m = first, interest = 0.0, n = 0;
    final points = [b];
    while (b > .5 && n < 600) {
      final i = b * rate / 12;
      interest += i;
      b += i - emi;
      if (b > 0 && m.compareTo(extraFrom) >= 0) b -= min(b, extra);
      if (b >= balance + i) return null;
      b = max(0, b);
      n++;
      points.add(b);
      if (b > .5) m = addMonth(m, 1);
    }
    return LoanRun(n, m, interest, points);
  }
}

class Payday {
  Payday(this.salary, this.month, this.fresh);
  final Entry? salary;

  /// The month this salary pays for.
  final String month;
  final bool fresh;
}

class Step {
  Step(this.id, this.title, this.paise, this.detail);
  final String id, title, detail;
  final int paise;
}

class Steps {
  Steps(this.month, this.list, this.done);
  final String month;
  final List<Step> list;
  final Set<String> done;
  int amount(String id) => list.where((x) => x.id == id || x.id.startsWith('$id:')).fold(0, (t, x) => t + x.paise);
}

class HoldingGroup {
  HoldingGroup(this.name, this.items, this.value, this.invested, this.pledged);
  final String name;
  final List<Json> items;
  final int value, invested, pledged;
}

/// One thing you own, at its worth today. [day] is that of the figure or price, and [added] how many payments since were added.
class Owned {
  Owned(this.x, this.kind, this.paise, this.day, {this.priced = false, this.added = 0, this.from = ''});
  final Json x;
  final OwnKind kind;
  final int paise, added;
  final String day, from;
  final bool priced;
  String get name => str(x, 'name');
  bool get estimate => yes(x, 'estimate');
}

class Worth {
  Worth({required this.groups, required this.banks, required this.history, required this.missing, required this.own, required this.things, required this.loan, required this.cards});
  final List<HoldingGroup> groups;
  final List<(String, int, int)> banks;
  final List<Json> history;
  final List<Owned> own;
  final List<String> missing;
  final int things, loan, cards;
  late final int invested = groups.fold(0, (t, g) => t + g.value), gain = groups.fold(0, (t, g) => t + g.value - g.invested), inBanks = banks.fold(0, (t, b) => t + b.$2);

  /// Savings that you typed in, or that messages told of. The rest of [things] is what you use, such as a car.
  late final int saved = own.fold(0, (t, x) => t + (x.kind.saving ? x.paise : 0));
  int get net => invested + inBanks + things - loan - cards;
}

class Subscription {
  Subscription(this.id, this.last, this.before);

  /// The name of the choice you made about it.
  final String id;
  final Entry last;

  /// What it used to cost, when it went up. 0 otherwise.
  final int before;
  int get paise => last.paise;
  String get name => last.payee;
}

class Week {
  Week(this.from, this.entries, this.spent, this.by);
  final String from;
  final List<Entry> entries;
  final int spent;
  final Map<String, int> by;
}

class Weekly {
  Weekly(this.from, this.to, this.week, this.before, this.average, this.changes, this.risk, this.tip, this.late, this.percent);
  final String from, to, tip;
  final Week week;
  final List<Week> before;
  final double average;
  final List<({String category, int spent, double more})> changes;
  final List<(BudgetRow, double)> risk;
  final List<String> late;

  /// How far above or below the usual week, or null when that cannot be said.
  final double? percent;
  String get words => percent == null ? 'Not complete yet' : '${percent!.abs().toStringAsFixed(0)}% ${percent! > 0 ? 'above' : 'below'} usual';
}

class Share {
  Share(this.who, this.want, this.entries);
  final String who;
  final int want;
  final List<Entry> entries;
  late final int got = entries.fold(0, (t, e) => t + e.paise);
  bool get arrived => got >= want;
}

class FoMonth {
  FoMonth(this.month);
  final String month;
  int net = 0, charges = 0, trades = 0;
}

/// What you chose for a payee before, or else what the words point to.
String likelyCategory(Book b, String payee) {
  final k = keyOf(payee);
  return k.isEmpty ? '' : b.all.where((e) => e.out && e.category.isNotEmpty && e.category != loose && keyOf(e.payee) == k).firstOrNull?.category ?? categoryOfWords(payee);
}
