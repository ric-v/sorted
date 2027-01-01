import 'json.dart';
import 'parser.dart' show clean;
import 'renewals.dart' show isDay;

// Finds payments that no alert told about. Banks state the balance in some of their messages. Between two of them, the payments here have to add up to the difference.

/// A payment as the finder sees it. It was made between [from] and [to]: the same moment for an alert, a whole day where only the day is known.
///
/// [id] is the name that a stated balance has for it. [free] is one that may not belong here, such as one without an account.
typedef Moved = ({String id, int from, int to, int paise, bool free});

/// Money that left an account, or reached it when [out] is false, without a payment here.
class Gap {
  const Gap(this.account, this.from, this.to, this.paise, this.out);
  final String account;

  /// The times of the two balances it lies between.
  final int from, to;
  final int paise;
  final bool out;
  String get key => '$account|$to';
}

/// Two alerts can come in the wrong order when they are this close.
const _slack = 10 * 60000;

/// The longest time without a balance that still says something.
const _longest = 45 * dayMs;

/// Remembers that [account] held [paise] at [at], after the payment [id] if the message was about one.
void markBalance(Json marks, String account, int paise, int at, [String id = '']) {
  final l = [for (final m in list(marks, account) ?? const []) if (!(id.isNotEmpty && m[2] == id)) m as List];
  if (l.any((m) => m[0] == at)) return;
  l
    ..add([at, paise, id])
    ..sort((a, b) => (a[0] as int) - (b[0] as int));
  // A message can be read twice, as it arrives and from the inbox, seconds apart. The one that belongs to a payment stays.
  for (var k = l.length - 1; k > 0; k--) {
    final x = l[k - 1], y = l[k];
    if (x[1] == y[1] && (y[0] as int) - (x[0] as int) <= 15 * 60000 && ('${x[2]}'.isEmpty || '${y[2]}'.isEmpty)) l.removeAt('${y[2]}'.isEmpty ? k : k - 1);
  }
  marks[account] = l.length > 150 ? l.sublist(l.length - 150) : l;
}

/// The balances of [from] go to [into], which is the same account.
void joinMarks(Json marks, String from, String into) {
  for (final m in (marks.remove(from) as List? ?? const []).cast<List>()) {
    markBalance(marks, into, m[1] as int, m[0] as int, '${m[2]}');
  }
}

final _asOn = RegExp(r'\bas (?:on|of|at)\s+(?:yesterday\W*)?(\d{1,2})[-/. ]?(\d{1,2}|[a-z]{3})[a-z]*[-/. ,]*(\d{4}|\d{2})\b', caseSensitive: false);
const _mon = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/// When the balance in a message was true: at [when], or at the end of an earlier day that it names.
int balanceAt(String body, int when) {
  final m = _asOn.firstMatch(clean(body));
  if (m == null) return when;
  final mon = int.tryParse(m[2]!) ?? _mon.indexOf(m[2]!.toLowerCase()) + 1, y = int.parse(m[3]!), day = '${y < 100 ? 2000 + y : y}-${two(mon)}-${two(int.parse(m[1]!))}';
  return isDay(day) && day.compareTo(dayAt(when)) < 0 ? DateTime.parse(day).add(const Duration(days: 1)).millisecondsSinceEpoch - 1 : when;
}

/// The gaps in one account. [marks] are the balances it stated, the oldest first.
List<Gap> gapsIn(String account, List marks, Iterable<Moved> moved) {
  if (marks.length < 2) return const [];
  final pinned = {for (final m in marks) if ('${m[2]}'.isNotEmpty) '${m[2]}': m[0] as int}, first = marks.first[0] as int, used = <int>{}, out = <Gap>[];
  final all = [
    for (final x in moved)
      switch (pinned[x.id]) {
        null => (from: x.from == x.to ? x.from - _slack : x.from, to: x.from == x.to ? x.to + _slack : x.to, mid: x.from == x.to ? x.from : -1, paise: x.paise, free: x.free),
        // The balance that came with it is the one right after it.
        final at => (from: at, to: at, mid: at, paise: x.paise, free: false),
      },
  ];
  for (var k = 1; k < marks.length; k++) {
    final a = marks[k - 1][0] as int, b = marks[k][0] as int, sure = <int>[], maybe = <int>[];
    for (final (i, x) in all.indexed) {
      if (used.contains(i) || x.from > b || x.to <= a) continue;
      !x.free && x.from > a && x.to <= b ? sure.add(i) : maybe.add(i);
    }
    used.addAll(sure);
    int left = (marks[k][1] as int) - (marks[k - 1][1] as int) - sure.fold<int>(0, (t, i) => t + all[i].paise);
    if (b - a > _longest) continue;
    if (left.abs() >= 100) {
      final fit = _adding(left, [for (final i in maybe) all[i].paise]);
      if (fit != null) {
        used.addAll([for (final i in fit) maybe[i]]);
        left = 0;
      } else {
        // Those most likely in here count, so that only what is missing is asked for.
        for (final i in maybe) {
          final x = all[i];
          if (x.free || x.from <= first || !(x.mid >= 0 ? x.mid > a && x.mid <= b : x.to <= b)) continue;
          used.add(i);
          left -= x.paise;
        }
      }
    }
    if (left.abs() < 100) continue;
    final before = out.lastOrNull;
    // A balance that was told late is off by a payment, and the next one is off by the same the other way.
    if (before != null && before.to == a && (before.out ? -before.paise : before.paise) + left == 0) {
      out.removeLast();
      continue;
    }
    out.add(Gap(account, a, b, left.abs(), left < 0));
  }
  return out;
}

/// Which of [those] add up to [sum], the fewest first. Null when none do.
List<int>? _adding(int sum, List<int> those) {
  final n = those.length > 12 ? 12 : those.length;
  List<int>? best;
  for (var bits = 1; bits < 1 << n; bits++) {
    var t = 0;
    final l = <int>[];
    for (var i = 0; i < n; i++) {
      if (bits >> i & 1 == 0) continue;
      t += those[i];
      l.add(i);
    }
    if ((t - sum).abs() < 100 && (best == null || l.length < best.length)) best = l;
  }
  return best;
}

/// The span of a day, for a payment of which only the day is known.
({int from, int to}) spanOf(String day) {
  final d = DateTime.parse(day);
  return (from: d.millisecondsSinceEpoch, to: DateTime(d.year, d.month, d.day + 1).millisecondsSinceEpoch - 1);
}

/// What is missing from every account since [since], the newest first, without what you have put aside. [rows] are statement rows, as they are in the history.
List<Gap> findGaps(Json marks, Json off, List rows, Iterable<Json> entries, Json dup, int since) {
  final out = <Gap>[];
  for (final MapEntry(key: account, value: m) in marks.entries) {
    final l = [for (final x in m as List) if ((x[0] as int) > since - _longest) x as List];
    if (l.length < 2) continue;
    final from = l.first[0] as int, day = dayAt(from), told = <String>{};
    final moved = <Moved>[];
    for (final e in entries) {
      final a = str(e, 'account'), at = whole(e, 'at'), id = str(e, 'id');
      if (at < from - dayMs || a != account && a.isNotEmpty) continue;
      if (dup[id] case final row?) told.add('$row');
      final hand = yes(e, 'manual') && !yes(e, 'exact'), span = hand ? spanOf(dayAt(at)) : (from: at, to: at), paise = yes(e, 'out') ? -whole(e, 'paise') : whole(e, 'paise');
      moved.add((id: id, from: span.from, to: span.to, paise: paise, free: a.isEmpty || e['status'] != 'ok'));
    }
    for (final r in rows) {
      if (r[2] != account || (r[1] as String).compareTo(day) < 0 || told.contains(r[0])) continue;
      final span = spanOf(r[1] as String);
      moved.add((id: 'h:${r[0]}', from: span.from, to: span.to, paise: r[4] as int, free: false));
    }
    // A foreign payment is only about right, so nothing can be said about the time around it.
    final guessed = [for (final e in entries) if (str(e, 'fx').isNotEmpty && !yes(e, 'fxSure') && e['account'] == account) whole(e, 'at')];
    out.addAll([for (final g in gapsIn(account, l, moved)) if (g.to >= since && !off.containsKey(g.key) && !guessed.any((t) => t > g.from - _slack && t <= g.to + _slack)) g]);
  }
  return sorted(out, (a, b) => b.to - a.to);
}
