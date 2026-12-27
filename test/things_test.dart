import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/book.dart';
import 'package:sorted/core/fund_values.dart';
import 'package:sorted/core/intake.dart';
import 'package:sorted/core/invest.dart' show ppf, ssy;
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/own_things.dart';
import 'package:sorted/core/parser.dart';
import 'package:sorted/core/savings.dart';
import 'package:sorted/core/statement.dart';

const today = '2026-12-24';
final now = DateTime.parse('${today}T12:00:00').millisecondsSinceEpoch;
const none = (metals: null, coins: null);

Book book(Map<String, dynamic> prefs, {List<Json> holdings = const [], List<Json> rows = const [], Json? funds, List<Json> loans = const []}) => Book({
  'now': now, 'full': true, 'funds': funds ?? <String, dynamic>{},
  'prefs': <String, dynamic>{for (final x in prefs.entries) x.key: <String, dynamic>{'value': x.value}},
}, {'more': <String, dynamic>{'holdings': holdings, 'loans': loans}, 'rows': rows});

Alert parsedPayment(String payee, int paise) => Alert()
  ..kind = Kind.payment
  ..paise = paise
  ..payee = payee
  ..account = 'SBI'
  ..text = '$payee $paise';

void main() {
  test('savings grow by their rate, and stop when they mature', () {
    double worth(Json x, [String at = today]) => worthOf({'value': 100000, 'as_of': '2025-12-24', ...x}, at, none).value;
    expect(worth({'kind': 'ppf', 'rate': 7.1}), closeTo(107100, 1));
    expect(worth({'kind': 'vehicle', 'rate': -12}), closeTo(88000, 1));
    expect(worth({'kind': 'home'}), 100000);
    expect(worth({'kind': 'fd', 'rate': 7.1, 'until': '2025-12-24'}), 100000);
    // Twelve deposits, the last one today.
    expect(worth({'kind': 'rd', 'value': 1000, 'monthly': 1000}), 13000);
    expect(worth({'kind': 'nps', 'value': 1000, 'monthly': 1000, 'as_of': '2026-10-31'}, '2026-11-30'), 2000);
    expect(worth({'kind': 'ppf', 'as_of': '2027-01-10'}), 100000);
  });

  test('gold, silver and coins follow the newest price', () {
    const prices = (metals: {'gold': [12000.0, '2026-12-23'], 'silver': [150, '2026-12-23']}, coins: {'BTC': [8000000, '2026-12-24']});
    expect(worthOf({'kind': 'gold', 'amount': 10, 'purity': .916, 'value': 0, 'as_of': today}, today, prices), (value: 109920.0, day: '2026-12-23', priced: true));
    expect(worthOf({'kind': 'silver', 'amount': 100, 'purity': 1, 'value': 0, 'as_of': '2026-12-01'}, today, prices).value, 15000);
    expect(worthOf({'kind': 'coin', 'coin': 'BTC', 'amount': .05, 'value': 5, 'as_of': '2026-12-01'}, today, prices).value, 400000);
    // What you typed after the price was fetched, or without a price, stays.
    expect(worthOf({'kind': 'gold', 'amount': 10, 'value': 99000, 'as_of': today}, today, prices).value, 99000);
    expect(worthOf({'kind': 'coin', 'coin': 'XYZ', 'amount': 5, 'value': 700, 'as_of': today}, today, prices).value, 700);
  });

  test('the price of metals comes from the ETFs in the list of AMFI', () {
    const list = 'Scheme Code;ISIN Div Payout/ ISIN Growth;ISIN Div Reinvestment;Scheme Name;Plan;Option;Net Asset Value;Date\n'
        '1;INF1;-;River Gold ETF;;;102.5;24-Dec-2026\n2;INF2;-;Hill Gold ETF;;;12.4;24-Dec-2026\n3;INF3;-;Lake Gold Exchange Traded Fund;;;110;24-Dec-2026\n4;INF4;-;Odd Gold ETF;;;19.6;24-Dec-2026\n5;INF5;-;River Gold ETF Fund of Fund;;;29;24-Dec-2026\n6;INF6;-;Old Gold ETF;;;128;20-Dec-2026\n'
        '7;INF7;-;River Silver ETF;;;149.5;24-Dec-2026\n8;INF8;-;Hill Silver ETF;;;14.2;24-Dec-2026\n9;INF9;-;Lake Silver ETF;;;5.7;24-Dec-2026\n10;INF10;-;Gold and Silver ETF;;;99;24-Dec-2026\n11;INF11;-;Goldstone Equity Fund;;;14;24-Dec-2026';
    expect(metalPrices(list), {'gold': [12400.0, '2026-12-24'], 'silver': [149.5, '2026-12-24']});
    expect(metalPrices('nothing'), isEmpty);
  });

  test('coins', () {
    for (final (s, c) in [('Bitcoin', 'BTC'), ('btc', 'BTC'), ('Bitcoin (BTC)', 'BTC'), ('ETH/INR', 'ETH'), ('Matic', 'POL'), ('Example Coin (EXC)', 'EXC'), ('My old wallet', '')]) {
      expect(coinOf(s), c, reason: s);
    }
    final list = [{'market': 'BTCINR', 'last_price': '8000000.5'}, {'market': 'USDTINR', 'last_price': '95'}, {'market': 'SOLUSDT', 'last_price': 200}, {'market': 'ETHBTC', 'last_price': '0.03'}, {'market': 'BADINR'}];
    expect(coinPrices(list, {'BTC', 'SOL', 'ETH', 'BAD'}, today), {'BTC': [8000000.5, today], 'SOL': [19000.0, today]});
    expect(coinPrices({'error': 1}, {'BTC'}, today), isEmpty);
    expect(atCoinPrice({'asset': 'crypto', 'name': 'Bitcoin', 'units': .5, 'value': 1, 'as_of': '2026-12-01'}, {'BTC': [100, today]})['value'], 50);
    expect(coinsIn([{'asset': 'crypto', 'name': 'Ether', 'units': 1}], [{'coin': 'BTC'}, {'name': 'Gold'}]), {'ETH', 'BTC'});
  });

  test('about what EPS will pay', () {
    expect(pensionOf({'since': '2020-01-01', 'wage': 30000}, today), null);
    // All years before the ceiling went up, then two more at the new one.
    final p = pensionOf({'since': '2010-09-17', 'wage': 40000}, '2028-09-17')!;
    expect(p, closeTo((15000 * 16 + 25000 * 2) / 70, 5));
    expect(pensionOf({'since': '2006-09-17', 'wage': 10000}, '2026-09-17'), closeTo(10000 * 22 / 70, 2));
  });

  group('EPFO by SMS', () {
    test('senders', () {
      for (final s in ['JD-EPFOHO-G', 'VM-EPFOHO', 'EPFOHO', 'AX-EPFO-S']) {
        expect(pfSender(s), true, reason: s);
      }
      for (final s in ['+919876543210', 'EPFO-HELP', 'VM-HDFCBK-S', 'AD-EPFOFF1-P']) {
        expect(pfSender(s), false, reason: s);
      }
    });

    test('the newest balance is kept, and nothing else', () {
      final l = Ledger();
      const body = 'Dear XXXXXXXX1234, your passbook balance against KN*************5678 is Rs. 1,23,456/-. Contribution of Rs. 3,600/- for due month Nov-26 has been received.';
      expect(takeIn(l, 'sms', false, 'SMS', 'JD-EPFOHO-G', body, now), Took.other);
      expect(takeIn(l, 'sms', false, 'SMS', 'JD-EPFOHO-G', body.replaceFirst('1,23', '1,19'), now - dayMs), Took.nothing);
      expect(takeIn(l, 'sms', false, 'SMS', 'JD-EPFOHO-G', 'Your OTP is 123456 for PF balance Rs. 500', now + 1), Took.nothing);
      expect(l.entries, isEmpty);
      final b = Book({...l.d, 'now': now}, null);
      expect([for (final x in b.myThings) (x.name, x.paise, x.from)], [('EPF', 12345600, 'EPFO')]);
      expect(b.worth.net, 12345600);
    });

    test('it counts once with a passbook or a figure of your own', () {
      final told = {'epf:5678': {'paise': 12345600, 'at': now}};
      Json passbook(String day) => {'group': 'EPF, PPF and NPS (EPF)', 'name': 'EPF, Acme', 'type': 'Provident fund', 'invested': 100000, 'value': 100000, 'cost_known': false, 'asset': 'retirement', 'as_of': day, 'source': 'EPF'};
      expect(book(told, holdings: [passbook('2026-03-31')]).worth.net, 12345600);
      expect(book(told, holdings: [passbook(today)]).worth.net, 10000000);
      final mine = {'own:1': {'kind': 'epf', 'name': 'EPF', 'value': 90000, 'as_of': '2026-10-01'}};
      expect(book({...told, ...mine}).worth.net, 12345600);
      // Two employers: it is not clear whose balance that is.
      expect(book({...told, 'epf:9999': {'paise': 100, 'at': now}, ...mine}).worth.net, 9000000);
      expect(book(mine, holdings: [passbook(today)]).doubled, ['EPF']);
    });
  });

  test('older items without a kind keep their value and find their place', () {
    final b = book({'assets': [{'id': 'a', 'name': 'PPF', 'value': 150000, 'as_of': '2020-01-01'}, {'id': 'b', 'name': 'Scooter', 'value': 55000, 'as_of': today}, {'id': 'c', 'name': 'Security deposit', 'value': 500, 'as_of': today}]});
    expect([for (final x in b.worth.own) (x.kind.id, x.paise)], [('ppf', 15000000), ('vehicle', 5500000), ('other', 50000)]);
    expect((b.worth.saved, b.worth.things), (15000000, 20550000));
  });

  test('payments into a scheme are added to it, and offer what is not listed yet', () {
    final led = Ledger();
    for (final (day, payee, paise) in [('2026-11-05', 'PPF deposit', 500000), ('2026-12-05', 'PPF deposit', 700000), ('2026-12-06', 'CoinDCX', 200000), ('2026-12-07', 'Corner Cafe', 9000)]) {
      led.add('sms', parsedPayment(payee, paise), DateTime.parse('${day}T10:00:00').millisecondsSinceEpoch);
    }
    Book b(Map<String, dynamic> prefs) => Book({...led.d, 'now': now, 'prefs': <String, dynamic>{for (final x in prefs.entries) x.key: <String, dynamic>{'value': x.value}}}, null);
    expect([for (final x in b({}).notListed) (x.kind.id, x.paise, x.count)], unorderedEquals([('ppf', 1200000, 2), ('coin', 200000, 1)]));
    expect(b({'notMine': ['ppf', 'coin']}).notListed, isEmpty);
    final own = b({'own:1': {'kind': 'ppf', 'name': 'PPF', 'value': 100000, 'as_of': '2026-11-10'}}).myThings.single;
    expect((own.paise, own.added), (10700000, 1));
    expect([for (final x in book({'loans': [{'id': '1', 'name': 'Car loan', 'original_amount': 5, 'balance': 5, 'balance_as_of': today, 'emi': 1, 'emi_day': 5, 'yearly_rate': .1}]}).notListed) x.kind.id], ['vehicle']);
  });

  test('statements of PPF and Sukanya accounts are what you own', () {
    Statement s(String head, {int? closing = 25000000}) => Statement([], head, card: false, closing: closing, last4: '1234', to: '2026-11-30', checked: true);
    final r = asSavings(s('State Bank of India\nPublic Provident Fund Account'), today)!;
    expect((r.source, r.day, r.holdings.single.name, r.value, r.checked), (ppf, '2026-11-30', 'PPF 1234', 250000.0, true));
    expect(asSavings(s('Account type: SSY'), today)!.source, ssy);
    expect(asSavings(s('Savings account 1234\nOpen a PPF today'), today), null);
    expect(asSavings(s('PPF', closing: null), today), null);
  });

  test('gold among funds', () {
    for (final (n, yes) in [('Nippon India ETF Gold BeES', true), ('SILVERBEES', true), ('Sovereign Gold Bond 2.50% 2031', true), ('Hill Gold Fund', true), ('Goldman Foods', false), ('Golden Tobacco', false), ('Silverline Technologies', false)]) {
      expect(isMetal({'name': n}), yes, reason: n);
    }
  });
}
