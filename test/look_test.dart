import 'dart:io';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Tab;
import 'package:sorted/app.dart';
import 'package:sorted/shell.dart';

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot;

Brightness shown(WidgetTester t) => t.widget<MaterialApp>(find.byType(MaterialApp)).theme!.brightness;
Future<App> begin(WidgetTester t, FakeDevice d, Brightness phone) async {
  d.notes['guide'] = 'over';
  t.platformDispatcher.platformBrightnessTestValue = phone;
  addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final app = App(d);
  await t.pumpWidget(SortedApp(app, hello: false));
  await t.pumpAndSettle();
  return app;
}

void main() {
  setUpAll(loadFonts);
  testWidgets('the colours follow the phone when nothing was chosen, also while the app is open', (t) async {
    final app = await begin(t, FakeDevice(), Brightness.light);
    expect(app.skin, Skin.phone);
    expect(shown(t), Brightness.light);
    final day = t.widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(find.byType(AnnotatedRegion<SystemUiOverlayStyle>));
    expect(day.any((b) => b.value.systemNavigationBarIconBrightness == Brightness.dark), isTrue);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await t.pumpAndSettle();
    expect(shown(t), Brightness.dark);
    final bars = t.widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(find.byType(AnnotatedRegion<SystemUiOverlayStyle>));
    expect(bars.any((b) => b.value.statusBarIconBrightness == Brightness.light), isTrue);
  });
  testWidgets('an earlier choice stays', (t) async {
    final d = FakeDevice()..notes['mode'] = 'dark';
    await begin(t, d, Brightness.light);
    expect(shown(t), Brightness.dark);
  });
  testWidgets('Setup has the three choices, and following again is one of them', (t) async {
    final d = FakeDevice(), app = await begin(t, d, Brightness.light);
    app.go(Tab.setup);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.textContaining('Follow th'), 300, scrollable: find.byType(Scrollable).last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.textContaining('Follow th'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Follow th'));
    await t.pumpAndSettle();
    await shot(t, 'look-choices');
    await t.tap(find.text('Dark').last);
    await t.pumpAndSettle();
    expect((d.notes['mode'], shown(t)), ('dark', Brightness.dark));
    await shot(t, 'look-dark');
    app.setSkin(Skin.phone);
    await t.pumpAndSettle();
    expect((d.notes['mode'], shown(t)), ('phone', Brightness.light));
  });
  test('every page that a notification opens is let through by Android', () {
    final java = File('android/app/src/main/java/app/sorted/MainActivity.java').readAsStringSync(), may = RegExp(RegExp(r'p\.matches\("([^"]+)"\)').firstMatch(java)!.group(1)!);
    final pages = {for (final m in RegExp("page(?:: | = )'([a-z]+)'").allMatches(File('lib/device/notices.dart').readAsStringSync())) m.group(1)!};
    expect(pages, contains('ahead'));
    expect([for (final p in pages) if (may.stringMatch(p) != p) p], isEmpty);
  });
}
