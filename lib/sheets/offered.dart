import 'dart:typed_data';

import '../app.dart';
import '../core/home_file.dart' show isHomeFile;
import '../core/json.dart';
import '../core/papers.dart' show dayOn, readPaper;
import '../core/parser.dart' show account;
import '../core/renewals.dart';
import '../core/tables.dart' show StatementProblem, isPdf;
import '../core/typed.dart';
import '../device/device.dart' show Picked;
import '../device/ocr.dart' show isPicture;
import '../device/statements.dart' show readFile;
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'columns.dart' show savedColumns;
import 'ours.dart' show openTaken;
import 'paper.dart';
import 'payment.dart';
import 'sheet.dart';
import 'statements.dart';

// Files that another app shared with Sorted: a statement, a bill, or the screenshot of a payment.

/// Looks at what was shared, and goes on with it. Nothing is saved before you say so there.
Future<void> openOffered(BuildContext context) async {
  final files = await context.act.device.offered();
  if (!context.mounted) return;
  if (files.isEmpty) return context.act.tell('That file could not be opened.');
  if (files.any((f) => isHomeFile(f.bytes))) return openTaken(context, files.firstWhere((f) => isHomeFile(f.bytes)).bytes);
  // Several at once can only be statements.
  if (files.length > 1) return openStatementFiles(context, files);
  await openSheet(context, (_) => [_Offered(files.single)]);
}

enum _Is { payment, statement, document }

class _Offered extends StatefulWidget {
  const _Offered(this.file);
  final Picked file;
  @override
  State<_Offered> createState() => _OfferedState();
}

class _OfferedState extends State<_Offered> {
  bool reading = true;
  Draft? draft;
  Uint8List get bytes => widget.file.bytes;
  bool get table => !isPdf(bytes) && !isPicture(bytes);

  @override
  void initState() {
    super.initState();
    // It can go on to another sheet, which has to wait until this one stands.
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  Future<void> _look() async {
    final app = context.act, b = app.book;
    _Is? found;
    if (table) {
      found = _Is.statement;
    } else {
      var lines = const <String>[], locked = false;
      try {
        lines = await app.device.linesOfPaper(bytes, '');
      } on StatementProblem catch (e) {
        locked = e.locked;
      } catch (_) {
        // You can still say what it is.
      }
      if (!mounted) return;
      if (isPicture(bytes)) {
        draft = paidOn(lines, (l) => account(l, '', [...b.accounts.where((a) => a != 'Cash')]), (l) => dayOn(l, b.today));
        if (draft != null) found = _Is.payment;
      } else if (!locked) {
        try {
          await readFile(bytes, '', b.today, name: widget.file.name, maps: savedColumns(context));
          found = _Is.statement;
        } catch (_) {
          // No statement that can be read.
        }
        if (!mounted) return;
      }
      if (found == null && !locked && app.shows(Part.documents) && readPaper(lines, b.today).kind.id != 'other') found = _Is.document;
    }
    if (found != null) return _go(found);
    setState(() => reading = false);
  }

  void _go(_Is what) {
    final nav = Navigator.of(context), host = nav.context, file = widget.file, d = draft;
    nav.pop();
    switch (what) {
      case _Is.statement:
        openStatementFiles(host, [file]);
      case _Is.document:
        openFoundPaper(host, file);
      case _Is.payment:
        // It may have come by an alert already.
        final b = host.act.book, had = d == null ? null : b.all.where((e) => d.ref.isNotEmpty ? e.ref == d.ref || e.alert?.ref == d.ref : false).firstOrNull ?? b.all.where((e) => e.out == d.out && e.paise == d.paise && e.isOk && (d.day.isEmpty || e.day == d.day) && daysBetween(b.today, e.day) < 3 && sameName(e.payee, d.payee)).firstOrNull;
        if (had != null) {
          openPayment(host, had);
          return host.act.tell('${rs(had.paise)} is here already');
        }
        openPayment(host, null, draft: d ?? const Draft(), from: file);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look, app = context.app;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(reading ? 'One moment' : 'What is this?', above: widget.file.name),
        if (reading)
          const Nothing(Ico.doc, 'Reading what you shared', 'This happens on your device.')
        else
          Panel(
            child: Column(
              children: [
                if (isPicture(bytes)) Line(lead: Badge(Ico.wallet, l.hue('green')), title: 'A payment', detail: 'Type the amount from it', onTap: () => _go(_Is.payment)),
                Line(lead: Badge(Ico.list, l.primary), title: 'A statement', detail: 'Of a bank, a card or your investments', onTap: () => _go(_Is.statement)),
                if (app.shows(Part.documents)) Line(lead: Badge(Ico.doc, l.hue('teal')), title: 'A document', detail: 'A bill, a policy or an ID', onTap: () => _go(_Is.document)),
              ],
            ),
          ),
      ],
    );
  }
}

/// True when two names share a word, or one of them is missing.
bool sameName(String a, String b) {
  List<String> words(String s) => [for (final w in s.toLowerCase().split(RegExp('[^a-z0-9]+'))) if (w.length > 2) w];
  final x = words(a), y = words(b);
  return x.isEmpty || y.isEmpty || x.any(y.contains);
}
