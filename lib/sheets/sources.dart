import 'dart:convert';

import '../app.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../sources.dart';
import '../ui.dart';
import '../words.dart';
import 'outside.dart';
import 'sheet.dart';

// Shows for each bank whether its SMS, its app and its emails reach Sorted.

/// The apps on this phone, asked for once. [builder] gets them as soon as they are known.
class AppsHere extends StatefulWidget {
  const AppsHere({super.key, required this.builder});
  final Widget Function(BuildContext, List<AppName>) builder;
  @override
  State<AppsHere> createState() => _AppsHereState();
}

class _AppsHereState extends State<AppsHere> {
  List<AppName>? apps;
  @override
  void initState() {
    super.initState();
    context.act.device.ask('apps').then((s) {
      if (mounted) setState(() => apps = s is! String ? const [] : [for (final a in (jsonDecode(s) as List).cast<Json>()) (pkg: str(a, 'pkg'), label: str(a, 'label'))]);
    });
  }

  @override
  Widget build(BuildContext context) => apps == null ? const SizedBox() : widget.builder(context, apps!);
}

/// Your banks in Setup, each with what it reaches Sorted by.
class BankCheck extends StatelessWidget {
  const BankCheck({super.key});
  @override
  Widget build(BuildContext context) => AppsHere(
    builder: (context, apps) {
      final l = context.look, all = bankSources(context.app.book, apps), less = all.where((x) => !x.small).length;
      if (all.isEmpty) return const SizedBox();
      return Fold('How your banks tell Sorted', right: less > 0 ? '$less to check' : 'all covered', rightColor: less > 0 ? l.warn : l.good, pad: false, [
        for (final x in all)
          Line(
            lead: BankMark(x.accounts.first, size: 38),
            title: x.bank.name,
            detail: x.small ? [if (x.sms > 0) 'SMS', if (x.appOn) 'App', if (x.mail > 0) 'Email'].join(', ') : 'Small payments may be missed',
            detailColor: x.small ? null : l.warn,
            onTap: () => openBankSource(context, x.bank.name, apps),
          ),
        const Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 14), child: Txt.quiet('Banks no longer have to text you about payments up to ₹500.')),
      ]);
    },
  );
}

void openBankSource(BuildContext context, String bank, List<AppName> apps) => openSheet(context, (c) {
  final app = c.app, d = app.device, l = c.look, s = app.book.s, x = bankSources(app.book, apps).where((x) => x.bank.name == bank).firstOrNull;
  if (x == null) return [SheetTop(bank)];
  final allowed = yes(s, 'allowed'), mail = apps.where((a) => mailApps.hasMatch(a.label)).firstOrNull;
  String last(int at) => at > 0 ? 'Last one on ${dayMon(dayAt(at))}' : 'None about a payment yet';
  Widget way(Ico icon, String title, bool on, String text, [Widget? button]) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Badge(on ? Ico.ok : icon, on ? l.good : l.quiet, size: 36),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title, weight: 550), Txt.quiet(text), if (button != null) Pills([button])])),
      ],
    ),
  );

  /// Reads an app from now on. Android has to allow it first.
  Widget read(AppName a, bool isBank) => Btn('Read ${a.label}', () async {
    await d.ask('source', [a.pkg, a.label, isBank, true]);
    if (!allowed) await d.ask('askNotifications');
  }, primary: true);
  final a = x.app;
  return [
    SheetTop(x.small ? 'Small payments are covered' : 'Small payments may be missed', above: bank, lead: BankMark(x.accounts.first, size: 46)),
    const SizedBox(height: 10),
    way(Ico.msg, 'Bank SMS', x.smsOn, x.smsOn ? '${last(x.sms)}. Payments up to ₹500 may come without one.' : 'Off', x.smsOn ? null : Btn('Turn on', () => d.ask('sms', [true]), primary: true)),
    way(Ico.phone, 'Its app', x.appOn, a == null ? 'It is not on this phone.' : x.appOn ? last(x.appAt) : 'Its alerts are not read yet.', a == null || x.appOn ? null : read(a, true)),
    way(Ico.bell, 'Email', x.mail > 0, mail == null ? 'No email app was found.' : !x.mailOn ? 'Emails from banks are not read yet. Other emails are never kept.' : last(x.mail), mail == null || x.mailOn ? null : read(mail, false)),
    const Note('In your bank’s app or website, look for Alerts or InstaAlerts, and turn on email for every payment. Your mail app also has to show a notification for it.', line: 'How to get the emails', inset: 4),
    const SizedBox(height: 14),
    Btn('Done', () => Navigator.pop(c), wide: true),
  ];
});

/// Puts the widget and the button of the quick settings on the phone.
class FastWays extends StatelessWidget {
  const FastWays({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app, d = app.device, l = context.look, s = app.book.s, tile = yes(s, 'canTile'), have = (list(s, 'widgets') ?? const []).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            children: [
              Line(lead: Badge(Ico.bell, l.primary), title: 'Always in notifications', detail: app.stay.on ? 'On' : 'Off', onTap: () => openStay(context)),
              Line(lead: Badge(Ico.home, l.good), title: 'Widgets', detail: have == 0 ? 'For your home screen' : '$have on your home screen', onTap: () => openWidgets(context)),
            ],
          ),
        ),
        Fold('Add in one tap', [
          const Txt.quiet('A button in Quick Settings opens one line to type in: 250 lunch.'),
          if (tile) Pills([Btn('Add the button', () => d.ask('addTile'))]) else const Note('Swipe down twice, tap the pencil and drag Sorted up to the other buttons.', line: 'How to add the button', inset: 4),
          const Note('Screenshots of a payment, statements and bills can be shared to Sorted from any app. It reads them on this phone and asks before it adds anything.', line: 'Share to Sorted', inset: 4),
        ]),
      ],
    );
  }
}
