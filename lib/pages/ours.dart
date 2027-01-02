import 'dart:math';

import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/home_sums.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../sheets/ours.dart';
import '../words.dart';
import 'renewals.dart' show PageTop;
import 'tax.dart' show ShareBar;

// The pages of a home that two people share. The sums are in core/home_sums.dart.

Color mineOf(Look l) => l.primary;
Color theirsOf(Look l) => l.violet;

/// "You" or the name of the other one.
String whoOf(OurHome h, String who) => who == h.me ? 'You' : h.theirName;
Widget faceOf(BuildContext c, OurHome h, String who) => Badge(null, who == h.me ? mineOf(c.look) : theirsOf(c.look), letter: whoOf(h, who).characters.first.toUpperCase());

/// "Meera owes you ₹900"
String owedText(OurHome h, [int? paise]) => switch (paise ?? h.owed) {
  final n when n.abs() < 50 => 'Nothing is open between you',
  final n when n > 0 => '${h.theirName} owes you ${r0(n)}',
  final n => 'You owe ${h.theirName} ${r0(-n)}',
};

/// The state beside the home: an error, and where the file is.
Json ourState(Book b) => map(b.s, 'ours') ?? const {};
String _day(Book b, String d) => d == b.today ? 'today' : d == addDays(b.today, -1) ? 'yesterday' : dayMonth(d);

Widget _pay(BuildContext c, OurHome h, HomePay p) {
  final l = c.look, b = c.app.book;
  final (icon, color) = (l.iconOf(p.category), l.of(p.category));
  return Line(
    lead: Badge(icon, color),
    title: p.payee.isEmpty ? categoryName(p.category) : p.payee,
    detail: '${whoOf(h, p.by)}, ${_day(b, p.day)}${p.whose == 'both' ? '' : p.whose == h.me ? ' · only for you' : ' · only for ${h.theirName}'}',
    value: r0(p.paise),
    onTap: () => openHomePay(c, p),
  );
}

List<Widget> oursPage(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, h = b.ours, x = ourState(b);
  if (h == null) {
    final past = map(x, 'past'), months = map(past, 'months') ?? const <String, dynamic>{}, leaving = yes(x, 'leaving');
    return [
      const PageTop('A home for two', 'Share the home costs, and nothing else'),
      if (leaving) const HomeLast(),
      if (!leaving)
        Panel(
          child: Nothing(Ico.key, 'You each keep your own Sorted', app.device.sharesHome ? 'Only home costs meet in one locked file: rent, groceries, bills. Sorted shows who paid what, and what is left between you.' : 'This works on a phone or a computer, not in the browser.'),
        ),
      if (!leaving && app.device.sharesHome) Two(Btn('I have a code', () => openJoin(context), wide: true), Btn('Start a home', () => openStartHome(context), primary: true, wide: true)),
      if (months.isNotEmpty)
        Panel(
          title: 'Earlier, with ${str(past, 'other')}',
          pad: true,
          child: Facts([for (final m in months.keys.toList().reversed) Fact(monthYear(m), r0((months[m] as List).fold<num>(0, (t, v) => t + (v as num))), detail: 'You paid ${r0((months[m] as List)[0] as num)}')]),
        ),
    ];
  }
  final m = h.thisMonth, mine = h.paidBy(m, h.me), theirs = h.paidBy(m, h.other), latest = h.between.where((x) => x.month == m && !x.typed).firstOrNull, recent = h.all.take(4).toList();
  String what(String who) {
    final by = <String, int>{};
    for (final p in h.inMonth(m)) {
      if (p.by == who && p.whose == 'both') by[p.category] = (by[p.category] ?? 0) + p.paise;
    }
    final l = [for (final e in sorted(by.entries, (a, b) => b.value - a.value).take(3)) shortName(e.key)];
    return l.isEmpty ? 'Nothing yet' : l.join(', ');
  }

  return [
    PageTop(h.name, '${h.joined ? 'You and ${h.theirName}' : 'Waiting for ${h.theirName}'}, ${monthName(m)}'),
    HomeTrouble(h),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Txt.quiet('Spent together so far', size: 15, weight: 500),
          Align(alignment: Alignment.centerLeft, child: Big(h.together(m), count: true)),
          Txt.quiet(h.limit > 0 ? 'of ${r0(h.limit)} for the month' : 'No limit for the month yet'),
          const SizedBox(height: 14),
          if (mine + theirs > 0) ShareBar([(mineOf(l), mine / 100), (theirsOf(l), theirs / 100)]),
          const SizedBox(height: 4),
          for (final (who, v) in [(h.me, mine), (h.other, theirs)])
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  faceOf(context, h, who),
                  const SizedBox(width: 13),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(who == h.me ? 'You paid' : '${h.theirName} paid', weight: 550, height: 1.35), Txt.quiet(what(who), lines: 1)])),
                  const SizedBox(width: 12),
                  Txt(r0(v), weight: 550),
                ],
              ),
            ),
        ],
      ),
    ),
    Panel(
      child: InkWell(
        onTap: () => openSettle(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Txt(owedText(h), size: 18, weight: 600, height: 1.35), Txt.quiet(latest == null ? 'How it is worked out' : 'After ${r0(latest.paise)} ${latest.from == h.me ? 'from you ' : ''}on ${dayMonth(latest.day)}')],
                ),
              ),
              Sign(Ico.right, size: 16, color: l.quiet),
            ],
          ),
        ),
      ),
    ),
    if (recent.isNotEmpty) ...[const Label('Latest'), Panel(top: 0, child: Column(children: [for (final p in recent) _pay(context, h, p)]))],
    Two(Btn('Budget and bills', () => app.goPlan(Plan.homeBudget), wide: true), Btn('What is shared', () => app.goPlan(Plan.homeShared), wide: true)),
    if (h.all.length > 4) Link('All payments of ${monthName(m)}', () => openHomePays(context, m), middle: true),
  ];
}

/// What stands in the way of the home, with the way on.
class HomeTrouble extends StatelessWidget {
  const HomeTrouble(this.h, {super.key});
  final OurHome h;
  @override
  Widget build(BuildContext context) {
    final l = context.look, b = context.app.book, x = ourState(b), d = context.act.device, hand = str(x, 'to').isEmpty, error = str(x, 'error'), at = whole(x, 'at');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (h.otherLeft) Panel(child: Line(lead: Badge(Ico.x, l.warn), title: '${h.theirName} has left the home', detail: 'Their payments went with them. You can leave too.', wrap: true, onTap: () => openLeave(context))),
        if (!h.joined && !h.otherLeft) Panel(child: Line(lead: Badge(Ico.lock, l.primary), title: 'Bring ${h.theirName} in', detail: 'With the code, and the file', onTap: () => openCode(context))),
        if (error.isNotEmpty)
          Panel(
            child: Line(
              lead: Badge(Ico.alert, l.warn),
              title: yes(x, 'locked') ? 'There is a new code' : 'Not up to date',
              detail: yes(x, 'locked') ? 'Ask ${h.theirName} for it, and type it here' : error,
              wrap: true,
              onTap: yes(x, 'locked') ? () => openUnlock(context) : d.syncHome,
            ),
          ),
        if (hand && h.joined)
          Panel(
            pad: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt.quiet('You send the file to each other. ${at > 0 ? 'The last one from ${h.theirName} came in on ${dayMonth(dayAt(at))}.' : 'None from ${h.theirName} has come in yet.'}'),
                Two(top: 12, Btn('Add a file I got', () => openTaken(context), wide: true), Btn('Send mine', d.homeSend, wide: true)),
              ],
            ),
          ),
      ],
    );
  }
}

/// The home in short, for the overview of Money.
class OurPanel extends StatelessWidget {
  const OurPanel(this.h, {super.key});
  final OurHome h;
  @override
  Widget build(BuildContext context) {
    final l = context.look, m = h.thisMonth, a = h.paidBy(m, h.me), b = h.paidBy(m, h.other), most = [h.limit, a + b, 1].reduce(max);
    return Panel(
      child: InkWell(
        onTap: () => context.act.goPlan(Plan.ours),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [Expanded(child: Txt(h.name, weight: 550)), Txt(r0(a + b), weight: 550)]),
              Row(children: [Expanded(child: Txt.quiet(owedText(h), lines: 1)), if (h.limit > 0) Txt.quiet('of ${r0(h.limit)}')]),
              const SizedBox(height: 10),
              _TwoBar([(a / most, mineOf(l)), (b / most, theirsOf(l))]),
            ],
          ),
        ),
      ),
    );
  }
}

/// How much of a limit each of the two used.
class _TwoBar extends StatelessWidget {
  const _TwoBar(this.parts);
  final List<(double, Color)> parts;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      height: 8,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: context.look.lift, borderRadius: BorderRadius.circular(4)),
      child: LayoutBuilder(
        builder: (_, c) => Row(children: [for (final (i, (v, color)) in parts.where((p) => p.$1 > .001).indexed) ...[if (i > 0) const SizedBox(width: 2), Container(width: max(2, c.maxWidth * v.clamp(0, 1) - 2), color: color)]]),
      ),
    ),
  );
}

// ---- The budget ----

List<Widget> homeBudgetPage(BuildContext context) {
  final b = context.app.book, l = context.look, h = b.ours;
  if (h == null) return oursPage(context);
  final m = h.thisMonth, all = h.together(m), left = h.limit - all, days = daysIn(m) - dayIn(b.today) + 1, rows = h.budget(m), open = h.bills(m).where((x) => x.paid == null).length;
  return [
    PageTop(h.limit <= 0 ? 'The home budget' : left < 0 ? '${r0(-left)} over' : '${r0(left)} left', h.limit <= 0 ? 'Set what the home may cost in a month' : 'For ${many(days, 'day')}, out of ${r0(h.limit)}'),
    Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Wrap(spacing: 20, children: [Legend('You', mineOf(l), r0(h.paidBy(m, h.me))), Legend(h.theirName, theirsOf(l), r0(h.paidBy(m, h.other)))])),
    Panel(
      child: Column(
        children: [
          for (final r in rows)
            InkWell(
              onTap: () => openHomeLimit(context, r.category),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Badge(l.iconOf(r.category), l.of(r.category)),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [Expanded(child: Txt(categoryName(r.category), weight: 500, lines: 1)), const SizedBox(width: 10), Txt(r0(r.mine + r.theirs), size: 15, weight: 550, color: r.limit > 0 && r.mine + r.theirs > r.limit ? l.warn : null)]),
                          const SizedBox(height: 5),
                          _TwoBar([(r.mine / max(1, max(r.limit, r.mine + r.theirs)), mineOf(l)), (r.theirs / max(1, max(r.limit, r.mine + r.theirs)), theirsOf(l))]),
                          const SizedBox(height: 4),
                          Txt.quiet(r.limit <= 0 ? 'No limit' : r.mine + r.theirs == r.limit ? 'all of ${r0(r.limit)}' : 'of ${r0(r.limit)}'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Line(lead: Badge(Ico.plus, l.primary), title: 'Add a limit', detail: 'For one kind of cost', onTap: () => openHomeLimit(context, '')),
        ],
      ),
    ),
    Panel(child: Line(lead: Badge(Ico.bell, l.hue('amber')), title: 'Home bills', detail: open > 0 ? '${many(open, 'bill')} still to come' : 'Who pays, and when', onTap: () => context.act.goPlan(Plan.homeBills))),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [const Txt('Your own budget counts only your part'), const SizedBox(height: 4), Txt.quiet('${r0(h.part(m, h.me))} so far. What you paid for both is not taken from what is safe to spend, once ${h.theirName}’s share is in.')],
      ),
    ),
    const Padding(padding: EdgeInsets.fromLTRB(6, 14, 6, 0), child: Txt.quiet('Either of you can change a limit. The other one sees who did.')),
  ];
}

// ---- Bills ----

List<Widget> homeBillsPage(BuildContext context) {
  final b = context.app.book, l = context.look, h = b.ours;
  if (h == null) return oursPage(context);
  final m = h.thisMonth, all = h.bills(m), open = [for (final x in all) if (x.paid == null) x], paid = [for (final x in all) if (x.paid != null) x];
  Widget line(HomeBill x) {
    final p = x.paid, late = p == null && x.due.compareTo(b.today) < 0, cat = str(x.x, 'cat');
    return Line(
      lead: Badge(cat.isEmpty ? Ico.bell : l.iconOf(cat), late ? l.warn : cat.isEmpty ? l.hue('amber') : l.of(cat)),
      title: x.name,
      detail: p != null ? '${whoOf(h, p.by)}, ${dayMonth(p.day)}' : '${x.who.isEmpty ? 'Nobody yet' : whoOf(h, x.who)}, ${dayMonth(x.due)}${late ? ' · late' : ''}',
      detailColor: late ? l.warn : null,
      value: p == null && x.who.isEmpty ? 'Take it' : r0(p?.paise ?? x.paise),
      valueColor: p == null && x.who.isEmpty ? l.link : null,
      onTap: () => openHomeBill(context, x),
    );
  }

  return [
    const PageTop('Home bills', 'Who pays, and when'),
    if (all.isEmpty) const Panel(child: Nothing(Ico.bell, 'No home bills yet', 'Add the rent, the power bill or the gas, and say who pays. Sorted marks it as paid when the payment comes in.')),
    if (open.isNotEmpty) ...[const Label('Still to come'), Panel(top: 0, child: Column(children: [for (final x in open) line(x)]))],
    if (paid.isNotEmpty) ...[Label('Paid in ${monthName(m)}'), Panel(top: 0, child: Column(children: [for (final x in paid) line(x)]))],
    const Panel(
      pad: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt('Only the one who pays is reminded'), SizedBox(height: 4), Txt.quiet('If a bill is still open a day before it is due, both of you are.')]),
    ),
    const SizedBox(height: 16),
    Btn('Add a home bill', () => openHomeBill(context), primary: true, wide: true),
  ];
}

// ---- What is shared ----

List<Widget> homeSharedPage(BuildContext context) {
  final app = context.app, b = app.book, l = context.look, h = b.ours;
  if (h == null) return oursPage(context);
  // Those that are on, the usual ones, then what you used most.
  final list = {...homeStart, 'Eating out and delivery', ...h.cats}, more = [for (final c in b.spendingCategories) if (!list.contains(c)) c], x = ourState(b);
  Future<void> set(String c, bool on) => app.device.pref(homeCatsPref, [for (final k in h.cats) if (k != c) k, if (on) c]);
  return [
    const PageTop('What is shared', 'Everything else stays on your phone'),
    Panel(
      title: 'These go to our home',
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final c in list) SwitchFact(categoryName(c), h.cats.contains(c) ? '' : 'Only when you say so', h.cats.contains(c), (on) => set(c, on)),
          Link('Another category', () => openHomeCategories(context, more, (c) => set(c, true))),
        ],
      ),
    ),
    const Panel(
      pad: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt('Never shared'), SizedBox(height: 4), Txt.quiet('Balances, salary, loans, investments, documents, and payments in any other category.')]),
    ),
    Panel(child: Line(lead: Badge(Ico.phone, l.primary), title: 'See what ${h.theirName} sees', detail: 'Your side, as on the other phone', onTap: () => openSees(context))),
    Panel(
      child: Column(
        children: [
          Line(lead: Badge(Ico.lock, l.hue('blue')), title: 'The code and the file', detail: str(x, 'to').isEmpty ? 'You send it to each other' : 'In ${str(x, 'where')}${whole(x, 'at') > 0 ? ', saved ${_day(b, dayAt(whole(x, 'at')))}' : ''}', onTap: () => openCode(context)),
          Line(lead: Badge(Ico.split, l.violet), title: 'Leave the home', detail: 'Takes your payments out again', onTap: () => openLeave(context)),
        ],
      ),
    ),
  ];
}
