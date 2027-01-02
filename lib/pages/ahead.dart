import 'dart:math';

import '../app.dart';
import '../core/ahead.dart' hide isBank;
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../say.dart';
import '../sheets/ahead.dart';
import '../sheets/banks.dart' show openBalance;
import '../ui.dart';
import '../words.dart';

/// "20 January", or the day of the week when it is within six days.
String nearDay(Ahead a, String day) => switch (daysBetween(day, a.today)) { 0 => 'today', 1 => 'tomorrow', <= 6 => weekdayName(day), _ => dayMonth(day) };
String aheadTitle(Ahead a) => a.pay == null ? 'The next ${a.days} days' : 'Up to payday';
String aheadUntil(Ahead a) => a.pay == null ? 'To ${dayMonth(a.end)}' : a.pay!.late ? 'Your salary can come any day' : '${dayMonth(a.end)}, ${whenDue(a.days).toLowerCase()}';

/// What an account is short of, or how low it falls where you keep a reserve.
String shortText(Ahead a, AheadAccount x) => x.lowest < 0 ? '${x.name} is ${r0(-x.lowest)} short' : '${x.name} falls to ${r0(x.lowest)}';

/// An account that runs short, for the list of what needs you.
Widget shortLine(BuildContext context, AheadAccount x) {
  final a = context.app.book.ahead, day = nearDay(a, a.dayOfPoint(a.firstUnderOf(x))), on = day == 'today' || day == 'tomorrow' ? day : 'on $day', why = a.cause(x);
  return Line(lead: Badge(Ico.alert, context.look.warn), title: shortText(a, x), detail: why == null ? upper(on) : 'For ${why.name} $on', onTap: () => context.act.goPlan(Plan.ahead));
}

/// The way to the page, on Today and in Plan.
class AheadLine extends StatelessWidget {
  const AheadLine({super.key});
  @override
  Widget build(BuildContext context) {
    final a = context.app.book.ahead, l = context.look, x = a.short.firstOrNull;
    return Line(lead: Badge(Ico.up, l.hue('teal')), title: aheadTitle(a), detail: x == null ? aheadUntil(a) : shortText(a, x), detailColor: x == null ? null : l.warn, onTap: () => context.act.goPlan(Plan.ahead));
  }
}

List<Color> _colors(Look l) => [l.hue('sand'), l.primary, l.hue('teal')];

List<Widget> aheadPage(BuildContext context) {
  final b = context.app.book, a = b.ahead, l = context.look, shown = a.accounts.take(3).toList();
  final top = [Heading(aheadTitle(a)), Txt.quiet(aheadUntil(a), size: 16)];
  if (a.accounts.isEmpty) {
    return [
      ...top,
      const Panel(child: Nothing(Ico.wallet, 'No balance known yet', 'It starts from what is in each account. An alert or a statement with a balance is enough, or enter it yourself.')),
      ..._unknown(context),
      Padding(padding: const EdgeInsets.only(top: 14), child: Btn('See your accounts', () => context.act.go(Tab.money), wide: true)),
    ];
  }
  return [
    ...top,
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DayLines([for (final (i, x) in shown.indexed) (points: x.points, color: _colors(l)[i], dashed: false, last: x.last)], least: a.least, label: 'Balance of each account up to ${dayMonth(a.end)}', marks: [for (final (i, x) in shown.indexed) (x.lowestAt, x.lowest, x.lowest < a.least ? l.bad : _colors(l)[i])]),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Txt.quiet('Today', size: 13), Txt.quiet(dayMonth(a.end), size: 13)]),
          const SizedBox(height: 8),
          Wrap(spacing: 16, runSpacing: 6, children: [for (final (i, x) in shown.indexed) Row(mainAxisSize: MainAxisSize.min, children: [Dot(_colors(l)[i]), const SizedBox(width: 7), Flexible(child: Txt.quiet(x.name, lines: 1))])]),
        ],
      ),
    ),
    for (final x in a.accounts) _Account(x),
    ..._unknown(context),
    Align(alignment: Alignment.centerLeft, child: Link('What is counted', () => openCounted(context))),
  ];
}

/// Accounts that matter for this page, and whose balance is missing.
List<Widget> _unknown(BuildContext context) => [
  for (final x in context.act.book.ahead.unknown) Panel(child: Line(lead: BankMark(x), title: x, detail: 'Enter its balance to count it too', onTap: () => openBalance(context, x))),
];

class _Account extends StatelessWidget {
  const _Account(this.x);
  final AheadAccount x;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, a = b.ahead, l = context.look, old = x.isOld(a.ms), fix = old ? null : a.fix(x);
    void open() => openAhead(context, x.name);
    final line = Line(
      lead: BankMark(x.name),
      title: x.name,
      detail: old ? 'Last known on ${dayMonth(dayAt(x.told.at))}' : 'Lowest ${switch (nearDay(a, a.dayOfPoint(x.lowestAt))) { 'today' => 'today', 'tomorrow' => 'tomorrow', final d => 'on $d' }}',
      value: r0(x.lowest),
      valueColor: x.lowest < a.least ? l.bad : null,
      onTap: open,
    );
    if (fix == null) return Panel(child: line);
    final day = nearDay(a, fix.by), by = day == 'today' || day == 'tomorrow' ? day : 'by $day';
    return Panel(
      child: Column(
        children: [
          line,
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Txt(fix.from.isEmpty ? 'Add ${r0(fix.paise)} $by' : 'Move ${r0(fix.paise)} from ${fix.from} $by', weight: 550),
                  const SizedBox(height: 4),
                  Txt.quiet(fix.from.isEmpty ? 'No other account can spare that much.' : '${fix.from} can spare it. Its lowest day would be ${r0(fix.rest)}.'),
                  canRemind(context, x) ? Two(top: 12, RemindMove(x.name, short: true), _Dark('See the days', open)) : Padding(padding: const EdgeInsets.only(top: 12), child: _Dark('See the days', open)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A button on a lifted surface.
class _Dark extends StatelessWidget {
  const _Dark(this.text, this.onTap);
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    child: Container(constraints: const BoxConstraints(minHeight: 48), width: double.infinity, alignment: Alignment.center, decoration: BoxDecoration(color: context.look.panel, borderRadius: BorderRadius.circular(14)), child: Txt(text, weight: 550, lines: 1)),
  );
}

typedef DayLine = ({List<int> points, Color color, bool dashed, int last});

/// Balances as steps, one for each day. A dotted line shows where an account runs short.
class DayLines extends StatelessWidget {
  const DayLines(this.lines, {super.key, this.least = 0, this.marks = const [], required this.label});
  final List<DayLine> lines;
  final int least;
  final List<(int, int, Color)> marks;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    label: say(label),
    image: true,
    child: Grow(ms: 700, builder: (t) => CustomPaint(size: const Size(double.infinity, 130), painter: _DayPainter(lines, least, marks, context.look, t))),
  );
}

class _DayPainter extends CustomPainter {
  _DayPainter(this.lines, this.least, this.marks, this.look, this.t);
  final List<DayLine> lines;
  final int least;
  final List<(int, int, Color)> marks;
  final Look look;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    // The salary would press everything else flat, so it only reaches to the top.
    final before = [for (final l in lines) ...l.points.take(l.last + 1)], high = before.fold(least, max), low = min(least, before.fold(least, min)), top = high + max(1, (high - low) * .15), n = lines.fold(1, (m, l) => max(m, l.points.length - 1));
    double x(int i) => i / n * size.width;
    double y(num v) => 8 + (top - min(v, top)) / max(1, top - low) * (size.height - 16);
    final p = Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    for (var d = 0.0; d < size.width; d += 7) {
      canvas.drawLine(Offset(d, y(least)), Offset(d + 1.5, y(least)), p..color = look.quiet.withValues(alpha: .7)..strokeWidth = 1.2);
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(-8, -8, (size.width + 16) * t, size.height + 16));
    for (final l in lines) {
      final path = Path()..moveTo(0, y(l.points.first));
      for (final (i, v) in l.points.indexed.skip(1)) {
        path..lineTo(x(i), y(l.points[i - 1]))..lineTo(x(i), y(v));
      }
      p..color = l.color..strokeWidth = 2.6;
      if (!l.dashed) {
        canvas.drawPath(path, p);
        continue;
      }
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 8) {
          canvas.drawPath(m.extractPath(d, d + 3), p);
        }
      }
    }
    for (final (i, v, c) in marks) {
      canvas.drawCircle(Offset(x(i), y(v)), 7, Paint()..color = look.panel);
      canvas.drawCircle(Offset(x(i), y(v)), 4.5, Paint()..color = c);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DayPainter o) => o.t != t || o.lines != lines || o.look != look;
}
