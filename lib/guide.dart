import 'dart:convert';

import 'app.dart';
import 'book.dart';
import 'core/banks.dart' show banks;
import 'core/json.dart';
import 'core/ledger.dart' show keyOf;
import 'icons.dart';
import 'look.dart';
import 'pages/home.dart' show Enter;
import 'parts.dart';
import 'sheets/backup.dart';
import 'sheets/banks.dart';
import 'sheets/drive.dart';
import 'sheets/help.dart';
import 'sheets/language.dart';
import 'sheets/own.dart' show BankPicker, openDraftLimit;
import 'sheets/payment.dart' show CategoryPicker;
import 'sheets/statements.dart';
import 'suggest.dart';
import 'ui.dart';
import 'words.dart';

/// The first setup: one question on each screen, and every one can be skipped.
class Guide extends StatefulWidget {
  const Guide({super.key});
  @override
  State<Guide> createState() => _GuideState();
}

class _GuideState extends State<Guide> {
  final pay = TextEditingController(), skipped = <String>{}, off = <String>{};

  /// The limits as you changed them, or null while they are the suggested ones. [given] are those that were saved.
  List<Limit>? mine;
  final given = <String>{};
  final before = <Stage>[];

  /// Banks whose apps are on this phone.
  List<String> found = const [];
  bool picked = false, busy = false;
  bool payShown = false, wrong = false;
  int count = 0;

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void dispose() {
    pay.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final d = context.act.device;
    if (!d.captures) return;
    try {
      final names = [for (final a in jsonDecode('${await d.ask('apps') ?? '[]'}') as List) str(a as Json, 'label')];
      if (mounted) setState(() => found = [for (final b in banks) if (names.any(b.said.hasMatch)) b.name]);
    } catch (_) {
      // Then none are suggested.
    }
  }

  // ---- From one screen to the next ----
  void _go(Stage s) {
    final app = context.act;
    before.add(app.guide!);
    app.setGuide(s);
  }

  void _back() {
    final app = context.act;
    if (before.isNotEmpty) {
      app.setGuide(before.removeLast());
    } else if (app.guide != Stage.start && app.book.isNew) {
      app.setGuide(Stage.start);
    }
  }

  void _afterReading() => _go(shopsToSort(context.act.book).isEmpty ? Stage.pay : Stage.sort);
  void _afterPay() => _go(Stage.plan);

  Future<void> _begin() async {
    if (busy) return;
    busy = true;
    final app = context.act;
    if (app.book.isNew) await app.device.startFresh();
    busy = false;
    if (mounted) _go(Stage.banks);
  }

  Future<void> _banks() async {
    final app = context.act, b = app.book;
    // Those of the apps on this phone start switched on.
    if (!picked && b.myAccounts.isEmpty && found.isNotEmpty) await app.device.pref('accounts', found);
    if (mounted) _go(Stage.read);
  }

  void _finish() {
    final app = context.act;
    app.device.pref('startDay', app.book.today);
    app.setGuide(null);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, step = app.guide!;
    final (List<Widget> body, List<Widget> below, VoidCallback? skip) = switch (step) {
      Stage.start => _start(context),
      Stage.restore => _restore(context),
      Stage.banks => _pickBanks(b),
      Stage.read => _read(context),
      Stage.sort => _sort(context),
      Stage.pay => _pay(b),
      Stage.plan => _plan(context),
      Stage.done => _done(context),
    };
    final at = Stage.values.indexOf(step) - 1;
    return PopScope(
      canPop: step == Stage.start,
      onPopInvokedWithResult: (gone, _) {
        if (!gone) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (step != Stage.start)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 16, 0),
                      child: Row(
                        children: [
                          if (before.isNotEmpty || b.isNew) Key2(Ico.left, 'Back', _back) else const SizedBox(width: 46, height: 46),
                          Expanded(child: step == Stage.restore ? const SizedBox() : _Progress(at, Stage.values.length - 2)),
                          SizedBox(width: 76, child: skip == null ? null : Align(alignment: Alignment.centerRight, child: Link('Skip', skip))),
                        ],
                      ),
                    ),
                  Expanded(
                    child: Enter(
                      key: ValueKey(step),
                      dx: 22,
                      dy: 0,
                      child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 20), children: body),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Column(children: [for (final (i, x) in below.indexed) ...[if (i > 0) const SizedBox(height: 10), x]]),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _next(String text, VoidCallback? go) => Btn(text, go, primary: true, wide: true);
  List<Widget> _title(String title, String why) => [Heading(title), const SizedBox(height: 10), Txt(why, color: context.look.text2), const SizedBox(height: 8)];

  // ---- The screens ----
  (List<Widget>, List<Widget>, VoidCallback?) _start(BuildContext context) {
    final app = context.act, l = context.look, phone = app.device.captures;
    return (
      [
        const Align(alignment: Alignment.centerRight, child: ChooseLanguage()),
        const SizedBox(height: 12),
        Center(child: Ring([(l.hue('orange'), .34), (l.hue('green'), .2), (l.violet, .16), (l.hue('sky'), .12)], size: 132, width: 12, child: Sign(Ico.ok, size: 40, color: l.primary))),
        const SizedBox(height: 30),
        const Center(child: Heading('See where your money goes', align: TextAlign.center)),
        const SizedBox(height: 26),
        for (final (icon, title, text) in [
          (Ico.msg, phone ? 'It fills itself' : 'Bring your statements', phone ? 'Payments come from your bank’s SMS.' : 'It reads the PDF or Excel files of your bank.'),
          (Ico.target, 'It plans your month', 'What is safe to spend today, bills and limits.'),
          (Ico.shield, 'It stays with you', phone ? 'No account, no ads, and nothing is uploaded.' : 'No account and no ads. One file that you own.'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Row(children: [Badge(icon, l.primary), const SizedBox(width: 14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title, weight: 550), Txt.quiet(text, size: 15)]))]),
          ),
      ],
      [_next('Get started', _begin), Btn('Look around with sample data', app.trySample, wide: true), Btn('I already use Sorted', () => _go(Stage.restore), wide: true)],
      null,
    );
  }

  (List<Widget>, List<Widget>, VoidCallback?) _restore(BuildContext context) {
    final app = context.act, d = app.device, b = app.book, l = context.look, error = str(b.s, 'syncError');
    if (!b.isNew) {
      final n = b.all.length;
      return (
        [
          const SizedBox(height: 40),
          Center(child: Badge(Ico.ok, l.good, size: 72)),
          const SizedBox(height: 22),
          Center(child: Heading(n > 0 ? 'Welcome back' : 'Your file is open', align: TextAlign.center)),
          const SizedBox(height: 10),
          Txt(n > 0 ? '${many(n, 'payment')} found, the latest from ${dayMonYear(b.all.first.day)}.' : 'It has no payments yet.', align: TextAlign.center),
        ],
        [_next('Continue', () => d.captures && !yes(b.s, 'smsOn') ? _go(Stage.read) : _finish())],
        null,
      );
    }
    return (
      [
        ..._title('Bring your data over', 'Everything is in one file called finance.json. Open it here, and this device has it all.'),
        if (d.captures) ...const [
          HelpStep(1, 'Have Google Drive ready', text: 'Open the Drive app once. Use the Google account of your old phone.'),
          HelpStep(2, 'Tap “Choose the file” below', text: 'Your phone’s file screen opens. Tap the menu at the top left and choose Google Drive.', picture: Picture('Open from', ['Recent', 'Downloads', 'Google Drive'], tap: 2)),
          HelpStep(3, 'Open My Drive and tap finance.json', picture: Picture('My Drive', ['finance.json', 'Photos'], tap: 0)),
        ] else
          HelpStep(1, 'Find finance.json', text: d.linksFile ? 'It is in the Google Drive folder of this computer, or wherever you keep it.' : 'Download it from Google Drive first.'),
        if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Txt(error, color: l.warn)),
        const Note('Search for finance.json in the Google Drive app. If nothing shows, look in your other Google accounts. If you never saved it to Drive, open Sorted on the old phone, go to Setup, Your data, Save a copy, and send the file to yourself. Without the old phone, start new and add your bank statements.', line: 'I cannot find the file', inset: 4),
      ],
      [_next('Choose the file', d.chooseFile), if (d.keepsPapers) Btn('I have a locked backup', () => openBringBack(context), wide: true), Btn('Start new instead', _begin, wide: true)],
      null,
    );
  }

  (List<Widget>, List<Widget>, VoidCallback?) _pickBanks(Book b) => (
    [
      ..._title('Which banks and cards do you use?', 'This only names them. Sorted does not sign in to your bank.'),
      if (found.isNotEmpty) Txt.quiet('Your phone has the ${found.length == 1 ? 'app' : 'apps'} of ${found.take(4).join(', ')}.'),
      BankPicker(
        first: found,
        mine: picked || b.myAccounts.isNotEmpty ? b.myAccounts : found,
        set: (l) {
          setState(() => picked = true);
          context.act.device.pref('accounts', l);
        },
      ),
    ],
    [_next('Next', _banks)],
    () => _go(Stage.read),
  );

  (List<Widget>, List<Widget>, VoidCallback?) _read(BuildContext context) {
    final app = context.act, d = app.device, b = app.book, s = b.s, l = context.look, n = b.all.length, accounts = {for (final e in b.all) if (e.account.isNotEmpty) e.account}.length;
    final on = yes(s, 'smsOn'), working = on && whole(map(s, 'sms'), 'upto') == 0;
    if (working) {
      return (
        [
          const SizedBox(height: 60),
          Center(child: SizedBox.square(dimension: 64, child: CircularProgressIndicator(strokeWidth: 5, color: l.primary, backgroundColor: l.lift, value: context.still ? .4 : null))),
          const SizedBox(height: 28),
          const Center(child: Heading('Looking for payments', size: 24)),
          const SizedBox(height: 8),
          const Txt('In your bank messages of the last 90 days. This takes a few seconds.', align: TextAlign.center),
        ],
        const [],
        _afterReading,
      );
    }
    if (n > 0) {
      return (
        [
          const SizedBox(height: 40),
          Center(child: Badge(Ico.ok, l.good, size: 72)),
          const SizedBox(height: 22),
          Center(child: Heading('${many(n, 'payment')} found', align: TextAlign.center)),
          const SizedBox(height: 10),
          Txt('${accounts > 0 ? 'From ${many(accounts, 'account')}, back to ${dayMonYear(b.all.last.day)}.' : 'Back to ${dayMonYear(b.all.last.day)}.'}${on ? ' New ones add themselves from now on.' : ''}', align: TextAlign.center),
          const SizedBox(height: 18),
          Panel(child: Column(children: [for (final e in b.all.take(3)) Line(lead: Badge(l.signOf(e).$1, l.signOf(e).$2), title: e.payee.isEmpty ? (e.out ? 'Unknown payee' : 'Money received') : plainName(e.payee), detail: dayMonth(e.day), value: rs(e.paise, e.out ? '' : '+'))])),
          if (!on && d.captures) ...[const SizedBox(height: 14), Btn('Turn on bank SMS too', () => d.ask('sms', [true]), wide: true)],
          if (newSenders(b).firstOrNull case final x?) Panel(child: senderLine(context, x)),
          Link('Add a statement for older payments', () => openStatements(context), middle: true),
        ],
        [_next('Next', _afterReading)],
        null,
      );
    }
    if (on) {
      return (
        [
          ..._title('No payments found yet', 'There were no messages of banks that Sorted knows in the last 90 days. New ones will add themselves. A bank or card statement brings your past payments in.'),
          if (newSenders(b).firstOrNull case final x?) Panel(child: senderLine(context, x)),
          Link('My bank did send me SMS', () => openSenders(context), middle: true),
        ],
        [_next('Add a statement', () => openStatements(context)), Btn('Continue without', _afterReading, wide: true)],
        null,
      );
    }
    if (!d.captures) {
      return (
        [
          ..._title('Bring in your payments', 'Choose the account or card statements of your bank: PDF, Excel or CSV. Several at once is fine.'),
          const Note('They are read on this device. The files and their passwords are not kept or sent anywhere.', line: 'What happens with them', inset: 4),
        ],
        [_next('Choose statements', () => openStatements(context))],
        _afterReading,
      );
    }
    final refused = yes(s, 'smsRefused') && !yes(s, 'smsAllowed');
    return (
      [
        ..._title('Let your bank’s SMS fill it in', 'Sorted reads the SMS your bank sends about payments, and lists them for you. It also reads new ones while it is closed.'),
        const SizedBox(height: 6),
        for (final (icon, text) in const [(Ico.msg, 'Only messages from banks and the provident fund (EPFO) are opened. Your chats are not.'), (Ico.shield, 'Login codes are dropped.'), (Ico.phone, 'Everything stays on this phone. Nothing is uploaded.')])
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [Badge(icon, l.good), const SizedBox(width: 14), Expanded(child: Txt(text))])),
        if (refused)
          Panel(
            pad: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Txt('Android did not allow it', weight: 550), const Txt.quiet('If you did not say no yourself, Android blocked it. It takes a minute to change.'), Pills([Btn('Show me how', () => openBlocked(context, sms: true), primary: true)])]),
          ),
      ],
      [_next(refused ? 'Try again' : 'Turn on bank SMS', () => d.ask('sms', [true])), Btn('Add a bank statement instead', () => openStatements(context), wide: true)],
      _afterReading,
    );
  }

  (List<Widget>, List<Widget>, VoidCallback?) _sort(BuildContext context) {
    final app = context.act, b = app.book, l = context.look, x = shopsToSort(b, not: skipped, most: 1).firstOrNull;
    void next() => _go(Stage.pay);
    // Five are enough to see how it works. The rest waits under Review.
    if (x == null || count >= 5) {
      final left = b.toReview.length;
      return (
        [
          const SizedBox(height: 40),
          Center(child: Badge(Ico.ok, l.good, size: 72)),
          const SizedBox(height: 22),
          const Center(child: Heading('That is how it works', align: TextAlign.center)),
          const SizedBox(height: 10),
          Txt('Sorted remembers these places.${left > 0 ? ' ${left == 1 ? '1 more waits' : '$left more wait'} under Review, for when you have a minute.' : ''}', align: TextAlign.center),
        ],
        [_next('Next', next)],
        null,
      );
    }
    final e = x.entry;
    return (
      [
        ..._title('What are these?', 'Say it once, and payments like it are sorted too.'),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Txt(plainName(e.payee), size: 21, weight: 600),
              Txt.quiet('${many(x.count, 'payment')}, ${r0(x.paise)} in total', size: 15),
              const SizedBox(height: 16),
              CategoryPicker(
                key: ValueKey(e.id),
                options: b.categories,
                value: '',
                pick: (c) async {
                  if (busy) return;
                  busy = true;
                  skipped.add(keyOf(e.payee));
                  await app.tag(e, c);
                  app.hideToast();
                  busy = false;
                  if (mounted) setState(() => count++);
                },
              ),
            ],
          ),
        ),
        Link('I am not sure', () => setState(() => skipped.add(keyOf(e.payee))), middle: true),
      ],
      const [],
      next,
    );
  }

  (List<Widget>, List<Widget>, VoidCallback?) _pay(Book b) {
    final e = b.inHand > 0 ? null : likelyPay(b);
    if (pay.text.isEmpty && !payShown) {
      payShown = true;
      if (e != null) pay.text = numberText((e.paise / 100).roundToDouble());
      if (b.inHand > 0) pay.text = numberText(b.inHand / 100);
    }
    Future<void> save() async {
      final v = amountOf(pay.text);
      if (v == null || v <= 0) return setState(() => wrong = true);
      await context.act.device.pref('inHand', plain(v));
      if (mounted) _afterPay();
    }

    return (
      [
        ..._title('How much do you take home each month?', 'With it, Sorted works out what is safe to spend each day. A usual month is enough.'),
        Field(label: 'Take-home pay', text: pay, hint: '₹0', number: true, big: true, done: save),
        if (e != null) Note('${rs(e.paise)} came in on ${dayMonth(e.day)}${e.payee.isEmpty ? '' : ' from ${plainName(e.payee)}'}. Change it if that is not your pay.', inset: 4),
        if (wrong) Padding(padding: const EdgeInsets.only(top: 8), child: Txt('Enter an amount, or skip this.', size: 14, color: context.look.warn)),
      ],
      [_next('Next', save)],
      _afterPay,
    );
  }

  (List<Widget>, List<Widget>, VoidCallback?) _plan(BuildContext context) {
    final app = context.act, d = app.device, b = app.book, l = context.look, bills = likelyBills(b), limits = mine ?? likelyLimits(b), has = {...limited(b).difference(given), for (final x in limits) x.category};
    void change(List<Limit> l) => setState(() => mine = l);
    Widget row(String id, Widget lead, String title, String detail, String value) => Press(
      onTap: () => setState(() => off.contains(id) ? off.remove(id) : off.add(id)),
      toggled: !off.contains(id),
      label: '$title, $value',
      firm: false,
      scale: 1,
      child: Container(
        constraints: const BoxConstraints(minHeight: 66),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [lead, const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title, weight: 550, lines: 1), Txt.quiet(detail)])), Txt(value, weight: 550), const SizedBox(width: 12), Toggle(!off.contains(id))]),
      ),
    );
    Future<void> save() async {
      if (busy) return;
      busy = true;
      for (final x in bills) {
        if (!off.contains(x['key'])) await d.bill({'name': x['name'], 'amount': whole(x, 'paise') / 100, 'due': x['due'], 'monthly': true});
      }
      for (final n in given.difference({for (final x in limits) x.category})) {
        await d.limit({'category': n, 'limit': null, 'now': 0});
      }
      given.clear();
      for (final x in limits) {
        if (await d.limit({'category': x.category, 'limit': plain(x.limit / 100), 'now': plain(x.usual / 100)})) given.add(x.category);
      }
      mine = limits;
      busy = false;
      if (mounted) _go(Stage.done);
    }

    return (
      [
        if (bills.isEmpty && limits.isEmpty)
          ..._title('Do you want monthly limits?', 'Set one for a category you want to keep an eye on. You can also do it later under Plan.')
        else
          ..._title('A plan from your own payments', 'These are guesses from the payments seen so far. Tap a limit to change it. You can change all of it later under Plan.'),
        if (bills.isNotEmpty) Panel(title: 'Bills that repeat', child: Column(children: [for (final x in bills) row(str(x, 'key'), Badge(Ico.bell, l.primary), plainName(str(x, 'name')), 'Next on ${dayMonth(str(x, 'due'))}', r0(whole(x, 'paise')))])),
        if (limits.isNotEmpty)
          Panel(
            title: 'Monthly limits',
            right: Txt.quiet('${r0(limits.fold<int>(0, (t, x) => t + x.limit))} in all'),
            child: Column(
              children: [
                for (final (i, x) in limits.indexed)
                  Row(
                    children: [
                      Expanded(
                        child: Line(
                          lead: Badge(l.sign(x.category)?.$1 ?? Ico.tag, l.of(x.category)),
                          title: categoryName(x.category),
                          detail: x.usual > 0 ? 'Usually ${r0(x.usual)}' : 'Set by you',
                          value: r0(x.limit),
                          onTap: () => openDraftLimit(context, has, (y) => change([...limits]..[i] = y), old: x, remove: () => change([...limits]..removeAt(i))),
                        ),
                      ),
                      Padding(padding: const EdgeInsets.only(right: 6), child: Key2(Ico.x, 'Remove ${categoryName(x.category)}', () => change([...limits]..removeAt(i)))),
                    ],
                  ),
              ],
            ),
          ),
        Padding(padding: const EdgeInsets.only(top: 14), child: Btn('Add a limit', () => openDraftLimit(context, has, (y) => change([...limits, y])), icon: Ico.plus, wide: true)),
      ],
      [_next(bills.isEmpty && limits.isEmpty ? 'Next' : 'Use these', save)],
      () => _go(Stage.done),
    );
  }

  (List<Widget>, List<Widget>, VoidCallback?) _done(BuildContext context) {
    final app = context.act, b = app.book, l = context.look, d = app.device, n = b.all.length;
    return (
      [
        const SizedBox(height: 30),
        Center(child: Badge(Ico.ok, l.good, size: 72)),
        const SizedBox(height: 22),
        const Center(child: Heading('You are ready', align: TextAlign.center)),
        const SizedBox(height: 14),
        Panel(
          pad: true,
          child: Facts([
            Fact('Payments', n > 0 ? number(n) : 'None yet', color: n > 0 ? l.good : null),
            if (d.captures) Fact('Bank SMS', b.reads ? 'On' : 'Off', color: b.reads ? l.good : l.warn, detail: b.reads ? '' : 'Turn it on in Setup at any time'),
            Fact('Take-home pay', b.inHand > 0 ? r0(b.inHand) : 'Not set', color: b.inHand > 0 ? l.good : null),
          ]),
        ),
        if (d.linksFile && notInCloud(b))
          Panel(child: Line(lead: Badge(Ico.swap, l.primary), title: 'Keep a backup in Google Drive', detail: 'If you lose this device, your data is safe', onTap: () => openDrive(context), wrap: true)),
      ],
      [_next('Open Sorted', _finish)],
      null,
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.at, this.of);
  final int at, of;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return Semantics(
      label: 'Stage $at of $of',
      child: Row(children: [for (var i = 1; i <= of; i++) Expanded(child: Container(height: 4, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: i <= at ? l.primary : l.lift, borderRadius: BorderRadius.circular(4))))]),
    );
  }
}
