import 'dart:convert';

import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/device/widget.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/say.dart';
import 'package:sorted/sheets/banks.dart' show openAccount;
import 'package:sorted/app.dart';

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot, start;

/// The notification that stays, and the widgets, on made-up data.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  setUp(Fold.open.clear);
  tearDown(() => speak('en'));

  Future<void> tap(WidgetTester t, String s) async {
    await t.ensureVisible(find.text(s).last);
    await t.pumpAndSettle();
    await t.tap(find.text(s).last);
    await t.pumpAndSettle();
  }

  void hindi(WidgetTester t) {
    speak('hi');
    final missed = [for (final w in t.widgetList<Txt>(find.byType(Txt))) if (RegExp('[A-Za-z]{3}').hasMatch(say(w.text).replaceAll(RegExp('Sorted|Android|SMS|EPFO|Google Drive|English|Kotak|IDFC Bank|HDFC|ICICI Travel|ICICI'), ''))) w.text];
    speak('en');
    expect(missed, isEmpty);
  }

  test('its settings are kept as one line', () {
    const s = Stay(on: true, shows: 'spent', buttons: ['pay', 'find'], back: false);
    expect('${Stay.of('$s')}', '$s');
    expect('${Stay.of(null)}', 'off|safe|add,pay,sort|back');
    expect(Stay.of('on|none|add,what,|back').buttons, ['add']);
  });

  test('what shows outside', () {
    final d = FakeDevice(phone: true), all = glance(d.state, d.history, now, stay: const Stay(on: true));
    final x = (all['days'] as List).first as Json;
    expect((x['due'] as List).length, inInclusiveRange(1, 3));
    for (final (r as List) in x['due'] as List) {
      expect(r, hasLength(4));
    }
    expect(x['share'], inInclusiveRange(0, 100));
    expect(x['left'], matches(r'^₹[\d,]+ (left|over)$'));
    expect(x['for'], matches(r'^for (today|\d+ days)$'));
    final quiet = glance(d.state, d.history, now, stay: const Stay(on: true), quiet: true, quietNotice: true);
    expect(jsonEncode([quiet['days'], quiet['stay']]), isNot(contains('₹')));
    expect(jsonEncode((glance(d.state, d.history, now, stay: const Stay(on: true, shows: 'none')))['stay']), isNot(contains('₹')));
    speak('hi');
    final hi = glance(d.state, d.history, now, stay: const Stay(on: true));
    expect([for (final w in (hi['words'] as Json).values) if (RegExp('[A-Za-z]{3}').hasMatch('$w'.replaceAll('Sorted', ''))) w], isEmpty);
    expect((((hi['days'] as List).first as Json)['for'] as String), contains('दिन'));
  });

  testWidgets('setting up the notification', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d);
    app.go(Tab.setup);
    await t.pumpAndSettle();
    await tap(t, 'Always in notifications');
    expect(find.text('What it shows'), findsNothing);
    await tap(t, 'Keep Sorted at hand');
    expect(app.stay.on, true);
    await tap(t, 'Spent today');
    await tap(t, 'Search');
    expect(app.stay.buttons, ['add', 'pay', 'find'], reason: 'a fourth one takes the place of the last');
    await tap(t, 'Pay');
    await tap(t, 'Wait until morning');
    expect('${app.stay}', 'on|spent|add,find|morning');
    expect(await d.note('stay'), '${app.stay}');
    hindi(t);
    await shot(t, 'stay');
    await tap(t, 'Open the phone’s settings');
    expect(d.asked.last, startsWith('order'));
  });

  testWidgets('adding a widget', (t) async {
    final d = FakeDevice(phone: true);
    d.state['canWidget'] = true;
    d.state['widgets'] = ['safe'];
    final app = await start(t, d);
    app.go(Tab.setup);
    await t.pumpAndSettle();
    expect(find.text('1 on your home screen'), findsOne);
    await tap(t, 'Widgets');
    expect(find.text('Added'), findsOne);
    hindi(t);
    await shot(t, 'widgets');
    await t.tap(find.text('Add').first);
    expect(d.asked.last, 'pinWidget');
    await tap(t, 'Hide amounts on widgets');
    expect(app.quietWidget, true);
  });

  testWidgets('correcting a balance', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d, tab: Tab.money), a = app.book.balances.keys.firstWhere((a) => !a.contains('card'));
    openAccount(t.element(find.byType(Txt).first), a);
    await t.pumpAndSettle();
    await tap(t, 'Correct the balance');
    hindi(t);
    await shot(t, 'balance');
    await t.enterText(find.byType(EditableText).last, '12345');
    await t.tap(find.text('Save').last);
    await t.pumpAndSettle();
    expect(app.book.balances[a]!.paise, 1234500);
    expect(find.text('You entered this one'), findsOne);
    await t.pump(const Duration(seconds: 9));
  });

  testWidgets('correcting a balance from Net worth', (t) async {
    final app = await start(t, FakeDevice(phone: true)), a = app.book.worth.banks.first.$1;
    app.goPlan(Plan.wealth);
    await t.pumpAndSettle();
    await tap(t, 'Bank balances');
    await shot(t, 'balances');
    await tap(t, a);
    expect(find.text('What is in it now?'), findsOne);
  });

  testWidgets('trades that were taken for holdings are offered to be taken out', (t) async {
    final d = FakeDevice(phone: true), f = jsonDecode(d.text!) as Json;
    f['holdings'] = [for (final n in ['A', 'B', 'C']) {'group': 'Indian shares and ETFs (Zerodha)', 'name': n, 'units': 10, 'latest_price': 90000, 'invested': 900000, 'cost_known': false, 'value': 900000, 'asset': 'indian_equity', 'as_of': '2026-12-26', 'source': 'Zerodha'}];
    d.take(jsonEncode(f));
    final app = await start(t, d);
    app.goPlan(Plan.wealth);
    await t.pumpAndSettle();
    expect(find.text('₹27,00,000 here are trades, not what you own'), findsOne);
    await shot(t, 'trades');
    await tap(t, 'Take them out');
    expect(find.textContaining('here are trades'), findsNothing);
    expect(app.book.holdings.where((h) => h['value'] == 900000), isEmpty);
    await t.tap(find.text('Undo').last);
    await t.pumpAndSettle();
    expect(find.textContaining('here are trades'), findsOne);
    await t.pump(const Duration(seconds: 9));
  });
}
