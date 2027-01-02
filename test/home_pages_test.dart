import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/device/home_notes.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/say.dart';
import 'package:sorted/sheets/ours.dart';
import 'package:sorted/sheets/payment.dart' show openPayment;
import 'package:sorted/ui.dart';
import 'package:sorted/words.dart';

import 'home_phones.dart';
import 'shots_test.dart' show loadFonts, shot, start;
import 'tax_test.dart' show inSheet, left;

/// Walks a phone by taps.
class Walk {
  Walk(this.t);
  final WidgetTester t;
  Future<void> tap(Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  Future<void> text(String s) => tap(find.text(s));
  Future<void> last(String s) => tap(find.text(s).last);
  Future<void> close() => tap(find.bySemanticsLabel(say('Close')));
  Future<void> off() => t.pump(const Duration(seconds: 9));
}

void main() {
  setUpAll(loadFonts);
  tearDown(() => speak('en'));

  testWidgets('the pages of a home', (t) async {
    final (a, b) = (await t.runAsync(twoPhones))!;
    final app = await start(t, a, size: const Size(390, 1500), tab: Tab.home), w = Walk(t);
    await shot(t, 'home-money');
    app.goPlan(Plan.ours);
    await t.pumpAndSettle();
    await shot(t, 'home-main');
    app.goPlan(Plan.homeBudget);
    await t.pumpAndSettle();
    await shot(t, 'home-budget');
    await w.text('Groceries');
    await shot(t, 'home-limit');
    await t.enterText(inSheet(0), '15000');
    await w.text('Save');
    expect(app.book.ours!.limits['Groceries']!.paise, 1500000);
    app.goPlan(Plan.homeBills);
    await t.pumpAndSettle();
    await shot(t, 'home-bills');
    await w.text('Water filter service');
    await shot(t, 'home-bill');
    await w.text('I pay it');
    expect(app.book.ours!.bills('2027-01').last.who, 'a');
    await w.text('Mark as paid');
    expect(app.book.ours!.bills('2027-01').last.paid!.by, 'a');
    await w.text('Add a home bill');
    await t.enterText(inSheet(0), 'Newspaper');
    await t.enterText(inSheet(1), '250');
    await shot(t, 'home-newbill');
    await w.last('Save');
    expect(app.book.ours!.bills('2027-01').map((b) => b.name), contains('Newspaper'));
    app.goPlan(Plan.homeShared);
    await t.pumpAndSettle();
    await shot(t, 'home-shared');
    openSees(t.element(find.byType(Panel).first));
    await t.pumpAndSettle();
    await shot(t, 'home-sees');
    expect(find.text('Corner Cafe'), findsNothing);
    await w.close();

    app.goPlan(Plan.ours);
    await t.pumpAndSettle();
    openSettle(t.element(find.byType(Panel).first));
    await t.pumpAndSettle();
    await shot(t, 'home-settle');
    await w.text('By income');
    await t.enterText(inSheet(0), '60');
    await w.text('Save');
    expect(app.book.ours!.split('2027-01').part, 60);
    await shot(t, 'home-settle-income');
    await w.text('Half each');
    final owed = app.book.ours!.owed;
    expect(owed, 90000);
    await w.text('It is settled');
    expect(app.book.ours!.owed, 0);
    await app.undoDone();
    await t.pumpAndSettle();
    expect(app.book.ours!.owed, owed);
    openLeave(t.element(find.byType(Panel).first));
    await t.pumpAndSettle();
    await shot(t, 'home-leave');
    await t.tap(find.text('Leave').last);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
    await t.pumpAndSettle();
    await shot(t, 'home-left');
    expect(app.book.ours, null);
    expect(app.book.dues.single['amount'], 900);
    app.goPlan(Plan.shared);
    await t.pumpAndSettle();
    expect(find.text('Meera'), findsWidgets);
    await shot(t, 'home-due');
    await t.runAsync(b.syncHome);
    expect(b.book.ours!.otherLeft, true);
    await w.off();
  });

  testWidgets('the switch on a payment', (t) async {
    final (a, b) = (await t.runAsync(twoPhones))!;
    final app = await start(t, a, size: const Size(390, 1500), tab: Tab.money), w = Walk(t);
    String id(String who) => app.book.all.firstWhere((e) => e.payee == who).id;
    Future<void> open(String who) async {
      app.showEntry(id(who));
      await t.pumpAndSettle();
    }

    Future<String> theirs() async {
      await t.runAsync(a.syncHome);
      await t.runAsync(b.syncHome);
      return inside(b);
    }

    await open('Ring Shop');
    await w.text('For our home');
    await w.text('Only Meera');
    await shot(t, 'home-payment');
    await w.text('Save');
    expect(a.ledger.prefOf('home:${id('Ring Shop')}'), {'for': 'other'});
    expect(await theirs(), contains('Ring Shop'));
    await open('Ring Shop');
    await w.text('For our home');
    await w.text('Save');
    expect(a.ledger.prefOf('home:${id('Ring Shop')}'), null);
    expect(await theirs(), isNot(contains('Ring Shop')));
    // A grocery bill goes by itself. Kept private, it does not.
    await open('Fresh Basket');
    await w.text('For our home');
    await w.text('Save');
    expect(a.ledger.prefOf('home:${id('Fresh Basket')}'), {'no': true});
    // The money from the other one.
    await open('Meera Example');
    await shot(t, 'home-move');
    await w.text('Meera’s share for the home');
    await w.text('Save');
    expect(a.ledger.prefOf('home:${id('Meera Example')}'), {'no': true});
    // What the other one paid shows your part, and can not be changed.
    final e = app.book.borne('2027-01').first;
    openPayment(t.element(find.byType(Panel).first), e);
    await t.pumpAndSettle();
    await shot(t, 'home-theirs');
    await w.close();
    await w.off();
  });

  testWidgets('starting, joining and a new code', (t) async {
    final a = HomePhone('2027-01-19', samPays()), b = HomePhone('2027-01-19', meeraPays());
    final app = await start(t, a, size: const Size(390, 1100), tab: Tab.money), w = Walk(t);
    app.goPlan(Plan.ours);
    await t.pumpAndSettle();
    await shot(t, 'home-none');
    openStartHome(t.element(find.byType(Panel).first));
    await t.pumpAndSettle();
    await w.last('Start');
    expect(find.text('Fill in both names.'), findsOne);
    await t.enterText(inSheet(1), 'Sam');
    await t.enterText(inSheet(2), 'Meera');
    await t.pumpAndSettle();
    await shot(t, 'home-start');
    await t.tap(find.text('Start').last);
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await t.pumpAndSettle();
    await shot(t, 'home-code');
    final code = str(map(a.state, 'ours'), 'code');
    expect(code.length, 12);
    await w.last('Done');
    await shot(t, 'home-alone');
    await w.off();

    b.drive = a.drive;
    await t.pumpWidget(const SizedBox());
    final app2 = await start(t, b, size: const Size(390, 1100), tab: Tab.money);
    app2.goPlan(Plan.ours);
    await t.pumpAndSettle();
    openJoin(t.element(find.byType(Panel).first));
    await t.pumpAndSettle();
    await w.text('Choose the home file');
    await t.enterText(inSheet(0), 'AAAA BBBB');
    await w.text('Open');
    expect(find.textContaining('has 12 letters'), findsOne);
    await t.enterText(inSheet(0), code.toLowerCase());
    await shot(t, 'home-join');
    await t.tap(find.text('Open').last);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
    await t.pumpAndSettle();
    await shot(t, 'home-who');
    await t.tap(find.text('Join').last);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
    await t.pumpAndSettle();
    expect(app2.book.ours!.me, 'b');
    expect(app2.book.ours!.together('2027-01'), 4400000);
    await w.off();

    await t.runAsync(a.syncHome);
    expect(await t.runAsync(a.homeNewCode), '');
    await t.runAsync(b.syncHome);
    await t.pumpAndSettle();
    await shot(t, 'home-locked');
    openUnlock(t.element(find.byType(Panel).first));
    await t.pumpAndSettle();
    await t.enterText(inSheet(0), str(map(a.state, 'ours'), 'code'));
    await t.tap(find.text('Open').last);
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pumpAndSettle();
    }
    expect(yes(map(b.state, 'ours'), 'locked'), false);
    await w.off();
  });

  testWidgets('a home in light colours', (t) async {
    final (a, _) = (await t.runAsync(twoPhones))!;
    final app = await start(t, a, size: const Size(390, 1100), dark: false, tab: Tab.money);
    app.goPlan(Plan.ours);
    await t.pumpAndSettle();
    await shot(t, 'home-light');
    await t.pump(const Duration(seconds: 9));
  });

  test('the three notifications', () async {
    final (a, b) = await twoPhones();
    final id = a.ledger.entries.firstWhere((e) => e['payee'] == 'Meera Example')['id'] as String;
    final n = shareIn(a.home, id)!;
    expect((n.title, n.text, n.page), ('Meera’s share is in', '₹11,000, for January at home.', 'ours'));
    expect(shareIn(a.home, a.ledger.entries.firstWhere((e) => e['payee'] == 'Ring Shop')['id'] as String), null);
    expect(await homeAnswer(a, id, 'homeno'), n.tag);
    expect(shareIn(a.home, id), null);
    await a.pref('home:$id', null);

    // The bill that nobody has: within five days, and again a day before.
    final l = Ledger();
    List<String> on(String day) {
      a.clock = day;
      return [for (final n in openBills(a.home, l)) '${n.title}. ${n.text}'];
    }

    final due = a.home!.bills('2027-01').firstWhere((b) => b.who.isEmpty).due;
    expect(on(addDays(due, -6)), isEmpty);
    expect(on(addDays(due, -4)), ['Water filter service has nobody. Due on ${int.parse(due.substring(8))} January. Will you take it?']);
    expect(on(addDays(due, -3)), isEmpty);
    expect(on(addDays(due, -1)).length, 1);
    expect(on(addDays(due, -1)), isEmpty);
    expect(homeDue(a.home), isEmpty);
    final button = openBills(a.home, Ledger()).single.buttons.first;
    await homeAnswer(a, button['id'] as String, button['does'] as String);
    expect(on(addDays(due, -1)), isEmpty);
    expect(homeDue(a.home).single, startsWith('Water filter service, '));
    expect(homeDue(a.home).single, endsWith(' tomorrow'));
    await a.syncHome();
    b.clock = a.clock;
    await b.syncHome();
    expect(homeDue(b.home).single, endsWith(' tomorrow, still open for Sam'));

    // The month is told when it is over.
    a.clock = '2027-01-31';
    expect(monthAtHome(a.home, Ledger()), null);
    a.clock = '2027-02-01';
    final l2 = Ledger(), m = monthAtHome(a.home, l2)!;
    expect((m.title, m.text), ('January at home: ₹44,000', '₹8,000 under the limit. Meera owes you ₹900.'));
    expect(m.buttons.map((b) => b['label']), ['Ask Meera', 'Carry it over']);
    expect(monthAtHome(a.home, l2), null);
  });

  testWidgets('a home in Hindi, on a small phone', (t) async {
    final (a, _) = (await t.runAsync(twoPhones))!;
    final app = await start(t, a..notes['language'] = 'hi', size: const Size(360, 2400), tab: Tab.money), w = Walk(t);
    final seen = <String>{};
    for (final p in [Plan.ours, Plan.homeBudget, Plan.homeBills, Plan.homeShared]) {
      app.goPlan(p);
      await t.pumpAndSettle();
      seen.addAll(left(t));
      await shot(t, 'hi-${p.name}');
    }
    for (final (n, f) in <(String, void Function(BuildContext))>[('settle', openSettle), ('sees', openSees), ('code', openCode), ('leave', openLeave), ('start', openStartHome), ('join', openJoin), ('unlock', openUnlock), ('bill', (c) => openHomeBill(c, app.book.ours!.bills('2027-01').last)), ('newbill', openHomeBill), ('limit', (c) => openHomeLimit(c, 'Groceries')), ('pays', (c) => openHomePays(c, '2027-01'))]) {
      f(t.element(find.byType(Panel).first));
      await t.pumpAndSettle();
      seen.addAll(left(t));
      await shot(t, 'hi-$n');
      await w.close();
    }
    app.showEntry(app.book.all.firstWhere((e) => e.payee == 'Ring Shop').id);
    await t.pumpAndSettle();
    await w.text(say('For our home'));
    seen.addAll(left(t));
    if (Platform.environment['SEEN'] case final f?) File(f).writeAsStringSync(seen.join('\n'));
    expect(seen.difference({'Meera', 'Fresh Basket', 'City Power', 'Pipe Repairs', 'Daily Mart', 'Palm Grove Rent', 'Home Broadband', 'Household help', 'Household Help', 'Ring Shop', 'Kotak', 'Water filter service'}), isEmpty);
    await w.off();
  });
}
