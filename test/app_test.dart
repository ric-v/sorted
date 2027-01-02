import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/book.dart';
import 'package:sorted/core/banks.dart' show banks;
import 'package:sorted/core/intake.dart';
import 'package:sorted/device/device.dart' show Picked;
import 'package:sorted/icons.dart';
import 'package:sorted/look.dart';
import 'package:sorted/marks.dart';
import 'package:sorted/pages/home.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/pages/money.dart';
import 'package:sorted/sheets/banks.dart';
import 'package:sorted/sheets/categories.dart';
import 'package:sorted/sheets/help.dart';
import 'package:sorted/sheets/others.dart';
import 'package:sorted/sheets/pay.dart';
import 'package:sorted/sheets/payment.dart';
import 'package:sorted/sheets/statements.dart';
import 'package:sorted/shell.dart';
import 'package:sorted/ui.dart';

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot, start, through;

/// What people do in the app, tapped through on made-up data.
void main() {
  setUpAll(loadFonts);
  setUp(Fold.open.clear);
  BuildContext at(WidgetTester t) => t.element(find.byType(Shell));
  Finder key(String label) => find.bySemanticsLabel(label);
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  testWidgets('adds an expense with a split and a tag', (t) async {
    final d = FakeDevice(), app = await start(t, d), before = app.book.safe!.today;
    await tap(t, key('Add something'));
    await shot(t, 'sheet-plus');
    await tap(t, find.text('An expense'));
    await shot(t, 'sheet-add');
    await t.enterText(find.byType(TextField).at(1), '500');
    await t.enterText(find.byType(TextField).at(2), 'Corner Cafe');
    await tap(t, find.text('Eating out').last);
    await tap(t, find.text('Tags, split and receipt'));
    await tap(t, find.text('Split with someone'));
    await t.enterText(find.widgetWithText(TextField, 'Name'), 'Asha');
    await tap(t, find.text('Add').last);
    expect(find.text('Your part is ₹250. Only that counts as spending.'), findsOneWidget);
    await tap(t, find.text('New tag'));
    await t.enterText(find.widgetWithText(TextField, 'Beach trip'), '#Hills');
    await tap(t, find.text('Add').last);
    await shot(t, 'sheet-add-full');
    await tap(t, find.text('Save'));
    final e = app.book.all.firstWhere((e) => e.payee == 'Corner Cafe' && e.day == app.book.today);
    expect((e.paise, e.mine, e.category, e.tags, e.account), (50000, 25000, 'Eating out and delivery', 'Hills', 'Cash'));
    expect(app.book.safe!.today - before, 25000);
    app.goPlan(Plan.shared);
    await t.pumpAndSettle();
    await tap(t, find.text('Asha'));
    await shot(t, 'sheet-debt');
    await tap(t, find.text('Paid back'));
    expect(app.book.debts, isEmpty);
    expect(find.text('All paid back'), findsOneWidget);
  });

  testWidgets('sorting a payment tags the ones like it, and can be undone', (t) async {
    final d = FakeDevice(), app = await start(t, d);
    for (var i = 0; i < 3; i++) {
      await d.add({'payee': 'Moss Lane Stores', 'amount': 100 + i, 'category': '', 'account': 'Kotak', 'note': '', 'tags': '', 'split': []});
    }
    app.go(Tab.review);
    await t.pumpAndSettle();
    expect(find.text('Moss Lane Stores'), findsOneWidget);
    await tap(t, find.text('Shopping'));
    expect(app.book.all.where((e) => e.payee == 'Moss Lane Stores' && e.category == 'Shopping').length, 3);
    expect(find.text('2 more like Moss Lane Stores tagged Shopping'), findsOneWidget);
    await shot(t, 'review-toast');
    await tap(t, find.text('Undo').last);
    expect(app.book.all.where((e) => e.payee == 'Moss Lane Stores' && e.category == 'Shopping').length, 1);
    await t.pump(const Duration(seconds: 13));
  });

  testWidgets('a card pushed to the left is skipped', (t) async {
    final app = await start(t, FakeDevice());
    app.go(Tab.review);
    await t.pumpAndSettle();
    final first = app.book.toReview[0].payee, second = app.book.toReview[1].payee;
    expect(find.text(first), findsOneWidget);
    await t.drag(find.text(first), const Offset(-160, 0));
    await t.pumpAndSettle();
    expect(find.text(second), findsOneWidget);
    expect(app.book.toReview.length, 2);
  });

  testWidgets('search understands amounts and months, and opens pages', (t) async {
    final app = await start(t, FakeDevice());
    await t.tap(find.byType(TextField).first);
    await t.pumpAndSettle();
    expect(app.tab, Tab.find);
    await t.enterText(find.byType(TextField).first, 'over 5000 october');
    await t.pumpAndSettle();
    await shot(t, 'find-words');
    final want = app.book.all.where((e) => e.day.startsWith('2026-10') && e.paise > 500000).length;
    expect(find.textContaining('$want payment'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'car loan');
    await t.pumpAndSettle();
    await tap(t, find.text('Loans').first);
    expect((app.tab, app.plan), (Tab.plan, Plan.loan));
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, '');
    expect(app.back(), true);
    expect(app.plan, Plan.overview);
  });

  testWidgets('budget, bills, payday, loan and Home can be changed', (t) async {
    final d = FakeDevice(), app = await start(t, d);
    app.goPlan(Plan.budget);
    await t.pumpAndSettle();
    await tap(t, find.text('Groceries'));
    await shot(t, 'sheet-budget');
    await t.enterText(find.byType(TextField).at(1), '9000');
    await tap(t, find.text('Save'));
    expect(app.book.budget(app.month).firstWhere((r) => r.name == 'Groceries').limit, 900000);

    openBill(at(t), null);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(1), 'Gym');
    await t.enterText(find.byType(TextField).at(2), '1,500');
    await shot(t, 'sheet-bill');
    await tap(t, find.text('Save'));
    expect(app.book.upcoming.any((b) => b['name'] == 'Gym' && b['paise'] == 150000), true);

    app.goPlan(Plan.payday);
    await t.pumpAndSettle();
    final fund = app.book.fund;
    await tap(t, find.text('Move to the emergency fund'));
    expect(app.book.steps(app.book.paydayMonth).done, {'fund'});
    expect(app.book.fund, greaterThan(fund));
    await tap(t, find.text('Move to the emergency fund'));
    expect(app.book.fund, fund);

    app.goPlan(Plan.loan);
    await t.pumpAndSettle();
    await t.ensureVisible(find.byType(Slider));
    await t.drag(find.byType(Slider), const Offset(60, 0));
    await t.pumpAndSettle();
    expect(app.book.extraLoan, isNot(5000));

    app.go(Tab.home);
    await t.pumpAndSettle();
    openHomeEditor(at(t));
    await t.pumpAndSettle();
    await shot(t, 'sheet-edit-home');
    await tap(t, find.text('Money in and out'));
    // One more part than fits on the screen: back to the top.
    await t.drag(find.text('Money in and out').last, const Offset(0, 600));
    await t.pumpAndSettle();
    await tap(t, find.byWidgetPredicate((w) => w is Key2 && w.icon == Ico.x));
    expect(app.book.pref('homeView')['on'], contains('flow'));
  });

  testWidgets('every sheet and Home section opens on a small phone', (t) async {
    final d = FakeDevice(phone: true, extra: {'sources': {'com.kotak': {'label': 'Kotak811'}}, 'hidden': {'com.kotak': 1}, 'remind': {'on': true, 'h': 22, 'm': 0}}), app = await start(t, d, size: const Size(320, 640));
    await d.pref('homeView', {'order': [], 'on': ['need', 'look', 'latest', 'plans', 'bills', 'money', 'owe', 'where', 'pay', 'flow', 'tiles']});
    await t.pumpAndSettle();
    await through(t, 'small-home-full');
    for (final x in ['Days', 'Accounts', 'Months']) {
      await tap(t, find.text(x));
      await shot(t, 'small-look-$x');
    }
    final b = app.book, sheets = <String, void Function(BuildContext)>{
      'safe': openSafe,
      'day': (c) => openDay(c, '2026-12-20'),
      'account': (c) => openAccount(c, 'Kotak'),
      'card': (c) => openAccount(c, 'HDFC card'),
      'rent': (c) => openBudgetLine(c, b.budget(b.thisMonth).firstWhere((r) => r.share > 0).name),
      'bills': openBills,
      'bill': (c) => openBill(c, b.upcoming.first),
      'categories': (c) => openCategories(c, b.thisMonth),
      'payment': (c) => openPayment(c, b.all.first),
      'category': openCategory,
      'category-edit': (c) => openCategory(c, 'Groceries'),
      'categories-own': openOwnCategories,
    };
    for (final MapEntry(:key, :value) in sheets.entries) {
      value(at(t));
      await t.pumpAndSettle();
      await shot(t, 'small-sheet-$key');
      Navigator.of(at(t)).popUntil((r) => r.isFirst);
      await t.pumpAndSettle();
    }
    Fold.open.addAll(['Steps that are on', 'Notifications', 'Apps to read', 'Your data', 'What the app ignored']);
    app.go(Tab.setup);
    await t.pumpAndSettle();
    await through(t, 'small-phone-setup');
    await tap(t, find.text('HDFC Bank').last);
    expect(d.asked, contains('source'));
  });

  testWidgets('all accounts and cards on one page, and two names for one card can be joined', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d);
    String card(int n) => 'Spent Rs.$n On HDFC Bank Card ${n}000 At TEA STALL On 2026-12-26:10:11:12.';
    takeIn(d.ledger, 'sms', false, 'SMS', 'VM-HDFCBK-S', card(3), now - 60000);
    takeIn(d.ledger, 'sms', false, 'SMS', 'VM-HDFCBK-S', card(4), now - 50000);
    takeIn(d.ledger, 'sms', false, 'SMS', 'VM-IDFCFB-S', 'Your A/C XXXXXXX1234 is debited by INR 275.00 on 26/12/26 10:11. New Bal :INR 725.00. Info: UPI/DMART. IDFC FIRST Bank', now - 40000);
    d.show();
    await t.pumpAndSettle();
    final b = app.book, pots = b.pots(b.thisMonth), second = pots.firstWhere((p) => p.name == 'HDFC card 4000'), idfc = pots.firstWhere((p) => p.name == 'IDFC Bank');
    expect((second.label, second.digits, second.flow.out, second.card), ('HDFC card', '4000', 400, true));
    expect((idfc.balance, idfc.digits), (72500, '1234'));
    expect(b.inAccounts, b.balances.entries.where((e) => !isCard(e.key)).fold<int>(0, (n, e) => n + e.value.paise));
    await tap(t, find.byType(MoneyPanel));
    expect(app.tab, Tab.money);
    await through(t, 'money');
    await tap(t, find.text('  •• 4000'));
    await shot(t, 'sheet-account-card');
    await tap(t, find.text('This is the same as another card'));
    await shot(t, 'sheet-account-join');
    await tap(t, find.widgetWithText(Line, 'HDFC card').last);
    expect(app.book.pots(b.thisMonth).map((p) => p.name), isNot(contains('HDFC card 4000')));
    expect(app.book.all.where((e) => e.account == 'HDFC card' && e.paise == 400).length, 1);
    expect(app.back(), true);
    expect(app.tab, Tab.home);
  });

  testWidgets('asks about a sender that may be a bank', (t) async {
    final d = FakeDevice(phone: true, extra: {'smsOn': true}), app = await start(t, d);
    d.ledger.box('sms')['others'] = <String, dynamic>{'MYCOOP': 12, 'ACMEFN': 2};
    d.senders = {'MYCOOP': 12, 'ACMEFN': 2, 'SHOPPY': 40};
    d.show();
    await t.pumpAndSettle();
    await shot(t, 'home-sender');
    await tap(t, find.text('Is MYCOOP your bank?'));
    await t.enterText(find.byType(TextField).last, 'Town Co-op');
    await t.pumpAndSettle();
    await shot(t, 'sheet-sender');
    await tap(t, find.text('Add “Town Co-op”'));
    await shot(t, 'sheet-sender-done');
    expect(find.text('1 payment found'), findsOneWidget);
    expect((app.book.all.first.account, app.book.all.first.payee), ('Town Co-op', 'TEA STALL'));
    await tap(t, find.text('Done'));
    // The next one is asked about, and "no" is remembered.
    await tap(t, find.text('Is ACMEFN your bank?'));
    await tap(t, find.text('It is not my bank'));
    expect(find.textContaining('your bank?'), findsNothing);
    // From Setup every sender can be found.
    Fold.open.add('Your banks and cards');
    app.go(Tab.setup);
    await t.pumpAndSettle();
    await tap(t, find.text('My bank’s SMS is missing'));
    await shot(t, 'sheet-senders');
    await tap(t, find.text('SHOPPY'));
    expect(find.text('Which bank is SHOPPY?'), findsOneWidget);
  });

  test('every bank picture is there, and the others have letters', () {
    for (final p in bankPictures) {
      expect(File(p).existsSync(), true, reason: p);
    }
    expect(Directory('assets/banks').listSync().length, bankPictures.length);
    expect([for (final b in banks) b.name].where((n) => pictureOf(n).isNotEmpty).length, bankPictures.length);
    expect(['South Indian Bank', 'slice', 'OneCard credit card', 'Bank', 'Federal Bank 1234'].map(initials), ['SI', 'S', 'O', 'B', 'F']);
  });

  testWidgets('works with no data yet', (t) async {
    final d = FakeDevice(file: false), app = await start(t, d);
    await shot(t, 'empty-home');
    for (final x in Tab.values) {
      app.go(x);
      await t.pumpAndSettle();
    }
    for (final x in Plan.values) {
      app.goPlan(x);
      await t.pumpAndSettle();
    }
    app.go(Tab.home);
    await t.pumpAndSettle();
    await tap(t, find.text('I already use Sorted'));
    expect(app.guide, Stage.restore);
  });

  testWidgets('someone new types everything in', (t) async {
    final d = FakeDevice(file: false, phone: true), app = await start(t, d);
    Future<void> put(String label, String v) async {
      final f = find.ancestor(of: find.text(label), matching: find.byType(Field));
      await t.ensureVisible(f.first);
      await t.enterText(find.descendant(of: f.first, matching: find.byType(EditableText)), v);
      await t.pumpAndSettle();
    }

    Future<void> save(String label, String v) async {
      final f = find.ancestor(of: find.text(label), matching: find.byType(SaveField));
      await t.enterText(find.descendant(of: f.first, matching: find.byType(EditableText)), v);
      await tap(t, find.descendant(of: f.first, matching: find.text('Save')));
    }

    Future<void> plan(Plan p) async {
      app.goPlan(p);
      await t.pumpAndSettle();
    }

    unawaited(d.startFresh());
    await t.pumpAndSettle(const Duration(milliseconds: 100));
    app.go(Tab.setup);
    await t.pumpAndSettle();
    await through(t, 'new-setup');
    app.go(Tab.home);
    await t.pumpAndSettle();
    expect(find.text('Welcome to Sorted'), findsNothing);
    await through(t, 'new-home');
    await tap(t, find.text('Add your take-home pay'));
    await shot(t, 'new-payday-empty');
    await save('Take-home pay', '80,000');
    expect(d.ledger.prefOf('inHand'), 80000);
    await through(t, 'new-payday');

    await plan(Plan.budget);
    await tap(t, find.text('Add a limit'));
    await tap(t, find.text('Groceries').last);
    await put('Monthly limit', '6000');
    await shot(t, 'new-limit');
    await tap(t, find.text('Save'));
    expect(app.book.budget(app.book.thisMonth).any((r) => r.limit != null), true);

    await plan(Plan.loan);
    for (final (name, left) in [('Home loan', '20,00,000'), ('Bike loan', '60000')]) {
      await tap(t, find.text('Add a loan'));
      await put('Name', name);
      await put('Left to pay today', left);
      await put('EMI', name == 'Home loan' ? '25000' : '5000');
      await put('Day of the month the EMI goes out', '5');
      await put('Interest rate, in % a year', '8.5');
      await shot(t, 'new-loan-form');
      await tap(t, find.text('Save'));
    }
    expect([for (final x in app.book.loans) x.balance], [2000000.0, 60000.0]);
    await through(t, 'new-loans');
    await plan(Plan.wealth);
    await tap(t, find.text('Add something you own'));
    await shot(t, 'own-kinds');
    await tap(t, find.text('PPF'));
    await put('Worth today', '150000');
    await shot(t, 'own-ppf');
    await tap(t, find.text('Save').last);
    await tap(t, find.text('Add something you own'));
    await tap(t, find.text('Gold'));
    await tap(t, find.text('Save').last);
    expect(find.text('Fill in the weight in grams.'), findsOneWidget);
    await put('Name', 'Bangles');
    await put('Weight in grams', '24.5');
    await tap(t, find.text('22 carat'));
    await tap(t, find.text('Save').last);
    expect(find.textContaining('get the price of gold and silver first'), findsOneWidget);
    await tap(t, find.text('Get today’s price'));
    expect(find.text('₹2,69,304'), findsOneWidget);
    await shot(t, 'own-gold');
    await tap(t, find.text('Save').last);
    await tap(t, find.text('Add something you own'));
    await tap(t, find.text('Crypto'));
    await put('Which coin', 'Bitcoin');
    await put('How much you have', '0.0125');
    await put('Worth today, if you know it', '90000');
    await tap(t, find.text('Save').last);
    await tap(t, find.text('Add something you own'));
    await tap(t, find.text('Car or bike').last);
    await put('Name', 'Scooter');
    await put('Worth today', '55000');
    await tap(t, find.text('Save').last);
    expect([for (final x in app.book.myThings) x.paise], [15000000, 26930400, 9000000, 5500000]);
    Fold.open.addAll(['Retirement savings', 'Gold and silver', 'Property and things']);
    app.go(Tab.home);
    await plan(Plan.wealth);
    await through(t, 'new-wealth');
    await plan(Plan.tax);
    await save('Yearly salary before tax', '1200000');
    await through(t, 'new-tax');
    await plan(Plan.overview);
    await through(t, 'new-overview');
    app.go(Tab.home);
    await t.pumpAndSettle();
    await through(t, 'new-home-filled');
    expect(find.text('Add your take-home pay'), findsNothing);

    app.go(Tab.setup);
    await t.pumpAndSettle();
    await tap(t, find.text('Your banks and cards'));
    await tap(t, find.text('Choose'));
    await tap(t, find.text('SBI'));
    await shot(t, 'new-accounts');
    expect(app.book.accounts, contains('SBI'));
  });

  testWidgets('the opening logo lifts onto Home', (t) async {
    t.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = App(FakeDevice());
    await t.pumpWidget(SortedApp(app));
    for (var i = 0; i < 17; i++) {
      await t.pump(const Duration(milliseconds: 100));
      await shot(t, 'hello-${'$i'.padLeft(2, '0')}');
    }
    await t.pumpAndSettle();
    expect(app.opened, true);
    expect(find.text('Safe to spend today'), findsOneWidget);
    await tap(t, find.text('Safe to spend today'));
    expect(app.tab, Tab.home);
    await tap(t, find.text('Safe to spend today'));
    expect(find.text('How it is worked out'), findsOneWidget);
  });

  /// Reading runs away from the screens, so it needs real time.
  Future<void> settle(WidgetTester t, Finder f) async {
    for (var i = 0; i < 100 && f.evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
  }

  Picked file(String n) => (name: n, bytes: File('test/statements/$n').readAsBytesSync());
  final reading = find.textContaining('Reading, ');
  Future<void> settled(WidgetTester t) async {
    for (var i = 0; i < 200 && reading.evaluate().isNotEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
  }

  testWidgets('someone new starts with one locked statement, checks it and adds it', (t) async {
    final d = FakeDevice(file: false, phone: true)..picked = [file('sbi.pdf')], app = await start(t, d);
    await shot(t, 'welcome');
    await t.tap(find.text('Start with a statement'));
    await settle(t, find.text('This statement has a password'));
    await t.enterText(find.byType(TextField).last, 'nope');
    await t.tap(find.text('Open'));
    await settle(t, find.textContaining('does not open the file'));
    await shot(t, 'statement-locked');
    await t.enterText(find.byType(TextField).last, 'ASHA1234');
    await t.tap(find.text('Open'));
    await settle(t, find.text('Check the statement'));
    expect(find.text('The payments add up to the balances on the statement.'), findsOneWidget);
    await shot(t, 'statement-check');
    await tap(t, find.text('Payments read'));
    await shot(t, 'statement-check-list');
    await tap(t, find.text('Add payments'));
    expect(find.text('60 payments added'), findsOneWidget);
    expect(app.book.all.where((e) => e.account == 'SBI').length, 60);
    await shot(t, 'statement-added');
    await tap(t, find.text('Done'));
    app.go(Tab.setup);
    await t.pumpAndSettle();
    await tap(t, find.text('Bank and card statements'));
    await shot(t, 'setup-statements');
    app.go(Tab.home);
    await t.pumpAndSettle();
    await shot(t, 'home-after-statement');
  });

  testWidgets('several statements are read, checked and added together', (t) async {
    final d = FakeDevice(file: false, phone: true), app = await start(t, d), bad = (name: 'list.csv', bytes: Uint8List.fromList('a,b\n1,2'.codeUnits));
    // Two locked files with one password, a card of the same bank with another number, and one that is no statement.
    d.picked = [file('sbi.pdf'), (name: 'sbi copy.pdf', bytes: Uint8List.fromList([...file('sbi.pdf').bytes, 10])), file('hdfccard.pdf'), file('hdfc.pdf'), bad, file('odd.txt')];
    await t.tap(find.text('Start with a statement'));
    await settle(t, find.text('Your statements'));
    await settled(t);
    expect(find.text('Needs its password'), findsNWidgets(2));
    expect(find.text('Could not be read'), findsOneWidget);
    expect(find.text('1 line to check'), findsOneWidget);
    expect(find.text('Add all 2'), findsOneWidget);
    await shot(t, 'statements-list');

    await tap(t, find.text('sbi.pdf'));
    await t.enterText(find.byType(TextField).last, 'ASHA1234');
    await t.tap(find.text('Open'));
    await settle(t, find.text('Check the statement'));
    await tap(t, find.text('Looks right'));
    expect(find.text('Needs its password'), findsNothing);
    await tap(t, find.text('1 line to check'));
    await tap(t, find.text('Looks right'));
    await tap(t, find.text('list.csv'));
    await tap(t, find.text('Leave it out'));

    // Choosing the same file again changes nothing.
    d.picked = [file('hdfc.pdf'), file('icici.pdf')];
    await tap(t, find.text('More files'));
    await settled(t);
    await shot(t, 'statements-ready');
    await tap(t, find.text('Add all 6'));
    // The copy adds nothing: 60 + 35 + 70 + 40, and 4 of the odd one.
    expect(find.text('209 payments added'), findsOneWidget);
    expect(find.text('Already here'), findsOneWidget);
    expect({for (final e in app.book.all) e.account}, {'SBI', 'SBI 1234', 'HDFC Bank', 'HDFC card', 'ICICI Bank'});
    await shot(t, 'statements-added');
    await tap(t, find.text('Undo'));
    expect(app.book.all, isEmpty);
    expect(app.book.through, isEmpty);
  });

  testWidgets('columns nobody knows can be matched once', (t) async {
    (String, String, Uint8List) made(String n, String v) => (n, v, Uint8List.fromList(v.codeUnits));
    final one = made('co-op.csv', 'Kundan Co-op\nWhen,Tale,Gone,Came\n01/12/2026,MEERA STORES,450.50,\n05/12/2026,ACME WIDGETS,,"60,000.00"\n09/12/2026,CORNER CAFE,320.00,'), two = made('co-op 2.csv', 'When,Tale,Gone,Came\n11/12/2026,BOOK HOUSE,99.00,');
    final d = FakeDevice(file: false, phone: true)..picked = [(name: one.$1, bytes: one.$3)], app = await start(t, d);
    await t.runAsync(d.startFresh);
    app.goPlan(Plan.wealth);
    await t.pumpAndSettle();
    await tap(t, find.text('Choose files'));
    await settle(t, find.text('Match the columns'));
    await shot(t, 'columns-ask');
    await tap(t, find.text('Match the columns'));
    await settle(t, find.text('What is in each column?'));
    await shot(t, 'columns-0');
    await tap(t, find.text('Gone'));
    await shot(t, 'columns-1');
    await tap(t, find.text('Money out'));
    await tap(t, find.text('Came'));
    await tap(t, find.text('Money in'));
    await shot(t, 'columns-2');
    await tap(t, find.text('Read the file'));
    await settle(t, find.text('Something is in the wrong place'));
    await through(t, 'columns-read');
    d.picked = [(name: two.$1, bytes: two.$3)];
    await tap(t, find.text('Add more files'));
    await settled(t);
    // The second file of this kind is read without asking.
    expect(find.text('Match the columns'), findsNothing);
    await shot(t, 'columns-both');
  });

  testWidgets('investments come in from an account statement and a broker report', (t) async {
    const report = 'Client ID,AB1234\nTradewise Exits from 2026-04-01 to 2026-12-24\nF&O\nSymbol,Entry Date,Exit Date,Quantity,Buy Value,Sell Value,Profit,Brokerage\nNIFTY2651424000CE,2026-05-05,2026-05-07,75,7500,9000,1500,40';
    final d = FakeDevice(file: false, phone: true)..picked = [file('cas.pdf')], app = await start(t, d);
    await t.runAsync(d.startFresh);
    app.goPlan(Plan.wealth);
    await t.pumpAndSettle();
    await shot(t, 'invest-empty');
    await tap(t, find.text('Choose files'));
    await settle(t, find.text('This statement has a password'));
    await t.enterText(find.byType(TextField).last, 'ABCDE1234F');
    await t.tap(find.text('Open'));
    await settle(t, find.text('Check your investments'));
    expect(find.text('This adds up to the total in the report.'), findsOneWidget);
    await through(t, 'invest-check');
    d.picked = [(name: 'report.csv', bytes: Uint8List.fromList(report.codeUnits)), (name: 'holdings.csv', bytes: Uint8List.fromList('Scrip Name,ISIN,Total Qty,Avg. Price,LTP,Current Value\nRIVER,INE111A01014,60,2000,2500,150000'.codeUnits))];
    await tap(t, find.text('Add more files'));
    await settled(t);
    expect(find.text('Choose the broker'), findsOneWidget);
    await shot(t, 'invest-list');
    await tap(t, find.text('holdings.csv'));
    await shot(t, 'invest-broker');
    await tap(t, find.text('Upstox'));
    await tap(t, find.text('Looks right'));
    await tap(t, find.text('Zerodha'));
    await shot(t, 'invest-profits');
    await tap(t, find.text('Looks right'));
    await tap(t, find.text('Add all 3'));
    expect(find.text('Investments added'), findsOneWidget);
    expect(app.book.worth.invested, 34330050);
    await shot(t, 'invest-added');
    await tap(t, find.text('Done'));
    Fold.open.addAll(['Indian shares and ETFs', 'Profit booked']);
    app.go(Tab.home);
    app.goPlan(Plan.wealth);
    await t.pumpAndSettle();
    await through(t, 'invest-wealth');
    d.values = {'INF444D01AB1': [60, '2026-12-24']};
    final before = app.book.worth.invested;
    await tap(t, find.text('Get the prices'));
    expect(app.book.worth.invested, before + 1000500);
    await tap(t, find.text('Every day, when I open Sorted'));
    expect((d.extra['funds'] as Map)['daily'], true);
    await shot(t, 'invest-values');
    expect(app.book.foYears, ['2026-27']);
    app.goPlan(Plan.fo);
    await t.pumpAndSettle();
    await shot(t, 'invest-fo');
  });

  testWidgets('a file that is no statement says so', (t) async {
    final d = FakeDevice()..picked = [(name: 'list.csv', bytes: Uint8List.fromList('a,b\n1,2'.codeUnits))];
    await start(t, d);
    openStatements(at(t));
    await settle(t, find.text('This one did not work'));
    expect(find.textContaining('No payments or investments were found'), findsOneWidget);
    await shot(t, 'statement-wrong');
    await tap(t, find.text('Close'));
    expect(find.text('This one did not work'), findsNothing);
  });

  testWidgets('Google Drive is explained, and seen when it works', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d);
    await tap(t, find.text('Back up to Google Drive'));
    expect(find.textContaining('choose Google Drive'), findsOneWidget);
    await shot(t, 'drive-phone');
    await tap(t, find.text('Choose the place'));
    expect(d.asked.last, 'chooseFile');
    d.extra.addAll({'cloud': 'content://x', 'cloudWhere': 'this phone', 'synced': 1});
    d.show();
    await t.pumpAndSettle();
    expect(find.textContaining('on this phone only'), findsOneWidget);
    d.extra['cloudWhere'] = 'Google Drive';
    d.show();
    await t.pumpAndSettle();
    expect(find.text('Your file is in Google Drive'), findsOneWidget);
    await tap(t, find.text('Use it on another device too'));
    await shot(t, 'drive-done');
    await tap(t, find.text('Done'));
    expect(find.text('Back up to Google Drive'), findsNothing);
    expect(app.tab, Tab.home);
  });

  testWidgets('a flatmate who pays each month counts in the plan', (t) async {
    final d = FakeDevice(file: false, phone: true), app = await start(t, d);
    unawaited(d.startFresh());
    await t.pumpAndSettle(const Duration(milliseconds: 100));
    await d.pref('inHand', 50000);
    await t.pumpAndSettle();
    final before = app.book.safe!.pool;
    expect(app.book.categories, containsAll(['Household bills', 'Education']));
    expect(app.book.categories, isNot(contains('Wedding')));
    app.goPlan(Plan.shared);
    await t.pumpAndSettle();
    await tap(t, find.text('Add a monthly share'));
    await t.enterText(find.byType(TextField).at(1), 'Ravi Kumar');
    await t.enterText(find.byType(TextField).at(2), '9000');
    await tap(t, find.text('Save'));
    await shot(t, 'shared-own');
    expect(app.book.safe!.pool - before, 900000);
    expect(app.book.shares.single.want, 900000);
    await shot(t, 'shared-own');
    await tap(t, find.text('Tap to change'));
    await tap(t, find.text('Remove'));
    expect(app.book.shares, isEmpty);
  });

  testWidgets('categories can be made, changed, hidden and removed', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d);
    await d.add({'payee': 'Happy Tails', 'amount': 700, 'category': '', 'account': 'Cash', 'note': '', 'tags': '', 'split': []});
    await t.pumpAndSettle();
    Entry pet() => app.book.all.firstWhere((e) => e.payee == 'Happy Tails');
    Future<void> name(String v) async {
      await t.enterText(find.byType(TextField).last, v);
      await t.pumpAndSettle();
    }

    // Made from a payment, with an icon, and picked at once.
    openPayment(at(t), pet());
    await t.pumpAndSettle();
    await tap(t, find.text('More'));
    await tap(t, find.text('New'));
    await name('groceries');
    await tap(t, find.text('Add'));
    expect(find.textContaining('already'), findsOneWidget);
    await name('Plants');
    await tap(t, find.bySemanticsLabel('Pet'));
    await tap(t, find.bySemanticsLabel('Teal'));
    await shot(t, 'category-new');
    await tap(t, find.text('Add').last);
    await tap(t, find.text('Save'));
    expect(pet().category, 'Plants');
    expect(at(t).look.sign('Plants'), (Ico.paw, at(t).look.hue('teal')));

    // A new name shows everywhere, and the payment keeps its category.
    openOwnCategories(at(t));
    await t.pumpAndSettle();
    await shot(t, 'categories-own');
    await tap(t, find.text('Plants').last);
    await name('Dog and cat');
    await tap(t, find.text('One-off costs'));
    await tap(t, find.text('Save'));
    expect((categoryName('Plants'), pet().category, pet().group), ('Dog and cat', 'Plants', Group.oneOff));
    await tap(t, find.text('Dog and cat').last);
    await tap(t, find.text('One-off costs'));
    await tap(t, find.text('Save'));
    expect(pet().group, Group.spending);

    // The old name is free again, for a category of its own.
    await tap(t, find.text('New'));
    await name('Plants');
    await tap(t, find.text('Add'));
    expect((categoryName('Plants 2'), app.book.categories.contains('Plants 2')), ('Plants', true));

    // Built-in ones too: a new name, hidden, and back to how it was.
    await tap(t, find.text('Groceries').last);
    await name('Food at home');
    await shot(t, 'category-edit');
    await tap(t, find.text('Save'));
    expect(categoryName('Groceries'), 'Food at home');
    await tap(t, find.text('Food at home').last);
    await tap(t, find.text('Hide'));
    expect(app.book.categories, isNot(contains('Groceries')));
    await tap(t, find.text('Food at home').last);
    await tap(t, find.text('Show again'));
    await tap(t, find.text('Food at home').last);
    await tap(t, find.text('Original look'));
    expect((categoryName('Groceries'), app.book.categories.contains('Groceries')), ('Groceries', true));

    // Removing one asks where its payments go.
    await tap(t, find.text('Dog and cat').last);
    await tap(t, find.text('Remove'));
    await shot(t, 'category-move');
    await tap(t, find.text('Shopping').last);
    expect((pet().category, app.book.allCategories.contains('Plants')), ('Shopping', false));
  });

  testWidgets('a month or a day can be picked above the ring', (t) async {
    final app = await start(t, FakeDevice(phone: true)), now = app.month;
    await tap(t, find.text('December 2026'));
    await shot(t, 'pick-month');
    await tap(t, find.text('Oct'));
    expect(app.month, '2026-10');
    expect(find.text('October 2026'), findsOneWidget);
    await tap(t, find.text('October 2026'));
    await tap(t, find.text('Day'));
    await shot(t, 'pick-day');
    await tap(t, find.bySemanticsLabel('Month before'));
    await tap(t, find.text('17').last);
    expect(app.month, '2026-09');
    expect(find.text('17 September 2026'), findsOneWidget);
    await tap(t, find.bySemanticsLabel('Close'));
    await tap(t, find.text('September 2026'));
    await tap(t, find.text('This month'));
    expect(app.month, now);
  });

  testWidgets('paying opens the UPI app and shows the payment afterwards', (t) async {
    final d = FakeDevice(phone: true, extra: {'smsOn': true});
    await start(t, d);
    openPayment(at(t), null);
    await t.pumpAndSettle();
    await shot(t, 'add-expense');
    await tap(t, find.text('Pay with UPI'));
    await shot(t, 'pay-apps');
    await tap(t, find.text('Old Pay'));
    expect(find.text('Old Pay could not be opened.'), findsOneWidget);
    await tap(t, find.text('Quick UPI'));
    expect((d.asked.last, d.notes['upiApp']), ('openApp', 'pay.two'));
    await shot(t, 'pay-waiting');
    await d.add({'payee': 'Corner Tea', 'amount': 40, 'category': '', 'account': 'Kotak', 'note': '', 'tags': '', 'split': []});
    await t.pumpAndSettle();
    expect(find.text('Recorded'), findsOneWidget);
    expect(find.text('Corner Tea'), findsWidgets);
    await shot(t, 'pay-recorded');
    await tap(t, find.text('Pay again'));
    expect(find.text('Used last'), findsOneWidget);

    Navigator.of(at(t)).popUntil((r) => r.isFirst);
    await t.pumpAndSettle();
    d.upi = [];
    openPay(at(t));
    await t.pumpAndSettle();
    expect(find.text('No UPI app found'), findsOneWidget);
  });

  testWidgets('a bill paid by UPI is split, and a share is asked for with your UPI ID', (t) async {
    final d = FakeDevice(phone: true, extra: {'smsOn': true}), app = await start(t, d);
    openPay(at(t));
    await t.pumpAndSettle();
    await tap(t, find.text('Quick UPI'));
    await d.add({'payee': 'Corner Cafe', 'amount': 500, 'category': '', 'account': 'Kotak', 'note': '', 'tags': '', 'split': []});
    await t.pumpAndSettle();
    await tap(t, find.text('Split it'));
    await t.enterText(find.widgetWithText(TextField, 'Name'), 'Asha');
    await tap(t, find.text('Add').last);
    await tap(t, find.text('Save'));
    expect(Book.owes(app.book.debts['Asha']!), 25000);
    openDebt(at(t), 'Asha');
    await t.pumpAndSettle();
    await tap(t, find.text('Ask with my UPI ID'));
    await t.enterText(find.byType(TextField).last, 'nonsense');
    await tap(t, find.text('Save'));
    expect(find.text('A UPI ID looks like asha@bank.'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'ravi@bank');
    await tap(t, find.text('Save'));
    await shot(t, 'split-ask');
    expect(d.asked.last, 'shareText');
    expect(d.shared, allOf(contains('Hi Asha, your share is ₹250'), contains('Corner Cafe'), endsWith('Please pay by UPI to ravi@bank')));
  });

  testWidgets('what you owe is kept, paid by UPI and settled', (t) async {
    final d = FakeDevice(phone: true, extra: {'smsOn': true}), app = await start(t, d), before = app.book.safe!.today;
    openPayment(at(t), null);
    await t.pumpAndSettle();
    await tap(t, find.text('I owe'));
    await tap(t, find.text('Save'));
    expect(find.text('Fill in a name and an amount.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Asha'), 'Meera');
    await t.enterText(find.widgetWithText(TextField, '₹0'), '320');
    await t.enterText(find.widgetWithText(TextField, 'Dinner'), 'Movie night');
    await t.enterText(find.widgetWithText(TextField, 'asha@bank'), 'meera@bank');
    await shot(t, 'split-owe-form');
    await tap(t, find.text('Save'));
    expect((app.book.owingAll, app.book.safe!.today), (32000, before));
    app.goPlan(Plan.shared);
    await t.pumpAndSettle();
    await shot(t, 'split-shared');
    await tap(t, find.text('Meera'));
    await shot(t, 'split-owe');
    await tap(t, find.text('Pay with UPI'));
    expect(find.text('Pay Meera ₹320'), findsOneWidget);
    await shot(t, 'split-pay');
    await tap(t, find.text('Quick UPI'));
    await d.add({'payee': 'MEERA TESTER', 'amount': 320, 'category': '', 'account': 'Kotak', 'note': '', 'tags': '', 'split': []});
    await t.pumpAndSettle();
    await shot(t, 'split-settle');
    await tap(t, find.text('Settled'));
    expect(app.book.owing, isEmpty);
    expect(app.book.all.firstWhere((e) => e.payee == 'MEERA TESTER').note, 'Movie night');
  });

  /// Bank messages of three months, as a phone finds them.
  void inbox(FakeDevice d) {
    d.onSms = () {
      d.extra.addAll({'smsOn': true, 'smsAllowed': true});
      void pay(String day, String payee, num amount, {bool out = true}) => d.ledger.addManual({'payee': payee, 'amount': amount, 'category': '', 'account': 'HDFC Bank', 'note': '', 'tags': '', 'split': [], 'at': DateTime.parse('$day 12:00').millisecondsSinceEpoch}, d.now);
      for (final m in ['2026-10', '2026-11', '2026-12']) {
        pay('$m-02', 'Palm Grove Rent', 15000);
        pay('$m-05', 'Home Broadband', 799);
        for (final day in ['01', '08', '15', '22']) {
          pay('$m-$day', 'Moss Lane Stores', 900);
        }
      }
      pay('2026-09-28', 'Moss Lane Stores', 900);
      d.ledger.box('sms').addAll({'upto': d.now, 'found': 19});
      d.show();
    };
  }

  testWidgets('the first setup goes from nothing to a plan', (t) async {
    final d = FakeDevice(file: false, phone: true), app = await start(t, d, guide: true);
    inbox(d);
    await shot(t, 'guide-0-start');
    await tap(t, find.text('Get started'));
    expect(find.text('Which banks and cards do you use?'), findsOneWidget);
    await shot(t, 'guide-1-banks');
    await tap(t, find.text('Next'));
    expect(app.book.myAccounts, containsAll(['Kotak', 'HDFC Bank']));
    await shot(t, 'guide-2-sms');
    await tap(t, find.text('Turn on bank SMS'));
    expect(find.text('19 payments found'), findsOneWidget);
    await shot(t, 'guide-3-found');
    await tap(t, find.text('Next'));
    expect(find.text('Moss Lane Stores'), findsOneWidget);
    await shot(t, 'guide-4-sort');
    await tap(t, find.text('Groceries'));
    expect(app.book.all.where((e) => e.payee == 'Moss Lane Stores' && e.category != 'Groceries'), isEmpty);
    await tap(t, find.text('I am not sure'));
    await tap(t, find.text('I am not sure'));
    expect(find.text('That is how it works'), findsOneWidget);
    await tap(t, find.text('Next'));
    await tap(t, find.text('Next'));
    expect(find.text('Enter an amount, or skip this.'), findsOneWidget);
    await t.enterText(find.byType(TextField), '60,000');
    await shot(t, 'guide-5-pay');
    await tap(t, find.text('Next'));
    expect(app.book.inHand, 6000000);
    expect(find.text('A plan from your own payments'), findsOneWidget);
    await shot(t, 'guide-6-plan');
    await tap(t, find.text('Home Broadband'));
    // The suggested limits can be changed, removed and added to before they are kept.
    expect(find.text('Groceries'), findsOneWidget);
    await tap(t, find.text('Groceries'));
    await t.enterText(find.byType(TextField).last, '5500');
    await shot(t, 'guide-6-edit');
    await tap(t, find.text('Save'));
    expect(find.text('₹5,500'), findsOneWidget);
    await tap(t, key('Remove Groceries'));
    expect(find.text('Groceries'), findsNothing);
    await tap(t, find.text('Add a limit'));
    await tap(t, find.text('Groceries'));
    await t.enterText(find.byType(TextField).last, '4000');
    await shot(t, 'guide-6-add');
    await tap(t, find.text('Save'));
    await tap(t, find.text('Add a limit'));
    expect(find.descendant(of: find.byType(CategoryTiles), matching: find.text('Groceries')), findsNothing, reason: 'one limit for each');
    await tap(t, find.text('Shopping'));
    await t.enterText(find.byType(TextField).last, '3000');
    await tap(t, find.text('Save'));
    await shot(t, 'guide-6-own');
    await tap(t, find.text('Use these'));
    // Going back and taking one off also takes it out of the plan.
    expect(app.book.budget('2026-12').firstWhere((r) => r.name == 'Shopping').limit, 300000);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, key('Remove Shopping'));
    await tap(t, find.text('Use these'));
    expect(app.book.budget('2026-12').any((r) => r.name == 'Shopping' && r.limit != null), false);
    expect((d.ledger.d['myBills'] as List).map((b) => (b as Map)['name']), ['Palm Grove Rent']);
    expect(app.book.budget('2026-12').firstWhere((r) => r.name == 'Groceries').limit, 400000);
    await shot(t, 'guide-7-done');
    await tap(t, find.text('Open Sorted'));
    expect((app.guide, d.notes['guide'], app.tab), (null, 'over', Tab.today));
    await shot(t, 'guide-8-today');
    app.go(Tab.home);
    await t.pumpAndSettle();
    await through(t, 'guide-8-home');
    app.go(Tab.setup);
    await t.pumpAndSettle();
    await through(t, 'guide-9-setup');
  });

  testWidgets('the first setup can be skipped, goes back, and is picked up again', (t) async {
    final d = FakeDevice(file: false, phone: true, extra: {'maker': 'samsung'}), app = await start(t, d, guide: true);
    await tap(t, find.text('Get started'));
    await tap(t, find.text('Skip'));
    expect(d.notes['guide'], 'read');
    // Nothing shows until Android has answered.
    await tap(t, find.text('Turn on bank SMS'));
    expect(find.text('Android did not allow it'), findsNothing);
    d.onSms = () {
      d.extra['smsRefused'] = true;
      d.show();
    };
    await tap(t, find.text('Turn on bank SMS'));
    expect(find.text('Android did not allow it'), findsOneWidget);
    await tap(t, find.text('Show me how'));
    await shot(t, 'guide-blocked');
    await tap(t, find.bySemanticsLabel('Close'));
    await tap(t, find.bySemanticsLabel('Back'));
    expect(app.guide, Stage.banks);
    await tap(t, find.text('Next'));
    await tap(t, find.text('Skip'));
    expect(app.guide, Stage.pay);
    await tap(t, find.text('Skip'));
    expect(app.guide, Stage.plan);
    await tap(t, find.text('Skip'));
    expect(app.guide, Stage.done);
    await tap(t, find.text('Open Sorted'));
    expect(find.text('Turn on bank SMS'), findsOneWidget);

    // Android closed the app while it was in the settings.
    await t.pumpWidget(const SizedBox());
    final again = FakeDevice(phone: true)..notes['guide'] = 'pay';
    final b = await start(t, again, guide: true);
    expect(b.guide, Stage.pay);
  });

  testWidgets('your data comes back on a new phone', (t) async {
    final d = FakeDevice(file: false, phone: true), app = await start(t, d, guide: true);
    await tap(t, find.text('I already use Sorted'));
    await shot(t, 'guide-restore');
    await tap(t, find.text('Choose the file'));
    expect(d.asked, contains('chooseFile'));
    d.take(jsonEncode(sample()));
    d.show();
    await t.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    await shot(t, 'guide-restored');
    d.extra['smsOn'] = true;
    d.show();
    await tap(t, find.text('Continue'));
    expect((app.guide, app.tab), (null, Tab.today));
  });

  testWidgets('sample data can be tried without changing anything', (t) async {
    final d = FakeDevice(file: false, phone: true), app = await start(t, d, guide: true);
    await t.runAsync(app.trySample);
    await t.pumpAndSettle();
    expect((app.sample, app.book.isNew), (true, false));
    expect(app.book.safe, isNotNull);
    await through(t, 'sample-home');
    for (final p in Plan.values) {
      app.goPlan(p);
      await t.pumpAndSettle();
    }
    app.goPlan(Plan.overview);
    await t.pumpAndSettle();
    await shot(t, 'sample-plan');
    app.go(Tab.setup);
    await t.pumpAndSettle();
    await shot(t, 'sample-setup');
    await tap(t, find.text('Use my own').first);
    expect((app.sample, app.guide, app.book.isNew), (false, Stage.start, true));
    expect(d.ledger.entries, isEmpty);
  });

  testWidgets('extras are offered one at a time, from the second day', (t) async {
    final d = FakeDevice(phone: true, extra: {'smsOn': true, 'maker': 'Xiaomi'}), app = await start(t, d);
    await d.pref('startDay', app.book.today);
    await t.pumpAndSettle();
    expect(nextExtra(app.book, true), null);
    await d.pref('startDay', '2026-12-20');
    expect(nextExtra(app.book, true), Extra.alerts);
    openExtra(at(t), Extra.alerts);
    await t.pumpAndSettle();
    await shot(t, 'extra-alerts');
    await tap(t, find.text('Turn on'));
    expect(d.asked.last, 'askNotifications');
    d.extra['allowed'] = true;
    d.show();
    await t.pumpAndSettle();
    expect(find.text('That is on'), findsOneWidget);
    await tap(t, find.text('Done'));
    openExtra(at(t), nextExtra(app.book, true)!);
    await t.pumpAndSettle();
    await tap(t, find.text('Not now'));
    expect(nextExtra(app.book, true), Extra.battery);
    openExtra(at(t), Extra.battery);
    await t.pumpAndSettle();
    await shot(t, 'extra-battery');
    await tap(t, find.text('Open settings'));
    expect(d.asked.last, 'appInfo');
    await tap(t, find.text('Not now'));
    d.extra['smsOn'] = false;
    d.show();
    openHidden(at(t));
    await t.pumpAndSettle();
    await shot(t, 'extra-hidden');
  });
}
