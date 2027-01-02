import '../app.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../sheets/payment.dart' show DayField;
import '../sheets/tax.dart';
import '../tax.dart';
import '../ui.dart';
import '../words.dart';

String inYear(TaxYear t) => 'April ${t.start} to March ${t.start + 1}';
String money(double v) => r0(v * 100);

List<Widget> taxPage(BuildContext context) {
  final app = context.app, t = TaxYear.of(app.book), l = context.look, d = app.device;
  if (t.salary <= 0) {
    return [
      const Heading('Tax'),
      Txt.quiet(inYear(t), size: 16),
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Txt('What is your yearly salary before tax?', size: 19, weight: 600),
            const SizedBox(height: 6),
            const Txt.quiet('Your offer letter or Form 16 has it. The app compares the new and the old regime for you, for people under 60.'),
            SaveField('Yearly salary before tax', null, (x) => d.pref('taxSalary:${t.name}', plain(x)), hint: '₹12,00,000'),
          ],
        ),
      ),
    ];
  }
  final due = t.due, soft = l.primary.withValues(alpha: .4), teal = l.hue('teal'), last = app.book.section('tax_years').where((z) => int.tryParse(str(z, 'year').split('-').first) == t.start - 1).firstOrNull;
  final loss = (list(last, 'items') ?? const []).cast<Json>().where((i) => i['kind'] == 'fno').fold(0.0, (s, i) => s + real(i, 'amount'));
  final split = [
    ('Taken from your salary', l.primary, t.taken.amount),
    if (t.comes >= 1) ('Comes off by March', soft, t.comes),
    if (t.paid >= 1) ('You paid yourself', teal, t.paid),
    if (t.left >= 1) ('Still to pay yourself', l.warn, t.left),
  ];
  return [
    const Heading('Tax'),
    Txt.quiet(inYear(t), size: 16),
    Panel(
      child: InkWell(
        onTap: () => openTaxFigures(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Txt.quiet(t.isOver ? 'Your tax for the year' : 'Your tax for the year, so far', size: 15, weight: 500),
              Align(alignment: Alignment.centerLeft, child: Big(t.total * 100, count: true)),
              const SizedBox(height: 12),
              if (t.total >= 1) ShareBar([for (final x in split) (x.$2, x.$3)]),
              const SizedBox(height: 8),
              for (final (name, color, v) in split) Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [Dot(color), const SizedBox(width: 9), Expanded(child: Txt.quiet(name, size: 15)), Txt(money(v), size: 15, weight: 500)])),
              if (t.back >= 1) Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [Dot(l.good), const SizedBox(width: 9), const Expanded(child: Txt.quiet('Comes back with your return', size: 15)), Txt(money(t.back), size: 15, weight: 500)])),
            ],
          ),
        ),
      ),
    ),
    Panel(
      child: Line(
        lead: Badge(t.left < 1 ? Ico.ok : Ico.cal, t.left < 1 || due == null && !t.isOver ? l.good : l.warn),
        title: t.left < 1 ? 'Nothing to pay yourself' : due != null ? 'Pay ${money(due.amount)} by ${dayMonth(due.day)}' : t.isOver || !t.needsAdvance ? 'Pay ${money(t.left)} with your return' : 'Enough paid for now',
        detail: t.left < 1 ? 'Your salary covers it' : due != null ? 'Advance tax, for ${_why(t)}' : t.isOver ? 'By ${dayMonth(t.returnDay)}' : t.needsAdvance ? 'The next date of your advance tax' : 'Below ₹10,000 there is no advance tax',
        wrap: true,
        onTap: () => openAdvance(context),
      ),
    ),
    Panel(
      child: Column(
        children: [
          Line(lead: Badge(Ico.swap, l.hue('teal')), title: t.isNew ? 'New regime costs less' : 'Old regime costs less', detail: 'Saves you ${money(t.saves)}', onTap: () => openRegimes(context)),
          if (!t.isNew) Line(lead: Badge(Ico.key, l.hue('sand')), title: 'Proofs for your employer', detail: 'Rent, savings and insurance', onTap: () => app.goPlan(Plan.proofs)),
          Line(lead: Badge(Ico.doc, l.violet), title: 'Your return', detail: t.isOver ? '${t.ready} of ${t.needs.length} ready, file by ${dayMonth(t.returnDay)}' : 'Get ready from April, file by ${dayMonth(t.returnDay)}', wrap: true, onTap: () => app.goPlan(Plan.giveIn)),
          if (!t.isOver && t.tax.freeGains > 0) Line(lead: Badge(Ico.up, l.primary), title: 'Gains you can still book', detail: '${money(t.tax.freeGains)} without tax, until 31 March', wrap: true, onTap: () => openFreeGains(context)),
          if (loss < 0) Line(lead: Badge(Ico.shield, l.hue('grey')), title: 'Loss from last year', detail: '${money(-loss)} in F&O, can lower your tax', wrap: true, onTap: () => openOldLoss(context, str(last, 'year'), loss)),
        ],
      ),
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Align(alignment: Alignment.centerLeft, child: Link('This is an estimate', () => openTaxFigures(context))),
    ),
  ];
}

/// What the tax comes from that the salary does not cover.
String _why(TaxYear t) {
  final x = t.tax, l = [
    if (x.sumOf('fno') > 0 || x.sumOf('intraday') > 0) 'F&O',
    if (x.gains.equityLong + x.gains.equityShort + x.gains.otherLong + x.gains.otherShort > 0) 'share gains',
    if (x.sumOf('crypto') > 0) 'crypto',
    if (x.sumOf('dividends') + x.sumOf('interest') > 0) 'dividends and interest',
  ];
  return l.isEmpty ? 'what your salary does not cover' : l.length > 2 ? '${l[0]}, ${l[1]} and more' : l.join(' and ');
}

/// Parts of a whole, side by side.
class ShareBar extends StatelessWidget {
  const ShareBar(this.parts, {super.key});
  final List<(Color, double)> parts;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 14,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (c, v)) in parts.where((p) => p.$2 >= 1).indexed) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(flex: v.round().clamp(1, 1 << 30), child: DecoratedBox(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)))),
          ],
        ],
      ),
    ),
  );
}

// ---- The return ----

List<Widget> returnPage(BuildContext context) {
  final app = context.app, t = TaxYear.of(app.book), l = context.look, n = t.needs.length;
  const signs = {'paper': Ico.doc, 'gains': Ico.up, 'interest': Ico.wallet, 'ais': Ico.shield};
  final colors = {'paper': l.primary, 'gains': l.hue('teal'), 'interest': l.good, 'ais': l.warn};
  void go(Need x) => switch (x.id) {
    'paper' => openTaxPaper(context, ais: false),
    'ais' => t.ais == null ? openTaxPaper(context, ais: true) : app.goPlan(Plan.ais),
    'interest' => openInterest(context),
    _ => openBroker(context, x.name),
  };
  return [
    const Heading('Your return'),
    Txt.quiet('For ${inYear(t)}', size: 16),
    Panel(
      pad: true,
      child: Row(
        children: [
          Ring([(l.primary, t.ready / n)], size: 54, width: 20),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt('${t.ready} of $n ready', size: 19, weight: 600), Txt.quiet('File by ${dayMonth(t.returnDay)}${t.trades ? ', as you trade F&O' : ''}')])),
        ],
      ),
    ),
    Panel(
      child: Column(
        children: [
          for (final x in t.needs)
            InkWell(
              onTap: () => go(x),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                child: Row(
                  children: [
                    Badge(signs[x.id], colors[x.id]!),
                    const SizedBox(width: 13),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(x.name, weight: 550, height: 1.35), Txt.quiet(x.detail)])),
                    const SizedBox(width: 10),
                    x.done ? Sign(Ico.ok, color: l.good) : x.id == 'interest' ? Sign(Ico.right, size: 16, color: l.quiet) : Txt('Add', size: 15, weight: 550, color: l.link),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
    Panel(child: Line(lead: Badge(Ico.doc, l.primary), title: 'Make the tax pack', detail: t.ready == n ? 'For you or your accountant' : 'What is missing is named in it', onTap: () => openPack(context))),
    if (!t.isOver) Note('The year runs until 31 March. What you add now shows where you stand. Add each again after that.', line: 'It is not over yet', inset: 4),
    const Padding(padding: EdgeInsets.fromLTRB(4, 12, 4, 0), child: Txt.quiet('Sorted does not file anything. The pack is for you or your accountant.')),
  ];
}

// ---- The list of the tax department ----

List<Widget> aisPage(BuildContext context) {
  final app = context.app, t = TaxYear.of(app.book), l = context.look, a = t.ais;
  if (a == null) return [const Heading('Compare with AIS'), Panel(child: Nothing(Ico.shield, 'No list yet', 'The AIS is the tax department’s list of what you earned.')), Padding(padding: const EdgeInsets.only(top: 14), child: Btn('Add the AIS', () => openTaxPaper(context, ais: true), primary: true, wide: true))];
  final open = t.open, same = [for (final x in t.compared) if (x.same) x], settled = [for (final x in t.compared) if (x.settled) x];
  Widget row(Differs x) {
    final there = x.more > 0;
    return InkWell(
      onTap: x.same ? null : () => openDiffers(context, x.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(x.name), Txt(x.same ? 'The same' : x.settled ? (x.say == 'ais' ? 'Settled: the tax department' : 'Settled: Sorted') : '${money(x.more.abs())} ${there ? 'more' : 'less'} there', size: 14, color: x.open ? l.warn : l.quiet)])),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Txt(money(x.there), size: 15), if (!x.same) Txt.quiet('Sorted: ${money(x.here)}')]),
            const SizedBox(width: 12),
            x.open ? Sign(Ico.right, size: 16, color: l.quiet) : Sign(Ico.ok, color: l.good),
          ],
        ),
      ),
    );
  }

  return [
    Heading(open.isEmpty ? 'No open differences' : many(open.length, 'difference')),
    const Txt.quiet('Between the tax department and Sorted', size: 16),
    if (open.isNotEmpty) Panel(child: Column(children: [for (final x in open) row(x)])),
    if (settled.isNotEmpty) ...[const Label('Settled'), Panel(top: 0, child: Column(children: [for (final x in settled) row(x)]))],
    if (same.isNotEmpty) ...[const Label('Matches'), Panel(top: 0, child: Column(children: [for (final x in same) row(x)]))],
    if (a.sold > 0) ...[
      const Label('Only in the list'),
      Panel(top: 0, pad: true, child: Fact('Shares and funds sold', money(a.sold), detail: 'The sale price. Sorted knows your gain')),
    ],
    Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Txt.quiet('Read on this device on ${dayMonth(a.day)}, from the AIS PDF you opened. Sorted keeps the amounts and the names of banks and companies, not your PAN or the file.')),
    Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 4), child: Link('Read a newer AIS', () => openTaxPaper(context, ais: true)))),
  ];
}

// ---- Proofs ----

class ProofsPage extends StatefulWidget {
  const ProofsPage({super.key});
  @override
  State<ProofsPage> createState() => _ProofsPageState();
}

class _ProofsPageState extends State<ProofsPage> {
  bool other = false;
  @override
  Widget build(BuildContext context) => RentNote(
    build: (context, note) {
      final app = context.app, b = app.book, t = TaxYear.of(b), l = context.look, d = app.device, missing = missingFor(t, note), by = t.proofsBy, next = t.start + 1;
      final low = t.lowers, c80 = low.where((x) => x.id == 'c80').firstOrNull, health = low.where((x) => x.id == 'health').firstOrNull, paper = b.papers.any((p) => p.kind.id == 'health'), n = t.found['c80']?.length ?? 0;
      Widget row(Ico icon, Color color, String name, String detail, double? v, bool good, VoidCallback tap) => InkWell(
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            children: [
              Badge(icon, color),
              const SizedBox(width: 13),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(name, height: 1.35, weight: 500), Txt(detail, size: 14, color: good ? l.quiet : l.warn)])),
              const SizedBox(width: 10),
              if (v != null && v > 0) Txt(money(v), size: 15),
              const SizedBox(width: 10),
              good ? Sign(Ico.ok, color: l.good) : Sign(Ico.right, size: 16, color: l.quiet),
            ],
          ),
        ),
      );
      const days = ['01-15', '01-31'];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Heading('Proofs for your employer'),
          Txt.quiet(t.isNew ? 'The new regime costs you less, so you need none' : 'The old regime saves you ${money(t.saves)}', size: 16),
          Panel(
            child: Column(
              children: [
                if (t.rent > 0) row(Ico.key, l.hue('teal'), 'Rent', missing.isEmpty ? '${t.rentMonths.length} months paid' : '${many(missing.length, 'thing')} missing', t.rent, missing.isEmpty, () => openRent(context)),
                row(Ico.wallet, l.primary, 'PF and tax-saving funds', c80 == null ? 'Nothing found yet' : n > 0 ? 'From ${many(n, 'payment')}' : 'What you entered', c80?.amount, c80 != null, () => openParts(context)),
                row(Ico.shield, l.good, 'Health insurance', health == null ? 'Nothing found yet' : paper ? 'Policy is in Documents' : 'Add the policy to Documents', health?.amount, health != null && paper, () => health == null ? openParts(context) : app.go(Tab.documents)),
              ],
            ),
          ),
          Panel(
            pad: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Txt('When does your employer ask?'),
                Pills([
                  for (final x in days)
                    Pill(dayMonth('$next-$x'), () {
                      setState(() => other = false);
                      d.pref('taxProofs:${t.name}', by == '$next-$x' ? null : '$next-$x');
                    }, on: by == '$next-$x'),
                  Pill(by.isEmpty || days.any((x) => by == '$next-$x') ? 'Other' : dayMonth(by), () => setState(() => other = true), on: other || by.isNotEmpty && !days.any((x) => by == '$next-$x')),
                ]),
                if (other) DayField(label: 'The day', value: by, first: t.start, last: t.end, set: (v) => d.pref('taxProofs:${t.name}', v)),
                const SizedBox(height: 10),
                Txt.quiet(!d.captures ? 'The Android app reminds you a week before.' : 'Sorted reminds you a week before.'),
              ],
            ),
          ),
          Panel(child: Line(lead: Badge(Ico.doc, l.violet), title: 'One file with all proofs', detail: 'And the figures for Form 124, which was 12BB', wrap: true, onTap: () => openProofs(context, note))),
          const Padding(padding: EdgeInsets.fromLTRB(4, 12, 4, 0), child: Txt.quiet('The Tax page leads here only while the old regime costs you less.')),
        ],
      );
    },
  );
}
