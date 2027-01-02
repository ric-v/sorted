import 'categories.dart';
import 'json.dart';
import 'ledger.dart';

/// One payment, from a statement or an alert, with every edit applied.
class Payment {
  Payment({required this.id, required this.day, required this.payee, required this.was, required this.account, required this.category, required this.paise, required this.out, required this.fromFile, this.ref = '', this.everyday = false, List? split}) : mine = paise - others(split);
  final String id, day, was, account, ref;
  final int paise;
  final bool out, fromFile;
  String payee, category;
  bool everyday;

  /// The id of the alert behind a statement row.
  String alert = '';

  /// Your own part, when others owe some of it.
  int mine;
}

/// What others owe for a split payment, in paise. Only your own part counts as spending.
int others(List? split) => (split ?? const []).fold(0, (t, s) => t + roundUp(real(s as Json, 'amount') * 100));

/// Statement rows and captured payments as one list. [dup] says which captured payments are on a statement already.
List<Payment> allPayments(Json? hist, Ledger l, Json dup) {
  readLooks(l.box('prefs'));
  final out = <Payment>[], by = <String, Payment>{}, he = l.box('hedits'), hr = l.box('hrules'), ha = l.box('hruleAt');
  for (final a in list(hist, 'rows') ?? const []) {
    final id = a[0] as String, was = a[3] as String, v = a[4] as int, m = a.length > 6 ? a[6] as Json : null, u = whole(m, 'u'), x = map(he, 'h:$id');
    var c = a[5] as String, payee = was;
    final newer = x != null && whole(x, 'ut') > u;
    if (x == null && hr.isNotEmpty) {
      final k = '${keyOf(was)}|${str(m, 'o', c)}';
      if (hr.containsKey(k) && whole(ha, k) > u) c = str(hr, k);
    } else if (newer) {
      if (str(x, 'category').isNotEmpty) c = str(x, 'category');
      if (str(x, 'payee').isNotEmpty) payee = str(x, 'payee');
    }
    c = finer(c, payee);
    final r = Payment(id: id, day: a[1] as String, account: a[2] as String, payee: payee, was: was, category: c, paise: v.abs(), out: v < 0, fromFile: true, ref: str(m, 'r'), everyday: groupOf(c) == 'everyday', split: newer && x.containsKey('split') ? list(x, 'split') : list(m, 'w'));
    out.add(by[id] = r);
  }
  for (final e in l.entries) {
    if (e['status'] != 'ok') continue;
    final s = by[str(dup, str(e, 'id'))], c = finer(str(e, 'category'), str(e, 'payee'), str(e, 'text')), split = list(e, 'split');
    if (s != null) {
      s.alert = str(e, 'id');
      if (he.containsKey('h:${s.id}')) continue;
      if (s.mine == s.paise) s.mine = s.paise - others(split);
      if (s.id != e['dup'] && carries(c, s.category, yes(e, 'edited') || yes(e, 'manual'), yes(e, 'spending'))) {
        s.category = c;
        s.everyday = groupOf(c) == 'everyday';
      }
      continue;
    }
    final p = str(e, 'payee'), o = yes(e, 'out');
    out.add(Payment(id: str(e, 'id'), day: dayAt(whole(e, 'at')), payee: p, was: p, account: str(e, 'account'), paise: whole(e, 'paise'), out: o, category: c, fromFile: false, ref: str(e, 'ref'), everyday: o && yes(e, 'spending') && groupOf(c) == 'everyday', split: split));
  }
  return out;
}

/// One line of the budget in one month, in paise.
class BudgetLine {
  BudgetLine(this.name, this.title, this.limit, this.spent);
  final String name, title;
  final int limit, spent;
}

List<String> lineCategories(Json line) {
  final c = list(line, 'categories'), n = str(line, 'category'), k = n.toLowerCase();
  if (c != null) return c.cast<String>();
  return [
    startCategories.contains(n)
        ? n
        : k.startsWith('rent')
        ? 'Rent'
        : k.startsWith('internet')
        ? 'Internet, rentals, subscriptions'
        : k.startsWith('other day')
        ? loose
        : k.contains('not itemised')
        ? noDetails
        : n,
  ];
}

/// Someone else's share of a fixed cost. It is already taken off the limit in the file, but the full payment leaves the account.
double sharedCost(Json? hist) => (map(map(hist, 'plan'), 'fixed_costs') ?? const {}).values.fold(0.0, (t, v) => v is num && v < 0 ? t - v : t);

List<BudgetLine> budgetOf(Json? hist, Ledger l, List<Payment> rows, String month) {
  final limits = l.box('limits'), all = (list(hist, 'budget') ?? const []).cast<Json>(), names = {for (final x in all) x['category']};
  /// What says the limit of a line: the file, or a newer choice of yours.
  Json latest(Json x) {
    final m = map(limits, str(x, 'category'));
    return m != null && whole(m, 'ut') > whole(x, 'u') ? m : x;
  }

  final lines = [for (final x in all) if (!isRemoved(latest(x))) x];
  lines.addAll([for (final n in limits.keys) if (!names.contains(n) && !isRemoved(map(limits, n)!)) <String, dynamic>{'category': n, 'limit': 0}]);
  double limitOf(Json x) => real(latest(x), 'limit');
  final cats = [for (final x in lines) isRetired(lineCategories(x), limitOf(x)) ? const <String>[] : lineCategories(x)];
  final share = sharedCost(hist), spent = List.filled(lines.length, 0), byPayee = <String, int>{};
  for (var i = lines.length - 1; i >= 0; i--) {
    for (final p in list(lines[i], 'payees') ?? const []) {
      byPayee[keyOf('$p')] = i;
    }
  }
  for (final r in rows) {
    if (!r.everyday || !r.day.startsWith(month)) continue;
    final k = byPayee.isEmpty ? '' : keyOf(r.payee), n = byPayee.entries.where((p) => k.contains(p.key)).firstOrNull?.value ?? lineOf(cats, r.category);
    if (n >= 0) spent[n] += r.out ? r.mine : -r.mine;
  }
  return [
    for (final (i, x) in lines.indexed)
      () {
        final name = str(x, 'category'), cats = lineCategories(x), rent = cats.contains('Rent'), limit = limitOf(x);
        return BudgetLine(name, rent ? 'Rent and home costs' : cats.length == 1 ? cats[0] : name, roundUp((limit + (rent ? share : 0)) * 100), spent[i]);
      }(),
  ];
}

final _fixed = RegExp(r'^(Rent.*|Car loan.*|Insurance|Internet.*|Subscriptions|Rentals)$');

/// Lines that have just passed 80% or 100% of their limit this month. Each step is told once.
List<String> warnings(List<BudgetLine> budget, Ledger l, String month) {
  if (l.box('warned')['month'] != month) l.d['warned'] = <String, dynamic>{'month': month};
  final seen = l.box('warned'), out = <String>[];
  for (final b in budget) {
    // A fixed cost that lands exactly on its limit is not news.
    final step = b.limit <= 0 ? 0 : b.spent > b.limit ? 100 : !_fixed.hasMatch(b.title) && b.spent >= b.limit * 8 ~/ 10 && b.spent < b.limit ? 80 : 0;
    if (step <= whole(seen, b.name)) continue;
    seen[b.name] = step;
    out.add(step == 100 ? '${b.title}: ${rupees(b.spent - b.limit)} over the limit of ${rupees(b.limit)}' : '${b.title}: ${rupees(b.limit - b.spent)} left of ${rupees(b.limit)}');
  }
  return out;
}

const fixedCategories = {'Rent', 'Car loan EMI', 'Insurance'};

/// Spending of the week that starts on [from], without rent, the EMI and insurance.
int weekSpent(Iterable<Payment> rows, String from) {
  final a = dayNumber(from);
  var t = 0;
  for (final r in rows) {
    if (!r.everyday || fixedCategories.contains(r.category)) continue;
    final d = dayNumber(r.day) - a;
    if (d >= 0 && d < 7) t += r.out ? r.mine : -r.mine;
  }
  return t;
}

/// False where statements and alerts cover too little of the week that starts on [from] to compare it.
bool weekCovered(Json? hist, Ledger l, List<Payment> rows, String from) {
  final through = map(hist, 'through'), first = dayNumber(from), to = dayOf(first + 6);
  if (through == null) return true;
  final late = {for (final x in through.entries) if ('${x.value}'.compareTo(to) < 0 && !l.entries.any((e) => e['account'] == x.key && dayAt(whole(e, 'at')).compareTo(from) >= 0)) x.key};
  final gone = [for (final r in rows) if (late.contains(r.account)) r];
  var all = 0, missing = 0;
  for (var i = 1; i <= 4; i++) {
    all += weekSpent(rows, dayOf(first - 7 * i));
    missing += weekSpent(gone, dayOf(first - 7 * i));
  }
  return missing * 5 <= all;
}

/// Money that someone sends each month for a shared cost. [own] holds those entered in the app. It may come from the 25th of the month before.
List<({String who, int want, int got})> shares(Json? hist, List<Payment> rows, String month, [List own = const []]) {
  final from = addMonths('$month-25', -1, 25);
  return [
    for (final x in [...?list(map(hist, 'more'), 'expected_money'), ...own].cast<Json>())
      if (yes(x, 'monthly') && (own.contains(x) || str(x, 'starts').length >= 7 && month.compareTo(str(x, 'starts').substring(0, 7)) >= 0))
        (
          who: str(x, 'name'),
          want: roundUp(real(x, 'amount') * 100),
          got: rows.where((r) => !r.out && r.day.compareTo(from) >= 0 && keyOf(str(x, 'name')).split(' ').every(keyOf(r.payee).split(' ').contains)).fold(0, (t, r) => t + r.paise),
        ),
  ];
}

/// What is still to come from someone who shares a cost, or null when nothing is.
String? waitingFor(Json? hist, List<Payment> rows, String month, [List own = const [], String but = '']) {
  // With someone who shares your home, that is settled there.
  final who = keyOf(but).split(' ').where((w) => w.isNotEmpty);
  final s = shares(hist, rows, month, own).where((s) => s.want > s.got && (who.isEmpty || !who.every(keyOf(s.who).split(' ').contains))).firstOrNull;
  return s == null ? null : '${rupees(s.want - s.got)} from ${s.who} has not arrived yet';
}
