import 'dart:convert';

import '../app.dart';
import '../book.dart';
import '../core/banks.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'others.dart';
import 'sheet.dart';

// The sheets for accounts and cards: one account, two names for the same one, and SMS senders the app does not know.

/// One account or card: what is in it or due, what moved in the month, and the months before.
void openAccount(BuildContext context, String a) => openSheet(context, (c) {
  final b = c.app.book, l = c.look, m = c.app.month, es = b.all.where((e) => e.account == a).toList(), o = Book.flow(es.where((e) => e.day.startsWith(m))), card = isCard(a), thr = str(b.through, a), p = b.pots(m).where((p) => p.name == a).firstOrNull;
  final late = thr.isNotEmpty && thr.compareTo(addDays(b.today, -3)) < 0 && thr.substring(0, 7).compareTo(m) <= 0 ? ' Not final: the statement so far goes to ${dayMonth(thr)}.' : '', others = _twins(b, a);
  return [
    SheetTop(p?.label ?? a, above: monthYear(m), lead: BankMark(a, size: 46)),
    if (p != null)
      Wells([
        if (p.due != null) (p.dueIn == null || p.due == 0 ? 'Due' : dueText(p.dueIn!), p.due == 0 ? 'Paid' : r0(p.due!), p.due! > 0 ? l.violet : null),
        if (p.balance != null) (card ? 'Limit left' : dayAt(p.at) == b.today ? 'Balance today' : 'Balance on ${dayMon(dayAt(p.at))}', r0(p.balance!), null),
        if (p.digits.isNotEmpty) ('Ends in', p.digits, null),
      ]),
    if (!card && a != 'Cash')
      Panel(
        child: Line(
          lead: Badge(Ico.pen, l.primary),
          title: p?.balance == null ? 'Enter the balance' : 'Correct the balance',
          detail: b.myBalance(a) ? 'You entered this one' : p?.balance == null ? 'No alert has told it yet' : 'Read from an alert or a statement',
          onTap: () => openBalance(c, a),
        ),
      ),
    Wells(top: p == null || p.due == null && p.balance == null && p.digits.isEmpty ? 14 : 8, [(card ? 'Purchases' : 'Money out', r0(o.out), null), (card ? 'Refunds' : 'Money in', r0(o.into), l.good)]),
    Wells(top: 8, [(card ? 'Bill payments received' : 'Moved in', r0(o.movedIn), null), (card ? 'Other moves out' : 'Moved out', r0(o.movedOut), null)]),
    Note('${card ? 'Bill payments are not income: the purchases are already counted.' : 'Moved means your own transfers and card bill payments. They are not income or spending.'}$late', inset: 4),
    Panel(
      title: 'Last 6 months',
      right: Txt.quiet(card ? 'refunds · purchases' : 'in · out'),
      pad: true,
      child: Facts([
        for (var i = 0; i < 6; i++)
          () {
            final x = addMonth(m, -i), f = Book.flow(es.where((e) => e.day.startsWith(x)));
            return Fact(monYear(x), '${r0(f.into)} · ${r0(f.out)}');
          }(),
      ]),
    ),
    const SizedBox(height: 14),
    Btn('See the payments', () => toList(c, Filter(show: 'all', account: a, month: m)), wide: true),
    if (others.isNotEmpty) Link('This is the same as another ${card ? 'card' : 'account'}', () => _openJoin(c, a), middle: true),
  ];
});

/// The balance as you see it in your bank's app.
void openBalance(BuildContext context, String a) => openSheet(context, (c) {
  final b = c.app.book, have = b.balances[a]?.paise;
  return [
    SheetTop('What is in it now?', above: a),
    Panel(
      pad: true,
      child: SaveField('Balance now', have == null ? null : have / 100, (v) async {
        final ok = await c.act.device.setBalance(a, (v * 100).round());
        if (!c.mounted) return;
        Navigator.pop(c);
        if (ok) c.act.tell('The balance is ${r0((v * 100).round())}');
      }),
    ),
    const Padding(padding: EdgeInsets.fromLTRB(6, 12, 6, 0), child: Txt.quiet('Your payments do not change. The next alert or statement that shows a newer balance takes over.')),
  ];
});

/// Accounts of the same kind that [a] can turn out to be. Two that both have statements stay apart.
List<String> _twins(Book b, String a) => a == 'Cash' ? const [] : [for (final p in b.pots(b.thisMonth)) if (p.name != a && p.name != 'Cash' && p.card == isCard(a) && (!b.through.containsKey(a) || !b.through.containsKey(p.name)) && bankOfAccount(p.name)?.name == bankOfAccount(a)?.name) p.name];

void _openJoin(BuildContext context, String a) => openSheet(context, (c) {
  final b = c.app.book, card = isCard(a);
  return [
    SheetTop('Which one is it?', above: a),
    Padding(padding: const EdgeInsets.only(top: 8), child: Txt.quiet('Use this when ${card ? 'a card was replaced' : 'one account shows twice'}. The payments of both show under one name from then on. It cannot be undone.')),
    Panel(
      child: Column(
        children: [
          for (final x in _twins(b, a))
            Line(lead: BankMark(x), title: x, detail: many(b.all.where((e) => e.account == x).length, 'payment'), onTap: () {
              // The one with statements keeps its name.
              final (from, into) = b.through.containsKey(a) ? (x, a) : (a, x);
              c.act.device.joinAccount(from, into);
              Navigator.popUntil(c, (r) => r.isFirst);
            }),
        ],
      ),
    ),
  ];
});

// ---- Senders ----

Set<String> _notBanks(Book b) => {for (final x in b.pref('notBanks') is List ? b.pref('notBanks') as List : const []) '$x'};

/// Senders that may be your bank and that you have not answered about, the most frequent first.
List<(String, int)> newSenders(Book b) {
  final no = _notBanks(b), known = b.pref('senders') is Map ? b.pref('senders') as Map : const {}, l = [for (final e in (map(map(b.s, 'sms'), 'others') ?? const {}).entries) if (!no.contains(e.key) && !known.containsKey(e.key)) (e.key, e.value is int ? e.value as int : 0)];
  return sorted(l, (x, y) => y.$2.compareTo(x.$2));
}

/// The line that asks about the first of them.
Widget senderLine(BuildContext context, (String, int) x) => Line(lead: Badge(Ico.msg, context.look.primary), title: 'Is ${x.$1} your bank?', detail: '${many(x.$2, 'message')} not read', onTap: () => openSender(context, x.$1, x.$2));

void openSender(BuildContext context, String name, int count) => openSheet(context, (_) => [_Sender(name, count)]);

class _Sender extends StatefulWidget {
  const _Sender(this.name, this.count);
  final String name;
  final int count;
  @override
  State<_Sender> createState() => _SenderState();
}

class _SenderState extends State<_Sender> {
  final text = TextEditingController();
  int? found;
  bool busy = false;
  String bank = '';
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _add(String b) async {
    final app = context.act, before = app.book.all.length;
    setState(() {
      busy = true;
      bank = b;
    });
    await app.device.ask('addSender', [widget.name, b]);
    if (mounted) {
      setState(() {
        busy = false;
        found = app.book.all.length - before;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, t = text.text.trim(), q = t.toLowerCase();
    if (busy || found != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTop(busy ? 'Reading its messages' : found! > 0 ? '${many(found!, 'payment')} found' : 'No payments found yet', above: bank, lead: BankMark(bank, size: 46)),
          const SizedBox(height: 10),
          Txt(busy ? 'This takes a few seconds.' : found! > 0 ? 'New ones add themselves from now on.' : 'New payments of $bank add themselves from now on. Some banks write in a way that Sorted cannot read yet: a statement brings those in.'),
          if (!busy) ...[const SizedBox(height: 16), Btn('Done', () => Navigator.pop(context), primary: true, wide: true)],
        ],
      );
    }
    final mine = {for (final a in b.myAccounts) bankOfAccount(a)?.name ?? a}, all = {for (final x in banks) x.name}, shown = q.isEmpty ? mine.take(8) : all.followedBy(mine).toSet().where((a) => a.toLowerCase().contains(q)).take(12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop('Which bank is ${widget.name}?', above: '${many(widget.count, 'message')} in your SMS'),
        const SizedBox(height: 8),
        const Txt.quiet('Sorted has not opened these messages. Once you name the bank, it reads those of the last 90 days and new ones, and drops login codes.'),
        const SizedBox(height: 6),
        Field(text: text, hint: 'Type the name of the bank', changed: (_) => setState(() {}), max: 40),
        if (shown.isNotEmpty || t.length > 1)
          Pills([
          for (final a in shown) Pill(a, () => _add(a), lead: BankMark(a, size: 26)),
          if (t.length > 1 && !shown.any((a) => a.toLowerCase() == q)) Pill('Add “$t”', () => _add(t), icon: Ico.plus),
        ]),
        const Note('A sender can be anyone. Only name it when you know that your bank writes under this name.', line: 'Not sure?', inset: 4),
        const SizedBox(height: 14),
        Btn('It is not my bank', () {
          final no = [..._notBanks(b), widget.name];
          app.device.pref('notBanks', no.sublist(no.length > 120 ? no.length - 120 : 0));
          Navigator.pop(context);
        }, wide: true),
      ],
    );
  }
}

/// Every sender of the last months that is no person and no bank the app knows, for when your bank is missing.
void openSenders(BuildContext context) => openSheet(context, (_) => const [_Senders()]);

class _Senders extends StatefulWidget {
  const _Senders();
  @override
  State<_Senders> createState() => _SendersState();
}

class _SendersState extends State<_Senders> {
  List<(String, int)>? list;
  @override
  void initState() {
    super.initState();
    context.act.device.ask('senders').then((s) {
      final m = s is String ? jsonDecode(s) as Json : const <String, dynamic>{};
      if (!mounted) return;
      final l = sorted([for (final e in m.entries) (e.key, e.value as int)], (a, b) {
        final c = (maybeBank.hasMatch(b.$1) ? 1 : 0) - (maybeBank.hasMatch(a.$1) ? 1 : 0);
        return c != 0 ? c : b.$2.compareTo(a.$2);
      });
      setState(() => list = l);
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetTop('Find your bank’s sender name', above: 'Who wrote to you in the last 90 days'),
      const Padding(padding: EdgeInsets.only(top: 8), child: Txt.quiet('Tap the name your bank uses in its SMS. You see it at the top of the message in your SMS app.')),
      Panel(
        child: list == null
            ? const Nothing(Ico.msg, 'One moment', '')
            : list!.isEmpty
            ? const Nothing(Ico.msg, 'No other senders', 'Sorted knows all the banks that wrote to you, or bank SMS is off.')
            : Column(children: [for (final (n, c) in list!.take(60)) Line(lead: Badge(Ico.msg, context.look.primary), title: n, detail: many(c, 'message'), onTap: () => openSender(context, n, c))]),
      ),
    ],
  );
}
