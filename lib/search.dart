import 'book.dart';
import 'core/json.dart' show dayNumber, daysBetween;
import 'core/typed.dart' show categoryOfWords;
import 'words.dart';

/// What a question asks for.
enum Ask { none, total, last, most, enough }

final _ends = RegExp(r'[?!.]+$');
final _enough = RegExp(r'\s(?:is there |do i have |have i )?(?:enough|afford|can i (?:spend|pay|afford))\s(?:for )?(?:rs\.? ?)?(\d+(?:\.\d+)?)(k|l)?(?=\s)');
final _last = RegExp(r'\s(?:when did (?:i|we) last(?: (?:pay|paid|buy|bought|spend on|go to))?|when was (?:the|my) last|last time(?: (?:i|we))?(?: (?:paid|pay|bought|went to))?|last (?:payment|paid)(?: (?:to|for))?)(?=\s)');
final _most = RegExp(r'\s(?:what (?:was|were|is|are) )?(?:my |the )?(?:biggest|largest|highest|top)(?: (?:payments?|expenses?|spends?))?(?=\s)');
final _total = RegExp(r'\s(?:how much (?:did (?:i|we) (?:spend|pay)|have (?:i|we) (?:spent|paid)|do (?:i|we) spend|(?:went|goes) to|was|is)|how much|what did (?:i|we) spend|total|average|spent|spending)(?=\s)');
final _small = RegExp(r'\s(?:on|for|to|the|my|in|at|of|a|an|since|from)(?=\s)');

/// What was typed into search: words, and "over 5000", "under 200", "october", "oct 2025", "since june", "last month".
/// A question such as "when did I last pay the plumber" says what to do with them.
class Search {
  Search._(this.words, this.when, this.least, this.most, {this.from = '', this.to = '', this.ask = Ask.none, this.months = const [], this.amount = 0, this.day = ''}) : _category = ask == Ask.none && from.isEmpty && months.isEmpty || words.isEmpty ? '' : categoryOfWords(words.join(' '));
  factory Search(String text, String today) {
    var t = ' ${text.toLowerCase().trim().replaceAll(_ends, '').replaceAll(RegExp('[₹,]'), '')} ', when = '', least = 0.0, most = double.infinity, from = '', to = '', ask = Ask.none, amount = 0.0;
    double paise(Match m) => double.parse(m[1]!) * switch (m[2]) { 'k' => 1e3, 'l' => 1e5, _ => 1 } * 100;
    final now = today.substring(0, 7), months = <String>[];
    void question(RegExp r, Ask a) {
      if (ask != Ask.none) return;
      t = t.replaceFirstMapped(r, (m) {
        ask = a;
        if (a == Ask.enough) amount = paise(m);
        return ' ';
      });
    }

    question(_enough, Ask.enough);
    if (ask == Ask.enough) {
      final r = _dayOf(t, today);
      return Search._([for (final w in r.rest.replaceAll(_small, ' ').split(RegExp(r'\s+'))) if (w.isNotEmpty) w], '', 0, most, ask: ask, amount: amount.round(), day: r.day);
    }
    t = t.replaceFirstMapped(RegExp(r'\s(?:over|above|more than|>)\s*(\d+(?:\.\d+)?)(k|l)?(?=\s)'), (m) {
      least = paise(m);
      return ' ';
    });
    t = t.replaceFirstMapped(RegExp(r'\s(?:under|below|less than|<)\s*(\d+(?:\.\d+)?)(k|l)?(?=\s)'), (m) {
      most = paise(m);
      return ' ';
    });
    t = t.replaceFirstMapped(RegExp(r'\s(?:in )?(?:the )?(?:last|past) (\d{1,2}) (days|weeks|months)(?=\s)'), (m) {
      final n = int.parse(m[1]!);
      // The last three months are this one and the two before it.
      from = m[2] == 'months' ? '${addMonth(now, 1 - n)}-01' : addDays(today, 1 - n * (m[2] == 'weeks' ? 7 : 1));
      to = today;
      return ' ';
    });
    t = t.replaceFirstMapped(RegExp(r'\s(?:in )?(this year|last year|in 20\d\d)(?=\s)'), (m) {
      final y = switch (m[1]) { 'this year' => now.substring(0, 4), 'last year' => '${int.parse(now.substring(0, 4)) - 1}', _ => m[1]!.substring(3) };
      from = '$y-01-01';
      to = '$y-12-31'.compareTo(today) < 0 ? '$y-12-31' : today;
      return ' ';
    });
    t = t.replaceFirstMapped(RegExp(r'\s(today|yesterday|this month|last month)(?=\s)'), (m) {
      when = switch (m[1]) { 'today' => today, 'yesterday' => addDays(today, -1), 'this month' => now, _ => addMonth(now, -1) };
      return ' ';
    });
    question(_last, Ask.last);
    question(_most, Ask.most);
    question(_total, Ask.total);
    if (when.isEmpty && from.isEmpty) {
      t = t.replaceAllMapped(RegExp(r'\s((?:since|from) )?([a-z]{3,9})(?:\s+(20\d\d))?(?=\s)'), (m) {
        final i = monthNames.indexWhere((n) => n.toLowerCase() == m[2] || n.toLowerCase().substring(0, 3) == m[2]);
        if (i < 0) return m[0]!;
        final month = '-${'${i + 1}'.padLeft(2, '0')}', year = m[3] ?? (now.substring(4).compareTo(month) >= 0 ? now.substring(0, 4) : '${int.parse(now.substring(0, 4)) - 1}'), at = '$year$month';
        if (m[1] != null && from.isEmpty) {
          from = '$at-01';
          to = today;
        } else if (!months.contains(at)) {
          months.add(at);
        }
        return ' ';
      });
      if (from.isNotEmpty && months.isNotEmpty) {
        // "From June to August".
        to = '${months.removeAt(0)}-31';
      } else if (months.length == 1) {
        when = months.removeAt(0);
      }
      months.sort();
    }
    final asked = ask != Ask.none || from.isNotEmpty || months.isNotEmpty;
    if (asked) t = t.replaceAll(RegExp(r'\s(?:and|vs|versus|or|compared|with)(?=\s)'), ' ').replaceAll(_small, ' ');
    return Search._([for (final w in t.split(RegExp(r'\s+'))) if (w.isNotEmpty) w], when, least, most, from: from, to: to, ask: ask, months: months);
  }

  /// The day that a question names: "today", "friday", "on the 25th", "25 jan". Today when it names none.
  static ({String day, String rest}) _dayOf(String t, String today) {
    var day = today;
    final rest = t.replaceFirstMapped(RegExp(r'\s(?:on |by |for |this |next )*(?:(today|tomorrow|mon(?:day)?|tue(?:sday)?|wed(?:nesday)?|thu(?:rsday)?|fri(?:day)?|sat(?:urday)?|sun(?:day)?)|(?:the )?(\d{1,2})(?:st|nd|rd|th)?(?: ([a-z]{3,9}))?)(?=\s)'), (m) {
      if (m[1] != null) {
        final n = const ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'].indexOf(m[1]!.substring(0, 3));
        day = m[1] == 'today' ? today : m[1] == 'tomorrow' ? addDays(today, 1) : addDays(today, (n - weekday(today)) % 7);
        return ' ';
      }
      final d = int.parse(m[2]!), i = m[3] == null ? -1 : monthNames.indexWhere((n) => n.toLowerCase().startsWith(m[3]!.substring(0, 3)));
      if (d < 1 || d > 31 || m[3] != null && i < 0) return m[0]!;
      var month = i < 0 ? today.substring(0, 7) : '${today.substring(0, 4)}-${'${i + 1}'.padLeft(2, '0')}';
      String at() => '$month-${'${d > daysIn(month) ? daysIn(month) : d}'.padLeft(2, '0')}';
      if (at().compareTo(today) < 0) month = addMonth(month, i < 0 ? 1 : 12);
      day = at();
      return ' ';
    });
    return (day: day, rest: rest);
  }

  final List<String> words, months;
  final String when, from, to, day, _category;
  final double least, most;
  final Ask ask;
  final int amount;

  /// True when it asks for more than words, so that only payments can match.
  bool get special => when.isNotEmpty || least > 0 || most < double.infinity || asks;

  /// True when it can be answered with a figure.
  bool get asks => ask != Ask.none || from.isNotEmpty || months.length > 1;

  bool _in(Entry e) => (when.isEmpty || e.day.startsWith(when)) && (from.isEmpty || e.day.compareTo(from) >= 0 && e.day.compareTo(to) <= 0) && (months.isEmpty || months.contains(e.day.substring(0, 7)));
  bool fits(Entry e) => _in(e) && (least == 0 || e.paise > least) && e.paise < most && (words.every(e.searchText.contains) || _category.isNotEmpty && e.category == _category);
  bool hits(String s) => words.isNotEmpty && words.every(s.toLowerCase().contains);

  /// Matches the start of words, so that short searches do not bring up every page.
  bool starts(String s) => words.isNotEmpty && words.every((w) => ' ${s.toLowerCase()}'.contains(' $w'));
}

/// The answer to a question, as figures. Null when the search is no question, or nothing fits it.
class Answer {
  Answer({required this.above, required this.title, this.detail = '', this.months = const [], this.average, this.count = 0, this.bars = const [], this.top = const [], this.last});
  final String above, title, detail;

  /// The sum of each month, the oldest first.
  final List<(String, int)> months, bars;
  final int? average;
  final int count;
  final List<Entry> top;
  final Entry? last;
}

Answer? answerTo(Search x, Book b) {
  if (!x.asks) return null;
  if (x.ask == Ask.enough) return _enoughFor(x, b);
  final what = upper(x.words.join(' ')), es = b.all.where((e) => e.isOk && x.fits(e)).toList(), spent = es.where((e) => e.counts).toList();
  if (x.ask == Ask.last) {
    if (x.words.isEmpty) return null;
    final e = es.where((e) => e.out).firstOrNull;
    return e == null ? null : Answer(above: what, title: dayMonthYear(e.day), detail: '${r0(e.paise)}${e.account.isEmpty ? '' : e.account == 'Cash' ? ', in cash' : ', from ${e.account}'}', last: e);
  }
  if (spent.isEmpty) return null;
  final when = x.when.length == 7 ? monthYear(x.when) : x.when.isNotEmpty ? dayMonth(x.when) : x.from.isNotEmpty ? '${_dayText(x.from, b)} to ${x.to == b.today ? 'today' : _dayText(_real(x.to), b)}' : x.months.isNotEmpty ? '' : 'All payments';
  final above = [what.isEmpty ? 'Spending' : what, if (when.isNotEmpty) when].join(' · ');
  if (x.ask == Ask.most) return Answer(above: above, title: 'The largest', top: (spent.where((e) => e.out).toList()..sort((a, c) => c.mine.compareTo(a.mine))).take(3).toList());
  final sums = Book.byMonth(spent);
  if (x.months.length > 1) {
    final l = [for (final m in x.months) (m, sums[m] ?? 0)], diff = l.last.$2 - l.first.$2;
    return Answer(above: above, title: r0(total(spent)), months: l, count: spent.length, detail: l.length > 2 ? '${r0(total(spent))} together' : diff == 0 ? 'The same in both' : '${r0(diff.abs())} ${diff > 0 ? 'more' : 'less'} in ${monthName(l.last.$1)}');
  }
  final first = x.from.isNotEmpty ? x.from.substring(0, 7) : x.when.isNotEmpty ? x.when.substring(0, 7) : b.all.last.day.substring(0, 7), end = x.to.isNotEmpty ? x.to.substring(0, 7) : x.when.isNotEmpty ? first : b.thisMonth;
  final all = [for (var m = first; m.compareTo(end) <= 0; m = addMonth(m, 1)) (m, sums[m] ?? 0)];
  // Only whole months tell what a month costs.
  final full = [for (final (m, v) in all) if (m != b.thisMonth && '$m-01'.compareTo(x.from) >= 0 && '$m-01'.compareTo(b.all.last.day.substring(0, 7)) >= 0) v];
  return Answer(above: above, title: r0(total(spent)), count: spent.length, average: full.length < 2 ? null : full.fold(0, (t, v) => t + v) ~/ full.length, bars: all.length < 2 ? const [] : all.length > 12 ? all.sublist(all.length - 12) : all);
}

/// The last day of a month for a day that it may not have.
String _real(String d) {
  final m = d.substring(0, 7), n = daysIn(m);
  return dayIn(d) > n ? '$m-$n' : d;
}

String _dayText(String d, Book b) => d.startsWith(b.today.substring(0, 4)) || daysBetween(b.today, d) < 330 ? dayMonth(d) : dayMonthYear(d);

Answer? _enoughFor(Search x, Book b) {
  final a = b.ahead, days = dayNumber(x.day) - dayNumber(b.today), on = days == 0 ? 'today' : days == 1 ? 'tomorrow' : 'on ${days < 7 ? weekdayName(x.day) : dayMonth(x.day)}', above = '${r0(x.amount)} $on';
  if (a.accounts.isEmpty) return Answer(above: above, title: 'No balance known yet', detail: 'Enter one in Money, or wait for an alert.');
  final r = a.enough(x.amount, x.day);
  if (r == null) return Answer(above: above, title: 'That is too far ahead', detail: 'Sorted knows your balances up to ${dayMonth(a.end)}.');
  return r.lowest >= a.least ? Answer(above: above, title: 'Yes, from ${r.account.name}', detail: 'Its lowest day would be ${r0(r.lowest)}, on ${dayMonth(r.day)}') : Answer(above: above, title: 'Not from one account', detail: '${r.account.name} would be ${r0(a.least - r.lowest)} short on ${dayMonth(r.day)}');
}

/// Questions to try, made from your own payments.
List<String> questions(Book b) {
  if (b.all.isEmpty) return const [];
  final last = addMonth(b.thisMonth, -1), before = addMonth(last, -1), top = Book.byCategory(b.spendingIn(last)).where((c) => !fixed.contains(c.$1)).firstOrNull?.$1, by = <String, int>{};
  for (final e in b.inMonth(last)) {
    if (e.counts && e.out && e.payee.isNotEmpty && e.payee.length < 20) by[e.payee] = (by[e.payee] ?? 0) + 1;
  }
  final who = (by.entries.toList()..sort((a, c) => c.value.compareTo(a.value))).firstOrNull?.key;
  return [
    if (top != null) ...['${shortName(top).toLowerCase()} since ${monthName(addMonth(last, -4)).toLowerCase()}', '${shortName(top).toLowerCase()} ${monthName(before).toLowerCase()} and ${monthName(last).toLowerCase()}'],
    if (who != null) 'when did i last pay ${who.toLowerCase()}',
    'biggest in ${monthName(last).toLowerCase()}',
    if (b.ahead.accounts.isNotEmpty) 'enough for 5000 ${addDays(b.today, (4 - weekday(b.today)) % 7).compareTo(b.ahead.end) <= 0 ? 'on friday' : 'tomorrow'}',
  ];
}
