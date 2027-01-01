import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/papers.dart' show dayOn;
import 'package:sorted/core/parser.dart' show account;
import 'package:sorted/core/typed.dart';

/// Payments from a few words, and from screenshots. All names and numbers are made up.
void main() {
  const mine = ['Kotak', 'Kotak card', 'HDFC Bank', 'Cash'], today = '2027-01-04';
  for (final (s, paise, payee, category, acct, day) in const [
    ('250 lunch', 25000, 'Lunch', 'Eating out and delivery', '', today),
    ('tea 20 cash', 2000, 'Tea', 'Eating out and delivery', 'Cash', today),
    ('₹1,250.50 shoes yesterday kotak card', 125050, 'Shoes', 'Shopping', 'Kotak card', '2027-01-03'),
    ('1.5k for petrol with hdfc', 150000, 'Petrol', 'Fuel', 'HDFC Bank', today),
    ('paid 90 to Ramu kotak', 9000, 'Ramu', '', 'Kotak', today),
    ('चाय 15', 1500, 'चाय', 'Eating out and delivery', '', today),
    ('250', 25000, '', '', '', today),
    ('lunch', 0, 'Lunch', 'Eating out and delivery', '', today),
    ('40 auto', 4000, 'Auto', 'Cabs', '', today),
  ]) {
    test(s, () {
      final d = typed(s, mine, today);
      expect((d.paise, d.payee, d.category, d.account, d.day), (paise, payee, category, acct, day));
    });
  }

  (int, String, String, String, String, bool)? shot(String s) {
    final d = paidOn(s.split('\n'), (l) => account(l, '', mine), (l) => dayOn(l, today));
    return d == null ? null : (d.paise, d.payee, d.account, d.day, d.ref, d.out);
  }

  test('screenshots of payment apps', () {
    expect(shot('To Copper Cafe\n₹240\nPay again\nCompleted\n4 Jan 2027, 8:15 pm\nHDFC Bank 1111\nUPI transaction ID\n636112345678\nTo: COPPER CAFE\nGoogle Pay • coppercafe@okbank\nFrom: ASHA RAO (HDFC Bank)\nasha@okbank\nGoogle transaction ID\nCICAgOabcd'), (24000, 'Copper Cafe', 'HDFC Bank', today, '636112345678', true));
    expect(shot('Transaction Successful\n08:15 pm on 04 Jan 2027\nPaid to\nCopper Cafe ₹1,240\ncoppercafe@ybl\nTransfer Details\nTransaction ID\nT2701042015091234567890\nDebited from\nXXXXXX1111 ₹1,240\nKotak Bank\nUTR: 636112345678'), (124000, 'Copper Cafe', 'Kotak', today, '636112345678', true));
    expect(shot('Paid Successfully\n2240\nRupees Two Hundred Forty Only\nTo: Copper Cafe\nUPI ID: coppercafe@ptys\nFrom: Asha Rao\nKotak Mahindra Bank - 1111\nUPI Ref No: 636112345678\n08:15 PM, 04 Jan 2027'), (24000, 'Copper Cafe', 'Kotak', today, '636112345678', true));
    expect(shot('Received from\nLotus Books\n₹90\nCredited to\nHDFC Bank XX1111\n4 Jan 2027\nUTR: 636112345679'), (9000, 'Lotus Books', 'HDFC Bank', today, '636112345679', false));
  });
  test('what is no payment', () {
    expect(shot('Payment failed\n₹240\nTo Copper Cafe\nUPI transaction ID 636112345678'), null);
    expect(shot('TAX INVOICE\nWashing machine\nTotal ₹24,000\nWarranty 2 years'), null);
  });
}
