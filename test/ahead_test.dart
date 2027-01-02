import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/book.dart';
import 'package:sorted/core/ahead.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/rows.dart';
import 'package:sorted/device/notices.dart';
import 'package:sorted/goals.dart';
import 'package:sorted/pages/goals.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/say.dart';
import 'package:sorted/search.dart';
import 'package:sorted/shell.dart';
import 'package:sorted/ui.dart';

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot, start, through;

int _n = 0;
Payment paid(String day, num amount, {String payee = 'Corner Cafe', String account = 'SBI', String category = 'Groceries'}) =>
    Payment(id: 'p${_n++}', day: day, payee: payee, was: payee, account: account, category: category, paise: (amount.abs() * 100).round(), out: amount > 0, fromFile: true, everyday: category == 'Groceries');
Payment salary(String day, [num amount = 72000, String account = 'Axis Bank']) => paid(day, -amount, payee: 'Example Employer', account: account, category: 'Salary');

/// 9 in the morning of 17 January 2027, a Sunday.
final ms = DateTime(2027, 1, 17, 9).millisecondsSinceEpoch;
const today = '2027-01-17';
Json bill(String name, num amount, String due, {String src = 'me', String account = ''}) => {'name': name, 'paise': (amount * 100).round(), 'due': due, 'in': daysBetween(due, today), 'src': src, 'account': account, 'key': name};
Ahead ahead(List<Payment> rows, {Map<String, num> balances = const {'Axis Bank': 8200, 'SBI': 31500}, List<Json> bills = const [], List<Emi> emis = const [], Map<String, dynamic> prefs = const {}, int old = 0}) => look(
  rows,
  balances: {for (final e in balances.entries) e.key: (paise: (e.value * 100).round(), at: ms - 3600000 - old * dayMs)},
  bills: bills,
  emis: emis,
  timeOf: (id) => 0,
  pref: (k) => prefs[k],
  today: today,
  ms: ms,
);
final salaries = [salary('2026-10-29'), salary('2026-11-30'), salary('2026-12-29')];
const Emi car = (name: 'Car loan', paise: 1220000, day: 20, from: 'Axis Bank');

void main() {
  setUpAll(loadFonts);
  setUp(Fold.open.clear);

  group('the next salary', () {
    test('comes on the usual day', () {
      final p = nextPay(salaries, null, today)!;
      expect((p.day, p.paise, p.account, p.seen, p.late), ('2027-01-29', 7200000, 'Axis Bank', 3, false));
    });
    test('the 31st and the 1st are one rhythm', () {
      expect(nextPay([salary('2026-10-31'), salary('2026-12-01'), salary('2026-12-31')], null, today)!.day, '2027-01-31');
      expect(nextPay([salary('2026-11-01'), salary('2026-12-01'), salary('2027-01-01')], null, today)!.day, '2027-02-01');
    });
    test('a bonus is not the salary, and a late one can come any day', () {
      expect(nextPay([...salaries, salary('2027-01-10', 9000)], null, today)!.day, '2027-01-29');
      final p = nextPay([salary('2026-10-15'), salary('2026-11-15'), salary('2026-12-15')], null, today)!;
      expect((p.day, p.late), ('2027-01-18', true));
    });
    test('none, or the one you enter', () {
      expect(nextPay(const [], null, today), null);
      expect(nextPay([salary('2026-06-29')], null, today), null);
      final p = nextPay(const [], {'amount': 50000, 'day': 7, 'account': 'SBI'}, today)!;
      expect((p.day, p.paise, p.account, p.seen), ('2027-02-07', 5000000, 'SBI', 0));
    });
  });

  group('up to payday', () {
    test('an EMI larger than the balance', () {
      final a = ahead(salaries, emis: [car]), x = a.account('Axis Bank')!;
      expect((a.days, x.lowest, a.dayOfPoint(x.lowestAt), x.points.last), (12, -400000, '2027-01-20', 6800000));
      expect(a.short.map((x) => x.name), ['Axis Bank']);
      expect(a.cause(x)!.name, 'Car loan EMI');
      expect(a.fix(x), (from: 'SBI', paise: 400000, by: '2027-01-19', rest: 2750000));
    });
    test('an EMI that went out already does not count again, nor does its regular payment', () {
      expect(ahead([...salaries, paid('2027-01-17', 12200, account: 'Axis Bank', category: 'Car loan EMI')], emis: [(name: 'Car loan', paise: 1220000, day: 18, from: 'Axis Bank')]).short, isEmpty);
      final a = ahead(salaries, emis: [car], bills: [bill('Example Finance', 12200, '2027-01-20', src: 'seen', account: 'Axis Bank')]);
      expect(a.account('Axis Bank')!.lowest, -400000);
    });
    test('bills leave the account that pays them', () {
      final a = ahead(
        [...salaries, paid('2026-12-10', 900, payee: 'City Power'), paid('2026-12-12', 7000, payee: 'HDFC card', category: 'Card bill')],
        bills: [bill('City Power', 1000, '2027-01-20'), bill('HDFC card bill', 5000, '2027-01-22', src: 'card', account: 'HDFC card'), bill('Streambox', 649, '2027-01-21', src: 'seen', account: 'HDFC card'), bill('Late one', 300, '2027-01-15', account: 'SBI')],
      );
      expect(a.account('SBI')!.moves.map((m) => (m.name, m.day, m.paise)), [('Late one', today, -30000), ('City Power', '2027-01-20', -100000), ('HDFC card bill', '2027-01-22', -500000)]);
      expect(a.account('Axis Bank')!.moves.map((m) => m.name), ['Salary']);
    });
    test('everyday spending goes on as usual', () {
      final rows = [...salaries, for (var i = 1; i <= 60; i++) paid(addDaysTo(today, -i), i == 5 ? 20000 : 600, payee: 'Shop ${i % 7} $i')], a = ahead(rows), x = a.account('SBI')!;
      expect(x.daily, inInclusiveRange(58000, 62000));
      expect(x.points.first, 3150000);
      expect(x.points[1], 3150000 - x.daily);
      expect(ahead(rows, prefs: {aheadDaily: false}).account('SBI')!.lowest, 3150000);
    });
    test('payments since the balance was told are taken off', () {
      final p = paid(today, 500);
      final a = look([p], balances: {'SBI': (paise: 1000000, at: ms - 7200000)}, bills: const [], emis: const [], timeOf: (_) => ms - 3600000, pref: (_) => null, today: today, ms: ms);
      expect((a.account('SBI')!.now, a.account('SBI')!.since, a.days, a.pay), (950000, 1, 30, null));
    });
    test('an old balance does not warn, a very old one is left out', () {
      expect(ahead(salaries, emis: [car], old: 12).short, isEmpty);
      expect(ahead(salaries, emis: [car], old: 12).accounts.length, 2);
      expect(ahead(salaries, emis: [car], old: 50).accounts, isEmpty);
    });
    test('no account to take it from, and a reserve of your own', () {
      final a = ahead(salaries, balances: {'Axis Bank': 8200, 'SBI': 3000}, emis: [car]);
      expect(a.fix(a.short.single)!.from, '');
      final b = ahead(salaries, prefs: {aheadLeast: 10000});
      expect(b.fix(b.short.single), (from: 'SBI', paise: 180000, by: today, rest: 2970000));
    });
    test('names the accounts whose balance is missing', () {
      expect(ahead(salaries, balances: {'SBI': 9000}, emis: [car]).unknown, ['Axis Bank']);
      expect(ahead(salaries, emis: [car]).unknown, isEmpty);
    });
    test('whether a day can take more', () {
      final a = ahead(salaries, emis: [car]), r = a.enough(500000, '2027-01-22')!;
      expect((r.account.name, r.lowest), ('SBI', 2650000));
      expect(a.enough(500000, '2027-03-01'), null);
    });
    test('a loan that is paid off has no EMI', () {
      const x = {'name': 'Bike loan, 2 years', 'balance': 5000, 'emi': 2600, 'emi_day': 5, 'yearly_rate': .1, 'balance_as_of': '2026-09-01'};
      expect(emisOf(null, [x], today), isEmpty);
      expect(emisOf(null, [{...x, 'balance': 50000}], today).single.name, 'Bike loan');
    });
  });

  test('the morning note warns once, and reminds on the day you asked for', () {
    final l = Ledger()..box('remind')['week'] = false;
    l.box('balances').addAll({'Axis Bank': {'paise': 820000, 'at': ms}, 'SBI': {'paise': 3150000, 'at': ms}});
    l.pref('loans', [{'id': 'a', 'name': 'Car loan', 'balance': 320000, 'emi': 12200, 'emi_day': 20, 'paid_from': 'Axis Bank', 'yearly_rate': .09, 'balance_as_of': '2027-01-01'}], ms);
    Notice? on(String day) => morning(null, l, salaries, day, now: startOf(day) + 9 * 3600000);
    expect(on('2027-01-17'), null);
    final n = on('2027-01-18')!;
    expect([n.page, n.title, ...n.lines], ['ahead', 'An account runs short', 'Axis Bank may be ₹4,000 short in 2 days']);
    expect(on('2027-01-18'), null);
    l.pref(aheadMove, {'into': 'Axis Bank', 'by': '2027-01-19'}, ms);
    expect(on('2027-01-19')!.lines, ['Move ₹4,000 from SBI to Axis Bank today']);
    l.box('nudged').clear();
    l.pref(aheadMove, null, ms);
    l.pref(aheadQuiet, ['Axis Bank'], ms);
    expect(on('2027-01-19'), null);
    l.pref(aheadQuiet, null, ms);
    l.box('remind')['ahead'] = false;
    expect(on('2027-01-19'), null);
  });

  group('questions', () {
    Search s(String t) => Search(t, '2027-01-17');
    test('are understood', () {
      var x = s('petrol since june');
      expect((x.words.join(','), x.from, x.to, x.asks), ('petrol', '2026-06-01', '2027-01-17', true));
      x = s('How much did I spend on groceries in the last 3 months?');
      expect((x.words.join(','), x.from, x.ask), ('groceries', '2026-11-01', Ask.total));
      x = s('groceries november and december');
      expect((x.words.join(','), x.months.join(','), x.asks), ('groceries', '2026-11,2026-12', true));
      x = s('from june to august fuel');
      expect((x.from, x.to, x.words.join(',')), ('2026-06-01', '2026-08-31', 'fuel'));
      x = s('when did i last pay the electrician');
      expect((x.words.join(','), x.ask), ('electrician', Ask.last));
      x = s('biggest in december');
      expect((x.words.join(','), x.when, x.ask), ('', '2026-12', Ask.most));
      x = s('shopping this year');
      expect((x.from, x.to), ('2027-01-01', '2027-01-17'));
      x = s('enough for 5000 on friday');
      expect((x.ask, x.amount, x.day), (Ask.enough, 500000, '2027-01-22'));
      expect(s('can i spend 2k on 25').day, '2027-01-25');
      expect(s('enough for 5000 on 5 feb').day, '2027-02-05');
      expect(s('enough for 5000').day, '2027-01-17');
    });
    test('plain words stay what they were', () {
      for (final t in ['swiggy', 'the coffee house', 'last month', 'over 5000 october', 'march of dimes']) {
        expect(s(t).asks, false, reason: t);
      }
      expect(s('the coffee house').words, ['the', 'coffee', 'house']);
    });
  });

  testWidgets('answers in search', (t) async {
    final app = await start(t, FakeDevice()), b = app.book;
    await t.tap(find.byType(TextField).first);
    await t.pumpAndSettle();
    expect(find.text('You can also ask'), findsOneWidget);
    Future<void> ask(String q, String name) async {
      await t.enterText(find.byType(TextField).first, q);
      await t.pumpAndSettle();
      await shot(t, 'answer-$name');
    }

    await ask('groceries since june', 'total');
    final l = b.all.where((e) => e.category == 'Groceries' && e.counts && e.day.compareTo('2026-06-01') >= 0), a = answerTo(Search('groceries since june', b.today), b)!;
    expect(a.count, l.length);
    expect(a.bars.length, 7);
    expect(a.bars.fold(0, (t, x) => t + x.$2), total(l));
    expect(find.text('A full month'), findsOneWidget);
    await ask('groceries october and november', 'two');
    expect(find.textContaining(' in November'), findsOneWidget);
    await ask('biggest in october', 'most');
    expect(answerTo(Search('biggest in october', b.today), b)!.top.length, 3);
    for (final q in questions(b)) {
      expect(answerTo(Search(q, b.today), b), isNotNull, reason: q);
    }
    await ask('enough for 5000 on friday', 'enough');
    expect(find.textContaining('₹5,000 on'), findsOneWidget);
    await ask('when did i last pay zzz', 'nothing');
    expect(find.text('Nothing found'), findsOneWidget);
  });

  testWidgets('goals: add one, tick it on payday, use what is free, remove', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d, size: const Size(390, 1400));
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f.first);
      await t.pumpAndSettle();
      await t.tap(f.first);
      await t.pumpAndSettle();
    }

    app.goPlan(Plan.goals);
    await t.pumpAndSettle();
    await shot(t, 'goals');
    expect(app.book.goals.map((g) => g.id), [fundGoal, loanGoal]);
    final before = app.book.steps(app.book.paydayMonth), goal = app.book.goal;
    await tap(find.text('Add a goal'));
    await t.enterText(find.widgetWithText(TextField, 'Trip to the hills'), 'Trip to Ladakh');
    await t.enterText(find.byType(TextField).at(2), '60000');
    await t.enterText(find.byType(TextField).at(3), '15000');
    await t.pumpAndSettle();
    await shot(t, 'goal-new');
    await tap(find.text('Add the goal'));
    final g = app.book.goals.firstWhere((g) => g.kind == 'trip');
    expect((g.want, g.have, g.by, g.lateBy), (6000000, 1500000, '2027-06', 0));
    expect(g.monthly, lessThanOrEqualTo(goal));
    final s = app.book.steps(app.book.paydayMonth), step = s.list.firstWhere((x) => x.id == 'goal:${g.id}');
    expect(step.paise, g.monthly);
    expect(s.list.fold(0, (t, x) => t + x.paise), before.list.fold(0, (t, x) => t + x.paise));
    app.goPlan(Plan.payday);
    await t.pumpAndSettle();
    await shot(t, 'goal-payday');
    await tap(find.text('Put aside for Trip to Ladakh'));
    expect(app.book.goals.firstWhere((x) => x.id == g.id).have, 1500000 + g.monthly);
    await tap(find.text('Put aside for Trip to Ladakh'));
    expect(app.book.goals.firstWhere((x) => x.id == g.id).have, 1500000);

    // Too little each month: the page says by how much, and takes what no goal uses.
    await d.pref('fundMonthly', 1000);
    await saveGoal(d, g, {'monthly': 5000});
    app.goPlan(Plan.goals);
    await t.pumpAndSettle();
    await shot(t, 'goals-late');
    expect(app.book.goals.firstWhere((x) => x.id == g.id).lateBy, greaterThan(0));
    await tap(find.textContaining('Use the ₹'));
    expect(app.book.goals.firstWhere((x) => x.id == g.id).lateBy, 0);
    await tap(find.text('Trip to Ladakh'));
    await tap(find.text('A balance'));
    await tap(find.text('Kotak'));
    await tap(find.text('Save'));
    expect(app.book.goals.firstWhere((x) => x.id == g.id).have, app.book.balances['Kotak']!.paise);
    await tap(find.text('Trip to Ladakh'));
    await tap(find.text('Remove'));
    expect(app.book.goals.any((x) => x.id == g.id), false);
    await tap(find.text('Undo').last);
    expect(app.book.goals.any((x) => x.id == g.id), true);
    await t.pump(const Duration(seconds: 13));
  });

  testWidgets('payments with the tag of a goal count', (t) async {
    final d = FakeDevice(), app = await start(t, d);
    await saveGoal(d, Goal('a', 'trip', '', want: 0, have: 0, monthly: 0), {'kind': 'trip', 'name': 'Hills', 'want': 20000, 'have': 1000, 'monthly': 2000, 'by': '2027-12', 'seen': 'tag', 'from': app.book.today});
    await d.add({'payee': 'To savings', 'amount': 2500, 'category': 'Own transfer', 'account': 'Kotak', 'note': '', 'tags': 'hills', 'split': []});
    await t.pumpAndSettle();
    expect(app.book.goals.firstWhere((g) => g.id == 'a').have, 350000);
  });

  testWidgets('the loan ends earlier with an extra payment', (t) async {
    final d = FakeDevice(), app = await start(t, d, size: const Size(390, 1200)), x = app.book.loan!, by = addMonthsTo(x.run(0)!.end, -12), v = extraFor(x, by)!;
    expect(x.run(v)!.end.compareTo(by) <= 0 && x.run(v - 100)!.end.compareTo(by) > 0, true);
    expect(extraFor(x, '2026-12'), isNull);
    app.goPlan(Plan.goals);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Car loan, early'));
    await t.pumpAndSettle();
    await shot(t, 'goal-loan');
    expect(find.textContaining('a month more'), findsOneWidget);
  });

  testWidgets('the next ₹10,000', (t) async {
    final d = FakeDevice(), app = await start(t, d, size: const Size(390, 1000));
    app.goPlan(Plan.next);
    await t.pumpAndSettle();
    await shot(t, 'next');
    expect(find.byType(NextPage), findsOneWidget);
    expect(find.text('First'), findsOneWidget);
    expect(monthCosts(app.book), greaterThan(0));
    final x = app.book.loan!, a = x.run(5000)!, b = x.after(10000).run(5000)!;
    expect(a.interest - b.interest, greaterThan(500));
    await t.tap(find.text('₹5,000'));
    await t.pumpAndSettle();
    expect(find.text('The next ₹5,000'), findsOneWidget);
    app.back();
    expect(app.plan, Plan.goals);
  });

  testWidgets('an account that runs short: today, the page, a reminder', (t) async {
    final d = FakeDevice(phone: true);
    d.ledger.box('balances').addAll({'IDFC Bank': {'paise': 400000, 'at': now}, 'Kotak': {'paise': 9000000, 'at': now}});
    d.ledger.pref(aheadPay, {'amount': 120000, 'day': 8, 'account': 'IDFC Bank'}, now);
    d.show();
    final app = await start(t, d, tab: Tab.today), a = app.book.ahead;
    await shot(t, 'ahead-today');
    expect(a.short.map((x) => x.name), ['IDFC Bank']);
    expect(find.text('IDFC Bank is ₹5,500 short'), findsWidgets);
    await t.ensureVisible(find.text('IDFC Bank is ₹5,500 short').first);
    await t.pumpAndSettle();
    await t.tap(find.text('IDFC Bank is ₹5,500 short').first);
    await t.pumpAndSettle();
    expect(app.plan, Plan.ahead);
    await through(t, 'ahead');
    await t.ensureVisible(find.text('Remind me'));
    await t.pumpAndSettle();
    await t.tap(find.text('Remind me'));
    await t.pumpAndSettle();
    expect((app.book.pref(aheadMove) as Map)['into'], 'IDFC Bank');
    expect(find.text('Reminder set'), findsOneWidget);
    await t.pump(const Duration(seconds: 13));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('See the days'));
    await t.pumpAndSettle();
    await t.tap(find.text('See the days'));
    await t.pumpAndSettle();
    await shot(t, 'ahead-account');
    expect(find.text('Car loan EMI'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Close').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('What is counted'));
    await t.pumpAndSettle();
    await t.tap(find.text('What is counted'));
    await t.pumpAndSettle();
    await shot(t, 'ahead-counted');
    await t.tap(find.bySemanticsLabel('Loan EMIs'));
    await t.pumpAndSettle();
    expect(app.book.ahead.short, isEmpty);
    await t.tap(find.text('Change'));
    await t.pumpAndSettle();
    await shot(t, 'ahead-salary');
    await t.pump(const Duration(seconds: 13));
  });

  test('the new texts are in Hindi', () {
    speak('hi');
    addTearDown(() => speak('en'));
    for (final t in [
      'SBI is ₹4,000 short', 'SBI falls to ₹1,200', 'For Car loan EMI on Wednesday', 'For SBI card bill tomorrow', 'On 25 January', 'Lowest on Friday', 'Lowest on 20 January', 'Move ₹4,000 from SBI by Tuesday', 'Move ₹4,000 from SBI by 9 January', 'Move ₹4,000 from SBI to SBI today', 'Add ₹4,000 by Tuesday',
      'SBI can spare it. Its lowest day would be ₹5,411.', 'From your bank, 3 January, and 2 payments since', '29 January, in 12 days', '3 in this time, ₹14,649', '1 EMI, ₹12,200', 'As usual: ₹620 a day from SBI', '₹72,000 to SBI on 29 January', '₹72,000 to SBI any day now', 'Found from your last 3 salaries. It counts from that day.',
      'Weekend is 3 months late', '₹9,000 a month instead of ₹5,000 gets you there by June. You have ₹4,000 a month that no goal uses.', '5 salaries up to the end of June. You have ₹9,000 a month that no goal uses yet.', '1 salary up to the end of June.', '5 salaries up to the end of June. You have ₹5,000 a month for it, so it takes until September.',
      '5 salaries up to the end of June. The emergency fund gets that much less.', 'No salary comes before then.', '7 months early', '2.6 to 2.9 months', 'over 9% a year, after tax', '18 months sooner, and about ₹27,750 less interest. Ask your bank if extra payments cost anything.', 'Petrol · 1 June to today', '₹800 more in December', 'Yes, from SBI',
      'Its lowest day would be ₹4,411, on 28 January', 'SBI would be ₹400 short on 28 January', '₹5,000 on Friday', '₹850, from SBI', 'You get a reminder on Tuesday morning', 'SBI may be ₹4,000 short in 2 days', 'The fund comes first while it lasts less than 3 months of your costs, which are about ₹34,500 a month. That is a rule of thumb, and you can change it.',
    ]) {
      expect(RegExp('[A-Za-z]{2,}').allMatches(say(t)).map((m) => m[0]).where((w) => !const ['SBI', 'EMI', 'Weekend', 'Petrol', 'Car', 'loan', 'Sorted'].contains(w)), isEmpty, reason: '$t -> ${say(t)}');
    }
  });

  testWidgets('without balances the page says what it needs', (t) async {
    final d = FakeDevice(), app = await start(t, d);
    (d.history!['more'] as Json)['accounts'] = [];
    d.show();
    await t.pumpAndSettle();
    app.goPlan(Plan.ahead);
    await t.pumpAndSettle();
    expect(find.text('No balance known yet'), findsOneWidget);
    expect(find.byType(Shell), findsOneWidget);
  });
}

String addDaysTo(String d, int n) => dayOf(dayNumber(d) + n);
String addMonthsTo(String m, int n) => addMonths('$m-01', n, 1).substring(0, 7);
