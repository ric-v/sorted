import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/intake.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/missing.dart';

/// Payments that no alert told about, found by the balances. All names are made up.
void main() {
  final t0 = DateTime(2027, 1, 4, 10).millisecondsSinceEpoch;
  const hour = 3600000;
  late Ledger l;
  setUp(() => l = Ledger());
  Took bank(String body, double h) => takeIn(l, 'sms', false, 'SMS', 'AX-KOTAKB-S', body, t0 + (h * hour).round());
  void paid(String to, int rs, int left, double h, [String ref = '']) => expect(bank('Rs.$rs.00 debited from Kotak Bank A/c XX1111 to $to on 04-01-27.${ref.isEmpty ? '' : ' UPI Ref $ref.'} Avl Bal Rs.$left.00', h), Took.payment);
  List<Gap> gaps([List rows = const [], Json dup = const {}]) => findGaps(l.box('marks'), l.box('gapsOff'), rows, l.entries, dup, t0 - 30 * dayMs);
  String say(Gap g) => '${g.account} ${g.out ? 'out' : 'in'} ${g.paise ~/ 100}';

  test('nothing is missing when the payments explain the balance', () {
    paid('Copper Cafe', 100, 5000, 0);
    paid('Green Pantry', 300, 4700, 1);
    bank('Sent Rs.50.00 from Kotak Bank AC X1111 to tea@ybl on 04-01-27.UPI Ref 636112345678.', 2);
    paid('Green Pantry', 200, 4450, 3);
    expect(gaps(), isEmpty);
  });

  test('a message that is read twice, seconds apart, is no gap', () {
    for (final first in [0.0, 0.001]) {
      l = Ledger();
      paid('Copper Cafe', 100, 5000, -5);
      // As it arrives and from the inbox, in either order.
      paid('Green Pantry', 300, 4460, first);
      bank('Rs.300.00 debited from Kotak Bank A/c XX1111 to Green Pantry on 04-01-27. Avl Bal Rs.4460.00', 0.001 - first);
      expect(l.entries.length, 2);
      expect(say(gaps().single), 'Kotak out 240');
    }
  });

  test('a payment without an alert is found, and filling it in closes the gap', () {
    paid('Copper Cafe', 100, 5000, 0);
    paid('Green Pantry', 300, 4460, 5);
    final g = gaps().single;
    expect(say(g), 'Kotak out 240');
    // Part of it first.
    l.addManual({'amount': 100, 'payee': 'Tea', 'account': 'Kotak', 'at': g.to - 1000, 'exact': true, 'since': g.from}, t0 + 6 * hour);
    expect(say(gaps().single), 'Kotak out 140');
    l.addManual({'amount': 140, 'payee': 'Bus', 'account': 'Kotak', 'at': g.to - 1000, 'exact': true, 'since': g.from}, t0 + 6 * hour);
    expect(gaps(), isEmpty);
  });

  test('a payment typed in with only its day counts too', () {
    paid('Copper Cafe', 100, 5000, 0);
    paid('Green Pantry', 300, 4460, 5);
    l.addManual({'amount': 240, 'payee': 'Tea', 'account': 'Kotak'}, t0 + 9 * hour);
    expect(gaps(), isEmpty);
  });

  test('a late alert joins what was filled in', () {
    paid('Copper Cafe', 100, 5000, 0);
    paid('Green Pantry', 300, 4460, 5);
    final g = gaps().single;
    l.addManual({'amount': 240, 'payee': 'Lunch', 'account': 'Kotak', 'at': g.to - 1000, 'exact': true, 'since': g.from}, t0 + 6 * hour);
    bank('Sent Rs.240.00 from Kotak Bank AC X1111 to thali@ybl on 04-01-27.UPI Ref 636112345679.', 3);
    expect([for (final e in l.entries) if (e['paise'] == 24000) e['payee']], ['Lunch']);
    expect(gaps(), isEmpty);
  });

  test('money that came in and is not here', () {
    paid('Copper Cafe', 100, 5000, 0);
    paid('Green Pantry', 300, 4772, 5);
    expect(say(gaps().single), 'Kotak in 72');
  });

  test('a balance that was told late is no gap', () {
    paid('Copper Cafe', 100, 5000, 0);
    paid('Green Pantry', 300, 5000, 2);
    paid('Lotus Books', 50, 4650, 3);
    expect(gaps(), isEmpty);
  });

  test('a balance of yesterday counts for yesterday', () {
    paid('Copper Cafe', 100, 5000, 0);
    final next = 24.0;
    bank('Sent Rs.50.00 from Kotak Bank AC X1111 to tea@ybl on 05-01-27.UPI Ref 636112345678.', next);
    bank('Available Bal in Kotak Bank A/c XX1111 as on 04-JAN-27 is Rs.5000.00.', next + 1);
    expect(l.box('marks')['Kotak'], hasLength(2));
    expect(gaps(), isEmpty);
  });

  test('statement rows explain it, once', () {
    paid('Copper Cafe', 100, 5000, 0);
    paid('Green Pantry', 300, 4460, 30);
    expect(gaps(), hasLength(1));
    final rows = [['r1', '2027-01-04', 'Kotak', 'Tea', -24000, 'Eating out and delivery'], ['r2', '2027-01-05', 'Kotak', 'Green Pantry', -30000, 'Groceries']];
    expect(gaps(rows, {str(l.entries.last, 'id'): 'r2'}), isEmpty);
  });

  test('a gap can be put aside, and a doubtful payment is not asked for twice', () {
    paid('Copper Cafe', 100, 5000, 0);
    paid('Green Pantry', 300, 4460, 5);
    final e = <String, dynamic>{'id': 'x', 'at': t0 + 2 * hour, 'paise': 24000, 'out': true, 'account': '', 'status': 'ok', 'payee': 'Tea', 'spending': true, 'src': []};
    (l.d['entries'] as List).add(e);
    expect(gaps(), isEmpty);
    (l.d['entries'] as List).remove(e);
    l.box('gapsOff')[gaps().single.key] = 1;
    expect(gaps(), isEmpty);
  });

  test('accounts that are joined keep their balances', () {
    markBalance(l.box('marks'), 'A', 100000, 1);
    markBalance(l.box('marks'), 'B', 90000, 2);
    l.joinAccount('A', 'B', 5);
    expect(l.box('marks'), {'B': [[1, 100000, ''], [2, 90000, '']]});
  });
}
