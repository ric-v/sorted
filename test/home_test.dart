import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/home_file.dart';
import 'package:sorted/core/home_sums.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/locked.dart';

import 'home_phones.dart';
import 'tax_test.dart' show pay;

void main() {
  group('the sums', () {
    test('are those of the drawings on both phones', () async {
      final (a, b) = await twoPhones();
      final h = a.book.ours!, g = b.book.ours!;
      for (final x in [h, g]) {
        expect((x.together('2027-01'), x.paidBy('2027-01', 'a'), x.paidBy('2027-01', 'b'), x.part('2027-01', 'a')), (4400000, 3390000, 1010000, 2200000));
        expect(x.limit, 5200000);
        expect(x.between.map((m) => (m.day, m.paise, m.from)), [('2027-01-03', 1100000, 'b')], reason: 'both phones saw it, and it counts once');
      }
      expect((h.owed, g.owed), (90000, -90000));
      // December was before the home began.
      expect(h.owes('2026-12'), 0);
      expect(h.budget('2027-01').first, (category: 'Rent', mine: 2800000, theirs: 0, limit: 2800000));
      expect(h.budget('2027-01')[1], (category: 'Groceries', mine: 330000, theirs: 610000, limit: 1400000));
    });

    test('shared by income, by own amounts, and for one alone', () async {
      final (a, b) = await twoPhones();
      await a.homeSet('split:2027-01', {'how': 'income', 'a': 60});
      expect(a.book.ours!.owed, 44000 * 40 - 1010000 - 1100000);
      await a.homeSet('split:2027-01', {'how': 'own', 'who': 'b', 'paise': 2000000});
      expect(a.book.ours!.owed, 2000000 - 1010000 - 1100000);
      // A new way from February leaves January as it was.
      await a.homeSet('split:2027-01', {'how': 'half'});
      await a.homeSet('split:2027-02', {'how': 'income', 'a': 90});
      expect(a.book.ours!.owed, 90000);
      // A present for the other one, paid by Sam.
      final ring = a.ledger.entries.firstWhere((e) => e['payee'] == 'Ring Shop')['id'], basket = a.ledger.entries.lastWhere((e) => e['payee'] == 'Fresh Basket')['id'];
      await a.pref('home:$ring', {'for': 'other'});
      expect(a.book.ours!.owed, 90000 + 250000);
      await a.pref('home:$ring', {'for': 'me'});
      expect(a.book.ours!.owed, 90000);
      await a.pref('home:$basket', {'no': true});
      expect(a.book.ours!.owed, 90000 - 165000);
      await a.syncHome();
      await b.syncHome();
      expect(b.book.ours!.owed, -(90000 - 165000));
    });

    test('what is left goes into the next month, unless that is off', () async {
      final (a, _) = await twoPhones();
      a.clock = '2027-02-02';
      a.show();
      expect(a.book.ours!.owed, 90000);
      expect(a.book.ours!.before('2027-02'), 90000);
      await a.homeSet('carry', false);
      expect(a.book.ours!.owed, 0);
      await a.homeSet('carry', true);
      await a.homeSet('settled:x', {'from': 'b', 'paise': 90000, 'day': '2027-02-02'});
      expect(a.book.ours!.owed, 0);
    });

    test('a change of the split does not lose a rupee', () {
      for (final s in const [HomeSplit(), HomeSplit(SplitBy.income, 33), HomeSplit(SplitBy.own, 50, 'b', 700001)]) {
        for (final n in const [0, 1, 99999, 700000, 1234567]) {
          expect(s.of('a', n) + s.of('b', n), n);
          expect(s.of('a', n) >= 0 && s.of('b', n) >= 0, isTrue);
        }
        expect(jsonEncode(HomeSplit.of(s.toJson()).toJson()), jsonEncode(s.toJson()));
      }
    });
  });

  test('only your part counts in your own budget', () async {
    final (a, b) = await twoPhones();
    int spent(HomePhone p) => p.book.spendingIn('2027-01').fold(0, (t, e) => t + e.signed);
    // Half of the home, and what is only yours.
    expect(spent(a), 2200000 + 64000 + 250000);
    expect(spent(b), 2200000 + 320000, reason: 'the money for the home is not spent again');
    await a.pref('inHand', 100000);
    await a.pref('saving', 0);
    final s = a.book.safe!;
    expect(s.pool - s.today, 10000000 - 2514000 - 90000, reason: 'what Meera still owes is not there yet');
    expect(s.lines.any((l) => l.$1 == 'Still to come from Meera' && l.$2 == -90000), isTrue);
    // Without the home everything is as before.
    await a.homeEnd();
    expect(a.book.ours, isNull);
    expect(spent(a), 2800000 + 100000 + 330000 + 160000 + 64000 + 250000);
  });

  test('the bills: paid, open, and taken', () async {
    final (a, b) = await twoPhones();
    List<(String, String, bool)> of(HomePhone p) => [for (final x in p.book.ours!.bills('2027-01')) (x.name, x.who, x.paid != null)];
    const all = [('Palm Grove Rent', 'a', true), ('Home Broadband', 'a', true), ('Household help', 'b', true), ('City Power', 'a', true), ('Cooking gas', 'a', false), ('Water filter service', '', false)];
    expect(of(a), all);
    expect(of(b), all);
    await b.homeSet('took:6:2027-01', 'b');
    await b.homeSet('paid:5:2027-01', {'by': 'b', 'day': '2027-01-19'});
    await b.syncHome();
    await a.syncHome();
    expect(of(a).skip(4), [('Cooking gas', 'a', true), ('Water filter service', 'b', false)]);
    expect(a.book.ours!.bills('2027-02').map((x) => x.who).toList(), ['a', 'a', 'b', 'a', 'a', ''], reason: 'taken for one month only');
    expect(a.book.ours!.bills('2026-12'), isEmpty);
  });

  group('what goes out', () {
    test('has no bank, no note, no other payment, and no id of this app', () async {
      final (a, _) = await twoPhones();
      await a.edit('${a.ledger.entries.elementAt(3)['id']}', {'payee': 'Fresh Basket', 'category': 'Groceries', 'account': 'Kotak', 'note': 'a surprise'});
      await a.syncHome();
      final s = inside(a);
      for (final w in ['Kotak', 'surprise', 'Ring Shop', 'Corner Cafe', 'Paper Moon', 'Meera Example', for (final e in a.ledger.entries) '${e['id']}']) {
        expect(s.contains(w), isFalse, reason: w);
      }
      expect(s.contains('City Power'), isTrue);
      expect(locked(a.drive[homeName]!), isTrue);
      expect(a.book.ours!.keptIn('2027-01'), 2);
      expect('${a.state}'.contains('${jsonDecode(a.homeText!)['key']}'), isFalse, reason: 'no screen gets the key');
    });

    test('goes again when it is made private', () async {
      final (a, b) = await twoPhones();
      expect(b.book.ours!.theirs.map((p) => p.payee), contains('City Power'));
      await a.pref('home:${a.ledger.entries.firstWhere((e) => e['payee'] == 'City Power')['id']}', {'no': true});
      await a.syncHome();
      await b.syncHome();
      expect(b.book.ours!.theirs.map((p) => p.payee), isNot(contains('City Power')));
      expect(inside(b).contains('City Power'), isTrue, reason: 'the bill of that name stays, which both can see');
    });
  });

  group('two phones and one file', () {
    test('a limit changed on both: the later one counts, and says who', () async {
      final (a, b) = await twoPhones();
      b.later();
      a.later();
      await a.homeSet('limit:Groceries', 1500000);
      for (var i = 0; i < 40; i++) {
        b.later();
      }
      await b.homeSet('limit:Groceries', 1600000);
      await b.syncHome();
      await a.syncHome();
      await b.syncHome();
      for (final p in [a, b]) {
        expect(p.book.ours!.limits['Groceries'], isA<({int paise, String by, int at})>().having((x) => (x.paise, x.by), 'limit', (1600000, 'b')));
      }
    });

    test('nothing is lost when both save at once', () async {
      final (a, b) = await twoPhones();
      b.ledger.addManual({'payee': 'Daily Mart', 'amount': 500, 'category': 'Groceries', 'account': 'SBI', 'note': '', 'tags': '', 'split': <dynamic>[]}, b.now);
      b.show();
      final mine = lockHome((jsonDecode(b.homeText!) as Json)['doc'] as Json, LockKey.fromText('${(jsonDecode(b.homeText!) as Json)['key']}'));
      await b.syncHome();
      final withB = a.drive[homeName]!;
      // Meera's save lands between Sam's reading and writing.
      a.drive[homeName] = mine;
      await a.homeSet('limit:Groceries', 1500000);
      a.between = () => a.drive[homeName] = withB;
      await a.syncHome();
      await b.syncHome();
      expect(a.book.ours!.theirs.length, 5);
      expect(b.book.ours!.limits['Groceries']!.paise, 1500000);
    });

    test('a file is not written when nothing changed', () async {
      final (a, b) = await twoPhones();
      await b.syncHome();
      await a.syncHome();
      final was = a.drive[homeName];
      await a.syncHome();
      await b.syncHome();
      expect(identical(a.drive[homeName], was), isTrue);
    });

    test('offline it waits, and says so', () async {
      final (a, _) = await twoPhones();
      a.offline = true;
      expect(await a.syncHome(), isFalse);
      expect(str(a.state['ours'] as Json, 'error'), isNotEmpty);
      expect(a.book.ours!.owed, 90000);
      a.offline = false;
      expect(await a.syncHome(), isTrue);
      expect(str(a.state['ours'] as Json, 'error'), isEmpty);
    });

    test('a damaged file is left alone', () async {
      final (a, _) = await twoPhones();
      final bad = Uint8List.fromList(a.drive[homeName]!)..[200] ^= 1;
      a.drive[homeName] = bad;
      expect(await a.syncHome(), isTrue, reason: 'trying again does not help');
      expect(identical(a.drive[homeName], bad), isTrue);
      expect('${(a.state['ours'] as Json)['error']}', contains('damaged'));
    });
  });

  group('the code', () {
    test('is easy to read out, and hard to guess', () {
      final c = newCode();
      expect(isCode(c), isTrue);
      expect(c, isNot(newCode()));
      expect(codeOf(' ${inGroups(c).join(' - ').toLowerCase()} '), c);
      expect(isCode('O0IL'), isFalse);
    });

    test('shows until the other one is in', () async {
      final a = HomePhone('2027-01-19', samPays());
      expect(await a.homeStart(name: 'Our home', mine: 'Sam', other: 'Meera', cloud: true), '');
      final code = str(a.state['ours'] as Json, 'code');
      expect(isCode(code), isTrue);
      final b = HomePhone('2027-01-19', [])..drive = a.drive;
      await expectLater(b.homeLook(a.drive[homeName]!, newCode()), throwsA(isA<WrongPassword>()));
      final seen = await b.homeLook(a.drive[homeName]!, code.toLowerCase());
      expect(seen.name, 'Our home');
      expect(seen.names, {'a': 'Sam', 'b': 'Meera'});
      await b.homeJoin((await b.homeFind(cloud: true))!, code, me: 'b', name: 'Meera');
      await a.syncHome();
      expect(str(a.state['ours'] as Json, 'code'), isEmpty);
      expect(a.book.ours!.joined, isTrue);
    });

    test('a new one shuts the old one out', () async {
      final (a, b) = await twoPhones();
      expect(await a.homeNewCode(), '');
      final code = str(a.state['ours'] as Json, 'code');
      await b.syncHome();
      expect(yes(b.state['ours'] as Json, 'locked'), isTrue);
      expect(await b.homeUnlock(newCode()), isNotEmpty);
      expect(await b.homeUnlock(code), '');
      expect(yes(b.state['ours'] as Json, 'locked'), isFalse);
      expect(b.book.ours!.owed, -90000);
      await a.homeCodeDone();
      await a.syncHome();
      expect(str(a.state['ours'] as Json, 'code'), isEmpty);
    });

    test('a phone that joins again keeps what only the file knows', () async {
      final (a, b) = await twoPhones();
      await a.homeNewCode();
      final c = HomePhone('2027-01-20', [pay('2027-01-20', 700, 'Fresh Basket', 'Groceries')])..drive = a.drive;
      await c.homeJoin((await c.homeFind(cloud: true))!, str(a.state['ours'] as Json, 'code'), me: 'b', name: 'Meera');
      await a.syncHome();
      expect(a.book.ours!.paidBy('2027-01', 'b'), 1010000 + 70000);
      expect(c.book.ours!.paidBy('2027-01', 'b'), 1010000 + 70000);
      expect(c.book.ours!.owed, -a.book.ours!.owed);
      expect(b.book.ours, isNotNull);
    });
  });

  test('sent by hand', () async {
    final a = HomePhone('2027-01-19', samPays()), b = HomePhone('2027-01-19', meeraPays());
    await a.homeStart(name: 'Our home', mine: 'Sam', other: 'Meera', cloud: false);
    expect(a.drive, isEmpty);
    await a.homeSend();
    expect(a.sent.single.name, homeName);
    await b.homeJoin((at: '', where: '', bytes: a.sent.single.bytes), str(a.state['ours'] as Json, 'code'), me: 'b', name: 'Meera');
    await b.homeSend();
    final old = b.sent.single.bytes;
    expect(await a.homeTake(old), '');
    expect(a.book.ours!.together('2027-01'), 4400000);
    // An older file that comes again undoes nothing.
    await b.pref('home:${b.ledger.entries.firstWhere((e) => e['payee'] == 'Daily Mart')['id']}', {'no': true});
    await b.homeSend();
    await a.homeTake(b.sent.single.bytes);
    await a.homeTake(old);
    expect(a.book.ours!.together('2027-01'), 4400000 - 425000);
    expect(await a.homeTake(Uint8List.fromList(utf8.encode('hello'))), contains('not a home file'));
    final other = HomePhone('2027-01-19', []);
    await other.homeStart(name: 'X', mine: 'A', other: 'B', cloud: false);
    await other.homeSend();
    expect(await a.homeTake(other.sent.single.bytes), isNotEmpty);
  });

  group('leaving', () {
    test('takes everything of yours out, and keeps sums of the other', () async {
      final (a, b) = await twoPhones();
      await a.homeLeave();
      expect(a.book.ours, isNull);
      final past = map(a.state['ours'] as Json, 'past')!;
      expect(past['months'], {'2027-01': [3390000, 1010000]});
      expect(a.homeText!.contains('Daily Mart'), isFalse);
      expect(a.homeText!.contains('"key"'), isFalse);
      await b.syncHome();
      expect(b.book.ours!.otherLeft, isTrue);
      expect(b.book.ours!.theirs, isEmpty);
      expect(a.ledger.entries.length, 8);
    });

    test('waits for a connection', () async {
      final (a, b) = await twoPhones();
      a.offline = true;
      await a.homeLeave();
      expect(a.book.ours, isNull);
      await b.syncHome();
      expect(b.book.ours!.otherLeft, isFalse);
      a.offline = false;
      await a.syncHome();
      await b.syncHome();
      expect(b.book.ours!.otherLeft, isTrue);
      expect(map(a.state['ours'] as Json, 'doc'), isNull);
    });
  });

  test('a file from someone else is cleaned before it is used', () {
    final x = cleanHome({
      'home': 1, 'id': 'x', 'name': 'a\nb', 'since': 'soon', 'people': {'a': {'name': 7}, 'c': {'name': 'C'}},
      'own': {'a': {'u': 'no', 'pays': [['1', '2027-13-01', 'x', 5, 'Rent', 'both'], ['2', '2027-01-01', 'y', -5, 'Rent', 'both'], ['3', '2027-01-01', 'z' * 200, 5, '', 'c'], 4, ['4']], 'moves': ['x', ['1', '2027-01-01', 100, 'yes']]}},
      'shared': {'limit:Rent': {'v': 'many', 'u': 1, 'by': 'z'}, 'bill:1': 5, 'split:2027-01': {'v': [1], 'u': 1}},
    });
    expect((x['name'], x['since'], '${(x['people'] as Map).keys}'), ('a b', '2026-01', '(a, b)'));
    final pays = map(map(x, 'own'), 'a')!['pays'] as List;
    expect(pays.length, 1);
    expect((pays[0][2] as String).length, 80);
    final h = OurHome(const {'me': 'b'}, x, const [], (_) => null, '2027-01-19');
    expect((h.limit, h.owed, h.bills('2027-01').length, h.budget('2027-01').length), (0, h.owed, 0, 1));
    expect(() => cleanHome({'home': 2, 'id': 'x'}), throwsA(isA<NewerHome>()));
    expect(() => cleanHome({}), throwsA(isA<NotABackup>()));
  });
}
