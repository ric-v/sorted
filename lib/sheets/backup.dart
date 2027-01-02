import 'package:flutter/foundation.dart';

import '../app.dart';
import '../core/json.dart';
import '../core/locked.dart';
import '../core/tables.dart' show StatementProblem;
import '../device/device.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'sheet.dart';

Json backupOf(App app) => map(app.book.s, 'backup') ?? const {};

String sizeText(int bytes) => bytes < 1000000 ? '${(bytes / 1000).ceil()} KB' : '${(bytes / 1000000).round()} MB';

/// When the last one was made, in a few words.
String backupWhen(App app) {
  final at = whole(backupOf(app), 'at'), d = dayAt(at), today = app.book.today;
  return '${d == today
      ? 'today'
      : d == addDays(today, -1)
      ? 'yesterday'
      : 'on ${dayMonth(d)}'}, ${clockAt(at)}';
}

/// The backup as it is, or the first one where there is none yet.
void openBackup(BuildContext context) => openSheet(context, (c) => [yes(backupOf(c.app), 'on') ? const _Backup() : const _NewBackup()]);
void openBackupPassword(BuildContext context) => openSheet(context, (_) => const [_NewBackup(again: true)]);

const _least = 8;

class _NewBackup extends StatefulWidget {
  const _NewBackup({this.again = false});

  /// Only another password, for the next backups.
  final bool again;
  @override
  State<_NewBackup> createState() => _NewBackupState();
}

class _NewBackupState extends State<_NewBackup> {
  final a = TextEditingController(), b = TextEditingController();
  bool weekly = true, busy = false;
  String wrong = '';
  @override
  void dispose() {
    a.dispose();
    b.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final d = context.act.device, nav = Navigator.of(context);
    if (a.text.length < _least) return setState(() => wrong = 'Use at least $_least letters or digits.');
    if (a.text != b.text) return setState(() => wrong = 'The two are not the same.');
    setState(() {
      busy = true;
      wrong = '';
    });
    await d.backupPassword(a.text);
    if (widget.again) return nav.pop();
    await d.backupWeekly(weekly);
    await d.backupPlace();
    // The place is picked outside the app. When it was called off, the button is there again.
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, papers = (map(app.book.s, 'papers') ?? const {}).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(widget.again ? 'Another password' : 'Back up everything', above: widget.again ? 'Backup' : 'Your data'),
        if (!widget.again)
          Panel(
            child: Column(
              children: [
                Line(lead: Badge(Ico.wallet, l.good), title: 'Payments, plans and renewals', detail: 'All of finance.json', arrow: false),
                if (papers > 0) Line(lead: Badge(Ico.doc, l.violet), title: 'Documents and IDs', detail: many(papers, 'document'), arrow: false),
              ],
            ),
          )
        else
          const Padding(padding: EdgeInsets.only(top: 8), child: Txt.quiet('For the next backups. Those that are made already keep the old one.')),
        Field(label: 'Password', text: a, hidden: true, max: 100),
        Field(label: 'The same again', text: b, hidden: true, max: 100, done: _go),
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Padding(padding: const EdgeInsets.only(top: 2), child: Sign(Ico.alert, color: l.warn)), const SizedBox(width: 12), const Expanded(child: Txt('Nobody can open the backup without this password, and nobody can bring it back. Write it down.', size: 15))]),
        ),
        if (!widget.again && app.device.captures) Panel(pad: true, child: SwitchFact('Every week by itself', 'When the phone is charging', weekly, (v) => setState(() => weekly = v))),
        const SizedBox(height: 16),
        Btn(
          busy
              ? 'One moment'
              : widget.again
              ? 'Save'
              : 'Choose where to keep it',
          busy ? null : _go,
          primary: true,
          wide: true,
        ),
      ],
    );
  }
}

class _Backup extends StatelessWidget {
  const _Backup();
  @override
  Widget build(BuildContext context) {
    final app = context.app, d = app.device, l = context.look, x = backupOf(app), n = map(x, 'counts') ?? const {}, at = whole(x, 'at'), error = str(x, 'error'), busy = yes(x, 'busy');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('Backup', above: 'Setup'),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Badge(error.isNotEmpty ? Ico.alert : at == 0 || busy ? Ico.cloud : Ico.ok, error.isNotEmpty ? l.warn : l.good),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Txt(busy ? 'Backing up' : at == 0 ? 'No backup yet' : 'Backed up ${backupWhen(app)}', weight: 550), Txt.quiet('One locked file in ${str(x, 'where')}')],
                    ),
                  ),
                ],
              ),
              if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Txt(error, size: 14, color: l.warn)),
              if (str(x, 'where') == 'this phone') Padding(padding: const EdgeInsets.only(top: 10), child: Txt('That is on this phone too, so it is lost with it. Google Drive is safer.', size: 14, color: l.warn)),
              if (at > 0) ...[const SizedBox(height: 8), Facts([Fact('Payments', number(whole(n, 'payments'))), Fact('Renewals', '${whole(n, 'renewals')}'), Fact('Documents', '${whole(n, 'documents')}'), Fact('Size', sizeText(whole(x, 'size')))])],
              const SizedBox(height: 12),
              Btn('Back up now', busy ? null : d.backUp, primary: true, wide: true),
            ],
          ),
        ),
        Panel(
          child: Column(
            children: [
              if (d.captures) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: SwitchFact('Every week by itself', 'When the phone is charging', yes(x, 'weekly'), d.backupWeekly)),
              Line(lead: Badge(Ico.lock, l.primary), title: 'Change the password', detail: 'For the next backups', onTap: () => openBackupPassword(context)),
              Line(lead: Badge(Ico.cloud, l.good), title: 'Keep it somewhere else', detail: str(x, 'where'), onTap: d.backupPlace),
              Line(lead: Badge(Ico.cal, l.violet), title: 'Bring a backup back', detail: 'On this phone or a new one', onTap: () => openBringBack(context)),
            ],
          ),
        ),
        const Padding(padding: EdgeInsets.fromLTRB(6, 12, 6, 0), child: Txt.quiet('finance.json in your Drive stays as it is: readable, and shared by your devices. The backup is a second copy, with your documents, locked.')),
        Link('Stop backing up', () {
          d.stopBackup();
          Navigator.pop(context);
          app.tell('No more backups. The file that is there stays.');
        }, middle: true),
      ],
    );
  }
}

/// Lets you choose a backup, asks for its password, and shows what it would add before anything changes.
Future<void> openBringBack(BuildContext context) async {
  final app = context.act, data = await app.device.pickBackup();
  if (data == null || !context.mounted) return;
  await openSheet(context, (_) => [_BringBack(data)]);
}

class _BringBack extends StatefulWidget {
  const _BringBack(this.data);
  final Uint8List data;
  @override
  State<_BringBack> createState() => _BringBackState();
}

class _BringBackState extends State<_BringBack> {
  final word = TextEditingController();
  Found? found;
  bool busy = false;
  late String wrong = isLocked(widget.data) ? '' : _not;
  static const _not = 'That file is not a backup of Sorted, or it is damaged. Nothing was changed.';
  @override
  void dispose() {
    word.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final d = context.act.device;
    setState(() {
      busy = true;
      wrong = '';
    });
    try {
      found = await d.lookIn(widget.data, word.text);
    } on WrongPassword {
      wrong = 'That is not its password.';
    } on StatementProblem catch (e) {
      wrong = e.text;
    } catch (e) {
      debugPrint('not opened: ${e.runtimeType}');
      wrong = _not;
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _bring() async {
    final app = context.act, nav = Navigator.of(context), f = found!;
    setState(() => busy = true);
    final ok = await app.device.bringBack(f);
    if (!ok) {
      if (mounted) {
        setState(() {
          busy = false;
          wrong = 'It could not be saved. Nothing was deleted. Try again.';
        });
      }
      return;
    }
    nav.pop();
    app.tell(f.fresh > 0 ? '${many(f.fresh, 'payment')} brought back' : 'Your backup is back');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look, f = found, old = f == null ? 0 : f.payments - f.fresh;
    final problem = Padding(padding: const EdgeInsets.only(top: 10), child: Txt(wrong, size: 14, color: l.warn));
    if (f == null) {
      final can = isLocked(widget.data);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTop('Bring a backup back', above: 'Sorted backup'),
          if (can) ...[const Padding(padding: EdgeInsets.only(top: 8), child: Txt.quiet('Type the password it was made with.')), Field(label: 'Password', text: word, hidden: true, focus: true, max: 100, done: busy ? null : _look)],
          if (wrong.isNotEmpty) problem,
          const SizedBox(height: 16),
          can ? Btn(busy ? 'One moment' : 'Open it', busy ? null : _look, primary: true, wide: true) : Btn('Close', () => Navigator.pop(context), wide: true),
        ],
      );
    }
    Line line(Ico i, Color c, String a, String b) => Line(lead: Badge(i, c), title: a, detail: b, arrow: false, wrap: true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('Is this the one?', above: 'Sorted backup'),
        Panel(
          pad: true,
          child: Facts([Fact('Made', '${dayMonthYear(dayAt(f.made))}, ${clockAt(f.made)}'), Fact('Payments', number(f.payments)), Fact('Renewals', '${f.renewals}'), Fact('Documents', '${f.papers.length}')]),
        ),
        Panel(
          child: Column(
            children: [
              if (f.fresh > 0) line(Ico.ok, l.good, '${number(f.fresh)} ${f.fresh == 1 ? 'payment is' : 'payments are'} new here', f.fresh == 1 ? 'It is added' : 'They are added'),
              if (old > 0) line(Ico.ok, l.good, '${number(old)} ${old == 1 ? 'payment is' : 'payments are'} here already', 'Where they differ, the newer one stays'),
              if (f.papers.isNotEmpty) line(Ico.doc, l.violet, many(f.papers.length, 'document'), f.newPapers == 0 ? 'They are here already' : 'They are put back on this phone'),
            ],
          ),
        ),
        const Padding(padding: EdgeInsets.fromLTRB(6, 12, 6, 0), child: Txt('Nothing on this phone is deleted.', size: 15)),
        if (wrong.isNotEmpty) problem,
        Two(Btn('Cancel', busy ? null : () => Navigator.pop(context), wide: true), Btn(busy ? 'One moment' : 'Bring it back', busy ? null : _bring, primary: true, wide: true)),
      ],
    );
  }
}
