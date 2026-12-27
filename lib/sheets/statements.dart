import '../app.dart';
import '../book.dart';
import '../core/banks.dart' show banks;
import '../core/imports.dart' show Import, statementId;
import '../core/json.dart';
import '../core/ledger.dart' show keyOf;
import '../core/statement.dart' show Statement, Row;
import '../core/tables.dart' show StatementProblem;
import '../core/wording.dart' show readWording;
import '../device/device.dart' show Picked;
import '../device/statements.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart' hide Row;
import '../ui.dart' as ui show Row;
import '../words.dart';
import 'payment.dart' show openPayment;
import 'sheet.dart';

// Adding bank and credit card statements: pick, unlock, check, add.

/// Lets you pick statements and goes through them one by one.
Future<void> openStatements(BuildContext context) async {
  // The button can be gone by the time the file is picked and the data is made, so work from the page that stays.
  final d = context.act.device, page = Navigator.of(context).context;
  List<Picked> files;
  try {
    files = await d.pickStatements();
  } catch (_) {
    files = const [];
  }
  if (files.isEmpty) return;
  if (d.history == null) await d.startFresh();
  if (page.mounted) await openSheet(page, (_) => [_Statements(files)]);
}

const _privacy = 'Statements are read on this device. The file and its password are not kept or sent anywhere.';

/// Says what statements are for, with the button that adds them.
class StatementsPanel extends StatelessWidget {
  const StatementsPanel({super.key});
  @override
  Widget build(BuildContext context) => Panel(
    pad: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ui.Row(children: [Badge(Ico.list, context.look.primary), const SizedBox(width: 13), const Expanded(child: Txt('Add your statements', size: 19, weight: 600))]),
        const SizedBox(height: 8),
        const Txt.quiet('Your past payments and exact totals, from the statements of your banks and credit cards. PDF, Excel and CSV work.', size: 15),
        Pills([Btn('Choose statements', () => openStatements(context), primary: true)]),
        const Note(_privacy, line: 'What happens with the file'),
      ],
    ),
  );
}

class _Statements extends StatefulWidget {
  const _Statements(this.files);
  final List<Picked> files;
  @override
  State<_Statements> createState() => _StatementsState();
}

class _StatementsState extends State<_Statements> {
  final password = TextEditingController(), find = TextEditingController(), _worked = <String>[];
  int i = 0;
  bool busy = true, locked = false, other = false;
  String wrong = '', account = '';
  Statement? s;
  Import? done;

  /// Alerts that were on a statement already before this one was added.
  int matched = 0;
  Picked get file => widget.files[i];
  bool get last => i == widget.files.length - 1;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    password.dispose();
    find.dispose();
    super.dispose();
  }

  void _work() => setState(() {
    busy = true;
    wrong = '';
  });

  Future<void> _read() async {
    _work();
    final today = context.act.book.today, typed = password.text;
    // Statements of one bank mostly share a password.
    StatementProblem? problem;
    for (final p in locked ? [typed] : ['', ..._worked]) {
      try {
        final r = await readStatement(file.bytes, p, today);
        if (!mounted) return;
        if (p.isNotEmpty && !_worked.contains(p)) _worked.add(p);
        setState(() {
          s = r;
          busy = locked = false;
          account = _guess(r);
        });
        return;
      } on StatementProblem catch (e) {
        problem = e;
        if (!e.locked) break;
      } catch (_) {
        problem = const StatementProblem('This file could not be read. Try the same statement as Excel or CSV.');
        break;
      }
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      wrong = problem!.locked && !locked ? '' : problem.text;
      locked = problem.locked;
    });
  }

  bool _isCard(String a) => a.toLowerCase().contains('card');

  /// Your accounts of the same kind as the statement.
  List<Json> get _known => [for (final a in context.act.book.section('accounts')) if (a['name'] != 'Cash' && _isCard(str(a, 'name')) == s!.card) a];

  String _guess(Statement r) {
    s = r;
    final same = _known.where((a) => r.last4.isNotEmpty && str(a, 'last4') == r.last4).firstOrNull;
    if (same != null) return str(same, 'name');
    final name = r.bank == null ? '' : r.card ? r.bank!.card : r.bank!.name;
    if (name.isEmpty) return '';
    // A second account at the same bank gets its number in the name.
    final taken = _known.where((a) => a['name'] == name && str(a, 'last4').isNotEmpty).firstOrNull;
    return taken != null && r.last4.isNotEmpty ? '$name ${r.last4}' : name;
  }

  int get _alerts => (map(context.act.device.state, 'dup') ?? const {}).length;

  Future<void> _add() async {
    final before = _alerts;
    _work();
    Import? r;
    try {
      r = await context.act.device.addStatement(s!, account, s!.card);
    } catch (_) {
      r = null;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      done = r;
      if (r == null) wrong = 'That could not be saved. Nothing was added. Try again.';
      matched = _alerts - before;
    });
  }

  void _next() {
    if (last) return Navigator.pop(context);
    i++;
    s = null;
    done = null;
    account = '';
    locked = other = false;
    password.clear();
    find.clear();
    _read();
  }

  Future<void> _undo() async {
    setState(() => busy = true);
    final ok = await context.act.device.undoStatement(done!);
    if (!mounted) return;
    if (ok) return _next();
    setState(() {
      busy = false;
      wrong = 'That could not be undone. Try again.';
    });
  }

  String get _above => widget.files.length > 1 ? '${i + 1} of ${widget.files.length} · ${file.name}' : file.name;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ...done != null
          ? _result(context)
          : busy
          ? [SheetTop(s == null ? 'Reading the statement' : 'Adding the payments', above: _above), const Nothing(Ico.list, 'One moment', '')]
          : s != null
          ? _check(context)
          : locked
          ? _lock(context)
          : [SheetTop('This one did not work', above: _above), const SizedBox(height: 12), Txt(wrong, size: 15), Two(Btn(last ? 'Close' : 'Next statement', _next, wide: true), Btn('Try again', _read, wide: true))],
    ],
  );

  List<Widget> _lock(BuildContext context) => [
    SheetTop('This statement has a password', above: _above),
    Field(label: 'Password', text: password, focus: true, done: _read),
    const Note('The email that brought the statement says what it is. It is often part of your name with your birth date, or your customer number.', line: 'Where to find it', inset: 4),
    if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: context.look.warn)),
    Two(Btn(last ? 'Cancel' : 'Skip', _next, wide: true), Btn('Open', _read, primary: true, wide: true)),
  ];

  List<Widget> _check(BuildContext context) {
    final r = s!, l = context.look, kind = r.card ? 'card' : 'account', doubts = r.doubts, t = find.text.trim().toLowerCase();
    final all = {for (final b in banks) r.card ? b.card : b.name}, mine = {if (account.isNotEmpty) account, for (final a in _known) str(a, 'name'), for (final a in context.app.book.myAccounts) if (_isCard(a) == r.card) a};
    final fits = r.checked && doubts.isEmpty;
    void pick(String a) => setState(() {
      account = a;
      other = false;
    });
    return [
      SheetTop('Check the statement', above: _above),
      const SizedBox(height: 10),
      Facts([
        Fact('Period', '${dayMon(r.from)} to ${dayMonYear(r.to)}'),
        Fact(r.card ? 'Spent' : 'Money out', r0(r.out), detail: many(r.rows.where((x) => x.out!).length, 'payment')),
        Fact(r.card ? 'Paid and refunded' : 'Money in', r0(r.into), detail: many(r.rows.where((x) => !x.out!).length, 'payment')),
        if (!r.card && r.closing != null) Fact('Balance at the end', r0(r.closing!)),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: ui.Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Sign(fits ? Ico.ok : Ico.alert, color: fits ? l.good : l.warn),
            const SizedBox(width: 10),
            Expanded(
              child: Txt(
                fits
                    ? r.card ? 'The payments add up to the totals on the statement.' : 'The payments add up to the balances on the statement.'
                    : doubts.isEmpty
                    ? 'This statement has no totals to check against. Compare the figures above with the statement.'
                    : '${many(doubts.length, 'line does', 'lines do')} not fit the balances. Check ${doubts.length == 1 ? 'it' : 'them'} below.',
                size: 15,
              ),
            ),
          ],
        ),
      ),
      if (doubts.isNotEmpty) Panel(title: 'To check', right: const Txt.quiet('tap to switch in and out'), child: Column(children: [for (final x in doubts.take(30)) _line(context, x, () => setState(() => x.out = !x.out!))])),
      Padding(padding: const EdgeInsets.only(top: 18), child: Txt('Which $kind is it?', weight: 550)),
      Pills([for (final a in mine) Pill(a, () => pick(a), on: a == account), Pill('Another', () => setState(() => other = !other), icon: Ico.search)]),
      if (other) ...[
        const SizedBox(height: 10),
        Field(text: find, hint: 'Find a bank, or type a name of your own', max: 40, changed: (_) => setState(() {})),
        Pills([
          for (final a in all.where((a) => !mine.contains(a) && a.toLowerCase().contains(t)).take(t.isEmpty ? 8 : 12)) Pill(a, () => pick(a)),
          if (t.length > 1 && !all.any((a) => a.toLowerCase() == t)) Pill('Add “${_named(find.text.trim())}”', () => pick(_named(find.text.trim())), icon: Ico.plus),
        ]),
      ],
      Fold('Payments read', right: '${r.rows.length}', pad: false, [
        for (final x in r.rows.take(_most)) _line(context, x),
        if (r.rows.length > _most) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 14), child: Txt.quiet('and ${r.rows.length - _most} more')),
      ]),
      const Note(_privacy, line: 'What happens with the file', inset: 4),
      if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
      Two(Btn(last ? 'Cancel' : 'Skip', _next, wide: true), Btn('Add payments', account.isEmpty ? null : _add, primary: true, wide: true)),
    ];
  }

  static const _most = 40;

  /// Cards are told from banks by their name, so a card's own name says that it is one.
  String _named(String a) => s!.card && !_isCard(a) ? '$a card' : a;

  Widget _line(BuildContext context, Row x, [VoidCallback? tap]) => Line(
    lead: Badge(x.out! ? Ico.up : Ico.down, x.out! ? context.look.quiet : context.look.good, size: 34),
    title: readWording(x.text, out: x.out!, card: s!.card, names: s!.names).payee,
    detail: dayMonYear(x.day),
    value: '${x.out! ? '' : '+'}${rs(x.paise)}',
    valueColor: x.out! ? null : context.look.good,
    onTap: tap,
  );

  List<Widget> _result(BuildContext context) {
    final r = done!, b = context.app.book, d = context.act.device, l = context.look, by = <String, List<Entry>>{};
    for (final e in b.all) {
      if (e.id.startsWith('h:$statementId') && e.account == account && e.category == loose && e.counts && e.day.compareTo(s!.from) >= 0 && e.day.compareTo(s!.to) <= 0) (by[keyOf(e.was)] ??= []).add(e);
    }
    int sum(List<Entry> x) => x.fold(0, (t, e) => t + e.mine);
    final big = sorted(by.values, (x, y) => sum(y) - sum(x)).take(5).toList();
    return [
      SheetTop(r.added == 0 ? 'Nothing new in it' : '${many(r.added, 'payment')} added', above: account, lead: Badge(Ico.ok, l.good)),
      const SizedBox(height: 10),
      Facts([
        Fact('Statements are in up to', dayMonYear('${b.through[account] ?? s!.to}')),
        if (r.known > 0) Fact('Already here', '${r.known}', detail: 'Not added a second time'),
        if (matched > 0) Fact('Seen in alerts before', '$matched', detail: 'Counted once, with your categories'),
      ]),
      if (r.pay > 0 && b.inHand == 0)
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Txt('Is ${r0(r.pay * 100)} your take-home pay?', weight: 550), const Txt.quiet('It came in as salary. With it the app can plan your month.'), Pills([Btn('Yes, use it', () => d.pref('inHand', plain(r.pay)), primary: true)])],
          ),
        ),
      if (big.isNotEmpty)
        Panel(
          title: 'Biggest without a category',
          child: Column(children: [for (final x in big) Line(lead: Badge(null, l.primary, letter: x.first.payee.isEmpty ? '?' : x.first.payee[0].toUpperCase()), title: x.first.payee, detail: many(x.length, 'payment'), value: r0(sum(x)), onTap: () => openPayment(context, x.first))]),
        ),
      if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
      if (busy) const Txt.quiet('One moment') else Two(r.added == 0 ? const SizedBox() : Btn('Undo', _undo, wide: true), Btn(last ? 'Done' : 'Next statement', _next, primary: true, wide: true)),
    ];
  }
}
