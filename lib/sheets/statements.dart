import 'dart:math' show max;

import 'package:flutter/foundation.dart';

import '../app.dart';
import '../book.dart';
import '../core/banks.dart' show banks;
import '../core/imports.dart' show Import, statementId;
import '../core/holdings.dart' show groupNames;
import '../core/invest.dart';
import '../core/json.dart';
import '../core/ledger.dart' show keyOf;
import '../core/statement.dart' show Statement, Row;
import '../core/tables.dart' show StatementProblem, isPdf;
import '../core/wording.dart' show readWording;
import '../device/device.dart' show Picked;
import '../device/ocr.dart' show isPicture;
import '../device/statements.dart';
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../ui.dart' hide Row;
import '../ui.dart' as ui show Row;
import '../words.dart';
import 'columns.dart';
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
  if (files.isNotEmpty && page.mounted) await openStatementFiles(page, files);
}

/// Goes through statements that are here already, such as those another app shared.
Future<void> openStatementFiles(BuildContext page, List<Picked> files) async {
  final d = page.act.device;
  if (d.history == null) await d.startFresh();
  if (page.mounted) await openSheet(page, (_) => [_Statements(files)]);
}

/// Android's file picker takes one file on a tap.
const severalFiles = 'For several files, touch and hold the first one.';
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
        const Txt.quiet('Your past payments and exact totals, from the statements of your banks and credit cards. PDF, Excel and CSV work, and on Android scans and photos too. You can choose several files at once. Reports of your investments go in here too.', size: 15),
        Pills([Btn('Choose statements', () => openStatements(context), primary: true)]),
        if (context.act.device.captures) const Note(severalFiles),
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

/// One chosen file, on its way from the picker to your data.
class _File {
  _File(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
  bool read = false, locked = false;

  /// You looked at the lines that do not fit and found them right.
  bool seen = false;
  String wrong = '', account = '', password = '';

  /// Its columns can be matched by hand.
  late final bool table = !isPdf(bytes) && !isPicture(bytes);

  /// Read from pictures of the pages.
  bool scanned = false;
  Statement? s;

  /// A report on investments, instead of payments.
  Report? report;

  /// Rupees for a dollar, as typed.
  late final rate = TextEditingController(text: numberText(report?.rate ?? 0));
  String year = '';
  bool get toCheck => s != null && s!.doubts.isNotEmpty && !seen;
  bool get ready => (s != null || report != null) && account.isNotEmpty && !toCheck;
}

typedef _Done = ({Statement? s, Report? report, String account, Import r});

class _StatementsState extends State<_Statements> {
  final password = TextEditingController(), find = TextEditingController(), _worked = <String>[];
  late final files = [for (final f in widget.files) _File(f.name, f.bytes)];

  /// The file on the screen. Null shows the list of all files.
  _File? shown;
  final done = <_Done>[];
  bool other = false, reading = false, result = false;
  String busy = '', wrong = '';

  /// Alerts that were on a statement already before these were added.
  int matched = 0;

  @override
  void initState() {
    super.initState();
    if (files.length == 1) shown = files.single;
    _readAll();
  }

  @override
  void dispose() {
    password.dispose();
    find.dispose();
    super.dispose();
  }

  /// Reads one file after the other, so that a phone does not hold them all in memory twice.
  Future<void> _readAll() async {
    if (reading) return;
    reading = true;
    while (mounted) {
      final f = files.where((f) => !f.read).firstOrNull;
      if (f == null) break;
      await _read(f, ['', ..._worked]);
    }
    reading = false;
    if (mounted) setState(() {});
  }

  /// Tries the passwords in turn. True when the file could be opened.
  Future<bool> _read(_File f, List<String> passwords) async {
    final today = context.act.book.today;
    StatementProblem? problem;
    for (final p in passwords) {
      try {
        final r = await readFile(f.bytes, p, today, name: f.name, maps: savedColumns(context));
        if (!mounted) return false;
        f.password = p;
        if (p.isNotEmpty && !_worked.contains(p)) _worked.add(p);
        setState(() {
          f.s = r.statement;
          f.report = r.report;
          f.scanned = r.scanned;
          f.year = r.report?.results.firstOrNull?.year ?? '';
          f.read = true;
          f.locked = false;
          f.wrong = '';
          f.account = r.report?.source ?? _guess(f);
        });
        return true;
      } on StatementProblem catch (e) {
        problem = e;
        if (!e.locked) break;
      } catch (_) {
        problem = const StatementProblem('This file could not be read. Try the same statement as Excel or CSV.');
        break;
      }
    }
    if (!mounted) return false;
    setState(() {
      f.read = true;
      f.locked = problem!.locked;
      f.wrong = problem.text;
    });
    return false;
  }

  /// Opens a locked file with what was typed, and then the other locked ones, because statements of one bank mostly share a password.
  Future<void> _unlock(_File f) async {
    final p = password.text;
    if (p.isEmpty) return;
    setState(() => busy = 'Reading the statement');
    final ok = await _read(f, [p]);
    if (ok) {
      password.clear();
      for (final x in files.where((x) => x.locked).toList()) {
        if (!mounted) return;
        await _read(x, [p]);
        // It is not this file's password. Nobody typed it for this file, so it is no mistake.
        if (x.locked) x.wrong = '';
      }
    }
    if (mounted) setState(() => busy = '');
  }

  /// Lets you say what the columns are, and reads the file again.
  Future<void> _match(_File f) async {
    List<List<String>> rows;
    try {
      rows = await readRows(f.bytes, f.password);
    } catch (_) {
      rows = const [];
    }
    if (!mounted || rows.length < 2) return;
    final m = await openColumns(context, f.name, rows);
    if (!mounted || m == null) return;
    f
      ..s = null
      ..report = null
      ..seen = false;
    await _read(f, [f.password]);
  }

  Future<void> _more() async {
    List<Picked> more;
    try {
      more = await context.act.device.pickStatements();
    } catch (_) {
      more = const [];
    }
    if (!mounted || more.isEmpty) return;
    setState(() {
      for (final f in more) {
        if (!files.any((x) => listEquals(x.bytes, f.bytes))) files.add(_File(f.name, f.bytes));
      }
      _toList();
      result = false;
    });
    await _readAll();
  }

  void _toList() {
    shown = null;
    other = false;
    wrong = '';
    password.clear();
    find.clear();
  }

  void _remove(_File f) {
    if (files.length == 1) return Navigator.pop(context);
    setState(() {
      files.remove(f);
      _toList();
    });
  }

  bool _isCard(String a) => a.toLowerCase().contains('card');

  /// Your accounts of the same kind as the statement, with those of the other files.
  List<({String name, String last4})> _known(_File f) => [
    for (final a in context.act.book.section('accounts')) if (a['name'] != 'Cash' && _isCard(str(a, 'name')) == f.s!.card) (name: str(a, 'name'), last4: context.act.book.digitsOf(str(a, 'name'))),
    for (final x in files) if (x != f && x.s?.card == f.s!.card && x.account.isNotEmpty) (name: x.account, last4: x.s!.last4),
  ];

  String _guess(_File f) {
    final r = f.s!, known = _known(f), name = r.bank == null ? '' : r.card ? r.bank!.card : r.bank!.name;
    // Accounts at two banks can end in the same digits.
    final same = known.where((a) => r.last4.isNotEmpty && a.last4 == r.last4 && (r.bank == null || a.name.startsWith(name) || r.bank!.said.hasMatch(a.name))).firstOrNull;
    if (same != null) return same.name;
    // A second account at the same bank gets its number in the name.
    return name.isNotEmpty && r.last4.isNotEmpty && known.any((a) => a.name == name && a.last4.isNotEmpty) ? '$name ${r.last4}' : name;
  }

  int get _alerts => (map(context.act.device.state, 'dup') ?? const {}).length;

  Future<void> _add(List<_File> those) async {
    final before = _alerts, d = context.act.device;
    // Oldest first, as if they had been added month by month.
    final list = sorted(those, (a, b) => (a.s?.from ?? a.report!.day).compareTo(b.s?.from ?? b.report!.day));
    done.clear();
    wrong = '';
    for (final (i, f) in list.indexed) {
      setState(() => busy = list.length == 1 ? list.single.s == null ? 'Adding your investments' : 'Adding the payments' : 'Adding ${i + 1} of ${list.length}');
      Import? r;
      try {
        r = f.s == null ? await d.addReport(f.report!, f.account, year: f.year) : await d.addStatement(f.s!, f.account, f.s!.card);
      } catch (_) {
        r = null;
      }
      if (!mounted) return;
      if (r == null) {
        wrong = done.isEmpty ? 'That could not be saved. Nothing was added. Try again.' : '${f.name} and those after it could not be saved. Try them again.';
        break;
      }
      done.add((s: f.s, report: f.report, account: f.account, r: r));
      files.remove(f);
    }
    setState(() {
      busy = '';
      matched = _alerts - before;
      result = done.isNotEmpty;
      if (result) shown = null;
    });
  }

  Future<void> _undo() async {
    final d = context.act.device, nav = Navigator.of(context);
    setState(() => busy = 'Taking them out');
    // Last one first, so that each account gets back what it had.
    while (done.isNotEmpty) {
      if (!await d.undoStatement(done.last.r)) break;
      done.removeLast();
    }
    if (!mounted) return;
    if (done.isEmpty) return nav.pop();
    setState(() {
      busy = '';
      wrong = 'That could not be undone. Try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final f = shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: busy.isNotEmpty
          ? _wait(busy)
          : result
          ? _result(context)
          : f == null
          ? _list(context)
          : !f.read
          ? _wait('Reading the statement')
          : f.report != null
          ? _checkReport(context, f)
          : f.s != null
          ? _check(context, f)
          : f.locked
          ? _lock(context, f)
          : [SheetTop('This one did not work', above: f.name), const SizedBox(height: 12), Txt(f.wrong, size: 15), if (f.table && f.wrong != tradebook.text) ...[const Note('If it is the right file, show Sorted which column has the date and which the amount.', line: 'It is the right file', inset: 4), Pills([Btn('Match the columns', () => _match(f), icon: Ico.list)])], Two(files.length > 1 ? Btn('Back', () => setState(_toList), wide: true) : Btn('Choose another', _more, wide: true), Btn(files.length > 1 ? 'Leave it out' : 'Close', () => _remove(f), wide: true))],
    );
  }

  List<Widget> _wait(String title) => [SheetTop(title), const Nothing(Ico.list, 'One moment', '')];

  /// All chosen files, each with what it still needs.
  List<Widget> _list(BuildContext context) {
    final l = context.look, ready = [for (final f in files) if (f.ready) f], rest = files.length - ready.length, still = files.where((f) => !f.read).length;
    return [
      SheetTop('Your statements', above: still > 0 ? 'Reading, $still to go' : many(files.length, 'file')),
      Panel(
        child: Column(
          children: [
            for (final f in files)
              () {
                final s = f.s, need = !f.read
                    ? 'Waiting to be read'
                    : f.locked
                    ? 'Needs its password'
                    : s == null && f.report == null
                    ? 'Could not be read'
                    : f.account.isEmpty
                    ? s == null ? 'Choose the broker' : 'Choose the account'
                    : f.toCheck
                    ? '${many(s!.doubts.length, 'line')} to check'
                    : '';
                return Line(
                  lead: need.isEmpty ? (s == null ? Badge(Ico.up, l.hue('teal'), size: 38) : BankMark(f.account, size: 38)) : Badge(f.locked ? Ico.shield : f.read ? Ico.alert : Ico.list, f.read ? l.warn : l.quiet, size: 38),
                  title: f.account.isEmpty ? f.name : f.account,
                  detail: need.isNotEmpty ? need : s == null ? '${f.report!.holdings.isEmpty ? 'Profits to' : 'Investments on'} ${dayMonYear(f.report!.day)}' : '${dayMon(s.from)} to ${dayMonYear(s.to)}',
                  detailColor: need.isNotEmpty && f.read ? l.warn : null,
                  value: need.isEmpty ? '${s?.rows.length ?? max(f.report!.holdings.length, _trades(f.report!))}' : '',
                  onTap: f.read ? () => setState(() => shown = f) : null,
                );
              }(),
          ],
        ),
      ),
      if (ready.isNotEmpty && rest > 0 && still == 0) Note('${many(rest, 'file')} will wait here until you look at ${rest == 1 ? 'it' : 'them'}.', inset: 4),
      if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
      Two(Btn('More files', _more, wide: true, icon: Ico.plus), Btn(ready.length > 1 ? 'Add all ${ready.length}' : 'Add', ready.isEmpty || still > 0 ? null : () => _add(ready), primary: true, wide: true)),
    ];
  }

  List<Widget> _lock(BuildContext context, _File f) => [
    SheetTop('This statement has a password', above: f.name),
    Field(label: 'Password', text: password, focus: true, done: () => _unlock(f)),
    if (files.where((x) => x.locked).length > 1) const Note('It is tried on the other locked files too.', inset: 4),
    const Note('The email that brought the statement says what it is. It is often part of your name with your birth date, or your customer number. For a consolidated account statement of your investments it is your PAN in capital letters.', line: 'Where to find it', inset: 4),
    if (f.wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(f.wrong, size: 14, color: context.look.warn)),
    Two(files.length > 1 ? Btn('Back', () => setState(_toList), wide: true) : Btn('Cancel', () => Navigator.pop(context), wide: true), Btn('Open', () => _unlock(f), primary: true, wide: true)),
  ];

  List<Widget> _check(BuildContext context, _File f) {
    final r = f.s!, account = f.account, several = files.length > 1, l = context.look, kind = r.card ? 'card' : 'account', doubts = r.doubts, t = find.text.trim().toLowerCase();
    final all = {for (final b in banks) r.card ? b.card : b.name}, mine = {if (account.isNotEmpty) account, for (final a in _known(f)) a.name, for (final a in context.app.book.myAccounts) if (_isCard(a) == r.card) a};
    final fits = r.checked && doubts.isEmpty;
    void pick(String a) => setState(() {
      f.account = a;
      other = false;
    });
    return [
      SheetTop('Check the statement', above: f.name),
      const SizedBox(height: 10),
      Facts([
        Fact('Period', '${dayMon(r.from)} to ${dayMonYear(r.to)}'),
        Fact(r.card ? 'Spent' : 'Money out', r0(r.out), detail: many(r.rows.where((x) => x.out!).length, 'payment')),
        Fact(r.card ? 'Paid and refunded' : 'Money in', r0(r.into), detail: many(r.rows.where((x) => !x.out!).length, 'payment')),
        if (!r.card && r.closing != null) Fact('Balance at the end', r0(r.closing!)),
      ]),
      if (f.scanned) const Note('This file has pictures of the pages, so a digit can be read wrong. Look through what was read before you add it.', line: 'Read from pictures: check it', inset: 4),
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
      if (doubts.isNotEmpty) Panel(title: 'To check', right: const Txt.quiet('tap to switch in and out'), child: Column(children: [for (final x in doubts.take(30)) _line(context, f, x, () => setState(() => x.out = !x.out!))])),
      Padding(padding: const EdgeInsets.only(top: 18), child: Txt('Which $kind is it?', weight: 550)),
      Pills([for (final a in mine) Pill(a, () => pick(a), on: a == account, lead: BankMark(a, size: 28)), Pill('Another', () => setState(() => other = !other), icon: Ico.search)]),
      if (other) ...[
        const SizedBox(height: 10),
        Field(text: find, hint: 'Find a bank, or type a name of your own', max: 40, changed: (_) => setState(() {})),
        Pills([
          for (final a in all.where((a) => !mine.contains(a) && a.toLowerCase().contains(t)).take(t.isEmpty ? 8 : 12)) Pill(a, () => pick(a), lead: BankMark(a, size: 28)),
          if (t.length > 1 && !all.any((a) => a.toLowerCase() == t)) Pill('Add “${_named(f, find.text.trim())}”', () => pick(_named(f, find.text.trim())), icon: Ico.plus),
        ]),
      ],
      Fold('Payments read', right: '${r.rows.length}', pad: false, [
        for (final x in r.rows.take(_most)) _line(context, f, x),
        if (f.table) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Link('Something is in the wrong place', () => _match(f))),
        if (r.rows.length > _most) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 14), child: Txt.quiet('and ${r.rows.length - _most} more')),
      ]),
      const Note(_privacy, line: 'What happens with the file', inset: 4),
      if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
      if (several)
        Link('Leave this file out', () => _remove(f), middle: true)
      else
        Pills([Btn('Add more files', _more, icon: Ico.plus)]),
      if (several)
        Two(Btn('Back', () => setState(_toList), wide: true), Btn('Looks right', account.isEmpty ? null : () => setState(() {
          f.seen = true;
          _toList();
        }), primary: true, wide: true))
      else
        Two(Btn('Cancel', () => Navigator.pop(context), wide: true), Btn('Add payments', account.isEmpty ? null : () => _add([f]), primary: true, wide: true)),
    ];
  }

  int _trades(Report r) => r.results.fold(0, (t, x) => t + x.trades);

  /// What a report on investments says, before it is added.
  List<Widget> _checkReport(BuildContext context, _File f) {
    final r = f.report!, l = context.look, b = context.app.book, by = <String, List<Holding>>{}, several = files.length > 1, unknown = r.holdings.where((h) => h.invested == null).length, t = find.text.trim();
    for (final h in r.holdings) {
      (by[groupNames[h.asset]!] ??= []).add(h);
    }
    final gains = <Gain, double>{}, charges = r.results.fold(0.0, (t, x) => t + x.charges);
    for (final x in r.results) {
      gains[x.gain] = (gains[x.gain] ?? 0) + x.profit;
    }
    void pick(String a) => setState(() {
      f.account = a;
      other = false;
    });
    final mine = {if (r.source.isNotEmpty) r.source, if (f.account.isNotEmpty) f.account, for (final h in b.section('holdings')) if (str(h, 'source').isNotEmpty && h['source'] != cas && h['source'] != fundCas) str(h, 'source'), ...brokers.take(6)};
    final y = int.parse(b.today.substring(0, 4)) - (b.today.substring(5, 7).compareTo('04') < 0 ? 1 : 0);
    return [
      SheetTop(r.source == ais ? 'Check your income' : r.holdings.isEmpty ? 'Check your profits' : 'Check your investments', above: f.name),
      const SizedBox(height: 10),
      Facts([
        if (r.holdings.isNotEmpty) ...[
          Fact('Worth', r0(r.value * 100), detail: 'on ${dayMonYear(r.day)}'),
          for (final x in by.entries) Fact(x.key, r0(x.value.fold(0.0, (t, h) => t + h.value) * 100), detail: many(x.value.length, 'investment')),
        ],
        if (r.results.isNotEmpty) ...[
          Fact(r.source == ais ? 'Income up to' : 'Profits up to', dayMonYear(r.day), detail: r.yearSaid ? '' : 'The report has no dates'),
          for (final x in gains.entries) Fact(gainNames[x.key]!, '${x.value < 0 ? '' : '+'}${r0(x.value * 100)}', color: x.value < 0 ? l.bad : null),
          if (charges > 0) Fact('Charges and taxes', r0(-charges * 100)),
        ],
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: ui.Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Sign(r.checked ? Ico.ok : Ico.alert, color: r.checked ? l.good : l.warn),
            const SizedBox(width: 10),
            Expanded(child: Txt(r.checked ? 'This adds up to the total in the report.' : 'No matching total was found in the report. Compare the figures above with it.', size: 15)),
          ],
        ),
      ),
      if (f.scanned) const Note('This file has pictures of the pages, so a digit can be read wrong. Look through what was read before you add it.', line: 'Read from pictures: check it', inset: 4),
      if (r.rate != null) ...[
        const SizedBox(height: 14),
        Field(label: 'Rupees for a dollar', text: f.rate, number: true, changed: (v) {
          final x = amountOf(v);
          if (x != null && x > 20 && x < 500) setState(() => f.report = r.at(x));
        }),
        const Note('The report is in dollars, and this rate is a guess. Type the one of today, and the figures above follow.', line: 'Where the rate comes from', inset: 4),
      ],
      if (r.source == epf) const Note('Your part and your employer’s part, with interest. The pension part is left out, because it only counts towards a monthly pension.', line: 'What is counted', inset: 4),
      if (r.source == ais) const Note('Interest and dividends that banks and companies reported to the tax office. They go into the tax estimate, and take the place of dividends from broker reports of the same year.', line: 'What is counted', inset: 4),
      if (unknown > 0 && r.isCas) const Note('Statements of CDSL and NSDL do not say what you paid for shares. Add the holdings report of your broker too, and the gain shows as well.', line: 'What you paid is partly missing', inset: 4),
      if (r.guessed) const Note('Some profits were sorted into equity or other funds, or into short or long term, by their name or without dates. This changes the tax estimate, not the totals.', line: 'How the kinds of profit were told apart', inset: 4),
      if (!r.named) ...[
        const Padding(padding: EdgeInsets.only(top: 18), child: Txt('Whose report is it?', weight: 550)),
        Pills([for (final a in mine) Pill(a, () => pick(a), on: a == f.account), Pill('Another', () => setState(() => other = !other), icon: Ico.search)]),
        if (other) ...[
          const SizedBox(height: 10),
          Field(text: find, hint: 'Find a broker, or type its name', max: 30, changed: (_) => setState(() {})),
          Pills([
            for (final a in brokers.where((a) => !mine.contains(a) && a.toLowerCase().contains(t.toLowerCase())).take(12)) Pill(a, () => pick(a)),
            if (t.length > 1 && !brokers.any((a) => a.toLowerCase() == t.toLowerCase())) Pill('Add “$t”', () => pick(t.replaceAll(RegExp('[()]'), '')), icon: Ico.plus),
          ]),
        ],
      ],
      if (!r.yearSaid && r.results.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.only(top: 18), child: Txt('Which financial year?', weight: 550)),
        Pills([for (final v in [y, y - 1, y - 2]) Pill('$v-${two((v + 1) % 100)}', () => setState(() => f.year = '$v-${two((v + 1) % 100)}'), on: f.year.startsWith('$v'))]),
      ],
      if (r.holdings.isNotEmpty)
        Fold('What was read', right: '${r.holdings.length}', [
          Facts([for (final h in sorted(r.holdings, (a, b) => b.value.compareTo(a.value)).take(_most)) Fact(h.name, r0(h.value * 100), detail: h.units == 0 ? h.type : '${unitsText(h.units)} ${h.asset == funds ? 'units' : 'held'}')]),
          if (f.table) Link('Something is in the wrong place', () => _match(f)),
          if (r.holdings.length > _most) Txt.quiet('and ${r.holdings.length - _most} more'),
        ]),
      const Note(_privacy, line: 'What happens with the file', inset: 4),
      if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
      if (several) Link('Leave this file out', () => _remove(f), middle: true) else Pills([Btn('Add more files', _more, icon: Ico.plus)]),
      if (several)
        Two(Btn('Back', () => setState(_toList), wide: true), Btn('Looks right', f.account.isEmpty ? null : () => setState(_toList), primary: true, wide: true))
      else
        Two(Btn('Cancel', () => Navigator.pop(context), wide: true), Btn('Add investments', f.account.isEmpty ? null : () => _add([f]), primary: true, wide: true)),
    ];
  }

  static const _most = 40;

  /// Cards are told from banks by their name, so a card's own name says that it is one.
  String _named(_File f, String a) => f.s!.card && !_isCard(a) ? '$a card' : a;

  Widget _line(BuildContext context, _File f, Row x, [VoidCallback? tap]) => Line(
    lead: Badge(x.out! ? Ico.up : Ico.down, x.out! ? context.look.quiet : context.look.good, size: 34),
    title: readWording(x.text, out: x.out!, card: f.s!.card, names: f.s!.names).payee,
    detail: dayMonYear(x.day),
    value: '${x.out! ? '' : '+'}${rs(x.paise)}',
    valueColor: x.out! ? null : context.look.good,
    onTap: tap,
  );

  List<Widget> _result(BuildContext context) {
    final l = context.look, added = done.where((x) => x.s != null).toList(), reports = done.where((x) => x.report != null).toList(), w = context.app.book.worth;
    return [
      if (reports.isNotEmpty) ...[
        SheetTop('Investments added', above: reports.map((x) => x.account).toSet().join(', '), lead: Badge(Ico.ok, l.good)),
        const SizedBox(height: 10),
        Facts([
          if (w.groups.isNotEmpty) Fact('All your investments', r0(w.invested)),
          for (final x in reports) if (x.report!.holdings.isNotEmpty) Fact(x.account, many(x.report!.holdings.length, 'investment'), detail: 'on ${dayMonYear(x.report!.day)}'),
          for (final x in reports) if (x.report!.results.isNotEmpty) Fact('Profit ${x.report!.results.first.year}, before charges', r0(x.report!.results.fold(0.0, (t, y) => t + y.profit) * 100), detail: x.account),
        ]),
        const Note('Adding a newer report of the same place replaces the older one. What stands in several reports counts once.', line: 'How reports go together', inset: 4),
      ],
      if (added.isNotEmpty) ..._payments(context, added),
      ..._last(context),
    ];
  }

  List<Widget> _payments(BuildContext context, List<_Done> done) {
    final b = context.app.book, d = context.act.device, l = context.look, by = <String, List<Entry>>{}, names = {for (final x in done) x.account};
    for (final e in b.all) {
      if (e.id.startsWith('h:$statementId') && e.category == loose && e.counts && done.any((x) => x.account == e.account && e.day.compareTo(x.s!.from) >= 0 && e.day.compareTo(x.s!.to) <= 0)) (by[keyOf(e.was)] ??= []).add(e);
    }
    int sum(List<Entry> x) => x.fold(0, (t, e) => t + e.mine);
    final big = sorted(by.values, (x, y) => sum(y) - sum(x)).take(5).toList();
    final added = done.fold(0, (t, x) => t + x.r.added), known = done.fold(0, (t, x) => t + x.r.known), pay = sorted([for (final x in done) if (x.r.pay > 0) x], (x, y) => y.s!.to.compareTo(x.s!.to)).firstOrNull?.r.pay ?? 0;
    return [
      SheetTop(added == 0 ? 'Nothing new in ${done.length == 1 ? 'it' : 'them'}' : '${many(added, 'payment')} added', above: done.length == 1 ? done.single.account : 'From ${done.length} statements', lead: Badge(Ico.ok, l.good)),
      const SizedBox(height: 10),
      Facts([
        for (final a in names) Fact(names.length == 1 ? 'Statements are in up to' : a, '${names.length == 1 ? '' : 'to '}${dayMonYear('${b.through[a] ?? done.lastWhere((x) => x.account == a).s!.to}')}'),
        if (known > 0) Fact('Already here', '$known', detail: 'Not added a second time'),
        if (matched > 0) Fact('Seen in alerts before', '$matched', detail: 'Counted once, with your categories'),
      ]),
      if (pay > 0 && b.inHand == 0)
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Txt('Is ${r0(pay * 100)} your take-home pay?', weight: 550), const Txt.quiet('It came in as salary. With it the app can plan your month.'), Pills([Btn('Yes, use it', () => d.pref('inHand', plain(pay)), primary: true)])],
          ),
        ),
      if (big.isNotEmpty)
        Panel(
          title: 'Biggest without a category',
          child: Column(children: [for (final x in big) Line(lead: Badge(null, l.primary, letter: x.first.payee.isEmpty ? '?' : x.first.payee[0].toUpperCase()), title: x.first.payee, detail: many(x.length, 'payment'), value: r0(sum(x)), onTap: () => openPayment(context, x.first))]),
        ),
    ];
  }

  List<Widget> _last(BuildContext context) {
    return [
      if (files.isNotEmpty)
        Panel(
          pad: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt('${many(files.length, 'file')} not added yet', weight: 550), Pills([Btn('Show ${files.length == 1 ? 'it' : 'them'}', () => setState(() => result = false))])]),
        ),
      if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: context.look.warn)),
      Pills([Btn('Add more files', _more, icon: Ico.plus), if (done.any((x) => x.r.added > 0)) Btn('Undo', _undo)]),
      Padding(padding: const EdgeInsets.only(top: 12), child: Btn('Done', () => Navigator.pop(context), primary: true, wide: true)),
    ];
  }
}
