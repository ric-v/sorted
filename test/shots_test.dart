@Tags(['shots'])
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/shell.dart';
import 'package:sorted/ui.dart';

import 'fake_device.dart';

/// Opens every page, dark and light, on a phone and a wide window. Pictures go to the folder in SHOTS, if that is set.
final out = Platform.environment['SHOTS'];

Future<void> loadFonts() async {
  Future<ByteData> read(String f) async => ByteData.sublistView(File('assets/$f').readAsBytesSync());
  await (FontLoader('Gantari')..addFont(read('Gantari.ttf'))).load();
  await (FontLoader('Devanagari')..addFont(read('Devanagari.ttf'))).load();
  await (FontLoader('Rupee')..addFont(read('Rupee-Regular.otf'))..addFont(read('Rupee-SemiBold.otf'))).load();
}

Future<void> shot(WidgetTester t, String name) async {
  if (out == null) return;
  final pictures = find.byType(Image, skipOffstage: false).evaluate().toList();
  if (pictures.isNotEmpty) {
    await t.runAsync(() => Future.wait([for (final e in pictures) precacheImage((e.widget as Image).image, e)]));
    await t.pumpAndSettle();
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$out/$name.png'));
}

Future<App> start(WidgetTester t, FakeDevice d, {Size size = const Size(390, 844), bool dark = true, bool guide = false, Tab tab = Tab.home}) async {
  if (!guide) d.notes['guide'] = 'over';
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  d.notes['mode'] ??= dark ? 'dark' : 'light';
  final app = App(d);
  await t.pumpWidget(SortedApp(app, hello: false));
  await t.pumpAndSettle();
  if (!guide && tab != Tab.today) {
    app.go(tab);
    await t.pumpAndSettle();
  }
  return app;
}

/// Checks the whole page by scrolling through it.
Future<void> through(WidgetTester t, String name, {bool all = true}) async {
  final s = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
  final p = t.state<ScrollableState>(s).position;
  for (var i = 0; ; i++) {
    await shot(t, '$name-$i');
    if (!all || p.pixels >= p.maxScrollExtent - 1 || i > 3) break;
    p.jumpTo((p.pixels + 640).clamp(0, p.maxScrollExtent));
    await t.pumpAndSettle();
  }
}

void main() {
  setUpAll(loadFonts);
  for (final (look, size, dark) in [('dark', const Size(390, 844), true), ('light', const Size(390, 844), false), ('small', const Size(320, 640), true), ('wide', const Size(1280, 800), true)]) {
    testWidgets('every page opens, $look', (t) async {
      final app = await start(t, FakeDevice.full(), size: size, dark: dark, tab: Tab.today);
      await through(t, '$look-today');
      for (final tab in Tab.values.skip(1)) {
        tab == Tab.payments ? app.openList(const Filter()) : app.go(tab);
        await t.pumpAndSettle();
        await through(t, '$look-${tab.name}', all: tab != Tab.payments);
      }
      Fold.open.addAll(['Rate and balance', 'Bank balances', 'What you owe', 'Things you own', 'Month by month', 'By year', 'Your figures', 'Dates', 'Investments and trading', 'Change the plan', 'Credit score', 'Your data', 'Mutual funds', 'Net worth over time']);
      for (final p in Plan.values.skip(1)) {
        app.goPlan(p);
        await t.pumpAndSettle();
        await through(t, '$look-plan-${p.name}');
      }
      Fold.open.clear();
    });
  }
}
