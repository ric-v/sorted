import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/device/notices.dart';
import 'package:sorted/lang/hi.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/say.dart';
import 'package:sorted/ui.dart';

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, start, through;

void main() {
  setUpAll(loadFonts);
  tearDown(() => speak('en'));

  test('says texts, amounts, days and texts inside texts', () {
    expect(say('Groceries'), 'Groceries');
    speak('hi');
    expect(say('Groceries'), 'राशन');
    expect(say('groceries'), 'राशन');
    expect(say('3 Dec'), '3 दिस॰');
    expect(say('December 2026'), 'दिसंबर 2026');
    expect(say('₹1,200 of ₹4,000'), '₹4,000 में से ₹1,200');
    expect(say('84 payments found'), '84 पेमेंट मिले');
    expect(say('Groceries · 3 Dec'), 'राशन · 3 दिस॰');
    expect(say('₹1,200'), '₹1,200');
    expect(say('₹65,000 came in on 1 December. Change it if that is not your pay.'), '1 दिसंबर को ₹65,000 आए। अगर यह तनख्वाह नहीं है तो बदल दें।');
    expect(say('₹65,000 came in on 1 December from Acme Ltd. Change it if that is not your pay.'), '1 दिसंबर को ₹65,000 आए Acme Ltd से। अगर यह तनख्वाह नहीं है तो बदल दें।');
    expect(say('Last week you spent ₹900, about as usual'), 'पिछले हफ़्ते आपने ₹900 खर्च किए, लगभग हमेशा जितना');
  });

  test('leaves names alone', () {
    speak('hi');
    for (final s in ['Bank of Baroda', 'Meera Homes', 'Green Basket', 'State Bank of India', 'BOOKS AT HOME', 'Streambox']) {
      expect(say(s), s);
    }
  });

  test('every Hindi text uses each part of the English one', () {
    for (final e in hindi.entries) {
      final n = RegExp(r'\{n?\}').allMatches(e.key).length, on = RegExp(r'\{(\d?)\}').allMatches(e.value).map((m) => m[1]!).toList();
      if (e.key.contains('not fit the balances')) continue;
      expect(on.length, n, reason: e.key);
      if (on.any((x) => x.isNotEmpty)) expect({for (final x in on) int.parse(x)}, {for (var i = 1; i <= n; i++) i}, reason: e.key);
    }
  });

  test('notifications are in Hindi too', () {
    speak('hi');
    expect(say('Fuel and car: ₹450 over the limit of ₹1,500'), 'पेट्रोल और गाड़ी: ₹1,500 की सीमा से ₹450 ज़्यादा');
    expect(say('₹260 to Lotus Books'), 'Lotus Books को ₹260');
    expect(say('₹900 to ₹1,200'), '₹900 से ₹1,200');
    expect(say('Streambox, about ₹649 tomorrow'), 'Streambox, कल लगभग ₹649');
    final m = Notice.list('budget', 'Budget warnings', 'Budget', const ['Groceries: ₹200 left'], 'plan', 'A budget update').toMap();
    expect([m['title'], m['name'], ...m['lines'] as List], ['बजट', 'बजट की चेतावनी', 'राशन: ₹200 बचे']);
  });

  final missed = <String>{};
  void look(WidgetTester t) {
    for (final w in t.widgetList<Txt>(find.byType(Txt))) {
      if (RegExp('[A-Za-z]{3}').hasMatch(say(w.text))) missed.add('${w.text}  ->  ${say(w.text)}');
    }
  }

  for (final (name, size) in [('hi', const Size(390, 844)), ('hi-small', const Size(320, 640))]) {
    testWidgets('every page opens in Hindi, $name', (t) async {
      final d = FakeDevice.full()..notes['language'] = 'hi';
      final app = await start(t, d, size: size, tab: Tab.today);
      expect(find.text('आज'), findsWidgets);
      await through(t, '$name-today');
      look(t);
      for (final tab in Tab.values.skip(1)) {
        tab == Tab.payments ? app.openList(const Filter()) : app.go(tab);
        await t.pumpAndSettle();
        await through(t, '$name-${tab.name}');
        look(t);
      }
      for (final p in Plan.values) {
        app.goPlan(p);
        await t.pumpAndSettle();
        await through(t, '$name-plan-${p.name}');
        look(t);
      }
    });
  }

  testWidgets('the language can be changed in the first setup', (t) async {
    final d = FakeDevice(file: false);
    await start(t, d, guide: true);
    expect(find.text('Get started'), findsOneWidget);
    await t.tap(find.text('English'));
    await t.pumpAndSettle();
    await t.tap(find.text('हिन्दी'));
    await t.pumpAndSettle();
    expect(find.text('शुरू करें'), findsOneWidget);
    expect(d.notes['language'], 'hi');
    await t.tap(find.text('शुरू करें'));
    await t.pumpAndSettle();
    look(t);
  });

  tearDownAll(() {
    if (missed.isNotEmpty) printOnFailure(missed.join('\n'));
    // ignore: avoid_print
    print('MISSED\n${missed.join('\n')}');
  });
}
