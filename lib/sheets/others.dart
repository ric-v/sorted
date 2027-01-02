import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../say.dart';
import '../words.dart';
import 'ours.dart' show openDue;
import 'own.dart' show isUpiId, notUpiId, openOwing;
import 'pay.dart';
import 'payment.dart';
import 'sheet.dart';

// The sheets behind a tap: safe to spend, a day, a budget line, bills, shared money and the ones tagged along.

/// Closes the sheets and shows a list of payments.
void toList(BuildContext c, Filter f) {
  Navigator.popUntil(c, (r) => r.isFirst);
  c.act.openList(f);
}

void openSafe(BuildContext context) => openSheet(context, (c) {
  final b = c.app.book, s = b.safe, l = c.look;
  if (s == null) return const [SheetTop('Safe to spend today')];
  return [
    SheetTop(r0(s.now < 0 ? 0 : s.now), above: 'Safe to spend today', color: s.now < 0 ? l.bad : null),
    const SizedBox(height: 18),
    Strip([('Home and EMI', l.hue('cyan'), s.home), ('Savings', l.good, s.savings), ('Spent', l.violet, s.spent), ('Left', l.primary, s.pool)]),
    Fold('How it is worked out', right: '${many(s.daysLeft, 'day')} left', [
      Facts([for (final (name, v, x) in s.lines) Fact(name, r0(v), detail: x), Fact('Left for ${many(s.daysLeft, 'day')}', r0(s.pool), color: s.over ? l.bad : null), Fact('A day', r0(s.day)), Fact('Spent today', r0(-s.today))]),
    ]),
    if (s.daysLeft > 1) Note(s.after > 0 ? 'If you stop here today, you have ${r0(s.after)} a day for the rest of the month.' : 'The month’s money is used up. Anything more comes out of savings.', inset: 4),
    const Note('One-offs are not in this. Payments the app has not seen yet are missing.', inset: 4),
    SaveField('Savings and investing each month', b.goal / 100, (v) => c.act.device.pref('saving', plain(v))),
  ];
});

void openDay(BuildContext context, String day) {
  var d = day;
  openSheet(context, (_) => [
    StatefulBuilder(
      builder: (c, set) {
        final b = c.app.book, es = b.all.where((e) => e.day == d).toList(), s = es.where((e) => e.counts).toList(), name = dayName(b, d);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTop(name == 'Today' || name == 'Yesterday' ? name : weekdayName(d), above: dayMonthYear(d), extra: [Key2(Ico.left, 'Day before', () => set(() => d = addDays(d, -1))), Key2(Ico.right, 'Day after', d.compareTo(b.today) >= 0 ? null : () => set(() => d = addDays(d, 1)))]),
            Wells([('Spent', r0(total(s)), null), ('Payments', '${s.length}', null), ('Largest', r0(s.fold(0, (m, e) => e.paise > m ? e.paise : m)), null)]),
            if (s.length > 1) Padding(padding: const EdgeInsets.only(top: 16), child: Strip([for (final (n, v) in Book.byCategory(s)) (shortName(n), c.look.of(n), v)])),
            Panel(child: es.isEmpty ? const Nothing(Ico.wallet, 'Nothing captured', 'No payments on this day.') : Column(children: [for (final e in es) PaymentLine(e)])),
          ],
        );
      },
    ),
  ]);
}

void openBudgetLine(BuildContext context, String name) => openSheet(context, (c) {
  final app = c.app, b = app.book, l = c.look, r = b.budget(app.month).where((r) => r.name == name).firstOrNull;
  if (r == null) return const [SheetTop('This line is empty now')];
  final us = b.usualMonths, avg = us.isEmpty ? 0.0 : us.fold(0, (t, m) => t + (b.budget(m).where((x) => x.name == name).firstOrNull?.spent ?? 0)) / us.length, es = sorted(r.entries, (a, b) => b.paise.compareTo(a.paise)), cat = r.categories.first, over = (r.left ?? 0) < 0, by = Book.byCategory(r.entries), parts = b.partLimits(name);
  return [
    SheetTop(r.title, above: monthYear(app.month)),
    Wells([('Spent', r0(r.spent), null), (over ? 'Over' : 'Left', r.left == null ? 'No limit' : r0(r.left!.abs()), over ? l.bad : null), ('Usual month', avg == 0 ? 'Not known' : r0(avg), null)]),
    if (r.note.isNotEmpty && r.share == 0) Note(r.note, inset: 4),
    if (r.share > 0)
      Note('This is the full cost. ${r0(r.share * 100)} of it comes back to you${b.sharerName.isEmpty ? '' : ' from ${b.sharerName}'}, from ${monthYear(b.starts ?? app.month)}. The limit also holds the other fixed costs in your plan, even those that are not counted here as spending.', inset: 4),
    if (cat.isEmpty)
      const Note('Pick a category for these payments and they move to the right line.', inset: 4)
    else
      SaveField('Monthly limit', r.limit == null ? null : r.limit! / 100, (v) {
        c.act.device.limit({'category': r.name, 'limit': plain(v - r.share), 'now': plain(avg / 100), 'u': r.updated});
        Navigator.pop(c);
      }),
    if (r.net != null)
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Btn('Remove this limit', () async {
          final d = c.act.device, act = c.act, old = r.net!;
          Navigator.pop(c);
          if (await d.limit({'category': r.name, 'limit': null, 'now': plain(avg / 100), 'u': r.updated})) {
            act.tell('Limit removed. The payments stay.', () => d.limit({'category': r.name, 'limit': plain(old), 'now': plain(avg / 100)}));
          }
        }, wide: true),
      ),
    if (parts.isNotEmpty) ...[
      const SizedBox(height: 12),
      Btn('Split this limit', () async {
        final d = c.act.device, act = c.act;
        Navigator.pop(c);
        for (final (n, v) in parts) {
          if (!await d.limit({'category': n, 'limit': plain(v / 100), 'now': 0})) return;
        }
        // The wide line stays in the file without a limit, so that its parts can take its place.
        if (await d.limit({'category': r.name, 'limit': 0, 'now': 0, 'u': r.updated})) act.tell('Limit split into ${parts.length} parts');
      }, wide: true),
      Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Txt.quiet('Each part gets its own limit, by what you usually spend on it: ${parts.map((x) => '${say(categoryName(x.$1))} ${r0(x.$2)}').join(', ')}.', size: 14)),
    ],
    if (by.length > 1) Panel(title: 'What it was for', pad: true, child: CategoryBars(r.entries, app.month)),
    Panel(title: 'Largest payments', right: Txt.quiet('${es.length} in all'), child: es.isEmpty ? const Nothing(Ico.wallet, 'Nothing spent yet', 'No payments on this line this month.') : Column(children: [for (final e in es.take(8)) PaymentLine(e)])),
    if (es.length > 8 && r.categories.length == 1 && r.payees.isEmpty) ...[const SizedBox(height: 12), Btn('See all', () => toList(c, Filter(show: Group.spending.name, category: cat, month: app.month)), wide: true)],
  ];
});

void openCategories(BuildContext context, String month) => openSheet(context, (c) {
  final l = c.app.book.spendingIn(month);
  return [
    SheetTop('${r0(total(l))} spent', above: monthYear(month)),
    Panel(pad: true, child: CategoryBars(l, month)),
  ];
});

/// Every category of a month, largest first.
class CategoryBars extends StatelessWidget {
  const CategoryBars(this.entries, this.month, {super.key});
  final List<Entry> entries;
  final String month;
  @override
  Widget build(BuildContext context) {
    final l = Book.byCategory(entries);
    return Column(
      children: [
        for (final (n, v) in l)
          BarLine(categoryName(n), r0(v), [(v / l.first.$2, context.look.of(n))], onTap: () {
            Navigator.popUntil(context, (r) => r.isFirst);
            n == noCategory ? context.act.go(Tab.review) : context.act.openList(Filter(show: Group.spending.name, category: n, month: month));
          }),
      ],
    );
  }
}

// ---- Bills ----

class BillLine extends StatelessWidget {
  const BillLine(this.b, {super.key});
  final Json b;
  @override
  Widget build(BuildContext context) {
    final l = context.look, left = whole(b, 'in'), seen = b['src'] == 'seen', late = left < 0 && !seen;
    // A payment that only looks regular may have gone out without an alert, so a missed date is not called late.
    return Line(
      lead: Badge(b['src'] == 'card' ? Ico.wallet : seen ? Ico.swap : Ico.bell, late ? l.bad : left <= 3 ? l.warn : l.primary),
      title: str(b, 'name'),
      detail: '${left < 0 && seen ? 'Expected' : whenDue(left)} · ${dayMon(str(b, 'due'))}${seen ? ' · monthly' : b['src'] == 'auto' && str(b, 'account').isNotEmpty ? ' · ${b['account']}' : ''}',
      detailColor: late ? l.warn : null,
      value: '${seen ? '~' : ''}${r0(whole(b, 'paise'))}',
      onTap: () => openBill(context, b),
    );
  }
}

void openBills(BuildContext context) => openSheet(context, (c) {
  final l = c.app.book.upcoming;
  return [
    SheetTop('${r0(l.fold(0, (t, b) => t + whole(b, 'paise')))} coming up', above: 'Next 35 days'),
    Panel(child: l.isEmpty ? const Nothing(Ico.bell, 'Nothing coming up', '') : Column(children: [for (final b in l) BillLine(b)])),
    const SizedBox(height: 14),
    Btn('Add a bill', () => openBill(c, null), icon: Ico.plus, wide: true),
  ];
});

void openBill(BuildContext context, Json? b) {
  if (b == null || b['src'] == 'me') {
    openSheet(context, (_) => [_OwnBill(b)]);
    return;
  }
  openSheet(context, (c) {
    void done(String due) {
      c.act.device.billDone(str(b, 'key'), due);
      Navigator.pop(c);
    }

    final seen = b['src'] == 'seen';
    return [
      SheetTop(str(b, 'name'), above: '${whenDue(whole(b, 'in'))}, ${dayMonth(str(b, 'due'))}'),
      Wells([(seen ? 'Usually about' : 'Amount due', r0(whole(b, 'paise')), null), ('From', str(b, 'account').isEmpty ? 'Not known' : str(b, 'account'), null)]),
      Note(seen ? 'The app expects this because it went out about once a month. It is a guess, not a bill.' : 'From an alert your bank sent.', line: seen ? 'Why this shows' : null, inset: 4),
      Two(Btn('Stop showing', () => done(''), wide: true), Btn('Mark as paid', () => done(str(b, 'due')), primary: true, wide: true)),
    ];
  });
}

class _OwnBill extends StatefulWidget {
  const _OwnBill(this.b);
  final Json? b;
  @override
  State<_OwnBill> createState() => _OwnBillState();
}

class _OwnBillState extends State<_OwnBill> {
  late final name = TextEditingController(text: str(widget.b, 'name')), amount = TextEditingController(text: widget.b == null ? '' : numberText(whole(widget.b, 'paise') / 100));
  late String due = widget.b == null ? addDays(context.act.book.today, 7) : str(widget.b, 'due');
  late bool monthly = widget.b == null || yes(widget.b, 'monthly');
  String wrong = '';
  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    super.dispose();
  }

  String get _id => widget.b == null ? '' : str(widget.b, 'key').substring(3);
  Future<void> _save() async {
    final v = amountOf(amount.text), nav = Navigator.of(context);
    if (name.text.trim().isEmpty || v == null || v <= 0) return setState(() => wrong = 'Fill in a name, an amount and a date.');
    if (await context.act.device.bill({'id': _id, 'name': name.text.trim(), 'amount': plain(v), 'due': due, 'monthly': monthly})) {
      nav.pop();
    } else {
      setState(() => wrong = 'That could not be saved. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.b, device = context.act.device;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(b == null ? 'Add a bill' : str(b, 'name'), above: b != null ? whenDue(whole(b, 'in')) : device.captures ? 'You get a reminder before it is due' : ''),
        Field(label: 'Name', text: name, max: 60),
        Two(top: 0, Field(label: 'Amount', text: amount, hint: '₹0', number: true), DayField(label: 'Due on', value: due, set: (d) => setState(() => due = d))),
        const SizedBox(height: 6),
        SwitchLine('Every month', monthly, (v) => setState(() => monthly = v)),
        if (wrong.isNotEmpty) Txt(wrong, size: 14, color: context.look.warn),
        if (b != null) ...[
          const SizedBox(height: 12),
          Btn('Mark as paid', () {
            device.billDone(str(b, 'key'), str(b, 'due'));
            Navigator.pop(context);
          }, icon: Ico.ok, wide: true),
        ],
        Two(
          top: 12,
          b == null
              ? Btn('Cancel', () => Navigator.pop(context), wide: true)
              : Btn('Delete', () {
                  device.bill({'id': _id, 'gone': true});
                  Navigator.pop(context);
                }, wide: true),
          Btn('Save', _save, primary: true, wide: true),
        ),
      ],
    );
  }
}

// ---- Shared money ----

class OwedPanel extends StatelessWidget {
  const OwedPanel({super.key});
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, d = b.debts, l = context.look;
    Widget badge(String who) => Badge(null, l.violet, letter: who.isEmpty ? '?' : who.characters.first.toUpperCase());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (d.isNotEmpty || b.dues.isNotEmpty)
          Panel(
            title: 'Owed to you',
            right: Txt.quiet(r0(d.values.fold<num>(0, (t, x) => t + Book.owes(x)) + b.dues.fold<num>(0, (t, x) => t + real(x, 'amount') * 100))),
            child: Column(children: [for (final x in d.entries) Line(lead: badge(x.key), title: x.key, detail: many(x.value.length, 'payment'), value: r0(Book.owes(x.value)), onTap: () => openDebt(context, x.key)), for (final x in b.dues) Line(lead: badge(str(x, 'name')), title: str(x, 'name'), detail: str(x, 'note'), value: r0(real(x, 'amount') * 100), onTap: () => openDue(context, str(x, 'id')))]),
          ),
        if (b.owing.isNotEmpty)
          Panel(
            title: 'You owe',
            right: Txt.quiet(r0(b.owingAll)),
            child: Column(children: [for (final x in b.owing) Line(lead: badge(str(x, 'name')), title: str(x, 'name'), detail: str(x, 'note').isEmpty ? dayName(b, str(x, 'day')) : str(x, 'note'), value: r0(real(x, 'amount') * 100), onTap: () => openOwed(context, str(x, 'id')))]),
          ),
      ],
    );
  }
}

/// Your share of a bill someone else paid, with the ways to settle it.
void openOwed(BuildContext context, String id) => openSheet(context, (c) {
  final b = c.app.book, d = c.act.device, x = b.owing.where((x) => x['id'] == id).firstOrNull;
  if (x == null) return const [SheetTop('Settled')];
  final note = str(x, 'note'), upi = str(x, 'upi');
  void instead(void Function() open) {
    Navigator.pop(c);
    open();
  }

  return [
    SheetTop(rs((real(x, 'amount') * 100).round()), above: 'You owe ${str(x, 'name')}'),
    Panel(pad: true, child: Facts([Fact('Since', dayName(b, str(x, 'day'))), if (note.isNotEmpty) Fact('For', note), if (upi.isNotEmpty) Fact('UPI ID', upi)])),
    if (d.captures) ...[const SizedBox(height: 14), Btn('Pay with UPI', () => instead(() => openPay(context, owing: x)), icon: Ico.phone, primary: true, wide: true)],
    Two(top: 10, Btn('Change', () => instead(() => openOwing(context, x)), wide: true), Btn('Already paid', () => d.pref(id, null), wide: true)),
  ];
});

void openDebt(BuildContext context, String who) => openSheet(context, (c) {
  final b = c.app.book, l = b.debts[who];
  if (l == null) return [SheetTop(who, above: 'All paid back')];
  void back(List<Debt> paid) {
    final by = <Entry, Set<int>>{};
    for (final x in paid) {
      (by[x.entry] ??= {}).add(x.index);
    }
    for (final MapEntry(key: e, value: at) in by.entries) {
      c.act.device.edit(e.id, {...e.toEdit(), 'split': [for (final (i, s) in e.split.indexed) at.contains(i) ? {...s as Json, 'settled': true} : s]});
    }
  }

  return [
    SheetTop(who, above: 'Owes you ${r0(Book.owes(l))}'),
    Panel(
      pad: true,
      child: Facts([for (final x in l) Fact(x.entry.payee.isEmpty ? 'Payment' : x.entry.payee, r0(real(x.part, 'amount') * 100), detail: '${dayName(b, x.entry.day)} · of ${r0(x.entry.paise)}', action: Btn('Paid back', () => back([x]), small: true))]),
    ),
    if (l.length > 1) ...[const SizedBox(height: 14), Btn('All paid back', () => back(l), primary: true, wide: true)],
    _Ask(who, l),
  ];
});

/// Asks someone for their share: a message with the amounts and your UPI ID, to send with any app.
class _Ask extends StatefulWidget {
  const _Ask(this.who, this.debts);
  final String who;
  final List<Debt> debts;
  @override
  State<_Ask> createState() => _AskState();
}

class _AskState extends State<_Ask> {
  bool typing = false, asking = false;
  String said = '';

  Future<void> _send(String upi) async {
    final d = context.act.device, l = widget.debts, text = [
      'Hi ${widget.who}, your share is ${rs(Book.owes(l))}.',
      for (final x in l) '${x.entry.payee.isEmpty ? 'Payment' : plainName(x.entry.payee)}, ${dayMonth(x.entry.day)}: ${rs((real(x.part, 'amount') * 100).round())}',
      'Please pay by UPI to $upi',
    ].map(say).join('\n');
    if (await d.ask('shareText', [text]) == true) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => said = 'Message copied. Paste it in a chat.');
  }

  @override
  Widget build(BuildContext context) {
    final d = context.act.device, v = context.app.book.pref('upiId'), upi = v is String ? v : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        if (typing)
          OneLineForm(
            hint: 'Your UPI ID, such as asha@bank',
            ok: 'Save',
            back: () => setState(() => typing = false),
            done: (v) async {
              final ok = isUpiId(v) && await d.pref('upiId', v);
              if (mounted) {
                setState(() {
                  typing = !ok;
                  said = ok ? '' : notUpiId;
                });
              }
              if (ok && asking) await _send(v);
              return ok;
            },
          )
        else
          Btn('Ask with my UPI ID', () => upi.isEmpty ? setState(() => typing = asking = true) : _send(upi), icon: Ico.split, wide: true),
        if (said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt.quiet(said)),
        if (upi.isNotEmpty && !typing) Link('Your UPI ID: $upi', () => setState(() {
          typing = true;
          asking = false;
        }), middle: true),
      ],
    );
  }
}

// ---- Payments tagged along ----

void openTagged(BuildContext context) {
  context.act.hideToast();
  openSheet(context, (c) {
    final b = c.app.book, a = map(b.s, 'auto'), l = b.autoTagged;
    if (a == null) return const [SheetTop('Nothing to show')];
    return [
      SheetTop('${l.length} tagged ${categoryName(str(a, 'cat'))}', above: 'Like ${str(a, 'payee').isEmpty ? 'this payment' : a['payee']}'),
      const Note('New payments like these get the same category. Tap one to change it.', inset: 4),
      const SizedBox(height: 12),
      Btn('Undo all', () {
        c.act.undoTagged();
        Navigator.pop(c);
      }, wide: true),
      Panel(child: Column(children: [for (final e in l) PaymentLine(e)])),
    ];
  });
}
