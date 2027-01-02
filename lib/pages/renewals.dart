import 'dart:math';

import '../ui.dart';

import '../app.dart';
import '../core/renewals.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../sheets/renewal.dart';
import '../words.dart';
import 'car.dart' show CarLines;
import 'life_look.dart';
import 'today.dart' show RenewalLine;

/// Everything with an end date, the next to end first.
List<Widget> renewalsPage(BuildContext context) => const [_Renewals()];

class _Renewals extends StatefulWidget {
  const _Renewals();
  @override
  State<_Renewals> createState() => _RenewalsState();
}

class _RenewalsState extends State<_Renewals> {
  String group = '';
  @override
  Widget build(BuildContext context) {
    final all = context.app.book.renewals, on = all.any((r) => r.kind.group == group) ? group : '', shown = [for (final r in all) if (on.isEmpty || r.kind.group == on) r];
    Widget part(String name, bool Function(Renewal) fits) {
      final l = shown.where(fits).toList();
      return l.isEmpty ? const SizedBox() : Panel(title: name, child: Column(children: [for (final r in l) RenewalLine(r, short: true)]));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageTop('Renewals', 'Everything with an end date'),
        if (context.app.shows(Part.vehicle)) const CarLines(),
        if (all.isEmpty)
          const Panel(child: Nothing(Ico.cal, 'Nothing here yet', 'Add your car insurance, a warranty or your passport, and Sorted reminds you before it ends.'))
        else ...[
          _Year(all),
          GroupPills({for (final r in all) r.kind.group}, on, (g) => setState(() => group = g)),
          part('Ended', (r) => r.days < 0),
          part('In the next 30 days', (r) => r.days >= 0 && r.days <= 30),
          part('Later', (r) => r.days > 30 && r.days <= 730),
          part('Years away', (r) => r.days > 730),
        ],
        const SizedBox(height: 16),
        Btn('Add a renewal', () => openNewRenewal(context), primary: all.isEmpty, wide: true),
      ],
    );
  }
}

/// The name of a page, with a line below.
class PageTop extends StatelessWidget {
  const PageTop(this.title, this.text, {super.key});
  final String title, text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Heading(title), const SizedBox(height: 2), Txt.quiet(text, size: 15)]));
}

/// All, Vehicle, Home and so on, as far as there is something in them.
class GroupPills extends StatelessWidget {
  const GroupPills(this.have, this.on, this.set, {super.key});
  final Set<String> have;
  final String on;
  final ValueChanged<String> set;
  @override
  Widget build(BuildContext context) => have.length < 2
      ? const SizedBox()
      : Pills(top: 16, scroll: true, [Pill('All', () => set(''), on: on.isEmpty), for (final g in lifeGroups) if (have.contains(g)) Pill(g, () => set(g), on: on == g)]);
}

/// What the next 12 months cost, and when.
class _Year extends StatelessWidget {
  const _Year(this.all);
  final List<Renewal> all;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, cost = yearCost(all), months = [for (var i = 0; i < 12; i++) addMonth(b.thisMonth, i)];
    final by = {for (final m in months) m: [for (final r in all) if (r.days >= 0 && r.due.startsWith(m)) r]}, n = by.values.fold(0, (a, x) => a + x.length), most = by.values.fold(1, (a, x) => max(a, x.length)).clamp(1, 5);
    return Panel(
      title: 'Next 12 months',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Txt(cost > 0 ? r0(cost) : n == 0 ? 'Nothing ends' : n == 1 ? 'One thing ends' : '$n things end', size: 32, weight: 600, height: 1.2, spacing: -.03),
            Txt.quiet(cost > 0 ? 'at the last prices, about ${r0((cost / 12000).round() * 1000)} a month' : 'Add what they cost to see the sum.'),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, m) in months.indexed) ...[
                  if (i > 0) const SizedBox(width: 3),
                  Expanded(
                    child: Semantics(
                      label: by[m]!.isEmpty ? null : '${monthYear(m)}: ${by[m]!.map((r) => r.name).join(', ')}',
                      child: Column(
                        children: [
                          SizedBox(height: most * 14.0, child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [for (final r in by[m]!.take(5)) Padding(padding: const EdgeInsets.only(bottom: 4), child: Dot(lifeLook(r.kind, l).$2, size: 10))])),
                          Container(height: 3, decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(2))),
                          const SizedBox(height: 5),
                          ExcludeSemantics(child: Txt.quiet(mon1(m), size: 13)),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
