import 'dart:math';

import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../sheets/banks.dart';
import '../sheets/drive.dart';
import '../sheets/others.dart';
import '../sheets/help.dart';
import '../sheets/missing.dart';
import '../sheets/own.dart';
import '../sheets/payment.dart';
import '../sheets/sheet.dart';
import '../sheets/when.dart';
import '../words.dart';
import 'ahead.dart' show shortLine;
import 'money.dart';
import 'ours.dart' show OurPanel;
import 'plan.dart' show PlanTiles;

/// The sections Home can show, and the ones it starts with. The rest is one tap or a search away.
const _sections = {'need': 'Needs you', 'look': 'This month', 'money': 'Money', 'ours': 'Our home', 'latest': 'Latest payments', 'plans': 'Plan at a glance', 'bills': 'Coming up', 'owe': 'Splits', 'where': 'All categories', 'pay': 'Bank and cards', 'flow': 'Money in and out', 'tiles': 'Invested, one-offs, family'};
const _start = ['need', 'look', 'money', 'ours', 'latest'];

({List<String> order, List<String> on}) _layout(Book b) {
  final v = b.pref('homeView'), s = v is Json ? v : null, had = list(s, 'order') ?? const [], order = [for (final k in had) if (_sections.containsKey(k == 'bal' ? 'money' : k)) k == 'bal' ? 'money' : '$k'];
  return (order: [...order, for (final k in _sections.keys) if (!order.contains(k)) k], on: [for (final k in list(s, 'on') ?? _start) if (_sections.containsKey(k)) '$k', if (had.isNotEmpty && !had.contains('money')) 'money', if (had.isNotEmpty && !had.contains('ours')) 'ours']);
}

/// Where the circle is on Today and in Money, for the opening logo to grow into.
final todayRing = GlobalKey(), homeRing = GlobalKey();

List<Widget> homePage(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, m = app.month, now = m == b.thisMonth, spent = b.spendingIn(m), by = Book.byCategory(spent), safe = now ? b.safe : null, show = _layout(b);
  final late = b.late(m, 'the total will grow as statements come in.');
  void category(String c) => c == noCategory ? app.go(Tab.review) : app.openList(Filter(show: Group.spending.name, category: c, month: m));
  final legend = [
    for (final (c, v) in by.take(3)) _LegendButton(Dot(l.of(c)), shortName(c), k(v), () => category(c)),
    if (by.isNotEmpty) _LegendButton(null, 'All categories', null, () => openCategories(context, m)),
  ];
  Widget? section(String id) => switch (id) {
    'need' => now ? const _NeedsYou() : null,
    'look' => _Look(m),
    'latest' => _Latest(m),
    'plans' => now && b.hist != null ? const PlanTiles() : null,
    'bills' => now ? const _Bills() : null,
    'money' => !now || b.pots(m).every((p) => p.name == 'Cash') ? null : const MoneyPanel(),
    'ours' => now && b.ours != null ? OurPanel(b.ours!) : null,
    'owe' => b.debts.isEmpty && b.owing.isEmpty && b.dues.isEmpty ? null : const OwedPanel(),
    'where' => by.isEmpty ? null : Panel(title: 'All categories', pad: true, child: CategoryBars(spent, m)),
    'pay' => _PaidWith(spent, m),
    'flow' => Panel(title: 'Money in and out', right: const Txt.quiet('tap for detail'), pad: true, child: FlowBars(m)),
    _ => _Tiles(m),
  };
  return [
    if (b.isNew) const Welcome(),
    MonthSteps(app, days: true),
    MoneyRing(m, at: homeRing, onTap: () => safe != null ? openSafe(context) : openCategories(context, m)),
    if (legend.isNotEmpty)
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
        child: Column(children: [for (var i = 0; i < legend.length; i += 2) Row(children: [Expanded(child: legend[i]), const SizedBox(width: 24), Expanded(child: i + 1 < legend.length ? legend[i + 1] : const SizedBox())])]),
      ),
    if (late != null) Note(late, line: 'Some statements are still to come', inset: 4),
    for (final id in show.order) if (show.on.contains(id)) ?section(id),
    Link('Edit Home', () => openHomeEditor(context), middle: true),
  ];
}

/// The month as a circle: the largest categories, and what is safe to spend in the middle.
class MoneyRing extends StatelessWidget {
  const MoneyRing(this.month, {super.key, required this.at, required this.onTap});
  final String month;

  /// Marks the circle itself, for the opening logo.
  final GlobalKey at;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, spent = b.spendingIn(month), sum = total(spent), by = Book.byCategory(spent), safe = month == b.thisMonth ? b.safe : null;
    final limit = b.budget(month).fold(0, (t, r) => t + (r.limit ?? 0)), most = [limit, sum, 1].reduce(max), rest = by.skip(5).fold(0, (t, x) => t + x.$2);
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Press(
          onTap: onTap,
          scale: .98,
          radius: 200,
          child: LayoutBuilder(
            builder: (_, c) => Ring(
              key: at,
              [for (final (n, v) in by.take(5)) (l.of(n), v / most), (l.hue('grey'), rest / most)],
              size: min(276, c.maxWidth * .8),
              width: 13,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Txt(safe != null ? 'Safe to spend today' : 'Spent', color: l.quiet, height: 1.35),
                  SizedBox(width: 200, child: Center(child: Big(safe != null ? max(0, safe.now) : sum, color: safe != null && safe.now < 0 ? l.bad : null, count: true))),
                  Txt.quiet(safe != null ? '${r0(sum)} spent this month' : limit > 0 && sum > limit ? '${r0(sum - limit)} over budget' : many(spent.length, 'payment')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendButton extends StatelessWidget {
  const _LegendButton(this.dot, this.name, this.value, this.onTap);
  final Widget? dot;
  final String name;
  final String? value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    scale: 1,
    child: SizedBox(height: 44, child: Row(children: [if (dot != null) ...[dot!, const SizedBox(width: 7)], Expanded(child: Txt.quiet(name, lines: 1)), value != null ? Txt(value!, size: 14, weight: 550) : Sign(Ico.right, size: 16, color: context.look.quiet)])),
  );
}

class MonthSteps extends StatelessWidget {
  const MonthSteps(this.app, {super.key, this.days = false});
  final App app;

  /// The picker under the name offers days too.
  final bool days;
  @override
  Widget build(BuildContext context) {
    final b = app.book, m = app.month;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Key2(Ico.left, 'Previous month', b.all.isEmpty || m.compareTo(b.all.last.day.substring(0, 7)) <= 0 ? null : () => app.step(-1)),
        const SizedBox(width: 8),
        Press(
          onTap: () => openMonthPicker(context, days: days),
          label: '${monthYear(m)}, choose another',
          child: Container(
            constraints: const BoxConstraints(minWidth: 166, minHeight: 44),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [Txt(monthYear(m), weight: 550), const SizedBox(width: 6), RotatedBox(quarterTurns: 1, child: Sign(Ico.right, size: 16, color: context.look.quiet))]),
          ),
        ),
        const SizedBox(width: 8),
        Key2(Ico.right, 'Next month', m == b.thisMonth ? null : () => app.step(1)),
      ],
    );
  }
}

/// At most three lines, the most pressing first.
class _NeedsYou extends StatelessWidget {
  const _NeedsYou();
  @override
  Widget build(BuildContext context) {
    final app = context.app, lines = [...moneyNeeds(context), if (nextExtra(app.book, app.device.captures) case final x?) Line(lead: Badge(x.icon, context.look.primary), title: x.title, detail: x.short, onTap: () => openExtra(context, x))];
    return lines.isEmpty ? const SizedBox() : Panel(child: Column(children: lines.take(3).toList()));
  }
}

/// What waits for you in Money, the most pressing first. Today shows it too.
List<Widget> moneyNeeds(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, lines = <Widget>[], error = str(b.s, 'syncError').isNotEmpty;
  if (app.device.captures && !b.isNew) {
    if (!b.reads) lines.add(Line(lead: Badge(Ico.msg, l.warn), title: 'Turn on bank SMS', detail: 'So that payments add themselves', onTap: () => app.go(Tab.setup)));
    if (error) lines.add(Line(lead: Badge(Ico.alert, l.warn), title: 'Check your data file', detail: str(b.s, 'syncError'), onTap: () => app.go(Tab.setup)));
    if ((map(b.s, 'hidden') ?? const {}).isNotEmpty) lines.add(Line(lead: Badge(Ico.alert, l.warn), title: 'Android is hiding some alerts', detail: 'See how to fix it', onTap: () => openHidden(context)));
  } else if (error) {
    lines.add(Line(lead: Badge(Ico.alert, l.warn), title: 'Check your data file', detail: str(b.s, 'syncError'), onTap: () => app.go(Tab.setup)));
  }
  if (b.ahead.short.firstOrNull case final x?) lines.add(shortLine(context, x));
  if (app.device.captures) lines.addAll([for (final x in newSenders(b).take(1)) senderLine(context, x)]);
  if (!b.isNew && b.inHand <= 0) lines.add(Line(lead: Badge(Ico.wallet, l.good), title: 'Add your take-home pay', detail: 'To see what is safe to spend', onTap: () => app.goPlan(Plan.payday)));
  if (app.device.linksFile && !error && b.all.isNotEmpty && notInCloud(b)) lines.add(Line(lead: Badge(Ico.swap, l.primary), title: 'Back up to Google Drive', detail: 'It is only on this device so far', onTap: () => openDrive(context)));
  if (gapLine(context) case final x?) lines.add(x);
  final bills = [for (final x in b.upcoming) if (whole(x, 'in') <= 10 && x['src'] != 'seen') x];
  if (bills.isNotEmpty) {
    final x = bills.first;
    lines.add(Line(lead: Badge(Ico.bell, l.primary), title: str(x, 'name'), detail: '${whenDue(whole(x, 'in'))}${bills.length > 1 ? ', and ${bills.length - 1} more' : ''}', value: r0(whole(x, 'paise')), onTap: () => bills.length > 1 ? openBills(context) : openBill(context, x)));
  }
  if (b.payday.fresh && b.inHand > 0) {
    final s = b.steps(b.payday.month);
    if (s.done.length < s.list.length) lines.add(Line(lead: Mini(s.done.length / s.list.length, color: l.good), title: 'Your salary is in', detail: '${s.done.length} of ${s.list.length} payday steps done', onTap: () => app.goPlan(Plan.payday)));
  }
  if (dayIn(b.today) >= 7) {
    for (final x in b.shares.where((x) => !x.arrived)) {
      lines.add(Line(lead: Badge(Ico.heart, l.hue('pink')), title: '${x.who}’s share', detail: '${r0(x.want - x.got)} has not arrived', onTap: () => app.goPlan(Plan.shared)));
    }
  }
  if (b.ownPairs.isNotEmpty) {
    final p = b.ownPairs.first, more = b.ownPairs.length - 1;
    lines.add(Line(lead: Badge(Ico.swap, l.primary), title: 'Between your own accounts?', detail: 'From ${p.out.account} to ${p.into.account}${more > 0 ? ', and $more more' : ''}', value: r0(p.out.paise), onTap: () => app.go(Tab.review)));
  }
  final n = b.toReview.length;
  if (n > 0) lines.add(Line(lead: Badge(Ico.tag, l.violet), title: '${many(n, 'payment')} to sort', detail: 'A tap each', onTap: () => app.go(Tab.review)));
  return lines;
}

/// One picture of the month, with a switch between four.
class _Look extends StatefulWidget {
  const _Look(this.month);
  final String month;
  @override
  State<_Look> createState() => _LookState();
}

class _LookState extends State<_Look> {
  static int at = 0;
  int from = 0;
  @override
  Widget build(BuildContext context) {
    final l = context.look, still = context.still;
    return Panel(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: SizedBox(
              height: 44,
              child: Stack(
                children: [
                  AnimatedAlign(alignment: Alignment(-1 + at * 2 / 3, 0), duration: Duration(milliseconds: still ? 0 : 320), curve: soft, child: FractionallySizedBox(widthFactor: .25, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(13))))),
                  Row(
                    children: [
                      for (final (i, t) in const ['Trend', 'Days', 'Accounts', 'Months'].indexed)
                        Expanded(
                          child: Press(
                            onTap: () => setState(() {
                              from = at;
                              at = i;
                            }),
                            firm: false,
                            selected: i == at,
                            scale: 1,
                            child: Center(child: Txt(t, size: 14.5, weight: 500, color: i == at ? l.text : l.quiet)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: Duration(milliseconds: still ? 0 : 280),
            curve: soft,
            alignment: Alignment.topCenter,
            child: Enter(
              key: ValueKey('$at${widget.month}'),
              dx: (at - from).sign * 18,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: switch (at) {
                  0 => _Trend(widget.month),
                  1 => DayGrid(widget.month),
                  2 => FlowBars(widget.month),
                  _ => MonthBars(Book.byMonth(context.app.book.all), widget.month, context.act.showMonth),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Moves its child in once, when it first shows.
class Enter extends StatelessWidget {
  const Enter({super.key, this.dx = 0, this.dy = 0, this.wait = 0, required this.child});
  final double dx, dy;
  final int wait;
  final Widget child;
  @override
  Widget build(BuildContext context) => context.still || dx == 0 && dy == 0
      ? child
      : TweenAnimationBuilder(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: Duration(milliseconds: 360 + wait),
          curve: Interval(wait / (360 + wait), 1, curve: soft),
          builder: (_, t, c) => Opacity(opacity: .2 + .8 * t.clamp(0, 1), child: Transform.translate(offset: Offset(dx * (1 - t), dy * (1 - t)), child: c)),
          child: child,
        );
}

/// Spending day by day, with the usual month as a dotted line.
class _Trend extends StatelessWidget {
  const _Trend(this.month);
  final String month;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, by = Book.byDay(b.all), dim = daysIn(month), days = month == b.thisMonth ? dayIn(b.today) : dim, us = b.usualMonths.where((m) => m != month).toList();
    List<double> run(String m, int n) {
      var c = 0.0;
      return [for (var i = 1; i <= n; i++) c += by['$m-${two(i)}'] ?? 0];
    }

    final runs = [for (final m in us) run(m, daysIn(m))], usual = us.isEmpty ? <double>[] : [for (var i = 0; i < dim; i++) runs.fold(0.0, (t, r) => t + (i < r.length ? r[i] : r.last)) / us.length];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Curve2(solid: run(month, days), dashed: usual, count: dim, label: 'Spending through the month, against your usual month'),
        const SizedBox(height: 7),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Txt.quiet('1 ${mon3(month)}', size: 13), Txt.quiet('$dim ${mon3(month)}', size: 13)]),
        const SizedBox(height: 10),
        Wrap(spacing: 16, runSpacing: 6, children: [Legend('This month', l.primary, ''), if (usual.isNotEmpty) Legend('Usual month', l.quiet, r0(usual.last))]),
      ],
    );
  }
}

/// The days of a month, darker where more was spent. A tap opens the day, or gives it to [pick].
class DayGrid extends StatelessWidget {
  const DayGrid(this.month, {super.key, this.pick});
  final String month;
  final ValueChanged<String>? pick;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, by = Book.byDay(b.spendingIn(month)), most = by.values.fold(1, max);
    return LayoutBuilder(
      builder: (_, c) {
        final w = ((c.maxWidth - 30) / 7).floorToDouble();
        return Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S']) SizedBox(width: w, child: Txt.quiet(d, size: 13, align: TextAlign.center)),
            for (var i = 0; i < weekday('$month-01'); i++) SizedBox(width: w),
            for (var i = 1; i <= daysIn(month); i++)
              () {
                final d = '$month-${two(i)}', v = max(0, by[d] ?? 0), later = d.compareTo(b.today) > 0;
                return Press(
                  onTap: later ? null : () => pick != null ? pick!(d) : openDay(context, d),
                  scale: .92,
                  radius: 12,
                  label: '${dayMonth(d)}${v > 0 ? ' ${r0(v)}' : ''}',
                  child: Opacity(
                    opacity: later ? .3 : 1,
                    child: Container(
                      width: w,
                      height: 46,
                      decoration: BoxDecoration(color: v > 0 ? l.primary.withValues(alpha: .1 + .42 * sqrt(v / most)) : l.lift.withValues(alpha: .5), borderRadius: BorderRadius.circular(12), border: d == b.today ? Border.all(color: l.primary, width: 1.5) : null),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Txt('$i', size: 14, height: 1.2), if (v > 0) Txt(k(v), size: 11, height: 1.2)]),
                    ),
                  ),
                );
              }(),
          ],
        );
      },
    );
  }
}

/// What came in and went out of each account.
class FlowBars extends StatelessWidget {
  const FlowBars(this.month, {super.key});
  final String month;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, es = b.inMonth(month).toList(), t = Book.flow(es);
    final rows = sorted([for (final a in {for (final e in es) if (e.account.isNotEmpty) e.account}) (a, Book.flow(es.where((e) => e.account == a)))], (x, y) {
      final c = (isCard(x.$1) ? 1 : 0) - (isCard(y.$1) ? 1 : 0);
      return c != 0 ? c : y.$2.out.compareTo(x.$2.out);
    });
    if (rows.isEmpty) return const Nothing(Ico.wallet, 'Nothing yet', '');
    final most = rows.fold(1, (m, x) => [m, x.$2.into, x.$2.out].reduce(max));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wells(top: 0, [('In', r0(t.into), l.good), ('Out', r0(t.out), null)]),
        const Note('Your own transfers and card bill payments are left out.'),
        const SizedBox(height: 4),
        for (final (a, f) in rows)
          BarLine(
            a,
            '',
            [(f.into / most, l.good), (f.out / most, l.primary)],
            lead: BankMark(a, size: 26),
            onTap: () => openAccount(context, a),
            rich: Row(mainAxisSize: MainAxisSize.min, children: [Txt('${r0(f.into)} in', size: 14, color: l.good), Txt.quiet(' · ${r0(f.out)} out')]),
          ),
      ],
    );
  }
}

/// The last 12 months side by side, with the usual, lowest and highest.
class MonthBars extends StatelessWidget {
  const MonthBars(this.by, this.on, this.tap, {super.key});
  final Map<String, int> by;
  final String on;
  final ValueChanged<String> tap;
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, ms = [for (var i = 11; i >= 0; i--) addMonth(b.thisMonth, -i)], most = ms.fold(1, (m, x) => max(m, by[x] ?? 0)), us = b.usualMonths;
    final low = sorted([for (final m in us) (m, by[m] ?? 0)], (x, y) => x.$2.compareTo(y.$2));
    return Column(
      children: [
        Bars([for (final m in ms) (top: (by[m] ?? 0) > 0 ? k(by[m]!) : '', bottom: mon1(m), label: '${monthYear(m)} ${r0(by[m] ?? 0)}', share: (by[m] ?? 0) / most, on: m == on, onTap: () => tap(m))]),
        if (us.length > 1) Wells([('Average', r0(low.fold(0, (t, x) => t + x.$2) / low.length), null), ('Lowest, ${mon3(low.first.$1)}', r0(low.first.$2), null), ('Highest, ${mon3(low.last.$1)}', r0(low.last.$2), null)]),
      ],
    );
  }
}

class _Latest extends StatelessWidget {
  const _Latest(this.month);
  final String month;
  @override
  Widget build(BuildContext context) {
    final app = context.app, es = app.book.inMonth(month).where((e) => e.group != Group.transfer).take(4).toList();
    return Panel(
      title: 'Latest',
      right: Link('See all', () => app.openList(Filter(month: month))),
      child: es.isEmpty ? Nothing(Ico.wallet, 'No payments yet', app.device.captures ? 'The next payment alert shows here.' : 'Add one with the plus button.') : Column(children: [for (final e in es) PaymentLine(e)]),
    );
  }
}

class _Bills extends StatelessWidget {
  const _Bills();
  @override
  Widget build(BuildContext context) {
    final l = context.app.book.upcoming, t = l.fold(0, (t, b) => t + whole(b, 'paise'));
    return Panel(
      title: 'Coming up',
      right: Link('Add a bill', () => openBill(context, null)),
      child: l.isEmpty
          ? const Nothing(Ico.bell, 'No bills found yet', 'Bills from bank alerts and regular payments show here.')
          : Column(children: [for (final b in l.take(5)) BillLine(b), Center(child: Link('${l.length > 5 ? 'See all ${l.length}' : 'Total in 35 days'} · ${r0(t)}', () => openBills(context)))]),
    );
  }
}

/// How a payment was made.
enum Means {
  bank('All bank accounts', 'Bank accounts'),
  card('All credit cards', 'Credit cards'),
  cash('Cash', 'Cash'),
  none('Account not known', 'Account not known');

  const Means(this.choice, this.title);
  final String choice, title;
  static Means of(Entry e) => e.account.isEmpty ? none : isCard(e.account) ? card : e.account == 'Cash' ? cash : bank;
}

/// Spending by how it was paid. Card bill payments are never in it, because the purchases already are.
class _PaidWith extends StatelessWidget {
  const _PaidWith(this.spent, this.month);
  final List<Entry> spent;
  final String month;
  @override
  Widget build(BuildContext context) {
    final l = context.look, v = {for (final x in Means.values) x: total(spent.where((e) => Means.of(e) == x))}, most = v.values.fold(1, max), all = total(spent);
    return Panel(
      title: 'Bank and cards',
      right: Txt.quiet('${r0(all)} total'),
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final x in v.entries)
            if (x.key == Means.bank || x.key == Means.card || x.value != 0)
              BarLine(x.key.title, '${r0(x.value)}${all > 0 ? ' · ${(x.value / all * 100).round()}%' : ''}', [(x.value / most, switch (x.key) { Means.bank => l.primary, Means.card => l.violet, Means.cash => l.good, _ => l.warn })], onTap: () => context.act.openList(Filter(show: Group.spending.name, account: '*${x.key.name}', month: month))),
          const Txt.quiet('Card bill payments are left out, because the purchases are already counted.'),
        ],
      ),
    );
  }
}

class Tile extends StatelessWidget {
  const Tile(this.name, this.value, this.detail, this.onTap, {super.key, this.color});
  final String name, value, detail;
  final VoidCallback onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    radius: 20,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: context.look.panel, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt.quiet(name, weight: 500), FittedBox(fit: BoxFit.scaleDown, child: Txt(value, size: 21, weight: 600, height: 1.35, spacing: -.02, color: color)), Txt.quiet(detail, size: 13.5, lines: 1)]),
    ),
  );
}

class Tiles extends StatelessWidget {
  const Tiles(this.tiles, {super.key});
  final List<Widget> tiles;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(children: [for (var i = 0; i < tiles.length; i += 2) Padding(padding: EdgeInsets.only(top: i > 0 ? 12 : 0), child: Row(children: [Expanded(child: tiles[i]), const SizedBox(width: 12), Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox())]))]),
  );
}

class _Tiles extends StatelessWidget {
  const _Tiles(this.month);
  final String month;
  @override
  Widget build(BuildContext context) {
    final app = context.app, es = app.book.inMonth(month).where((e) => e.isOk).toList();
    int of(Group g, {bool? out}) => total(es.where((e) => e.group == g && (out == null || e.out == out)));
    void open(Group g) => app.openList(Filter(show: g.name, month: month));
    return Tiles([
      Tile('Invested', r0(of(Group.investing, out: true)), 'this month', () => open(Group.investing)),
      Tile('One-offs', r0(of(Group.oneOff)), 'not in the total', () => open(Group.oneOff)),
      Tile('Family', r0(of(Group.family, out: true)), 'sent', () => open(Group.family)),
      Tile('Money in', r0(-of(Group.moneyIn)), 'this month', () => open(Group.moneyIn)),
    ]);
  }
}

void openHomeEditor(BuildContext context) => openSheet(context, (c) {
  final app = c.app, l = _layout(app.book);
  void save(List<String> order, List<String> on) => app.device.pref('homeView', {'order': order, 'on': on});
  void shift(int i, int by) => save([...l.order]..removeAt(i)..insert(i + by, l.order[i]), l.on);
  return [
    const SheetTop('Edit Home'),
    const Padding(padding: EdgeInsets.only(top: 8), child: Txt.quiet('Switch on only what you want to see every day. Search finds the rest.')),
    Panel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Facts([
          for (final (i, id) in l.order.indexed)
            Row(
              children: [
                Expanded(
                  child: Press(
                    onTap: () => save(l.order, l.on.contains(id) ? ([...l.on]..remove(id)) : [...l.on, id]),
                    toggled: l.on.contains(id),
                    label: _sections[id],
                    firm: false,
                    scale: 1,
                    child: SizedBox(height: 56, child: Row(children: [Toggle(l.on.contains(id)), const SizedBox(width: 12), Expanded(child: Txt(_sections[id]!, lines: 1, color: l.on.contains(id) ? null : c.look.quiet))])),
                  ),
                ),
                Key2(Ico.aup, 'Move ${_sections[id]} up', i == 0 ? null : () => shift(i, -1)),
                Key2(Ico.adown, 'Move ${_sections[id]} down', i == l.order.length - 1 ? null : () => shift(i, 1)),
              ],
            ),
        ]),
      ),
    ),
    const SizedBox(height: 14),
    Btn('Back to the simple Home', () => save(_sections.keys.toList(), _start), wide: true),
  ];
});
