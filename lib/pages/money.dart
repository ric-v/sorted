import 'dart:math';

import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../sheets/banks.dart';
import '../sheets/own.dart';
import '../sheets/payment.dart' show dayName;
import '../sheets/statements.dart';
import '../ui.dart';
import '../words.dart';
import 'home.dart' show FlowBars, MonthBars, MonthSteps;

/// When a balance was true: "today at 9:30 am", or the day.
String asOf(Book b, int at) {
  final d = dayAt(at);
  return d == b.today ? 'Today at ${clockAt(at)}' : dayName(b, d);
}

const _parts = ['blue', 'teal', 'orange', 'mauve', 'green', 'amber'];

/// All your bank accounts and cards on one page.
List<Widget> moneyPage(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, m = app.month, now = m == b.thisMonth, pots = b.pots(m), banks = [for (final p in pots) if (!p.card) p], cards = [for (final p in pots) if (p.card) p];
  if (pots.isEmpty) {
    return [
      const Heading('Money'),
      Panel(child: Nothing(Ico.wallet, 'No accounts yet', app.device.captures ? 'They show here with their first alert or statement.' : 'They show here with their first statement.')),
      Pills([Btn('Choose your banks and cards', () => openAccounts(context), primary: true), Btn('Add a statement', () => openStatements(context))]),
    ];
  }
  final have = b.inAccounts, owe = b.onCards, known = [for (final p in banks) if (p.balance != null) p], without = banks.where((p) => p.balance == null && p.name != 'Cash').length, oldest = known.isEmpty ? 0 : known.map((p) => p.at).reduce(min);
  return [
    const Heading('Money'),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _Figure('In your banks', have == null ? 'Not known yet' : r0(have), null)),
              if (cards.isNotEmpty) Expanded(child: _Figure('Due on cards', owe == null ? 'No bill seen' : r0(owe), (owe ?? 0) > 0 ? l.violet : null)),
            ],
          ),
          if (known.length > 1) ...[const SizedBox(height: 16), Strip([for (final (i, p) in known.indexed) (p.label, l.hue(_parts[i % _parts.length]), max(0, p.balance!))])],
          if (have != null && (owe ?? 0) > 0) Padding(padding: const EdgeInsets.only(top: 12), child: Txt.quiet(have >= owe! ? '${r0(have - owe)} is left after the card bills' : 'The card bills are ${r0(owe - have)} more than that')),
          if (without > 0 && have != null || oldest > 0 && daysBetween(b.today, dayAt(oldest)) > 7)
            Note('A balance comes from the last alert or statement that shows one.${without > 0 && have != null ? without == 1 ? ' 1 account has none yet, and is not in the total.' : ' $without accounts have none yet, and are not in the total.' : ''}', line: 'How current this is'),
        ],
      ),
    ),
    MonthSteps(app),
    if (banks.isNotEmpty) Panel(title: 'Bank accounts', top: 8, child: Column(children: [for (final p in banks) _PotLine(p, now)])),
    if (cards.isNotEmpty) Panel(title: 'Credit cards', child: Column(children: [for (final p in cards) _PotLine(p, now)])),
    Fold('Money in and out', [FlowBars(m)]),
    if (cards.isNotEmpty) Fold('Card spending by month', [MonthBars(Book.byMonth(b.all.where((e) => isCard(e.account))), m, context.act.showMonth)]),
    Pills([Btn('Add a statement', () => openStatements(context)), Btn('Choose your banks and cards', () => openAccounts(context))]),
  ];
}

class _Figure extends StatelessWidget {
  const _Figure(this.name, this.value, this.color);
  final String name, value;
  final Color? color;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt.quiet(name, weight: 500), FittedBox(fit: BoxFit.scaleDown, child: Txt(value, size: value.startsWith(RegExp('[₹−]')) ? 27 : 19, weight: 600, height: 1.35, spacing: -.02, color: color))]);
}

/// An account or a card: its sign, what moved this month, and what is in it or due.
class _PotLine extends StatelessWidget {
  const _PotLine(this.p, this.now);
  final Pot p;
  final bool now;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, into = p.flow.into + p.flow.movedIn, out = p.flow.out + p.flow.movedOut, soon = p.dueIn != null && p.dueIn! <= 3;
    final moved = p.card
        ? p.flow.out > 0 ? '${r0(p.flow.out)} spent' : 'Nothing spent'
        : [if (into > 0) '${r0(into)} in', if (out > 0) '${r0(out)} out'].join(' · ');
    final (value, under) = p.card
        ? (p.due ?? 0) > 0
              ? (r0(p.due!), p.dueIn == null ? 'Last statement' : dueText(p.dueIn!))
              : p.balance != null
              ? (r0(p.balance!), 'Limit left')
              : (p.due == 0 ? 'Paid' : '', '')
        : p.balance != null
        ? (r0(p.balance!), dayName(b, dayAt(p.at)))
        : ('', '');
    return InkWell(
      onTap: () => openAccount(context, p.name),
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            BankMark(p.name),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Row(children: [Flexible(child: Txt(p.label, weight: 550, height: 1.35, lines: 1)), if (p.digits.isNotEmpty) Txt.quiet('  •• ${p.digits}')]), Txt.quiet(moved.isEmpty ? 'Nothing moved' : moved, lines: 1)],
              ),
            ),
            const SizedBox(width: 12),
            if (value.isEmpty)
              Sign(Ico.right, size: 16, color: l.quiet)
            else
              Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [Txt(value, weight: 550, height: 1.35), if (under.isNotEmpty) Txt(under, size: 13.5, color: soon && p.due! > 0 ? l.warn : l.quiet)]),
          ],
        ),
      ),
    );
  }
}

/// The same in short, for Home.
class MoneyPanel extends StatelessWidget {
  const MoneyPanel({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, pots = [for (final p in b.pots(b.thisMonth)) if (p.name != 'Cash') p], have = b.inAccounts, owe = b.onCards, cards = pots.any((p) => p.card);
    return Panel(
      child: Press(
        onTap: () => app.go(Tab.money),
        firm: false,
        scale: 1,
        label: 'Money',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: _Figure('In your banks', have == null ? 'Not known yet' : r0(have), null)),
                  if (cards) Expanded(child: _Figure('Due on cards', owe == null ? 'No bill seen' : r0(owe), (owe ?? 0) > 0 ? l.violet : null)),
                  Sign(Ico.right, size: 16, color: l.quiet),
                ],
              ),
              const SizedBox(height: 13),
              Wrap(spacing: 11, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [for (final p in pots.take(7)) BankMark(p.name, size: 32), if (pots.length > 7) Txt.quiet('+${pots.length - 7}')]),
            ],
          ),
        ),
      ),
    );
  }
}
