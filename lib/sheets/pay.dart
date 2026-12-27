import 'dart:convert';

import '../app.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import 'payment.dart';
import 'sheet.dart';

/// Opens one of your UPI apps to pay there, and shows the payment here once the bank's alert has arrived.
/// UPI does not let another app start a payment to a person, so no amount or name is handed over.
void openPay(BuildContext context) => openSheet(context, (_) => [_Pay(context)]);

class _Pay extends StatefulWidget {
  const _Pay(this.page);
  final BuildContext page;
  @override
  State<_Pay> createState() => _PayState();
}

class _PayState extends State<_Pay> {
  List<({String pkg, String label})>? apps;
  String usual = '', opened = '', wrong = '';

  /// The payments that were here before the UPI app was opened.
  Set<String> before = {};

  @override
  void initState() {
    super.initState();
    _find();
  }

  Future<void> _find() async {
    final d = context.act.device;
    var l = <({String pkg, String label})>[], last = '';
    try {
      l = [for (final x in jsonDecode('${await d.ask('upiApps') ?? '[]'}') as List) (pkg: str(x as Json, 'pkg'), label: str(x, 'label'))];
      last = await d.note('upiApp') ?? '';
    } catch (_) {
      // Shown as no UPI app.
    }
    if (!mounted) return;
    setState(() {
      apps = sorted(l, (a, b) => a.pkg == last ? -1 : b.pkg == last ? 1 : a.label.toLowerCase().compareTo(b.label.toLowerCase()));
      usual = l.any((x) => x.pkg == last) ? last : '';
    });
  }

  Future<void> _open(({String pkg, String label}) x) async {
    final d = context.act.device, have = {for (final e in context.act.book.all) e.id};
    final ok = await d.ask('openApp', [x.pkg]) == true;
    if (ok) await d.setNote('upiApp', x.pkg);
    if (!mounted) return;
    setState(() {
      wrong = ok ? '' : '${x.label} could not be opened.';
      if (!ok) return;
      if (opened.isEmpty) before = have;
      opened = x.label;
      usual = x.pkg;
    });
  }

  void _add() {
    Navigator.pop(context);
    openPayment(widget.page, null);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, list = apps, reads = yes(b.s, 'smsOn') || yes(b.s, 'allowed');
    if (opened.isNotEmpty) {
      final seen = b.all.where((e) => e.out && !e.onStatement && !before.contains(e.id)).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTop(seen.isEmpty ? 'Waiting for the bank alert' : 'Recorded', above: seen.isEmpty ? 'You opened $opened' : 'Paid with $opened', lead: Badge(seen.isEmpty ? Ico.bell : Ico.ok, seen.isEmpty ? l.primary : l.good)),
          const SizedBox(height: 12),
          if (seen.isNotEmpty)
            Panel(child: Column(children: [for (final e in seen) PaymentLine(e)]))
          else
            Txt(reads ? 'The payment shows here when your bank reports it. You can close this: it is recorded all the same.' : 'Sorted does not read bank alerts on this phone yet, so it cannot see the payment. Add it yourself, or switch alerts on in Setup.', size: 15),
          const SizedBox(height: 14),
          Two(seen.isEmpty ? Btn('Add it myself', _add, wide: true) : Btn('Pay again', () => setState(() => opened = ''), wide: true), Btn('Done', () => Navigator.pop(context), primary: true, wide: true)),
          if (seen.isEmpty) Link('Open the UPI app again', () => _open(list!.firstWhere((x) => x.pkg == usual)), middle: true),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('Pay with UPI', above: 'Opens your UPI app'),
        const SizedBox(height: 10),
        if (list == null)
          const SizedBox(height: 68)
        else if (list.isEmpty)
          const Nothing(Ico.wallet, 'No UPI app found', 'Install one, such as Google Pay, PhonePe or BHIM.')
        else
          Panel(child: Column(children: [for (final x in list) Line(lead: Badge(null, l.primary, letter: x.label.isEmpty ? '?' : x.label.characters.first.toUpperCase()), title: x.label, detail: x.pkg == usual ? 'Used last' : '', onTap: () => _open(x))])),
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Txt(wrong, color: l.warn)),
        const Note('You scan, enter the amount and confirm with your UPI PIN in that app. Sorted never sees the PIN. It cannot fill in who or how much, because UPI does not allow that from other apps.', line: 'How it works', inset: 4),
      ],
    );
  }
}
