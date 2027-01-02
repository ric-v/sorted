import 'dart:math';

import '../app.dart';
import '../core/ahead.dart' hide isBank;
import '../core/json.dart';
import '../look.dart';
import '../pages/ahead.dart';
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'sheet.dart';

/// A reminder helps when the app can remind, another account has enough, and there is a morning left.
bool canRemind(BuildContext context, AheadAccount x) {
  final a = context.act.book.ahead, f = a.fix(x);
  return context.act.device.captures && f != null && f.from.isNotEmpty && f.by.compareTo(a.today) > 0;
}

/// Sets the reminder to move money, or takes it back.
class RemindMove extends StatelessWidget {
  const RemindMove(this.account, {super.key, this.short = false});
  final String account;
  final bool short;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, a = b.ahead, x = a.account(account), f = x == null ? null : a.fix(x), had = b.pref(aheadMove), on = had is Map && had['into'] == account && had['by'] == f?.by;
    if (f == null) return const SizedBox();
    return Btn(
      on ? 'Reminder set' : short ? 'Remind me' : 'Remind me to move ${r0(f.paise)}',
      () async {
        final act = context.act, d = act.device;
        if (on) {
          await d.pref(aheadMove, null);
        } else if (await d.pref(aheadMove, {'into': account, 'by': f.by})) {
          final day = nearDay(a, f.by);
          act.tell(day == 'tomorrow' ? 'You get a reminder tomorrow morning' : 'You get a reminder on $day morning', () => d.pref(aheadMove, null));
        }
      },
      primary: !on,
      wide: true,
    );
  }
}

/// One account, day by day.
void openAhead(BuildContext context, String name) => openSheet(context, (c) {
  final b = c.app.book, a = b.ahead, l = c.look, x = a.account(name);
  if (x == null) return [SheetTop(name, above: aheadTitle(a))];
  final fix = x.isOld(a.ms) ? null : a.fix(x), quiet = b.pref(aheadQuiet) is List ? [for (final q in b.pref(aheadQuiet) as List) '$q'] : <String>[];
  final moved = fix == null ? null : [for (final (i, v) in x.points.indexed) i >= daysBetween(fix.by, a.today) ? v + fix.paise : v], told = dayAt(x.told.at);
  Widget legend(Color color, String text) => Row(mainAxisSize: MainAxisSize.min, children: [Dot(color), const SizedBox(width: 7), Txt.quiet(text)]);
  Widget row(String name, String detail, String value, String rest, {bool low = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(name, weight: 500), Txt.quiet(detail)])),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Txt(value), if (rest.isNotEmpty) Txt(rest, size: 14, color: low ? l.bad : l.quiet)]),
      ],
    ),
  );
  final when = b.myBalance(name) ? 'You entered it on ${dayMonth(told)}' : told == a.today ? 'From your bank, today' : 'From your bank, ${dayMonth(told)}';
  return [
    SheetTop(name, above: aheadTitle(a)),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DayLines([(points: x.points, color: l.hue('sand'), dashed: false, last: x.last), if (moved != null) (points: moved, color: l.good, dashed: true, last: x.last)], least: a.least, label: 'Balance up to ${dayMonth(a.end)}', marks: [(x.lowestAt, x.lowest, x.lowest < a.least ? l.bad : l.hue('sand'))]),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Txt.quiet('Today', size: 13), Txt.quiet(dayMonth(a.end), size: 13)]),
          if (fix != null) ...[const SizedBox(height: 8), Wrap(spacing: 16, runSpacing: 6, children: [legend(l.hue('sand'), 'As it is'), legend(l.good, fix.from.isEmpty ? 'With ${r0(fix.paise)} added' : 'With ${r0(fix.paise)} moved')])],
        ],
      ),
    ),
    Panel(
      pad: true,
      child: Column(
        children: [
          row('Today', '$when${x.since > 0 ? ', and ${many(x.since, 'payment')} since' : ''}', r0(x.now), ''),
          for (final m in x.moves)
            () {
              final v = x.points[max(0, daysBetween(m.day, a.today))];
              return row(m.name, '${weekdayName(m.day)}, ${dayMonth(m.day)}', '${m.paise > 0 ? '+' : ''}${r0(m.paise)}', r0(v), low: v < a.least);
            }(),
          if (x.daily > 0 && a.days > 0) row('Everyday spending', 'As usual, about ${r0(x.daily)} a day', '−${r0(x.daily * a.days)}', ''),
        ],
      ),
    ),
    if (c.act.device.captures) Panel(pad: true, child: SwitchFact('Tell me before it runs short', 'Two days ahead, at 9 in the morning', !quiet.contains(name), (on) => c.act.device.pref(aheadQuiet, [...quiet.where((q) => q != name), if (!on) name]))),
    const Note('It is worked out from your alerts and bills. A payment that Sorted does not know about can change it.', line: 'How sure this is', inset: 4),
    if (canRemind(c, x)) Padding(padding: const EdgeInsets.only(top: 14), child: RemindMove(name)),
  ];
});

/// What goes into the balances ahead, and when to warn.
void openCounted(BuildContext context) => openSheet(context, (c) {
  final b = c.app.book, a = b.ahead, d = c.act.device, least = a.least ~/ 100;
  int sum(List<Move> l) => l.fold(0, (t, m) => t - m.paise);
  bool on(String k) => b.pref(k) != false;
  Widget part(String text, String detail, String k) => SwitchFact(text, detail, on(k), (v) => d.pref(k, v ? null : false));
  final from = [for (final x in a.accounts) if (x.daily > 0) x.name];
  return [
    SheetTop('What is counted', above: aheadTitle(a)),
    Panel(
      pad: true,
      child: Column(
        children: [
          part('Bills and card bills', a.bills.isEmpty ? 'None in this time' : '${a.bills.length} in this time, ${r0(sum(a.bills))}', aheadBills),
          part('Loan EMIs', a.loans.isEmpty ? 'None in this time' : '${many(a.loans.length, 'EMI')}, ${r0(sum(a.loans))}', aheadLoans),
          part('Everyday spending', !on(aheadDaily) ? 'Not counted' : a.daily == 0 ? 'Not enough payments yet' : 'As usual: ${r0(a.daily)} a day from ${from.length == 1 ? from.single : '${from.length} accounts'}', aheadDaily),
        ],
      ),
    ),
    const _Salary(),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Txt('Warn me when an account falls below', weight: 500),
          Pills([for (final v in const [0, 2000, 5000]) Pill(r0(v * 100), () => d.pref(aheadLeast, v == 0 ? null : v), on: least == v)]),
          SaveField('Another amount', const [0, 2000, 5000].contains(least) ? null : least, (v) => d.pref(aheadLeast, plain(v))),
        ],
      ),
    ),
  ];
});

class _Salary extends StatefulWidget {
  const _Salary();
  @override
  State<_Salary> createState() => _SalaryState();
}

class _SalaryState extends State<_Salary> {
  bool open = false;
  TextEditingController? amount, day;
  String account = '', wrong = '';
  @override
  void dispose() {
    amount?.dispose();
    day?.dispose();
    super.dispose();
  }

  void _open() {
    final b = context.act.book, p = b.ahead.pay, own = b.pref(aheadPay);
    setState(() {
      open = true;
      account = p?.account ?? b.ahead.accounts.firstOrNull?.name ?? '';
      amount ??= TextEditingController(text: p != null ? numberText(p.paise / 100) : b.inHand > 0 ? numberText(b.inHand / 100) : '');
      day ??= TextEditingController(text: own is Map ? '${own['day']}' : p == null || p.late ? '' : '${dayIn(p.day)}');
    });
  }

  Future<void> _save() async {
    final v = amountOf(amount!.text), n = int.tryParse(day!.text.trim()) ?? 0;
    if (v == null || v <= 0 || n < 1 || n > 31) return setState(() => wrong = 'Enter an amount and a day from 1 to 31.');
    if (await context.act.device.pref(aheadPay, {'amount': plain(v), 'day': n, 'account': account}) && mounted) setState(() => open = false);
  }

  @override
  Widget build(BuildContext context) {
    final b = context.app.book, a = b.ahead, p = a.pay, own = b.pref(aheadPay) is Map;
    return Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Txt('Salary', weight: 500), Txt.quiet(p == null ? 'None found yet' : '${r0(p.paise)}${p.account.isEmpty ? '' : ' to ${p.account}'} ${p.late ? 'any day now' : 'on ${dayMonth(p.day)}'}')])),
              if (!open) ...[const SizedBox(width: 10), Btn(p == null ? 'Add' : 'Change', _open, small: true)],
            ],
          ),
          if (!open) Note(p == null ? 'With your payday the page goes up to it.' : p.seen > 0 ? 'Found from your last ${p.seen == 1 ? 'salary' : '${p.seen} salaries'}. It counts from that day.' : 'You entered this.')
          else ...[
            Two(top: 0, Field(label: 'Amount', text: amount!, number: true, hint: '₹0'), Field(label: 'Day of the month', text: day!, number: true, max: 2)),
            if (a.accounts.isNotEmpty) ChooseField(label: 'Into', value: account, options: [for (final x in a.accounts) x.name], set: (v) => setState(() => account = v)),
            if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: context.look.warn)),
            Two(
              own ? Btn('Find it for me', () async {
                await context.act.device.pref(aheadPay, null);
                if (mounted) setState(() => open = false);
              }, wide: true) : Btn('Cancel', () => setState(() => open = false), wide: true),
              Btn('Save', _save, primary: true, wide: true),
            ),
          ],
        ],
      ),
    );
  }
}
