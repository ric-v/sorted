import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/columns.dart';
import 'package:sorted/core/finance_file.dart';
import 'package:sorted/core/imports.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/locked_sheet.dart';
import 'package:sorted/core/statement.dart';
import 'package:sorted/core/tables.dart';
import 'package:sorted/core/wording.dart';
import 'package:sorted/device/ocr.dart';
import 'package:sorted/device/statements.dart';

/// Reads made-up statements in the layouts of Indian banks, and adds them to a new file.
const today = '2026-12-27';
final now = DateTime(2026, 12, 27, 12).millisecondsSinceEpoch;
Uint8List _file(String n) => File('test/statements/$n').readAsBytesSync();
Uint8List _text(String s) => Uint8List.fromList(utf8.encode(s));
String fresh() => newFile(File('docs/format.json').readAsStringSync());

const csv = '''
State Bank of India
Account Number,"00000012345671234"
IFS Code : SBIN0001234

Txn Date,Description,Debit,Credit,Balance
01/09/2026,UPI/DR/609912340001/MEERA STORES/YESB/meera@ybl,450.50,,"49,549.50"
30/09/2026,NEFT*HDFC0000001*N27312345*ACME WIDGETS PVT LTD SALARY,,"60,000.00","1,09,549.50"
02/10/2026,ATM WDL ATM CASH 1234 MG ROAD,"2,000.00",,"1,07,549.50"
05/10/2026,UPI/DR/609912340002/CORNER CAFE/HDFC/cafe@okhdfc,320.00,,"1,07,229.50"
''';

void main() {
  const signed = [('2026-09-01', -45050), ('2026-09-30', 6000000), ('2026-10-02', -200000), ('2026-10-05', -32000)];
  void same(Statement s) {
    expect([for (final r in s.rows) (r.day, r.signed)], signed);
    expect((s.card, s.bank?.name, s.last4, s.checked, s.doubts.length, s.closing), (false, 'SBI', '1234', true, 0, 10722950));
  }

  test('CSV, Excel old and new, and web pages saved as .xls give the same payments', () async {
    final html = '<html><table>${const LineSplitter().convert(csv).map((l) => '<tr>${[for (final m in RegExp(r'"([^"]*)"|([^,]+)|(?<=,)(?=,)').allMatches(l)) '<td>${m[1] ?? m[2] ?? ''}</td>'].join()}</tr>').join('\n')}</table></html>';
    for (final b in [_text(csv), _file('sbi.xls'), _file('sbi.xlsx'), _text(html)]) {
      same(await readStatement(b, '', today));
    }
  });

  test('PDF layouts of banks and cards', () async {
    final want = jsonDecode(_utf(_file('want.json'))) as Json;
    for (final n in want.keys) {
      final s = await readStatement(_file('$n.pdf'), n == 'sbi' ? 'ASHA1234' : '', today);
      expect([for (final r in s.rows) '${r.day} ${r.signed}']..sort(), [for (final x in want[n] as List) '${x[0]} ${x[1]}']..sort(), reason: n);
      expect((s.checked, s.doubts.length, s.card), (true, 0, n.endsWith('card')), reason: n);
      expect(s.bank, isNotNull, reason: n);
    }
  });

  test('Excel files with a password', () async {
    final wrong = throwsA(isA<StatementProblem>().having((e) => e.locked, 'locked', true));
    await expectLater(readStatement(_file('locked.xlsx'), '', today), wrong);
    await expectLater(readStatement(_file('locked.xlsx'), 'ASHA9999', today), wrong);
    same(await readStatement(_file('locked.xlsx'), 'ASHA1234', today));
    // The older kind of lock, made with another program.
    final info = base64.decode('BAACACQAAACMAAAAJAAAAAAAAAAOZgAABIAAAIAAAAAYAAAAAAAAAAAAAABNAGkAYwByAG8AcwBvAGYAdAAgAEUAbgBoAGEAbgBjAGUAZAAgAFIAUwBBACAAYQBuAGQAIABBAEUAUwAgAEMAcgB5AHAAdABvAGcAcgBhAHAAaABpAGMAIABQAHIAbwB2AGkAZABlAHIAAAAQAAAAAAECAwQFBgcICQoLDA0OD42b0XWwG+Z4Y7TPPiuW48QUAAAAtFKJEAUlgLSj75XM9kG8wj6KFKy4q9aVjWV2PBDCRPE='), body = base64.decode('HAAAAAAAAAAyeX35ImuPseoem5LOnHE3tB+Gkz1cm0uBhCym1wjPfQ==');
    expect(utf8.decode(unlockSheet(info, body, 'ASHA1234')), 'Date,Details,Amount and more');
    expect(() => unlockSheet(info, body, 'asha1234'), wrong);
  });

  test('columns that you matched yourself are read and remembered', () async {
    const odd = 'Kundan Co-op\nWhen,Tale,Gone,Came\n01/09/2026,MEERA STORES,450.50,\n30/09/2026,ACME WIDGETS,,"60,000.00"\n02/10/2026,CORNER CAFE,320.00,\n';
    await expectLater(readFile(_text(odd), '', today), throwsA(isA<StatementProblem>()));
    final rows = await readRows(_text(odd), ''), at = guessHead(rows)!;
    expect(rows[at].first, 'When');
    final m = ColumnMap(headOf(rows[at]), {0: 'Date', 1: 'Details', 2: 'Money out', 3: 'Money in'});
    expect(m.enough, true);
    final kept = ColumnMap.from(jsonDecode(jsonEncode(m.toJson())))!;
    final s = (await readFile(_text(odd), '', today, maps: [kept])).statement!;
    expect([for (final r in s.rows) (r.day, r.signed)], [('2026-09-01', -45050), ('2026-09-30', 6000000), ('2026-10-02', -32000)]);
    // Another file is not touched by it.
    same((await readFile(_text(csv), '', today, maps: [kept])).statement!);
    const held = 'Thing,How many,Worth now\nAcme Widgets,10,"1,500.00"\nBolt Works,4,"2,000.00"\n';
    final h = ColumnMap('thing|how many|worth now', {0: 'Name', 1: 'Quantity', 2: 'Current value'});
    final r = (await readFile(_text(held), '', today, maps: [h])).report!;
    expect([for (final x in r.holdings) (x.name, x.units)], [('Acme Widgets', 10), ('Bolt Works', 4)]);
  });

  test('scans and photos are read by their letters', () async {
    const text = 'State Bank of India\nAccount Number  00000012345671234\nTxn Date      Description        Debit       Credit       Balance\n01/09/2026    MEERA STORES       450.50                   49,549.50\n30/09/2026    ACME WIDGETS                   60,000.00    1,09,549.50\n02/10/2026    CORNER CAFE        320.00                   1,09,229.50';
    final sizes = <(int, int)>[];
    final before = readLetters;
    addTearDown(() => readLetters = before);
    readLetters = null;
    await expectLater(readFile(_file('scan.png'), '', today), throwsA(isA<StatementProblem>().having((e) => e.text, 'text', contains('only pictures'))));
    readLetters = (data, w, h) async {
      sizes.add((w, h));
      if (w > 0) expect(data.length, w * h * 4);
      // The paper leans: every line falls 1.5 points over 100, which is more than a line over its whole width.
      return [for (final (y, l) in text.split('\n').indexed) for (var x = 0; x < l.length; x++) if (l[x] != ' ') ...[l.codeUnitAt(x), x * 10 - (y * .33).round(), x * 10 + 10 - (y * .33).round(), y * 22 + (x ~/ 14 * 2.1).round(), y * 22 + 16 + (x ~/ 14 * 2.1).round()]];
    };
    for (final n in ['scan.png', 'scan.pdf']) {
      final f = await readFile(_file(n), '', today);
      expect(f.scanned, true);
      expect([for (final r in f.statement!.rows) (r.day, r.signed)], [('2026-09-01', -45050), ('2026-09-30', 6000000), ('2026-10-02', -32000)], reason: n);
    }
    // A picture goes as it is, a page of a PDF is drawn first.
    expect((sizes.first, sizes.last.$1 > 100), ((0, 0), true));
  });

  test('a page that lay at an angle on the scanner', () async {
    // What ML Kit read on a phone from a noisy scan of the first page of hdfc.pdf, a third of a degree off.
    final letters = [for (final n in File('test/statements/scan-letters.txt').readAsStringSync().trim().split(RegExp(r'\s+'))) int.parse(n)];
    final before = readLetters;
    addTearDown(() => readLetters = before);
    readLetters = (data, w, h) async => letters;
    final s = (await readFile(_file('scan.png'), '', today)).statement!;
    final want = (jsonDecode(File('test/statements/want.json').readAsStringSync()) as Map)['hdfc'] as List;
    expect([for (final r in s.rows) [r.day, r.signed]], want.take(s.rows.length));
    expect((s.rows.length, s.doubts.length), (31, 0));
    expect({for (final r in s.rows) readWording(r.text, out: true, card: false).payee}, containsAll(['Swiggy', 'IKEA Dining', 'Corner Cafe', 'Asha Tester']));
  });

  test('passwords and files that are no statement', () async {
    Matcher problem(bool locked, String says) => throwsA(isA<StatementProblem>().having((e) => e.locked, 'locked', locked).having((e) => e.text, 'text', contains(says)));
    await expectLater(readStatement(_file('sbi.pdf'), '', today), problem(true, ''));
    await expectLater(readStatement(_file('sbi.pdf'), 'wrong', today), problem(true, 'password'));
    await expectLater(readStatement(_text('%PDF-1.4 cut off'), '', today), problem(false, 'damaged'));
    await expectLater(readStatement(_text('name,phone\nAsha,1'), '', today), problem(false, 'No payments'));
    await expectLater(readStatement(Uint8List.fromList([0, 1, 2, 3, 0, 0]), '', today), problem(false, 'cannot read'));
  });

  test('a line that does not fit the balance is shown, not hidden', () async {
    final s = await readStatement(_text(csv.replaceFirst('320.00,,', '330.00,,')), '', today);
    expect((s.rows.length, s.checked, s.doubts.length), (4, false, 1));
  });

  test('wordings', () {
    (String, String) w(String s, {bool out = true, bool card = false}) {
      final x = readWording(s, out: out, card: card, names: const ['ASHA TESTER KUMARI']);
      return (x.payee, x.category);
    }

    expect(w('UPI/DR/609912340001/MEERA STORES/YESB/meera@ybl').$1, 'Meera Stores');
    expect(w('UPI-CORNER CAFE-CAFE@YBL-YESB0YBLUPI-609912340001-UPI').$1, 'Corner Cafe');
    expect(w('UPI/P2A/609912340001/ASHA TESTER/').$2, 'Own transfer');
    expect(w('ATM WDL ATM CASH 1234 MG ROAD').$1, 'Cash withdrawal');
    expect(w('CREDIT INTEREST CAPITALISED', out: false), ('Interest', 'Interest'));
    expect(w('RAZ*MEERA STORES BANGALORE IN', card: true).$1, 'Meera Stores');
    expect(w('PAYMENT RECEIVED, THANK YOU', out: false, card: true).$2, 'Card bill (itemised)');
    expect(readWording('UPI/DR/609912340001/MEERA STORES', out: true, card: false).ref, '609912340001');
  });

  group('adding', () {
    late Statement s;
    late Ledger l;
    setUp(() async {
      s = await readStatement(_text(csv), '', today);
      l = Ledger();
    });
    List<Json> rows(String f) => ((jsonDecode(f) as Json)['transactions'] as List).cast<Json>();
    Json account(String f, String n) => ((jsonDecode(f) as Json)['accounts'] as List).cast<Json>().firstWhere((a) => a['name'] == n);

    test('adds each payment once, and undo takes them out', () {
      final r = importOf(fresh(), s, 'SBI', false, l, now), f = mergeFile(fresh(), r.part, l, now)!;
      expect((r.added, r.known, r.pay), (4, 0, 60000));
      expect([for (final t in rows(f)) '${t['payee']} ${t['amount']} ${t['category']}'], ['Meera Stores -450.5 Other day-to-day', 'Acme Widgets Pvt Ltd 60000 Salary', 'Cash withdrawal -2000 Cash withdrawals', 'Corner Cafe -320 Eating out and delivery']);
      expect(rows(f).every((t) => !RegExp(r'\d{7}').hasMatch('${t['text']}')), true);
      expect((account(f, 'SBI')['statements_from'], account(f, 'SBI')['statements_through'], account(f, 'SBI')['balance']), (s.from, s.to, 107229.5));
      expect(jsonDecode(f)['last_full_month'], '2026-09');
      expect(jsonDecode(f), isNot(contains('part')));

      final again = importOf(f, s, 'SBI', false, l, now);
      expect((again.added, again.known), (0, 4));

      final gone = mergeFile(f, undoAt(r, now + 5000), l, now + 5000)!;
      expect(historyOf(jsonDecode(gone) as Json)['rows'], isEmpty);
      expect(account(gone, 'SBI').containsKey('statements_through'), false);
      final back = importOf(gone, s, 'SBI', false, l, now + 9000);
      expect(back.added, 4);
      expect((historyOf(jsonDecode(mergeFile(gone, back.part, l, now + 9000)!) as Json)['rows'] as List).length, 4);
    });

    test('a file without the newer categories does not get them', () {
      final power = Statement([Row('2026-10-01', '', 'UPI/DR/609912340009/TATA POWER/HDFC', 90000, out: true)], '', card: false, from: '2026-10-01', to: '2026-10-31');
      String of(String f) => '${(jsonDecode(importOf(f, power, 'SBI', false, l, now).part)['transactions'] as List).single['category']}';
      final old = jsonDecode(fresh()) as Json;
      (old['categories'] as List).removeWhere((c) => (c as Map)['name'] == 'Household bills');
      expect((of(fresh()), of(jsonEncode(old))), ('Household bills', 'Other day-to-day'));
      expect(l.guess('Tata Power', 'Household bills'), '');
      l.names(historyOf(jsonDecode(fresh()) as Json));
      expect(l.guess('Tata Power', 'Household bills'), 'Household bills');
    });

    test('a payment that an alert brought is counted once', () {
      l.addManual({'payee': 'Corner Cafe', 'amount': 320, 'category': 'Eating out and delivery', 'account': 'SBI', 'note': '', 'tags': '', 'split': []}, DateTime(2026, 10, 5, 13).millisecondsSinceEpoch);
      final f = mergeFile(fresh(), importOf(fresh(), s, 'SBI', false, l, now).part, l, now)!, h = historyOf(jsonDecode(f) as Json);
      expect(StatementIndex(h).match(l.entries).length, 1);
    });

    test('paying a card is not spending once the card’s own statement is in', () async {
      final bank = await readStatement(_text('$csv${'08/10/2026,CREDIT CARD PAYMENT 1234,"5,000.00",,"1,02,229.50"\n'}'), '', today);
      final f = mergeFile(fresh(), importOf(fresh(), bank, 'SBI', false, l, now).part, l, now)!;
      Json bill(String f) => rows(f).firstWhere((t) => t['amount'] == -5000 && t['account'] == 'SBI');
      expect(bill(f)['category'], isNot('Card bill (itemised)'));
      final card = Statement([Row('2026-10-01', '', 'CORNER CAFE', 500000, out: true), Row('2026-10-09', '', 'PAYMENT RECEIVED, THANK YOU', 500000, out: false)], '', card: true, from: '2026-09-15', to: '2026-10-14');
      final r = importOf(f, card, 'SBI card', true, l, now + 1000), g = mergeFile(f, r.part, l, now + 1000)!;
      expect(bill(g)['category'], 'Card bill (itemised)');
      expect(bill(mergeFile(g, undoAt(r, now + 5000), l, now + 5000)!)['category'], bill(f)['category']);
    });
  });
}

String _utf(Uint8List b) => utf8.decode(b);
