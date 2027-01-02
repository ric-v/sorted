import 'dart:math';

import 'categories.dart';
import 'home_file.dart';
import 'json.dart';
import 'ledger.dart' show keyOf;

// What a home for two comes to: who paid what, what each one bears, and what is left between them. Amounts are in paise.

/// What you said about one payment: {"for": "both" | "me" | "other"}, {"no": true} for one that stays with you, or {"move": true} for money between the two of you.
const homePref = 'home:', homeCatsPref = 'homeCats';

/// The categories that start as shared, and those to choose from besides.
const homeStart = ['Rent', 'Groceries', 'Household bills', internet, homeCare], homeMore = ['Eating out and delivery', rentals, subscriptions, 'Kids', 'Pets', 'Fuel', 'Trips'];

/// A payment as the sums need it. [alt] is the alert behind a statement row, and [paise] leaves out what others owe of it.
typedef HomeRow = ({String id, String alt, String day, bool out, bool counts, String category, String payee, int paise});

/// A payment in the home, yours or the other one's. [id] is its own id for yours, and the one in the file for the other's.
class HomePay {
  const HomePay(this.id, this.day, this.payee, this.paise, this.category, this.by, this.whose);
  final String id, day, payee, category, by, whose;
  final int paise;
}

/// Money from one to the other. Both phones may have seen it.
class HomeMove {
  const HomeMove(this.day, this.paise, this.from, {this.id = '', this.typed = false});
  final String day, from, id;
  final int paise;

  /// Settled by a tap, without a payment.
  final bool typed;
  String get month => day.substring(0, 7);
}

enum SplitBy { half, income, own }

/// How the costs are shared from one month on. [part] is the share in percent of "a", or what [fixed] pays each month.
class HomeSplit {
  const HomeSplit([this.how = SplitBy.half, this.part = 50, this.fixed = 'a', this.paise = 0]);
  factory HomeSplit.of(Json x) => HomeSplit(SplitBy.values.asNameMap()[x['how']] ?? SplitBy.half, whole(x, 'a', 50).clamp(0, 100), x['who'] == 'b' ? 'b' : 'a', max(0, whole(x, 'paise')));
  final SplitBy how;
  final int part, paise;
  final String fixed;
  Json toJson() => {'how': how.name, if (how == SplitBy.income) 'a': part, if (how == SplitBy.own) ...{'who': fixed, 'paise': paise}};

  /// What "a" or "b" bears of [sum].
  int of(String who, int sum) {
    final a = switch (how) {
      SplitBy.half => sum ~/ 2,
      SplitBy.income => (sum * part / 100).round(),
      SplitBy.own => fixed == 'a' ? min<int>(paise, sum) : sum - min<int>(paise, sum),
    };
    return who == 'a' ? a : sum - a;
  }
}

class HomeBill {
  HomeBill(this.id, this.x, this.due, this.who, this.paid);
  final String id;
  final Json x;

  /// The day it is due in this month, and who pays it: "a", "b" or empty.
  final String due, who;
  String get name => str(x, 'name');
  int get paise => whole(x, 'paise');
  bool get monthly => yes(x, 'monthly');

  /// How it was paid, or null while it is open.
  final ({String day, String by, int paise})? paid;
}

class OurHome {
  OurHome(this.x, this.doc, this.rows, this.pref, this.today) {
    final v = pref(homeCatsPref);
    cats = {for (final c in v is List ? v : homeStart) '$c'};
    final who = keyOf(names[other]!).split(' ').where((w) => w.isNotEmpty).toSet(), m = map(shared('monthly'));
    bool isOther(HomeRow r) => who.isNotEmpty && who.every(keyOf(r.payee).split(' ').contains);
    for (final r in rows) {
      final said = map(pref('$homePref${r.id}')) ?? (r.alt.isEmpty ? null : map(pref('$homePref${r.alt}')));
      if (r.day.compareTo('$since-01') < 0 || r.day.compareTo(from) < 0 || r.paise <= 0) continue;
      if (yes(said, 'no')) {
        if (r.out ? r.counts : isOther(r)) kept.add(r.id);
        continue;
      }
      // The sum that was agreed on, from or to the other one, needs no word from you.
      if (yes(said, 'move') || said == null && isOther(r) && !cats.contains(r.category) && m != null && whole(m, 'paise') == r.paise && (m['from'] == other) != r.out) {
        moves.add(r);
        continue;
      }
      if (said == null && isOther(r) && (!r.out || !cats.contains(r.category))) maybe.add(r);
      if (!r.out || !r.counts || said == null && !cats.contains(r.category)) continue;
      mine.add(HomePay(r.id, r.day, r.payee, r.paise, r.category, me, switch (said?['for']) { 'me' => me, 'other' => other, _ => both }));
    }
    for (final who in people) {
      for (final r in (list(map(map(doc, 'own'), who), 'pays') ?? const []).cast<List>()) {
        // Of your own, only those from before this phone knows your payments.
        if (who == me && '${r[1]}'.compareTo(from) >= 0) continue;
        (who == me ? mine : theirs).add(HomePay('${r[0]}', '${r[1]}', '${r[2]}', r[3] as int, '${r[4]}', who, '${r[5]}'));
      }
    }
  }

  static Json? map(dynamic m, [String? k]) => (k == null ? m : m is Map ? m[k] : null) is Map ? ((k == null ? m : (m as Map)[k]) as Map).cast<String, dynamic>() : null;

  /// The state of the device, such as where the file is, and what is in the file.
  final Json x, doc;
  final Iterable<HomeRow> rows;
  final dynamic Function(String) pref;
  final String today;
  late final Set<String> cats;

  /// Your payments and the other one's, in no order.
  final mine = <HomePay>[], theirs = <HomePay>[];

  /// Money between the two of you, as this phone saw it, and payments that may be such.
  final moves = <HomeRow>[], maybe = <HomeRow>[];

  /// Those you keep to yourself.
  final kept = <String>{};

  late final String me = str(x, 'me', 'a'), other = otherOf(me), since = str(doc, 'since');

  /// The first day whose payments this phone knows. Empty for all: it matters on a phone that joined again.
  late final String from = str(x, 'from');
  late final Map<String, String> names = {for (final p in people) p: str(map(map(doc, 'people'), p), 'name')};
  String get name => str(doc, 'name', 'Our home');
  String get theirName => names[other]!;
  String get thisMonth => today.substring(0, 7);

  /// The other phone has put something in.
  late final Json? _their = map(map(doc, 'own'), other);
  bool get joined => _their != null && !yes(_their, 'left');
  bool get otherLeft => yes(_their, 'left');

  dynamic shared(String k) => map(map(doc, 'shared'), k)?['v'];
  Map<String, Json> sharedAs(String start) => {
    for (final e in (map(doc, 'shared') ?? const <String, dynamic>{}).entries)
      if (e.key.startsWith(start) && map(map(e.value), 'v') != null) e.key.substring(start.length): map(map(e.value), 'v')!,
  };

  // ---- A month ----
  late final List<HomePay> all = sorted([...mine, ...theirs], (a, b) => b.day.compareTo(a.day));
  List<HomePay> inMonth(String m) => [for (final p in all) if (p.day.startsWith(m)) p];
  final _sums = <String, int>{};
  int _sum(String m, bool Function(HomePay) which) => all.fold(0, (t, p) => p.day.startsWith(m) && which(p) ? t + p.paise : t);

  /// What was spent for both.
  int together(String m) => _sums[m] ??= _sum(m, (p) => p.whose == both);
  int paidBy(String m, String who) => _sum(m, (p) => p.whose == both && p.by == who);

  /// How it is shared in a month: the latest choice that began by then.
  HomeSplit split(String m) {
    final l = sharedAs('split:').entries.where((e) => e.key.compareTo(m) <= 0).toList()..sort((a, b) => a.key.compareTo(b.key));
    return l.isEmpty ? const HomeSplit() : HomeSplit.of(l.last.value);
  }

  int part(String m, String who) => split(m).of(who, together(m));

  /// What [who] bears of one payment.
  int partOf(HomePay p, String who) {
    if (p.whose != both) return p.whose == who ? p.paise : 0;
    final m = p.day.substring(0, 7), t = together(m);
    return t == 0 ? 0 : (p.paise * part(m, who) / t).round();
  }

  /// Bought by the one for the other alone.
  int boughtFor(String m, String by) => _sum(m, (p) => p.by == by && p.whose == otherOf(by));

  /// Money that went between the two, each once, though both phones may have seen it.
  late final List<HomeMove> between = () {
    final here = [
      for (final r in moves) HomeMove(r.day, r.paise, r.out ? me : other, id: r.id),
      for (final r in (list(map(map(doc, 'own'), me), 'moves') ?? const []).cast<List>()) if ('${r[1]}'.compareTo(from) < 0) HomeMove('${r[1]}', r[2] as int, r[3] == true ? me : other, id: '${r[0]}'),
    ], out = [...here], left = [...here];
    for (final r in (list(_their, 'moves') ?? const []).cast<List>()) {
      final day = '${r[1]}', paise = r[2] as int, from = r[3] == true ? other : me;
      final same = left.where((x) => x.from == from && x.paise == paise && daysBetween(x.day, day).abs() <= 3).firstOrNull;
      same == null ? out.add(HomeMove(day, paise, from)) : left.remove(same);
    }
    for (final e in sharedAs('settled:').entries) {
      if (whole(e.value, 'paise') > 0 && str(e.value, 'day').length == 10) out.add(HomeMove(str(e.value, 'day'), whole(e.value, 'paise'), e.value['from'] == 'b' ? 'b' : 'a', id: e.key, typed: true));
    }
    return sorted(out, (a, b) => b.day.compareTo(a.day));
  }();
  int moved(String m, String from) => between.fold(0, (t, x) => x.month == m && x.from == from ? t + x.paise : t);

  /// Whether what is left goes into the next month.
  bool get carries => shared('carry') != false;

  /// What the other one owes you for this month alone. Below zero you owe.
  int _alone(String m) => part(m, other) - paidBy(m, other) + boughtFor(m, me) - boughtFor(m, other) - moved(m, other) + moved(m, me);
  int before(String m) {
    if (!carries) return 0;
    var t = 0;
    for (var x = since; x.compareTo(m) < 0; x = addMonths('$x-01', 1, 1).substring(0, 7)) {
      t += _alone(x);
    }
    return t;
  }

  int owes(String m) => before(m) + _alone(m);
  late final int owed = owes(thisMonth);

  // ---- What it means for your own money ----
  /// What the other one bears of your own payments, by their id.
  late final Map<String, int> away = {for (final p in mine) if (partOf(p, other) case final n when n > 0) p.id: n};

  /// What you bear of the other one's payments.
  List<(HomePay, int)> bornByMe(String m) => [for (final p in theirs) if (p.day.startsWith(m)) if (partOf(p, me) case final n when n > 0) (p, n)];

  // ---- The budget ----
  late final Map<String, ({int paise, String by, int at})> limits = {
    for (final e in (map(doc, 'shared') ?? const <String, dynamic>{}).entries)
      if (e.key.startsWith('limit:')) if (map(e.value) case final v? when v['v'] is int && (v['v'] as int) > 0) e.key.substring(6): (paise: v['v'] as int, by: str(v, 'by'), at: whole(v, 'u')),
  };
  int get limit => limits.values.fold(0, (t, x) => t + x.paise);

  /// Each category with what the two paid in it, the largest limit or sum first.
  List<({String category, int mine, int theirs, int limit})> budget(String m) {
    final by = <String, (int, int)>{for (final c in limits.keys) c: (0, 0)};
    for (final p in inMonth(m)) {
      if (p.whose != both) continue;
      final (a, b) = by[p.category] ?? (0, 0);
      by[p.category] = p.by == me ? (a + p.paise, b) : (a, b + p.paise);
    }
    return sorted([for (final e in by.entries) (category: e.key, mine: e.value.$1, theirs: e.value.$2, limit: limits[e.key]?.paise ?? 0)], (a, b) => max(b.limit, b.mine + b.theirs) - max(a.limit, a.mine + a.theirs));
  }

  // ---- Bills ----
  List<HomeBill> bills(String m) {
    final pays = inMonth(m), taken = <HomePay>{}, out = <HomeBill>[];
    for (final e in sorted(sharedAs('bill:').entries, (a, b) => whole(a.value, 'day') - whole(b.value, 'day'))) {
      final v = e.value, from = str(v, 'from');
      if (from.length != 7 || (yes(v, 'monthly') ? m.compareTo(from) < 0 : m != from) || str(v, 'name').isEmpty) continue;
      // Someone can take it for one month only.
      final due = addMonths('$m-01', 0, whole(v, 'day', 1).clamp(1, 31)), took = shared('took:${e.key}:$m'), who = people.contains(took) ? '$took' : people.contains(v['who']) ? '${v['who']}' : '', said = map(shared('paid:${e.key}:$m'));
      final words = keyOf(str(v, 'name')).split(' ').where((w) => w.isNotEmpty);
      bool near(HomePay p) => daysBetween(p.day, due).abs() <= 15;
      final p = said != null
          ? null
          : pays.where((p) => !taken.contains(p) && p.whose == both && words.every(keyOf(p.payee).split(' ').contains)).firstOrNull ??
                pays.where((p) => !taken.contains(p) && p.whose == both && near(p) && p.paise == whole(v, 'paise') && (str(v, 'cat').isEmpty || p.category == str(v, 'cat'))).firstOrNull;
      if (p != null) taken.add(p);
      out.add(HomeBill(e.key, v, due, who, said != null ? (day: str(said, 'day', due), by: said['by'] == 'b' ? 'b' : 'a', paise: whole(v, 'paise')) : p == null ? null : (day: p.day, by: p.by, paise: p.paise)));
    }
    return out;
  }

  // ---- What goes out ----
  /// Your part of the file. Payments of days before [from] are not known here, so the file keeps those it has.
  (List<List<Object>>, List<List<Object>>) get send {
    final id = str(doc, 'id'), had = map(map(doc, 'own'), me);
    List<List<Object>> all(String k, List<List<Object>> now) => sorted([for (final r in (list(had, k) ?? const []).cast<List>()) if ('${r[1]}'.compareTo(from) < 0) r.cast<Object>(), ...now], (a, b) {
      final d = '${a[1]}'.compareTo('${b[1]}');
      return d != 0 ? d : '${a[0]}'.compareTo('${b[0]}');
    });
    String short(String s, int n) => (s.length > n ? s.substring(0, n) : s).trim();
    return (
      all('pays', [for (final p in mine) if (p.day.compareTo(from) >= 0) [awayId(id, p.id), p.day, short(p.payee, 80), p.paise, short(p.category, 60), p.whose]]),
      all('moves', [for (final r in moves) [awayId(id, r.id), r.day, r.paise, r.out]]),
    );
  }

  /// Payments of yours in a month that count and do not go out.
  int keptIn(String m) {
    final sent = {for (final p in mine) p.id, for (final r in moves) r.id};
    return rows.where((r) => r.day.startsWith(m) && !sent.contains(r.id)).length;
  }
}
