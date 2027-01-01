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
}
