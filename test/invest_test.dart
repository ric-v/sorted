import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/currency.dart';
import 'package:sorted/core/finance_file.dart';
import 'package:sorted/core/fund_values.dart';
import 'package:sorted/core/holdings.dart';
import 'package:sorted/core/imports.dart';
import 'package:sorted/core/invest.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/savings.dart';
import 'package:sorted/core/statement.dart';
import 'package:sorted/core/tables.dart';
import 'package:sorted/device/statements.dart';

/// Reads made-up account statements and broker reports in the layouts that depositories, registrars and brokers use.
const today = '2026-12-27';

/// A page drawn with letters: each character is one cell of a grid. Two spaces are a gap between columns.
List<TextLine> page(String s) => [
  for (final (p, t) in s.split('\f').indexed)
    ...linesOf([
      for (final (y, l) in t.split('\n').indexed)
        for (var x = 0; x < l.length; x++)
          if (l[x] != ' ') (c: l.codeUnitAt(x), x0: x * 5.0, x1: x * 5.0 + 5, y0: 1000 - y * 11.0, y1: 1008 - y * 11.0),
    ], p + 1),
];
List<(String, String, double, double?, double)> own(Report? r) => [for (final h in r!.holdings) (h.name, h.asset, h.units, h.invested, h.value)];
Report? table(String s, {String file = ''}) => fromRows(readCsv(s), today, file: file);
Map<Gain, (double, double)> made(Report? r) {
  final o = <Gain, (double, double)>{};
  for (final x in r!.results) {
    final b = o[x.gain] ?? (0.0, 0.0);
    o[x.gain] = (double.parse((b.$1 + x.profit).toStringAsFixed(2)), double.parse((b.$2 + x.charges).toStringAsFixed(2)));
  }
  return o;
}

const nsdl = '''
NSDL Consolidated Account Statement
Statement for the period from 01-Nov-2026 to 30-Nov-2026
YOUR CONSOLIDATED PORTFOLIO VALUE  Rs. 3,43,300.50
NSDL Demat Account   EXAMPLE BROKING LIMITED  2 ISINs    2,60,000.00
Mutual Fund Folios   2 folios   58,300.50
\f
Holdings as on 30-Nov-2026
Equities (E)
Equity Shares
ISIN           Company Name                      Face Value    No. of      Market Price    Value in
Stock Symbol                                     in Rs.        Shares      in Rs.          Rs.
INE111A01014   RIVERSIDE INDUSTRIES LIMITED      10.00         100         2,500.00        2,50,000.00
RIVER.NSE
INE222B01019   HILLTOP FINANCE LIMITED EQUITY    1.00          50          200.00          10,000.00
HILLFIN.NSE    SHARES
Total                                                                                      2,60,000.00
Corporate Bonds (C)
INE333C07011   HILLTOP FINANCE LIMITED 9% NCD    1000.00       25          1,000.00        25,000.00
Total                                                                                      25,000.00
\f
Mutual Fund Folios (F)
ISIN           ISIN Description          Folio No.    No. of      Average Cost  Total Cost    Current NAV   Current Value  Unrealised     Annualised
UCC                                                   Units       Per Units                   per unit                     Profit/(Loss)  Return(%)
INF444D01AB1   RIVER FLEXI CAP FUND      12345678901  1,000.500   40.0000       40,020.00     50.0000       50,025.00      10,005.00      18.20
MF1234         DIRECT GROWTH
INF555E01CD5   HILL LIQUID FUND DIRECT   9988776655   82.755      95.0000       7,861.73      100.0000      8,275.50       413.77         6.10
MF9876         GROWTH
Total                                                                           47,881.73                   58,300.50      10,418.77
''';

const cdsl = '''
Central Depository Services (India) Limited
Consolidated Account Statement for the period from 01-10-2026 to 31-10-2026
Portfolio Value  Rs. 1,59,750.00
\f
DP Name : EXAMPLE BROKING LIMITED     BO ID : 1200000000000001
STATEMENT OF TRANSACTIONS FOR THE PERIOD FROM 01-10-2026 TO 31-10-2026
ISIN : INE111A01014   Riverside Industries   01-10-2026   Buy   90.000   10.000   0.000   100.000   1.00   100.00
HOLDING STATEMENT AS ON 31-10-2026
ISIN           Security                       Current Bal   Frozen Bal   Pledge Bal   Pledge Setup Bal   Free Bal   Market Price   Value
INE111A01014   RIVERSIDE INDUSTRIES           40.000        0.000        0.000        0.000              40.000     2,480.00       99,200.00
               LIMITED # EQUITY SHARES
INF666F01EF9   HILL ETF NIFTY 50              20.000        0.000        0.000        0.000              20.000     300.00         6,000.00
Portfolio Value `1,05,200.00
\f
MUTUAL FUND UNITS HELD AS ON 31-10-2026
Scheme Name                      ISIN            Folio No       ARN Code   Closing Bal  NAV       Cumulative       Valuation    Gross  Net   Profit      Return
                                                                          (Units)       (INR)     Amount Invested  (INR)        TER    TER   (INR)       (%)
101 - River Flexi Cap Fund       INF444D01AB1    12345678901    DIRECT     1,000.000    49.5000   40,000.00        49,500.00    0.70   0.60  9,500.00    23.75
- Direct Plan - Growth
202 - Hill Gold Fund - Direct    INF777G01GH1    5566778        DIRECT     50.500       100.0000  4,000.00         5,050.00     0.30   0.20  1,050.00    26.25
Grand Total                                                                                       44,000.00        54,550.00                 10,550.00   23.98
''';

const cams = '''
CAMSCASWS-12345
Consolidated Account Statement
01-Apr-2026 To 26-Dec-2026
Example Person
River Mutual Fund   22,000.00   26,400.00
Hill Mutual Fund   5,000.00   5,300.00
Total   27,000.00   31,700.00
River Mutual Fund
Folio No: 12345678 / 90      PAN: ABCDE1234F   KYC: OK  PAN: OK
Example Person
B123DG-River Flexi Cap Fund - Direct Plan - Growth (Non-Demat) - ISIN: INF444D01AB1(Advisor: DIRECT)      Registrar : CAMS
Nominee 1: Example Other   Nominee 2:   Nominee 3:
Opening Unit Balance: 0.000
05-Apr-2026   SIP Purchase - Instalment 1/60     11,000.00   275.000   40.0000   275.000
05-May-2026   SIP Purchase - Instalment 2/60     11,000.00   275.000   40.0000   550.000
Closing Unit Balance: 550.000   NAV on 24-Dec-2026: INR 48.0000   Total Cost Value: 22,000.00   Market Value on 24-Dec-2026: INR 26,400.00
Hill Mutual Fund
Folio No: 778899      PAN: ABCDE1234F   KYC: OK  PAN: OK
Example Person
HLDG-Hill Liquid Fund - Regular Plan - Daily IDCW - ISIN: INF555E01CD5
(Advisor: ARN-0001)     Registrar : KFINTECH
Opening Unit Balance: 50.000
Closing Unit Balance: 53.000   NAV on 25-Dec-2026: INR 100.0000   Total Cost Value: 5,000.00   Market Value on 25-Dec-2026: INR 5,300.00
G9-Hill Sold Out Fund - Direct Plan - Growth - ISIN: INF888H01IJ4(Advisor: DIRECT)      Registrar : KFINTECH
Opening Unit Balance: 10.000
Closing Unit Balance: 0.000   NAV on 25-Dec-2026: INR 10.0000   Total Cost Value: 0.00   Market Value on 25-Dec-2026: INR 0.00
''';

const summary = '''
KFINCASWS-9999
Consolidated Account Summary
As on 24-Dec-2026
Folio No.       ISIN           Scheme Name                                  Cost Value    Unit Balance  NAV Date      NAV        Market Value   Registrar
12345678/90     INF444D01AB1   B123DG-River Flexi Cap Fund - Direct Plan    22,000.00     550.000       24-Dec-2026   48.0000    26,400.00      CAMS
                               - Growth (Non-Demat)
12345999/90     INF444D01AB1   B123DG-River Flexi Cap Fund - Direct Plan    2,000.00      50.000        24-Dec-2026   48.0000    2,400.00       CAMS
778899          INF555E01CD5   HLDG-Hill Liquid Fund - Regular Plan         5,000.00      53.000        24-Dec-2026   100.0000   5,300.00       KFINTECH
Total                                                                       29,000.00                                            34,100.00
''';

void main() {
  test('NSDL statement', () {
    final r = fromCas(page(nsdl), today)!;
    expect(own(r), [
      ('Riverside Industries', shares, 100.0, null, 250000.0), ('Hilltop Finance', shares, 50.0, null, 10000.0), ('Hilltop Finance Limited 9% NCD', '', 25.0, null, 25000.0),
      ('River Flexi Cap Fund Direct Growth', funds, 1000.5, 40020.0, 50025.0), ('Hill Liquid Fund Direct Growth', funds, 82.755, 7861.73, 8275.5),
    ]);
    expect((r.source, r.day, r.checked), (cas, '2026-11-30', true));
  });

  test('CDSL statement leaves out the transactions', () {
    final r = fromCas(page(cdsl), today)!;
    expect([for (final h in r.holdings) (h.asset, h.type, h.units, h.invested, h.value)], [(shares, 'Share', 40.0, null, 99200.0), (shares, 'ETF', 20.0, null, 6000.0), (funds, 'Mutual fund', 1000.0, 40000.0, 49500.0), (funds, 'Mutual fund', 50.5, 4000.0, 5050.0)]);
    expect([for (final h in r.holdings) h.name], ['Riverside Industries', 'Hill ETF NIFTY 50', 'River Flexi Cap Fund - Growth', 'Hill Gold Fund']);
    expect((r.source, r.day, r.checked), (cas, '2026-10-31', true));
  });

  test('CAMS and KFintech statements, with and without transactions', () {
    final r = fromCas(page(cams), today)!;
    expect(own(r), [('River Flexi Cap Fund - Growth', funds, 550.0, 22000.0, 26400.0), ('Hill Liquid Fund - Regular Plan - Daily IDCW', funds, 53.0, 5000.0, 5300.0)]);
    expect((r.source, r.day, r.checked), (fundCas, '2026-12-26', true));
    final s = fromCas(page(summary), today)!;
    expect([for (final h in s.holdings) (h.isin, h.units, h.invested, h.value)], [('INF444D01AB1', 600.0, 24000.0, 28800.0), ('INF555E01CD5', 53.0, 5000.0, 5300.0)]);
    expect((s.source, s.day, s.checked), (fundCas, '2026-12-24', true));
  });

  test('a bank statement is no account statement of investments', () {
    expect(fromCas(page('State Bank of India\nAccount Statement\n01-09-2026  UPI  450.50  49,549.50'), today), null);
    expect(table('Txn Date,Description,Debit,Credit,Balance\n01/09/2026,UPI/MEERA,450.50,,49549.50'), null);
  });

  test('holdings of brokers', () {
    final kite = table('"Instrument","Qty.","Avg. cost","LTP","Invested","Cur. val","P&L","Net chg.","Day chg."\n"RIVER",100,2000.5,2500,200050,250000,49950,24.97,1.2\n"NIFTYBEES",10,250,300,2500,3000,500,20,0.1');
    expect(own(kite), [('RIVER', shares, 100.0, 200050.0, 250000.0), ('NIFTYBEES', shares, 10.0, 2500.0, 3000.0)]);
    expect((kite!.source, kite.yearSaid), ('Zerodha', false));
    final console = table('''
Client ID,AB1234,
Equity Holdings Statement as on 2026-12-24,,
Summary,,
Invested Value,"2,80,000.00",
Present Value,"3,25,000.00",
Symbol,ISIN,Sector,Quantity Available,Quantity Discrepant,Quantity Long Term,Quantity Pledged (Margin),Quantity Pledged (Loan),Average Price,Previous Closing Price,Unrealized P&L,Unrealized P&L Pct.
RIVER,INE111A01014,METALS,30,0,130,100,0,2000,2500,65000,25
HILLETF,INF666F01EF9,ETF,0,0,0,0,0,10,20,0,0
''');
    expect([for (final h in console!.holdings) (h.name, h.asset, h.units, h.invested, h.value, h.pledged, h.type)], [('RIVER', shares, 130.0, 260000.0, 325000.0, 250000.0, 'METALS')]);
    expect((console.source, console.day, console.checked), ('Zerodha', '2026-12-24', true));
    final groww = table('''
Name,Example Person
Unique Client Code,1234567890
Holdings statement for stocks as on 24-12-2026
Summary
Invested Value,20000
Closing Value,25000
Stock Name,ISIN,Quantity,Average buy price,Buy value,Closing price,Closing value,Unrealised P&L
RIVERSIDE INDUSTRIES LTD,INE111A01014,10,2000,20000,2500,25000,5000
''', file: 'Groww_Stocks_Holdings.xlsx');
    expect(own(groww), [('Riverside Industries', shares, 10.0, 20000.0, 25000.0)]);
    expect((groww!.source, groww.day, groww.checked), ('Groww', '2026-12-24', true));
    final mf = table('Scheme Name,AMC,Category,Sub-category,Folio No.,Source,Units,Invested Value,Current Value,Returns,XIRR\nRiver Flexi Cap Fund Direct Growth,River Mutual Fund,Equity,Flexi Cap,123/45,Groww,550.25,22000,26400,4400,18.2%');
    expect(own(mf), [('River Flexi Cap Fund Direct Growth', funds, 550.25, 22000.0, 26400.0)]);
    expect((mf!.source, mf.holdings.single.type), ('Groww', 'Equity'));
    final upstox = table('Scrip Name,ISIN,Total Qty,Avg. Price,LTP,Current Value,Overall P&L\nRIVER,INE111A01014,5,2000,2500,12500,2500');
    expect(own(upstox), [('RIVER', shares, 5.0, 10000.0, 12500.0)]);
    expect(upstox!.source, '');
    final icici = table('Stock Symbol,Company Name,ISIN Code,Qty,Average Cost Price,Current Market Price,% Change over prev close,Value At Cost,Value At Market Price,Unrealized Profit/Loss\nRIVIND,RIVERSIDE INDUSTRIES LTD,INE111A01014,5,2000,2500,0.4,10000,12500,2500', file: 'ICICIdirect_PortFolioEqtSummary.csv');
    expect(own(icici), [('RIVIND', shares, 5.0, 10000.0, 12500.0)]);
    expect(icici!.source, 'ICICI Direct');
  });

  test('Zerodha tax report: trades by kind and month, sums only once', () {
    final r = table('''
\u0001sheet,Tradewise Exits from 2026-04-01
Tradewise Exits from 2026-04-01 to 2026-12-24
Equity - Intraday
Symbol,ISIN,Entry Date,Exit Date,Quantity,Buy Value,Sell Value,Profit,Period of Holding,Fair Market Value,Taxable Profit,Turnover,Brokerage,Exchange Transaction Charges,STT
RIVER,INE111A01014,2026-05-04,2026-05-04,10,20000,20500,500,0,0,500,500,20,1,5
Equity - Short Term
Symbol,ISIN,Entry Date,Exit Date,Quantity,Buy Value,Sell Value,Profit,Period of Holding,Fair Market Value,Taxable Profit,Turnover,Brokerage,Exchange Transaction Charges,STT
HILL,INE222B01019,2026-04-10,2026-08-10,10,2000,1500,-500,122,0,-500,3500,0,0.5,3
Equity - Long Term
Symbol,ISIN,Entry Date,Exit Date,Quantity,Buy Value,Sell Value,Profit,Period of Holding,Fair Market Value,Taxable Profit,Turnover,Brokerage,Exchange Transaction Charges,STT
RIVER,INE111A01014,2024-04-10,2026-08-11,10,10000,24000,14000,853,0,14000,34000,0,1,24
Non Equity Long Term
Symbol,ISIN,Entry Date,Exit Date,Quantity,Buy Value,Sell Value,Profit
Mutual Funds
Symbol,ISIN,Entry Date,Exit Date,Quantity,Buy Value,Sell Value,Profit,Period of Holding,Fair Market Value,Taxable Profit,Turnover
River Flexi Cap Fund - Direct Plan,INF444D01AB1,2024-04-10,2026-09-11,10,400,500,100,884,0,100,900
F&O
Symbol,Entry Date,Exit Date,Quantity,Buy Value,Sell Value,Profit,Period of Holding,Turnover,Brokerage,Exchange Transaction Charges,STT
NIFTY2651424000CE,2026-05-05,2026-05-07,75,7500,9000,1500,2,1500,40,3,9
RIVER26JUNFUT,2026-06-05,2026-06-07,75,75000,74000,-1000,2,1000,40,3,9
Commodity
Symbol,Entry Date,Exit Date,Quantity,Buy Value,Sell Value,Profit,Period of Holding,Turnover,Brokerage,Exchange Transaction Charges,CTT
CRUDEOIL26JUN5000PE,2026-06-05,2026-06-07,100,1000,1200,200,2,200,40,1,1
\u0001sheet,Equity and Non Equity
Symbol,Quantity,Buy Value,Sell Value,Realized P&L
RIVER,20,30000,44500,14500
''');
    expect(made(r), {Gain.intraday: (500.0, 26.0), Gain.sharesShort: (-500.0, 3.5), Gain.sharesLong: (14000.0, 25.0), Gain.fundsLong: (100.0, 0.0), Gain.options: (1500.0, 52.0), Gain.futures: (-1000.0, 52.0), Gain.commodityOptions: (200.0, 42.0)});
    expect({for (final x in r!.results) (x.gain, x.year, x.month)}, contains((Gain.options, '2026-27', '2026-05')));
    expect((r.source, r.day, r.yearSaid), ('Zerodha', '2026-12-24', true));
  });

  test('profit reports without dates, and of other brokers', () {
    final z = table('''
Client ID,AB1234
P&L Statement for F&O from 2026-04-01 to 2026-12-24
Summary
Charges,120.5
Other Credit & Debit,0
Realized P&L,900
Unrealized P&L,0
Symbol,ISIN,Quantity,Buy Value,Sell Value,Realized P&L,Realized P&L Pct.,Previous Closing Price,Open Quantity,Open Quantity Type,Open Value,Unrealized P&L,Unrealized P&L Pct.
NIFTY26MAY24000PE,,75,3000,3900,900,30,0,0,,0,0,0
''', file: 'pnl-AB1234.xlsx');
    expect(made(z), {Gain.options: (900.0, 120.5)});
    expect((z!.checked, z.day, z.results.single.year, z.results.single.month), (true, '2026-12-24', '2026-27', ''));
    final g = table('''
Capital gains report (01-04-2025 - 31-03-2026)
Short Term trades
Stock name,ISIN,Quantity,Buy date,Buy price,Buy value,Sell date,Sell price,Sell value,Realised P&L,Remark
HILLTOP FINANCE LTD,INE222B01019,10,01-04-2025,200,2000,01-07-2025,250,2500,500,
Long Term trades
Stock name,ISIN,Quantity,Buy date,Buy price,Buy value,Sell date,Sell price,Sell value,Realised P&L,Remark
RIVERSIDE INDUSTRIES LTD,INE111A01014,1,01-04-2020,1000,1000,02-07-2025,2500,2500,1500,
Unrealised trades
Stock name,ISIN,Quantity,Buy date,Buy price,Buy value,Closing date,Closing price,Closing value,Unrealised P&L,Remark
RIVERSIDE INDUSTRIES LTD,INE111A01014,1,01-04-2020,1000,1000,31-03-2026,2500,2500,1500,
''', file: 'Stocks_Capital_Gains_Report.xlsx');
    expect(made(g), {Gain.sharesShort: (500.0, 0.0), Gain.sharesLong: (1500.0, 0.0)});
    expect({for (final x in g!.results) x.year}, {'2025-26'});
    final m = table('''
Scheme Name,Scheme Code,Category,Folio Number,Matched Quantity,Purchase Date,Purchase Price,Redeem Date,Redeem Price,Grandfathered NAV,Short Term-Capital Gain,Long Term-Capital Gain
River Flexi Cap Fund Direct Growth,1234,Equity,123/45,10,01 Apr 2025,40,05 Jun 2026,50,0,0,100
Hill Liquid Fund Direct Growth,2345,Debt,123/46,10,01 Apr 2026,100,05 Jun 2026,102,0,20,0
''');
    expect(made(m), {Gain.fundsLong: (100.0, 0.0), Gain.debtShort: (20.0, 0.0)});
  });

  const pack = '''
\u0001sheet,LTCG
Client Name:,Example Person
Tax Year:,2026-27
Asset Class,Account Coverage Scope,Data Current As Of,Action Required
Mutual Funds,All Brokers,24/12/2026,None
US Stocks,INDmoney Only,25/12/2026,None
Asset - Wise Break - Up
Asset Category,Taxable Gains/Losses
Equity
- Indian Stocks,0
- Mutual Funds,1000
Non-Equity (Others)
- US Stocks,0
Total,1000
\u0001sheet,STCG
Asset - Wise Break - Up
Equity
- Mutual Funds,-50
Non-Equity (Others)
- US Stocks,200
- Mutual Funds,30
Total,180
\u0001sheet,Dividend
Indian Stocks,10,Schedule OS
US Stocks,5,Schedule OS
Total,15
Dividends From US Stocks
Name of the company,Date Received,Rate,Dollars,INR,Dollars,INR,Broker Name
Total,0.1,5,0.02,1
\u0001sheet,Schedule FA
Country Name,Country Code,Name of the entity,Nature of entity,Initial value of investment,Closing Balance,Broker Name
United States of America,840,Example Corp Class A,Company,900,1200,Alpaca
United States of America,840,Example Corp Class A,Company,100,150,Alpaca
United States of America,840,Sold Corp,Company,100,0,Alpaca
''';
  test('a tax report with a sheet for each kind of income', () {
    final r = table(pack)!;
    expect(made(r).map((k, v) => MapEntry(k, v.$1)), {Gain.fundsLong: 1000, Gain.fundsShort: -50, Gain.usShort: 200, Gain.debtShort: 30, Gain.dividends: 10, Gain.usDividends: 5, Gain.foreignTax: 1});
    expect(own(r), [('Example Corp Class A', usShares, 0.0, 1000.0, 1350.0)]);
    expect((r.source, r.day, r.checked, r.allFunds), ('INDmoney', '2026-12-25', true, true));
  });

  test('reports in dollars become rupees, with a rate that can be changed', () {
    final r = table(r'Symbol,Quantity,Average Price ($),Current Price ($),Current Value ($)' '\nABCD,2,10,12,24', file: 'vested holdings.csv')!;
    expect(own(r), [('ABCD', usShares, 2.0, 20 * dollarRate, 24 * dollarRate)]);
    expect((r.rate, r.source), (dollarRate, 'Vested'));
    expect(own(r.at(100)), [('ABCD', usShares, 2.0, 2000.0, 2400.0)]);
    expect(own(r.at(100).at(50)), [('ABCD', usShares, 2.0, 1000.0, 1200.0)]);
    // A statement with a word in front of each row, and the currency in a column.
    final b = table('Statement,Data,BrokerName,Interactive Brokers LLC\nOpen Positions,Header,DataDiscriminator,Asset Category,Currency,Symbol,Quantity,Mult,Cost Price,Cost Basis,Close Price,Value,Unrealized P/L,Code\nOpen Positions,Data,Summary,Stocks,USD,ABCD,10,1,100,1000,110,1100,100,\nOpen Positions,Total,,Stocks,USD,,,,,1000,,1100,100,')!;
    expect(own(b.at(100)), [('ABCD', usShares, 10.0, 100000.0, 110000.0)]);
    expect(b.source, 'Interactive Brokers');
    // Long term is two years for shares listed abroad.
    final p = table(r'Symbol,Purchase Date,Sale Date,Quantity,Purchase Value ($),Sale Value ($),Profit ($)' '\nABCD,2025-01-10,2026-05-05,1,100,150,50\nEFGH,2023-01-10,2026-05-05,1,100,130,30')!;
    expect(made(p.at(100)).map((k, v) => MapEntry(k, v.$1)), {Gain.usShort: 5000, Gain.usLong: 3000});
  });

  test('crypto: what you hold, and gains apart from losses', () {
    final h = table('Coin,Quantity,Avg Buy Price,Current Price,Current Value\nBitcoin,0.01,5000000,6000000,60000\nEther,1.5,200000,180000,270000', file: 'coindcx_portfolio.csv')!;
    expect(h.source, 'CoinDCX');
    expect(own(h), [('Bitcoin', crypto, .01, 50000.0, 60000.0), ('Ether', crypto, 1.5, 300000.0, 270000.0)]);
    final g = table('Crypto Name,Date of Acquisition,Date of Transfer,Cost of Acquisition,Consideration Received,Income from Transfer of VDA\nBitcoin,05/04/2026,05/05/2026,1000,1500,500\nEther,05/04/2026,06/05/2026,1000,700,-300')!;
    expect(made(g).map((k, v) => MapEntry(k, v.$1)), {Gain.crypto: 500, Gain.cryptoLoss: -300});
  });

  test('fund values from the list of AMFI, by its headings', () {
    const now = 'Scheme Code;ISIN Div Payout/ ISIN Growth;ISIN Div Reinvestment;Scheme Name;Plan;Option;Net Asset Value;Date\r\n\r\nOpen Ended Schemes(Equity)\r\n1;INF444D01AB1;-;River Fund;Direct Plan;Growth;55.5;24-Dec-2026\r\n2;INF000A01AA1;INF555E01CD5;Hill Fund;Regular Plan;IDCW;N.A.;24-Dec-2026\r\n';
    const before = 'Scheme Code;ISIN Div Payout/ ISIN Growth;ISIN Div Reinvestment;Scheme Name;Net Asset Value;Date\n2;INF000A01AA1;INF555E01CD5;Hill Fund;101.25;23-Dec-2026\n';
    expect(fundValues(now, {'INF444D01AB1', 'INF555E01CD5'}), {'INF444D01AB1': [55.5, '2026-12-24']});
    expect(fundValues(before, {'INF444D01AB1', 'INF555E01CD5'}), {'INF555E01CD5': [101.25, '2026-12-23']});
    final h = {'isin': 'INF444D01AB1', 'units': 10, 'value': 500, 'as_of': '2026-11-30', 'invested': 400};
    expect(atValue(h, {'INF444D01AB1': [55.5, '2026-12-24']})['value'], 555);
    // An older value than the report's, or a holding without units, changes nothing.
    expect(atValue(h, {'INF444D01AB1': [55.5, '2026-11-30']}), h);
    expect(atValue({...h, 'units': 0}, {'INF444D01AB1': [55.5, '2026-12-24']})['value'], 500);
  });

  test('EPF passbook', () {
    const top = 'EMPLOYEES PROVIDENT FUND ORGANISATION\nMember Passbook\nEstablishment ID/Name  XXABC0012345000 / ACME WIDGETS PRIVATE LIMITED\nMember ID/Name  XXABC00123450000012345 / ASHA RAO\n';
    const year = 'Wage Month   Date   Type   Particulars   Employee Share   Employer Share   Pension Contribution\nOB Int. Updated upto 31/03/2025          1,00,000      40,000      15,000\nApr-2025     12-05-2025   CR   Cont. For Due-Month 052025     5,000     3,750     1,250\nMay-2025     12-06-2025   CR   Cont. For Due-Month 062025     5,000     3,750     1,250\nTotal Contributions for the year [ 2025 ]     10,000     7,500     2,500\nTotal Transfer-Ins/VDRs for the year [ 2025 ]    0    0    0\nTotal Withdrawals for the year [ 2025 ]    0    0    0\nInt. Updated upto 31/03/2026     8,500     3,500     0\n';
    final done = fromSavings(page('$top${year}Closing Balance as on 31/03/2026     1,18,500     51,000     17,500'), today)!;
    expect((done.source, done.day, done.checked), (epf, '2026-03-31', true));
    expect(own(done), [('EPF, Acme Widgets Private', retirement, 0.0, null, 169500.0)]);
    // The current year has no closing line.
    expect(fromSavings(page('$top$year'), today)!.value, 169500);
  });

  test('NPS statement', () {
    final r = fromSavings(page("""NATIONAL PENSION SYSTEM TRUST
PRAN  110000000000
Value of your Holdings   No of            Total            Total         Total Notional   Return
as on 30-Nov-2026        Contributions    Contribution     Withdrawal    Gain/Loss        (XIRR)
1,50,000.00              12               1,20,000.00      0.00          30,000.00        9.50%
Scheme wise                                      Total Units     Latest NAV    Value
EXAMPLE PENSION FUND SCHEME E - TIER I           2,000.0000      50.0000       1,00,000.00
EXAMPLE PENSION FUND SCHEME C - TIER I           1,250.0000      40.0000       50,000.00"""), today)!;
    expect((r.source, r.day, r.checked), (nps, '2026-11-30', true));
    expect(own(r), [('NPS', retirement, 0.0, 120000.0, 150000.0)]);
  });

  test('AIS: interest and dividends, each once', () {
    final r = fromSavings(page("""Annual Information Statement (AIS)
Financial Year 2025-26   Assessment Year 2026-27
SR. NO.   INFORMATION CODE    INFORMATION DESCRIPTION             INFORMATION SOURCE            COUNT    AMOUNT
1         TDS-194             Dividend received (Section 194)     ACME LIMITED (XXXA00000A)     1        6,000
2         SFT-015             Dividend income (SFT-015)           ACME LIMITED (XXXA00000A)     1        6,000
3         SFT-015             Dividend income (SFT-015)           BOLT LIMITED (XXXB00000A)     1        500
4         SFT-016(SB)         Interest income from savings bank   STATE BANK (XXXS00000A)       1        1,234
5         SFT-018(Pur)        Purchase of mutual funds            EXAMPLE RTA (XXXM00000A)      9        90,000"""), today)!;
    expect((r.source, r.day), (ais, '2026-03-31'));
    expect(made(r).map((k, v) => MapEntry(k, v.$1)), {Gain.dividends: 6500, Gain.interest: 1234});
  });

  test('a locked PDF account statement', () async {
    final b = File('test/statements/cas.pdf').readAsBytesSync();
    await expectLater(readFile(b, 'WRONG', today), throwsA(isA<StatementProblem>().having((e) => e.locked, 'locked', true)));
    final r = (await readFile(b, 'ABCDE1234F', today)).report!;
    expect([for (final h in r.holdings) (h.name, h.units, h.value)], [for (final h in fromCas(page(nsdl), today)!.holdings) (h.name, h.units, h.value)]);
    expect(r.checked, true);
  });

  group('adding', () {
    final l = Ledger();
    var clock = DateTime(2026, 12, 27, 12).millisecondsSinceEpoch;
    late String f;
    late Import last;
    setUp(() => f = newFile(File('docs/format.json').readAsStringSync()));
    Json now() => jsonDecode(f) as Json;
    void add(Report r, [String source = '', String year = '']) {
      last = investOf(f, r, source.isEmpty ? r.source : source, clock += 5000, year: year);
      f = mergeFile(f, last.part, l, clock) ?? f;
    }

    void undo() => f = mergeFile(f, undoAt(last, clock), l, clock) ?? f;
    List<(String, num, num, num, bool)> held() => [for (final h in (now()['holdings'] as List).cast<Json>()) (str(h, 'group'), h['units'] as num, h['invested'] as num, h['value'] as num, h['cost_known'] != false)];
    Report broker(int units, String day, {int price = 2500}) => table('Holdings as on $day,,\nStock Name,ISIN,Quantity,Average buy price,Buy value,Closing price,Closing value\nRIVERSIDE INDUSTRIES LTD,INE111A01014,$units,2000,${units * 2000},$price,${units * price}')!;

    test('what stands in the account statement and at a broker counts once', () {
      add(fromCas(page(nsdl), today)!);
      expect(held().first, ('Indian shares and ETFs (CAS)', 100, 250000, 250000, false));
      final before = f;
      // 60 of the 100 are at one broker, 40 at another.
      add(broker(60, '2026-12-20'), 'Groww');
      expect(held().first, ('Indian shares and ETFs (CAS)', 40, 100000, 100000, false));
      expect(held().last, ('Indian shares and ETFs (Groww)', 60, 120000, 150000, true));
      // The same report again, with fewer shares, changes nothing else.
      add(broker(50, '2026-12-21'), 'Groww');
      expect(held().first, ('Indian shares and ETFs (CAS)', 50, 125000, 125000, false));
      add(broker(50, '2026-12-21'), 'Upstox');
      expect([for (final h in held()) (h.$1, h.$2)].where((h) => h.$2 == 50), [('Indian shares and ETFs (CAS)', 50), ('Indian shares and ETFs (Groww)', 50), ('Indian shares and ETFs (Upstox)', 50)]);
      undo();
      expect(held().length, 6);
      expect(before, isNot(f));
    });

    test('undo brings back what was there', () {
      final empty = {for (final k in investSections) k: now()[k]};
      add(fromCas(page(cams), today)!);
      expect(held().length, 2);
      undo();
      expect({for (final k in investSections) k: now()[k]}, empty);
    });

    test('a newer account statement replaces older reports and keeps what was paid', () {
      add(broker(100, '2026-11-20'), 'Groww');
      add(fromCas(page(nsdl), today)!);
      expect(held().where((h) => h.$1.startsWith('Indian')), [('Indian shares and ETFs (CAS)', 100, 200000, 250000, true), ('Indian shares and ETFs (CAS)', 50, 10000, 10000, false)]);
      expect(now()['holdings_as_of'], contains('Indian shares and ETFs (CAS): 2026-11-30'));
      // The funds of a registrar's statement replace the same funds, and leave the shares.
      add(fromCas(page(cams), today)!);
      expect([for (final h in held()) h.$1], ['Indian shares and ETFs (CAS)', 'Indian shares and ETFs (CAS)', 'Bonds and others (CAS)', 'Mutual funds (Fund CAS)', 'Mutual funds (Fund CAS)']);
      expect({for (final h in (now()['holdings_history'] as List).cast<Json>()) (h['date'], h['source'])}, {('2026-11-20', 'Groww'), ('2026-11-30', 'CAS'), ('2026-12-26', 'Fund CAS')});
    });

    test('profits by year, month and kind of tax, replaced when they come again', () {
      const head = 'Symbol,Entry Date,Exit Date,Quantity,Buy Value,Sell Value,Profit,Brokerage\n';
      Report r(int v) => table('F&O\n${head}NIFTY2651424000CE,2026-05-05,2026-05-07,75,7500,${7500 + v},$v,40\nNIFTY26JUN24000PE,2026-06-05,2026-06-07,75,7500,7000,-500,40')!;
      add(r(1500), 'Groww');
      add(r(1600), 'Groww');
      add(r(100), 'Upstox');
      final g = now();
      expect([for (final x in (g['realised_results'] as List).cast<Json>()) (x['item'], x['source'], (x['by_year'] as Json)['2026-27'])], [('Stock and index options', 'Groww', 1100), ('Charges and taxes', 'Groww', -80), ('Stock and index options', 'Upstox', -400), ('Charges and taxes', 'Upstox', -80)]);
      expect([for (final x in (g['trading_months'] as List).cast<Json>()) (x['month'], x['net'], x['source'])], [('2026-05', 1560, 'Groww'), ('2026-05', 60, 'Upstox'), ('2026-06', -540, 'Groww'), ('2026-06', -540, 'Upstox')]);
      final t = (g['tax_years'] as List).cast<Json>().single;
      expect((t['year'], [for (final i in (t['items'] as List).cast<Json>()) (i['kind'], i['amount'])].toString()), ('2026-27', '[(fno, 1020), (fno, -480)]'));
    });

    test('funds that a tax report has for all brokers count once, in either order', () {
      final z = table('Scheme Name,Category,Folio Number,Matched Quantity,Purchase Date,Redeem Date,Short Term-Capital Gain,Long Term-Capital Gain\nRiver Fund,Equity,1/2,10,01 Apr 2025,05 Jun 2026,0,400')!, p = table(pack)!, first = f;
      List<String> sums() => [for (final i in ((now()['tax_years'] as List).single as Json)['items'] as List) if ((i as Json)['name'] == 'Mutual funds') '${i['source']} ${i['kind']} ${i['amount']}']..sort();
      add(z, 'Groww');
      expect(sums(), ['Groww equity_long_term 400']);
      add(p);
      final want = ['INDmoney equity_long_term 1000', 'INDmoney equity_short_term -50', 'INDmoney other_short_term 30'];
      expect(sums(), want);
      expect([for (final x in (now()['realised_results'] as List).cast<Json>()) if (x['group'] == 'Mutual funds') (x['source'], (x['by_year'] as Json)['2026-27'])], [('INDmoney', 980)]);
      f = first;
      add(p);
      add(z, 'Groww');
      expect(sums(), want);
      expect([for (final x in (now()['realised_results'] as List).cast<Json>()) if (x['group'] == 'Mutual funds') (x['source'], (x['by_year'] as Json)['2026-27'])], [('INDmoney', 980)]);
      // An older report of the same place does not bring old holdings back.
      add(Report(source: 'INDmoney', day: '2026-03-31', holdings: [Holding('Old Corp', asset: usShares, units: 0, invested: 1, value: 1)]));
      expect(((now()['holdings'] as List).single as Json)['name'], 'Example Corp Class A');
    });

    test('savings outside of a broker stay when an account statement comes, and passbooks are kept by employer', () {
      Report book(String who, String day, double v) => Report(source: epf, day: day, holdings: [Holding(who, type: 'Provident fund', asset: retirement, units: 0, value: v)]);
      add(book('EPF, Acme', '2026-03-31', 100));
      add(book('EPF, Bolt', '2025-03-31', 50));
      add(Report(source: 'CoinDCX', day: '2026-12-01', holdings: [Holding('Bitcoin', type: 'Crypto', asset: crypto, units: 1, value: 5)]));
      add(fromCas(page(nsdl), today)!);
      add(book('EPF, Acme', '2025-03-31', 70));
      add(book('EPF, Bolt', '2026-03-31', 60));
      expect({for (final h in (now()['holdings'] as List).cast<Json>()) if (h['asset'] == retirement || h['asset'] == crypto) h['name']: h['value']}, {'EPF, Acme': 100, 'EPF, Bolt': 60, 'Bitcoin': 5});
    });

    test('dividends that the tax office lists count once, in either order', () {
      final first = f, a = Report(source: ais, day: '2026-12-01', results: [Result(Gain.dividends, '2026-27', '')..profit = 900, Result(Gain.interest, '2026-27', '')..profit = 70]), z = Report(source: 'Zerodha', day: '2026-12-01', results: [Result(Gain.dividends, '2026-27', '')..profit = 400]);
      List<String> items() => [for (final i in ((now()['tax_years'] as List).single as Json)['items'] as List) '${(i as Json)['source']} ${i['kind']} ${i['amount']}']..sort();
      add(z);
      add(a);
      expect(items(), ['AIS dividends 900', 'AIS interest 70']);
      f = first;
      add(a);
      add(z);
      expect(items(), ['AIS dividends 900', 'AIS interest 70']);
      expect([for (final x in (now()['realised_results'] as List).cast<Json>()) (x['source'], (x['by_year'] as Json)['2026-27'])], [('AIS', 900)]);
    });

    test('they go along into another file, unless that has newer ones', () {
      add(fromCas(page(nsdl), today)!);
      final mine = importedIn(f)!, other = newFile(File('docs/format.json').readAsStringSync());
      expect(((jsonDecode(mergeFile(other, mine, Ledger(), clock)!) as Json)['holdings'] as List).length, 5);
      final newer = (jsonDecode(other) as Json)..['holdings'] = [{'group': 'Mutual funds (X)', 'name': 'Y', 'type': '', 'invested': 1, 'value': 1, 'as_of': '2026-12-01'}];
      expect(((jsonDecode(mergeFile(jsonEncode(newer), mine, Ledger(), clock) ?? jsonEncode(newer)) as Json)['holdings'] as List).length, 1);
    });
  });

  group('a tradebook is not what you own', () {
    const equity = 'Symbol,ISIN,Trade Date,Exchange,Segment,Series,Trade Type,Auction,Quantity,Price,Trade ID,Order ID,Order Execution Time\n'
        'RIVER,INE111A01014,2026-04-21,NSE,EQ,EQ,buy,false,100,2500,1,11,2026-04-21T11:52:22\nRIVER,INE111A01014,2026-04-22,NSE,EQ,EQ,sell,false,100,2510,2,12,2026-04-22T11:52:22\nHILLFIN,INE222B01019,2026-04-25,NSE,EQ,EQ,buy,false,50,200,3,13,2026-04-25T09:15:42\n';
    const futures = 'symbol,isin,trade_date,exchange,segment,series,trade_type,auction,quantity,price,trade_id,order_id,order_execution_time,expiry_date\nRIVER26APRFUT,,2026-04-01,NSE,FO,,sell,false,300.000000,2284.550000,1,11,2026-04-01T09:39:41,2026-04-24\n';
    test('Zerodha, shares and F&O', () {
      for (final s in [equity, futures]) {
        expect(() => table(s, file: 'tradebook-AB1234-EQ.csv'), throwsA(tradebook));
      }
    });
    test('another broker', () => expect(() => table('Scrip Name,Order Date,Buy/Sell,Qty,Rate,Price,Trade No\nRiverside,01-04-2026,B,10,2500,2500,77\n'), throwsA(tradebook)));
    test('holdings stay holdings', () => expect(own(table('Symbol,ISIN,Quantity Available,Average Price,Previous Closing Price\nRIVER,INE111A01014,10,2000,2500\n')), [('RIVER', shares, 10.0, 20000.0, 25000.0)]));
    test('one that was added comes out again, and the earlier report comes back', () {
      Json row(String n, String a, double v, {bool cost = false}) => {'group': 'x (Zerodha)', 'name': n, 'units': 10, 'latest_price': v / 10, 'invested': v, if (!cost) 'cost_known': false, 'value': v, 'asset': a, 'as_of': '2026-12-27', 'source': 'Zerodha'};
      final wrong = [row('A', shares, 900000), row('B', shares, 800000), row('C', funds, 700000)], us = {...row('D', usShares, 5000), 'value': 5000, 'source': 'INDmoney'};
      final f = {
        'format': 'personal-finance', 'version': 1, 'transactions': <dynamic>[], 'accounts': <dynamic>[], 'categories': <dynamic>[],
        'holdings': [...wrong, us],
        'holdings_history': [
          {'date': '2026-11-30', 'asset': shares, 'name': 'A', 'invested': 1000, 'value': 1200},
          for (final h in wrong) {'date': '2026-12-27', 'asset': h['asset'], 'name': h['name'], 'invested': h['value'], 'value': h['value'], 'source': 'Zerodha'},
        ],
      };
      expect(tradesOf((f['holdings'] as List).cast<Json>()), {'Zerodha'});
      final x = withoutTrades(jsonEncode(f), 1798000000000), s = (jsonDecode(x.part) as Json)['sections'] as Json, left = (s['holdings'] as List).cast<Json>();
      expect(x.added, 3);
      expect([for (final h in left) (h['name'], h['value'], h['as_of'])], [('D', 5000, '2026-12-27'), ('A', 1200, '2026-11-30')]);
      expect(s['holdings_history'], hasLength(1));
      expect(tradesOf(left), isEmpty);
      expect(((jsonDecode(x.undo) as Json)['sections'] as Json)['holdings'], hasLength(4));
      expect(tradesOf([for (final h in wrong) {...h}..remove('cost_known')]), isEmpty, reason: 'a report that says what was paid is none');
    });
  });
}
