import 'dart:typed_data';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/home_file.dart' show codeOf, inGroups, isCode, isHomeFile, otherOf;
import '../core/home_sums.dart';
import '../core/json.dart';
import '../core/ledger.dart' show newId;
import '../core/locked.dart' show NotABackup, WrongPassword;
import '../device/device.dart';
import '../device/local_device.dart' show SaveProblem;
import '../icons.dart';
import '../look.dart';
import '../pages/ours.dart';
import '../parts.dart';
import '../say.dart';
import '../words.dart';
import 'payment.dart' show CategoryPicker, DayField, dayName;
import 'sheet.dart';

// The sheets of a home that two people share.

Widget _problem(BuildContext c, String s) => s.trim().isEmpty ? const SizedBox() : Padding(padding: const EdgeInsets.only(top: 12), child: Txt(s, size: 15, color: c.look.warn));

/// A few lines under one another, as in a sum.
Widget _sum(List<(String, String)> l) => Column(children: [for (final (a, b) in l) Padding(padding: const EdgeInsets.only(top: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Txt.quiet(a, size: 15)), const SizedBox(width: 12), Txt(b, size: 15, weight: 500)]))]);

// ---- Payments of the home ----

/// A payment that the other one made. Only they can change it. Your own opens as any other.
void openHomePay(BuildContext context, HomePay p) {
  final h = context.act.book.ours;
  if (h == null) return;
  if (p.by == h.me && context.act.book.all.any((e) => e.id == p.id)) return context.act.showEntry(p.id);
  final t = h.theirName, mine = p.by == h.me, part = h.partOf(p, h.me);
  openSheet(context, (c) => [
    SheetTop(rs(p.paise), above: '${p.payee.isEmpty ? categoryName(p.category) : p.payee}, ${dayMonth(p.day)}', lead: faceOf(c, h, p.by)),
    Panel(pad: true, child: Facts([Fact('Category', categoryName(p.category)), Fact('Paid by', whoOf(h, p.by)), Fact('Who it is for', p.whose == 'both' ? 'Both' : p.whose == h.me ? 'Only me' : 'Only $t'), Fact('Your part', r0(part))])),
    if (!mine) Note('This came from ${t.isEmpty ? 'the other phone' : '$t’s phone'}, and only $t can change it. Your part of it counts in your own spending.', inset: 4),
  ]);
}

/// The payments of one month, with the months before.
void openHomePays(BuildContext context, String month) {
  var m = month;
  openSheet(context, (_) => [
    StatefulBuilder(
      builder: (c, set) {
        final h = c.app.book.ours;
        if (h == null) return const SheetTop('No home');
        final l = h.inMonth(m);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTop('${r0(h.together(m))} together', above: monthYear(m), extra: [
              Key2(Ico.left, 'Month before', m.compareTo(h.since) <= 0 ? null : () => set(() => m = addMonth(m, -1))),
              Key2(Ico.right, 'Month after', m.compareTo(h.thisMonth) >= 0 ? null : () => set(() => m = addMonth(m, 1))),
            ]),
            Wells([('You paid', r0(h.paidBy(m, h.me)), null), ('${h.theirName} paid', r0(h.paidBy(m, h.other)), null), ('Your part', r0(h.part(m, h.me)), null)]),
            Panel(
              child: l.isEmpty
                  ? const Nothing(Ico.cart, 'Nothing shared', 'No home costs in this month.')
                  : Column(children: [for (final p in l) Line(lead: faceOf(c, h, p.by), title: p.payee.isEmpty ? categoryName(p.category) : p.payee, detail: '${dayMonth(p.day)} · ${shortName(p.category)}', value: r0(p.paise), onTap: () => openHomePay(c, p))]),
            ),
          ],
        );
      },
    ),
  ]);
}

/// The home's switch on a payment, and what the other one will see of it.
class HomeChoice extends StatelessWidget {
  const HomeChoice({super.key, required this.h, required this.payee, required this.day, required this.paise, required this.category, required this.on, required this.whose, required this.set});
  final OurHome h;
  final String payee, day, category, whose;
  final int paise;
  final bool on;

  /// "both", "me" or "other", and whether it goes to the home.
  final void Function(bool on, String whose) set;
  @override
  Widget build(BuildContext context) {
    final t = h.theirName, auto = h.cats.contains(category);
    return Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchFact('For our home', on ? auto ? '${categoryName(category)} goes there by itself' : 'Because you say so' : auto ? '$t sees nothing of it, not even that it is there' : 'Stays on your phone', on, (v) => set(v, whose)),
          if (on) ...[
            const SizedBox(height: 6),
            const Txt.quiet('Who it is for'),
            Pills(top: 8, [for (final (k, n) in [('both', 'Both'), ('me', 'Only me'), ('other', 'Only $t')]) Pill(n, () => set(true, k), on: whose == k)]),
            const SizedBox(height: 14),
            Txt.quiet('$t will see'),
            const SizedBox(height: 4),
            Row(children: [Expanded(child: Txt('${payee.isEmpty ? '' : '$payee, '}${shortName(category).toLowerCase()}')), const SizedBox(width: 12), Txt(rs(paise), weight: 550)]),
            Txt.quiet('${dayMonth(day)}, paid by you. Not the bank, and not your note.'),
          ],
        ],
      ),
    );
  }
}

// ---- Settling up ----

void openSettle(BuildContext context, {bool ask = false}) {
  if (ask) _ask(context);
  openSheet(context, (c) => [if (c.app.book.ours != null) const _Settle() else const SheetTop('No home')]);
}

/// Asks the other one for what is open: a message to send with any app. Nothing is sent by itself.
Future<void> _ask(BuildContext context) async {
  final app = context.act, b = app.book, h = b.ours, upi = b.pref('upiId');
  if (h == null || h.owed < 50) return;
  final m = h.thisMonth, text = [
    'Hi ${h.theirName}, for ${h.name} in ${monthName(m)}:',
    'Home costs together: ${r0(h.together(m))}',
    'You still have to send me ${r0(h.owed)}.',
    if (upi is String && upi.isNotEmpty) 'Please pay by UPI to $upi',
  ].map(say).join('\n');
  if (await app.device.ask('shareText', [text]) == true) return;
  await Clipboard.setData(ClipboardData(text: text));
  app.tell('Message copied. Paste it in a chat.');
}

class _Settle extends StatefulWidget {
  const _Settle();
  @override
  State<_Settle> createState() => _SettleState();
}

class _SettleState extends State<_Settle> {
  bool monthly = false;
  SplitBy? how;

  @override
  Widget build(BuildContext context) {
    final app = context.app, h = app.book.ours!, d = app.device, l = context.look, m = h.thisMonth, t = h.theirName, all = h.together(m), owed = h.owed, split = h.split(m), now = how ?? split.how;
    final agreed = OurHome.map(h.shared('monthly')), from = str(agreed, 'from', h.other), before = h.before(m), forThem = h.boughtFor(m, h.me), forMe = h.boughtFor(m, h.other);
    // Told from the side of the one who owes, so that it adds up to the figure above.
    final me = owed < 0, who = me ? h.me : h.other, sign = me ? -1 : 1, part = h.part(m, who);
    String minus(int v) => v == 0 ? r0(0) : '− ${r0(v)}';
    Future<void> settle() async {
      final key = 'settled:${newId()}', nav = Navigator.of(context);
      if (!await d.homeSet(key, {'from': who, 'paise': owed.abs(), 'day': app.book.today})) return;
      nav.pop();
      app.tell('Settled. ${h.theirName} sees it too.', () => d.homeSet(key, null));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop('Settling up', above: '${monthName(m)}, up to today'),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Txt.quiet(owed.abs() < 50 ? 'Nothing is open between you' : me ? 'You owe $t' : '$t owes you', size: 15, weight: 500),
              Align(alignment: Alignment.centerLeft, child: Big(owed.abs() < 50 ? 0 : owed.abs())),
              _sum([
                ('Home costs together', r0(all)),
                (split.how == SplitBy.half ? 'Half of it' : '${me ? 'Your' : '$t’s'} part of it', r0(part)),
                (me ? 'You paid' : '$t paid', minus(h.paidBy(m, who))),
                if (forThem > 0) ('You bought only for $t', me ? minus(forThem) : r0(forThem)),
                if (forMe > 0) ('$t bought only for you', me ? r0(forMe) : minus(forMe)),
                for (final x in h.between)
                  if (x.month == m) ('${x.typed ? 'Settled' : x.from == h.me ? 'You sent $t' : '$t sent you'} on ${dayMonth(x.day)}', x.from == who ? minus(x.paise) : r0(x.paise)),
                if (before.abs() >= 50) ('Carried over from ${monthName(addMonth(m, -1))}', before * sign > 0 ? r0(before * sign) : minus(-before * sign)),
              ]),
            ],
          ),
        ),
        if (h.maybe.where((r) => r.day.startsWith(m)).isNotEmpty)
          Panel(
            title: 'Was one of these for the home?',
            child: Column(
              children: [
                for (final r in h.maybe.where((r) => r.day.startsWith(m)).take(5))
                  Line(lead: Badge(Ico.swap, l.hue('teal')), title: '${r0(r.paise)} ${r.out ? 'to' : 'from'} $t', detail: dayMonth(r.day), value: 'Yes', valueColor: l.link, onTap: () => d.pref('$homePref${r.id}', {'move': true})),
              ],
            ),
          ),
        Panel(
          title: 'How you share',
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Pills(top: 0, [
                for (final (s, n) in const [(SplitBy.half, 'Half each'), (SplitBy.income, 'By income'), (SplitBy.own, 'Own amounts')])
                  Pill(n, () {
                    setState(() => how = s);
                    if (s == SplitBy.half && split.how != s) d.homeSet('split:$m', const HomeSplit().toJson());
                  }, on: now == s),
              ]),
              if (now == SplitBy.income) ...[
                SaveField('Your share in percent', split.how == SplitBy.income ? (h.me == 'a' ? split.part : 100 - split.part) : null, (v) => d.homeSet('split:$m', HomeSplit(SplitBy.income, h.me == 'a' ? v.round() : 100 - v.round()).toJson()), hint: '60', max: 100, error: 'Enter a number up to 100.'),
                const SizedBox(height: 8),
                Txt.quiet('${split.how == SplitBy.income ? '$t bears the other ${h.me == 'a' ? 100 - split.part : split.part}%. ' : ''}It needs only the two percentages, not what either of you earns.'),
              ] else if (now == SplitBy.own) ...[
                SaveField('What $t bears each month', split.how == SplitBy.own && split.fixed == h.other ? split.paise / 100 : null, (v) => d.homeSet('split:$m', HomeSplit(SplitBy.own, 50, h.other, (v * 100).round()).toJson())),
                const SizedBox(height: 8),
                Txt.quiet(split.how == SplitBy.own && split.fixed == h.me ? 'Now you bear ${r0(split.paise)} a month, and $t the rest.' : 'You bear the rest.'),
              ] else
                const Padding(padding: EdgeInsets.only(top: 10), child: Txt.quiet('A change counts from this month on.')),
            ],
          ),
        ),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchFact(agreed == null ? 'A fixed sum each month' : '${from == h.me ? 'You send' : '$t sends'} ${r0(whole(agreed, 'paise'))} each month', agreed == null ? 'From one of you to the other' : 'Matched by itself when it arrives', agreed != null || monthly, (on) {
                setState(() => monthly = on);
                if (!on) d.homeSet('monthly', null);
              }),
              if (agreed != null || monthly) ...[
                Pills(top: 4, [for (final (k, n) in [(h.other, '$t sends'), (h.me, 'I send')]) Pill(n, () => d.homeSet('monthly', {'from': k, 'paise': whole(agreed, 'paise')}), on: from == k)]),
                SaveField('Each month', whole(agreed, 'paise') > 0 ? whole(agreed, 'paise') / 100 : null, (v) => d.homeSet('monthly', {'from': from, 'paise': (v * 100).round()})),
              ],
              const SizedBox(height: 6),
              SwitchFact('Carry it over', 'What is left on the last day goes into the next month.', h.carries, (on) => d.homeSet('carry', on)),
            ],
          ),
        ),
        if (owed.abs() >= 50) Two(owed > 0 ? Btn('Ask $t', () => _ask(context), wide: true) : Btn('Not now', () => Navigator.pop(context), wide: true), Btn('It is settled', settle, primary: true, wide: true)),
        if (owed < -50) const Padding(padding: EdgeInsets.only(top: 10), child: Txt.quiet('Pay it in your UPI app. When the payment shows here, it is matched, or you tap Yes above.')),
      ],
    );
  }
}

// ---- Limits and bills ----

void openHomeLimit(BuildContext context, String category) => openSheet(context, (_) => [_HomeLimit(category)]);

class _HomeLimit extends StatefulWidget {
  const _HomeLimit(this.category);
  final String category;
  @override
  State<_HomeLimit> createState() => _HomeLimitState();
}

class _HomeLimitState extends State<_HomeLimit> {
  late String category = widget.category;
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, h = b.ours, d = app.device;
    if (h == null) return const SheetTop('No home');
    final had = h.limits[category], m = h.thisMonth, pays = [for (final p in h.inMonth(m)) if (p.category == category) p];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(category.isEmpty ? 'A limit for the home' : categoryName(category), above: monthYear(m), lead: category.isEmpty ? null : Badge(context.look.iconOf(category), context.look.of(category))),
        if (widget.category.isEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: CategoryPicker(options: [for (final c in {...h.cats, ...b.spendingCategories}) if (!h.limits.containsKey(c)) c], value: category, pick: (c) => setState(() => category = c))),
        if (category.isNotEmpty)
          SaveField('What it may cost in a month', had == null ? null : had.paise / 100, (v) {
            d.homeSet('limit:$category', v > 0 ? (v * 100).round() : null);
            Navigator.pop(context);
          }, key: ValueKey(category)),
        if (had != null) ...[
          const SizedBox(height: 8),
          Txt.quiet('${had.by == h.me ? 'You' : h.theirName} set this on ${dayMonth(dayAt(had.at))}.'),
          const SizedBox(height: 10),
          Btn('Remove this limit', () {
            d.homeSet('limit:$category', null);
            Navigator.pop(context);
            app.tell('Limit removed. The payments stay.', () => d.homeSet('limit:$category', had.paise));
          }, wide: true),
        ],
        if (pays.isNotEmpty) Panel(title: 'In ${monthName(m)}', child: Column(children: [for (final p in pays) Line(lead: faceOf(context, h, p.by), title: p.payee.isEmpty ? categoryName(p.category) : p.payee, detail: dayMonth(p.day), value: r0(p.paise), onTap: () => openHomePay(context, p))])),
      ],
    );
  }
}

/// A bill of the home: take it, mark it as paid, or change it. Null for a new one.
void openHomeBill(BuildContext context, [HomeBill? x]) => openSheet(context, (c) {
  final h = c.app.book.ours;
  if (h == null) return const [SheetTop('No home')];
  if (x == null) return const [_HomeBillForm(null)];
  final b = h.bills(h.thisMonth).where((y) => y.id == x.id).firstOrNull, d = c.act.device, m = h.thisMonth;
  if (b == null) return const [SheetTop('This bill is gone')];
  final p = b.paid, typed = h.shared('paid:${b.id}:$m') != null;
  return [
    SheetTop(r0(p?.paise ?? b.paise), above: '${b.name}, due on ${dayMonth(b.due)}'),
    Panel(pad: true, child: Facts([Fact('Who pays', b.who.isEmpty ? 'Nobody yet' : whoOf(h, b.who)), Fact('How often', b.monthly ? 'Every month' : 'Once'), if (p != null) Fact('Paid', '${whoOf(h, p.by)}, ${dayMonth(p.day)}', color: c.look.good)])),
    if (p == null) ...[
      if (b.who != h.me) ...[const SizedBox(height: 14), Btn(b.who.isEmpty ? 'I pay it' : 'I pay it this time', () => d.homeSet('took:${b.id}:$m', h.me), primary: true, wide: true)],
      const SizedBox(height: 10),
      Btn('Mark as paid', () {
        d.homeSet('paid:${b.id}:$m', {'by': b.who.isEmpty ? h.me : b.who, 'day': c.act.book.today});
        Navigator.pop(c);
      }, icon: Ico.ok, wide: true),
      const Note('It is marked by itself when a payment to that name, or of that sum, comes into the home. Marking it here adds no cost.', line: 'When it counts as paid', inset: 4),
    ] else if (typed)
      Padding(padding: const EdgeInsets.only(top: 14), child: Btn('It is not paid', () => d.homeSet('paid:${b.id}:$m', null), wide: true)),
    const SizedBox(height: 10),
    Btn('Change this bill', () {
      Navigator.pop(c);
      openSheet(context, (_) => [_HomeBillForm(b)]);
    }, wide: true),
  ];
});

class _HomeBillForm extends StatefulWidget {
  const _HomeBillForm(this.b);
  final HomeBill? b;
  @override
  State<_HomeBillForm> createState() => _HomeBillFormState();
}

class _HomeBillFormState extends State<_HomeBillForm> {
  late final name = TextEditingController(text: widget.b?.name ?? ''), amount = TextEditingController(text: widget.b == null ? '' : numberText(widget.b!.paise / 100));
  late String due = widget.b?.due ?? addDays(context.act.book.today, 7), who = str(widget.b?.x, 'who', widget.b == null ? context.act.book.ours!.me : '');
  late bool monthly = widget.b?.monthly ?? true;
  String wrong = '';
  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = amountOf(amount.text), d = context.act.device, b = context.act.book, nav = Navigator.of(context), n = name.text.trim();
    if (n.isEmpty || v == null || v <= 0) return setState(() => wrong = 'Fill in a name, an amount and a date.');
    final cat = b.all.where((e) => e.out && e.payee.toLowerCase() == n.toLowerCase()).firstOrNull?.category ?? str(widget.b?.x, 'cat');
    final from = widget.b != null && monthly ? str(widget.b!.x, 'from') : due.substring(0, 7);
    if (await d.homeSet('bill:${widget.b?.id ?? newId()}', {'name': n, 'paise': (v * 100).round(), 'day': dayIn(due), 'who': who, 'monthly': monthly, 'from': from, if (cat.isNotEmpty) 'cat': cat})) {
      nav.pop();
    } else {
      setState(() => wrong = 'That could not be saved. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = context.app.book.ours, b = widget.b;
    if (h == null) return const SheetTop('No home');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(b == null ? 'Add a home bill' : b.name, above: 'You both see it'),
        Field(label: 'Name', text: name, max: 60, hint: 'Cooking gas'),
        Two(top: 0, Field(label: 'Amount', text: amount, hint: '₹0', number: true), DayField(label: 'Due on', value: due, set: (d) => setState(() => due = d))),
        const SizedBox(height: 14),
        const Txt.quiet('Who pays'),
        Pills(top: 8, [for (final (k, n) in [(h.me, 'I pay'), (h.other, h.theirName), ('', 'Nobody yet')]) Pill(n, () => setState(() => who = k), on: who == k)]),
        const SizedBox(height: 6),
        SwitchLine('Every month', monthly, (v) => setState(() => monthly = v)),
        _problem(context, wrong),
        Two(
          b == null
              ? Btn('Cancel', () => Navigator.pop(context), wide: true)
              : Btn('Delete', () {
                  final d = context.act.device, act = context.act;
                  d.homeSet('bill:${b.id}', null);
                  Navigator.pop(context);
                  act.tell('${b.name} deleted for both', () => d.homeSet('bill:${b.id}', b.x));
                }, wide: true),
          Btn('Save', _save, primary: true, wide: true),
        ),
      ],
    );
  }
}

// ---- What is shared ----

void openHomeCategories(BuildContext context, List<String> options, void Function(String) done) => openSheet(context, (c) => [
  const SheetTop('What else is for the home?', above: 'Payments in it go there by themselves'),
  const SizedBox(height: 14),
  CategoryPicker(options: options, value: '', pick: (x) {
    done(x);
    Navigator.pop(c);
  }),
  const Note('Those of this month that have this category go too, unless you keep one private.', inset: 4),
]);

/// Your side of the file, exactly as it goes out.
void openSees(BuildContext context) => openSheet(context, (c) {
  final h = c.app.book.ours, l = c.look;
  if (h == null) return const [SheetTop('No home')];
  final m = h.thisMonth, t = h.theirName, mine = sorted([for (final p in h.mine) if (p.day.startsWith(m)) p], (a, b) => a.day.compareTo(b.day)), sent = [for (final x in h.between) if (x.month == m && !x.typed && x.id.isNotEmpty) x], kept = h.keptIn(m);
  return [
    SheetTop('What $t sees', above: 'From you, in ${monthName(m)}'),
    Panel(
      pad: true,
      child: Facts([
        for (final p in mine) Fact(p.payee.isEmpty ? categoryName(p.category) : p.payee, r0(p.paise), detail: '${dayMonth(p.day)}, ${shortName(p.category).toLowerCase()}${p.whose == 'both' ? '' : p.whose == h.me ? ', only for you' : ', only for $t'}'),
        for (final x in sent) Fact(x.from == h.me ? 'Sent to $t' : 'Received from $t', r0(x.paise), detail: dayMonth(x.day)),
        Fact('Together', r0(mine.fold(0, (t, p) => t + p.paise))),
      ]),
    ),
    Panel(
      pad: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt('$t does not see'), const SizedBox(height: 4), Txt.quiet(kept == 0 ? 'You have no other payments in ${monthName(m)}.' : '${many(kept, 'other payment')} in ${monthName(m)}. $t’s phone is not told that ${kept == 1 ? 'it exists' : 'they exist'}.')]),
    ),
    Panel(child: Line(lead: Badge(Ico.gift, l.violet), title: 'A surprise?', detail: 'Mark it private first, or type it in later', wrap: true)),
    Padding(padding: const EdgeInsets.fromLTRB(6, 12, 6, 0), child: Txt.quiet('If you make one private later, it also goes from $t’s phone the next time Sorted opens there.')),
  ];
});

// ---- Starting ----

void openStartHome(BuildContext context) => openSheet(context, (_) => const [_Start()]);

class _Start extends StatefulWidget {
  const _Start();
  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  final name = TextEditingController(text: say('Our home')), mine = TextEditingController(), other = TextEditingController();
  late bool cloud = context.act.device.linksFile;
  bool busy = false;
  String wrong = '';
  @override
  void dispose() {
    for (final c in [name, mine, other]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _go() async {
    final app = context.act, a = mine.text.trim(), b = other.text.trim(), page = Navigator.of(context).context;
    if (a.isEmpty || b.isEmpty) return setState(() => wrong = 'Fill in both names.');
    if (a.toLowerCase() == b.toLowerCase()) return setState(() => wrong = 'The two names have to differ.');
    setState(() {
      busy = true;
      wrong = '';
    });
    final said = await app.device.homeStart(name: name.text.trim().isEmpty ? 'Our home' : name.text.trim(), mine: a, other: b, cloud: cloud);
    if (!mounted) return;
    if (said.isNotEmpty) {
      return setState(() {
        busy = false;
        wrong = said;
      });
    }
    Navigator.pop(context);
    app.goPlan(Plan.ours);
    if (page.mounted) openCode(page);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look, t = other.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('Two people, one home'),
        const SizedBox(height: 8),
        const Txt.quiet('You each keep your own Sorted. Only home costs meet in one locked file.', size: 16),
        Panel(
          child: Column(
            children: [
              Line(lead: Badge(Ico.wallet, mineOf(l)), title: 'Your Sorted', detail: 'Everything of yours'),
              Line(lead: Badge(Ico.key, l.good), title: 'The home file', detail: 'Rent, groceries, bills'),
              Line(lead: Badge(Ico.wallet, theirsOf(l)), title: t.isEmpty ? 'The other Sorted' : '$t’s Sorted', detail: t.isEmpty ? 'Everything of the other person' : 'Everything of $t’s'),
            ],
          ),
        ),
        Field(label: 'What you call it', text: name, max: 40),
        Two(top: 0, Field(label: 'Your name there', text: mine, max: 30), Field(label: 'The other person', text: other, max: 30, hint: 'First name', changed: (_) => setState(() => wrong = ''))),
        if (context.act.device.linksFile) ...[
          const SizedBox(height: 14),
          const Txt.quiet('Where the file is kept'),
          Pills(top: 8, [Pill('Google Drive', () => setState(() => cloud = true), on: cloud), Pill('We send it ourselves', () => setState(() => cloud = false), on: !cloud)]),
          const SizedBox(height: 8),
        ],
        Txt.quiet(cloud ? 'You choose the place next. In Drive, you share the file with ${t.isEmpty ? 'the other person' : t} once. Google cannot read it, because it is locked with your code.' : 'You send the file to each other, in a chat for example. It is up to date only as often as you send it.'),
        _problem(context, wrong),
        Two(
          Btn('I have a code', () {
            final page = Navigator.of(context).context;
            Navigator.pop(context);
            openJoin(page);
          }, wide: true),
          Btn(busy ? 'One moment' : 'Start', busy ? null : _go, primary: true, wide: true),
        ),
      ],
    );
  }
}

/// The code and how the other one gets in, or how to make a new one.
void openCode(BuildContext context) => openSheet(context, (_) => const [_Code()]);

class _Code extends StatefulWidget {
  const _Code();
  @override
  State<_Code> createState() => _CodeState();
}

class _CodeState extends State<_Code> {
  bool busy = false;
  String wrong = '';
  Widget _step(String n, String a, String b) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Badge(null, context.look.primary, letter: n, size: 34), const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(a), Txt.quiet(b)]))],
    ),
  );

  Future<void> _new() async {
    setState(() {
      busy = true;
      wrong = '';
    });
    final said = await context.act.device.homeNewCode();
    if (mounted) {
      setState(() {
        busy = false;
        wrong = said;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, h = b.ours, l = context.look, x = ourState(b), d = app.device;
    if (h == null) return const SheetTop('No home');
    final code = str(x, 'code'), t = h.theirName, hand = str(x, 'to').isEmpty, drive = str(x, 'where') == 'Google Drive';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(h.joined ? 'The code and the file' : 'Bring $t in', above: h.name),
        if (code.isNotEmpty)
          Panel(
            pad: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Txt.quiet('The code that opens the home file'),
                const SizedBox(height: 12),
                Semantics(
                  label: code.split('').join(' '),
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      for (final (i, g) in inGroups(code).indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: Container(height: 62, alignment: Alignment.center, decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(16)), child: FittedBox(fit: BoxFit.scaleDown, child: Txt(g, size: 23, weight: 600, spacing: .06)))),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Txt.quiet('Read it out, or show it. Do not send it together with the file.'),
              ],
            ),
          ),
        if (code.isNotEmpty)
          Panel(
            pad: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                children: [
                  _step('1', hand ? 'Send the file to $t' : 'Share the file with $t', hand ? 'In a chat, or by email' : drive ? 'In Google Drive, as an editor' : 'So that both of you can change it'),
                  _step('2', h.joined ? '$t opens Sorted' : '$t installs Sorted', h.joined ? 'And taps “There is a new code”' : 'And taps “I have a code”'),
                  _step('3', 'Then opens the file and types the code', 'Now both phones show the home'),
                ],
              ),
            ),
          ),
        if (code.isEmpty)
          Panel(pad: true, child: Txt.quiet(hand ? 'You send the file to each other. $t is in, so the code does not show any more.' : 'The file is in ${str(x, 'where')}. $t is in, so the code does not show any more.', size: 15)),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Txt('Neither of you can read the other’s Sorted'),
              const SizedBox(height: 4),
              const Txt.quiet('The code opens the home file and nothing else. If one of you loses a phone, make a new code.'),
              Link(busy ? 'One moment' : 'Make a new code', busy ? () {} : _new),
            ],
          ),
        ),
        _problem(context, wrong),
        Two(
          hand
              ? Btn('Send the file', d.homeSend, wide: true)
              : d.captures && drive
              ? Btn('Share the file', () async {
                  if (await d.ask('openApp', ['com.google.android.apps.docs']) != true) app.tell('Open Google Drive and share our-home.sorted.');
                }, wide: true)
              : Btn('Bring it up to date', d.syncHome, wide: true),
          Btn('Done', () {
            d.homeCodeDone();
            Navigator.pop(context);
          }, primary: true, wide: true),
        ),
        if (!hand && drive) const Padding(padding: EdgeInsets.only(top: 10), child: Txt.quiet('In Drive: hold our-home.sorted, tap Share, add the other person and choose Editor.')),
      ],
    );
  }
}

// ---- Joining ----

/// Joins with the code. With [file], one that another app handed over.
void openJoin(BuildContext context, [Uint8List? file]) => openSheet(context, (_) => [_Join(file)]);

class _Join extends StatefulWidget {
  const _Join(this.file);
  final Uint8List? file;
  @override
  State<_Join> createState() => _JoinState();
}

class _JoinState extends State<_Join> {
  final code = TextEditingController(), name = TextEditingController();
  late HomePlace? place = widget.file == null ? null : (at: '', where: '', bytes: widget.file!);
  OurHome? found;
  String me = 'b', wrong = '';
  bool busy = false;
  @override
  void dispose() {
    code.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final p = await context.act.device.homeFind(cloud: true);
      if (p == null || !mounted) return;
      setState(() {
        wrong = isHomeFile(p.bytes) ? '' : 'That is not a home file. Its name is our-home.sorted.';
        if (wrong.isEmpty) place = p;
      });
    } on SaveProblem catch (e) {
      if (mounted) setState(() => wrong = e.text);
    }
  }

  Future<void> _open() async {
    if (!isCode(codeOf(code.text))) return setState(() => wrong = 'The code has 12 letters and digits. It has no O, I, L, U, 0 or 1.');
    setState(() {
      busy = true;
      wrong = '';
    });
    String said;
    try {
      final h = await context.act.device.homeLook(place!.bytes, code.text);
      if (!mounted) return;
      found = h;
      name.text = h.names[me]!;
      said = '';
    } on WrongPassword {
      said = 'That is not the code. Check each letter.';
    } on NotABackup {
      said = 'The home file is damaged. Ask for it again.';
    } catch (_) {
      said = 'The home file is from a newer Sorted. Update the app first.';
    }
    if (mounted) {
      setState(() {
        busy = false;
        wrong = said;
      });
    }
  }

  Future<void> _join() async {
    final app = context.act, nav = Navigator.of(context);
    if (name.text.trim().isEmpty) return setState(() => wrong = 'Enter your name.');
    setState(() => busy = true);
    final said = await app.device.homeJoin(place!, code.text, me: me, name: name.text.trim());
    if (!mounted) return;
    nav.pop();
    app.goPlan(Plan.ours);
    if (said.isNotEmpty) app.tell(said);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look, h = found, p = place;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(h == null ? 'I have a code' : h.name, above: h == null ? 'Joining a home' : 'The code is right'),
        if (h == null) ...[
          Panel(
            child: Line(
              lead: Badge(p == null ? Ico.doc : Ico.ok, p == null ? l.primary : l.good),
              title: p == null ? 'Choose the home file' : 'The file is here',
              detail: p == null ? 'our-home.sorted, which was shared with you' : p.at.isEmpty ? 'You send it to each other' : 'In ${p.where}',
              wrap: true,
              onTap: _pick,
            ),
          ),
          if (p == null && context.act.device.linksFile) const Padding(padding: EdgeInsets.fromLTRB(6, 10, 6, 0), child: Txt.quiet('In Google Drive it is under “Shared with me”. Do not use a copy from a chat if the file is in Drive, or you two will not meet.')),
          if (p != null) Field(label: 'The code', text: code, hint: 'K7QF 29XM 4TPR', max: 20, focus: true, done: _open),
        ] else ...[
          const SizedBox(height: 14),
          const Txt.quiet('Which one are you?'),
          Pills(top: 8, [
            for (final w in const ['a', 'b'])
              Pill(h.names[w]!, () => setState(() {
                me = w;
                name.text = h.names[w]!;
              }), on: me == w),
          ]),
          Field(label: 'Your name there', text: name, max: 30),
          const SizedBox(height: 10),
          Txt.quiet('From this month on ${[for (final c in homeStart) shortName(c)].join(', ')} go to the home. You can change that there, and ${h.names[otherOf(me)]} sees only those.'),
        ],
        _problem(context, wrong),
        Two(Btn('Cancel', () => Navigator.pop(context), wide: true), Btn(busy ? 'One moment' : h == null ? 'Open' : 'Join', busy || p == null ? null : h == null ? _open : _join, primary: true, wide: true)),
      ],
    );
  }
}

/// Types the new code of a home that this phone is in.
void openUnlock(BuildContext context, [Uint8List? file]) => openSheet(context, (_) => [_Unlock(file)]);

class _Unlock extends StatefulWidget {
  const _Unlock(this.file);
  final Uint8List? file;
  @override
  State<_Unlock> createState() => _UnlockState();
}

class _UnlockState extends State<_Unlock> {
  final code = TextEditingController();
  late Uint8List? file = widget.file;
  String wrong = '';
  bool busy = false;
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (!isCode(codeOf(code.text))) return setState(() => wrong = 'The code has 12 letters and digits. It has no O, I, L, U, 0 or 1.');
    final d = context.act.device, nav = Navigator.of(context);
    setState(() => busy = true);
    if (file == null && str(ourState(context.act.book), 'to').isEmpty) file = (await d.homeFind(cloud: false))?.bytes;
    final said = await d.homeUnlock(code.text, file);
    if (!mounted) return;
    if (said.isEmpty) return nav.pop();
    setState(() {
      busy = false;
      wrong = said;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetTop('The new code', above: context.app.book.ours?.name ?? ''),
      Field(label: 'The code', text: code, hint: 'K7QF 29XM 4TPR', max: 20, focus: true, done: _go),
      _problem(context, wrong),
      Two(Btn('Cancel', () => Navigator.pop(context), wide: true), Btn(busy ? 'One moment' : 'Open', busy ? null : _go, primary: true, wide: true)),
    ],
  );
}

/// Takes in a home file that came in a chat.
Future<void> openTaken(BuildContext context, [Uint8List? file]) async {
  final app = context.act;
  Uint8List? b = file;
  try {
    b ??= (await app.device.homeFind(cloud: false))?.bytes;
  } on SaveProblem catch (e) {
    return app.tell(e.text);
  }
  if (b == null) return;
  // Without a home yet, the file is the way in.
  if (app.book.ours == null) {
    if (context.mounted) openJoin(context, b);
    return;
  }
  final said = await app.device.homeTake(b);
  if (said.isNotEmpty && yes(ourState(app.book), 'locked') && context.mounted) return openUnlock(context, b);
  app.goPlan(Plan.ours);
  app.tell(said.isEmpty ? '${app.book.ours?.theirName ?? ''}’s side is up to date' : said);
}

// ---- Leaving ----

void openLeave(BuildContext context) => openSheet(context, (c) {
  final app = c.app, h = app.book.ours, l = c.look;
  if (h == null) return const [SheetTop('You have left the home')];
  final t = h.theirName, owed = h.owed, hand = str(ourState(app.book), 'to').isEmpty, mine = h.mine.length;
  Future<void> leave() async {
    final d = app.device, day = app.book.today;
    // What is open stays between the two, outside the home.
    if (owed <= -50) await d.pref('owe:${newId()}', {'name': t, 'amount': plain(-owed / 100), 'note': h.name, 'upi': '', 'day': day});
    if (owed >= 50) await d.pref('due:${newId()}', {'name': t, 'amount': plain(owed / 100), 'note': h.name, 'day': day});
    if (c.mounted) Navigator.pop(c);
    await d.homeLeave();
    app.goPlan(Plan.ours);
  }

  return [
    SheetTop('Leave the home', above: '${h.name}, since ${monthYear(h.since)}'),
    if (owed.abs() >= 50) Panel(title: 'Before you go', child: Line(lead: Badge(Ico.ok, l.good), title: owedText(h), detail: 'It stays with you under Shared money', wrap: true)),
    Panel(
      child: Column(
        children: [
          Line(lead: Badge(Ico.doc, l.primary), title: 'Your own payments stay', detail: mine == 1 ? 'The one in the home remains in your Sorted' : 'All $mine remain in your Sorted', wrap: true),
          Line(lead: Badge(Ico.x, l.warn), title: 'They go from the home file', detail: hand ? 'Send the file to $t once more after this' : '$t’s Sorted drops them when it next opens', wrap: true),
          Line(lead: Badge(Ico.doc, l.violet), title: '$t’s payments go from here', detail: 'You keep only the monthly totals', wrap: true),
        ],
      ),
    ),
    Panel(
      pad: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Txt('What Sorted cannot take back'), const SizedBox(height: 4), Txt.quiet('Anything $t has written down, photographed or exported.')]),
    ),
    Two(Btn('Stay', () => Navigator.pop(c), wide: true), Btn('Leave', leave, primary: true, wide: true)),
  ];
});

/// You have left, but the file still has your payments: it could not be reached, or it goes by hand.
class HomeLast extends StatelessWidget {
  const HomeLast({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app, x = ourState(app.book), d = app.device, t = str(map(x, 'past'), 'other'), hand = str(x, 'to').isEmpty;
    return Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(hand ? 'Send the file to $t once more' : 'Your payments still have to go from the file', weight: 550),
          const SizedBox(height: 4),
          Txt.quiet(hand ? 'It has none of your payments any more. When Sorted opens it there, they go from that phone too.' : str(x, 'error').isEmpty ? 'Sorted does that as soon as it can reach the file.' : str(x, 'error')),
          Two(top: 12, Btn('Forget the home', () => d.homeEnd(), wide: true), hand ? Btn('Send it', () => d.homeEnd(send: true), primary: true, wide: true) : Btn('Try again', d.syncHome, primary: true, wide: true)),
        ],
      ),
    );
  }
}

/// What someone owes you that belongs to no payment, such as from a home you left.
void openDue(BuildContext context, String id) => openSheet(context, (c) {
  final b = c.app.book, x = b.dues.where((x) => x['id'] == id).firstOrNull;
  if (x == null) return const [SheetTop('Settled')];
  return [
    SheetTop(rs((real(x, 'amount') * 100).round()), above: '${str(x, 'name')} owes you'),
    Panel(pad: true, child: Facts([Fact('Since', dayName(b, str(x, 'day'))), if (str(x, 'note').isNotEmpty) Fact('For', str(x, 'note'))])),
    const SizedBox(height: 14),
    Btn('Paid back', () => c.act.device.pref(id, null), primary: true, wide: true),
  ];
});
