import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../goals.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../sheets/goals.dart';
import '../ui.dart';
import '../words.dart';

Color goalColor(Look l, Goal g) => switch (g.kind) { 'fund' => l.good, 'loan' => l.violet, 'trip' => l.primary, _ => l.hue('sand') };

/// "August", with the year when it is not this one.
String monthText(Book b, String m) => m.startsWith(b.today.substring(0, 4)) ? monthName(m) : monYear(m);

List<Widget> goalsPage(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, goals = b.goals, sum = goals.fold(0, (t, g) => t + (g.reached ? 0 : g.monthly));
  final late = goals.where((g) => g.lateBy > 0).firstOrNull;
  final add = Padding(padding: const EdgeInsets.only(top: 14), child: Btn('Add a goal', () => openGoal(context), icon: Ico.plus, wide: true));
  final next = Panel(child: Line(lead: Badge(Ico.swap, l.hue('teal')), title: 'Where should the next ₹10,000 go?', detail: 'Loan, fund or investing, side by side', wrap: true, onTap: () => app.goPlan(Plan.next)));
  if (goals.isEmpty) {
    return [
      const Heading('Goals'),
      const Txt.quiet('What you save for, and when you get there', size: 16),
      const Panel(child: Nothing(Ico.star, 'No goals yet', 'An emergency fund, a trip, or a loan that ends early. You see the month in which each is done.')),
      add,
      next,
    ];
  }
  return [
    const Heading('Goals'),
    Txt.quiet(sum > 0 ? '${r0(sum)} a month goes to them' : 'Nothing goes to them yet', size: 16),
    Panel(child: Column(children: [for (final g in goals) GoalLine(g)])),
    if (late != null) _Late(late),
    next,
    add,
  ];
}

class GoalLine extends StatelessWidget {
  const GoalLine(this.g, {super.key});
  final Goal g;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, loan = g.kind == 'loan' && g.id == loanGoal;
    final when = g.reached ? 'Reached' : g.end.isEmpty ? 'No date yet' : monthText(b, g.end);
    final under = loan ? '${many(g.early, 'month')} early' : g.reached ? '' : g.lateBy > 0 ? 'Wanted by ${monthText(b, g.by)}' : '${r0(g.monthly)} a month';
    return InkWell(
      onTap: () => openGoal(context, g),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Mini(g.part, color: goalColor(l, g)),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(g.name, weight: 550, height: 1.35, lines: 1), Txt.quiet(loan ? '${r0(b.loan!.balance * 100)} left' : '${r0(g.have)} of ${r0(g.want)}', lines: 1)])),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Txt(when, weight: 550, height: 1.35, color: g.reached ? l.good : null), if (under.isNotEmpty) Txt(under, size: 14, color: g.lateBy > 0 ? l.warn : l.quiet)]),
          ],
        ),
      ),
    );
  }
}

/// A goal that is done later than you want, and the two ways out.
class _Late extends StatelessWidget {
  const _Late(this.g);
  final Goal g;
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, d = app.device, step = g.seen == 'tell' ? 'goal:${g.id}' : '', n = salariesTo(b, g.by, step), left = g.want - g.have, need = n < 1 ? 0 : ((left / n) / 10000).ceil() * 10000, more = need - g.monthly, free = unused(b);
    final give = more <= 0 ? 0 : free < more ? free : more, then = endOf(b, left, g.monthly + give, step);
    return Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(g.end.isEmpty ? '${g.name} has no money each month' : '${g.name} is ${many(g.lateBy, 'month')} late', weight: 550),
          const SizedBox(height: 6),
          Txt.quiet(
            need == 0
                ? '${monthYear(g.by)} comes before your next salary.'
                : give == more
                ? '${r0(need)} a month instead of ${r0(g.monthly)} gets you there by ${monthText(b, g.by)}. You have ${r0(free)} a month that no goal uses.'
                : '${r0(need)} a month instead of ${r0(g.monthly)} gets you there by ${monthText(b, g.by)}. ${give > 0 ? 'The ${r0(free)} a month that no goal uses gets you there by ${monthText(b, then)}.' : fundTakesRest(b) ? 'The emergency fund takes the rest of your savings.' : 'All of your savings go to goals already.'}',
          ),
          if (give > 0)
            Two(
              Btn('Use the ${r0(give)}', () => saveGoal(d, g, {'monthly': plain((g.monthly + give) / 100)}), primary: true, wide: true),
              Btn('Move the date', () => saveGoal(d, g, {'by': g.end}), wide: true),
            )
          else
            Padding(padding: const EdgeInsets.only(top: 14), child: Btn(g.end.isEmpty ? 'Change the goal' : 'Move the date', () => g.end.isEmpty ? openGoal(context, g) : saveGoal(d, g, {'by': g.end}), wide: true)),
        ],
      ),
    );
  }
}

// ---- The next ₹10,000 ----

class NextPage extends StatefulWidget {
  const NextPage({super.key});
  @override
  State<NextPage> createState() => _NextPageState();
}

class _NextPageState extends State<NextPage> {
  static int paise = 1000000;
  bool other = false;
  void _set(int v) => setState(() {
    paise = v;
    other = false;
  });

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, d = app.device, costs = monthCosts(b), months = b.prefOr('fundMonths', 3), fund = roundUp(b.fund * 100), lasts = costs <= 0 ? null : fund / costs, x = b.loan;
    final extra = x == null ? 0.0 : b.extraLoan, now = x?.run(extra), then = x?.after(paise / 100).run(extra), investFirst = b.pref('nextAfter') == 'invest', rate = x == null ? '' : numberText(double.parse((x.rate * 100).toStringAsFixed(2)));
    final first = lasts != null && lasts < months ? 'fund' : x != null && now != null && !investFirst ? 'loan' : 'invest', order = ['fund', if (x != null && now != null) ...investFirst ? ['invest', 'loan'] : ['loan', 'invest'] else 'invest'];
    Widget card(String id, Ico icon, Color color, String name, String detail, List<(String, String)> facts, VoidCallback go) => Panel(
      child: InkWell(
        onTap: go,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [Badge(icon, color), const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(name, size: 17, weight: 600, height: 1.35), Txt.quiet(detail)])), if (id == first) Txt('First', size: 14, weight: 550, color: l.good)]),
              for (final (k, v) in facts) Padding(padding: const EdgeInsets.only(top: 9), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 2, child: Txt.quiet(k, size: 15)), const SizedBox(width: 12), Expanded(flex: 3, child: Txt(v, size: 15, weight: 500, align: TextAlign.end))])),
            ],
          ),
        ),
      ),
    );
    final cards = {
      'fund': () => card('fund', Ico.shield, l.good, 'Emergency fund', 'For a bad month', [
        costs <= 0 ? ('Lasts you', 'Set your limits to see it') : ('Lasts you', '${(fund / costs).toStringAsFixed(1)} to ${((fund + paise) / costs).toStringAsFixed(1)} months'),
      ], () => openGoal(context, b.goals.where((g) => g.id == fundGoal).firstOrNull, 'fund')),
      'loan': () => card('loan', Ico.key, l.violet, str(x!.loan, 'name').split(RegExp('[,(]')).first.trim(), 'A sure saving', [
        ('Interest saved', 'about ${r0(((now!.interest - then!.interest) / 10).round() * 1000)}'),
        ('The loan ends', now.months == then.months ? 'In the same month' : '${many(now.months - then.months, 'month')} sooner'),
      ], () => app.goPlan(Plan.loan)),
      'invest': () => card('invest', Ico.up, l.hue('teal'), 'Invest', 'Can grow or shrink', [
        x == null ? ('What it brings', 'Nobody can say') : ('To beat the loan', 'over $rate% a year, after tax'),
      ], () => app.goPlan(Plan.wealth)),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading('The next ${r0(paise)}'),
        const Txt.quiet('What it would do in each place', size: 16),
        Pills([for (final v in const [500000, 1000000]) Pill(r0(v), () => _set(v), on: paise == v && !other), Pill('Other', () => setState(() => other = true), on: other || paise != 500000 && paise != 1000000)]),
        if (other) SaveField('Amount', null, (v) => _set(v <= 0 ? 1000000 : roundUp(v * 100)), hint: '₹25,000'),
        for (final id in order) cards[id]!(),
        Note('The fund comes first while it lasts less than ${numberText(months)} months of your costs${costs > 0 ? ', which are about ${r0(costs)} a month' : ''}. That is a rule of thumb, and you can change it.', line: 'Why this order', inset: 4),
        Fold('Change the order', [
          const Txt.quiet('The fund comes first until it lasts'),
          Pills([for (final v in const [0, 3, 6]) Pill(v == 0 ? 'Never first' : '$v months', () => d.pref('fundMonths', v == 3 ? null : v), on: months == v)]),
          if (x != null) ...[
            const SizedBox(height: 14),
            const Txt.quiet('After that'),
            Pills([Pill('The loan', () => d.pref('nextAfter', null), on: !investFirst), Pill('Investing', () => d.pref('nextAfter', 'invest'), on: investFirst)]),
          ],
        ]),
      ],
    );
  }
}
