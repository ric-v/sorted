import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import 'sheet.dart';

// Help with Android's settings, in small drawings, and the extras that are offered one at a time once the app is in use.

/// A small drawing of a settings screen, with the thing to tap marked.
class Picture extends StatelessWidget {
  const Picture(this.title, this.rows, {super.key, this.tap = -1, this.dots = false, this.menu, this.switches = const {}});
  final String title;
  final List<String> rows;

  /// The row to tap, and the rows that have a switch.
  final int tap;
  final Map<int, bool> switches;

  /// Marks the three dots at the top, with [menu] open below them.
  final bool dots;
  final String? menu;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    Widget mark(Widget child, bool on, {double pad = 0}) => Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: on ? l.warn : Colors.transparent, width: 2)),
      child: child,
    );
    return ExcludeSemantics(
      child: Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(color: l.back, borderRadius: BorderRadius.circular(16), border: Border.all(color: l.lift, width: 2)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [Sign(Ico.left, size: 14, color: l.quiet), const SizedBox(width: 8), Expanded(child: Txt(title, size: 14, weight: 600)), if (dots) mark(RotatedBox(quarterTurns: 1, child: Sign(Ico.dots, size: 18, color: l.text)), true, pad: 2)]),
            if (menu != null)
              Align(
                alignment: Alignment.centerRight,
                child: mark(Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(7)), child: Txt(menu!, size: 14, weight: 500)), true),
              ),
            for (final (i, r) in rows.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: mark(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(color: l.panel, borderRadius: BorderRadius.circular(7)),
                    child: Row(children: [Expanded(child: Txt(r, size: 14, color: i == tap ? l.text : l.quiet)), if (switches[i] case final on?) Transform.scale(scale: .7, child: Toggle(on))]),
                  ),
                  i == tap,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class HelpStep extends StatelessWidget {
  const HelpStep(this.number, this.title, {super.key, this.text = '', this.picture});
  final int number;
  final String title, text;
  final Widget? picture;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Badge(null, context.look.primary, letter: '$number', size: 34),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const SizedBox(height: 4), Txt(title, weight: 550), if (text.isNotEmpty) Txt.quiet(text), ?picture])),
      ],
    ),
  );
}

String _maker(BuildContext c) => str(c.app.book.s, 'maker').toLowerCase();

/// Android 13 and newer block some settings for apps that did not come from a store.
void openBlocked(BuildContext context, {required bool sms}) => openSheet(context, (c) {
  final d = c.act.device, what = sms ? 'SMS' : 'Notification access', maker = _maker(c), dots = maker.contains('samsung') ? 'It is in the top right corner.' : 'It is in the top right corner on most phones.';
  return [
    const SheetTop('Android blocked it', above: 'It does this to apps from outside the Play Store'),
    HelpStep(1, 'Open App info', text: 'With the button below.', picture: const Picture('App info', ['Sorted', 'Notifications', 'Permissions'], dots: true)),
    HelpStep(2, 'Tap the three dots, then “Allow restricted settings”', text: '$dots If the menu is not there, go to step 3 once and come back.', picture: const Picture('App info', [], dots: true, menu: 'Allow restricted settings')),
    if (sms)
      const HelpStep(3, 'Open Permissions, then SMS, and tap Allow', picture: Picture('Permissions', ['Camera', 'SMS'], tap: 1))
    else
      HelpStep(3, 'Come back and turn on $what', picture: const Picture('Notification access', ['Sorted'], tap: 0, switches: {0: true})),
    const SizedBox(height: 18),
    Btn('Open App info', () => d.ask('appInfo'), primary: true, wide: true),
    if (!sms) ...[const SizedBox(height: 10), Btn('Open notification access', () => d.ask('askNotifications'), wide: true)],
    const Note('Only do this for apps you trust. Sorted never sends your messages anywhere.', line: 'Is this safe?', inset: 4),
  ];
});

/// Newer Android versions hide alerts that look like login codes.
void openHidden(BuildContext context) => openSheet(context, (c) {
  final app = c.app, s = app.book.s, d = app.device, hidden = map(s, 'hidden') ?? const {}, names = hidden.keys.map((p) => str(map(map(s, 'sources'), p), 'label', p)).join(', ');
  return [
    SheetTop('Android is hiding some alerts', above: names.isEmpty ? 'It took them for login codes' : 'From $names'),
    const SizedBox(height: 8),
    const Txt('Android took some payment alerts for login codes, so Sorted cannot read them.', size: 15),
    if (!yes(s, 'smsOn')) ...[
      const HelpStep(1, 'Turn on bank SMS', text: 'This is the easiest way. Your bank’s messages are not hidden.'),
      const SizedBox(height: 14),
      Btn('Turn on bank SMS', () => d.ask('sms', [true]), primary: true, wide: true),
    ] else
      const HelpStep(1, 'Bank SMS is on', text: 'Payments your bank also texts you about are not missed.'),
    const HelpStep(2, 'Or turn off Enhanced notifications', text: 'In Android’s Settings, under Notifications. Not every phone has it. Login codes then reach apps with notification access too. Sorted drops them.', picture: Picture('Notifications', ['App notifications', 'Enhanced notifications'], tap: 1, switches: {1: false})),
    const Note('With a computer: adb shell appops set app.sorted RECEIVE_SENSITIVE_NOTIFICATIONS allow', line: 'If neither works', inset: 4),
    const SizedBox(height: 14),
    Btn('Done', () => Navigator.pop(c), wide: true),
  ];
});

/// What to switch off so that the phone does not stop the app, in the words of its maker.
({String text, Picture picture}) batteryHelp(String maker) {
  final m = maker.toLowerCase();
  if (m.contains('samsung')) return (text: 'On a Samsung: Settings, Battery, Background usage limits, Never auto sleeping apps. Add Sorted there.', picture: const Picture('Background usage limits', ['Sleeping apps', 'Never auto sleeping apps'], tap: 1));
  if (RegExp('xiaomi|redmi|poco').hasMatch(m)) return (text: 'On a Xiaomi, Redmi or Poco: open App info, turn on Autostart and set Battery saver to No restrictions.', picture: const Picture('App info', ['Autostart', 'Battery saver: No restrictions'], tap: 0, switches: {0: true}));
  if (RegExp('oppo|realme|oneplus').hasMatch(m)) return (text: 'On an Oppo, Realme or OnePlus: open App info, Battery usage, and allow auto launch and background activity.', picture: const Picture('Battery usage', ['Allow auto launch', 'Allow background activity'], tap: 1, switches: {0: true, 1: true}));
  if (RegExp('vivo|iqoo').hasMatch(m)) return (text: 'On a Vivo or iQOO: Settings, Battery, Background power consumption management. Allow Sorted there.', picture: const Picture('Background power consumption', ['Sorted'], tap: 0));
  return (text: 'Open App info, Battery (or App battery usage), and choose Unrestricted.', picture: const Picture('App battery usage', ['Unrestricted', 'Optimised', 'Restricted'], tap: 0));
}

// ---- Extras, offered one at a time ----

enum Extra {
  alerts(Ico.bell, 'Catch app alerts too', 'For payments your bank does not text', 'Some banks and UPI apps only show an alert and send no SMS. Sorted can read those alerts as well. It reads only the apps you switch on, and drops login codes.'),
  nudge(Ico.tag, 'Sort payments from a notification', 'A tap when you have just paid', 'Sorted can ask what a payment was for right after you pay, warn when a limit is nearly used, and remind you of bills. You choose which in Setup.'),
  battery(Ico.bolt, 'Keep Sorted awake', 'So that no alert is missed', 'Phones stop apps they think you do not use. Then alerts are read late or not at all.');

  const Extra(this.icon, this.title, this.short, this.why);
  final Ico icon;
  final String title, short, why;
}

bool _has(Book b, Extra x) => switch (x) { Extra.alerts => yes(b.s, 'allowed'), Extra.nudge => yes(b.s, 'notify'), Extra.battery => yes(b.s, 'battery') || !yes(b.s, 'allowed') };

/// The next extra worth offering: none on the first day, and none that you said no to.
Extra? nextExtra(Book b, bool captures) {
  if (!captures || b.isNew || !b.reads || b.pref('startDay') == b.today) return null;
  return Extra.values.where((x) => !_has(b, x) && b.pref('later:${x.name}') == null).firstOrNull;
}

void openExtra(BuildContext context, Extra x) => openSheet(context, (c) {
  final d = c.act.device, b = c.app.book, help = batteryHelp(_maker(c));
  if (_has(b, x)) {
    return [
      SheetTop('That is on', above: x.title, lead: Badge(Ico.ok, c.look.good)),
      if (x == Extra.alerts) ...[
        const SizedBox(height: 10),
        const Txt('Your bank and UPI apps are switched on. You can change which ones in Setup, under Apps to read.', size: 15),
      ],
      const SizedBox(height: 16),
      Btn('Done', () => Navigator.pop(c), primary: true, wide: true),
    ];
  }
  return [
    SheetTop(x.title, above: 'Worth adding', lead: Badge(x.icon, c.look.primary)),
    const SizedBox(height: 10),
    Txt(x.why, size: 15),
    if (x == Extra.alerts) const Picture('Notification access', ['Other app', 'Sorted'], tap: 1, switches: {0: false, 1: true}),
    if (x == Extra.battery) ...[const SizedBox(height: 8), Txt.quiet(help.text), help.picture],
    Two(
      Btn('Not now', () {
        d.pref('later:${x.name}', b.today);
        Navigator.pop(c);
      }, wide: true),
      switch (x) {
        Extra.alerts => Btn('Turn on', () => d.ask('askNotifications'), primary: true, wide: true),
        Extra.nudge => Btn('Allow', () => d.ask('askPost'), primary: true, wide: true),
        Extra.battery => Btn('Open settings', () => d.ask(batteryIn(_maker(c))), primary: true, wide: true),
      },
    ),
    if (x == Extra.alerts) Link('It is greyed out', () => openBlocked(c, sms: false), middle: true),
  ];
});

/// The settings page that fits the maker's way.
String batteryIn(String maker) => RegExp('xiaomi|redmi|poco|oppo|realme|oneplus').hasMatch(maker.toLowerCase()) ? 'appInfo' : 'battery';

/// What the app reads and keeps, in short. The full text is docs/privacy.md.
List<(String, String)> privacy(bool phone) => [
  if (phone) ('What it reads', 'Bank SMS, once you turn that on: only messages from banks and the provident fund (EPFO) are opened. When a sender may be a bank that Sorted does not know, it asks you first. Alerts of the apps you switch on, once you allow notification access. Both also while Sorted is closed.'),
  ('What it keeps', 'Payments, bills and balances, with the message text. Login codes are dropped. Statements and their passwords are not kept. The documents you add stay on this device, and so do their numbers. They are in a backup only if you make one, and a backup opens only with your password.'),
  ('Where it is', 'On this device, and in the finance.json you save elsewhere, such as in your Google Drive. Documents are not in that file. If you want, a copy of them goes to a place you choose.'),
  ('Who gets it', phone ? 'Nobody. Nothing is uploaded, and there is no account, no ads and no tracking. Sorted goes online only to load prices, if you ask it to.' : 'Nobody. Nothing is uploaded, and there is no account, no ads and no tracking.'),
  ('How to delete it', phone ? 'Uninstall Sorted, and delete finance.json and the copy of your documents where you saved them.' : 'Remove Sorted and its data, and delete finance.json and the copy of your documents where you saved them.'),
];
