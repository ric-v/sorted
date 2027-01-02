import 'dart:math';

import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/renewals.dart' show Part;
import '../core/json.dart' show two;
import '../look.dart';
import '../parts.dart';
import '../words.dart';

/// This year from January to December: what was spent, next to last year, and the months in which something ends.
class YearView extends StatelessWidget {
  const YearView({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, year = b.thisMonth.substring(0, 4), last = '${int.parse(year) - 1}', by = Book.byMonth(b.all), ends = app.shows(Part.renewals) ? {for (final r in b.renewals) if (r.days >= 0 && r.due.startsWith(year)) r.due.substring(0, 7)} : const <String>{};
    final ms = [for (var i = 1; i <= 12; i++) two(i)], most = ms.fold(1, (t, m) => max(t, max(by['$year-$m'] ?? 0, by['$last-$m'] ?? 0))), sum = ms.fold(0, (t, m) => t + (by['$year-$m'] ?? 0)), before = ms.any((m) => (by['$last-$m'] ?? 0) > 0);
    return Panel(
      title: year,
      right: Txt.quiet('${r0(sum)} spent'),
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Grow(
            builder: (t) => Row(
              children: [
                for (final m in ms)
                  () {
                    final at = '$year-$m', now = at == b.thisMonth, later = at.compareTo(b.thisMonth) > 0, v = by[at] ?? 0, was = by['$last-$m'] ?? 0;
                    return Expanded(
                      child: Press(
                        onTap: later
                            ? ends.contains(at)
                                  ? () => app.go(Tab.renewals)
                                  : null
                            : () {
                                app.go(Tab.home);
                                app.showMonth(at);
                              },
                        label: later ? '${monthYear(at)}${ends.contains(at) ? ', something ends' : ''}' : '${monthYear(at)} ${r0(v)}',
                        selected: now,
                        scale: 1,
                        child: Column(
                          children: [
                            SizedBox(
                              height: 84,
                              child: Stack(
                                alignment: Alignment.bottomCenter,
                                children: [
                                  _bar(20, was <= 0 ? 3 : max(4, was / most * 84 * t), l.lift),
                                  if (v > 0) _bar(11, max(4, v / most * 84 * t), now ? l.primary : l.primary.withValues(alpha: .6)),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Txt(mon1(at), size: 13, height: 1.3, weight: now ? 600 : 400, color: now ? l.text : l.quiet),
                            SizedBox(height: 11, child: ends.contains(at) ? Center(child: Dot(l.hue('amber'))) : null),
                          ],
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ),
          if (before || ends.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 16, runSpacing: 6, children: [Legend(year, l.primary, ''), if (before) Legend(last, l.lift, ''), if (ends.isNotEmpty) Legend('Something ends', l.hue('amber'), '')]),
          ],
        ],
      ),
    );
  }

  Widget _bar(double w, double h, Color c) => Container(width: w, height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(5)));
}
