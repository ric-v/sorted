import '../book.dart';
import '../core/json.dart';
import '../core/renewals.dart' show Part;
import '../say.dart';
import '../words.dart';

/// What the notification that stays is set to. Kept as a note of this phone.
class Stay {
  const Stay({this.on = false, this.shows = 'safe', this.buttons = const ['add', 'pay', 'sort'], this.back = true});
  factory Stay.of(String? note) {
    final p = (note ?? '').split('|');
    return p.length < 4 ? const Stay() : Stay(on: p[0] == 'on', shows: p[1], buttons: [for (final b in p[2].split(',')) if (choices.containsKey(b)) b], back: p[3] != 'morning');
  }
  static const choices = {'add': 'Add', 'pay': 'Pay', 'sort': 'Sort', 'photo': 'Photo', 'find': 'Search'};

  /// Android has room for three.
  static const most = 3;
  final bool on, back;

  /// "safe", "spent" or "none".
  final String shows;
  final List<String> buttons;
  Stay copy({bool? on, String? shows, List<String>? buttons, bool? back}) => Stay(on: on ?? this.on, shows: shows ?? this.shows, buttons: buttons ?? this.buttons, back: back ?? this.back);
  @override
  String toString() => '${on ? 'on' : 'off'}|$shows|${buttons.join(',')}|${back ? 'back' : 'morning'}';
}

/// All that shows outside the app: what the widgets and the notification say on each of the next days, and their fixed words. Java only draws it.
Json glance(Json s, Json? hist, int now, {Stay stay = const Stay(), bool quiet = false, bool quietNotice = false}) {
  final sort = Book({...s, 'now': now}, hist).toReview.length;
  return {
    'days': widgetDays(s, hist, now, quiet: quiet),
    'words': {
      for (final e in Stay.choices.entries) e.key: say(e.value),
      'spent': say('Spent today'), 'toSort': say('To sort'), 'coming': say('Coming up'), 'nothing': say('Nothing is due soon'), 'hint': say('250 lunch'), 'locked': say('Open the phone to see today'), 'channel': say('Always there'), 'failed': say('It could not be saved'), 'again': say('Open Sorted and try again.'), 'undo': say('Undo'), 'change': say('Change'),
    },
    'sort': sort,
    'sortText': say(many(sort, 'payment')),
    if (stay.on) 'stay': {'shows': stay.shows, 'back': stay.back, 'buttons': stay.buttons, 'days': widgetDays(s, hist, now, quiet: quietNotice || stay.shows == 'none', shows: stay.shows)},
  };
}

/// One map for each of the next days: when it starts, a line, an amount and whether that is good news; what was spent, how much of the month is used (-1 when that is not known), what is left, and what is due next.
///
/// With [quiet] there are no amounts. The later days count on nothing being spent, as it is known now.
List<Json> widgetDays(Json s, Json? hist, int now, {bool quiet = false, String shows = 'safe'}) => [
  for (var i = 0; i < 5; i++)
    () {
      final n = DateTime.fromMillisecondsSinceEpoch(now), from = DateTime(n.year, n.month, n.day + i).millisecondsSinceEpoch, b = Book({...s, 'now': i == 0 ? now : from + 3600000}, hist), money = b.on(Part.money), safe = money ? b.safe : null;
      final spent = money ? total(b.spendingIn(b.thisMonth).where((e) => e.day == b.today).toList()) : 0, month = money ? total(b.spendingIn(b.thisMonth)) : 0, left = safe == null ? 0 : safe.pool - safe.today, before = safe == null ? 0 : total(b.spendingIn(b.thisMonth).where((e) => !fixed.contains(e.category)).toList());
      final due = _due(b, quiet);
      final (line, sum, good) = quiet || !money
          ? (say('Add a payment'), '', true)
          : shows == 'spent'
          ? (say('Spent today'), r0(spent), true)
          // Without a take-home pay nothing is known to be safe, so it says the same as Today.
          : safe == null
          ? (say('Spent this month'), r0(month), true)
          : (say(safe.now < 0 ? 'Over for today' : 'Safe to spend today'), r0(safe.now.abs()), safe.now >= 0);
      return <String, dynamic>{
        'from': from, 'line': line, 'sum': sum, 'good': good,
        'spent': quiet || !money ? '' : r0(spent),
        'share': quiet || safe == null || before + left <= 0 ? -1 : (before * 100 / (before + (left > 0 ? left : 0))).round().clamp(0, 100),
        'left': quiet || !money ? '' : safe == null ? r0(month) : say('${r0(left.abs())} ${left < 0 ? 'over' : 'left'}'),
        'for': quiet || !money ? '' : safe == null ? say('spent this month') : say(safe.daysLeft == 1 ? 'for today' : 'for ${safe.daysLeft} days'),
        'due': due.$1, 'dueSum': due.$2,
      };
    }(),
];

/// The next three bills and things that end, by day, and what the bills of the next 30 days come to.
(List<List<String>>, String) _due(Book b, bool quiet) {
  final l = <(int, List<String>)>[];
  var sum = 0;
  if (b.on(Part.money)) {
    for (final x in b.upcoming) {
      final n = daysBetween(str(x, 'due'), b.today), paise = whole(x, 'paise');
      if (n < 0 || n > 30) continue;
      sum += paise;
      l.add((n, [str(x, 'name'), say(_when(n, str(x, 'due'))), quiet || paise == 0 ? '' : r0(paise), x['src'] == 'card' ? 'card' : 'bill']));
    }
  }
  if (b.on(Part.renewals)) {
    for (final r in b.renewals) {
      if (r.days < 0 || r.days > 30) continue;
      l.add((r.days, [r.name, say(r.days < 2 ? 'Ends ${r.days == 0 ? 'today' : 'tomorrow'}' : 'Ends ${dayMonth(r.due)}'), '', 'ends']));
    }
  }
  return ([for (final x in sorted(l, (a, b) => a.$1 - b.$1).take(3)) x.$2], quiet || sum == 0 ? '' : r0(sum));
}

String _when(int n, String day) => n < 2 ? (n == 0 ? 'Today' : 'Tomorrow') : n < 7 ? weekdayDay(day) : dayMonth(day);
