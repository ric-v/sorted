import 'dart:math';

import '../app.dart';
import '../book.dart';
import '../core/own_things.dart';
import '../core/fund_values.dart' show coinsIn, fundsIn;
import '../core/holdings.dart' show tradesOf;
import '../core/json.dart';
import '../goals.dart' show saveGoal;
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../sheets/banks.dart' show openBalance;
import '../marks.dart';
import '../sheets/others.dart';
import '../sheets/things.dart';
import '../sheets/own.dart';
import '../sheets/payment.dart';
import '../sheets/sheet.dart';
import '../sheets/statements.dart' show openStatements;
import '../tax.dart';
import '../ui.dart';
import '../words.dart';
import 'ahead.dart';
import 'goals.dart';
import 'home.dart' show MonthSteps, Tile, Tiles;

List<Widget> planPage(BuildContext context) {
  final app = context.app;
  if (app.plan == Plan.overview) return _overview(context);
  return [
    Align(alignment: Alignment.centerLeft, child: app.plan == Plan.next ? Link('Goals', () => app.goPlan(Plan.goals), back: true) : Link('Plan', () => app.goPlan(Plan.overview), back: true)),
    ...switch (app.plan) {
      Plan.budget => _budget(context),
      Plan.payday => _payday(context),
      Plan.ahead => aheadPage(context),
      Plan.goals => goalsPage(context),
      Plan.next => const [NextPage()],
      Plan.loan => const [LoanPage()],
      Plan.wealth => _wealth(context),
      Plan.subs => _subs(context),
      Plan.week => _week(context),
      Plan.shared => _shared(context),
      Plan.fo => _fo(context),
      Plan.tax => _tax(context),
      Plan.overview => const [],
    },
  ];
}

// ---- Shared by the pages ----

List<Widget> _head(String title, String detail) => [Heading(title), Txt.quiet(detail, size: 16)];

/// The main figure of a page, with what belongs to it.
class _Hero extends StatelessWidget {
  const _Hero(this.name, this.paise, this.children, {this.color, this.beside});
  final String name;
  final num paise;
  final Color? color;
  final Widget? beside;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Panel(
    pad: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [Txt.quiet(name, size: 15, weight: 500), Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [Big(paise, color: color, count: true), ?beside]), ...children],
    ),
  );
}

List<Widget> _nothing(String title, String detail, String what, String why) => [..._head(title, detail), Panel(child: Nothing(Ico.wallet, what, why))];
/// Puts the days in a text from the file into words.
String _date(String s) => s.replaceAllMapped(RegExp(r'\d{4}-\d\d-\d\d'), (m) => dayMonthYear(m[0]!));
String _signed(num v) => '${v > 0 ? '+' : ''}${r0(v)}';
Color _tone(Look l, num v) => v < 0 ? l.bad : l.good;

String _loanName(Book b) => b.loans.length > 1 ? 'Loans' : str(b.loan?.loan, 'name', 'Loan').split(RegExp(r'[,(]')).first.trim();

/// When the loan ends with the extra payment you chose.
String _loanEnd(Book b) {
  final r = b.loan?.run(b.extraLoan);
  return r == null ? '' : 'Done by ${monYear(r.end)}';
}

class PlanTiles extends StatelessWidget {
  const PlanTiles({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, w = b.weekly;
    return Tiles([
      if (b.loan != null) Tile(_loanName(b), r0(b.worth.loan), b.loans.length > 1 ? 'left to pay' : _loanEnd(b), () => app.goPlan(Plan.loan)),
      if (b.worth.groups.isNotEmpty) Tile('Investments', r0(b.worth.invested), '${_signed(b.worth.gain)} gain', () => app.goPlan(Plan.wealth)),
      Tile('Last week', r0(w.week.spent), w.words, () => app.goPlan(Plan.week), color: (w.percent ?? 0) > 15 ? context.look.warn : null),
      Tile('Subscriptions', r0(b.subs.fold(0, (t, s) => t + s.paise) * 12), 'a year, ${many(b.subs.length, 'charge')}', () => app.goPlan(Plan.subs)),
    ]);
  }
}

// ---- Overview ----

List<Widget> _overview(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, rows = b.budget(b.thisMonth), limit = rows.fold(0, (t, r) => t + (r.limit ?? 0)), spent = rows.fold(0, (t, r) => t + r.spent), over = rows.where((r) => (r.left ?? 0) < 0).length, bills = b.upcoming, w = b.weekly;
  final steps = b.steps(b.paydayMonth), worth = b.worth, debts = b.debts, waiting = b.shares.where((x) => !x.arrived).firstOrNull;
  VoidCallback to(Plan p) => () => app.goPlan(p);
  return [
    const Heading('Plan'),
    Panel(
      title: 'This month',
      child: Column(
        children: [
          if (limit > 0) Line(lead: Mini(spent / limit, color: spent > limit ? l.bad : l.primary), title: 'Budget', detail: over > 0 ? '${many(over, 'line')} over' : 'All lines within limit', value: '${r0((limit - spent).abs())} ${limit < spent ? 'over' : 'left'}', onTap: to(Plan.budget)),
          if (b.inHand <= 0) Line(lead: Badge(Ico.wallet, l.good), title: 'Payday', detail: 'Add your take-home pay to start', onTap: to(Plan.payday)),
          if (limit <= 0) Line(lead: Badge(Ico.target, l.primary), title: 'Budget', detail: 'Set your first limit', onTap: to(Plan.budget)),
          if (b.inHand > 0) Line(lead: Mini(steps.done.length / steps.list.length, color: l.good), title: 'Payday', detail: 'For ${monthName(steps.month)}', value: '${steps.done.length} of ${steps.list.length}', onTap: to(Plan.payday)),
          if (b.ahead.accounts.isNotEmpty) const AheadLine(),
          Line(lead: Badge(Ico.bell, l.hue('amber')), title: 'Bills', detail: bills.isEmpty ? 'Nothing coming up' : '${str(bills.first, 'name')}, ${whenDue(whole(bills.first, 'in')).toLowerCase()}', value: bills.isEmpty ? '' : r0(bills.fold(0, (t, x) => t + whole(x, 'paise'))), onTap: () => openBills(context)),
          Line(lead: Badge(Ico.list, l.violet), title: 'Last week', detail: w.words, value: r0(w.week.spent), onTap: to(Plan.week)),
          Line(lead: Badge(Ico.wifi, l.hue('teal')), title: 'Subscriptions', detail: '${b.subs.length} a month', value: r0(b.subs.fold(0, (t, s) => t + s.paise)), onTap: to(Plan.subs)),
        ],
      ),
    ),
    Panel(
      title: 'Longer term',
      child: Column(
        children: [
          Line(lead: Badge(Ico.star, l.good), title: 'Goals', detail: b.goals.isEmpty ? 'An emergency fund, a trip, a loan gone early' : b.goals.take(3).map((g) => g.name).join(', '), value: b.goals.isEmpty ? '' : '${b.goals.length}', onTap: to(Plan.goals)),
          if (b.loan case final x?) Line(lead: Mini(x.paidShare), title: _loanName(b), detail: b.loans.length > 1 ? '${b.loans.length} loans' : _loanEnd(b), value: r0(b.worth.loan), onTap: to(Plan.loan))
          else
            Line(lead: Badge(Ico.key, l.hue('blue')), title: 'Loans', detail: 'Add one to see when it ends', onTap: to(Plan.loan)),
          Line(lead: Badge(Ico.up, l.hue('teal')), title: 'Net worth', detail: worth.missing.isNotEmpty ? 'Some balances missing' : worth.groups.isEmpty ? 'What you own and owe' : 'Investments ${r0(worth.invested)}', value: r0(worth.net), onTap: to(Plan.wealth)),
          Line(lead: Badge(Ico.split, l.hue('pink')), title: 'Shared money', detail: waiting != null ? 'Waiting for ${waiting.who}' : debts.isNotEmpty ? '${debts.length} ${debts.length == 1 ? 'owes' : 'owe'} you' : b.owing.isNotEmpty ? 'You owe ${r0(b.owingAll)}' : 'Nothing owed', value: debts.isEmpty ? '' : r0(debts.values.fold(0, (t, x) => t + Book.owes(x))), onTap: to(Plan.shared)),
          if (b.foYears.isNotEmpty) Line(lead: Badge(Ico.swap, l.hue('grey')), title: 'F&O', detail: 'After charges, ${b.foYears.last.replaceFirst(RegExp(r' \(.*'), '')}', value: r0(b.foNet(b.foYears.last)), onTap: to(Plan.fo)),
          Line(lead: Badge(Ico.shield, l.hue('grey')), title: 'Tax', detail: 'An estimate for the year', onTap: to(Plan.tax)),
        ],
      ),
    ),
  ];
}

// ---- Budget ----

List<Widget> _budget(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, m = app.month, now = m == b.thisMonth, rows = sorted(b.budget(m), (x, y) => (y.limit ?? 0) - (x.limit ?? 0));
  final limit = rows.fold(0, (t, r) => t + (r.limit ?? 0)), spent = rows.fold(0, (t, r) => t + r.spent), left = limit - spent, dim = daysIn(m), days = dim - dayIn(b.today) + 1, over = rows.where((r) => (r.left ?? 0) < 0).length, late = b.late(m, 'spending that has no statement or alert yet is missing.');
  final top = [const Heading('Budget'), const SizedBox(height: 6), MonthSteps(app)];
  final add = Padding(padding: const EdgeInsets.only(top: 14), child: Btn('Add a limit', () => openLimit(context), icon: Ico.plus, wide: true));
  if (!rows.any((r) => r.limit != null)) {
    return [
      ...top,
      Panel(child: Column(children: [const Nothing(Ico.target, 'No limits yet', 'Set one for a category you want to keep an eye on.'), if (rows.isNotEmpty) for (final r in sorted(rows, (x, y) => y.spent - x.spent).take(6)) BarLine(r.title, r0(r.spent), [(r.spent / max(1, spent), l.primary)], onTap: () => openBudgetLine(context, r.name))])),
      add,
    ];
  }
  return [
    ...top,
    _Hero(left < 0 ? 'Over your limits by' : now ? 'Left this month' : 'Left at the end', left.abs(), color: left < 0 ? l.bad : null, [
      Meter(limit > 0 ? spent / limit : 1, color: left < 0 ? l.bad : null, mark: now ? dayIn(b.today) / dim : null),
      Wells([('Spent', r0(spent), null), ('Limit', r0(limit), null), now ? ('A day, ${many(days, 'day')}', r0(max(0, left / days)), null) : ('Lines over', '$over', null)]),
    ]),
    if (late != null) Note(late, line: 'Some statements are still to come', inset: 4),
    if (b.starts != null && m.compareTo(b.starts!) < 0) Note('These are the proposed limits from ${monthYear(b.starts!)}, shown against ${monthName(m)} so you can try them out. Tap a line to change its limit.', line: 'These limits start in ${monthName(b.starts!)}', inset: 4),
    Panel(
      title: 'By category',
      right: Txt(over > 0 ? '$over over' : 'all within limit', size: 14, color: over > 0 ? l.bad : l.quiet),
      pad: true,
      child: Column(
        children: [
          for (final r in rows)
            () {
              final share = (r.limit ?? 0) > 0 ? r.spent / r.limit! : r.spent > 0 ? 1.0 : 0.0, v = r.left;
              return BarLine(
                r.title,
                v == null ? 'No limit' : v < 0 ? '${r0(-v)} over' : '${r0(v)} left',
                [(min(1, share), v == null ? l.quiet : v < 0 ? l.bad : share >= .85 && v > 0 ? l.warn : l.primary)],
                valueColor: v == null ? l.warn : v < 0 ? l.bad : null,
                onTap: () => openBudgetLine(context, r.name),
              );
            }(),
        ],
      ),
    ),
    add,
  ];
}

// ---- Payday ----

List<Widget> _payday(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, d = app.device;
  if (b.inHand <= 0) {
    return [
      ..._head('Payday plan', 'What your salary does first'),
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Txt('How much reaches your bank each month?', size: 19, weight: 600),
            const SizedBox(height: 6),
            const Txt.quiet('After tax and PF. With this the app can say what is safe to spend each day.'),
            SaveField('Take-home pay', null, (v) => d.pref('inHand', plain(v))),
          ],
        ),
      ),
    ];
  }
  final p = b.payday, s = b.steps(b.paydayMonth), n = s.done.length, target = b.fundTarget / 100;
  Future<void> tick(Step x) async {
    final id = 'pay:${s.month}:${x.id}', was = b.pref(id);
    if (x.id == 'fund') await d.pref('fund', plain(max(0, b.fund + (was is Map ? -(was['amount'] as num) : x.paise / 100))));
    if (b.goals.where((g) => x.id == 'goal:${g.id}').firstOrNull case final g? when g.seen == 'tell') {
      await saveGoal(d, g, {'have': plain(max(0, g.have - (was is Map ? roundUp((was['amount'] as num) * 100.0) : -x.paise)) / 100)});
    }
    await d.pref(id, was != null ? null : {'amount': plain(x.paise / 100), 'date': b.today});
  }

  return [
    ..._head('Payday plan', 'For ${monthYear(s.month)}'),
    _Hero(p.fresh ? 'Salary received ${dayName(b, p.salary!.day).toLowerCase()}' : 'Take-home pay', p.fresh ? p.salary!.paise : b.inHand, [Meter(n / s.list.length), const SizedBox(height: 9), Txt.quiet(n == s.list.length ? 'All done for this month' : '$n of ${s.list.length} done')]),
    Panel(
      pad: true,
      child: Strip(names: 7, [for (final (name, color, id) in [('EMI', l.hue('blue'), 'emi'), ('Extra', l.hue('sand'), 'extra'), ('Safety', l.good, 'fund'), ('Goals', l.hue('sky'), 'goal'), ('Invest', l.hue('teal'), 'invest'), ('Home', l.hue('cyan'), 'rent'), ('Spend', l.violet, 'spend')]) (name, color, s.amount(id))]),
    ),
    Panel(
      title: 'Tap when done',
      child: Column(
        children: [
          for (final x in s.list)
            Semantics(
              checked: s.done.contains(x.id),
              child: Line(lead: s.done.contains(x.id) ? Badge(Ico.ok, l.good) : Badge(null, l.quiet), title: x.title, detail: x.detail, value: r0(x.paise), valueColor: x.paise < 0 ? l.bad : null, wrap: true, onTap: () => tick(x)),
            ),
        ],
      ),
    ),
    const Note('The app only keeps this list. It does not move any money.', inset: 4),
    Fold('Change the plan', [
      SaveField('Take-home pay', b.inHand / 100, (v) => d.pref('inHand', plain(v))),
      SaveField('Savings and investing each month', b.goal / 100, (v) => d.pref('saving', plain(v))),
      SaveField('In the emergency fund now', b.fund, (v) => d.pref('fund', plain(v))),
      SaveField('Emergency fund you want', target == 0 ? null : target, (v) => d.pref('fundTarget', plain(v))),
      SaveField('A salary from this day on is for the next month', b.payFrom, (v) => d.pref('payFrom', plain(v)), hint: '20', max: 31, error: 'Enter a day from 1 to 31.'),
      Note('The emergency fund is filled first${target > 0 ? ', up to ${r0(target * 100)}' : ''}, then the rest is invested.'),
    ]),
  ];
}

// ---- Loans ----

class LoanPage extends StatefulWidget {
  const LoanPage({super.key});
  @override
  State<LoanPage> createState() => _LoanPageState();
}

class _LoanPageState extends State<LoanPage> {
  double? moving;
  String shown = '';
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, d = app.device, x = b.loans.where((x) => Book.loanId(x.loan) == shown).firstOrNull ?? b.loan;
    Widget page(List<Widget> c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: c);
    final add = Padding(padding: const EdgeInsets.only(top: 14), child: Btn('Add a loan', () => openLoan(context), icon: Ico.plus, wide: true));
    if (x == null) return page([..._nothing('Loans', 'What you owe, and when it ends', 'No loans', 'Add one to see when it ends, and what paying extra saves.'), add]);
    final id = Book.loanId(x.loan), rate = x.rate * 100, extra = moving ?? (x.isTarget ? b.extraLoan : 0.0), alone = x.run(0), r = x.run(extra);
    final (amount, date) = x.from;
    // Someone with a large loan can pay more extra.
    final most = max(50000.0, (max(real(x.loan, 'emi'), extra) / 50000).ceil() * 50000.0);
    // The rate in the file, and any other that its note mentions.
    final rates = {double.parse((real(x.loan, 'yearly_rate') * 100).toStringAsFixed(2)), for (final m in RegExp(r'\d+(\.\d+)?(?=%)').allMatches(str(x.loan, 'note'))) double.parse(m[0]!)};
    return page([
      if (b.loans.length > 1) Pills([for (final o in b.loans) Pill(str(o.loan, 'name'), () => setState(() => shown = Book.loanId(o.loan)), on: identical(o, x))]),
      ..._head('Loan', str(x.loan, 'name')),
      _Hero('Left to pay', x.balance * 100, [
        Meter(x.paidShare),
        Wells([('Paid so far', '${(x.paidShare * 100).round()}%', null), ('EMI', r0(real(x.loan, 'emi') * 100), null), ('Next', '${whole(x.loan, 'emi_day', 1)} ${mon3(x.first)}', null)]),
      ]),
      Note(x.past > 0 ? 'Worked out from ${r0(amount * 100)} on ${dayMonth(date)}, with ${many(x.past, 'EMI')}${x.extra > 0 ? ' and ${r0(x.extra * 100)} extra' : ''} since.' : 'From your bank’s figure on ${dayMonthYear(date)}.', inset: 4),
      Panel(
        title: 'Extra each month',
        right: Txt(r0(extra * 100), weight: 600),
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SliderTheme(
              data: SliderThemeData(trackHeight: 6, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11, elevation: 0, pressedElevation: 0), activeTrackColor: l.primary, inactiveTrackColor: l.lift, thumbColor: l.primary, overlayColor: l.primary.withValues(alpha: .15), padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10), tickMarkShape: SliderTickMarkShape.noTickMark),
              child: Slider(
                value: extra.clamp(0, most),
                max: most,
                divisions: 50,
                semanticFormatterCallback: (v) => r0(v * 100),
                onChanged: (v) => setState(() => moving = v),
                onChangeEnd: (v) async {
                  if (!x.isTarget) await d.pref('extraFor', id);
                  await d.pref('extraLoan', plain(v));
                  if (mounted) setState(() => moving = null);
                },
              ),
            ),
            if (alone == null || r == null)
              const Txt.quiet('At this rate the EMI does not cover the interest. Check the rate and balance below.')
            else ...[
              Wells(top: 4, [('Paid off', monYear(r.end), l.good), ('Months sooner', '${alone.months - r.months}', null), ('Interest saved', r0((alone.interest - r.interest) * 100), null)]),
              const SizedBox(height: 16),
              Curve2(solid: r.points, dashed: alone.points, count: alone.points.length, height: 110, label: 'Loan balance over time, with and without the extra payment'),
              const SizedBox(height: 7),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Txt.quiet(monYear(x.first), size: 13), Txt.quiet(monYear(alone.end), size: 13)]),
              const SizedBox(height: 8),
              Txt.quiet('Solid: with ${r0(extra * 100)} extra a month from ${monYear(x.extraFrom)}. Dotted: the EMI alone.'),
            ],
          ],
        ),
      ),
      if (b.loans.length > 1) const Note('The extra payment goes to one loan at a time. Moving the slider here moves it to this one.', line: 'Which loan gets the extra', inset: 4),
      if (!x.fromFile && b.mine.any((l) => Book.loanId(l) == id)) Padding(padding: const EdgeInsets.only(top: 14), child: Btn('Change this loan', () => openLoan(context, x.loan), wide: true)),
      if (x.fromFile) Fold('Rate and balance', [
        Txt.quiet('Interest rate. ${str(x.loan, 'note')}'),
        Pills([for (final v in rates) Pill('${numberText(v)}%', () => d.pref('loanRate', plain(v)), on: (rate - v).abs() < .001)]),
        SaveField('Another rate, in %', null, (v) => d.pref('loanRate', plain(v)), hint: numberText(double.parse(rate.toStringAsFixed(2))), max: 30, error: 'Enter a rate such as 8.5.'),
        SaveField('Balance today, if you have checked it', null, (v) => d.pref('loanBalance', {'amount': plain(v), 'date': b.today}), hint: r0(x.balance * 100)),
        const Note('Ask your bank to confirm that extra payments carry no charge, and that they cut the loan’s length and not the EMI.'),
      ]),
      add,
    ]);
  }
}

// ---- Investments and net worth ----

List<Widget> _wealth(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, w = b.worth, ms = [for (var i = 5; i >= 0; i--) addMonth(b.thisMonth, -i)], put = [for (final m in ms) b.investedIn(m)];
  final want = b.prefOr('investShare', (real(b.planned, 'investment_target_share', .3) * 100).round()), target = b.inHand * want / 100, most = [target, 1.0, for (final v in put) v.toDouble()].reduce(max), scores = sorted(b.section('credit_scores'), (x, y) => str(y, 'date').compareTo(str(x, 'date'))), owed = w.loan + w.cards;
  int group(String start) => w.groups.where((g) => g.name.startsWith(start)).fold(0, (t, g) => t + g.value);
  String pct(Json x) => real(x, 'invested') <= 0 ? '' : '${real(x, 'value') >= real(x, 'invested') ? '+' : '−'}${((real(x, 'value') / real(x, 'invested') - 1) * 100).abs().toStringAsFixed(1)}% · ';
  final metal = b.holdings.where(isMetal).fold(0, (t, h) => t + (real(h, 'value') * 100).round()), parts = {for (final g in ownGroups) g: [for (final x in w.own) if (x.kind.group == g) x]}, pensions = [for (final h in b.holdings) if (real(h, 'pension_paid') > 0) h];
  int own(String g) => parts[g]!.fold(0, (t, x) => t + x.paise);
  // Gold and silver ETFs stand among the shares and funds in reports, so they are taken out there.
  int metalIn(String start) => b.holdings.where((h) => isMetal(h) && Book.holdingGroup(h).startsWith(start)).fold(0, (t, h) => t + (real(h, 'value') * 100).round());
  return [
    ..._head('Net worth', 'What you own and owe'),
    _Hero(w.missing.isNotEmpty ? 'Net worth, incomplete' : 'Net worth', w.net, color: w.net < 0 ? l.bad : null, [
      Wells([('Investments', r0(w.invested + w.saved), null), ('Other assets', w.banks.isNotEmpty || w.own.isNotEmpty ? r0(w.inBanks + w.things - w.saved) : 'Not known', null), ('Owed', r0(owed), null)]),
    ]),
    if (tradesOf(b.section('holdings')) case final from when from.isNotEmpty) _trades(context, from),
    if (w.missing.isNotEmpty) Note('Not known yet: ${w.missing.join(', ')}. Bank balances fill in as alerts mention them. Owed is the loan and unpaid card bills.', line: 'Some balances are missing', inset: 4),
    if (w.invested + w.inBanks + w.things > 0)
      Panel(
        title: 'What you own',
        pad: true,
        child: () {
          final funds = group('Mutual') - metalIn('Mutual'), us = group('US') - metalIn('US'), india = group('Indian') - metalIn('Indian'), later = group('EPF') + own(retirementGroup), coins = group('Crypto') + own(digitalGroup), gold = metal + own(metalGroup);
          final other = w.invested + w.things - funds - us - india - later - coins - gold - own(depositGroup) - own(thingGroup);
          return Strip(names: 10, [('Funds', l.primary, funds), ('US', l.violet, us), ('India', l.hue('teal'), india), ('Retirement', l.hue('green'), later), ('Deposits', l.hue('cyan'), own(depositGroup)), ('Gold', l.hue('amber'), gold), ('Crypto', l.hue('indigo'), coins), ('Banks', l.hue('sand'), w.inBanks), ('Property', l.hue('grey'), own(thingGroup)), ('Other', l.hue('mauve'), max(0, other))]);
        }(),
      ),
    if (w.banks.isNotEmpty) Fold('Bank balances', right: r0(w.inBanks), pad: false, [for (final (n, v, at) in w.banks) Line(lead: BankMark(n), title: n, detail: 'on ${dayMon(dayAt(at))}${n == 'Cash' ? '' : ' · tap to correct'}', value: r0(v), onTap: n == 'Cash' ? null : () => openBalance(context, n))]),
    if (owed > 0)
      Fold('What you owe', right: r0(owed), [
        Facts([if (w.loan > 0) Fact(b.loans.length > 1 ? 'Loans' : _loanName(b), r0(w.loan)), for (final x in b.cardDues.entries) if (x.value != 0) Fact(x.key, r0(x.value), detail: 'Last bill, not paid yet')]),
      ]),
    if (b.notListed.isNotEmpty) _hints(context),
    for (final MapEntry(key: g, value: l_) in parts.entries)
      if (l_.isNotEmpty)
        Fold(g, right: '${l_.any((x) => x.estimate) ? 'about ' : ''}${r0(own(g))}', pad: false, [
          for (final x in l_)
            () {
              final (icon, color) = lookOf(x.kind, l);
              final mine = str(x.x, 'id').isNotEmpty && b.myAssets.any((a) => a['id'] == x.x['id']);
              return Line(
                lead: Badge(icon, color),
                title: x.name,
                detail: _about(b, x),
                value: x.kind.how == Worthy.pension ? switch (pensionOf(x.x, b.today)) { null => '', final p => '${r0(p * 100)} a month' } : r0(x.paise),
                onTap: mine ? () => openAsset(context, own: x.x, worth: x.kind.how == Worthy.value ? x.paise : 0) : null,
                arrow: mine,
                wrap: true,
              );
            }(),
        ]),
    if (pensions.isNotEmpty) Note('Your employer has paid ${r0(pensions.fold(0, (t, h) => t + (real(h, 'pension_paid') * 100).round()))} into the pension fund (EPS). It is not in your net worth, because it only pays a monthly pension. Add EPS to see about how much.', line: 'Where the EPS part is', inset: 4),
    for (final n in b.doubled) Note('$n stands here from a report and as something you typed in, so it counts twice. Remove the one you typed in.', inset: 4),
    Padding(padding: const EdgeInsets.only(top: 14), child: Btn('Add something you own', () => openAsset(context), icon: Ico.plus, wide: true)),
    if (w.history.length > 1) Fold('Net worth over time', [Facts([for (final x in w.history.reversed.take(12)) Fact(dayMonYear(str(x, 'date')), r0(real(x, 'total') * 100), detail: (list(x, 'missing') ?? const []).isNotEmpty ? 'incomplete' : '')])]),
    for (final g in w.groups)
      Fold(g.name, right: r0(g.value), [
        Wells(top: 0, [('Worth', r0(g.value), null), ('Put in', g.items.any((x) => x['cost_known'] == false) ? 'Partly known' : r0(g.invested), null), ('Gain', g.items.every((x) => x['cost_known'] == false) ? 'Not known' : _signed(g.value - g.invested), g.items.every((x) => x['cost_known'] == false) ? null : _tone(l, g.value - g.invested))]),
        const SizedBox(height: 8),
        Facts([for (final x in sorted(g.items, (x, y) => real(y, 'value').compareTo(real(x, 'value')))) Fact(str(x, 'name'), r0(real(x, 'value') * 100), detail: '${x['cost_known'] == false ? 'Cost not known · ' : pct(x)}${str(x, 'type')}${{for (final x in g.items) str(x, 'group')}.length > 1 && str(x, 'source').isNotEmpty ? ' · ${str(x, 'source')}' : ''}')]),
        if (g.items.any((x) => x['cost_known'] == false)) const Note('The report does not say what you paid for some of these, so their gain is left out. Your broker’s holdings report has it.'),
        if (g.pledged > 0) Note('${r0(g.pledged)} of this is pledged as trading margin.'),
      ]),
    if (b.booked.isNotEmpty)
      Fold('Profit booked', right: _signed(b.booked.first.$2.values.fold(0, (x, y) => x + y)), [
        for (final (y, by) in b.booked.take(4)) ...[
          Padding(padding: const EdgeInsets.only(top: 8), child: Txt.quiet('$y, after charges')),
          Facts([for (final x in by.entries) if (x.value != 0) Fact(x.key, _signed(x.value), color: x.value < 0 ? l.bad : null)]),
        ],
      ]),
    if (app.device.canFetch && (fundsIn(b.holdings).isNotEmpty || coinsIn(b.holdings, b.myAssets).isNotEmpty || b.myAssets.any((x) => kindOf(x).how == Worthy.weight))) const _FundValues(),
    _importPanel(context, w.groups.isEmpty),
    if (str(b.more, 'holdings_as_of').isNotEmpty) Note('Holdings as of ${_date(str(b.more, 'holdings_as_of'))}', line: 'How recent this is', inset: 4),
    Panel(
      title: 'Invested each month',
      right: target > 0 ? Txt.quiet('goal ${r0(target)}') : null,
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Bars(size: 13, [for (final (i, m) in ms.indexed) (top: put[i] == 0 ? '' : '${put[i] < 0 ? '−' : ''}${k(put[i].abs())}', bottom: mon3(m), label: '${monthYear(m)} ${r0(put[i])}', share: max(0, put[i] / most), on: put[i] >= target, onTap: () => app.openList(Filter(show: Group.investing.name, month: m)))]),
          const Note('Money sent to investments and trading, less what came back. Trading money is included, because the bank statement does not split it.', line: 'What this counts'),
          Pills([for (final v in const [10, 20, 30, 50]) Pill('Goal $v%', () => app.device.pref('investShare', v), on: want == v)]),
          SaveField('Another goal, in % of take-home pay', const [10, 20, 30, 50].contains(want) ? null : want, (v) => app.device.pref('investShare', plain(v)), hint: '25', max: 100, error: 'Enter a number up to 100.'),
        ],
      ),
    ),
    if (scores.isNotEmpty) Fold('Credit score', right: '${scores.first['score']}', [Facts([for (final s in scores.take(6)) Fact(dayMonthYear(str(s, 'date')), '${s['score']}', detail: str(s, 'source'))])]),
  ];
}

/// Where the figure of one thing comes from.
String _about(Book b, Owned x) => x.estimate
    ? 'An estimate, not a quote'
    : x.from.isNotEmpty
    ? 'From EPFO’s message of ${dayMon(x.day)}'
    : x.kind.how == Worthy.pension
    ? 'A pension, not in the total'
    : x.priced
    ? '${numberText(real(x.x, 'amount'))}${x.kind.how == Worthy.weight ? ' g' : ' ${str(x.x, 'coin')}'}, price of ${dayMon(x.day)}'
    : x.added > 0
    ? 'With ${many(x.added, 'payment')} since ${dayMon(x.day)}'
    : real(x.x, 'rate') != 0
    ? '${numberText(real(x.x, 'rate'))}% a year, from ${dayMon(x.day)}'
    : x.day.isEmpty ? '' : 'on ${dayMon(x.day)}';

/// Things that your payments speak of. One tap adds them, with what you paid in.
/// A tradebook that an older version added as if each trade was something you own.
Widget _trades(BuildContext context, Set<String> from) {
  final app = context.app, l = context.look, sum = app.book.holdings.where((h) => from.contains(h['source']) && const {'indian_equity', 'mutual_fund', ''}.contains(str(h, 'asset'))).fold(0, (t, h) => t + (real(h, 'value') * 100).round());
  return Panel(
    pad: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [Badge(Ico.alert, l.warn), const SizedBox(width: 13), Expanded(child: Txt('${r0(sum)} here are trades, not what you own', size: 17, weight: 600))]),
        const SizedBox(height: 8),
        const Txt.quiet('A tradebook lists each time you bought or sold. It was added as if you still had all of it. Take it out, then add the Holdings report of your broker.', size: 15),
        Pills([
          Btn('Take them out', () async {
            final x = await app.device.dropTrades();
            app.tell(x == null ? 'It could not be saved' : '${many(x.added, 'row')} taken out', x == null ? null : () async => app.device.undoStatement(x));
          }, primary: true),
        ]),
      ],
    ),
  );
}

Widget _hints(BuildContext context) {
  final b = context.app.book, d = context.app.device, l = context.look;
  return Panel(
    title: 'Do you own these?',
    child: Column(
      children: [
        for (final h in b.notListed.take(4))
          () {
            final (icon, color) = lookOf(h.kind, l);
            return Line(
              lead: Badge(icon, color),
              title: h.kind.name,
              detail: h.count == 0 ? 'You have a loan for one' : '${many(h.count, 'payment')} since ${dayMonYear(h.from)}',
              value: h.paise > 0 ? r0(h.paise) : '',
              onTap: () => openAsset(context, kind: h.kind, worth: h.kind.how == Worthy.value ? h.paise : 0),
            );
          }(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Link('Do not ask about these', () => d.pref('notMine', {...(b.pref('notMine') is List ? b.pref('notMine') as List : const []), for (final h in b.notListed) h.kind.id}.toList())),
        ),
      ],
    ),
  );
}

/// Today's fund values, only when you ask for them.
class _FundValues extends StatefulWidget {
  const _FundValues();
  @override
  State<_FundValues> createState() => _FundValuesState();
}

class _FundValuesState extends State<_FundValues> {
  bool busy = false;
  String wrong = '';
  Future<void> _get(Future<String> Function() run) async {
    setState(() => busy = true);
    final w = await run();
    if (mounted) {
      setState(() {
        busy = false;
        wrong = w;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = context.app.book, d = context.app.device, l = context.look, f = map(b.s, 'funds'), coins = coinsIn(b.holdings, b.myAssets).isNotEmpty, funds = fundsIn(b.holdings).isNotEmpty, metals = b.myAssets.any((x) => kindOf(x).how == Worthy.weight);
    final days = [for (final k in ['values', 'metals', 'coins']) for (final v in (map(f, k) ?? const {}).values) if (v is List && v.length == 2) '${v[1]}'], last = days.fold('', (a, x) => x.compareTo(a) > 0 ? x : a), gold = map(f, 'metals');
    return Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Badge(Ico.swap, l.primary), const SizedBox(width: 13), const Expanded(child: Txt('Newest prices', size: 19, weight: 600))]),
          const SizedBox(height: 8),
          Txt.quiet(last.isEmpty ? 'For your funds, gold and silver. AMFI publishes new values every working day.' : 'Prices of ${dayMonYear(last)}.', size: 15),
          if (metals && gold != null) Facts([for (final (k, n) in const [('gold', 'Gold, 24 carat'), ('silver', 'Silver')]) if (gold[k] case [final num v, _]) Fact(n, 'about ${r0(v * 100)} a gram')]),
          if (funds || metals || yes(f, 'withCoins')) Pills([Btn(busy ? 'One moment' : last.isEmpty ? 'Get the prices' : 'Update now', busy ? null : () => _get(d.fetchValues))]),
          if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
          const SizedBox(height: 6),
          if (coins) SwitchLine('Crypto prices too, from CoinDCX', yes(f, 'withCoins'), (on) => _get(() async {
            await d.fetchCoins(on);
            return on ? d.fetchValues() : '';
          })),
          if (funds || metals || yes(f, 'withCoins')) SwitchLine('Every day, when I open Sorted', yes(f, 'daily'), (on) => _get(() async {
            await d.fetchDaily(on);
            return '';
          })),
          const Note('Sorted loads AMFI’s list of fund values, and works out the price of gold and silver from the gold and silver funds in it. If you turn on crypto prices, it also loads CoinDCX’s list of all coins. Both lists are the same for everyone, and what you own is looked up on this device. Nothing about you is sent. These are the only things Sorted uses the internet for, and only when you tap a button for it or turn this on.', line: 'What goes over the internet'),
        ],
      ),
    );
  }
}

/// Adding reports, with where to get them.
Widget _importPanel(BuildContext context, bool first) => Panel(
  pad: true,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(children: [Badge(Ico.up, context.look.hue('teal')), const SizedBox(width: 13), Expanded(child: Txt(first ? 'Add your investments' : 'Update your investments', size: 19, weight: 600))]),
      const SizedBox(height: 8),
      const Txt.quiet('One statement has all your shares and mutual funds in India, whichever apps you use. Reports of brokers add what you paid and your profits.', size: 15),
      Pills([Btn('Choose files', () => openStatements(context), primary: first)]),
      const Note('It is called a consolidated account statement, or CAS. CDSL or NSDL emails it to you each month you trade. You can also ask for it on cdslindia.com, or for mutual funds alone on camsonline.com or mfcentral.com. It is a PDF. The password is your PAN in capital letters, or on the two fund sites the one you choose there.', line: 'Where to get the statement'),
      const Note('In your broker’s app or website, look under Reports for Holdings, Profit and loss, or Tax report. Choose Excel or CSV.', line: 'Where to get broker reports'),
    ],
  ),
);

// ---- Subscriptions ----

List<Widget> _subs(BuildContext context) {
  final b = context.app.book, l = context.look, all = b.subs, drop = all.where((s) => b.pref(s.id) == 'cancel').toList(), sum = all.fold(0, (t, s) => t + s.paise), up = all.where((s) => s.before > 0).length, note = b.budget(b.thisMonth).where((r) => r.categories.contains(subscriptions)).firstOrNull?.note ?? '';
  return [
    ..._head('Subscriptions', 'Every recurring charge'),
    if (all.isEmpty)
      const Panel(child: Nothing(Ico.wallet, 'None found yet', 'A charge shows here once it repeats in two months.'))
    else ...[
      _Hero('In a year', sum * 12, [
        Wells([('A month', r0(sum), null), ('Charges', '${all.length}', null), ('Went up', '$up', up > 0 ? l.warn : null)]),
        if (drop.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 9), child: Txt('Cancelling the ${drop.length} you marked saves ${r0(drop.fold(0, (t, s) => t + s.paise) * 12)} a year.', size: 14, color: l.good)),
      ]),
      Panel(
        child: Column(
          children: [
            for (final s in all)
              Line(
                lead: Badge(null, l.hue('indigo'), letter: s.name[0].toUpperCase()),
                title: s.name,
                detail: b.pref(s.id) == 'cancel' ? 'You want to cancel this' : s.before > 0 ? 'Up from ${r0(s.before)}' : '${r0(s.paise * 12)} a year',
                value: r0(s.paise),
                valueColor: b.pref(s.id) == 'cancel' ? l.bad : s.before > 0 ? l.warn : null,
                onTap: () => _openSub(context, s),
              ),
          ],
        ),
      ),
    ],
    if (note.isNotEmpty) Note('Your budget says: $note', line: 'A note from your budget', inset: 4),
    const Note('Marking one here is a reminder to yourself. Cancel it with the company, and it drops off this list when the charges stop.', line: 'How marking works', inset: 4),
  ];
}

void _openSub(BuildContext context, Subscription s) => openSheet(context, (c) {
  final app = c.app, now = app.book.pref(s.id);
  Widget mark(String text, String v) => Btn(text, () {
    app.device.pref(s.id, now == v ? null : v);
    Navigator.pop(c);
  }, primary: now == v, wide: true);
  return [
    SheetTop(s.name, above: 'Last paid ${dayMonth(s.last.day)}'),
    Wells([('A month', r0(s.paise), null), ('A year', r0(s.paise * 12), null), ('Before', s.before > 0 ? r0(s.before) : 'Same', s.before > 0 ? c.look.warn : null)]),
    Two(mark('Keep', 'keep'), mark('Want to cancel', 'cancel')),
    const SizedBox(height: 10),
    Btn('See the payments', () {
      Navigator.pop(c);
      app.openList(Filter(show: 'all', words: s.name));
    }, wide: true),
    const Note('Marking it here is a reminder to yourself. It drops off the list once the charges stop.', line: 'How marking works', inset: 4),
  ];
});

// ---- Weekly summary ----

List<Widget> _week(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, x = b.weekly, five = [...x.before.reversed, x.week], most = five.fold(1, (m, w) => max(m, w.spent)), p = x.percent;
  final up = x.changes.where((u) => u.more > 20000).take(4).toList(), fell = x.changes.where((u) => u.more < -20000).toList(), down = fell.skip(max(0, fell.length - 2)).toList().reversed, late = b.late(b.thisMonth, 'some payments are still missing.');
  return [
    ..._head('Last week', '${dayMon(x.from)} to ${dayMon(x.to)}'),
    _Hero('Spent last week', x.week.spent, beside: p == null ? null : _Chip(x.words, p > 0 ? Ico.up : Ico.down, p > 0 ? l.bad : l.good), [Wells([('Usual week', r0(x.average), null), ('Payments', '${x.week.entries.length}', null)])]),
    Panel(title: 'Five weeks', pad: true, child: Bars(size: 13, [for (final (i, w) in five.indexed) (top: k(w.spent), bottom: i == 4 ? 'Last' : dayMon(w.from), label: '${dayMon(w.from)} ${r0(w.spent)}', share: w.spent / most, on: i == 4, onTap: null)])),
    if (x.week.by.isNotEmpty) Panel(title: 'Where it went', pad: true, child: Strip([for (final c in sorted(x.week.by.entries, (a, b) => b.value.compareTo(a.value))) (shortName(c.key), l.of(c.key), c.value)])),
    if (x.late.isNotEmpty)
      Note('Not compared with your usual week, because payments from ${x.late.join(', ')} are not in yet.', inset: 4)
    else
      Panel(title: 'One thing to cut', pad: true, child: Txt(x.tip.isEmpty ? 'Nothing stood out last week. Keep going.' : x.tip)),
    if (up.isNotEmpty) Panel(title: 'What went up', right: const Txt.quiet('against usual'), pad: true, child: Facts([for (final u in up) Fact(categoryName(u.category), '+${r0(u.more)}', detail: '${r0(u.spent)} last week', color: l.bad)])),
    if (down.isNotEmpty) Panel(title: 'What went down', pad: true, child: Facts([for (final u in down) Fact(categoryName(u.category), r0(u.more), detail: '${r0(max(0, u.spent))} last week', color: l.good)])),
    Panel(
      title: 'Budgets at risk',
      right: Txt.quiet(monthYear(b.thisMonth)),
      child: x.risk.isEmpty
          ? const Nothing(Ico.ok, 'None', 'Every line is on track this month.')
          : Column(children: [for (final (r, end) in x.risk) Line(lead: Badge(Ico.target, r.spent > r.limit! ? l.bad : l.warn), title: r.title, detail: r.spent > r.limit! ? 'Over by ${r0(r.spent - r.limit!)}' : 'On the way to ${r0(end)}', value: r0(r.spent), onTap: () => openBudgetLine(context, r.name))]),
    ),
    if (late != null) Note(late, line: 'Some statements are still to come', inset: 4),
    const SizedBox(height: 14),
    Btn('See the payments', () => app.openList(Filter(show: Group.spending.name, month: x.to.substring(0, 7))), wide: true),
  ];
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.icon, this.color);
  final String text;
  final Ico icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 4, 11, 4),
    decoration: BoxDecoration(color: color.withValues(alpha: .13), borderRadius: BorderRadius.circular(20)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [Sign(icon, size: 16, color: color), const SizedBox(width: 4), Txt(text, size: 14, weight: 500, color: color)]),
  );
}

// ---- Shared money ----

List<Widget> _shared(BuildContext context) {
  final b = context.app.book, l = context.look;
  return [
    ..._head('Shared money', 'What others owe or share'),
    for (final x in b.shares)
      Panel(
        title: '${x.who}, ${monthYear(b.thisMonth)}',
        right: Txt(x.arrived ? 'received' : 'waiting', size: 14, color: x.arrived ? l.good : l.warn),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Column(children: [Meter(x.got / x.want, color: l.good, top: 4), Wells([('Agreed', r0(x.want), null), ('Received', r0(x.got), null), ('Still to come', r0(max(0, x.want - x.got)), null)])]),
            ),
            for (final e in x.entries) PaymentLine(e),
          ],
        ),
      ),
    for (final x in b.laterShares)
      Panel(
        title: str(x, 'name'),
        pad: true,
        child: Txt('${r0(real(x, 'amount') * 100)} a month is expected from ${monthYear(str(x, 'starts'))}. The app shows here when it arrives${context.app.device.captures ? ', and reminds you on the 7th if it has not' : ''}.'),
      ),
    if (b.myShares.isNotEmpty) Panel(title: 'Agreed each month', child: Column(children: [for (final x in b.myShares) Line(lead: Badge(Ico.split, l.hue('pink')), title: str(x, 'name'), detail: 'Tap to change', value: r0(real(x, 'amount') * 100), onTap: () => openShare(context, x))])),
    Padding(padding: const EdgeInsets.only(top: 14), child: Btn('Add a monthly share', () => openShare(context), icon: Ico.plus, wide: true)),
    if (b.debts.isNotEmpty || b.owing.isNotEmpty) const OwedPanel() else const Panel(title: 'Splits', child: Nothing(Ico.split, 'Nothing to settle', 'Open a payment and tap Split with someone, or add what you owe.')),
    Padding(padding: const EdgeInsets.only(top: 14), child: Btn('Add what you owe', () => openOwing(context), icon: Ico.plus, wide: true)),
  ];
}

// ---- F&O ----

List<Widget> _fo(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, ys = b.foYears, ms = b.foMonths, limit = b.pref('foLimit') as num?;
  if (ys.isEmpty) return _nothing('F&O results', 'Futures and options', 'No results yet', 'They come with your broker’s P&L file.');
  final y = ys.last, net = b.foNet(y), charges = b.foCharges(y), passed = [for (final m in ms) if (limit != null && -m.net > limit * 100) m];
  return [
    ..._head('F&O results', 'Futures and options, after charges'),
    _Hero(y, net, color: net < 0 ? l.bad : null, [
      Wells([('Before charges', _signed(net - charges), _tone(l, net - charges)), ('Charges', r0(charges), null)]),
      const SizedBox(height: 9),
      Txt.quiet('All years together: ${_signed(ys.fold(0.0, (t, z) => t + b.foNet(z)))}, of which ${r0(ys.fold(0.0, (t, z) => t + b.foCharges(z)).abs())} was charges.'),
    ]),
    Panel(
      title: 'Loss limit',
      right: const Txt.quiet('each month'),
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SaveField('Stop for the month after losing', limit, (v) => app.device.pref('foLimit', plain(v)), clear: () => app.device.pref('foLimit', null)),
          if (passed.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt('Passed in ${passed.take(4).map((m) => monthYear(m.month)).join(', ')}.', size: 14, color: l.bad)),
          Note(
            ms.isEmpty
                ? 'Monthly results come with your broker’s next P&L file. The limit is checked then. It cannot stop a trade.'
                : '${ms.first.net < 0 ? '${monthYear(ms.first.month)}: ${r0(-ms.first.net)} lost. ' : ''}The limit is checked when new results come in with your monthly update. It cannot stop a trade.',
            line: 'When it is checked',
          ),
        ],
      ),
    ),
    if (ms.isNotEmpty) ...[
      Panel(title: 'Each month, after charges', pad: true, child: UpDown([for (final m in ms.take(12).toList().reversed) (mon1(m.month), m.net)])),
      Fold('Month by month', [Facts([for (final m in ms.take(12)) Fact(monthYear(m.month), _signed(m.net), detail: '${many(m.trades, 'trade')}, ${r0(m.charges)} charges${passed.contains(m) ? ' · past your limit' : ''}', color: _tone(l, m.net))])]),
    ],
    Fold('By year', [Facts([for (final z in ys.reversed) Fact(z, _signed(b.foNet(z)), detail: '${r0(b.foCharges(z))} charges', color: _tone(l, b.foNet(z)))])]),
    Fold('What made it', right: y, [Facts([for (final (n, v) in b.foParts(y)) Fact(n, _signed(v), color: _tone(l, v))])]),
  ];
}

// ---- Tax ----

const _kinds = {
  'equity_long_term': 'Shares and equity funds, over a year',
  'equity_short_term': 'Shares and equity funds, up to a year',
  'other_long_term': 'Other funds, long term',
  'other_short_term': 'Other funds and US stocks, short term',
  'fno': 'F&O after charges',
  'intraday': 'Intraday shares',
  'dividends': 'Dividends',
  'interest': 'Bank interest',
  'crypto': 'Crypto sold at a profit',
  'crypto_loss': 'Crypto sold at a loss, which reduces no tax',
};

List<Widget> _tax(BuildContext context) {
  final b = context.app.book, l = context.look, d = context.app.device, t = Tax.of(b);
  final name = str(t.rules, 'year'), y = int.parse(name.substring(0, 4)), next = '${y + 1}', best = min(t.newRegime, t.oldRegime), most = max(1.0, max(t.newRegime, t.oldRegime)), end = '$next-03-31';
  String v(double x) => r0(x * 100);
  if (t.salary <= 0) {
    return [
      ..._head('Tax', 'April $y to March $next'),
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Txt('What is your yearly salary before tax?', size: 19, weight: 600),
            const SizedBox(height: 6),
            const Txt.quiet('Your offer letter or Form 16 has it. The app compares the new and the old regime for you, for people under 60.'),
            SaveField('Yearly salary before tax', null, (x) => d.pref('taxSalary:$name', plain(x)), hint: '₹12,00,000'),
          ],
        ),
      ),
    ];
  }
  final last = b.section('tax_years').where((z) => int.tryParse(str(z, 'year').split('-').first) == y - 1).firstOrNull, loss = (list(last, 'items') ?? const []).cast<Json>().where((i) => i['kind'] == 'fno').fold(0.0, (s, i) => s + real(i, 'amount')), missing = list(t.year, 'missing') ?? const [];
  return [
    ..._head('Tax', 'April $y to March $next'),
    _Hero(t.newIsBetter ? 'New regime costs less' : 'Old regime costs less', best * 100, [Txt.quiet('${v((t.newRegime - t.oldRegime).abs())} less than the other')]),
    const Note('An estimate for the year, from your yearly package and the gains so far. Your Form 16 and a tax adviser have the final word.', line: 'This is an estimate', inset: 4),
    Panel(pad: true, child: Column(children: [for (final (n, x) in [('New regime', t.newRegime), ('Old regime', t.oldRegime)]) BarLine(n, v(x), [(x / most, x == best ? l.good : l.hue('grey'))])])),
    Fold('Your figures', [
      SaveField('Yearly salary before tax', t.salary, (x) => d.pref('taxSalary:$name', plain(x))),
      SaveField('Deductions under the old regime', t.deductions, (x) => d.pref('taxDeductions:$name', plain(x)), error: 'Enter the total in rupees, such as 150000.'),
      Note('Add up 80C (up to ₹1.5 lakh), health insurance, the rent allowance exemption and your own NPS. ${t.newIsBetter ? 'The old regime only wins if they come to more than about ${v(t.deductionsToSwitch)}. ' : ''}The new regime does not allow these, but your employer’s NPS payment counts in both.', line: 'What to add up'),
    ]),
    Fold('Investments and trading', right: '${v(t.onInvestments)} tax', [
      Facts([for (final x in _kinds.entries) if (t.sumOf(x.key) != 0) Fact(x.value, _signed(t.sumOf(x.key) * 100), color: t.sumOf(x.key) < 0 ? l.bad : null), Fact('Tax these add, new regime', v(t.onInvestments))]),
      if (end.compareTo(b.today) >= 0 && t.freeGains > 0) Note('You can still book about ${v(t.freeGains)} of gains on shares and equity funds held over a year without tax, until 31 March $next.', line: 'Gains you can still book tax-free'),
    ]),
    if (loss < 0)
      Fold('F&O loss to carry forward', [
        Txt('${str(last, 'year')} closed at ${v(loss)} in F&O.'),
        const Note('A loss like this can reduce tax on later F&O profit for up to 8 years, but only if that year’s return was filed on time and reported it. Check that yours did.', line: 'What it is good for'),
      ]),
    Fold('Dates', [
      Facts([
        for (final (day, what, more) in [
          ('$next-01-31', 'Rent and investment proofs', 'Many companies ask around January. Check yours.'),
          ('$next-03-15', 'Last advance tax payment', 'If you owe over ₹10,000 beyond what your salary covers'),
          (end, 'Year ends', 'Last day for old-regime investments and for booking gains'),
          if (t.sumOf('fno') != 0 || b.foYears.isNotEmpty) ('$next-08-31', 'File your return, ITR-3', 'For F&O without an audit. Check nearer the time.') else ('$next-07-31', 'File your return', 'ITR-1 or ITR-2 for most salaried people. Check nearer the time.'),
        ])
          if (day.compareTo(b.today) >= 0) Fact(what, dayMon(day), detail: more),
      ]),
    ]),
    if (missing.isNotEmpty) Fold('Not in this estimate', [for (final x in missing) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Txt.quiet('$x'))]),
    if (str(t.rules, 'checked_on').isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Txt.quiet('Tax rules checked on ${dayMonthYear(str(t.rules, 'checked_on'))}.')),
  ];
}
