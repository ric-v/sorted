import '../book.dart';
import '../core/json.dart';
import '../core/renewals.dart' show Part;
import '../say.dart';
import '../words.dart';

/// What the home screen widget says on each of the next days: when the day starts, a line, an amount, and whether that is good news.
///
/// With [quiet] it has no amount.
/// The later days count on nothing being spent, as it is known now.
List<Json> widgetDays(Json s, Json? hist, int now, {bool quiet = false}) => [
  for (var i = 0; i < 5; i++)
    () {
      final n = DateTime.fromMillisecondsSinceEpoch(now), from = DateTime(n.year, n.month, n.day + i).millisecondsSinceEpoch, b = Book({...s, 'now': i == 0 ? now : from + 3600000}, hist), safe = b.on(Part.money) ? b.safe : null;
      if (quiet || !b.on(Part.money)) return <String, dynamic>{'from': from, 'line': say('Add a payment'), 'sum': '', 'good': true};
      // Without a take-home pay nothing is known to be safe, so it says the same as Today.
      if (safe == null) return <String, dynamic>{'from': from, 'line': say('Spent this month'), 'sum': r0(total(b.spendingIn(b.thisMonth))), 'good': true};
      return <String, dynamic>{'from': from, 'line': say(safe.now < 0 ? 'Over for today' : 'Safe to spend today'), 'sum': r0(safe.now.abs()), 'good': safe.now >= 0};
    }(),
];
