import '../app.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import 'sheet.dart';

const _after = {0: 'Right away', 1: '1 minute', 10: '10 minutes'};

/// The lock of the app, and what shows outside it.
void openLock(BuildContext context) => openSheet(context, (c) {
  final app = c.app;
  return [
    const SheetTop('Lock Sorted', above: 'Setup'),
    Panel(pad: true, child: SwitchFact('Ask before it opens', 'Android checks your fingerprint, face or screen lock. Sorted only hears yes or no.', app.lockOn, app.setLock)),
    if (app.lockProblem.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(6, 8, 6, 0), child: Txt(app.lockProblem, size: 14, color: c.look.warn)),
    if (app.lockOn)
      Panel(
        pad: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Txt.quiet('Ask again after'), Pills([for (final e in _after.entries) Pill(e.value, () => app.setLockAfter(e.key), on: app.lockAfter == e.key)])]),
      ),
    Panel(
      pad: true,
      child: Column(
        children: [
          SwitchFact('Hide it in recent apps', 'Also stops screenshots of Sorted', app.secure, app.setSecure),
          SwitchFact('Hide amounts in notifications', '“A payment to tag” in place of the amount and the shop', app.quietNotices, app.setQuietNotices),
          SwitchFact('Hide the amount on the widget', 'The plus stays', app.quietWidget, app.setQuietWidget),
        ],
      ),
    ),
    const Padding(padding: EdgeInsets.fromLTRB(6, 12, 6, 0), child: Txt.quiet('The lock hides what is in the app. New payments are still added while it is locked.')),
  ];
});
