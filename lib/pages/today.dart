import 'dart:math';

import '../ui.dart';

import '../app.dart';
import '../book.dart' show total;
import '../core/json.dart' show daysBetween;
import '../core/renewals.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../sheets/renewal.dart';
import '../words.dart';
import 'home.dart';
import 'life_look.dart';

/// One look at the whole day: what needs you, what ends soon, and what is safe to spend.
List<Widget> todayPage(BuildContext context) {
  final app = context.app, b = app.book, money = app.shows(Part.money), renewals = app.shows(Part.renewals), documents = app.shows(Part.documents);
  final ends = renewals ? b.ending : const <Renewal>[], other = money && !b.isNew ? moneyNeeds(context) : const <Widget>[], count = ends.length + other.length;
  // At most three lines, so one is kept for the rest of the day.
  final shown = ends.length > 2 && other.isNotEmpty ? 2 : min(3, ends.length), lines = [
    for (final (i, r) in ends.take(shown).indexed) RenewalLine(r, more: i == shown - 1 ? ends.length - shown : 0),
    ...other.take(3 - shown),
  ];
  return [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt.quiet('${weekdayName(b.today)}, ${dayMonth(b.today)}', size: 15),
          const SizedBox(height: 3),
          Heading(switch (count) { 0 => 'Nothing needs you today', 1 => 'One thing needs you', 2 => 'Two things need you', 3 => 'Three things need you', _ => '$count things need you' }),
        ],
      ),
    ),
    if (renewals && b.renewals.isNotEmpty) const Horizon(),
    if (lines.isNotEmpty) Panel(child: Column(children: lines)),
    if (money) const _Money(),
    if (renewals && b.renewals.isEmpty)
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Txt('What ends this year?', size: 19, weight: 600),
            const SizedBox(height: 4),
            const Txt.quiet('Insurance, a PUC certificate, a warranty. Sorted reminds you in time.', size: 15),
            Pills([
              for (final id in const ['car', 'health', 'puc']) Pill(lifeKind(id).name, () => openNewRenewal(context, kind: lifeKind(id)), icon: lifeLook(lifeKind(id), context.look).$1),
              Pill('Something else', () => openNewRenewal(context)),
            ]),
          ],
        ),
      ),
    if (!money && !renewals && !documents) Panel(child: Nothing(Ico.sun, 'Everything is switched off', 'Choose in Setup what Sorted helps you with.')),
  ];
}

/// Something with an end date, in a list.
class RenewalLine extends StatelessWidget {
  const RenewalLine(this.r, {super.key, this.more = 0, this.short = false});
  final Renewal r;

  /// How many others there are that do not show here.
  final int more;

  /// With the days at the right instead of in the text.
  final bool short;
  @override
  Widget build(BuildContext context) {
    final l = context.look, day = endText(r);
    final (icon, color) = lifeLook(r.kind, l);
    return Line(
      lead: Badge(icon, color),
      title: r.name,
      detail: short || r.days < 0 ? day : '$day, ${whenDue(r.days).toLowerCase()}${more > 0 ? ', and $more more' : ''}',
      detailColor: r.days < 0 ? l.warn : null,
      value: short ? timeLeft(r.days) : '',
      valueColor: r.days < 0 ? l.warn : null,
      onTap: () => more > 0 ? context.act.go(Tab.renewals) : openRenewal(context, r.id),
    );
  }
}

/// "Ends 9 January", with the year when it is not near.
String endText(Renewal r) => '${r.days < 0 ? 'Ended' : 'Ends'} ${r.days > 330 || r.days < -300 ? dayMonthYear(r.due) : dayMonth(r.due)}';

class _Money extends StatelessWidget {
  const _Money();
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, safe = b.safe;
    if (b.isNew) return Panel(child: Line(lead: Badge(Ico.wallet, l.good), title: 'Sort your money', detail: 'Payments can add themselves', onTap: () => app.go(Tab.home)));
    final share = safe == null || safe.day <= 0 ? 0.0 : (safe.now / safe.day).clamp(0.0, 1.0);
    return Panel(
      child: InkWell(
        onTap: () => app.go(Tab.home),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
          child: Row(
            children: [
              safe == null ? Badge(Ico.wallet, l.primary, size: 50) : Ring([(safe.now < 0 ? l.bad : l.hue('teal'), share)], size: 52, width: 24),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt.quiet(safe == null ? 'Spent this month' : 'Safe to spend today'),
                    FittedBox(fit: BoxFit.scaleDown, child: Txt(r0(safe == null ? total(b.spendingIn(b.thisMonth)) : max(0, safe.now)), size: 24, weight: 600, height: 1.25, spacing: -.02)),
                  ],
                ),
              ),
              Sign(Ico.right, size: 16, color: l.quiet),
            ],
          ),
        ),
      ),
    );
  }
}

/// The next 90 days as a line, with what ends on it.
class Horizon extends StatelessWidget {
  const Horizon({super.key});
  static const _days = 90, _wide = 44.0;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, near = [for (final r in b.renewals) if (r.days >= 0 && r.days <= _days) r];
    return Panel(
      title: 'Your next 90 days',
      child: near.isEmpty
          ? const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 16), child: Txt('Nothing ends in this time.'))
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: SizedBox(
                height: 136,
                child: LayoutBuilder(
                  builder: (_, c) {
                    final w = c.maxWidth, stems = <Widget>[], dots = <Widget>[], last = [-100.0, -100.0];
                    for (final (i, r) in near.indexed) {
                      final x = r.days / _days * w, at = x.clamp(_wide / 2, w - _wide / 2), first = i.isEven ? 1 : 0;
                      final (icon, color) = lifeLook(r.kind, l);
                      // High and low by turns. One that has no room is a dot on the line.
                      final level = [first, 1 - first].where((k) => at - last[k] >= _wide + 2).firstOrNull;
                      if (level == null) {
                        dots.add(Positioned(left: x - 4, bottom: 23, child: Dot(color)));
                        continue;
                      }
                      last[level] = at;
                      final up = level == 1 ? 84.0 : 38.0;
                      stems.add(Positioned(left: x.clamp(1, w - 1) - 1, bottom: 27, child: Container(width: 2, height: up - 22, color: color.withValues(alpha: .38))));
                      dots.add(
                        Positioned(
                          left: at - _wide / 2,
                          bottom: up,
                          child: Press(
                            onTap: () => openRenewal(context, r.id),
                            label: '${r.name}, ${endText(r)}',
                            scale: .92,
                            radius: 22,
                            child: Container(width: _wide, height: _wide, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: Color.alphaBlend(color.withValues(alpha: .2), l.panel)), child: Sign(icon, color: color)),
                          ),
                        ),
                      );
                    }
                    final months = [
                      for (var m = addMonth(b.thisMonth, 1); daysBetween('$m-01', b.today) <= _days; m = addMonth(m, 1)) (monthName(m), daysBetween('$m-01', b.today) / _days * w),
                    ];
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(left: 0, right: 0, bottom: 26, child: Container(height: 3, decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(2)))),
                        ...stems,
                        ...dots,
                        Positioned(left: 0, bottom: 23, child: Dot(l.text)),
                        const Positioned(left: 0, bottom: 0, child: Txt.quiet('Today', size: 13)),
                        for (final (name, x) in months) if (x > 50 && x < w - 58) Positioned(left: x, bottom: 0, child: Txt.quiet(name, size: 13)),
                      ],
                    );
                  },
                ),
              ),
            ),
    );
  }
}
