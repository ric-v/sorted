import 'dart:math';

import 'book.dart';
import 'core/json.dart';
import 'device/device.dart';
import 'words.dart';

// What you save for. Each goal is a choice of its own in the prefs, under goal: and its id. The emergency fund and the extra loan payment were there before, so they keep their own places.

const fundGoal = 'fund', loanGoal = 'loan';

class Goal {
  Goal(this.id, this.kind, this.name, {required this.want, required this.have, required this.monthly, this.by = '', this.end = '', this.seen = 'tell', this.x = const {}, this.early = 0, this.share});

  /// kind: fund, loan, trip or other. seen: how the app knows what is saved, which is tell, tag or balance.
  final String id, kind, name, by, end, seen;
  final int want, have, monthly;
  final Json x;

  /// For a loan: how many months sooner it ends.
  final int early;
  final double? share;

  /// The fund and the loan, which are not kept as a goal.
  bool get isFixed => id == fundGoal || id == loanGoal;
  bool get reached => id != loanGoal && want > 0 && have >= want;
  double get part => share ?? (want <= 0 ? 0 : have / want);
  int get lateBy => by.isEmpty || reached ? 0 : end.isEmpty ? 1 : max(0, monthsApart(end, by));
}

int monthsApart(String a, String b) => (int.parse(a.substring(0, 4)) - int.parse(b.substring(0, 4))) * 12 + int.parse(a.substring(5, 7)) - int.parse(b.substring(5, 7));

/// The month of the next payday. It is this one while a salary that just came has not been shared out.
String firstPay(Book b, [String step = '']) {
  if (b.payday.fresh && step.isNotEmpty && b.pref('pay:${b.payday.month}:$step') == null) return b.payday.salary!.day.substring(0, 7);
  return b.ahead.pay?.day.substring(0, 7) ?? addMonth(b.thisMonth, 1);
}

/// How many salaries come up to the end of the month [by].
int salariesTo(Book b, String by, [String step = '']) => max(0, monthsApart(by, firstPay(b, step)) + 1);

/// The month in which [left] is saved with [monthly], or empty when it never is.
String endOf(Book b, int left, int monthly, [String step = '']) => left <= 0 ? b.thisMonth : monthly <= 0 ? '' : addMonth(firstPay(b, step), min(1200, (left / monthly).ceil()) - 1);

/// What the emergency fund gets each month: your choice, or all that the other goals leave.
int fundMonthly(Book b, int others) => max(0, b.pref('fundMonthly') is num ? roundUp(b.prefOr('fundMonthly', 0) * 100) : b.goal - others);

List<Goal> goalsOf(Book b) {
  final own = [
    for (final MapEntry(key: k, value: v) in (map(b.s, 'prefs') ?? const {}).entries)
      if (k.startsWith('goal:') && v is Map && v['value'] is Map) _own(b, k.substring(5), (v['value'] as Map).cast<String, dynamic>()),
  ]..sort((x, y) => x.by.compareTo(y.by));
  final others = own.fold(0, (t, g) => t + (g.reached ? 0 : g.monthly)), have = roundUp(b.fund * 100), target = b.fundTarget, monthly = fundMonthly(b, others), x = b.loan, r = x?.run(b.extraLoan), alone = x?.run(0);
  return [
    if (target > 0) Goal(fundGoal, 'fund', 'Emergency fund', want: target, have: have, monthly: have >= target ? 0 : monthly, end: endOf(b, target - have, monthly, 'fund')),
    ...own,
    if (x != null && r != null && b.extraLoan > 0) Goal(loanGoal, 'loan', '${str(x.loan, 'name').split(RegExp('[,(]')).first.trim()}, early', want: 0, have: 0, monthly: roundUp(b.extraLoan * 100), end: r.end, early: alone == null ? 0 : alone.months - r.months, share: x.paidShare),
  ];
}

Goal _own(Book b, String id, Json x) {
  final want = roundUp(real(x, 'want') * 100), seen = str(x, 'seen', 'tell'), name = str(x, 'name'), monthly = roundUp(real(x, 'monthly') * 100), from = str(x, 'from');
  final have = switch (seen) {
    // Payments with the tag since the goal was made, on top of what was there.
    'tag' => roundUp(real(x, 'have') * 100) + b.all.where((e) => e.isOk && e.day.compareTo(from) >= 0 && e.tagList.any((t) => t.toLowerCase() == name.toLowerCase())).fold<int>(0, (t, e) => t + (e.out ? e.paise : -e.paise)),
    'balance' => b.balances[str(x, 'account')]?.paise ?? 0,
    _ => roundUp(real(x, 'have') * 100),
  };
  return Goal(id, str(x, 'kind', 'other'), name, want: want, have: max(0, have), monthly: monthly, by: str(x, 'by'), end: endOf(b, want - have, monthly, seen == 'tell' ? 'goal:$id' : ''), seen: seen, x: x);
}

/// Changes a goal, or removes it when [x] is null.
Future<void> saveGoal(Device d, Goal g, Json? x) => d.pref('goal:${g.id}', x == null ? null : {...g.x, ...x});

/// What you save each month and no goal takes. The emergency fund takes the rest as long as you have not said how much it gets.
int unused(Book b, {String but = ''}) {
  final used = b.goals.where((g) => g.id != but && g.id != loanGoal && !(g.id == fundGoal && b.pref('fundMonthly') is! num)).fold(0, (t, g) => t + (g.reached ? 0 : g.monthly));
  return max(0, b.goal - used);
}

/// True while the emergency fund gets whatever is left.
bool fundTakesRest(Book b) => b.pref('fundMonthly') is! num && b.goals.any((g) => g.id == fundGoal && !g.reached);

/// What a usual month costs, to say how long the fund lasts: your limits, or else the average of the last months.
int monthCosts(Book b) {
  final rows = b.budget(b.thisMonth), limits = rows.fold(0, (t, r) => t + (r.limit ?? 0)), emi = rows.any((r) => r.categories.contains('Car loan EMI')) ? 0 : b.loans.fold(0, (t, x) => t + roundUp(x.emi * 100));
  if (limits > 0) return limits + emi;
  final last = b.usualMonths.reversed.take(3).toList();
  return last.isEmpty ? 0 : last.fold(0, (t, m) => t + total(b.spendingIn(m))) ~/ last.length + (last.any((m) => b.spendingIn(m).any((e) => e.category == 'Car loan EMI')) ? 0 : emi);
}

/// The extra payment that ends the loan by the month [by], in whole hundreds of rupees, or null when there is none.
double? extraFor(LoanNow x, String by) {
  for (var low = 0, high = (x.balance / 100).ceil() + 1; ;) {
    if (low >= high) {
      final r = x.run(low * 100.0);
      return r == null || r.end.compareTo(by) > 0 ? null : low * 100.0;
    }
    final mid = (low + high) ~/ 2, r = x.run(mid * 100.0);
    r != null && r.end.compareTo(by) <= 0 ? high = mid : low = mid + 1;
  }
}
