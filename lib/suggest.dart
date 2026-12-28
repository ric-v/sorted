import 'book.dart';
import 'core/json.dart';
import 'core/ledger.dart' show keyOf;
import 'words.dart';

// What the app can propose from the payments it has found, for you to confirm.

/// A place you paid that has no real category yet.
typedef Shop = ({Entry entry, int count, int paise});

/// The places worth sorting first: paid most often, then the largest sums.
List<Shop> shopsToSort(Book b, {Set<String> not = const {}, int most = 5}) {
  final by = <String, List<Entry>>{};
  for (final e in b.all) {
    if (e.out && e.counts && e.payee.isNotEmpty && (e.category.isEmpty || e.category == loose) && !not.contains(keyOf(e.payee))) (by[keyOf(e.payee)] ??= []).add(e);
  }
  final l = [for (final x in by.values) (entry: x.first, count: x.length, paise: total(x))];
  return sorted(l, (a, b) => a.count != b.count && (a.count > 2 || b.count > 2) ? b.count - a.count : b.paise - a.paise).take(most).toList();
}

/// Money that looks like pay: the largest sum that one payer sends about once a month. Null when nothing does.
Entry? likelyPay(Book b) {
  final said = b.all.where((e) => !e.out && e.isOk && e.category == 'Salary').firstOrNull;
  if (said != null) return said;
  final by = <String, List<Entry>>{};
  for (final e in b.all) {
    if (e.out || !e.isOk || e.paise < 800000 || e.category == 'Own transfer' || daysBetween(b.today, e.day) > 130) continue;
    (by['${e.account} ${keyOf(e.payee).split(' ').take(2).join(' ')}'] ??= []).add(e);
  }
  Entry? best;
  for (final l in by.values) {
    final months = {for (final e in l) e.day.substring(0, 7)}, sums = [for (final e in l) e.paise]..sort(), mid = sums[sums.length ~/ 2];
    if (months.length < 2 || l.length > months.length + 1 || l.where((e) => (e.paise - mid).abs() <= mid * .4).length < l.length * .7) continue;
    final last = l.firstWhere((e) => (e.paise - mid).abs() <= mid * .4);
    if (best == null || last.paise > best.paise) best = last;
  }
  return best;
}

/// Payments that repeat every month and are not on your list of bills yet.
/// A place you pay more often than that is a habit, not a bill.
List<Json> likelyBills(Book b) {
  final from = addDays(b.today, -100), times = <String, int>{};
  for (final e in b.all) {
    if (e.out && e.day.compareTo(from) > 0) times[keyOf(e.payee)] = (times[keyOf(e.payee)] ?? 0) + 1;
  }
  return [for (final x in b.upcoming) if (x['src'] == 'seen' && (times[keyOf(str(x, 'name'))] ?? 0) <= 6) x].take(5).toList();
}

typedef Limit = ({String category, int usual, int limit});

/// What each category costs in a usual month, by the last three.
Map<String, int> usualCosts(Book b) {
  if (b.all.isEmpty) return const {};
  final first = b.all.last.day, months = <String>[];
  for (var m = addMonth(b.thisMonth, -1); months.length < 3 && '$m-04'.compareTo(first) >= 0; m = addMonth(m, -1)) {
    months.add(m);
  }
  final sums = <String, int>{};
  for (final m in months) {
    for (final (c, v) in Book.byCategory(b.spendingIn(m))) {
      if (c != noCategory) sums[c] = (sums[c] ?? 0) + v;
    }
  }
  return {for (final x in sums.entries) x.key: x.value ~/ months.length};
}

/// The categories that have a limit already, also as a part of a wide one.
Set<String> limited(Book b) => {for (final r in b.budget(b.thisMonth)) if (r.limit != null) ...r.categories};

/// A monthly limit for the categories you spend most on: what you usually spend, rounded up.
List<Limit> likelyLimits(Book b) {
  final has = limited(b), l = [for (final x in usualCosts(b).entries) if (!regular.contains(x.key) && !fixed.contains(x.key) && !has.contains(x.key)) (category: x.key, usual: x.value, limit: _up(x.value))];
  return sorted(l.where((x) => x.usual >= 50000).toList(), (a, b) => b.usual - a.usual).take(4).toList();
}

/// Rounds up to a figure that is easy to remember.
int _up(int paise) {
  final step = paise < 200000 ? 10000 : paise < 1000000 ? 50000 : 100000;
  return (paise / step).ceil() * step;
}
