import 'dart:math';

import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../core/ledger.dart' show newId;
import '../goals.dart';
import '../icons.dart';
import '../look.dart';
import '../pages/goals.dart' show monthText;
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'sheet.dart';
import 'own.dart' show openLoan;

/// Adds a goal, or changes [g].
void openGoal(BuildContext context, [Goal? g, String kind = '']) => openSheet(context, (_) => [_GoalForm(g, kind)]);

class _GoalForm extends StatefulWidget {
  const _GoalForm(this.g, this.kind);
  final Goal? g;
  final String kind;
  @override
  State<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<_GoalForm> {
  late final Book b = context.act.book;
  late final Goal? g = widget.g;
  late String kind = g?.kind ?? (widget.kind.isNotEmpty ? widget.kind : b.goals.any((g) => g.id == fundGoal) ? 'trip' : 'fund');
  late String by = g == null || g!.by.isEmpty ? (g?.end.isNotEmpty ?? false ? g!.end : addMonth(b.thisMonth, 6)) : g!.by;
  late String seen = g?.seen ?? 'tell', account = str(g?.x, 'account');
  late String loan = b.loan == null ? '' : Book.loanId(b.loan!.loan);
  late final name = TextEditingController(text: g?.kind == 'fund' || g?.kind == 'loan' ? '' : g?.name ?? '');
  late final want = TextEditingController(text: (g?.want ?? 0) > 0 ? numberText(g!.want / 100) : '');
  // What was there before the tagged payments, which are added to it.
  late final have = TextEditingController(text: g == null ? '' : numberText(g!.seen == 'tag' ? real(g!.x, 'have') : g!.have / 100));
  String wrong = '';
  bool touched = false;
  @override
  void dispose() {
    for (final x in [name, want, have]) {
      x.dispose();
    }
    super.dispose();
  }

  void _by(int n) => setState(() {
    by = addMonth(by, n);
    touched = true;
  });

  String get _step => g == null || g!.seen != 'tell' ? '' : g!.id == fundGoal ? 'fund' : 'goal:${g!.id}';
  int get _want => roundUp((amountOf(want.text) ?? 0) * 100);
  int get _have => seen == 'balance' && kind != 'fund' ? max(0, b.balances[account]?.paise ?? 0) : roundUp((amountOf(have.text) ?? 0) * 100) + (g?.seen == 'tag' && seen == 'tag' ? g!.have - roundUp(real(g!.x, 'have') * 100) : 0);

  /// What a goal can take each month, or null when you have not said how much you save.
  int? get _room => b.goal <= 0
      ? null
      : kind == 'fund'
      ? max(0, b.goal - b.goals.where((x) => !x.isFixed && !x.reached).fold(0, (t, x) => t + x.monthly))
      : fundTakesRest(b)
      ? max(0, b.goal - b.goals.where((x) => !x.isFixed && !x.reached && x.id != g?.id).fold(0, (t, x) => t + x.monthly))
      : unused(b, but: g?.id ?? '');

  ({int need, int monthly, String end, int salaries}) get _plan {
    final left = max(0, _want - _have), n = salariesTo(b, by, _step), need = n < 1 ? left : min(left, ((left / n) / 10000).ceil() * 10000), monthly = _room == null ? need : min(need, _room!);
    return (need: need, monthly: monthly, end: endOf(b, left, monthly, _step), salaries: n);
  }

  Future<void> _save() async {
    final d = context.act.device, nav = Navigator.of(context);
    if (kind == 'loan') {
      final x = b.loans.where((x) => Book.loanId(x.loan) == loan).firstOrNull, v = x == null ? null : extraFor(x, by);
      if (v == null) return setState(() => wrong = 'The loan cannot end by then. Choose a later month.');
      await d.pref('extraFor', loan);
      await d.pref('extraLoan', plain(v));
      return nav.pop();
    }
    if (_want <= 0) return setState(() => wrong = 'Enter how much it takes.');
    if (kind == 'fund') {
      await d.pref('fundTarget', plain(_want / 100));
      await d.pref('fund', plain(_have / 100));
      await d.pref('fundMonthly', plain(_plan.monthly / 100));
      return nav.pop();
    }
    if (name.text.trim().isEmpty) return setState(() => wrong = 'Give it a name.');
    if (seen == 'balance' && account.isEmpty) return setState(() => wrong = 'Choose an account.');
    final made = g ?? Goal(newId(), kind, '', want: 0, have: 0, monthly: 0);
    await saveGoal(d, made, {
      'kind': kind, 'name': name.text.trim(), 'want': plain(_want / 100), 'by': by, 'seen': seen,
      // A goal that only got another name keeps what it gets each month.
      'monthly': plain((g != null && !touched ? g!.monthly : _plan.monthly) / 100),
      'have': plain((amountOf(have.text) ?? 0).toDouble()),
      if (seen == 'balance') 'account': account,
      if (str(g?.x, 'from').isEmpty) 'from': b.today,
    });
    nav.pop();
  }

  Future<void> _remove() async {
    final act = context.act, d = act.device, x = g!;
    Navigator.pop(context);
    switch (x.id) {
      case fundGoal:
        final was = b.pref('fundTarget');
        await d.pref('fundTarget', 0);
        act.tell('Goal removed', () => d.pref('fundTarget', was));
      case loanGoal:
        final was = b.pref('extraLoan');
        await d.pref('extraLoan', 0);
        act.tell('Goal removed', () => d.pref('extraLoan', was));
      default:
        await saveGoal(d, x, null);
        act.tell('Goal removed', () => saveGoal(d, x, const {}));
    }
  }

  @override
  Widget build(BuildContext context) {
    context.app;
    final l = context.look, p = _plan, banks = [for (final a in b.balances.keys) if (!isCard(a)) a], x = b.loans.where((x) => Book.loanId(x.loan) == loan).firstOrNull;
    void redo(String _) => setState(() => touched = true);
    Widget month(String label) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt.quiet(label),
          const SizedBox(height: 6),
          Container(
            height: 50,
            decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Key2(Ico.left, 'Month before', by.compareTo(b.thisMonth) <= 0 ? null : () => _by(-1)),
                Expanded(child: Txt(monthYear(by), weight: 500, align: TextAlign.center)),
                Key2(Ico.right, 'Month after', () => _by(1)),
              ],
            ),
          ),
        ],
      ),
    );
    final form = <Widget>[];
    if (kind == 'loan' && x == null) {
      form.addAll([
        const Panel(child: Nothing(Ico.key, 'No loan yet', 'Add it first. Then you can choose when it should end.')),
        const SizedBox(height: 14),
        Btn('Add a loan', () {
          final page = context;
          Navigator.pop(page);
          openLoan(page);
        }, primary: true, wide: true),
      ]);
    } else if (kind == 'loan') {
      final alone = x!.run(0), v = extraFor(x, by), r = v == null ? null : x.run(v);
      form.addAll([
        if (b.loans.length > 1) Pills([for (final o in b.loans) Pill(str(o.loan, 'name'), () => setState(() => loan = Book.loanId(o.loan)), on: Book.loanId(o.loan) == loan)]),
        month('The loan ends by'),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(v == null ? 'That is too early' : v == 0 ? 'It ends by then without more' : 'That is ${r0(v * 100)} a month more', size: 19, weight: 600),
              const SizedBox(height: 4),
              Txt.quiet(alone == null ? 'At this rate the EMI does not cover the interest.' : r == null || v == 0 ? 'With the EMI alone it ends in ${monthYear(alone.end)}.' : '${many(alone.months - r.months, 'month')} sooner, and about ${r0(((alone.interest - r.interest) / 10).round() * 1000)} less interest. Ask your bank if extra payments cost anything.'),
            ],
          ),
        ),
      ]);
    } else {
      final auto = fundTakesRest(b) && kind != 'fund', room = _room;
      form.addAll([
        if (kind != 'fund') Field(label: 'Name', text: name, max: 40, hint: kind == 'trip' ? 'Trip to the hills' : 'New laptop'),
        Two(top: 0, Field(label: kind == 'fund' ? 'You want' : 'It costs', text: want, number: true, hint: '₹0', changed: redo), seen == 'balance' && kind != 'fund' ? Padding(padding: const EdgeInsets.only(top: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Txt.quiet('Saved so far'), const SizedBox(height: 18), Txt(account.isEmpty ? '₹0' : r0(_have))])) : Field(label: seen == 'tag' && kind != 'fund' ? 'Saved before' : 'Saved so far', text: have, number: true, hint: '₹0', changed: redo)),
        if (kind == 'fund' && monthCosts(b) > 0) Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Txt.quiet('Three months of your costs are about ${r0((monthCosts(b) * 3 / 100000).round() * 100000)}.')),
        month('By'),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_want > 0) ...[
                Txt(_want <= _have ? 'You have it already' : 'That is ${r0(p.need)} a month', size: 19, weight: 600),
                if (_want > _have) ...[
                  const SizedBox(height: 4),
                  Txt.quiet(
                    '${p.salaries < 1 ? 'No salary comes before then.' : '${many(p.salaries, 'salary', 'salaries')} up to the end of ${monthName(by)}.'}${room == null ? '' : p.monthly < p.need ? (p.monthly == 0 ? ' Nothing of your savings is free for it.' : ' You have ${r0(p.monthly)} a month for it, so it takes until ${monthText(b, p.end)}.') : auto ? ' The emergency fund gets that much less.' : kind == 'fund' ? '' : ' You have ${r0(room)} a month that no goal uses yet.'}',
                  ),
                ],
                const SizedBox(height: 14),
              ],
              if (kind != 'fund') ...[
                const Txt.quiet('How Sorted sees what you save'),
                Pills([for (final (id, t) in const [('tell', 'I tell it'), ('tag', 'Payments I tag'), ('balance', 'A balance')]) Pill(t, () => setState(() => seen = id), on: seen == id)]),
                const SizedBox(height: 8),
                Txt.quiet(switch (seen) {
                  'tag' => 'Payments with the tag “${name.text.trim().isEmpty ? 'the name' : name.text.trim()}” add to it.',
                  'balance' => 'All that is in one account counts.',
                  _ => 'It is one of your payday steps. Tick it, or change the amount here.',
                }),
                if (seen == 'balance') Pills([for (final a in banks) Pill(a, () => setState(() {
                  account = a;
                  touched = true;
                }), on: account == a)]),
              ] else
                const Txt.quiet('It is one of your payday steps. Tick it, or change the amount here.'),
            ],
          ),
        ),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(g == null ? 'Add a goal' : g!.name, above: 'Goals'),
        if (g == null) Pills([for (final (id, t) in const [('fund', 'Emergency fund'), ('trip', 'A trip'), ('loan', 'End a loan early'), ('other', 'Something else')]) if (id != 'fund' || !b.goals.any((g) => g.id == fundGoal)) Pill(t, () => setState(() {
            kind = id;
            wrong = '';
          }), on: kind == id)]),
        ...form,
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Txt(wrong, size: 14, color: l.warn)),
        if (kind != 'loan' || x != null)
          Two(
            g == null ? Btn('Cancel', () => Navigator.pop(context), wide: true) : Btn('Remove', _remove, wide: true),
            Btn(g == null ? 'Add the goal' : 'Save', _save, primary: true, wide: true),
          ),
      ],
    );
  }
}
