import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/book.dart';
import 'package:sorted/core/finance_file.dart';
import 'package:sorted/core/imports.dart';
import 'package:sorted/core/intake.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/rows.dart';
import 'package:sorted/core/statement.dart';
import 'package:sorted/core/transfers.dart';
import 'package:sorted/say.dart';
import 'package:sorted/ui.dart' hide Row;

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot, start;

/// Money between your own accounts is neither spending nor income.
int n = 0;
Move out(String day, int rupees, String account, String payee, {String ref = '', String category = loose}) => (id: 'h:${n++}', day: day, paise: rupees * 100, out: true, account: account, payee: payee, ref: ref, category: category);
Move into(String day, int rupees, String account, String payee, {String ref = '', String category = 'Other money in'}) => (id: 'h:${n++}', day: day, paise: rupees * 100, out: false, account: account, payee: payee, ref: ref, category: category);

List<Object?> row(String id, String day, String account, String payee, int rupees, String category, [Json? more]) => [id, day, account, payee, rupees * 100, category, ?more];
Json hist(List<List<Object?>> rows) => {'rows': rows, 'cats': <dynamic>[], 'budget': <dynamic>[]};

void main() {
  final at = DateTime(2026, 12, 20, 12).millisecondsSinceEpoch;
  Map<String, String> cats(Json h, Ledger l, [Json dup = const {}]) => {for (final p in allPayments(h, l, dup)) p.id: p.category};

  group('finding both sides', () {
    int pairs(Move a, Move b, [Set<String> no = const {}]) => pairsIn([a, b], no).length;
    test('takes the same sum in another account within days', () {
      expect(pairs(out('2026-12-01', 5000, 'SBI', 'Asha Tester'), into('2026-12-02', 5000, 'Kotak', 'ASHA TESTER')), 1);
      expect(pairs(out('2026-12-01', 5000, 'SBI', 'Payment'), into('2026-12-04', 5000, 'Kotak', 'Money in')), 1);
      expect(pairs(out('2026-12-01', 5000, 'SBI', 'Payment'), into('2026-12-05', 5000, 'Kotak', 'Money in')), 0, reason: 'too late');
      expect(pairs(out('2026-12-01', 5000, 'SBI', 'Payment'), into('2026-12-01', 5000, 'SBI', 'Money in')), 0, reason: 'one account');
      expect(pairs(out('2026-12-01', 5000, 'SBI card', 'Payment'), into('2026-12-01', 5000, 'Kotak', 'Money in')), 0, reason: 'a card');
      expect(pairs(out('2026-12-01', 5000, 'SBI', 'Meera Stores', category: 'Groceries'), into('2026-12-01', 5000, 'Kotak', 'Money in')), 0, reason: 'it has a category');
      expect(pairs(out('2026-12-01', 5000, 'SBI', 'Payment'), into('2026-12-01', 5000, 'Kotak', 'Acme', category: 'Salary')), 0);
    });
    test('leaves two people with the same small sum alone', () {
      expect(pairs(out('2026-12-01', 500, 'SBI', 'Ravi Kumar'), into('2026-12-01', 500, 'Kotak', 'Meera Das')), 0);
      expect(pairs(out('2026-12-01', 200, 'SBI', 'Payment'), into('2026-12-01', 200, 'Kotak', 'Money in')), 0);
    });
    test('goes by the reference first', () {
      const a = '634500000001', b = '634500000002';
      expect(pairs(out('2026-12-01', 5000, 'SBI', 'Payment', ref: a), into('2026-12-01', 5000, 'Kotak', 'Money in', ref: b)), 0);
      expect(pairsIn([out('2026-12-01', 50, 'SBI', 'Ravi', ref: a), into('2026-12-01', 50, 'Kotak', 'Meera', ref: a)], {}).single.sure, true);
    });
    test('uses each payment once, the closest first', () {
      final o = out('2026-12-03', 5000, 'SBI', 'Payment'), near = into('2026-12-03', 5000, 'Kotak', 'Money in'), far = into('2026-12-05', 5000, 'Yes Bank', 'Money in');
      expect(pairsIn([far, o, near], {}).single.into, near);
      expect(pairsIn([o, near], {pairKey(o, near)}), isEmpty);
    });
  });

  test('your own names', () {
    for (final x in ['Asha Tester', 'ASHA TESTER', 'asha.tester@okaxis', 'Mr Asha Tester']) {
      expect(isOwnName(x, ['Asha Tester']), true, reason: x);
    }
    for (final x in ['Asha', 'Asha Mehta', 'UPI payment', 'HDFC Bank', '']) {
      expect(isOwnName(x, ['Asha Tester']), false, reason: x);
    }
    expect([for (final x in ['Asha Tester', 'asha@ybl', '9876500000@ybl', 'HDFC Bank', 'Payment', 'Money in', '']) canBeOwnName(x)], [true, true, false, false, false, false, false]);
  });

  test('marking one side takes the other along, remembers the name, and can be undone', () {
    final h = hist([
      row('a', '2026-12-01', 'SBI', 'Asha Tester', -9000, loose),
      row('b', '2026-12-02', 'Kotak', 'Money in', 9000, 'Other money in'),
      row('c', '2026-11-01', 'SBI', 'ASHA TESTER', -700, loose),
      row('d', '2026-11-01', 'SBI', 'Ravi Kumar', -700, loose),
      row('e', '2026-11-03', 'SBI', 'Asha Tester', -100, 'Groceries'),
    ]), l = Ledger();
    expect(markOwn(h, l, {}, ['h:a'], true, 'Asha Tester', at), 2);
    expect(cats(h, l), {'a': ownTransfer, 'b': ownTransfer, 'c': ownTransfer, 'd': loose, 'e': 'Groceries'});
    expect(ownNames(l), ['Asha Tester']);
    undoOwn(h, l, at + 1000);
    expect(cats(h, l), {'a': loose, 'b': 'Other money in', 'c': loose, 'd': loose, 'e': 'Groceries'});
    expect(ownNames(l), isEmpty);

    markOwn(h, l, {}, ['h:a'], true, '', at + 2000);
    markOwn(h, l, {}, ['h:b'], false, '', at + 3000);
    expect((cats(h, l)['a'], cats(h, l)['b']), (loose, 'Other money in'), reason: 'both sides count again');
    markOwn(h, l, {}, const [], true, 'Asha Tester', at + 4000);
    expect((cats(h, l)['a'], cats(h, l)['c']), (loose, ownTransfer), reason: 'what you said no to stays');
  });

  test('saying no to a pair is remembered', () {
    final h = hist([row('a', '2026-12-01', 'SBI', 'Payment', -9000, loose), row('b', '2026-12-02', 'Kotak', 'Money in', 9000, 'Other money in')]), l = Ledger();
    Book book() => Book({...l.d, 'now': at}, h);
    expect(book().ownPairs.length, 1);
    refusePair(h, l, {}, 'h:a', 'h:b', at);
    expect(book().ownPairs, isEmpty);
    expect(cats(h, l), {'a': loose, 'b': 'Other money in'});
  });

  test('alerts: your name counts at once, and is never the salary', () {
    final l = Ledger()..pref(ownNamesPref, ['Asha Tester'], at)..pref('inHand', 60000, at);
    takeIn(l, 'sms', false, 'SMS', 'AX-KOTAKB-S', 'Received Rs.60000.00 in your Kotak Bank AC X1111 from ASHA TESTER on 20-12-26.UPI Ref:636112345679.', at);
    takeIn(l, 'sms', false, 'SMS', 'AX-KOTAKB-S', 'Sent Rs.250.00 from Kotak Bank AC X1111 to asha.tester@okaxis on 20-12-26.UPI Ref 636112345678.', at);
    expect([for (final e in l.entries) (e['category'], e['spending'])], [(ownTransfer, false), (ownTransfer, false)]);
    expect(l.day(at + 60000).$1, 0);
  });

  test('two people within the hour are not a transfer', () {
    final l = Ledger();
    takeIn(l, 'sms', false, 'SMS', 'AX-KOTAKB-S', 'Sent Rs.500.00 from Kotak Bank AC X1111 to RAVI KUMAR on 20-12-26.UPI Ref 636112345678.', at);
    takeIn(l, 'sms', false, 'SMS', 'AD-YESBNK-S', 'Your A/C XX2222 with YES BANK is credited for INR 500.00 on 20-12-2026 from MEERA DAS. UPI Ref 636112349999.', at + 60000);
    expect([for (final e in l.entries) e['category']], isNot(contains(ownTransfer)));
    expect(l.entries.length, 2);
  });

  test('a transfer stays one when its statement comes, in the file too', () {
    final fresh = newFile(File('docs/format.json').readAsStringSync()), l = Ledger(), now = DateTime(2026, 12, 27).millisecondsSinceEpoch;
    takeIn(l, 'sms', false, 'SMS', 'AX-KOTAKB-S', 'Sent Rs.7000.00 from Kotak Bank AC X1111 to NESTOR on 20-12-26.UPI Ref 636112345678.', at);
    final id = l.entries.single['id'] as String;
    markOwn(null, l, {}, [id], true, '', at + 1000);
    final s = Statement([Row('2026-12-20', '', 'UPI/DR/636112345678/NESTOR/YESB', 700000, out: true)], '', card: false, from: '2026-12-01', to: '2026-12-26');
    final account = l.entries.single['account'] as String, f = mergeFile(fresh, importOf(fresh, s, account, false, l, now).part, l, now)!;
    final t = [for (final t in (jsonDecode(f) as Json)['transactions'] as List) if ((t as Json)['source'] == 'statement') t].single;
    expect(t['category'], ownTransfer);
    final h = historyOf(jsonDecode(f) as Json);
    expect(cats(h, l, StatementIndex(h).match(l.entries)).values, everyElement(ownTransfer));
    expect(Book({...l.d, 'dup': StatementIndex(h).match(l.entries), 'now': now}, h).spendingIn('2026-12'), isEmpty);
  });

  group('on the screens', () {
    setUpAll(loadFonts);
    FakeDevice device([String second = 'Asha Tester']) {
      final d = FakeDevice(phone: true), f = jsonDecode(d.text!) as Json;
      (f['transactions'] as List).addAll([
        for (final (i, day, a, b, v, who) in [(0, '2026-12-24', 'Kotak', 'Yes Bank', 15000, 'Asha Tester'), (1, '2026-12-22', 'Yes Bank', 'Kotak', 8000, second)]) ...[
          {'id': 'own-$i-a', 'date': day, 'account': a, 'payee': who, 'amount': -v, 'category': loose, 'source': 'statement'},
          {'id': 'own-$i-b', 'date': day, 'account': b, 'payee': who, 'amount': v, 'category': 'Other money in', 'source': 'statement'},
        ],
      ]);
      d.take(jsonEncode(f));
      d.show();
      return d;
    }

    Entry of(App app, String id) => app.book.all.firstWhere((e) => e.id == 'h:$id');
    testWidgets('yes, no and undo in Review', (t) async {
      final app = await start(t, device('Payment'), tab: Tab.review), had = app.book.ownPairs.length, spent = total(app.book.spendingIn('2026-12'));
      expect(had, greaterThanOrEqualTo(2));
      await shot(t, 'own-review');
      await t.tap(find.text('Yes').first);
      await t.pumpAndSettle();
      expect(app.book.ownPairs.length, had - 1);
      expect(spent - total(app.book.spendingIn('2026-12')), 1500000);
      expect((of(app, 'own-0-a').isOwn, of(app, 'own-0-b').isOwn), (true, true));
      expect(app.book.ownNames.single, 'Asha Tester', reason: 'both sides had the name');
      await shot(t, 'own-toast');
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(total(app.book.spendingIn('2026-12')), spent);
      await t.tap(find.text('No').first);
      await t.pumpAndSettle();
      expect(app.book.ownPairs.length, had - 1);
      expect(of(app, 'own-0-a').isOwn, false);
    });
    testWidgets('the switch on a payment', (t) async {
      final app = await start(t, device(), tab: Tab.payments);
      app.openList(const Filter(words: 'asha tester', show: 'all'));
      await t.pumpAndSettle();
      await t.tap(find.text('Asha Tester').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Between my own accounts'));
      await t.pumpAndSettle();
      await shot(t, 'own-sheet');
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect([for (final x in ['own-0-a', 'own-0-b', 'own-1-a', 'own-1-b']) of(app, x).isOwn], [true, true, true, true]);
      expect(app.book.ownNames, ['Asha Tester']);
      expect(find.textContaining('left out too'), findsOneWidget);
      await t.tap(find.text('Asha Tester').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Between my own accounts'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect((app.book.ownNames.length, of(app, 'own-0-a').counts, of(app, 'own-1-a').isOwn), (0, true, true));
      app.hideToast();
    });
    testWidgets('in Hindi', (t) async {
      addTearDown(() => speak('en'));
      final app = await start(t, device()..notes['language'] = 'hi', size: const Size(320, 640), tab: Tab.review);
      expect(find.text(say('Between your own accounts?')), findsOneWidget);
      expect(find.text('हाँ'), findsWidgets);
      await shot(t, 'own-hi');
      app.go(Tab.home);
      await t.pumpAndSettle();
      expect(find.text('आपके अपने खातों के बीच?'), findsOneWidget);
      await shot(t, 'own-hi-home');
    });
    testWidgets('your names in Setup', (t) async {
      final app = await start(t, device(), size: const Size(390, 2400), tab: Tab.setup);
      await t.tap(find.text('Between your own accounts'));
      await t.pumpAndSettle();
      await t.tap(find.text('Add a name'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, '9876500000@ybl');
      await t.tap(find.text('Add').last);
      await t.pumpAndSettle();
      expect(find.textContaining('without a phone number'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'Asha Tester');
      await t.tap(find.text('Add').last);
      await t.pumpAndSettle();
      await shot(t, 'own-setup');
      expect((app.book.ownNames.single, of(app, 'own-0-a').isOwn), ('Asha Tester', true));
      app.hideToast();
    });
  });
}
