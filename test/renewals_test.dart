import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/papers.dart';
import 'package:sorted/core/renewals.dart';

const today = '2026-12-28';
FoundPaper read(String s) => readPaper([for (final l in s.trim().split('\n')) l.trim()], today);

/// All papers here are made up.
void main() {
  test('a motor policy: kind, company, number, end and premium', () {
    final f = read('''
      HDFC ERGO General Insurance Company Limited
      Private Car Comprehensive Policy
      Policy No. 2311 
      Policy Number: 2311/20045/6644471
      Period of Insurance From 10/01/2026 00:00 hrs To 09/01/2027 Midnight
      Own Damage Premium 6,200.00
      Total Premium ₹ 14,200.00''');
    expect((f.kind.id, f.by, f.number, f.from, f.due, f.sure, f.paise), ('car', 'HDFC ERGO', '2311/20045/6644471', '2026-01-10', '2027-01-09', true, 1420000));
  });

  test('own damage and third party end apart: the first is taken, the other offered', () {
    final f = read('''
      Two Wheeler Package Policy
      ACKO
      Own Damage valid till 14 Mar 2027
      Third Party valid till 14 Mar 2031''');
    expect((f.kind.id, f.due, f.sure), ('bike', '2027-03-14', false));
    expect(f.others, ['2031-03-14']);
  });

  test('a bill with a warranty', () {
    final f = read('''
      TAX INVOICE
      Croma
      Invoice No: CR-88210045
      Date: 20 December 2026
      Air purifier 10,592.00
      GST 18% 1,907.00
      Grand Total Rs. 12,499.00
      Warranty: 1 year from the date of this invoice''');
    expect((f.kind.id, f.from, f.due, f.sure, f.why, f.paise), ('warranty', '2026-12-20', '2027-12-20', false, '1 year', 1249900));
  });

  test('a PUC certificate with labels above the values', () {
    final f = read('''
      POLLUTION UNDER CONTROL CERTIFICATE
      Registration No. KL 07 AB 1234
      Date of Testing 04/01/2026
      Validity upto
      03/01/2027
      Fees Rs. 110.00''');
    expect((f.kind.id, f.number, f.due, f.sure, f.paise), ('puc', 'KL 07 AB 1234', '2027-01-03', true, 11000));
  });

  test('IDs: number and end, never the day of birth', () {
    var f = read('Union of India\nDriving Licence\nMH12 20110000382\nIssue Date: 13-08-2011\nDOB: 04-05-1990\nValidity (NT): 12-08-2031\nValidity (TR): 12-08-2028');
    expect((f.kind.id, f.number, f.due, f.sure), ('licence', 'MH12 20110000382', '2031-08-12', false));
    f = read('Republic of India\nPassport No.\nZ1234567\nDate of Birth 04/05/1990\nDate of Issue 04/10/2023\nDate of Expiry 03/10/2033\nP<INDSAMPLE<<PERSON<<<<<<<<<<<<<<<<<<<<<<<<<<\nZ1234567<8IND9005041M3310034<<<<<<<<<<<<<<<6');
    expect((f.kind.id, f.number, f.due, f.sure), ('passport', 'Z1234567', '2033-10-03', true));
    f = read('Government of India\nSample Person\nDOB: 04/05/1990\n1234 5678 9012\nVID : 9123 4567 8901 2345\nAadhaar');
    expect((f.kind.id, f.number, f.due), ('aadhaar', '1234 5678 9012', ''));
    f = read('INCOME TAX DEPARTMENT\nGOVT. OF INDIA\nABCDE1234F');
    expect((f.kind.id, f.number, f.due), ('pan', 'ABCDE1234F', ''));
  });

  test('a rent agreement for eleven months', () {
    final f = read('RENTAL AGREEMENT\nThis agreement is made on 1st March 2026 between the owner and the tenant\nfor a period of 11 (eleven) months');
    expect((f.kind.id, f.from, f.due, f.sure, f.why), ('rent', '2026-03-01', '2027-01-31', false, '11 (eleven) months'));
  });

  test('health insurance with a pair of dates, and one that has ended', () {
    var f = read('Star Health and Allied Insurance\nFamily Floater\nPolicy Period 19-Feb-2026 to 18-Feb-2027\nTotal Premium 21,500');
    expect((f.kind.id, f.by, f.from, f.due, f.paise), ('health', 'Star Health', '2026-02-19', '2027-02-18', 2150000));
    f = read('Health Insurance\nExpiry date: 18/02/2025');
    expect(f.due, '2025-02-18');
  });

  test('nothing useful', () {
    expect(read('hello\nworld').isEmpty, true);
    expect(read('Date 45/45/2026').due, '');
  });

  test('covers all but the last four of a number', () {
    final letters = [for (final (i, c) in 'No1234 5678 9O12x'.split('').indexed) if (c != ' ') ...[c.codeUnitAt(0), i * 10, i * 10 + 9, 0, 20]];
    final hide = lettersToHide(letters, '1234 5678 9012');
    expect(hide.length, 8);
    expect((hide.first, hide.last), ((20, 0, 29, 20), (100, 0, 109, 20)));
    expect(lettersToHide(letters, '9999 5678 9012'), isEmpty);
    expect(hiddenNumber('1234 5678 9012'), '•••• 9012');
  });

  Ledger ledger(Map<String, String> due, {List<int>? remind}) {
    final l = Ledger();
    due.forEach((id, d) => l.pref('renew:$id', {'kind': id, 'due': d, 'remind': ?remind}, 1));
    return l;
  }

  test('lists by end date and leaves out what cannot be read', () {
    final l = ledger({'car': '2027-01-09', 'puc': '2027-01-03', 'rent': 'soon'}), r = renewalsIn(l.box('prefs'), today);
    expect([for (final x in r) (x.name, x.days)], [('PUC certificate', 6), ('Car insurance', 12)]);
    expect([for (final n in [-3, 0, 1, 12, 50, 82, 137, 1689]) timeLeft(n)], ['Ended', 'Today', 'Tomorrow', '12 days', '50 days', '3 months', '5 months', '4 years']);
  });

  test('renewing goes on from the old end, or from today when that is long ago', () {
    expect(nextEnd('2027-01-09', 12, today), '2028-01-09');
    expect(nextEnd('2026-12-01', 6, today), '2027-06-01');
    expect(nextEnd('2025-12-01', 12, today), '2027-12-28');
    expect(nextEnd('2027-08-31', 6, today), '2028-02-29');
  });

  test('a year of costs', () {
    final l = Ledger();
    l.pref('renew:a', {'kind': 'car', 'due': '2027-01-09', 'cost': 14200}, 1);
    l.pref('renew:b', {'kind': 'service', 'due': '2027-02-01', 'cost': 1000, 'months': 6}, 1);
    l.pref('renew:c', {'kind': 'passport', 'due': '2033-02-01', 'cost': 1500}, 1);
    expect(yearCost(renewalsIn(l.box('prefs'), today)), 1620000);
  });

  test('reminds once on each chosen day, also when the phone was off', () {
    final l = ledger({'car': '2027-01-27'}, remind: [30, 7]);
    expect(renewalNews(l, '2026-12-27'), isEmpty);
    expect(renewalNews(l, '2026-12-29'), ['Car insurance ends in 29 days']);
    expect(renewalNews(l, '2026-12-30'), isEmpty);
    expect(renewalNews(l, '2027-01-20'), ['Car insurance ends in 7 days']);
    expect(renewalNews(l, '2027-01-27'), ['Car insurance ends today']);
    expect(renewalNews(l, '2027-01-28'), isEmpty);
    // A new end starts anew.
    l.pref('renew:car', {'kind': 'car', 'due': '2028-01-27', 'remind': [30, 7]}, 2);
    expect(renewalNews(l, '2027-12-28'), ['Car insurance ends in 30 days']);
  });

  test('one added 20 days before the end is not told the next morning', () => expect(renewalNews(ledger({'car': '2027-01-17'}), today), isEmpty));
}
