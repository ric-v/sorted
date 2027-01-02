import 'dart:convert';

import '../app.dart';
import '../book.dart';
import '../core/banks.dart' show payingApps;
import '../core/categories.dart' show isFamily;
import '../core/json.dart';
import '../core/renewals.dart' show Part;
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../sheets/backup.dart';
import '../sheets/banks.dart';
import '../sheets/lock.dart';
import '../sheets/categories.dart';
import '../sheets/drive.dart';
import '../sheets/help.dart';
import '../sheets/language.dart';
import '../sheets/own.dart';
import '../sheets/payment.dart';
import '../sheets/sources.dart';
import '../sheets/sheet.dart';
import '../sheets/statements.dart';
import '../sheets/transfers.dart';
import '../ui.dart';
import 'life_look.dart';
import '../words.dart';

String _when(Book b, int at) => '${dayName(b, dayAt(at)).toLowerCase()} at ${clockAt(at)}';

/// What Sorted helps with. Each part can go, and comes back as it was.
class PartSwitches extends StatelessWidget {
  const PartSwitches({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, color = {Part.money: l.good, Part.renewals: l.hue('cyan'), Part.documents: l.hue('mauve'), Part.vehicle: l.hue('blue')};
    return Panel(
      title: 'What Sorted helps with',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in Part.values)
            if (p != Part.documents || app.device.keepsPapers)
              Press(
                onTap: () => app.setPart(p, !app.book.on(p)),
                toggled: app.book.on(p),
                label: partLook(p).$2,
                firm: false,
                scale: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  child: Row(children: [Badge(partLook(p).$1, color[p]!), const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(partLook(p).$2, weight: 550, height: 1.35), Txt.quiet(partLook(p).$3)])), const SizedBox(width: 10), Toggle(app.book.on(p))]),
                ),
              ),
          const Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 14), child: Txt.quiet('Switching one off hides it. Nothing is deleted.')),
          const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 14), child: Txt.quiet('Coming later: home and people.')),
        ],
      ),
    );
  }
}

/// The colours and the language.
class _Looks extends StatelessWidget {
  const _Looks();
  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Panel(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Column(children: [
      SizedBox(height: 56, child: Row(children: [const Expanded(child: Txt('Colours')), Choose(label: 'Colours', value: app.skin.name, start: Skin.phone.name, options: [for (final x in Skin.values) (x.name, skinName(app, x))], set: (x) => app.setSkin(Skin.values.byName(x)))])),
      const SizedBox(height: 56, child: Row(children: [Expanded(child: Txt('Language')), ChooseLanguage()])),
    ])));
  }
}

String skinName(App app, Skin x) => switch (x) { Skin.phone => app.device.captures ? 'Follow the phone' : 'Follow this device', Skin.dark => 'Dark', Skin.light => 'Light' };

List<Widget> setupPage(BuildContext context) {
  final app = context.app, b = app.book, added = [for (final c in b.allCategories) if (!builtIn.contains(c) && !isFamily(c)) c];
  return [
    const Heading('Setup'),
    const PartSwitches(),
    if (app.sample) ...[
      Panel(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Txt('You are looking at sample data', size: 19, weight: 600), const Txt.quiet('Try anything. Nothing here is kept, and nothing of yours is changed.', size: 15), Pills([Btn('Use my own', app.leaveSample, primary: true)])])),
      const _Looks(),
    ] else ...[
    if (b.isNew) const Welcome(),
    if (!b.isNew && b.through.isEmpty) const StatementsPanel(),
    ...app.device.captures ? _phone(context) : [if (!b.isNew) _File()],
    if (b.through.isNotEmpty)
      Fold('Bank and card statements', right: many(b.through.length, 'account'), [
        Facts([for (final x in sorted(b.through.entries, (x, y) => '${y.value}'.compareTo('${x.value}'))) Fact(x.key, 'to ${dayMonYear('${x.value}')}', lead: BankMark(x.key, size: 30))]),
        Note('${app.device.captures ? '$severalFiles ' : ''}Add the next statement of each account now and then. Payments that are here already are not added again.', line: 'When to add more'),
        Pills([Btn('Add statements', () => openStatements(context), primary: true)]),
      ]),
    Fold('Your banks and cards', right: many({for (final x in b.section('accounts')) if (x['name'] != 'Cash') str(x, 'name'), ...b.myAccounts}.length, 'account'), [
      Txt.quiet(b.myAccounts.isEmpty && !b.section('accounts').any((a) => a['name'] != 'Cash') ? 'Pick the ones you use, or wait: they add themselves with their first alert.' : [for (final a in b.section('accounts')) if (a['name'] != 'Cash') str(a, 'name'), for (final a in b.myAccounts) if (!b.section('accounts').any((x) => x['name'] == a)) a].join(', ')),
      Pills([Btn('Choose', () => openAccounts(context)), if (app.device.captures && yes(b.s, 'smsOn')) Btn('My bank’s SMS is missing', () => openSenders(context))]),
    ]),
    Fold('Between your own accounts', right: b.ownNames.isEmpty ? null : many(b.ownNames.length, 'name'), const [OwnNames()]),
    Fold('Your categories', right: '${added.length} added', [
      const Txt.quiet('Tap one to change its name, icon or colour, or to hide it.'),
      const OwnCategories(),
    ]),
    _yourData(context),
    if (app.canLock || app.device.backsUp && !b.isNew) const _Safe(),
    if (app.device.captures) ...[
      const _Apps(),
      Fold('What the app ignored', [Facts([Fact('Login codes dropped', '${whole(map(b.s, 'stats'), 'codes')}'), Fact('Other alerts ignored', '${whole(map(b.s, 'stats'), 'skipped')}')])]),
    ],
    Fold('Privacy', [
      for (final (q, a) in privacy(app.device.captures)) ...[Txt(q, weight: 550), Txt.quiet(a), const SizedBox(height: 10)],
    ]),
    const _Looks(),
    ],
  ];
}

/// Where the data file is, on a device that does not read alerts itself.
class _File extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.app, d = app.device, b = app.book, s = b.s, l = context.look, have = b.hist != null, linked = str(s, 'cloud').isNotEmpty, error = str(s, 'syncError');
    final text = error.isNotEmpty
        ? error
        : !have
        ? 'Sorted shows what is in your finance.json: payments, budgets and plans. ${d.linksFile ? 'Pick the one in your synced folder, such as Google Drive, and the app keeps it up to date.' : 'It stays on this device.'}'
        : linked
        ? '${yes(s, 'pending') ? 'Updating the file in' : 'Up to date in'} ${str(s, 'cloudWhere')}${whole(s, 'synced') > 0 && !yes(s, 'pending') ? ', ${_when(b, whole(s, 'synced'))}' : ''}.'
        : d.linksFile
        ? 'Your data is in the app. Pick a file to keep up to date as well.'
        : 'Your data is on this device. Open a newer finance.json to update it, and save a copy to take your changes with you.';
    return Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Badge(error.isNotEmpty ? Ico.alert : have ? Ico.ok : Ico.wallet, error.isNotEmpty ? l.warn : have ? l.good : l.primary), const SizedBox(width: 13), Expanded(child: Txt(have ? 'Your data file' : 'Open your data file', size: 19, weight: 600))]),
          const SizedBox(height: 8),
          Txt.quiet(text, size: 15),
          Pills([
            Btn(have ? linked ? 'Change file' : 'Open a file' : 'Open finance.json', d.chooseFile, primary: !have),
            if (linked) Btn('Update now', d.sync),
            if (have && !linked && d.linksFile) Btn('Keep it in Google Drive', () => openDrive(context), primary: true),
            if (have && !linked) Btn('Save a copy', d.saveCopy),
          ]),
          const Note('Payment alerts are read on your Android phone. This device shows the same data and can change it.', line: 'Where new payments come from'),
        ],
      ),
    );
  }
}

/// The lock of the app and the backup of everything.
class _Safe extends StatelessWidget {
  const _Safe();
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, x = backupOf(app), on = yes(x, 'on'), error = str(x, 'error');
    return Panel(
      child: Column(
        children: [
          if (app.canLock) Line(lead: Badge(Ico.lock, l.primary), title: 'Lock Sorted', detail: app.lockOn ? 'On' : 'Off', onTap: () => openLock(context)),
          if (app.device.backsUp && !app.book.isNew)
            Line(
              lead: Badge(error.isNotEmpty ? Ico.alert : Ico.cloud, error.isNotEmpty ? l.warn : l.good),
              title: 'Backup',
              detail: error.isNotEmpty
                  ? 'Please check'
                  : !on
                  ? 'Everything in one file with a password'
                  : whole(x, 'at') == 0
                  ? 'No backup yet'
                  : 'Backed up ${backupWhen(app)}',
              detailColor: error.isNotEmpty ? l.warn : null,
              onTap: () => openBackup(context),
            ),
        ],
      ),
    );
  }
}

Widget _yourData(BuildContext context) {
  final app = context.app, b = app.book, s = b.s, l = context.look, d = app.device;
  final bad = [str(s, 'histError'), str(s, 'dataError')].where((x) => x.isNotEmpty);
  return Fold('Your data', right: b.hist == null ? null : '${number((list(b.hist, 'rows') ?? const []).length)} rows', [
    if (b.hist == null)
      const Txt.quiet('Your past payments and categories are not loaded yet.')
    else ...[
      Note('It all lives in finance.json: statements, captured payments, your edits, loans, budget and investments. ${d.linksFile ? 'The app keeps earlier versions in case something goes wrong.' : ''}', line: 'What is in the file'),
    ],
    for (final x in bad) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(x, size: 14, color: l.warn)),
    if (str(s, 'dataError').isEmpty && whole(s, 'dataSaved') > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Txt('Copy saved to ${str(s, 'dataWhere')}, ${_when(b, whole(s, 'dataSaved'))}', size: 14, color: l.good)),
    if (b.hist != null) Pills([Btn('Load an update', d.loadUpdate), Btn('Save a copy', d.saveCopy), if (d.linksFile && str(s, 'cloud').isNotEmpty) Btn('Earlier versions', () => _openCopies(context))]),
  ]);
}

Future<void> _openCopies(BuildContext context) async {
  final names = await context.act.device.copies();
  if (!context.mounted) return;
  openSheet(context, (c) => [
    const SheetTop('Earlier versions', above: 'Your data file'),
    const Padding(padding: EdgeInsets.only(top: 8), child: Txt.quiet('Tap one to save it as a separate file. Your current file is not changed.')),
    Panel(
      child: names.isEmpty
          ? const Nothing(Ico.wallet, 'None yet', 'The first one is kept when the app updates your file.')
          : Column(
              children: [
                for (final n in names)
                  () {
                    final at = int.tryParse(n.split('.').first) ?? 0;
                    return Line(lead: Badge(Ico.wallet, c.look.primary), title: dayName(c.app.book, dayAt(at)), detail: clockAt(at), onTap: () {
                      c.act.device.saveCopy(n);
                      Navigator.pop(c);
                    });
                  }(),
              ],
            ),
    ),
  ]);
}

// ---- The phone that reads the alerts ----

List<Widget> _phone(BuildContext context) {
  final app = context.app, b = app.book, s = b.s, l = context.look, d = app.device, on = b.ready, apps = (map(s, 'sources') ?? const {}).length, hidden = map(s, 'hidden') ?? const {}, sms = yes(s, 'smsOn'), cloud = str(s, 'cloud').isNotEmpty, full = yes(s, 'full');
  final remind = map(s, 'remind') ?? const <String, dynamic>{}, daily = yes(remind, 'on'), at = clock(whole(remind, 'h', 22), whole(remind, 'm')), notify = yes(s, 'notify'), last = whole(map(s, 'stats'), 'last'), found = whole(map(s, 'sms'), 'found'), error = str(s, 'syncError'), synced = whole(s, 'synced'), waiting = yes(s, 'pending') || synced == 0;
  Widget step(int i, String title, String text, List<Widget> buttons) => _Step(const [Ico.bell, Ico.phone, Ico.msg, Ico.wallet, Ico.bolt, Ico.tag][i], on[i], title, text, buttons);
  final steps = [
    step(0, 'App alerts', on[0] ? 'On' : 'For payments that your bank does not text. Turn on Sorted in the list that opens.', [if (!on[0]) ...[Btn('Open setting', () => d.ask('askNotifications')), Btn('It is greyed out', () => openBlocked(context, sms: false))]]),
    step(1, 'Apps to read', apps > 0 ? '${many(apps, 'app')} on' : 'Switch on your bank apps, Messages and Gmail below.', const []),
    step(
      2,
      'Bank SMS',
      sms ? 'On. Only messages from banks and the provident fund (EPFO) are opened, and login codes are dropped.${found > 0 ? ' $found past payments found.' : ''}' : 'Let the app read bank alerts in your SMS. It opens only messages from banks and the provident fund (EPFO).',
      [Btn(sms ? 'Turn off' : 'Turn on', () => d.ask('sms', [!sms]), primary: !sms), if (!yes(s, 'smsAllowed')) Btn('Android blocks it', () => openBlocked(context, sms: true))],
    ),
    step(
      3,
      'Your data file',
      error.isNotEmpty
          ? error
          : cloud
          ? '${waiting ? 'Updating the file in' : 'Up to date in'} ${str(s, 'cloudWhere')}${waiting ? '' : ', ${_when(b, synced)}'}'
          : full
          ? 'It is only on this phone so far. Keep it in Google Drive as a backup and to use it on other devices.'
          : 'Set up Sorted, or open the finance.json you already have.',
      [
        if (!cloud && !full) Btn('Set it up', () => app.setGuide(Stage.start), primary: true),
        if (!cloud && full) Btn('Set up Google Drive', () => openDrive(context), primary: true),
        Btn(cloud ? 'Change file' : full ? 'Use an existing file' : 'Open finance.json', d.chooseFile),
        if (cloud) Btn('Update now', d.sync),
        if (cloud) Btn(notInCloud(b) ? 'Move to Google Drive' : 'Other devices', () => openDrive(context)),
      ],
    ),
    step(4, 'Battery', on[4] ? 'No limits on this app' : batteryHelp(str(s, 'maker')).text, [if (!on[4]) Btn('Open battery setting', () => d.ask(batteryIn(str(s, 'maker'))))]),
    step(5, 'Daily reminder', !daily ? 'Off' : notify ? 'Every day at $at, to add missed payments and sort the day’s loose ones' : 'Set for $at. Allow notifications so it can show.', [
      if (daily && !notify) Btn('Allow notifications', () => d.ask('askPost'), primary: true),
      if (daily) Btn('Change time', () => d.ask('remindAt')),
      if (daily && notify) Btn('Show it now', () => d.ask('remindTest')),
      Btn(daily ? 'Turn off' : 'Turn on', () => d.ask('remind', [!daily])),
    ]),
  ];
  const notices = {'ask': 'Ask what a payment was for', 'limits': 'Warn when a budget is nearly used', 'newBill': 'Tell me when a card bill arrives', 'renew': 'Remind me before something ends', 'bills': 'Remind me of bills at 9 am', 'ahead': 'Warn before an account runs short', 'tax': 'Remind me of advance tax and proofs', 'meter': 'Ask for the kilometres after filling up', 'week': 'Weekly summary on Monday', 'payday': 'Tell me when my salary arrives', 'shared': 'Remind me if a shared cost has not come in'};
  // Bank SMS is all it takes. The rest is worth having, the file first. Which apps matters only with their alerts.
  final off = [for (final i in const [3, 2, 0, 1, 4, 5]) if (!on[i] && !(i == 2 && !b.reads) && !(i == 1 && !on[0]) && !(i == 4 && !on[0])) i];
  return [
    Panel(
      pad: true,
      child: Row(
        children: [
          Badge(b.reads ? Ico.ok : Ico.alert, b.reads ? l.good : l.warn, size: 52),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(b.reads ? 'Payments add themselves' : 'Payments do not add themselves yet', size: 19, weight: 600), Txt.quiet(last > 0 ? 'Last alert read ${_when(b, last)}' : 'No alerts read yet')])),
        ],
      ),
    ),
    if (!on[2] && !b.reads) Panel(child: steps[2]),
    if (off.isNotEmpty) Panel(title: 'Worth adding', child: Column(children: [for (final i in off) steps[i]])),
    if (b.reads) const BankCheck(),
    const FastWays(),
    if (on.contains(true)) Fold('What is on', right: '${on.where((x) => x).length}', pad: false, [for (final (i, x) in steps.indexed) if (on[i]) x]),
    Fold('Notifications', right: notify ? null : 'not allowed yet', rightColor: l.warn, [for (final x in {...notices, if (b.ours case final h?) ...{'homeShare': 'Tell me when ${h.theirName}’s share is in', 'homeBill': 'Tell me of home bills that nobody took', 'homeMonth': 'Tell me how the month at home ended'}}.entries) SwitchLine(x.value, yes(remind, x.key), (v) => d.ask('option', [x.key, v]))]),
    if (hidden.isNotEmpty)
      Panel(
        child: Line(
          lead: Badge(Ico.alert, l.warn),
          title: 'Android is hiding some alerts',
          detail: 'See how to fix it',
          onTap: () => openHidden(context),
        ),
      ),
  ];
}

class _Step extends StatelessWidget {
  const _Step(this.icon, this.done, this.title, this.text, this.buttons);
  final Ico icon;
  final bool done;
  final String title, text;
  final List<Widget> buttons;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Badge(done ? Ico.ok : icon, done ? context.look.good : context.look.primary, size: 36),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title, weight: 550), Txt.quiet(text), if (buttons.isNotEmpty) Pills(buttons)])),
      ],
    ),
  );
}

/// The apps whose alerts are read: yours first, then likely ones. The rest are a search away.
class _Apps extends StatefulWidget {
  const _Apps();
  @override
  State<_Apps> createState() => _AppsState();
}

class _AppsState extends State<_Apps> {
  static final _shared = RegExp(r'^(messages|messaging|sms|gmail|outlook|email|mail|truecaller)$', caseSensitive: false);
  final text = TextEditingController();
  List<Json> apps = const [];
  @override
  void initState() {
    super.initState();
    context.act.device.ask('apps').then((s) {
      if (mounted && s is String) setState(() => apps = (jsonDecode(s) as List).cast<Json>());
    });
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, s = app.book.s, l = context.look, on = map(s, 'sources') ?? const {}, hidden = map(s, 'hidden') ?? const {}, t = text.text.toLowerCase();
    int rank(Json a) => on.containsKey(a['pkg']) ? 0 : payingApps.hasMatch(str(a, 'label')) ? 1 : _shared.hasMatch(str(a, 'label')) ? 2 : 3;
    final shown = sorted([for (final a in apps) if (t.isEmpty ? rank(a) < 3 : str(a, 'label').toLowerCase().contains(t)) a], (a, b) {
      final x = rank(a) - rank(b);
      return x != 0 ? x : str(a, 'label').toLowerCase().compareTo(str(b, 'label').toLowerCase());
    });
    return Fold('Apps to read', right: '${on.length} on', [
      const Txt.quiet('Alerts from every app that is off are ignored.'),
      const SizedBox(height: 10),
      Field(text: text, hint: 'Find an app', changed: (_) => setState(() {})),
      const SizedBox(height: 6),
      if (shown.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Txt.quiet(t.isEmpty ? 'No bank apps found. Search for one above.' : 'No app with that name.')),
      for (final a in shown)
        () {
          final pkg = str(a, 'pkg'), name = str(a, 'label'), bank = payingApps.hasMatch(name), yes = on.containsKey(pkg), hid = hidden.containsKey(pkg);
          return Press(
            onTap: () => app.device.ask('source', [pkg, name, bank, !yes]),
            toggled: yes,
            label: name,
            firm: false,
            scale: 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 62),
              child: Row(
                children: [
                  Badge(null, bank ? l.primary : l.violet, letter: name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase()),
                  const SizedBox(width: 13),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(name, lines: 1), Txt(hid ? 'Some alerts hidden by Android' : bank ? 'Payment alerts' : 'Bank messages only', size: 14, color: hid ? l.warn : l.quiet)])),
                  Toggle(yes),
                ],
              ),
            ),
          );
        }(),
    ]);
  }
}
