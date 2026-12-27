import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/banks.dart';
import 'package:sorted/core/finance_file.dart';
import 'package:sorted/core/intake.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/parser.dart';
import 'package:sorted/core/statement.dart';
import 'package:sorted/core/tables.dart';

// Made-up messages and files in the layouts of many banks. The sender, which way the money goes, the amount and the start of the payee or a dash, and the message.
const sms = [
  'VM-HDFCBK-S|out 1250 AMAZON|Spent Rs.1250 On HDFC Bank Card 1234 At AMAZON PAY On 2026-12-20:10:11:12.Not You? To Block+Reissue Call 18002586161',
  'VM-HDFCBK-S|out 499 netflix@hdfcbank|Txn Rs.499.00 On HDFC Bank Card 1234 At netflix@hdfcbank by UPI 634512345678 On 20-12 Not You? Call 18002586161',
  'AD-HDFCBK-S|in 5000 ravi|Credit Alert! Rs.5000.00 credited to HDFC Bank A/c XX1234 on 20-12-26 from VPA ravi@okaxis (UPI 634512345678)',
  'AD-HDFCBK-S|out 2000 MG|Withdrawn Rs.2000 From HDFC Bank Card x9876 At MG ROAD On 2026-12-20:10:11:12 Bal Rs.10000.00 Not You? Call 18002586161',
  'JD-ICICIT-S|out 850 SWIGGY|ICICI Bank Acct XX123 debited for Rs 850.00 on 20-Dec-26; SWIGGY credited. UPI:634512345678. Call 18002662 for dispute.',
  'JD-ICICIT-S|out 1899 MYNTRA|INR 1,899.00 spent using ICICI Bank Card XX1234 on 20-Dec-26 on MYNTRA. Avl Limit: INR 98,101.00. If not you, call 1800 2662/SMS BLOCK 1234 to 9215676766.',
  'JD-ICICIT-S|in 60000 -|ICICI Bank Account XX123 credited:Rs. 60,000.00 on 20-Dec-26. Info NEFT-CITIN123-ACME PVT LTD. Available Balance is Rs. 80,000.00.',
  'AX-SBIUPI-S|out 300 RAMESH|Dear UPI user A/C X1234 debited by 300.0 on date 20Dec26 trf to RAMESH KUMAR Refno 634512345678. If not u? call 1800111109. -SBI',
  'AX-CBSSBI-S|in 10000 -|Dear Customer, Your A/C XXXXX1234 has a credit by transfer of Rs 10,000.00 on 20/12/26 by ACME. Avl Bal Rs 12,000.00.-SBI',
  'AX-SBIINB-S|in 500 SITA|Dear SBI User, your A/c X1234-credited by Rs.500 on 20Dec26 transfer from SITA DEVI Ref No 634512345678 -SBI',
  'BP-SBICRD-S|out 2340 BIGBASKET|Rs.2,340.00 spent on your SBI Credit Card ending 1234 at BIGBASKET on 20/12/26. Trxn. not done by you? Report at https://sbicard.com/Dispute',
  'VM-ATMSBI-S|out 5000 S1BW|Dear Customer, transaction number 9871 for Rs.5000 by SBI Debit Card X9876 done at S1BW000123 on 20Dec26 at 10:11:12. Your updated available balance is Rs.12000. If not done by you, forward this SMS to 7400165218',
  'AX-AXISBK-S|out 640 ZOMATO|INR 640.00 debited\nA/c no. XX1234\n20-12-26, 10:11:12\nUPI/P2M/634512345678/ZOMATO\nNot you? SMS BLOCKUPI Cust ID to 919951860002\nAxis Bank',
  'AX-AXISBK-S|out 1999 FLIPKART|Spent INR 1999\nAxis Bank Card no. XX1234\n20-12-26 10:11:12 IST\nFLIPKART\nAvl Limit: INR 50000\nNot you? SMS BLOCK 1234 to 919951860002',
  'AX-AXISBK-S|in 7000 -|INR 7000.00 credited to A/c no. XX1234 on 20-12-26 at 10:11:12 IST. Info - NEFT/ABC/ACME. Avl Bal INR 9000 - Axis Bank',
  'JM-KOTAKB-S|out 120 chai|Sent Rs.120.00 from Kotak Bank AC X1234 to chaiwala@ybl on 20-12-26.UPI Ref 634512345678. Not you, https://kotak.com/KBANKT/Fraud',
  'JM-KOTAKB-S|in 900 sita|Received Rs.900.00 in your Kotak Bank AC X1234 from sita@okhdfcbank on 20-12-26.UPI Ref:634512345678.',
  'VM-CANBNK-S|out 1200 -|An amount of INR 1,200.00 has been DEBITED to your account XXX1234 on 20/12/2026. Total Avail.bal INR 3,400.00. - Canara Bank',
  'VM-CANBNK-S|out 75 LAKSHMI|Rs.75.00 paid thru A/C XX1234 on 20-12-26 10:11:12 to LAKSHMI STORES, UPI Ref 634512345678. If not done, SMS BLOCKUPI to 9901771222.-Canara Bank',
  'VK-PNBSMS-S|out 450 -|Ac XXXXXXXX1234 Debited with Rs.450.00,20-12-2026 10:11:12 thru UPI:634512345678.Aval Bal Rs.900.00 CR.Helpline 18001800-PNB',
  'VK-PNBSMS-S|in 3000 RAVI|Ac XXXXXXXX1234 Credited with Rs.3000.00,20-12-2026 10:11:12 thru UPI:634512345678/RAVI KUMAR. Aval Bal Rs 3900.00 CR Helpline 18001800/18002021-PNB',
  'BX-BOBSMS-S|out 220 paytmqr|Rs.220.00 Dr. from A/C XXXXXX1234 and Cr. to paytmqr123@paytm. Ref:634512345678. AvlBal:Rs900.00(2026:12:20 10:11:12). Not you? Call 18005700-BOB',
  'BX-BOBTXN-S|in 1500 ravi_k|Rs.1500 Credited to A/c ...1234 thru UPI/634512345678 by ravi_k. Total Bal:Rs.2400.00CR. Avlbl Amt:Rs.2400.00(20-12-2026 10:11:12) - Bank of Baroda',
  'VA-UNIONB-S|out 330 -|A/c *1234 Debited for Rs:330.00 on 20-12-2026 10:11:12 by Mob Bk ref no 634512345678 Avl Bal Rs:670.00.If not you, Call 1800222243 -Union Bank of India',
  'AD-INDUSB-S|out 510 zepto|A/C *XX1234 debited by Rs 510.00 towards zepto@ybl. RRN:634512345678. Avl Bal:2,000.00. Not you? Call 18602677777 - IndusInd Bank',
  'AD-INDUSB-S|out 2750 CROMA|INR 2,750.00 spent on IndusInd Bank Card XX1234 on 20-12-2026 10:11:12 am at CROMA. Avl Lmt: INR 47,250.00. Not you? Call 18602677777',
  'VM-RBLBNK-S|out 999 UBER|INR 999.00 spent at UBER INDIA on RBL Bank credit card (1234) on 20-12-2026. Avl limit- INR 1,00,000.',
  'VM-AUBANK-S|out 415 BLINKIT|Debited INR 415.00 from A/c X1234 on 20-DEC-2026 Ref UPI/DR/634512345678/BLINKIT. Bal INR 900.00. Not you? Call 180012001200 - AU Bank',
  'VM-IDFCFB-S|out 275 DMART|Your A/C XXXXXXX1234 is debited by INR 275.00 on 20/12/26 10:11. New Bal :INR 725.00. Info: UPI/DMART. IDFC FIRST Bank',
  'VM-IDFCFB-S|out 3100 TANISHQ|Transaction Successful! INR 3,100.00 spent on your IDFC FIRST Bank Credit Card ending XX1234 at TANISHQ on 20 DEC 2026 at 10:11 AM Avbl Limit: INR 46,900.00',
  'VM-YESBNK-S|out 760 PVR|INR 760.00 spent on YES BANK Card X1234 @PVR CINEMAS 20-12-2026 10:11:12 am. Avl Lmt INR 90,000.00. SMS BLKCC 1234 to 9840909000 if not you',
  'AX-INDBNK-S|out 180 KUMAR|A/c *1234 debited Rs. 180.00 on 20-12-26 to KUMAR TEA. UPI:634512345678. Not you? SMS BLOCK to 9289592895, Dial 1930 for Cyber Fraud - Indian Bank',
  'JD-BOIIND-S|out 95 gopal|Rs.95.00 debited A/cXX1234 and credited to gopal@upi via UPI Ref No 634512345678 on 20Dec26. Call 18001031906, if not done by you. -BOI',
  'AD-CENTBK-S|out 640 -|A/c X1234 debited by Rs.640.00 on 20-DEC-26 thru UPI Ref 634512345678 Bal Rs 900.00-Central Bank of India',
  'AD-IOBCHN-S|out 85 MANI|Your a/c no. XXXXX1234 debited for payee MANI STORES for Rs. 85.00 on 2026-12-20, ref 634512345678.If not you, report to your bank immediately. - IOB',
  'AD-UCOBNK-S|out 60 -|A/c XX1234 Debited with Rs. 60.00 on 20-12-2026 by UCO-UPI.Avl Bal Rs.940.00. Report Dispute https://bit.ly/3 .Helpline 8334001234',
  'JK-FEDBNK-S|out 130 tea|Rs 130.00 debited via UPI on 20-12-2026 10:11:12 to VPA tea@okicici.Ref No 634512345678.Small txns?Use UPI Lite!-Federal Bank',
  'AD-SIBSMS-S|out 210 ANU|UPI DEBIT:Rs.210.00 A/c X1234 UPI on 20-12-26 10:11:12.Info:UPI/634512345678/ANU MART.Final Bal:Rs.790.00.Report?Call 18004251809-South Indian Bank',
  'AD-IDBIBK-S|out 330 -|IDBI Bank A/c NN1234 debited for Rs 330.00 thru UPI on 20-Dec-26 10:11; bal Rs 670.00. RRN 634512345678',
  'AD-BANDHN-S|out 150 RAJU|INR 150.00 debited from A/c XXXXXXXX1234 towards UPI/DR/634512345678/RAJU. Value 20-DEC-2026. Clear Bal is INR 850.00. Bandhan Bank',
  'AD-KVBANK-S|out 190 -|Your account XXXXXX1234 is debited for Rs. 190.00 on 20-Dec-26 and UPI-634512345678 is credited. Avl bal Rs 810 -Karur Vysya Bank',
  'AD-MAHABK-S|out 505 -|Your A/c No xx1234 debited by INR 505.00 on 20-DEC-2026 with UPI RRN : 634512345678. A/c Bal is INR 495.00 CR. Bank of Maharashtra',
  'CP-HSBCIN-S|out 4200 IKEA|Thank you for using HSBC Creditcard xxxxx1234 for INR 4200.00 at IKEA INDIA on 20 Dec 26. Available limit is INR 95800.00',
  'CP-HSBCIN-S|out 220 tea|HSBC: A/c 123-456***-006 is debited for INR 220.00 on 20-12-26 for UPI to tea@ybl',
  'VK-SCBANK-S|out 1500 -|Your a/c XX1234 is debited for Rs. 1500.00 on 20-12-2026 10:11 and credited to a/c XX8899 (UPI Ref no 634512345678). - Standard Chartered',
  'JM-DBSBNK-S|out 700 -|Dear Customer, your DBS account no ********1234 is debited with INR 700 on 20-12-2026. Current balance is INR 5000.',
  "VM-AMEXIN-S|out 6400 APPLE|Alert: You've spent INR 6,400.00 on your AMEX card ** 11234 at APPLE STORE on 20 December 2026 at 10:11 AM IST. Call 18004190691 if this was not made by you.",
  'VM-ONECRD-S|out 350 CAFE|Your txn of Rs. 350.00 at CAFE NOIR on card ending XX1234 was successful. OneCard',
  'VM-IPBMSG-S|out 45 tea|A/C X1234 Debit Rs.45.00 for UPI to tea shop on 20-12-26 Ref 634512345678. Avl Bal Rs.155.00. If not you? SMS FREEZE to 7738062873-IPPB',
  'AX-AIRBNK-S|out 99 -|Rs.99 debited from your Airtel Payments Bank a/c. Txn ID: 634512345678. Call 400 for help. Bal: Rs 401',
  'VM-SCAPIA-S|out 100 TEA|Rs.100 spent on your Scapia Federal credit card XX1234 at TEA STALL on 20-12-26',
  'AD-SARBNK-S|out 100 -|Your A/c XX1234 is debited for Rs.100.00 on 20-12-26 by UPI Ref 634512345678. -Saraswat Bank',
  'AD-COSMOS-S|out 100 -|A/c XX1234 debited with Rs.100.00 on 20-12-26 UPI/634512345678. Avl Bal Rs.900 -Cosmos Bank',
  'AD-NSDLPB-S|out 100 -|Rs.100.00 debited from A/c XX1234 on 20-12-26. UPI 634512345678 - NSDL Payments Bank',
  'AD-JIOPBL-S|out 100 tea|Rs.100.00 sent from A/c XX1234 to tea@ybl on 20-12-26 UPI 634512345678 - Jio Payments Bank',
  'AD-SLICEB-S|out 100 tea|Rs.100.00 sent from your slice account XX1234 to tea@ybl on 20-12-26 (UPI Ref 634512345678)',
  'AD-UNITYB-S|out 100 -|A/c XX1234 debited Rs.100.00 on 20-12-26 UPI Ref 634512345678 -Unity Small Finance Bank',
  'AD-CITIBK-S|out 100 TEA|Rs.100.00 spent on Citi card XX1234 on 20-12-26 at TEA STALL',
  'AD-DEUTBK-S|out 100 -|Your Deutsche Bank A/c XX1234 debited with INR 100.00 on 20-12-26',
  'VM-BAJAJF-S|out 100 CROMA|Rs.100 spent on your Bajaj Finserv EMI card XX1234 at CROMA on 20-12-26',
  'VM-KIWICR-S|out 100 TEA|Rs.100 paid to TEA STALL using your Kiwi RuPay credit card XX1234 on 20-12-26 UPI Ref 634512345678',
  // Not in the list: you name them.
  'AD-SVCBKX-S|out 100 -|A/c XX1234 debited Rs.100.00 on 20-12-26 UPI Ref 634512345678. Bal Rs.900.00 -SVC Bank',
  'AD-KGBANK-S|out 100 -|Your a/c XX1234 debited for Rs.100.00 on 20-12-26 UPI 634512345678 -Kerala Gramin Bank',
  'AD-APGVBK-S|out 100 -|Your a/c XX1234 debited for Rs.100.00 on 20-12-26 UPI 634512345678 -APGVB',
];
const own = {'SVCBKX': 'SVC Bank', 'KGBANK': 'Kerala Grameena Bank', 'APGVBK': 'Andhra Pradesh Grameena Bank', 'MYCOOP': 'My Town Co-op Bank'};

const files = {
  'hdfc': 'Date,Narration,Value Dat,Debit Amount,Credit Amount,Chq/Ref Number,Closing Balance\n20/12/26,UPI-TEA,20/12/26,100.00,0.00,123,900.00\n21/12/26,UPI-X,21/12/26,0.00,50.00,124,950.00',
  'icici': 'S No.,Value Date,Transaction Date,Cheque Number,Transaction Remarks,Withdrawal Amount (INR ),Deposit Amount (INR ),Balance (INR )\n1,20/12/2026,20/12/2026,-,UPI/TEA,100.00,0.00,900.00\n2,21/12/2026,21/12/2026,-,UPI/X,0.00,50.00,950.00',
  'axis': 'Tran Date,CHQNO,PARTICULARS,DR,CR,BAL,SOL\n20-12-2026,-,UPI/P2M/TEA,100.00, ,900.00,123\n21-12-2026,-,UPI/X, ,50.00,950.00,123',
  'pnb': 'Txn No.,Txn Date,Description,Branch Name,Cheque No.,Dr Amount,Cr Amount,Balance\nS1,20/12/2026,UPI/TEA,MG,,100.00,,900.00 Cr.\nS2,21/12/2026,UPI/X,MG,,,50.00,950.00 Cr.',
  'bob': 'TRAN DATE,VALUE DATE,NARRATION,CHQ.NO.,WITHDRAWAL(DR),DEPOSIT(CR),BALANCE(INR)\n20-12-2026,20-12-2026,UPI/TEA,,100.00,-,900.00Cr\n21-12-2026,21-12-2026,UPI/X,,-,50.00,950.00Cr',
  'canara': 'Txn Date,Value Date,Cheque No.,Description,Branch Code,Debit,Credit,Balance\n="20-12-2026 10:11:12",="20 Dec 2026",="",UPI/DR/TEA,33,100.00,,900.00\n="21-12-2026 10:11:12",="21 Dec 2026",="",UPI/CR/X,33,,50.00,950.00',
  'indusind': 'Date,Type,Description,Debit,Credit,Balance\n20 Dec 2026,UPI,UPI/TEA,100.00,-,900.00\n21 Dec 2026,UPI,UPI/X,-,50.00,950.00',
  'amex card': 'Date,Description,Amount\n20/12/2026,TEA STALL,"100.00"\n21/12/2026,PAYMENT RECEIVED. THANK YOU,-500.00',
  'icici card': 'Date,Sr.No.,Transaction Details,Reward Point Header,Intl.Amount,Amount(in Rs),BillingAmountSign\n20/12/2026,1,TEA STALL,2,0,100.00,\n21/12/2026,2,BBPS Payment received,0,0,500.00,CR',
  'hdfc card': 'Transaction type~|~Primary / Addon Customer Name~|~DATE~|~Description~|~AMT~|~Debit / Credit~|~REWARDS\nDomestic~|~A~|~20/12/2026~|~TEA STALL~|~100.00~|~ ~|~2\nDomestic~|~A~|~21/12/2026~|~CC PAYMENT~|~500.00~|~Cr~|~0',
  'paytm': 'Date,Time,Transaction Details,Other Transaction Details (UPI ID or A/c No),Your Account,Amount,UPI Ref No.,Order ID,Remarks,Tags,Comment\n20/12/2026,10:11:12,Paid to TEA,tea@ybl,HDFC Bank - 34,-100.00,634512345678,,,,\n21/12/2026,10:11:12,Received from X,x@ybl,HDFC Bank - 34,+50.00,634512345679,,,,',
  'phonepe': 'Date,Transaction Details,Type,Amount\n"Dec 20, 2026",Paid to TEA,DEBIT,₹100\n"Dec 21, 2026",Received from X,CREDIT,₹50',
};

void main() {
  for (final s in sms) {
    final [from, want, ...rest] = s.split('|');
    final [way, amount, payee] = want.split(' ');
    final body = rest.join('|');
    test('$from: ${body.split('\n').first}', () {
      expect(bankSender(from, own), true);
      final r = parse(false, 'SMS', from, body, const [], own);
      expect((r.kind, r.out, r.paise), (Kind.payment, way == 'out', (num.parse(amount) * 100).round()));
      expect(r.account, isNotEmpty);
      if (payee != '-') expect(r.payee.toLowerCase(), startsWith(payee.toLowerCase()));
      if (RegExp(r'\D1234\b').hasMatch(body)) expect(r.number, '1234');
    });
  }

  test('senders without a list', () {
    expect([for (final s in ['AD-MYCOOP-S', 'MYCOOP', 'ADMYCOOP', 'AD-MYCOOP-P', '+919800000000', 'AD-600123-S']) senderName(s)], ['MYCOOP', 'MYCOOP', 'MYCOOP', '', '', '']);
    expect(bankSender('AD-MYCOOP-S'), false);
    final r = parse(false, 'SMS', 'AD-MYCOOP-S', 'A/c XX9876 debited by Rs.75.00 on 20-12-26 to TEA STALL', const [], own);
    expect((r.account, r.number, r.payee), ('My Town Co-op Bank', '9876', 'TEA STALL'));
    expect(['SVCBKX', 'KGBANK', 'MYCOOP', 'SWIGGY', 'IRCTCI'].map(maybeBank.hasMatch), [true, true, true, false, false]);
  });

  group('accounts by their last digits', () {
    late Ledger l;
    var at = 1798000000000;
    setUp(() => l = Ledger());
    String take(String from, String body) {
      takeIn(l, 'sms', false, 'SMS', from, body, at += 3600000);
      return '${l.entries.last['account']}';
    }

    String hdfc(String body) => take('VM-HDFCBK-S', body);
    test('the first is the one that is there, others get their number', () {
      expect(hdfc('Sent Rs.10.00\nFrom HDFC Bank A/C *1111\nTo TEA\nOn 20/12/26\nRef 634512345671'), 'HDFC Bank');
      expect(hdfc('Sent Rs.11.00\nFrom HDFC Bank A/C *2222\nTo TEA\nOn 20/12/26\nRef 634512345672'), 'HDFC Bank 2222');
      expect(hdfc('Sent Rs.12.00\nFrom HDFC Bank A/C *1111\nTo TEA\nOn 20/12/26\nRef 634512345673'), 'HDFC Bank');
      expect(hdfc('Spent Rs.13 On HDFC Bank Card 3333 At TEA On 2026-12-20:10:11:12.'), 'HDFC card');
      expect(hdfc('Spent Rs.14 On HDFC Bank Card 4444 At TEA On 2026-12-20:10:11:12.'), 'HDFC card 4444');
      // Cash comes from the account, whose number this message does not give.
      expect(hdfc('Withdrawn Rs.2000 From HDFC Bank Card x9999 At MG ROAD On 2026-12-20:10:11:12 Bal Rs.10000.00'), 'HDFC Bank');
      // Three digits are enough to know it.
      expect(take('JD-ICICIT-S', 'ICICI Bank Acct XX123 debited for Rs 85.00 on 20-Dec-26; SWIGGY credited. UPI:634512345674.'), 'ICICI Bank');
      expect(take('JD-ICICIT-S', 'ICICI Bank Account XX7123 credited:Rs. 60,000.00 on 20-Dec-26. Info NEFT-X. Available Balance is Rs. 80,000.00.'), 'ICICI Bank');
      expect(l.box('balances').keys, contains('ICICI Bank'));
    });
    test('the number of the other side is left alone', () {
      expect(numberIn('Rs.500 debited and credited to a/c XX8899 from your A/c XX1111'), '1111');
      expect(numberIn('Rs.500 credited to your A/c XX1111 from A/c XX8899'), '1111');
      expect(numberIn('Your EMI of Rs.15000 for HDFC Bank Loan A/c 1234 has been debited from A/c XX1111 on 05-12-26'), '1111');
      expect(numberIn('Rs.500 debited from your account on 20-12-2026'), '');
      expect(numberIn('Rs.500 spent using Debit Card XX1234'), '');
    });
    test('digits from statements count, and a renewed card can be joined to the old one', () {
      l.names({'more': {'accounts': [{'name': 'Kotak', 'last4': '1111'}, {'name': 'HDFC card', 'last4': '3333'}]}, 'cats': []});
      expect(hdfc('Spent Rs.13 On HDFC Bank Card 4444 At TEA On 2026-12-20:10:11:12.'), 'HDFC card 4444');
      l.joinAccount('HDFC card 4444', 'HDFC card', at);
      expect(l.entries.single['account'], 'HDFC card');
      expect(hdfc('Spent Rs.15 On HDFC Bank Card 4444 At TEA On 2026-12-21:10:11:12.'), 'HDFC card');
      expect(hdfc('Spent Rs.16 On HDFC Bank Card 3333 At TEA On 2026-12-21:10:11:12.'), 'HDFC card');
    });
    test('card payments in other currencies are kept with a guess in rupees, and meet their statement', () {
      (String, int, String) read(String body) {
        final r = parse(false, 'SMS', 'AX-ICICIB-S', body);
        return (r.foreign, r.paise, r.payee);
      }

      expect(read('USD 12.50 spent using ICICI Bank Card XX1234 on 20-Dec-26 on SOMESHOP.COM. Avl Limit: INR 1,23,456.00.'), ('USD 12.50', 120625, 'SOMESHOP'));
      expect(read(r'You have spent $20.00 on your ICICI Bank Card XX1234 at SOMESHOP on 20-Dec-26.').$1, 'USD 20.00');
      expect(read('ICICI Bank Card XX1234 was charged for 1,500 JPY at TOKYO TEA on 20-Dec-26.').$2, 90000);
      expect(read('Rs.1,150.00 spent on ICICI Bank Card XX1234 at SOMESHOP for USD 12.00 on 20-Dec-26').$1, '');
      hdfc('Spent USD 10 On HDFC Bank Card 3333 At SOMESHOP On 2026-12-20:10:11:12.');
      final e = l.entries.single;
      expect((e['fx'], e['paise'], e['account']), ('USD 10', 96500, 'HDFC card'));
      Json row(int paise) => {'rows': [['st-1', dayOf(dayNumber(dayAt(e['at'] as int)) + 2), 'HDFC card', 'SOMESHOP', -paise, 'Shopping']], 'used': []};
      expect(StatementIndex(row(93871)).match(l.entries), {e['id']: 'st-1'});
      expect(StatementIndex(row(80000)).match(l.entries), isEmpty);
      l.edit(e['id'] as String, {'paise': 93900}, false, at);
      expect((e['paise'], e['fxSure']), (93900, true));
    });
    test('one payment told with and without the number is one', () {
      hdfc('Sent Rs.10.00\nFrom HDFC Bank A/C *1111\nTo TEA\nOn 20/12/26\nRef 634512345671');
      final when = at += 3600000;
      takeIn(l, 'com.hdfc', true, 'HDFC Bank', 'Payment sent', '₹45 paid to CORNER CAFE from HDFC Bank', when);
      takeIn(l, 'sms', false, 'SMS', 'VM-HDFCBK-S', 'Rs.45.00 debited from HDFC Bank A/c XX2222 on 20-12-26 to CORNER CAFE', when + 5000);
      expect([for (final e in l.entries) e['account']], ['HDFC Bank', 'HDFC Bank 2222']);
    });
  });

  files.forEach((name, text) => test('file of $name', () {
    final s = fromTable(readCsv(text), '2026-12-27')!, card = name.endsWith('card');
    expect([for (final r in s.rows) (r.day, r.out, r.paise)], [('2026-12-20', true, 10000), ('2026-12-21', false, card ? 50000 : 5000)]);
    expect((s.doubts.length, s.card), (0, card));
  }));
}
