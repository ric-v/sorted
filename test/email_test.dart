import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/intake.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/parser.dart';

/// Bank emails as the notification of a mail app shows them: the sender, the subject, and the start of the text. All names and numbers are made up.
void main() {
  const mails = [
    // (sender, text, paise, out, payee, account, category is a payment)
    ('HDFC Bank InstaAlerts', '❗ You have done a UPI txn. Check details!\nDear Customer, Rs.240.00 has been debited from account 1111 to VPA coppercafe@okbank COPPER CAFE on 04-01-27. Your UPI transaction reference number is 636112345678. If you did not authorize', 24000, true, 'COPPER CAFE', 'HDFC Bank'),
    ('HDFC Bank InstaAlerts', '❗ You have done a UPI txn. Check details!\nDear Customer, Rs.240.00 has been debited from your HDFC Bank RuPay Credit Card XX2222 to coppercafe@okbank COPPER CAFE on 04-01-27. Your UPI transaction reference', 24000, true, 'COPPER CAFE', 'HDFC card'),
    ('HDFC Bank InstaAlerts', 'Rs.240.00 debited via Credit Card **2222\nDear Customer, Greetings from HDFC Bank! Rs.240.00 is debited from your HDFC Bank Credit Card ending 2222 towards COPPER CAFE on 04 Jan, 2027 at 20:15:09.', 24000, true, 'COPPER CAFE', 'HDFC card'),
    ('HDFC Bank InstaAlerts', 'View: Account update for your HDFC Bank A/c\nDear Customer, Rs.900.00 is successfully credited to your account **1111 by VPA asha@okbank ASHA on 04-01-27. Your UPI transaction reference number is 636112345671.', 90000, false, 'ASHA', 'HDFC Bank'),
    ('ICICI Bank Credit Card', 'Transaction alert for your ICICI Bank Credit Card\nDear Customer, Your ICICI Bank Credit Card XX3333 has been used for a transaction of INR 240.00 on Jan 04, 2027 at 08:15:09. Info: COPPER CAFE. The Available Credit Limit on your card is INR 90,000.00', 24000, true, 'COPPER CAFE', 'ICICI card'),
    ('Axis Bank Alerts', 'INR 240.00 was debited from your A/c no. XX4444.\n04-01-2027 Dear Customer, Thank you for banking with us. We wish to inform you that your A/c no. XX4444 has been debited with INR 240.00 on 04-01-2027 at 20:15:09 IST by UPI/P2M/636112345678/COPPER CAFE.', 24000, true, 'COPPER CAFE', 'Axis Bank'),
    ('Axis Bank Alerts', 'INR 240.00 spent on credit card no. XX5555\n04-01-2027 Dear Customer, Here’s the summary of your transaction: Transaction Amount: INR 240 Merchant Name: COPPER CAFE Axis Bank Credit Card No. XX5555 Date & Time: 04-01-2027', 24000, true, 'COPPER CAFE', 'Axis card'),
    ('Kotak Mahindra Bank', 'Transaction alert\nDear Customer, Rs.240.00 is sent from your Kotak Bank account XX1111 to coppercafe@okbank on 04-01-27. UPI Ref 636112345678.', 24000, true, 'coppercafe@okbank', 'Kotak'),
    ('IDFC FIRST Bank', 'Debit Alert: Your IDFC FIRST Bank Credit Card\nDear Customer, INR 240.00 spent on your IDFC FIRST Bank Credit Card ending XX6666 at COPPER CAFE on 04 JAN 2027 at 08:15 PM', 24000, true, 'COPPER CAFE', 'IDFC card'),
    ('SBI Card', 'Transaction Alert from SBI Card\nDear Cardholder, Rs.240.00 spent on your SBI Credit Card ending with 7777 at COPPER CAFE on 04-01-27 via UPI', 24000, true, 'COPPER CAFE', 'SBI card'),
  ];
  for (final (from, text, paise, out, payee, account) in mails) {
    test('$from: ${text.split('\n').first}', () {
      final r = parse(false, 'Gmail', from, text);
      expect((r.kind, r.why, r.paise, r.out, r.payee, r.account), (Kind.payment, '', paise, out, payee, account));
    });
  }
  // What mail apps also show from banks.
  for (final (from, text) in const [
    ('HDFC Bank', 'Your statement is here\nDear Customer, your HDFC Bank Credit Card XX2222 statement is ready. Total due Rs. 4,500.00, minimum amount due Rs. 225.00'),
    ('ICICI Bank', 'Get 10% off up to Rs. 500 this weekend\nUse your ICICI Bank Credit Card at partner stores and save'),
    ('Shop Updates', 'Your order is on its way\nPaid Rs. 240.00 for order 4455'),
    ('HDFC Bank', 'OTP for your transaction\n445566 is the OTP for Rs.240.00 at COPPER CAFE on your HDFC Bank card XX2222'),
  ]) {
    test('not a payment: ${text.split('\n').first}', () => expect(parse(false, 'Gmail', from, text).kind, Kind.drop));
  }

  test('an email of a payment that an SMS told about is not a second one', () {
    final l = Ledger(), t = DateTime(2027, 1, 4, 20, 15).millisecondsSinceEpoch;
    takeIn(l, 'sms', false, 'SMS', 'VM-HDFCBK-S', 'Sent Rs.240.00\nFrom HDFC Bank A/C *1111\nTo COPPER CAFE\nOn 04/01/27\nRef 636112345678', t);
    takeIn(l, 'com.google.android.gm', false, 'Gmail', mails[0].$1, mails[0].$2, t + 90 * 60000);
    // Its preview can end before the reference.
    takeIn(l, 'sms', false, 'SMS', 'VM-HDFCBK-S', 'Sent Rs.80.00\nFrom HDFC Bank A/C *1111\nTo LOTUS BOOKS\nOn 04/01/27\nRef 636112345699', t + 1);
    takeIn(l, 'com.google.android.gm', false, 'Gmail', mails[0].$1, 'Dear Customer, Rs.80.00 has been debited from account 1111 to VPA lotus@okbank LOTUS BOOKS on 04-01-27.', t + 90 * 60000);
    expect(l.entries, hasLength(2));
  });

  // Wordings that Scapia, Yes Bank and others use in emails, app alerts and SMS, as people have written them down. The names are made up.
  const more = [
    // (sender, text, paise, out, payee, account, balance or limit)
    ('YES BANK Alerts', 'YES BANK - Transaction Alert\nDear Cardmember, INR 50.00 has been spent on your YES BANK Credit Card ending with 9666 at UPI_COPPER CAFE PVT LTD on 04-01-2027 at 08:02:30 pm. Avl Bal INR 102875.00. In case of suspicious transaction, to block your card', 5000, true, 'COPPER CAFE PVT LTD', 'Yes Bank card', 10287500),
    ('YES BANK', 'YES BANK - Transaction Alert\nDear Cardmember,\n\nWe wish to inform you that INR 60.00 has been spent on your YES BANK Credit Card ending with 4321 at ZOMATO LTD on 22-10-2026 at 01:02:03 am.\n\nAvailable Credit Limit is INR 1,20,000.00.', 6000, true, 'ZOMATO LTD', 'Yes Bank card', 12000000),
    ('YES BANK', 'YES BANK - Transaction Alert\nDear Customer,\n\nINR 60.00 has been debited from your account XXXXXXXX1234 on 22-10-2026 at 18:49:59 towards UPI/529512345678/lotustea@ybl.\n\nAvailable balance: INR 4,512.30', 6000, true, 'lotustea@ybl', 'Yes Bank', 451230),
    ('YES BANK', 'YES BANK - Transaction Alert\nDear Customer, Your A/c XXXXXX1234 has been debited with INR 60.00 on 22-OCT-26. Info: UPI/P2M/529512345679/LOTUS TEA STALL. Avl Bal: INR 4,512.30. Not you? Call 18001200.', 6000, true, 'LOTUS TEA STALL', 'Yes Bank', 451230),
    ('YES BANK', 'YES BANK - Transaction Alert\nDear Customer, Your A/c XXXXXXXX1234 has been credited with INR 500.00 on 21-10-2026 by IMPS/P2A/628606858621/ASHA TESTER. Avl Bal INR 5,012.30.', 50000, false, 'ASHA TESTER', 'Yes Bank', 501230),
    ('YES BANK', 'YES BANK - Transaction Alert\nDear Customer, An amount of INR 9,000.00 has been credited to your A/C. No. XXXXXX1234 on 04-01-2027 on account of NEFT-ASHA TESTER. Available Balance on 04-01-2027 is INR 12,000.00', 900000, false, 'ASHA TESTER', 'Yes Bank', 1200000),
    ('YES BANK', 'YES BANK - Transaction Alert\nDear Customer, An amount of INR 9,000.00 has been debited from your A/C. No. XXXXXX1234 on 04-01-2027 on account of NACH LOAN EMI. Available Balance on 04-01-2027 is INR 12,000.00', 900000, true, 'LOAN EMI', 'Yes Bank', 1200000),
    ('YES BANK Alerts', 'INR 760.00 spent on YES BANK Card X1234 @UPI_COPPER CAFE 20-12-2026 10:11:12 am. Avl Lmt INR 90,000.00. SMS BLKCC 1234 to 9840909000 if not you', 76000, true, 'COPPER CAFE', 'Yes Bank card', 9000000),
    ('Scapia', 'Transaction successful\nYour transaction was successful! Your payment on 04-01-2027 at 10:23 AM using your Scapia Federal Visa Credit Card ending in 3868 has been successfully processed. Amount ₹88.27 Merchant Digitalocean. Not you? Head to Support on the Scapia app', 8827, true, 'Digitalocean', 'Scapia card', -1),
    ('Scapia Cards', 'Your transaction was successful.\nYour payment on 02-12-2026 at 02:11 PM using your Scapia Federal RuPay Credit Card ending in 1959 has been successfully processed. Amount ₹406.00 Merchant Swiggy Not you? Head to Support on the Scapia app.', 40600, true, 'Swiggy', 'Scapia card', -1),
    ('Federal Bank', 'Your payment on 31-01-2026 at 11:20 AM using your Scapia Federal RuPay Credit Card ending in 5059 has been successfully processed.\nAmount: ₹23.00\nMerchant: COPPER CAFE\nNot you? Head to Support', 2300, true, 'COPPER CAFE', 'Scapia card', -1),
    ('VM-FEDSCP-S', 'Hi! Your txn of ₹450.00 at Copper Cafe on your Scapia Federal RuPay credit card was successful. Not you? Go to Scapia support on the app.- Federal Bank', 45000, true, 'Copper Cafe', 'Scapia card', -1),
    ('TX-FEDSCP-S', 'Your txn of ₹2,351.00 at Amazon on your Scapia Federal Visa credit card earned you 10% rewards! Not you? Call 18002961199. - Federal Bank', 235100, true, 'Amazon', 'Scapia card', -1),
    ('VM-FEDSCP-S', '₹150.00 spent by Asha at COPPER CAFE using their add-on Scapia Federal Credit Card. View more details on the Scapia app - Federal Bank', 15000, true, 'COPPER CAFE', 'Scapia card', -1),
    ('AD-FEDBNK', 'Rs 1500.00 debited via card XX**3456 at COPPER CAFE on 14-05-2025 15:30:45. Current Bal: Rs.250.75 -Federal Bank', 150000, true, 'COPPER CAFE', 'Scapia card', -1),
    ('Scapia', 'Refund of ₹450.00 from Copper Cafe has been successfully processed to your Scapia Federal credit card ending in 1959', 45000, false, 'Copper Cafe', 'Scapia card', -1),
    ('Scapia', 'Payment received\nWe have received your payment of ₹4,000.00 towards your Scapia Federal Credit Card on 04-01-2027.', 400000, false, '', 'Scapia card', -1),
    ('HDFC Bank InstaAlerts', 'x\nRs.240.00 is debited from your account ending 1111 towards VPA coppercafe@okbank (COPPER CAFE) on 04-01-27. UPI transaction reference no.: 636112345678.', 24000, true, 'COPPER CAFE', 'HDFC Bank', -1),
    ('HDFC Bank InstaAlerts', 'x\nRs.900.00 has been successfully credited to your HDFC Bank account ending in 1111. Transaction Details: a. Date: 07-12-26 b. Sender: ASHA TESTER (VPA: asha@okbank) c. UPI Reference No.: 636112345671', 90000, false, 'ASHA TESTER', 'HDFC Bank', -1),
    ('HDFC Bank InstaAlerts', 'x\nRs.240.00 is debited from your HDFC Bank Debit Card ending 1111 at COPPER CAFE on 12 Jun, 2026 at 12:44:53.', 24000, true, 'COPPER CAFE', 'HDFC Bank', -1),
    ('HDFC Bank', 'x\nDear Customer,\nRs. 15000.00 is debited from a/c XX1234 on 18-10-26 to Copper Works (NEFT Ref N291262345678901).\nAvailable balance: Rs. 42,310.50.', 1500000, true, 'Copper Works', 'HDFC Bank', 4231050),
    ('HDFC Bank', 'x\nRs 899.00 has been credited to your HDFC Bank Credit Card ending 4521 on 19-10-26 towards refund from MYNTRA DESIGNS.', 89900, false, 'MYNTRA DESIGNS', 'HDFC card', -1),
    ('HDFC Bank', 'x\nRs. 85000.00 is credited to your a/c XX1234 on 01-10-26 by ACME TECH PVT LTD (NEFT Ref ACMEN2026100112345).', 8500000, false, 'ACME TECH PVT LTD', 'HDFC Bank', -1),
    ('HSBC', 'x\nINR 12,000.00 has been debited from your HSBC account XXXXXX4410 on 15-10-26 towards NEFT to ASHA TESTER (Ref N288262345678).\nAvailable balance: INR 84,215.40.', 1200000, true, 'ASHA TESTER', 'HSBC', 8421540),
    ('ICICI Bank', 'x\nYour account XX5566 has been debited with INR 540.00 on 18-Oct-26 and an amount of INR 540.00 has been credited to zomato@ptybl. UPI Ref No 529412345679.\nAvailable balance is INR 18,240.75.', 54000, true, 'zomato@ptybl', 'ICICI Bank', 1824075),
    ('ICICI Bank', 'x\nYour Account XX5566 has been credited with INR 25,000.00 on 05-Oct-26. Info: IMPS/P2A/528012345678/ASHA TESTER.\nAvailable balance is INR 43,240.75.', 2500000, false, 'ASHA TESTER', 'ICICI Bank', 4324075),
    ('IDFC FIRST Bank', 'Debit Alert: Your IDFC FIRST Bank Account\nDear Customer, your IDFC FIRST Bank account XXX5678 has been debited for INR 250.00 on 20/10/2026 to VPA copper.mart@okhdfcbank. UPI Ref No 529612345601.', 25000, true, 'copper.mart@okhdfcbank', 'IDFC Bank', -1),
    ('Axis Bank Alerts', 'Debit transaction alert for Axis Bank A/c\n22-10-2026 Dear Asha, Thank you for banking with us. We wish to inform you that your A/c no. XX4190 has been debited with INR 10000.00 on 22-10-2026 08:21:32 IST by ACH-DR-COPPER FUND 22102026 CAM. To check your available balance, please click here', 1000000, true, 'COPPER FUND', 'Axis Bank', -1),
    ('Axis Bank Alerts', 'INR 8452.00 was credited to your A/c\nAmount Credited: INR 8452.00\nAccount Number: XX9900', 845200, false, '', 'Axis Bank', -1),
    ('Axis Bank Alerts', 'x\nYour A/c no. XX9900 is credited with INR 1,200.00 on 17-10-26 by UPI/P2A/529312345681/ASHA TESTER. Avl bal INR 9,440.00.', 120000, false, 'ASHA TESTER', 'Axis Bank', 944000),
    ('SBI', 'x\nYour A/C XXXXX112233 Debited INR 1,500.00 on 18/10/26 -transfer to Mr ASHA TESTER Ref No 529412345682.', 150000, true, 'ASHA TESTER', 'SBI', -1),
    ('SBI', 'x\nYour A/C XXXXX112233 Credited INR 50,000.00 on 01/10/26 by transfer from ACME TECH PVT LTD Ref No 528012345683.\n-SBI', 5000000, false, 'ACME TECH PVT LTD', 'SBI', -1),
    ('Kotak Mahindra Bank', 'Kotak Bank: Amount credited\nRs. 450.00 is credited in your Kotak Bank account xx7788 from asha@okicici on 17-10-26 using UPI. UPI Ref 529312345691.', 45000, false, 'asha@okicici', 'Kotak', -1),
  ];
  for (final (from, text, paise, out, payee, account, left) in more) {
    test('$from: ${text.replaceAll('\n', ' ')}', () {
      final r = parse(false, 'Gmail', from, text);
      expect((r.kind, r.paise, r.out, r.payee, r.account, balance(text, account.contains('card'))), (Kind.payment, paise, out, payee, account, left));
    });
  }
  test('a declined payment of Scapia is none', () {
    final (from, text) =
    ('Scapia', 'Your payment failed\nYour payment on 02-12-2026 at 02:11 PM using your Scapia Federal RuPay Credit Card ending in 1959 was declined. Amount ₹406.00 Merchant Swiggy');
    expect(parse(false, 'Gmail', from, text).kind, Kind.drop);
  });
  test('all numbers of a Scapia card are one card, and its email and SMS one payment', () {
    final l = Ledger(), t = DateTime(2027, 1, 4, 20, 15).millisecondsSinceEpoch;
    String mail(String no, String sum) => 'Your transaction was successful!\nYour payment on 04-01-2027 at 08:15 PM using your Scapia Federal Visa Credit Card ending in $no has been successfully processed. Amount ₹$sum Merchant Copper Cafe. Not you? Head to Support';
    takeIn(l, 'sms', false, 'SMS', 'VM-FEDSCP-S', 'Hi! Your txn of ₹450.00 at Copper Cafe on your Scapia Federal RuPay credit card was successful. Not you? Go to Scapia support on the app.- Federal Bank', t);
    takeIn(l, 'com.google.android.gm', false, 'Gmail', 'Scapia', mail('1959', '450.00'), t + 40 * 60000);
    takeIn(l, 'com.google.android.gm', false, 'Gmail', 'Scapia', mail('3868', '90.00'), t + 50 * 60000);
    expect([for (final e in l.entries) (e['account'], e['paise'], e['payee'])], [('Scapia card', 45000, 'Copper Cafe'), ('Scapia card', 9000, 'Copper Cafe')]);
  });
  test('what older versions misread is read once more, and your changes stay', () {
    final l = Ledger(), t = DateTime(2027, 1, 4, 20, 15).millisecondsSinceEpoch;
    final text = 'Scapia\n${more[9].$2}';
    for (final (i, x) in [('Support', 'unsure', false), ('Support', 'unsure', true), ('UPI_COPPER CAFE', 'ok', false)].indexed) {
      (l.d['entries'] as List).add(<String, dynamic>{'id': '$i', 'at': t, 'paise': i == 2 ? 76000 : 40600, 'out': true, 'payee': x.$1, 'account': '', 'spending': true, 'category': i == 2 ? 'Groceries' : '', 'status': x.$2, 'text': i == 2 ? more[7].$2 : text, 'src': <dynamic>[], if (x.$3) 'edited': true});
    }
    readAgain(l, t);
    expect([for (final e in l.entries) (e['payee'], e['status'], e['category'])], [('Swiggy', 'ok', 'Eating out and delivery'), ('Support', 'unsure', ''), ('COPPER CAFE', 'ok', 'Groceries')]);
    l.entries.first['payee'] = 'Support';
    readAgain(l, t);
    expect(l.entries.first['payee'], 'Support', reason: 'only once');
  });
  test('a balance you enter holds until a newer one is told', () {
    final l = Ledger(), t = DateTime(2027, 1, 4, 20, 15).millisecondsSinceEpoch;
    void tell(int at) => takeIn(l, 'sms', false, 'SMS', 'VM-YESBNK-S', 'Your A/C XX2222 with YES BANK is debited for INR 100.00 on 04-01-2027 towards COPPER CAFE. Avl bal INR 900.00', at);
    tell(t);
    l.setBalance('Yes Bank', 500000, t + 1000);
    tell(t - 60000);
    expect((l.box('balances')['Yes Bank'] as Map)['paise'], 500000, reason: 'an older message does not change it');
    tell(t + 86400000);
    expect((l.box('balances')['Yes Bank'] as Map)['paise'], 90000);
  });
}
