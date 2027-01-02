import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/book.dart';
import 'package:sorted/core/ais.dart';
import 'package:sorted/core/categories.dart' show taxes;
import 'package:sorted/core/json.dart';
import 'package:sorted/device/pdf.dart';
import 'package:sorted/pack.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/say.dart';
import 'package:sorted/sheets/tax.dart';
import 'package:sorted/tax.dart';
import 'package:sorted/ui.dart';

import 'fake_device.dart';
import 'invest_test.dart' show page;
import 'shots_test.dart' show loadFonts, shot, start;

Finder inSheet(int i) => find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField)).at(i);
int _n = 0;
int _at(String day) => DateTime.parse('$day 10:00').millisecondsSinceEpoch;
Json pay(String day, num amount, String payee, String category, {String account = 'SBI'}) =>
    {'id': (++_n).toRadixString(16).padLeft(6, '0'), 'at': _at(day), 'paise': (amount.abs() * 100).round(), 'out': amount > 0, 'payee': payee, 'account': account, 'category': category, 'status': 'ok', 'spending': amount > 0, 'text': payee, 'updated': _at(day)};

/// The made-up person of the drawings, on 2 January 2027.
const items = [('fno', 60000), ('equity_short_term', 24000), ('equity_long_term', 38000), ('dividends', 2300)];
List<Json> get year => [
  for (var m = 4; m <= 12; m++) ...[pay('2026-${two(m)}-28', -98000, 'Example Employer', 'Salary'), pay('2026-${two(m)}-03', 20000, 'R Example', 'Rent')],
  pay('2026-06-30', -2100, 'Interest', 'Interest'), pay('2026-09-30', -2000, 'Interest', 'Interest'), pay('2026-12-31', -2100, 'Interest', 'Interest', account: 'Axis Bank'),
  pay('2026-06-14', 2400, 'Income Tax Department', taxes), pay('2026-09-13', 4700, 'Income Tax Department', taxes), pay('2026-12-12', 4900, 'Income Tax Department', taxes),
  pay('2026-07-20', 3000, 'Income Tax Department', taxes),
  pay('2026-08-04', 18000, 'Star Health Insurance', 'Insurance'), pay('2026-05-10', 50000, 'PPF deposit', 'Investment'),
];
Json more([List<(String, num)> gains = items, String through = '2026-12-31', String source = 'Zerodha']) => {
  'tax_years': [{'year': '2026-27', 'through': through, 'items': [for (final (k, v) in gains) {'kind': k, 'name': k, 'amount': v, 'source': source}], 'missing': <dynamic>[]}],
  'holdings': <dynamic>[], 'accounts': <dynamic>[],
};
Json prefsOf(Map<String, dynamic> p) => {for (final e in p.entries) e.key: {'value': e.value, 'ut': 1}};
TaxYear of({String today = '2027-01-02', Map<String, dynamic> prefs = const {}, List<Json>? entries, Json? file}) =>
    TaxYear(Book({'now': _at(today), 'entries': entries ?? year, 'prefs': prefsOf({'taxSalary:2026-27': 1440000, ...prefs})}, {'rows': <dynamic>[], 'more': file ?? more()}));

const aisText = """Annual Information Statement (AIS)
Financial Year 2026-27   Assessment Year 2027-28
Part B1 Information relating to tax deducted or collected at source
SR. NO.   INFORMATION CODE    INFORMATION DESCRIPTION             INFORMATION SOURCE            COUNT    AMOUNT
1         TDS-392             Salary received (Section 392)       EXAMPLE EMPLOYER PVT LTD (XXXE00000A)     12        14,40,000
SR. NO.   QUARTER            DATE OF PAYMENT/CREDIT    AMOUNT PAID/CREDITED    TDS DEDUCTED    TDS DEPOSITED    STATUS
1         Q1(Apr-Jun)        30/06/2026                3,60,000                22,000          22,000           Active
2         Q2(Jul-Sep)        30/09/2026                3,60,000                22,000          22,000           Active
3         Q2(Jul-Sep)        30/09/2026                9,99,999                99,999          99,999           Inactive
Part B2 SFT information
1         SFT-015             Dividend income (SFT-015)           ACME LIMITED (XXXA00000A)     1        2,300
2         SFT-016(SB)         Interest income from savings bank   STATE BANK OF INDIA (XXXS00000A)       1        4,100
3         SFT-016(SB)         Interest income from savings bank   AXIS BANK LIMITED (XXXX00000A)       1        2,100
4         SFT-016(TD)         Interest income from term deposit   AXIS BANK LIMITED (XXXX00000A)       1        2,200
5         SFT-017             Sale of securities and units of mutual fund   EXAMPLE DEPOSITORY (XXXD00000A)       4        3,12,400
Part B3 Information regarding payment of taxes
SR. NO.   FINANCIAL YEAR    MAJOR HEAD           MINOR HEAD           TAX       SURCHARGE    CESS    OTHERS    TOTAL    BSR CODE    DATE OF DEPOSIT
1         2026-27           Income Tax (0021)    Advance Tax (100)    2,308     0            92      0         2,400    0123456     14/06/2026
2         2026-27           Income Tax (0021)    Advance Tax (100)    9,231     0            369     0         9,600    0123456     12/12/2026""";

/// What stays English on a screen, by the words that Hindi has for it.
Set<String> left(WidgetTester t) => {for (final w in t.widgetList<Txt>(find.byType(Txt))) if (w.text.length > 3 && RegExp('[A-Za-z]{3}').hasMatch(w.text) && say(w.text) == w.text) w.text};

void main() {
  tearDown(() => speak('en'));
  setUpAll(loadFonts);
  setUp(Fold.open.clear);

  group('the tax year', () {
    test('what the file calls missing is not repeated once it is here', () {
      final f = more();
      ((f['tax_years'] as List).first as Map)['missing'] = ['Payslip or Form 16: the yearly package', 'Bank interest', 'Results of another broker'];
      expect(of(file: f).missing, ['Payslip or Form 16: the yearly package', 'Results of another broker']);
      expect(of(file: f, entries: [], prefs: {'taxPaper:2026-27': {'salary': 1440000, 'tds': 88140}}).missing, ['Bank interest', 'Results of another broker']);
    });

    test('what comes off the salary, and what is left', () {
      final t = of();
      // 14,40,000 less 75,000 is 13,65,000: 20,000, 40,000 and 24,750, with 4% on top.
      expect(t.onSalary.round(), 88140);
      expect(t.tax.newRegime.round(), 103818);
      expect(t.paidMonths, 9);
      expect(t.taken.amount, closeTo(t.onSalary * .75, .01));
      expect(t.taken.guess, true);
      expect(t.comes, closeTo(t.onSalary * .25, .01));
      expect(t.paid, 12000);
      expect(t.taken.amount + t.comes + t.paid + t.left, closeTo(t.total, .01));
      expect(t.trades, true);
      expect(t.returnDay, '2027-08-31');
    });
    test('a payment in July is for the year before, until you say otherwise', () {
      final t = of(), july = t.payments.firstWhere((p) => p.day == '2026-07-20');
      expect(july.counts, false);
      expect(of(prefs: {'taxOther:2026-27': {july.id: true}}).paid, 12000);
      final same = year, id = same.firstWhere((e) => e['paise'] == 300000)['id'];
      expect(of(entries: same, prefs: {'taxOther:2026-27': {id: true}}).paid, 15000);
    });
    test('advance tax: each date by what was paid until then', () {
      final t = of();
      expect([for (final d in t.dues) d.state], [Due.enough, Due.enough, Due.enough, Due.next]);
      final less = of(entries: [for (final e in year) if (e['paise'] != 490000) e]);
      expect(less.dues[2].state, Due.little);
      expect(t.dues.last.need, closeTo(t.extra, .01));
      expect(t.due!.day, '2027-03-15');
      expect(t.due!.amount, closeTo(t.left, .01));
      final early = of(today: '2026-08-20', entries: [for (final e in year) if (whole(e, 'at') < _at('2026-08-20')) e]);
      expect([for (final d in early.dues) d.state], [Due.enough, Due.next, Due.later, Due.later]);
      expect(early.due!.day, '2026-09-15');
      // After the last date it is still advance tax until the end of the month, and then it goes with the return.
      expect(of(today: '2027-03-20').due!.day, '2027-03-31');
      expect((of(today: '2027-06-02').due, of(today: '2027-06-02').isOver), (null, true));
    });
    test('below ten thousand there is no advance tax, and too much comes back', () {
      final t = of(file: more([('fno', 20000)]));
      expect((t.needsAdvance, t.due), (false, null));
      expect(t.back, greaterThan(0));
    });
    test('the same payment typed and seen counts once', () {
      final t = of(prefs: {'taxPaid:2026-27': [{'id': 'a', 'day': '2026-12-12', 'amount': 4900}, {'id': 'b', 'day': '2026-12-30', 'amount': 1000}]});
      expect(t.paid, 13000);
    });
    test('the certificate and a payslip come before the guess', () {
      expect(of(prefs: {'taxTaken:2026-27': {'amount': 60000, 'months': 8}}).taken.amount, closeTo(60000 + 88140 / 12, 1));
      final t = of(today: '2027-06-20', prefs: {'taxPaper:2026-27': {'gross': 1500000, 'tds': 95000}});
      expect((t.salary, t.taken.amount, t.comes), (1500000, 95000, 0));
    });
    test('deductions: found, entered, and each up to its limit', () {
      var t = of();
      expect({for (final x in t.lowers) x.id: x.amount}, {'c80': 50000, 'rent': 0, 'health': 18000});
      expect((t.rentAsks, t.rent), (true, 240000));
      t = of(prefs: {'taxParts:2026-27': {'pf': 7200, 'basic': 50000, 'hra': 20000, 'city': true, 'c80': 40000, 'parents': 60000, 'nps': 80000}});
      // The lowest of 2,40,000 allowance, half of basic, and rent less a tenth of basic.
      expect({for (final x in t.lowers) x.id: x.amount}, {'c80': 150000, 'rent': 180000, 'health': 68000, 'nps': 50000});
      expect(of(prefs: {'taxDeductions:2026-27': 90000}).lowers.single.amount, 90000);
    });
    test('the old regime wins with enough', () {
      final t = of(prefs: {'taxDeductions:2026-27': 700000, 'taxProofs:2026-27': '2027-01-09'});
      expect(t.isNew, false);
      expect(t.saves, greaterThan(0));
      expect(taxNews(t.b), [('proofs:2027-01-09:7', 'Your employer wants your tax proofs by 9 January')]);
    });
    test('the morning note a week before, and on the day', () {
      expect(taxNews(of(today: '2027-03-08').b).single.$2, startsWith('Pay ₹'));
      expect(taxNews(of(today: '2027-03-08').b).single.$2, endsWith('advance tax by 15 March'));
      expect(taxNews(of(today: '2027-03-15').b).single.$2, endsWith('advance tax today'));
      expect(taxNews(of().b), isEmpty);
    });
  });

  group('the AIS', () {
    final a = readAis(page(aisText), '2027-01-02')!;
    test('is read by bank and company', () {
      expect((a.year, a.salary, a.tds, a.sold, a.advance), ('2026-27', 1440000, 44000, 312400, 12000));
      expect(a.interest, {'State Bank of India savings': 4100, 'Axis Bank savings': 2100, 'Axis Bank deposit': 2200});
      expect(a.dividends, {'Acme': 2300});
      expect(jsonEncode(a.toJson()), isNot(contains('XXX')));
      expect(AisList.from(jsonDecode(jsonEncode(a.toJson())))!.interest, a.interest);
      expect(readAis(page('Statement of account\n1 TDS-194 Dividend 5'), '2027-01-02'), null);
    });
    test('next to Sorted', () {
      final t = of(prefs: {'ais:2026-27': a.toJson()});
      final interest = t.compared.firstWhere((x) => x.id == 'interest');
      expect((interest.there, interest.here, interest.open), (8400, 6200, true));
      expect({for (final x in t.compared) if (x.same) x.id}, {'dividends', 'salary', 'advance'});
      expect([for (final s in t.banksSide) (s.name, s.there, s.here)], [('SBI', 4100, 4100), ('Axis Bank savings', 2100, 2100), ('Axis Bank deposit', 2200, null)]);
      final after = of(prefs: {'ais:2026-27': a.toJson(), 'aisSay:2026-27': {'interest': 'ais'}});
      expect(after.tax.sumOf('interest'), 8400);
      expect(after.compared.firstWhere((x) => x.id == 'interest').settled, true);
      expect(after.total, greaterThan(t.total));
    });
    test('banks by their full names', () {
      for (final (x, y, same) in [('SBI', 'State Bank of India', true), ('SBI', 'State Bank Of India', true), ('HDFC Bank', 'HDFC Bank', true), ('Axis Bank', 'Axis Bank', true), ('Kotak', 'Kotak Mahindra Bank', true), ('Yes Bank', 'Yes Bank', true), ('ICICI Bank', 'IDFC First Bank', false), ('Axis Bank', 'State Bank of India', false)]) {
        expect(sameBank(x, y), same, reason: '$x $y');
      }
    });
    test('the salary certificate', () {
      final c = readCertificate(page("""FORM NO. 130
Certificate of tax deducted at source on salary
Tax Year 2026-27
Quarter    Receipt number    Amount paid    Tax deducted    Tax deposited
Q1         ABCD              3,60,000.00    22,000.00       22,000.00
Total (Rs.)                  14,40,000.00   87,000.00       87,000.00"""))!;
      expect((c.year, c.gross, c.tds), ('2026-27', 1440000, 87000));
      expect(readCertificate(page('FORM NO. 16\nCertificate on salary\nAssessment Year 2026-27'))!.year, '2025-26');
      expect(readCertificate(page('Salary slip for June')), null);
    });
  });

  group('the pack', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final a = readAis(page(aisText), '2027-01-02')!;
    test('holds the figures, their sources and what is open', () async {
      final t = of(prefs: {'ais:2026-27': a.toJson(), 'taxPaper:2026-27': {'gross': 1440000, 'tds': 87000}}), tables = taxPack(t);
      final income = {for (final r in tables.first.rows) r.first: r.last};
      expect((income['Salary before tax'], income['F&O after charges'], income['Interest'], income['Paid by yourself']), (1440000, 60000, 6200, 12000));
      expect(tables.firstWhere((x) => x.name == 'What is missing').rows.map((r) => r.first), containsAll(['Interest']));
      expect([for (final r in tables.firstWhere((x) => x.name == 'Differences from the AIS').rows) if (r.last == 'Open') r.first], ['Interest', 'Tax from your salary']);
      final pdf = await pdfOf('Tax pack', 'April 2026 to March 2027', tables, today: '2027-01-02'), text = (await readPdf(pdf, '')).map((l) => l.text).join('\n');
      if (Platform.environment['SHOTS'] case final to?) {
        File('$to/pack.pdf').writeAsBytesSync(pdf);
        File('$to/pack.xlsx').writeAsBytesSync(excelOf(tables));
      }
      for (final s in ['Tax pack', '14,40,000', 'F&O after charges', 'Form 130', '1 of ']) {
        expect(text, contains(s));
      }
      expect(taxPack(t, workings: false, differences: false).length, lessThan(tables.length));
      final z = ZipDecoder().decodeBytes(excelOf(tables)), first = utf8.decode(z.findFile('xl/worksheets/sheet1.xml')!.content);
      expect(first, allOf(contains('<v>1440000.0</v>'), contains('F&amp;O after charges')));
      expect(z.files.where((f) => f.name.startsWith('xl/worksheets/')).length, tables.length);
    });
    test('receipts for the months that were paid', () async {
      final b = await pdfOf('', '', const [], who: (tenant: 'A. Example', landlord: 'R. Example', pan: 'ABCDE1234F', related: 'no', address: '4, Example Street'), receipts: [for (var i = 1; i < 5; i++) (month: '2026-0$i', paise: 2050000, paidOn: ['2026-0$i-03'], account: 'SBI')]);
      if (Platform.environment['SHOTS'] case final to?) File('$to/rent.pdf').writeAsBytesSync(b);
      final text = (await readPdf(b, '')).map((l) => l.text).join('\n');
      expect('Rent receipt'.allMatches(text).length, 4);
      expect(text, allOf(contains('Rs. 20,500'), contains('twenty thousand five hundred rupees'), contains('ABCDE1234F')));
    });
    test('numbers in words', () {
      expect([for (final n in [0, 15, 40, 121, 31500, 120000, 10000001]) inWords(n)], ['zero', 'fifteen', 'forty', 'one hundred twenty-one', 'thirty-one thousand five hundred', 'one lakh twenty thousand', 'one crore one']);
    });
  });

  testWidgets('the tax pages', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d, size: const Size(390, 1250));
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f.first);
      await t.pumpAndSettle();
      await t.tap(f.first);
      await t.pumpAndSettle();
    }

    Future<void> close() => tap(find.bySemanticsLabel('Close'));
    for (final x in year) {
      if (whole(x, 'at') < now) (d.ledger.d['entries'] as List).add(x);
    }
    d.history!['more'] = {...map(d.history, 'more')!, 'tax_years': more()['tax_years']};
    await d.pref('taxSalary:2026-27', 1440000);
    app.goPlan(Plan.tax);
    await t.pumpAndSettle();
    await shot(t, 'tax');
    await tap(find.text('New regime costs less'));
    await shot(t, 'tax-regimes');
    await tap(find.text('Add something that is missing'));
    await t.enterText(inSheet(0), '7200');
    await shot(t, 'tax-parts');
    await tap(find.text('One of 8 big cities'));
    await tap(find.text('Save'));
    expect(d.ledger.prefOf('taxParts:2026-27'), {'pf': 7200, 'city': true});
    await close();
    await tap(find.textContaining('by 15 March'));
    await shot(t, 'tax-advance');
    await tap(find.text('I paid it'));
    await tap(find.text('Save'));
    expect(TaxYear.of(app.book).left, lessThan(1));
    await tap(find.text('Open the website'));
    expect(d.shared, startsWith('https://www.incometax.gov.in/'));
    await close();
    await tap(find.text('This is an estimate'));
    await shot(t, 'tax-figures');
    await close();

    await tap(find.text('Your return'));
    await shot(t, 'tax-return');
    await tap(find.text('Salary certificate'));
    await tap(find.text('Type it in'));
    await shot(t, 'tax-paper');
    await t.enterText(inSheet(0), '1440000');
    await t.enterText(inSheet(1), '87000');
    await tap(find.text('Save'));
    expect(TaxYear.of(app.book).ready, 1);
    await tap(find.text('The tax department’s list'));
    await shot(t, 'tax-ais-add');
    await close();
    await d.pref('ais:2026-27', readAis(page(aisText), '2026-12-26')!.toJson());
    await t.pumpAndSettle();
    await tap(find.text('The tax department’s list'));
    await shot(t, 'tax-ais');
    await tap(find.text('Interest'));
    await shot(t, 'tax-differs');
    await tap(find.text('The tax department'));
    await tap(find.text('Save'));
    expect(TaxYear.of(app.book).says['interest'], 'ais');
    await shot(t, 'tax-ais-settled');
    app.back();
    await t.pumpAndSettle();
    await tap(find.text('Make the tax pack'));
    await shot(t, 'tax-pack');
    await t.runAsync(() async {
      await t.tap(find.text('Share'));
      for (var i = 0; i < 100 && d.sent.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await t.pumpAndSettle();
    expect([for (final f in d.sent) f.name], ['Tax pack 2026-27.pdf', 'Tax pack 2026-27.xlsx']);
    await close();
    expect(app.back(), true);
    expect(app.plan, Plan.tax);
  });

  testWidgets('proofs and rent receipts', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d, size: const Size(390, 1250));
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f.first);
      await t.pumpAndSettle();
      await t.tap(f.first);
      await t.pumpAndSettle();
    }

    for (final x in year) {
      if (whole(x, 'at') < now) (d.ledger.d['entries'] as List).add(x);
    }
    await d.pref('taxSalary:2026-27', 1440000);
    await d.pref('taxParts:2026-27', {'pf': 9000, 'basic': 70000, 'hra': 35000, 'city': true, 'other': 400000});
    app.goPlan(Plan.tax);
    await t.pumpAndSettle();
    await tap(find.text('Proofs for your employer'));
    await shot(t, 'tax-proofs');
    await tap(find.text('31 January'));
    expect(TaxYear.of(app.book).proofsBy, '2027-01-31');
    await tap(find.text('Rent'));
    await t.enterText(inSheet(0), 'R. Example');
    await t.enterText(inSheet(1), 'abcde1234');
    await t.enterText(inSheet(2), 'A. Example');
    await t.enterText(inSheet(3), '4, Example Street');
    await tap(find.text('No'));
    await shot(t, 'tax-rent');
    await tap(find.textContaining('Make '));
    expect(find.textContaining('five letters'), findsOneWidget);
    await t.enterText(inSheet(1), 'abcde1234f');
    Future<void> wait(Finder f, int n) async {
      await t.ensureVisible(f.first);
      await t.runAsync(() async {
        await t.tap(f.first);
        for (var i = 0; i < 100 && d.sent.length < n; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await t.pump();
        }
      });
      await t.pumpAndSettle();
    }

    await wait(find.textContaining('Make '), 1);
    expect(d.sent.single.name, 'Rent receipts 2026-27.pdf');
    // The PAN stays out of what goes into the data file.
    expect(jsonEncode(d.ledger.d), isNot(contains('ABCDE1234F')));
    expect(d.notes['rentWho'], contains('ABCDE1234F'));
    await tap(find.bySemanticsLabel('Close'));
    expect(find.textContaining('months paid'), findsOneWidget);
    await tap(find.text('One file with all proofs'));
    await shot(t, 'tax-proofs-file');
    await wait(find.text('Share'), 2);
    final text = await t.runAsync(() async => (await readPdf(d.sent.last.bytes, '')).map((l) => l.text).join('\n'));
    expect(text, allOf(contains('Figures for Form 124'), contains('R. Example'), contains('Rent receipt')));
  });

  testWidgets('all of it in Hindi', (t) async {
    final d = FakeDevice(phone: true)..notes['language'] = 'hi', app = await start(t, d, size: const Size(360, 1500)), english = <String>{};
    for (final x in year) {
      if (whole(x, 'at') < now) (d.ledger.d['entries'] as List).add(x);
    }
    d.history!['more'] = {...map(d.history, 'more')!, 'tax_years': more()['tax_years']};
    await d.pref('taxSalary:2026-27', 1440000);
    await d.pref('ais:2026-27', readAis(page(aisText), '2026-12-26')!.toJson());
    Future<void> look(String name, [void Function(BuildContext)? open]) async {
      if (open != null) {
        open(t.element(find.byType(Heading).first));
      }
      await t.pumpAndSettle();
      await shot(t, 'hi-tax-$name');
      english.addAll(left(t));
      if (open != null) {
        Navigator.of(t.element(find.byType(BottomSheet))).pop();
        await t.pumpAndSettle();
      }
    }

    for (final old in [false, true]) {
      if (old) await d.pref('taxParts:2026-27', {'pf': 9000, 'basic': 70000, 'hra': 35000, 'city': true, 'other': 400000});
      for (final p in const [Plan.tax, Plan.giveIn, Plan.ais, Plan.proofs]) {
        app.goPlan(p);
        await look('${p.name}-$old');
      }
      await look('regimes-$old', openRegimes);
    }
    await look('advance', openAdvance);
    await look('figures', openTaxFigures);
    await look('parts', openParts);
    await look('free', openFreeGains);
    await look('interest', openInterest);
    await look('broker', (c) => openBroker(c, 'Zerodha'));
    await look('add-ais', (c) => openTaxPaper(c, ais: true));
    await look('add-paper', (c) => openTaxPaper(c, ais: false));
    for (final x in const ['interest', 'dividends', 'salary', 'tds', 'advance']) {
      await look('differs-$x', (c) => openDiffers(c, x));
    }
    await look('pack', openPack);
    await look('rent', openRent);
    await look('proofs-file', (c) => openProofs(c, const {}));
    // Names, and the page of the pack, which is in English.
    const names = {'Sorted', 'Excel', 'Axis Bank', 'Zerodha', 'Income', 'Salary before tax'};
    final pack = taxPack(TaxYear.of(app.book)).first;
    english.removeAll({...names, pack.note, 'Acme', for (final r in pack.rows) '${r.first}'.replaceAll(bold, '')});
    english.removeWhere((x) => x.startsWith('Sorted: ₹'));
    expect(english, isEmpty);
  });
}
