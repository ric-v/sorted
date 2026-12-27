import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/banks.dart';
import 'package:sorted/core/bills.dart';
import 'package:sorted/core/categories.dart';
import 'package:sorted/core/finance_file.dart';
import 'package:sorted/core/intake.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/parser.dart';
import 'package:sorted/core/rows.dart';
import 'package:sorted/core/similar.dart';

// The rules on made-up data: reading alerts, matching, bills, and saving to the shared file. Run with TZ=Asia/Kolkata.

final base = File('test/sample.json').readAsStringSync();
const eating = 'Eating out and delivery';
int at(String s) => DateTime.parse(s).millisecondsSinceEpoch;
final ten = at('2026-12-26 10:00');

Json obj(String s) => jsonDecode(s) as Json;
Json history(String s) => historyOf(obj(s));
List<Json> all(Json f, String k) => (f[k] as List).cast<Json>();
Json? named(List<Json> l, String name) => l.where((x) => x['name'] == name).firstOrNull;
Map<String, Json> rows(String s) => {for (final t in all(obj(s), 'transactions')) t['id'] as String: t};
Took take(Ledger l, String from, String body, int when, [Json? through]) => takeIn(l, 'sms', false, 'SMS', from, body, when, through);
Alert sms(String from, String body) => parse(false, 'Messages', from, body);

/// A change to a statement row, as the pages send it.
Json change(List s, String category, String payee, [String note = '', Json more = const {}]) =>
    {'payee': payee, 'was': s[3], 'from': s[5], 'category': category, 'note': note, 'paise': (s[4] as int).abs(), 'out': (s[4] as int) < 0, 'u': s.length > 6 ? whole(s[6] as Json, 'u') : 0, ...more};

void main() {
  group('reads', () {
    void reads(bool bank, String label, String title, String body, {bool out = true, double amount = 0, String payee = '', String account = '', String category = '', bool drop = false}) => test(body.split('\n').first, () {
      final r = parse(bank, label, title, body);
      if (drop) {
        expect((r.kind, r.text), (Kind.drop, ''));
      } else {
        expect((r.kind, r.out, r.paise / 100, r.payee, r.account, r.category), (Kind.payment, out, amount, payee, account, category));
      }
    });
    const m = 'Messages', kotak = 'AX-KOTAKB-S', hdfc = 'VM-HDFCBK-S', own = 'Kotak811', pay = 'Google Pay';
    reads(false, m, kotak, 'Sent Rs.250.00 from Kotak Bank AC X1111 to swiggy@ybl on 26-12-26.UPI Ref 636112345678. Not you, https://kotak.com/KBANKT/Fraud', amount: 250, payee: 'swiggy@ybl', account: 'Kotak', category: eating);
    reads(false, m, kotak, 'Received Rs.500.00 in your Kotak Bank AC X1111 from meera@okaxis on 26-12-26.UPI Ref:636112345679.', out: false, amount: 500, payee: 'meera@okaxis', account: 'Kotak', category: 'Money in');
    reads(false, m, hdfc, 'Sent Rs.30.00\nFrom HDFC Bank A/C *1234\nTo RIVER TEA STALL\nOn 26/12/26\nRef 636112345680\nNot You?\nCall 18002586161/SMS BLOCK UPI to 7308080808', amount: 30, payee: 'RIVER TEA STALL', account: 'HDFC Bank', category: eating);
    reads(false, m, hdfc, 'Spent Rs.499 On HDFC Bank Card 1234 At SWIGGY INSTAMART On 2026-12-26:13:22:11.Not You? To Block+Reissue Call 18002586161', amount: 499, payee: 'SWIGGY INSTAMART', account: 'HDFC card', category: 'Groceries');
    reads(false, m, 'JD-ICICIT-S', 'INR 1,499.00 spent using ICICI Bank Card XX1234 on 26-Dec-26 on AMAZON PAY IN. Avl Limit: INR 1,23,456.00. If not you, call 1800 2662/SMS BLOCK 1234 to 9215676766.', amount: 1499, payee: 'AMAZON PAY IN', account: 'ICICI card', category: 'Shopping');
    reads(false, m, 'JX-IDFCFB-S', 'Transaction Successful! INR 245.00 spent on your IDFC FIRST Bank Credit Card ending XX1234 at ZOMATO on 26 DEC 2026 at 01:12 PM Avbl Limit: INR 98,000.00', amount: 245, payee: 'ZOMATO', account: 'IDFC card', category: eating);
    reads(false, m, 'AD-YESBNK-S', 'INR 500.00 spent on YES BANK Card X1234 @UPI_SHELL INDIA 26-12-2026 01:12:00 pm. Avl Lmt INR 40,000.00', amount: 500, payee: 'UPI_SHELL INDIA', account: 'Yes Bank card', category: 'Fuel and car');
    reads(false, m, 'AD-YESBNK-S', 'Your A/C XX2222 with YES BANK is debited for INR 9,500.00 on 03-12-2026 towards ABCB LOAN. Avl bal INR 1,20,000.00', amount: 9500, payee: 'ABCB LOAN', account: 'Yes Bank');
    reads(false, m, kotak, '123456 is your OTP for Rs.2,000 txn at AMAZON on Kotak Bank card 1234. Do not share', drop: true);
    reads(true, own, own, 'Use login code 445566 to sign in', drop: true);
    reads(true, own, 'Payment successful', '₹120 paid to Rapido from Kotak Bank a/c XX1111', amount: 120, payee: 'Rapido', account: 'Kotak', category: 'Travel and entertainment');
    reads(true, own, 'Money received', '₹900 credited to your account XX1111 from MEERA K', out: false, amount: 900, payee: 'MEERA K', account: 'Kotak', category: 'Money in');
    reads(true, own, 'Grab it', 'Get flat ₹200 off on your first card payment', drop: true);
    reads(true, own, 'Payment failed', 'Your payment of ₹120 to Rapido failed', drop: true);
    reads(true, 'HDFC Bank', 'Bill due', 'Your HDFC Bank Credit Card bill of Rs 43,000 is due on 04-01-2027', drop: true);
    reads(true, pay, pay, 'You paid ₹80.00 to Varun Tester', amount: 80, payee: 'Varun Tester');
    reads(true, pay, pay, 'MEERA paid you ₹80.00', out: false, amount: 80, payee: 'MEERA', category: 'Money in');
    reads(true, 'Scapia', 'Transaction alert', '₹1,234 spent at INDIGO on your Scapia Federal credit card ending 1234', amount: 1234, payee: 'INDIGO', account: 'Scapia card', category: 'Travel and entertainment');
    reads(false, m, 'Mum', 'I paid Rs 500 to the plumber today', drop: true);
    reads(false, 'WhatsApp', 'Group', 'Kotak is giving Rs 500 cashback', drop: true);
    reads(false, m, kotak, 'Rs.250.00 refund credited to your Kotak Bank AC X1111 from MYNTRA on 26-12-26', out: false, amount: 250, payee: 'MYNTRA', account: 'Kotak', category: 'Money in');
    reads(false, m, hdfc, 'Payment of Rs.12,000.00 has been received towards your HDFC Bank Credit Card ending 1234 on 26-12-26', out: false, amount: 12000, account: 'HDFC card', category: 'Card bill');
    reads(false, 'Gmail', 'InstaAlerts HDFC Bank', 'You have done a UPI txn. Rs.65.00 has been debited from account 1234 to VPA q123@ybl CHAI POINT on 26-12-26. Your UPI transaction reference number is 636112345699.', amount: 65, payee: 'q123@ybl CHAI POINT', account: 'HDFC Bank');
    reads(false, m, 'JD-ICICIT-S', 'ICICI Bank Acct XX123 debited for Rs 240.00 on 26-Dec-26; BLUE TOKAI COFFEE credited. UPI:636112345611.', amount: 240, payee: 'BLUE TOKAI COFFEE', account: 'ICICI Bank', category: eating);

    // Wordings that people posted from real messages, with made-up figures.
    reads(false, m, 'VK-SBIUPI-S', 'Dear UPI user A/C X1234 debited by 450.0 on date 17Dec26 trf to SWIGGY Refno 418212345678. If not u? call 1800111109. -SBI', amount: 450, payee: 'SWIGGY', account: 'SBI', category: eating);
    reads(false, m, 'VK-SBIUPI-S', 'Dear SBI User, your A/c X1234-credited by Rs.450 on 17Dec26 transfer from RAVI KUMAR Ref No 418212345678 -SBI', out: false, amount: 450, payee: 'RAVI KUMAR', account: 'SBI', category: 'Money in');
    reads(false, m, 'CP-SBICRD-S', 'Transaction of Rs.799.00 made on your SBI Credit Card ending 3456 at NETFLIX COM on 20/10/26.', amount: 799, payee: 'NETFLIX COM', account: 'SBI card', category: 'Internet, rentals, subscriptions');
    reads(false, m, 'AX-AXISBK-S', 'INR 60.00 debited\nA/c no. XX5555\n22-10-26, 09:14:22\nUPI/P2M/629555556666/CHAAYOS\nNot you? SMS BLOCKUPI Cust ID to 919900000000\nAxis Bank', amount: 60, payee: 'CHAAYOS', account: 'Axis Bank', category: eating);
    reads(false, m, 'VM-BOBTXN-S', 'Rs.78.00 Dr. from A/C XXXXXX1055 and Cr. to chaipoint@ptys. Ref:631512345678. AvlBal:Rs1,234.50(2026:11:11 10:28:46). Not you? Call 18005700-BOB', amount: 78, payee: 'chaipoint@ptys', account: 'Bank of Baroda', category: '');
    reads(false, m, 'JD-PNBSMS-S', 'A/c X0298 debited INR 141.50 Dt 28-05-26 00:51:33 to MEERA TESTER thru UPI:612345678901.Bal INR 263.50 Not u?-PNB', amount: 141.5, payee: 'MEERA TESTER', account: 'PNB');
    reads(false, m, 'JD-PNBSMS-S', 'A/c X0298 credited for INR 593.00 on 30-05-26 19:01:10 by MEERA TESTER thru UPI.AvlBal INR 856.50-PNB', out: false, amount: 593, payee: 'MEERA TESTER', account: 'PNB', category: 'Money in');

    test('every known bank is opened, named and told apart', () {
      for (final b in banks) {
        expect(bankOfSender('AX-${b.name}-S'), anyOf(isNull, isA<Bank>()));
        expect(b.card.toLowerCase(), contains('card'));
        final first = banks.firstWhere((x) => x.said.hasMatch(b.name.replaceAll('card', '')), orElse: () => b);
        expect(first.name, b.name);
      }
      const from = {'SBIINB': 'SBI', 'ATMSBI': 'SBI', 'CBSSBI': 'SBI', 'AXISBK': 'Axis Bank', 'CANBNK': 'Canara Bank', 'PNBSMS': 'PNB', 'BOBTXN': 'Bank of Baroda', 'UNIONB': 'Union Bank', 'INDUSB': 'IndusInd Bank', 'RBLBNK': 'RBL Bank', 'AUBANK': 'AU Bank', 'INDBNK': 'Indian Bank', 'BOIIND': 'Bank of India', 'CENTBK': 'Central Bank', 'IOBBNK': 'Indian Overseas Bank', 'UCOBNK': 'UCO Bank', 'MAHABK': 'Bank of Maharashtra', 'IDBIBK': 'IDBI Bank', 'SIBSMS': 'South Indian Bank', 'KBLBNK': 'Karnataka Bank', 'KVBANK': 'Karur Vysya Bank', 'BDNSMS': 'Bandhan Bank', 'AMEXIN': 'Amex card', 'SCBANK': 'Standard Chartered', 'HSBCIN': 'HSBC', 'DBSBNK': 'DBS Bank', 'HDFCBK': 'HDFC Bank', 'KOTAKB': 'Kotak'};
      from.forEach((s, name) {
        expect((bankSender('VM-$s-S'), bankOfSender('VM-$s-S')?.name), (true, name), reason: s);
        expect(sms('VM-$s-S', 'Your A/c X1234 is debited for Rs.250.00 on 26-12-26 to CORNER CAFE. Avl Bal Rs.1,000.00').account, name, reason: s);
      });
      expect([for (final s in ['VKSBIUPI', 'SBIUPI', 'VMHDFCBK', 'BANDHNBK', '98765432', 'VMAIRTEL', 'VKSBILIF']) bankOfSender(s)?.name], ['SBI', 'SBI', 'HDFC Bank', 'Bandhan Bank', null, null, null]);
      for (final s in ['VM-SBILIF-S', 'VM-AIRTEL-S', 'VM-SWIGGY-S', 'VM-INDIGO-S', 'VM-UNIQLO-S', 'VM-AXISMF-P']) {
        expect(bankSender(s), false, reason: s);
      }
    });
    test('a second bank, and a card next to an account, get their own names', () {
      const pay = 'Rs.250.00 debited from your ', spent = 'Rs 250 spent on your ';
      String of(String from, String body, List<String> known) => parse(false, m, from, body, known).account;
      expect(of('VM-HDFCBK-S', '${pay}HDFC Bank A/c X1 to CAFE', ['SBI', 'Cash']), 'HDFC Bank');
      expect(of('VK-SBICRD-S', '${spent}SBI Credit Card ending 1 at CAFE', ['SBI']), 'SBI card');
      expect(of('VK-SBIUPI-S', 'A/C X1 debited by 250.0 on 17Dec26 trf to CAFE Refno 1', ['SBI card']), 'SBI');
      expect(of('VK-SBIUPI-S', 'A/C X1 debited by 250.0 on 17Dec26 trf to ravi@okaxis Refno 1', ['Axis Bank']), 'SBI');
      expect(parse(true, 'Google Pay', '', 'RAVI paid you ₹80 from HDFC Bank', ['SBI']).account, '');
    });

    test('long numbers and links are taken out of the text', () {
      final t = sms(kotak, 'Sent Rs.1234567.00 from Kotak Bank AC X1111 to a@ybl. UPI Ref 636112345678. https://x.y/z').text;
      expect(t, allOf(contains('xx5678'), contains('1234567.00'), isNot(contains('6361')), isNot(contains('https'))));
    });
    const known = ['Kotak', 'HDFC Bank', 'HDFC card', 'ICICI Travel card', 'Scapia card', 'Cash'];
    const says = {'from Kotak Bank Card X1': 'Kotak', 'on your HDFC Bank Card 1': 'HDFC card', 'From HDFC Bank A/C 1': 'HDFC Bank', 'your ICICI Bank Acct 1': 'ICICI Travel card', 'on your Federal Bank card': 'Scapia card', 'from IDFC FIRST Bank': 'IDFC Bank', 'at a shop': ''};
    says.forEach((text, name) => test('account names of the file: $text', () => expect(parse(true, '', '', 'Rs 10 paid $text to X Y', known).account, name)));
    test('family with and without a name', () {
      expect(['Sent to family', 'Sent to Sam and family', 'From family'].every(isFamily), true);
      expect(isFamily('Family doctor'), false);
    });
    for (final s in ['AX-KOTAKB-S', 'VM-HDFCBK', 'JD-ICICIT-T', 'JX-IDFCFB-S', 'AD-YESBNK-S', 'VK-SCAPIA-S']) {
      test('opened: $s', () => expect(bankSender(s), true));
    }
    for (final s in ['+919876543210', '9876543210', 'AX-KOTAKB-P', 'VM-SWIGGY-S', 'Mum', 'KOTAK 9876543210', '']) {
      test('not opened: $s', () => expect(bankSender(s), false));
    }
  });

  test('the same payment from two apps is one, and tagging teaches', () {
    final l = Ledger(), w = 1798270000000;
    final text = sms('AX-KOTAKB-S', 'Sent Rs.80.00 from Kotak Bank AC X1111 to varun@ybl on 26-12-26.UPI Ref 636112345678.'), g = parse(true, 'Google Pay', 'Google Pay', 'You paid ₹80.00 to Varun Tester');
    List<Json> es() => l.entries.toList();
    expect(l.add('gpay', g, w), true);
    expect(l.add('gpay', g, w), false, reason: 'shown again');
    expect((l.add('sms', text, w + 60000), es().length), (true, 1));
    expect((es()[0]['account'], es()[0]['ref']), ('Kotak', '636112345678'));
    expect((l.add('sms', text, w + 60000), es().length), (false, 1));
    expect((l.add('gpay', g, w + 5 * 60000), es().length), (true, 2), reason: 'a second real payment');
    expect(Ledger(jsonEncode(l.d)).add('gpay', g, w), false, reason: 'after a restart');
    expect((l.add('mail', sms('VM-HDFCBK', 'Sent Rs.80.00\nFrom HDFC Bank A/C *1234\nTo X Y\nOn 26/12/26\nRef 636112349999'), w + 61000), es().length), (true, 3), reason: 'another account');
    expect(Ledger.missing(es()[0]), 'category');
    l.edit(es()[0]['id'] as String, {'category': 'Groceries'}, true, w);
    expect(es()[1]['category'], 'Groceries');
    l.addManual({'amount': 19.99, 'payee': 'tea'}, w);
    expect(es()[3]['paise'], 1999);

    final other = Ledger()..add('sms', sms('AX-KOTAKB-S', 'Sent Rs.80.00 from Kotak Bank AC X1111 to Lakeview Apartments on 26-12-26.UPI Ref 636112345678.'), w);
    other.history(history(base), w);
    expect(other.entries.first['category'], isNotEmpty, reason: 'learned from statements');
  });

  test('a ledger made by the Java versions recognises its alerts', () {
    // The marks are the ones String.hashCode gives.
    final l = Ledger(), g = parse(true, 'Google Pay', 'Google Pay', 'You paid ₹80.00 to Varun Tester');
    l.add('gpay', g, ten);
    var h = 0;
    for (final c in '${g.text}|${g.paise}'.codeUnits) {
      h = (h * 31 + c).toUnsigned(32);
    }
    expect(((l.entries.first['src'] as List).first as Json)['h'], h.toRadixString(16));
  });

  group('the shared file', () {
    final f = obj(base), hi = historyOf(f), hr = hi['rows'] as List, count = (f['transactions'] as List).length;
    // After the file's last change.
    final now = [1798290000000, stamp(f['updated_at'] as String) + 60000].reduce((a, b) => a > b ? a : b);
    late Ledger l;
    late String out;
    late List kotak, last;
    List<Json> es(Ledger l) => l.entries.toList();
    setUp(() {
      l = Ledger();
      kotak = hr.lastWhere((r) => r[2] == 'Kotak' && (r[4] as int) < -10000 && r[5] == 'Shopping') as List;
      last = hr.last as List;
      l.add('sms', sms('AX-KOTAKB-S', 'Sent Rs.${-(kotak[4] as int) / 100} from Kotak Bank AC X1111 to someone@ybl on 1-1-26.'), at('${kotak[1]} 09:15'));
      l.add('sms', sms('AX-KOTAKB-S', 'Sent Rs.7654321.00 from Kotak Bank AC X1111 to 9876543210@ybl on 26-12-26.UPI Ref 636112345678.'), now);
      l.add('gpay', parse(true, 'Google Pay', 'Google Pay', 'MEERA paid you ₹80.00'), now - 600000);
      l.add('sms', sms('VM-HDFCBK-S', 'Payment of Rs.12,000.00 has been received towards your HDFC Bank Credit Card ending 1234 on 26-12-26'), now);
      l.addManual({'amount': 31.5, 'payee': 'tea', 'category': eating, 'account': 'Cash'}, now);
      l.add('gpay', parse(true, 'Google Pay', 'Google Pay', 'You paid ₹81.00 to Varun Tester'), now);
      l.edit(es(l)[5]['id'] as String, {'status': 'ignored'}, false, now);
      l.edit(es(l)[0]['id'] as String, {'category': 'Health', 'status': 'ok', 'spending': true}, false, now);
      l.edit('h:${last[0]}', change(last, 'Wedding', 'New name', 'n1'), true, now);
      out = mergeFile(base, null, l, now)!;
    });

    test('shows all rows, and saves nothing when nothing changed', () {
      expect(hr.length, count);
      expect(mergeFile(base, null, Ledger(), now), isNull);
    });
    test('gets captured payments and edits', () {
      final m = rows(out), k = m[kotak[0]]!, d = m['phone-${es(l)[0]['id']}']!, s = m[last[0]]!;
      expect(m.length, count + 5);
      expect((d['duplicate_of'], d['source'], k['category'], k['original_category']), (kotak[0], 'phone', 'Health', 'Shopping'));
      expect((s['category'], s['original_category'], s['payee'], s['note']), ('Wedding', last[5], 'New name', 'n1'));
      expect(out, allOf(isNot(contains('9876543210')), isNot(contains('7654321.00 from'))));
      final o = obj(out);
      for (final k in f.keys.where((k) => !['transactions', 'checks', 'updated_at'].contains(k))) {
        expect(jsonEncode(o[k]), jsonEncode(f[k]), reason: k);
      }
      expect(mergeFile(out, null, l, now + 5000), isNull, reason: 'a second save');
    });

    for (final loaded in [false, true]) {
      test('changes made by others, ${loaded ? 'in a file you load' : 'in the shared file'}', () {
        final un = 'phone-${es(l)[1]['id']}', g = obj(out);
        for (final t in all(g, 'transactions')) {
          if (t['id'] == un) {
            t
              ..addAll({'category': 'Rent', 'updated_at': iso(now + 60000)})
              ..remove('status')
              ..remove('missing');
          }
          if (t['id'] == last[0]) t.addAll({'category': 'Groceries', 'updated_at': iso(now + 60000)});
        }
        (g['transactions'] as List).add({'id': 'new1', 'date': '2026-12-26', 'account': 'Cash', 'payee': 'tea stall', 'amount': -31.5, 'category': loose, 'source': 'statement'});
        g.addAll({'goals': ['changed goal'], 'future_section': {'x': 1}, 'updated_at': iso(now + 60000)});
        // Meanwhile this device edits another payment.
        l.edit(es(l)[2]['id'] as String, {'note': 'birthday'}, false, now + 90000);
        final r = loaded ? mergeFile(mergeFile(out, null, l, now + 100000)!, jsonEncode(g), l, now + 120000)! : mergeFile(jsonEncode(g), null, l, now + 120000)!;
        final m = rows(r), n = obj(r), e1 = es(l)[1];
        expect((m[un]!['category'], m[un]!.containsKey('status'), m[last[0]]!['category']), ('Rent', false, 'Groceries'));
        expect(((n['goals'] as List).first, n.containsKey('future_section')), ('changed goal', true));
        expect((e1['category'], str(e1, 'payee').contains('9876543210')), ('Rent', true), reason: 'they reach this device');
        expect(m['phone-${es(l)[2]['id']}']!['note'], 'birthday');
        expect((m['phone-${es(l)[4]['id']}']!['duplicate_of'], m['new1']!['category']), ('new1', eating), reason: 'a new statement row replaces the typed one');
        expect(mergeFile(r, null, l, now + 130000), isNull);
        if (!loaded) return;
        expect(rows(mergeFile(base, null, l, now + 200000)!).length, count + 5, reason: 'wiped rows come back');
        expect(mergeFile(r, out, l, now + 210000), isNull, reason: 'an old file undoes nothing');
        final z = (history(r)['rows'] as List).firstWhere((x) => x[0] == last[0]) as List;
        // This device's clock runs behind.
        l.edit('h:${last[0]}', change(z, 'Health', z[3] as String), false, now);
        expect(rows(mergeFile(r, null, l, now + 220000)!)[last[0]]!['category'], 'Health');
        final u = obj(r);
        for (final t in all(u, 'transactions').where((t) => t['duplicate_of'] == 'new1')) {
          t
            ..remove('duplicate_of')
            ..['updated_at'] = iso(now + 300000);
        }
        expect(mergeFile(jsonEncode(u), null, l, now + 310000), isNot(contains('"duplicate_of":"new1"')), reason: 'a removed duplicate mark stays removed');
      });
    }

    test('budget limits', () {
      final b = Ledger(), lines = all(f, 'budget'), line = lines[4]['category'];
      b.limit({'category': line, 'limit': 12345.5, 'now': 1}, now);
      b.limit({'category': 'Wedding', 'limit': 500, 'now': 10}, now);
      final s = mergeFile(base, null, b, now)!, bb = all(obj(s), 'budget');
      expect((bb[4]['limit'], bb[4]['note'], bb.length, bb.last['category']), (12345.5, lines[4]['note'], lines.length + 1, 'Wedding'));
      expect(mergeFile(s, null, b, now + 9000), isNull);
      final newer = obj(base)..['updated_at'] = iso(now + 50000);
      (newer['plan'] as Json)['starts'] = '2027-02';
      var r = obj(mergeFile(s, jsonEncode(newer), b, now + 60000)!);
      expect((all(r, 'budget')[4]['limit'], (r['plan'] as Json)['starts']), (12345.5, '2027-02'), reason: 'your limit survives a newer plan');
      all(newer, 'budget')[4].addAll({'limit': 11000, 'updated_at': iso(now + 70000)});
      newer['updated_at'] = iso(now + 70000);
      r = obj(mergeFile(s, jsonEncode(newer), b, now + 80000)!);
      expect(all(r, 'budget')[4]['limit'], 11000, reason: 'a newer limit wins');
      expect((historyOf(r)['budget'] as List)[4]['u'], (now + 70000) ~/ 1000 * 1000);
    });
    test('another device, a wrong file, and an older ledger', () {
      final n = Ledger();
      expect((mergeFile(out, null, n, now), n.entries.length), (null, 5));
      expect(() => mergeFile('{"format":"x"}', null, Ledger(), now), throwsFormatException);
      final old = copyOf(l.d)..remove('hruleAt');
      for (final e in all(old, 'entries')) {
        e
          ..remove('ut')
          ..remove('dup');
      }
      for (final e in (old['hedits'] as Json).values) {
        (e as Json).remove('ut');
      }
      expect(rows(mergeFile(base, null, Ledger(jsonEncode(old)), DateTime.now().millisecondsSinceEpoch)!).length, count + 5);
    });

    test('tags, a split and an own category', () {
      final p = Ledger(), split = [{'name': 'Anu', 'amount': 100, 'settled': false}];
      final s = hr.lastWhere((r) => r[5] == eating && (r[1] as String).startsWith('2026-12') && (r[4] as int) < -20000) as List;
      p.edit('h:${s[0]}', change(s, 'Pets', s[3] as String, '', {'tags': 'Beach trip, Food', 'split': split}), false, ten);
      (p.d['cats'] as List).addAll(['Pets', 'Hobby']);
      p.addManual({'amount': 300, 'payee': 'taxi', 'category': 'Pets', 'account': 'Cash', 'tags': 'Beach trip', 'split': split, 'at': ten}, ten);
      final saved = mergeFile(base, null, p, ten)!, r = rows(saved)[s[0]]!;
      expect(((r['tags'] as List).length, (r['split'] as List).first['amount'], r['category']), (2, 100, 'Pets'));
      expect(mergeFile(saved, null, p, ten + 9000), isNull);
      final h2 = history(saved), two = Ledger();
      expect(h2['cats'], contains('Hobby'));
      mergeFile(saved, null, two, ten);
      expect((two.entries.first['tags'], (two.entries.first['split'] as List).length), ('Beach trip', 1));
      List<Object> budget(Json h, Ledger l) => [for (final b in budgetOf(h, l, allPayments(h, l, {}), '2026-12')) (b.name, b.title, b.limit, b.spent)];
      expect(budget(h2, two), budget(hi, p), reason: 'same totals from the file');
      p.edit('h:${s[0]}', change(s, 'Pets', s[3] as String, '', {'tags': '', 'split': <dynamic>[]}), false, ten + 60000);
      final gone = rows(mergeFile(saved, null, p, ten + 70000)!)[s[0]]!;
      expect(gone.containsKey('tags') || gone.containsKey('split'), false);
      take(p, 'AX-KOTAKB-S', 'Rs 500 debited from Kotak Bank AC X1111 at atm. Avl bal Rs.100.50', ten);
      final k = named(all(obj(mergeFile(saved, null, p, ten + 80000)!), 'accounts'), 'Kotak')!;
      expect((k['balance'], k.containsKey('balance_as_of')), (100.5, true));
    });

    test('choices, a monthly update and the salary', () {
      final now = stamp(f['updated_at'] as String) + 60000, l = Ledger();
      l.pref('extraLoan', 15000, now);
      l.pref('pay:2027-01:emi', {'amount': 9500}, now);
      take(l, 'AX-KOTAKB-S', 'Rs 500 debited from Kotak Bank AC X1111 at atm. Avl bal Rs.100.50', now);
      final s1 = mergeFile(base, null, l, now)!, two = Ledger();
      expect(all(obj(s1), 'settings').length, 2);
      mergeFile(s1, null, two, now + 1000);
      expect((two.box('prefs')['extraLoan'] as Json)['value'], 15000);
      l.pref('extraLoan', null, now + 5000);
      final s2 = mergeFile(s1, null, l, now + 5000)!, cleared = all(obj(s2), 'settings').firstWhere((x) => x['id'] == 'extraLoan');
      expect((cleared.containsKey('value'), cleared['value']), (true, null));
      final up = obj(base)
        ..addAll({'updated_at': iso(now + 90000), 'credit_scores': [{'date': '2027-01-20', 'score': 790, 'source': 'CIBIL'}]})
        ..remove('settings');
      final s3 = obj(mergeFile(s2, jsonEncode(up), l, now + 100000)!);
      expect((all(s3, 'credit_scores')[0]['score'], all(s3, 'settings').length, all(s3, 'transactions').length), (790, 2, count + 1));
      expect(named(all(s3, 'accounts'), 'Kotak')!['balance'], 100.5, reason: 'the later balance wins');
      final h = historyOf(s3), more = h['more'] as Json, list = allPayments(h, l, {});
      expect(['trading_months', 'other_assets', 'card_bills'].every(more.containsKey) && !more.containsKey('transactions'), true);
      expect(waitingFor(h, const [], '2026-12'), isNull);
      expect(waitingFor(h, const [], '2027-01'), allOf(contains('8,000'), contains('Sam')));
      expect((weekCovered(h, Ledger(), list, '2026-12-14'), weekCovered(h, Ledger(), list, '2026-08-03')), (false, true), reason: 'late statements are seen');
      final p = Ledger()..history(h, now);
      take(p, 'JX-IDFCFB-S', 'INR 1,20,000.00 credited to your IDFC FIRST Bank Ac X2222 on 31-12-26. Avl Bal INR 1,40,000.00', now);
      take(p, 'JX-IDFCFB-S', 'INR 5,000.00 credited to your IDFC FIRST Bank Ac X2222 on 31-12-26. Avl Bal INR 1,45,000.00', now + 1);
      expect([for (final e in p.entries) e['category'] == 'Salary'], [true, false]);
    });
  });

  group('someone new', () {
    final empty = newFile(File('docs/format.json').readAsStringSync());
    test('an empty file fills up, and gives way to one opened later', () {
      final l = Ledger();
      expect(mergeFile(empty, null, l, ten), isNull);
      l.pref('accounts', ['SBI', 'HDFC card'], ten);
      l.pref('inHand', 80000, ten);
      l.limit({'category': 'Groceries', 'limit': 6000, 'now': 0}, ten);
      take(l, 'VK-SBIUPI-S', 'A/C X1234 debited by 450.0 on date 26Dec26 trf to CORNER CAFE Refno 418212345678', ten);
      final s = mergeFile(empty, null, l, ten + 1000)!, f = obj(s);
      expect((all(f, 'transactions').length, all(f, 'budget').length, all(f, 'settings').length), (1, 1, 2));
      expect([for (final a in all(f, 'accounts')) (a['name'], a['type'])], [('Cash', 'cash'), ('SBI', 'bank'), ('HDFC card', 'credit_card')]);
      expect(mergeFile(s, null, l, ten + 2000), isNull);
      final both = obj(mergeFile(s, base, l, ten + 3000)!);
      expect((all(both, 'loans').length, all(both, 'transactions').length, all(both, 'budget').any((b) => b['category'] == 'Rent, maintenance, sofa rental')), (1, all(obj(base), 'transactions').length + 1, true));
      expect([for (final a in all(both, 'accounts')) a['name']], containsAll(['Kotak', 'SBI']));
    });
    test('the salary is found before and after the take-home pay is known', () {
      const pay = 'Your A/c X1234 is credited with INR 80,000.00 on 30-11-26 by ACME. Avl Bal INR 90,000.00', other = 'Your A/c X1234 is credited with INR 5,000.00 on 30-11-26 by RAVI. Avl Bal INR 95,000.00';
      final after = Ledger();
      take(after, 'VM-PNBSMS-S', pay, ten - 26 * dayMs);
      take(after, 'VM-PNBSMS-S', other, ten - 25 * dayMs);
      expect([for (final e in after.entries) e['category']], ['Money in', 'Money in']);
      after.pref('inHand', 80000, ten);
      expect([for (final e in after.entries) e['category']], ['Salary', 'Money in']);
      final before = Ledger()..pref('inHand', 80000, ten - 30 * dayMs);
      take(before, 'VM-PNBSMS-S', pay, ten - 26 * dayMs);
      take(before, 'VM-PNBSMS-S', other, ten - 25 * dayMs);
      expect([for (final e in before.entries) e['category']], ['Salary', 'Money in']);
      expect(before.box('salary')['account'], 'PNB');
    });
  });

  group('bills', () {
    void bill(String from, String body, [String? name, int paise = 0, String due = '']) => test(body, () {
      final l = Ledger();
      take(l, from, body, ten);
      expect([for (final b in l.d['bills'] as List) (b['name'], b['paise'], b['due'])], [if (name != null) (name, paise, due)]);
      expect(l.entries, isEmpty);
    });
    bill('VM-HDFCBK-S', 'HDFC Bank Credit Card XX1234 Statement: Total due: Rs.43,000.00 Min due: Rs.2,150.00 Pay by 04-01-2027', 'HDFC card bill', 4300000, '2027-01-04');
    bill('JD-ICICIT-S', 'ICICI Bank Credit Card XX1234 Statement is sent to r***@x.com. Total of Rs 5,432.10 or minimum of Rs 280.00 is due by 01-JAN-27.', 'ICICI card bill', 543210, '2027-01-01');
    bill('JX-IDFCFB-S', 'Your IDFC FIRST Bank Credit Card ending XX1234 statement dated 22 Dec 2026 is generated. Min Amount Due: INR 620. Total Amount Due: INR 12,345.00. Due Date: 10 Jan 2027', 'IDFC card bill', 1234500, '2027-01-10');
    bill('AX-KOTAKB-S', 'Rs.199.00 will be debited from your Kotak Bank AC X1111 on 29-12-26 for NETFLIX mandate.', 'NETFLIX', 19900, '2026-12-29');
    bill('AX-KOTAKB-S', '123456 is your OTP. Rs.199.00 will be debited from your Kotak Bank AC X1111 on 29-12-26 for NETFLIX mandate.');
    bill('VM-HDFCBK-S', 'Payment of Rs 500 on HDFC Bank Card 1234 declined. Total due Rs 900 by 04-01-2027');
    bill('VM-HDFCBK-S', 'Convert your HDFC Bank Credit Card total due of Rs 43,000 into EMI by 04-01-2027. Offer!');

    test('a new card bill is told once, old ones and autopay are not', () {
      final now = DateTime.now().millisecondsSinceEpoch, d = dayAt(now + 10 * dayMs).split('-').reversed.join('-');
      final text = 'HDFC Bank Credit Card XX1234 Statement: Total due: Rs.43,000.00 Min due: Rs.2,150.00 Pay by $d';
      var l = Ledger();
      take(l, 'VM-HDFCBK-S', text, now);
      take(l, 'VM-HDFCBK-S', text, now + 60000);
      expect([for (final b in l.fresh) b['paise']], [4300000]);
      l = Ledger();
      take(l, 'VM-HDFCBK-S', text, now - 3 * dayMs);
      take(l, 'AX-KOTAKB-S', 'Rs.199.00 will be debited from your Kotak Bank AC X1111 on $d for NETFLIX mandate.', now);
      expect((l.fresh.length, (l.d['bills'] as List).length), (0, 2));
    });
    test('what is due, paid and removed', () {
      final b = Ledger(), today = '2026-12-26';
      List<Json> due([String day = '2026-12-26', List<Payment> rows = const []]) => upcomingBills(b, rows, day);
      take(b, 'VM-HDFCBK-S', 'HDFC Bank Credit Card XX1234 Statement: Total due: Rs.43,000.00 Min due: Rs.2,150.00 Pay by 04-01-2027', ten);
      myBill(b, {'name': 'Gym', 'amount': 1500, 'due': '2026-10-31', 'monthly': true}, ten);
      myBill(b, {'name': 'Once', 'amount': 10, 'due': '2026-12-20'}, ten);
      var u = due();
      expect((u.length, named(u, 'HDFC card bill')!['in'], named(u, 'Gym')!['due'], named(u, 'Once')!['in']), (3, 9, '2026-12-31', -6));
      b.box('billsPaid').addAll({'${named(u, 'Gym')!['key']}|2026-12-31': true, '${named(u, 'Once')!['key']}|2026-12-20': true});
      u = due('2026-12-28');
      expect((u.length, named(u, 'Gym')!['due']), (2, '2027-01-31'));
      expect((due('2027-02-10').first['due'], named(due('2027-02-20'), 'Gym')!['due']), ('2027-01-31', '2027-02-28'), reason: 'short months');
      take(b, 'VM-HDFCBK-S', 'Payment of Rs.43,000.00 has been received towards your HDFC Bank Credit Card ending 1234 on 28-12-26', ten + 2 * dayMs);
      expect(named(due('2026-12-28', allPayments(null, b, {})), 'HDFC card bill'), isNull);

      final s = mergeFile(base, null, b, ten)!, two = Ledger();
      expect(all(obj(s), 'bills').length, 3);
      expect(mergeFile(s, null, b, ten + 9000), isNull);
      expect((mergeFile(s, null, two, ten), (two.d['myBills'] as List).length), (null, 2));
      myBill(b, {'id': (b.d['myBills'] as List)[1]['id'], 'gone': true}, ten + 20000);
      expect(all(obj(mergeFile(s, null, b, ten + 30000)!), 'bills')[1]['status'], 'ignored');
      expect(named(due(today), 'Once'), isNull);
    });
    test('budget warnings', () {
      final p = Ledger();
      List<String> say(int spent, String month) => warnings([BudgetLine('Shopping', 'Shopping', 10000, spent), BudgetLine('Rent', 'Rent and home costs', 10000, 9000)], p, month);
      expect(say(8500, '2027-01'), ['Shopping: ₹15 left of ₹100']);
      expect(say(8500, '2027-01'), isEmpty, reason: 'told once');
      expect(say(12000, '2027-01').first, contains('over'));
      expect(say(12000, '2027-02').length, 1, reason: 'a new month');
    });
  });

  test('bank SMS: balances, login codes, statements and own transfers', () {
    const text = 'Sent Rs.250.00 from Kotak Bank AC X1111 to swiggy@ybl on 26-12-26.UPI Ref 636112345678. Avl bal Rs.12,345.67';
    var l = Ledger();
    int left(String a) => whole(map(l.box('balances'), a), 'paise');
    expect((take(l, 'AX-KOTAKB-S', text, ten), l.entries.length, l.touched), (Took.payment, 1, l.entries.first['id']));
    expect(left('Kotak'), 1234567);
    final keep = jsonEncode(l.d);
    expect((take(l, 'AX-KOTAKB-S', text, ten + 30000, {}), l.entries.length), (Took.other, 1), reason: 'read again');
    l = Ledger(keep);
    take(l, 'AX-KOTAKB-S', 'Sent Rs.5.00 from Kotak Bank AC X1111 to a@ybl. UPI Ref 636112345111. Avl bal Rs.9.00', ten - 3600000);
    expect(left('Kotak'), 1234567, reason: 'an older balance is not taken');
    take(l, 'JD-ICICIT-S', 'INR 1,499.00 spent using ICICI Bank Card XX1234 on 26-Dec-26 on AMAZON. Avl Limit: INR 1,23,456.00.', ten);
    expect(left('ICICI card'), 12345600);
    final n = l.entries.length;
    take(l, 'AX-KOTAKB-S', '445566 is your OTP for Rs.90 at X on Kotak Bank card. Avl bal Rs.77.00', ten + 60000);
    expect((l.entries.length, l.box('stats')['codes'], left('Kotak'), jsonEncode(l.d).contains('445566')), (n, 1, 1234567, false), reason: 'a code leaves nothing');

    final through = {'Kotak': '2026-12-25'}, o = Ledger();
    take(o, 'AX-KOTAKB-S', 'Sent Rs.70.00 from Kotak Bank AC X1111 to x@ybl. UPI Ref 636112345001.', at('2026-12-25 22:00'), through);
    expect(o.entries, isEmpty, reason: 'on the statement already');
    take(o, 'AX-KOTAKB-S', 'Sent Rs.70.00 from Kotak Bank AC X1111 to x@ybl. UPI Ref 636112345002.', at('2026-12-26 00:10'), through);
    expect(o.entries.length, 1);
    take(o, 'AD-YESBNK-S', 'Your A/C XX2222 with YES BANK is debited for INR 9,000.00 on 26-12-2026 towards ALEX. ', ten);
    take(o, 'AX-KOTAKB-S', 'Received Rs.9000.00 in your Kotak Bank AC X1111 from ALEX on 26-12-26.UPI Ref:636112345679.', ten + 60000);
    expect([for (final e in o.entries.skip(1)) (e['category'], e['spending'])], [('Own transfer', false), ('Own transfer', false)]);
  });

  group('payments that look alike', () {
    List row(String id, String payee, String category) => [id, '2026-03-02', 'Kotak', payee, -10000, category];
    test('are tagged together, and undone', () {
      final rs = [
        row('a', 'Silver Birch Hi', loose), row('b', 'SILVER BIRCH HILLS PLANTATIONS', loose)..add({'n': 'keep me', 'g': 'Trip'}), row('c', 'Silver Birch Hi', 'Shopping'), row('d', 'Swiggy Instamart', loose),
        row('e', 'Swiggy', loose), row('f', 'UPI payment', loose), row('g', 'UPI payment', loose), row('h', 'Silver Birch Hi', loose), row('i', 'Mohan Das', loose), row('j', 'Mohan Das Pillai', loose), row('k', 'Silver Birch Hi', 'Own transfer'),
      ];
      final Json hi = {'rows': rs, 'cats': <dynamic>[], 'budget': <dynamic>[]};
      final l = Ledger()..markSorted('h:h', ten);
      String of(String id) => allPayments(hi, l, {}).firstWhere((r) => r.id == id).category;
      l.add('sms', sms('AX-KOTAKB-S', 'Sent Rs.70.00 from Kotak Bank AC X1111 to Silver Birch Hills on 26-12-26.UPI Ref 636112345001.'), ten);
      final cap = l.touched;
      l.edit(cap, {'category': 'Groceries'}, true, ten);
      expect(applySimilar(hi, l, {}, cap, ten), 2);
      expect([for (final x in ['a', 'b', 'c', 'h', 'k']) of(x)], ['Groceries', 'Groceries', 'Shopping', loose, 'Own transfer']);
      final b = map(l.box('hedits'), 'h:b')!;
      expect((b['note'], b['tags']), ('keep me', 'Trip'));
      expect((l.guess('Silver Birch Hills Pl', ''), l.guess('Silver', '')), ('Groceries', ''));
      undoSimilarIn(hi, l, {}, ten + 5000);
      expect([for (final x in ['a', 'b', cap]) of(x)], [loose, loose, 'Groceries']);
      expect(l.d.containsKey('auto'), false);
      expect((l.guess('Silver Birch Hills Pl', ''), l.guess('Silver Birch Hills', '')), ('', 'Groceries'));
      for (final (id, c) in [('e', eating), ('f', 'Health'), ('i', 'Health'), ('a', 'Wedding')]) {
        final z = rs.firstWhere((r) => r[0] == id);
        l.edit('h:$id', change(z, c, z[3] as String), false, ten + 9000);
        expect(applySimilar(hi, l, {}, 'h:$id', ten + 9000), 0, reason: '${z[3]} as $c');
      }
    });
    test('reach the shared file, and the undo too', () {
      const payee = 'Kadalmanal';
      final hi = history(base), same = (hi['rows'] as List).where((r) => r[5] == loose && (r[4] as int) < 0 && r[3] == payee).toList(), now = stamp(obj(base)['updated_at'] as String) + 60000, l = Ledger();
      final z = same.last as List, id = 'h:${z[0]}';
      l.edit(id, change(z, eating, payee), false, now);
      expect(applySimilar(hi, l, {}, id, now), same.length - 1);
      int tagged(String s, String c) => rows(s).values.where((t) => t['payee'] == payee && t['category'] == c).length;
      final s1 = mergeFile(base, null, l, now)!;
      expect(tagged(s1, eating), same.length);
      undoSimilarIn(history(s1), l, {}, now + 60000);
      expect(tagged(mergeFile(s1, null, l, now + 70000)!, loose), same.length - 1);
    });
  });

  test('the daily reminder', () {
    expect(Ledger.next(at('2026-12-26 21:59'), 22, 0), at('2026-12-26 22:00'));
    expect(Ledger.next(at('2026-12-26 22:00'), 22, 0), at('2026-12-27 22:00'));
    expect(Ledger.next(at('2026-12-31 23:00'), 22, 0), at('2027-01-01 22:00'));
    // Says something only where the clock changes: run it with TZ=America/New_York too.
    expect(Ledger.next(at('2027-03-13 22:30'), 22, 0), at('2027-03-14 22:00'));
    final l = Ledger(), n = at('2026-12-26 22:00');
    expect((l.box('remind')['h'], l.box('remind')['on']), (22, true));
    for (final (amount, payee, c, yesterday) in [(10, 'tea', 'Groceries', false), (20, 'x shop', loose, false), (30, 'y shop', loose, false), (40, '', 'Groceries', false), (50, 'z', loose, true)]) {
      l.addManual({'amount': amount, 'payee': payee, 'category': c, 'at': n - 3600000 - (yesterday ? dayMs : 0)}, n);
    }
    final es = l.entries.toList();
    expect(l.day(n), (10000, 3));
    l.markSorted(es[1]['id'] as String, n);
    expect(l.day(n).$2, 2);
    l.edit(es[2]['id'] as String, {'category': loose}, true, n);
    expect(l.day(n).$2, 1);
    expect((l.day(at('2026-12-27 00:30')).$1, l.day(at('2026-12-27 09:00')).$1), (10000, 0), reason: 'after midnight it is still that day');
    l.markSorted('later', n + 61 * dayMs);
    expect(l.box('sorted').length, 1);
  });
}
