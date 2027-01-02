import '../app.dart';
import '../core/json.dart';
import '../core/renewals.dart' show Part;
import '../device/widget.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import 'sheet.dart';

// What shows outside the app: the notification that stays, and the widgets.

void openStay(BuildContext context) => openSheet(context, (c) {
  final app = c.app, x = app.stay;
  const long = {'photo': 'Photo of a bill'};
  return [
    const SheetTop('Always in notifications', above: 'Setup'),
    Panel(pad: true, child: SwitchFact('Keep Sorted at hand', 'One quiet line that stays. It makes no sound.', x.on, (v) => app.setStay(x.copy(on: v)))),
    if (x.on && !yes(app.book.s, 'notify')) Padding(padding: const EdgeInsets.only(top: 10), child: Pills([Btn('Allow notifications', () => app.device.ask('askPost'), primary: true)])),
    if (x.on) ...[
      _choice('What it shows', {'safe': 'Safe to spend', 'spent': 'Spent today', 'none': 'Only the buttons'}, (k) => x.shows == k, (k) => app.setStay(x.copy(shows: k))),
      _choice('Buttons, up to three', {for (final e in Stay.choices.entries) if (e.key != 'photo' || app.shows(Part.documents)) e.key: long[e.key] ?? e.value}, x.buttons.contains, (k) {
        final has = x.buttons.contains(k);
        // A fourth one takes the place of the last.
        app.setStay(x.copy(buttons: [for (final b in Stay.choices.keys) if (b == k ? !has : x.buttons.contains(b) && (has || x.buttons.length < Stay.most || b != x.buttons.last)) b]));
      }),
      _choice('If you swipe it away', {'back': 'Bring it back', 'morning': 'Wait until morning'}, (k) => x.back == (k == 'back'), (k) => app.setStay(x.copy(back: k == 'back'))),
    ],
    const Padding(padding: EdgeInsets.fromLTRB(6, 12, 6, 0), child: Txt.quiet('Android lets you swipe it away, and your phone decides what is at the top. If newer ones push it down, look for the order of notifications in the phone’s settings and choose by priority.')),
    const SizedBox(height: 14),
    Btn('Open the phone’s settings', () => app.device.ask('order'), wide: true),
  ];
});

Widget _choice(String title, Map<String, String> all, bool Function(String) on, void Function(String) pick) => Panel(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt.quiet(title), Pills([for (final e in all.entries) Pill(e.value, () => pick(e.key), on: on(e.key))])]));

void openWidgets(BuildContext context) => openSheet(context, (c) {
  final app = c.app, l = c.look, s = app.book.s, can = yes(s, 'canWidget'), have = list(s, 'widgets') ?? const [];
  Widget one(String id, Ico icon, Color color, String name, String about) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
    child: Row(
      children: [
        Badge(icon, color),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(name, weight: 550, height: 1.35), Txt.quiet(about)])),
        const SizedBox(width: 10),
        if (have.contains(id)) Txt.quiet('Added') else if (can) Btn('Add', () => app.device.ask('pinWidget', [id]), small: true),
      ],
    ),
  );
  return [
    const SheetTop('Widgets', above: 'Setup'),
    Panel(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          children: [
            one('today', Ico.sun, l.primary, 'Today', 'Safe to spend, spent, what is next'),
            one('safe', Ico.wallet, l.good, 'Safe to spend', 'One amount and a plus'),
            one('next', Ico.cal, l.warn, 'Coming up', 'The next three bills and renewals'),
            one('month', Ico.target, l.violet, 'This month', 'What is left, and for how long'),
            one('quick', Ico.plus, l.hue('teal'), 'Quick buttons', 'Add, pay, photo and search'),
          ],
        ),
      ),
    ),
    Panel(pad: true, child: SwitchFact('Hide amounts on widgets', 'The buttons stay', app.quietWidget, app.setQuietWidget)),
    Padding(padding: const EdgeInsets.fromLTRB(6, 12, 6, 0), child: Txt.quiet(can ? 'They follow the phone’s light or dark look. Hold one on the home screen to move it or change its size.' : 'Touch and hold an empty place on your home screen, then choose Widgets and Sorted.')),
  ];
});
