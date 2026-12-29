import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/book.dart';
import 'package:sorted/core/categories.dart';
import 'package:sorted/core/finance_file.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/parser.dart';
import 'package:sorted/core/rows.dart';
import 'package:sorted/core/wording.dart';
import 'package:sorted/say.dart';
import 'package:sorted/sheets/categories.dart';
import 'package:sorted/sheets/others.dart';
import 'package:sorted/shell.dart';
import 'package:sorted/ui.dart' hide Row;

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot, start;

const fuelCar = 'Fuel and car', fun = 'Travel and entertainment', net = 'Internet, rentals, subscriptions';

/// The wide categories of older files, sorted into their parts.
void main() {
  final at = DateTime(2026, 12, 20, 12).millisecondsSinceEpoch;

  test('each payment goes to its part', () {
    for (final (wide, part, payees) in [
      (fuelCar, 'Fuel', ['Shell', 'Lakeview Fuels', 'INDIAN OIL COR', 'Lakeview Petro Mart', 'Fuel surcharge', 'RIVERSIDE PETROLEUM']),
      (fuelCar, 'Car', ['Lakeview Motors', 'Parkplus', 'Car wash corner', 'City Honda']),
      (fun, 'Cabs', ['Uber', 'OLA', 'Rapido', 'Namma Yatri', 'ROPPEN']),
      (fun, 'Public transport', ['Namma Metro', 'BMTC', 'KSRTC', 'DMRC Recharge']),
      (fun, 'Trips', ['Agoda', 'Indian Railways', 'ConfirmTkt', 'EMT FLIGHT', 'INDIGO', 'Lakeview Resor']),
      (fun, 'Entertainment', ['PVR', 'BookMyShow', 'PlayStation', 'District', 'Lakeview Arcade']),
      (net, internet, ['Reliance Jio I', 'JIO Recharge', 'Airtel', 'BSNL']),
      (net, rentals, ['Rentomojo', 'Furlenco']),
      (net, subscriptions, ['Netflix', 'Google', 'Claude', 'JioHotstar', 'Happy Tunes']),
      (net, loose, ['Debit card annual fee']),
    ]) {
      for (final p in payees) {
        expect(finer(wide, p), part, reason: p);
      }
    }
    expect(finer('Shopping', 'Shell'), 'Shopping');
    expect(finer('Car', 'Shell'), 'Car', reason: 'what you picked stays');
    expect(finer(fun, 'UPI payment', 'ATL/LAKEVIEW RAILWAY'), 'Trips', reason: 'the bank text helps when the name does not');
    expect(finer(net, 'Happy Tunes', 'UPICC/DR/#/Happy Tunes/JIOP/#'), subscriptions, reason: 'JIOP is a bank code');
    expect([for (final x in ['Shell', 'Uber', 'City Honda', 'Namma Metro', 'IRCTC', 'Netflix', 'Airtel']) categoryOf(x)], ['Fuel', 'Cabs', 'Car', 'Public transport', 'Trips', subscriptions, internet]);
    expect(startCategories.any(wide.containsKey), false);
  });

  String file(List<(String, String, int, String)> rows, [List<Json> budget = const []]) {
    final f = jsonDecode(newFile(File('docs/format.json').readAsStringSync())) as Json;
    f['categories'] = [for (final c in [fuelCar, fun, net, loose]) {'name': c, 'group': 'everyday'}];
    f['budget'] = budget;
    f['transactions'] = [for (final (i, (day, payee, v, c)) in rows.indexed) {'id': 'r$i', 'date': day, 'account': 'Kotak', 'payee': payee, 'amount': -v, 'category': c, 'source': 'statement'}];
    return jsonEncode(f);
  }

  final rows = [('2026-12-02', 'Shell', 3000, fuelCar), ('2026-12-03', 'Lakeview Motors', 1000, fuelCar), ('2026-12-04', 'Uber', 200, fun), ('2026-12-05', 'Netflix', 649, net)];
  Json line(String name, num limit, [List<String>? cats]) => {'category': name, 'limit': limit, 'now': limit, 'categories': ?cats};

  test('limits of older files cover the parts, in the app and in the warnings', () {
    final f = file(rows, [line('Fuel and car', 9000, [fuelCar]), line('Travel and entertainment', 5000), line('Internet and subscriptions', 4000)]), h = historyOf(jsonDecode(f) as Json), l = Ledger();
    Map<String, int> app() => {for (final r in Book({...l.d, 'now': at}, h).budget('2026-12')) r.name: r.spent};
    Map<String, int> told() => {for (final x in budgetOf(h, l, allPayments(h, l, const {}), '2026-12')) x.name: x.spent};
    expect(app(), {'Fuel and car': 400000, 'Travel and entertainment': 20000, 'Internet and subscriptions': 64900});
    expect(told(), app());
    l.limit({'category': 'Fuel', 'limit': 5000, 'now': 0}, at);
    expect((app()['Fuel'], app()['Fuel and car']), (300000, 100000), reason: 'a limit of its own wins');
    expect((told()['Fuel'], told()['Fuel and car']), (300000, 100000));
    l
      ..limit({'category': 'Fuel and car', 'limit': 0, 'now': 0}, at)
      ..limit({'category': internet, 'limit': 900, 'now': 0}, at);
    expect(app(), {'Travel and entertainment': 20000, 'Internet and subscriptions': 64900, 'Fuel': 300000, internet: 0, 'Car': 100000});
    expect((told()['Fuel'], told()['Fuel and car'], told()['Internet and subscriptions']), (300000, 0, 64900));
  });

  test('the categories of 0.18', () {
    expect([for (final x in ['City Hardware', 'Passport Seva', 'Happy Pets Shop', 'Kidzone', 'Cult.fit', 'Lakeview Gym']) categoryOf(x)], [homeCare, taxes, 'Pets', 'Kids', 'Fitness', 'Fitness']);
    expect(readWording('OFFUS EMI,INT NBR:12', out: true, card: true).category, cardEmi);
    expect(readWording('IGST-CI@18%', out: true, card: true).category, bankFees);
    expect(readWording('ATM WDL 123456 LAKEVIEW', out: true, card: false).category, cash);
    expect((mayGive('Pets', [loose]), mayGive('Pets', [loose, 'Pets']), mayGive('Pets', startCategories), mayGive('Shopping', [])), (false, true, true, true));
    final l = Ledger(), at0 = at - 60000;
    l.addManual({'payee': 'Asha Funds', 'amount': 5000, 'category': 'Investment', 'account': 'Kotak'}, at0);
    l.addManual({'payee': 'Lakeview Cafe', 'amount': 100, 'category': 'Eating out and delivery', 'account': 'Kotak'}, at0);
    final b = Book({...l.d, 'now': at}, historyOf(jsonDecode(file([])) as Json));
    expect(b.categories, containsAll(['Investment', b.sentToFamily, ...newerCategories]));
    expect(b.spendingCategories.any((c) => c == 'Investment' || c == b.sentToFamily), false, reason: 'a limit makes no sense there');
    expect((total(b.spendingIn('2026-12')), b.investedIn('2026-12'), l.day(at).$1), (10000, 500000, 10000));
  });

  test('a limit can be taken away, in the file and on another device too', () {
    final f = file(rows, [line('Fuel and car', 9000, [fuelCar]), line('Travel and entertainment', 5000)]), h = historyOf(jsonDecode(f) as Json), l = Ledger()..limit({'category': 'Shopping', 'limit': 900, 'now': 0}, at);
    Map<String, int?> app(Json h, Ledger l) => {for (final r in Book({...l.d, 'now': at}, h).budget('2026-12')) r.name: r.limit};
    Set<String> told(Json h, Ledger l) => {for (final x in budgetOf(h, l, allPayments(h, l, const {}), '2026-12')) x.name};
    l
      ..limit({'category': 'Fuel and car', 'limit': null, 'now': 0}, at + 1)
      ..limit({'category': 'Shopping', 'limit': null, 'now': 0}, at + 1);
    expect(app(h, l), {'Travel and entertainment': 500000, 'Fuel': null, 'Car': null, subscriptions: null}, reason: 'the payments show under their own names');
    expect(told(h, l), {'Travel and entertainment'});
    final next = historyOf(jsonDecode(mergeFile(f, f, l, at + 1000)!) as Json);
    expect(app(next, Ledger()), app(h, l));
    expect(told(next, Ledger()), {'Travel and entertainment'});
    l.limit({'category': 'Fuel and car', 'limit': 7000, 'now': 0}, at + 2000);
    expect((app(next, l)['Fuel and car'], told(next, l).contains('Fuel and car')), (700000, true), reason: 'and set again');
    expect(() => l.limit({'category': 'Fuel'}, at), throwsFormatException);
  });

  test('the file keeps its names, and what you change still counts', () {
    final f = file(rows), h = historyOf(jsonDecode(f) as Json), l = Ledger();
    Map<String, String> cats() => {for (final p in allPayments(h, l, const {})) p.payee: p.category};
    expect(cats().values, ['Fuel', 'Car', 'Cabs', subscriptions]);
    final e = Book({...l.d, 'now': at}, h).all.firstWhere((e) => e.payee == 'Lakeview Motors');
    l.edit(e.id, {...e.toEdit(), 'category': 'Shopping'}, true, at);
    expect(cats()['Lakeview Motors'], 'Shopping');
    final out = jsonDecode(mergeFile(f, f, l, at + 1000)!) as Json, t = {for (final x in (out['transactions'] as List).cast<Json>()) x['payee']: x};
    expect((t['Shell']!['category'], t['Lakeview Motors']!['category'], t['Lakeview Motors']!['original_category']), (fuelCar, 'Shopping', fuelCar));
    expect(historyOf(out)['rows'][1][5], 'Shopping');
  });

  test('names learned from an older file become the parts', () {
    final l = Ledger()..history({...historyOf(jsonDecode(file(rows)) as Json), 'learn': {'lakeview fuels': fuelCar, 'asha tester': fun}}, at);
    expect((l.guess('Lakeview Fuels', ''), l.guess('Asha Tester', '')), ('Fuel', 'Entertainment'));
  });

  test('the parts can be picked, the wide ones no longer', () {
    final b = Book({...Ledger().d, 'now': at}, historyOf(jsonDecode(file(rows)) as Json));
    expect(b.categories, containsAll(['Fuel', 'Car', 'Cabs', 'Public transport', 'Trips', 'Entertainment', internet, subscriptions, rentals, 'Household bills', 'Education']));
    expect(b.categories.any(wide.containsKey), false);
    expect(b.categories.toSet().length, b.categories.length);
  });

  group('on the screens', () {
    setUpAll(loadFonts);
    for (final lang in ['en', 'hi']) {
      testWidgets('limits in the first setup without any payments, $lang', (t) async {
        addTearDown(() => speak('en'));
        final app = await start(t, FakeDevice(file: false, phone: true)..notes['language'] = lang, size: const Size(320, 640), guide: true);
        final fresh = app.device.startFresh();
        await t.pump(const Duration(milliseconds: 200));
        await fresh;
        app.setGuide(Stage.plan);
        await t.pumpAndSettle();
        expect(find.text(say('Do you want monthly limits?')), findsOneWidget);
        await t.tap(find.text(say('Add a limit')));
        await t.pumpAndSettle();
        await t.tap(find.text(say('Groceries')));
        await t.enterText(find.byType(TextField).last, '4000');
        await t.ensureVisible(find.text(say('Save')));
        await t.tap(find.text(say('Save')));
        await t.pumpAndSettle();
        await shot(t, 'guide-limits-$lang');
        await t.tap(find.text(say('Use these')));
        await t.pumpAndSettle();
        expect(app.guide, Stage.done);
        expect(app.book.budget(app.book.thisMonth).single.limit, 400000);
      });
    }
    testWidgets('removing a limit, with a way back', (t) async {
      final app = await start(t, FakeDevice(phone: true)), had = app.book.budget('2026-12').firstWhere((r) => r.name == 'Groceries').limit;
      int? limit() => app.book.budget('2026-12').where((r) => r.name == 'Groceries').firstOrNull?.limit;
      openBudgetLine(t.element(find.byType(Shell)), 'Groceries');
      await t.pumpAndSettle();
      await t.tap(find.text('Remove this limit'));
      await t.pumpAndSettle();
      expect(limit(), null);
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(had, isNotNull);
      expect(limit(), had);
      app.hideToast();
    });
    for (final (lang, size) in [('en', const Size(390, 1300)), ('hi', const Size(320, 1300))]) {
      testWidgets('splitting a limit, $lang', (t) async {
        addTearDown(() => speak('en'));
        final d = FakeDevice(phone: true)..notes['language'] = lang, app = await start(t, d, size: size), b = app.book;
        final r = b.budget(b.thisMonth).firstWhere((r) => r.own.single == net), parts = b.partLimits(r.name);
        expect(parts.fold<int>(0, (n, x) => n + x.$2), r.limit);
        expect(parts.length, greaterThan(1));
        openBudgetLine(t.element(find.byType(Shell)), r.name);
        await t.pumpAndSettle();
        await shot(t, 'finer-line-$lang');
        final whole = b.budget(b.thisMonth).fold(0, (n, r) => n + (r.limit ?? 0));
        await t.ensureVisible(find.text(say('Split this limit')));
        await t.tap(find.text(say('Split this limit')));
        await t.pumpAndSettle();
        final now = app.book.budget(b.thisMonth);
        expect(now.any((x) => x.name == r.name), false);
        expect({for (final (n, v) in parts) n: v}, {for (final x in now) if (parts.any((p) => p.$1 == x.name)) x.name: x.limit});
        expect(now.fold(0, (n, r) => n + (r.limit ?? 0)), whole, reason: 'the total stays');
        app.hideToast();
        app.goPlan(Plan.budget);
        await t.pumpAndSettle();
        await shot(t, 'finer-budget-$lang');
        openCategory(t.element(find.byType(Shell)));
        await t.pumpAndSettle();
        await shot(t, 'finer-new-$lang');
      });
    }
  });
}
