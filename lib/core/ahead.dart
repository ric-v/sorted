import 'dart:math';

import 'bills.dart' show regularPayments;
import 'json.dart';
import 'ledger.dart';
import 'rows.dart';

// The balance of each bank account up to payday, from what is known to go out and to come in. Money is in paise and days are yyyy-MM-dd.

/// What you chose: what counts, and when to warn.
const aheadBills = 'aheadBills', aheadLoans = 'aheadLoans', aheadDaily = 'aheadDaily', aheadLeast = 'aheadLeast', aheadPay = 'aheadPay', aheadQuiet = 'aheadQuiet', aheadMove = 'aheadMove';

bool isBank(String account) => account.isNotEmpty && account != 'Cash' && !account.toLowerCase().contains('card');

/// Something that changes a balance on a day. Money in is above zero.
class Move {
  Move(this.day, this.name, this.paise, this.kind);
  final String day, name;
  final int paise;

  /// bill, loan or pay.
  final String kind;
}

/// An EMI that goes out on a day of each month.
typedef Emi = ({String name, int paise, int day, String from});

/// The balance that a bank told last, and when.
typedef Told = ({int paise, int at});

/// When the next salary is due, how much, and where it goes.
class Pay {
  Pay(this.day, this.paise, this.account, {this.seen = 0, this.late = false});
  final String day, account;
  final int paise;

  /// How many salaries this was read from. 0 when you entered it.
  final int seen;

  /// Its usual day has passed.
  final bool late;
}

class AheadAccount {
  AheadAccount(this.name, this.now, this.told, this.since, this.moves, this.daily, this.points, this.last);
  final String name;

  /// What is in it now: the balance told last, less the payments since.
  final int now;
  final Told told;
  final int since;
  final List<Move> moves;

  /// What everyday spending takes from it on a usual day.
  final int daily;

  /// The balance at the end of each day. The first is today.
  final List<int> points;

  /// The last day before money comes in again.
  final int last;
  late final int lowest = points.take(last + 1).reduce(min), lowestAt = points.indexOf(lowest);

  /// The first day on which it is under [least], or -1.
  int firstUnder(int least) => points.take(last + 1).toList().indexWhere((v) => v < least);

  /// The balance was told so long ago that it is no reason to warn.
  bool isOld(int ms) => ms - told.at > 10 * dayMs;
}

/// Money to move so that an account does not run short. [from] is empty when no other account can spare it.
typedef Fix = ({String from, int paise, String by, int rest});

class Ahead {
  Ahead({required this.today, required this.ms, required this.pay, required this.days, required this.accounts, required this.least, required this.bills, required this.loans, this.unknown = const []});
  final String today;

  /// Accounts that a salary or an EMI needs, and whose balance nobody has told lately.
  final List<String> unknown;
  final int ms, days, least;
  final Pay? pay;
  final List<AheadAccount> accounts;

  /// All that is known to go out in this time, also where it is not counted.
  final List<Move> bills, loans;
  String get end => dayOf(dayNumber(today) + days);
  String dayOfPoint(int i) => dayOf(dayNumber(today) + i);
  int get daily => accounts.fold(0, (t, a) => t + a.daily);

  /// The accounts that run short, the first to do so first.
  late final List<AheadAccount> short = sorted([for (final a in accounts) if (!a.isOld(ms) && a.firstUnder(least) >= 0) a], (a, b) => a.firstUnder(least) - b.firstUnder(least));
  AheadAccount? account(String name) => accounts.where((a) => a.name == name).firstOrNull;

  int firstUnderOf(AheadAccount a) => a.firstUnder(least);

  /// What makes an account run short: the largest payment of that day, or null when it is everyday spending.
  Move? cause(AheadAccount a) {
    final day = dayOfPoint(a.firstUnder(least)), l = sorted([for (final m in a.moves) if (m.day == day && m.paise < 0) m], (x, y) => x.paise.compareTo(y.paise));
    return l.firstOrNull;
  }

  Fix? fix(AheadAccount a) {
    final at = a.firstUnder(least);
    if (at < 0) return null;
    final need = ((least - a.lowest) / 10000).ceil() * 10000;
    final from = sorted([for (final x in accounts) if (x != a && !x.isOld(ms) && x.now - need >= least && x.lowest - need >= least) x], (x, y) => y.lowest - x.lowest).firstOrNull;
    return (from: from?.name ?? '', paise: need, by: dayOfPoint(max(0, at - 1)), rest: from == null ? 0 : from.lowest - need);
  }

  /// Whether [paise] can go out on [day], and from where. The account with the most to spare.
  ({AheadAccount account, int lowest, String day})? enough(int paise, String day) {
    final at = daysBetween(day, today);
    if (at < 0 || at > days) return null;
    final l = [
      for (final a in accounts)
        () {
          final to = max(at, a.last), rest = a.points.sublist(at, min(to, a.points.length - 1) + 1), low = rest.reduce(min);
          return (account: a, lowest: low - paise, day: dayOfPoint(at + rest.indexOf(low)));
        }(),
    ];
    return sorted(l, (x, y) => y.lowest - x.lowest).firstOrNull;
  }
}

/// The next salary: what you entered, or the usual day of the last three.
Pay? nextPay(List<Payment> rows, dynamic own, String today) {
  final all = sorted([for (final r in rows) if (!r.out && r.category == 'Salary') r], (a, b) => b.day.compareTo(a.day)), most = all.take(6).fold(0, (m, r) => max(m, r.paise));
  // A bonus or a refund of costs can also be called a salary.
  final last = <Payment>[];
  for (final r in all) {
    if (r.paise * 2 >= most && (last.isEmpty || daysBetween(last.last.day, r.day) > 15)) last.add(r);
    if (last.length == 3) break;
  }
  final mine = own is Map ? own.cast<String, dynamic>() : null, at = whole(mine, 'day');
  if (at < 1 && (last.isEmpty || daysBetween(today, last.first.day) > 75)) return null;
  final days = [for (final r in last) int.parse(r.day.substring(8))]..sort(), day = at > 0 ? at : days[days.length ~/ 2];
  final paise = mine == null ? last.first.paise : roundUp(real(mine, 'amount') * 100), account = str(mine, 'account', last.firstOrNull?.account ?? '');
  Pay pay(String d, {bool late = false}) => Pay(d, paise, account, seen: mine == null ? last.length : 0, late: late);
  // The day nearest to a month after the last one, so that the 31st and the 1st count as one rhythm.
  var next = last.isEmpty ? addMonths(today, 0, day) : [for (final n in [0, 1, 2]) addMonths(last.first.day, n, day)].reduce((a, b) => (daysBetween(a, last.first.day) - 30).abs() <= (daysBetween(b, last.first.day) - 30).abs() ? a : b);
  if (last.isEmpty && next.compareTo(today) <= 0) next = addMonths(next, 1, day);
  final over = daysBetween(today, next);
  if (over >= 0 && over <= 5) return pay(dayOf(dayNumber(today) + 1), late: true);
  while (next.compareTo(today) <= 0) {
    next = addMonths(next, 1, day);
  }
  return pay(next);
}

/// The EMIs that are still being paid: those of the file and [own], entered in the app.
List<Emi> emisOf(Json? hist, List own, String today) => [
  for (final x in [...?list(map(hist, 'more'), 'loans'), ...own].whereType<Map>().map((x) => x.cast<String, dynamic>()))
    if (real(x, 'balance') > 0 && real(x, 'emi') > 0 && _runs(x, today)) (name: str(x, 'name', 'Loan').split(RegExp('[,(]')).first.trim(), paise: roundUp(real(x, 'emi') * 100), day: whole(x, 'emi_day', 1), from: str(x, 'paid_from')),
];

/// False once the EMIs since the balance was told have paid it off.
bool _runs(Json x, String today) {
  var b = real(x, 'balance');
  final from = str(x, 'balance_as_of');
  if (from.length < 10) return true;
  for (var n = 1; n < 600; n++) {
    if (addMonths(from, n, 28).compareTo(today) > 0) return true;
    b = b * (1 + real(x, 'yearly_rate') / 12) - real(x, 'emi');
    if (b <= 0) return false;
  }
  return true;
}

Ahead look(List<Payment> rows, {required Map<String, Told> balances, required List<Json> bills, required List<Emi> emis, required int Function(String) timeOf, required dynamic Function(String) pref, required String today, required int ms}) {
  final pay = nextPay(rows, pref(aheadPay), today), days = pay == null ? 30 : daysBetween(pay.day, today), least = roundUp(real({'v': pref(aheadLeast)}, 'v') * 100), on = {for (final k in const [aheadBills, aheadLoans, aheadDaily]) k: pref(k) != false};
  final known = {for (final e in balances.entries) if (isBank(e.key) && ms - e.value.at < 45 * dayMs) e.key: e.value};
  final byDay = sorted(rows, (a, b) => b.day.compareTo(a.day)), recent = [for (final r in byDay) if (daysBetween(today, r.day) <= 60) r];

  // Everyday spending by account, without what is counted as a bill. The dearest days count as much as the tenth part below them, because they are no measure for the next ones.
  final steady = {for (final b in regularPayments(rows, today)) keyOf(str(b, 'name'))}, spent = <String, Map<String, int>>{}, count = <String, int>{};
  for (final r in recent) {
    if (!r.everyday || !r.out || r.day == today || !known.containsKey(r.account) || fixedCategories.contains(r.category) || steady.contains(keyOf(r.payee))) continue;
    (spent[r.account] ??= {}).update(r.day, (v) => v + r.paise, ifAbsent: () => r.paise);
    count.update(r.account, (v) => v + 1, ifAbsent: () => 1);
  }
  final first = byDay.isEmpty ? today : byDay.last.day;
  int daily(String a) {
    if ((count[a] ?? 0) < 8) return 0;
    final l = spent[a]!.values.toList()..sort(), most = l[(l.length * .9).floor().clamp(0, l.length - 1)];
    // Where a statement ends, the days after it say nothing.
    final last = recent.firstWhere((r) => r.account == a).day, over = daysBetween(last, daysBetween(today, first) > 60 ? dayOf(dayNumber(today) - 60) : first) + 1;
    return (l.fold(0, (t, v) => t + min(v, most)) / max(7, over) / 1000).round() * 1000;
  }

  final usual = sorted(count.entries, (a, b) => b.value - a.value).firstOrNull?.key ?? '', main = usual.isNotEmpty ? usual : known.containsKey(pay?.account) ? pay!.account : sorted(known.entries, (a, b) => b.value.paise - a.value.paise).firstOrNull?.key ?? '';

  /// The bank account that paid something like this last.
  String paidFrom(bool Function(Payment) like) => byDay.where((r) => r.out && isBank(r.account) && like(r)).firstOrNull?.account ?? '';
  String or(String a) => a.isEmpty ? main : a;

  final loans = <(String, Move)>[], out = <(String, Move)>[];
  for (final e in emis) {
    for (var n = 0; n <= 2; n++) {
      final d = addMonths(today, n, e.day), left = daysBetween(d, today);
      if (left < 0 || left > days) continue;
      // It may have gone out already, a day early or this morning.
      if (rows.any((r) => r.out && r.paise == e.paise && daysBetween(d, r.day).abs() <= 4)) continue;
      loans.add((or(e.from.isNotEmpty ? e.from : paidFrom((r) => r.paise == e.paise)), Move(d, e.name.toLowerCase().contains('emi') ? e.name : '${e.name} EMI', -e.paise, 'loan')));
    }
  }
  for (final b in bills) {
    final left = whole(b, 'in'), seen = b['src'] == 'seen', card = b['src'] == 'card', name = str(b, 'name'), paise = whole(b, 'paise'), from = str(b, 'account');
    if (left > days || seen && left < -3) continue;
    final day = left < 0 ? today : str(b, 'due');
    // The EMI also shows as a payment that comes back each month.
    if (emis.any((e) => (e.paise - paise).abs() * 50 <= e.paise && (daysBetween(str(b, 'due'), addMonths(str(b, 'due'), 0, e.day)).abs() <= 5))) continue;
    if (!card && from.isNotEmpty && !isBank(from)) continue;
    final k = keyOf(name);
    final a = card
        ? paidFrom((r) => r.category.startsWith('Card bill') && _sameBank(r.payee, from)).ifEmpty(() => paidFrom((r) => r.category.startsWith('Card bill')))
        : from.isNotEmpty
        ? from
        : paidFrom((r) => keyOf(r.payee) == k);
    out.add((or(a), Move(day, name, -paise, 'bill')));
  }

  final moves = [if (on[aheadLoans]!) ...loans, if (on[aheadBills]!) ...out];
  final accounts = <AheadAccount>[
    for (final MapEntry(key: name, value: told) in known.entries)
      () {
        // Payments that came after the balance was told. A statement row has no time, so only later days count.
        final since = [for (final r in recent) if (r.account == name && timeOf(r.id) > told.at) r];
        final now = told.paise + since.fold<int>(0, (t, r) => t + (r.out ? -r.paise : r.paise)), paid = pay != null && pay.account == name, rate = on[aheadDaily]! ? daily(name) : 0;
        final own = sorted([for (final (a, m) in moves) if (a == name) m, if (paid) Move(pay.day, 'Salary', pay.paise, 'pay')], (a, b) => a.day.compareTo(b.day));
        var v = now;
        final points = <int>[];
        for (var i = 0; i <= days; i++) {
          final d = dayOf(dayNumber(today) + i);
          v += own.where((m) => m.day == d).fold<int>(0, (t, m) => t + m.paise) - (i == 0 ? 0 : rate);
          points.add(v);
        }
        return AheadAccount(name, now, told, since.length, own, rate, points, paid ? max(0, days - 1) : days);
      }(),
  ];
  return Ahead(today: today, ms: ms, pay: pay, days: days, accounts: sorted(accounts, (a, b) => a.lowest - b.lowest), least: least, bills: [for (final (_, m) in out) m], loans: [for (final (_, m) in loans) m], unknown: {for (final (a, _) in loans) a, ?pay?.account}.where((a) => isBank(a) && !known.containsKey(a)).toList());
}

bool _sameBank(String payee, String card) {
  final w = keyOf(card).split(' ').first;
  return w.length > 1 && keyOf(payee).contains(w);
}

extension on String {
  String ifEmpty(String Function() or) => isEmpty ? or() : this;
}

/// The same from what the phone keeps, for the morning note.
Ahead aheadOf(Json? hist, Ledger l, List<Payment> rows, List<Json> bills, int ms) {
  final times = {for (final e in l.entries) str(e, 'id'): whole(e, 'at')}, days = {for (final r in rows) if (r.fromFile) r.id: r.day};
  return look(
    rows,
    balances: balancesOf(hist, l.box('balances')),
    bills: bills,
    emis: emisOf(hist, l.prefOf('loans') is List ? l.prefOf('loans') as List : const [], dayAt(ms)),
    timeOf: (id) => times[id] ?? startOf(days[id] ?? '1970-01-01'),
    pref: l.prefOf,
    today: dayAt(ms),
    ms: ms,
  );
}

/// When a day begins here.
int startOf(String day) => DateTime.parse(day).millisecondsSinceEpoch;

/// Balances read here, and those another writer put in the file, whichever is newer.
Map<String, Told> balancesOf(Json? hist, Json? read) {
  final o = <String, Told>{
    for (final a in (list(map(hist, 'more'), 'accounts') ?? const []).cast<Json>())
      if (a['balance'] != null && str(a, 'balance_as_of').isNotEmpty) str(a, 'name'): (paise: (real(a, 'balance') * 100).round(), at: DateTime.parse(str(a, 'balance_as_of').length == 10 ? '${a['balance_as_of']}T00:00:00Z' : str(a, 'balance_as_of')).millisecondsSinceEpoch),
  };
  for (final x in (read ?? const {}).entries) {
    final b = x.value as Json;
    if (!o.containsKey(x.key) || whole(b, 'at') >= o[x.key]!.at) o[x.key] = (paise: whole(b, 'paise'), at: whole(b, 'at'));
  }
  return o;
}
