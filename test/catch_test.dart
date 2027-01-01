import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/core/intake.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/device/notices.dart';
import 'package:sorted/device/widget.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/say.dart';
import 'package:sorted/ui.dart';

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot, start;

/// Catching every payment, tapped through on made-up data.
void main() {
  setUpAll(loadFonts);
  setUp(Fold.open.clear);
  tearDown(() => speak('en'));
  final missed = <String>{};
  // Each run goes through the sheets in Hindi too, to find texts that were left out.
  void hindi(WidgetTester t) {
    speak('hi');
    for (final w in t.widgetList<Txt>(find.byType(Txt))) {
      if (RegExp('[A-Za-z]{3}').hasMatch(say(w.text))) missed.add('${w.text}  ->  ${say(w.text)}');
    }
    speak('en');
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  Future<(FakeDevice, App)> phone(WidgetTester t, {Json extra = const {}, Tab tab = Tab.today}) async {
    final d = FakeDevice(phone: true, extra: {...extra, 'smsOn': true, 'allowed': true, 'notify': true, 'battery': true, 'canWidget': true, 'canTile': true});
    return (d, await start(t, d, tab: tab));
  }

  Future<void> offer(WidgetTester t, App app, [String what = 'offered']) async {
    app.ask.value = what;
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
    await t.pumpAndSettle();
  }

  void balances(FakeDevice d) {
    for (final (rs, left, ago) in [(100, 5000, 30), (300, 4460, 4)]) {
      takeIn(d.ledger, 'sms', false, 'SMS', 'AX-KOTAKB-S', 'Rs.$rs.00 debited from Kotak Bank A/c XX1111 to Lotus Books on 26-12-26. Avl Bal Rs.$left.00', now - ago * 3600000);
    }
    d.show();
  }

  testWidgets('a missing payment is filled in with a tap, and can be taken out again', (t) async {
    final (d, app) = await phone(t);
    balances(d);
    await t.pumpAndSettle();
    await shot(t, 'catch-today');
    hindi(t);
    await tap(t, find.text('₹240 from Kotak is not listed'));
    await shot(t, 'catch-gap');
    hindi(t);
    await tap(t, find.text('Something else').last);
    hindi(t);
    await shot(t, 'catch-gap-form');
    await t.enterText(find.bySemanticsLabel('Paid to').last, 'Paper boat');
    await tap(t, find.text('Save'));
    expect(app.book.gaps, isEmpty);
    final e = app.book.all.firstWhere((e) => e.payee == 'Paper boat');
    expect((e.paise, e.account), (24000, 'Kotak'));
    await d.edit(e.id, {'status': 'ignored'});
    await t.pumpAndSettle();
    // Said to be no payment, so it is not asked for again.
    expect(app.book.gaps, isEmpty);
  });

  testWidgets('a gap can be left', (t) async {
    final (d, app) = await phone(t);
    balances(d);
    await t.pumpAndSettle();
    await tap(t, find.text('₹240 from Kotak is not listed'));
    await tap(t, find.text('Leave it'));
    expect(app.book.gaps, isEmpty);
    await app.undoDone();
    expect(app.book.gaps, hasLength(1));
    expect(evening(d.ledger, now, app.book.gaps).text, endsWith('₹240 from Kotak is not listed.'));
  });

  testWidgets('one line adds a payment', (t) async {
    final (_, app) = await phone(t);
    await offer(t, app, 'quick');
    await t.enterText(find.widgetWithText(TextField, '250 lunch'), '250 lunch kotak');
    await t.pumpAndSettle();
    await shot(t, 'catch-quick');
    hindi(t);
    await tap(t, find.text('Add').last);
    final e = app.book.all.firstWhere((e) => e.payee == 'Lunch');
    expect((e.paise, e.account, e.category, e.day), (25000, 'Kotak', 'Eating out and delivery', app.book.today));
    app.hideToast();
  });

  testWidgets('Setup says which bank may miss small payments', (t) async {
    final (d, _) = await phone(t, tab: Tab.setup);
    balances(d);
    await t.pumpAndSettle();
    await tap(t, find.text('How your banks tell Sorted'));
    await shot(t, 'catch-banks');
    hindi(t);
    await tap(t, find.text('Small payments may be missed'));
    await shot(t, 'catch-bank');
    hindi(t);
    await tap(t, find.textContaining('Read ').last);
    expect(d.asked, contains('source'));
    await tap(t, find.text('Done'));
    await tap(t, find.text('Add in one tap'));
    await shot(t, 'catch-ways');
    hindi(t);
    await tap(t, find.text('Add the widget'));
    expect(d.asked, contains('pinWidget'));
  });

  final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
  testWidgets('a shared screenshot becomes a payment, once', (t) async {
    final (d, app) = await phone(t);
    const text = 'To Copper Cafe\n₹240\nCompleted\n26 Dec 2026, 8:15 pm\nKotak Bank 1111\nUPI transaction ID\n636112345678';
    d.shareds = [(name: 'shot.png', bytes: png)];
    d.written.add(text);
    await offer(t, app);
    hindi(t);
    await shot(t, 'catch-shared');
    await tap(t, find.text('Save'));
    final e = app.book.all.firstWhere((e) => e.ref == '636112345678');
    expect((e.paise, e.payee, e.account), (24000, 'Copper Cafe', 'Kotak'));
    d.shareds = [(name: 'shot.png', bytes: png)];
    d.written.add(text);
    await offer(t, app);
    expect(app.done?.text, '₹240 is here already');
    app.hideToast();
  });

  testWidgets('a picture that says nothing asks what it is, and a statement is read', (t) async {
    final (d, app) = await phone(t);
    d.shareds = [(name: 'photo.png', bytes: png)];
    await offer(t, app);
    await shot(t, 'catch-what');
    hindi(t);
    expect(find.text('What is this?'), findsOneWidget);
    await tap(t, find.text('A payment'));
    expect(find.text('Add an expense'), findsOneWidget);
    await tap(t, find.text('Cancel'));
    d.shareds = [(name: 'statement.csv', bytes: Uint8List.fromList(utf8.encode('Date,Details,Debit,Credit,Balance\n01/12/2026,Copper Cafe,100.00,,900.00\n02/12/2026,Lotus Books,50.00,,850.00\n')))];
    await offer(t, app);
    // It is read beside the screens, in real time.
    for (var i = 0; i < 40 && find.text('Check the statement').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(find.text('Check the statement'), findsOneWidget);
  });

  test('the widget knows the next days', () {
    final d = FakeDevice(phone: true), l = widgetDays(d.state, d.history, now);
    expect(l, hasLength(5));
    expect(l.first['line'], anyOf('Safe to spend today', 'Over for today'));
    expect(DateTime.fromMillisecondsSinceEpoch(l[1]['from'] as int), DateTime(2026, 12, 27));
    final bare = widgetDays({'entries': const [], 'now': now}, null, now);
    expect((bare.first['line'], bare.first['sum']), ('Spent this month', '₹0'));
  });

  tearDownAll(() {
    // ignore: avoid_print
    print('MISSED\n${missed.join('\n')}');
    if (Platform.environment['STRICT'] != null) expect(missed, isEmpty);
  });
}
