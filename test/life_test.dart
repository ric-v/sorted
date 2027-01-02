import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/renewals.dart';
import 'package:sorted/device/cover.dart';
import 'package:sorted/device/device.dart' show Unlocked;
import 'package:sorted/device/ocr.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/say.dart';
import 'package:sorted/shell.dart';
import 'package:sorted/ui.dart';

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot, start;

/// Today, Renewals and Documents, tapped through on made-up data.
void main() {
  setUpAll(loadFonts);
  setUp(Fold.open.clear);
  tearDown(() {
    speak('en');
    readLetters = null;
  });
  Finder key(String label) => find.bySemanticsLabel(label);

  /// Lets real reading and drawing of pictures go on.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump(const Duration(milliseconds: 60));
    }
    await t.pumpAndSettle();
  }

  /// The line at the bottom goes by itself.
  Future<void> rest(WidgetTester t) => t.pumpAndSettle(const Duration(seconds: 9));

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await settle(t);
  }

  Future<Uint8List> picture({int w = 600, int h = 800}) async {
    final r = ui.PictureRecorder(), c = ui.Canvas(r)..drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
    for (var y = 60.0; y < h - 60; y += 60) {
      c.drawRect(ui.Rect.fromLTWH(50, y, y % 120 == 0 ? 460 : 320, 14), ui.Paint()..color = const ui.Color(0xff6a6f78));
    }
    return (await (await r.endRecording().toImage(w, h)).toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }

  const bill = 'Croma\nTax Invoice\nInvoice No: CR/2026/88213\nInvoice Date: 21/12/2026\nWashing machine 7 kg\nTotal ₹24,990.00\nWarranty 1 year from date of purchase';

  testWidgets('a photo of a bill becomes a document and a reminder', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d, tab: Tab.today);
    await shot(t, 'life-today-empty');
    d.photos.add((name: 'photo.jpg', bytes: (await t.runAsync(picture))!));
    d.written.add(bill);
    await tap(t, key('Add something'));
    await tap(t, find.text('Photograph a document'));
    expect(find.text('Found on your photo'), findsOneWidget);
    expect(find.text('₹24,990'), findsOneWidget);
    expect(find.text('21 December 2027'), findsOneWidget);
    expect(find.text('Worked out from “1 year”, please check'), findsOneWidget);
    await shot(t, 'life-found');
    await t.enterText(find.widgetWithText(TextField, 'Washing machine'), 'Washing machine');
    await tap(t, find.text('Change something'));
    await shot(t, 'life-found-change');
    await tap(t, find.text('Save both'));
    final r = app.book.renewals.single, p = app.book.papers.single;
    expect((r.name, r.due, r.kind.id, r.cost, r.paper, p.name, p.pages.length, str(p.x, 'renewal')), ('Washing machine warranty', '2027-12-21', 'warranty', 0, p.id, 'Washing machine', 1, r.id));
    expect(find.text('Washing machine saved, with a reminder'), findsOneWidget);
    await tap(t, find.text('Undo'));
    expect((app.book.renewals.length, app.book.papers.length), (0, 0));
  });

  testWidgets('a new policy moves the reminder that is there', (t) async {
    final d = FakeDevice.full(), app = await start(t, d, tab: Tab.today);
    d.photos.addAll([for (var i = 0; i < 2; i++) (name: 'photo.jpg', bytes: (await t.runAsync(picture))!)]);
    d.written.addAll(['ACKO\nPrivate Car Policy\nPolicy No: ACK/2027/55121\nPeriod of insurance: 07/01/2027 to 06/01/2028\nTotal Premium 13,900', 'Page 2']);
    await tap(t, key('Add something'));
    await tap(t, find.text('Photograph a document'));
    expect(find.text('This is the new one for Car insurance'), findsOneWidget);
    await tap(t, find.text('Add a page'));
    await shot(t, 'life-found-policy');
    await tap(t, find.text('Save'));
    final r = app.book.renewal('a2')!;
    expect((r.due, r.cost, app.book.renewals.length, app.book.paper(r.paper)!.pages.length), ('2028-01-06', 1390000, 7, 2));
    await rest(t);
  });

  testWidgets('renewing, changing, removing and undoing', (t) async {
    final d = FakeDevice.full(), app = await start(t, d, tab: Tab.renewals);
    await tap(t, find.text('Car insurance'));
    await shot(t, 'life-renewal');
    await tap(t, find.text('7 days'));
    expect(app.book.renewal('a2')!.remind, [30]);
    await tap(t, find.text('I have renewed it'));
    await t.enterText(find.widgetWithText(TextField, '₹14,200 last time'), '13900');
    await shot(t, 'life-renewed');
    await tap(t, find.text('Save'));
    expect((app.book.renewal('a2')!.due, app.book.renewal('a2')!.cost), ('2028-01-07', 1390000));
    await tap(t, find.text('Undo'));
    expect(app.book.renewal('a2')!.due, '2027-01-07');
    await tap(t, find.text('PUC certificate'));
    await tap(t, find.text('Remove'));
    await tap(t, find.text('Yes, remove it'));
    expect(app.book.renewal('a1'), null);
    await tap(t, find.text('Undo'));
    expect(app.book.renewal('a1')!.name, 'PUC certificate');
    await tap(t, find.text('Vehicle'));
    expect(find.text('Health insurance'), findsNothing);
  });

  testWidgets('typing one in', (t) async {
    final d = FakeDevice(), app = await start(t, d, tab: Tab.renewals);
    await shot(t, 'life-renewals-empty');
    await tap(t, key('Add something'));
    await tap(t, find.text('Type a renewal date'));
    await shot(t, 'life-new');
    await tap(t, find.text('Two-wheeler insurance'));
    await shot(t, 'life-new-form');
    await tap(t, find.text('Save'));
    expect(find.text('Choose the day it ends.'), findsOneWidget);
    expect(app.book.renewals, isEmpty);
  });

  testWidgets('IDs stay locked until the phone says yes', (t) async {
    final d = FakeDevice.full()..lock = Unlocked.refused, app = await start(t, d, tab: Tab.documents);
    await tap(t, find.text('PAN card'));
    expect(find.text('ABCDE1234F'), findsNothing);
    await shot(t, 'life-locked');
    await tap(t, find.text('Unlock'));
    expect(find.text('It is still locked. Try again.'), findsOneWidget);
    d.lock = Unlocked.open;
    await tap(t, find.text('Unlock'));
    expect(find.text('ABCDE1234F'), findsOneWidget);
    expect(app.unlocked, true);
    await shot(t, 'life-paper');
    app.lock();
    await settle(t);
    expect(find.text('ABCDE1234F'), findsNothing);
  });

  testWidgets('the number is painted over before sharing', (t) async {
    final d = FakeDevice.full()..photos.add((name: 'p.jpg', bytes: (await t.runAsync(picture))!));
    d.written.add('INCOME TAX DEPARTMENT\nABCDE1234F');
    final app = await start(t, d, tab: Tab.documents);
    app.unlocked = true;
    // Each letter is 20 wide, at 100 from the top.
    readLetters = (bytes, w, h) async => [for (final (i, c) in 'ABCDE1234F'.codeUnits.indexed) ...[c, 100 + i * 20, 118 + i * 20, 100, 130]];
    await tap(t, key('Add something'));
    await tap(t, find.text('Photograph a document'));
    await tap(t, find.text('Save'));
    final p = app.book.papers.firstWhere((p) => p.pages.isNotEmpty);
    expect((p.kind.id, p.number, p.due), ('pan', 'ABCDE1234F', ''));
    await tap(t, find.text('PAN card'));
    await tap(t, find.text('Share'));
    await shot(t, 'life-share');
    expect(find.text('This is what they get'), findsOneWidget);
    expect(d.sent, isEmpty);
    await tap(t, find.text('Share'));
    await t.runAsync(() async {
      final image = (await pictureOf(d.sent.single.bytes))!, b = (await image.toByteData())!;
      int at(int x, int y) => b.getUint8((y * image.width + x) * 4);
      expect([for (var i = 0; i < 10; i++) at(109 + i * 20, 122) < 60], [for (var i = 0; i < 10; i++) i < 6]);
    });
    await rest(t);
    // Without the number on the page it does not go out.
    readLetters = (bytes, w, h) async => [];
    d.sent.clear();
    await tap(t, find.text('Share'));
    expect(find.textContaining('could not be found on the page'), findsOneWidget);
    expect(d.sent, isEmpty);
  });

  testWidgets('a PDF with a password', (t) async {
    final d = FakeDevice(phone: true), app = await start(t, d, tab: Tab.documents);
    d.photos.add((name: 'policy.pdf', bytes: File('test/statements/sbi.pdf').readAsBytesSync()));
    await shot(t, 'life-documents-empty');
    await tap(t, find.text('Add a document'));
    await tap(t, find.text('Choose a file'));
    expect(find.text('This file has a password'), findsOneWidget);
    await shot(t, 'life-password');
    await tap(t, find.text('Open'));
    expect(find.text('This file has a password'), findsOneWidget);
    expect(app.book.papers, isEmpty);
  });

  testWidgets('the year on Today opens a month', (t) async {
    final d = FakeDevice.full(), app = await start(t, d, tab: Tab.today), year = app.book.thisMonth.substring(0, 4);
    expect(find.text(year), findsWidgets);
    await tap(t, find.bySemanticsLabel(RegExp('^March $year')));
    expect((app.tab, app.month), (Tab.home, '$year-03'));
    app.go(Tab.today);
    await settle(t);
    await tap(t, find.text('Safe to spend today'));
    expect((app.tab, app.month), (Tab.home, app.book.thisMonth));
  });

  testWidgets('parts go and come back as they were', (t) async {
    final d = FakeDevice.full(), app = await start(t, d, tab: Tab.setup);
    await shot(t, 'life-setup');
    await tap(t, key('Money'));
    expect((app.shows(Part.money), find.text('Money').evaluate().length), (false, 1));
    await tap(t, find.text('Today'));
    expect(find.text('Safe to spend today'), findsNothing);
    await shot(t, 'life-today-no-money');
    app.go(Tab.setup);
    await settle(t);
    await tap(t, key('Renewals'));
    await tap(t, key('Documents'));
    await tap(t, find.text('Today'));
    expect(find.text('Everything is switched off'), findsOneWidget);
    await shot(t, 'life-all-off');
    for (final p in Part.values) {
      await app.setPart(p, true);
    }
    await settle(t);
    expect((app.book.renewals.length, app.book.papers.length), (7, 7));
    // With money alone, the plus button adds an expense at once.
    await app.setPart(Part.renewals, false);
    await app.setPart(Part.documents, false);
    await settle(t);
    await tap(t, key('Add something'));
    expect(find.text('What do you want to add?'), findsNothing);
  });

  testWidgets('the copy in Google Drive is off at first', (t) async {
    final d = FakeDevice.full();
    await start(t, d, tab: Tab.documents);
    expect(find.text('Kept on this device only'), findsOneWidget);
    await tap(t, find.text('A copy in your Google Drive'));
    await shot(t, 'life-copy');
    await tap(t, find.text('Choose the place'));
    expect(d.asked, contains('copyPapers true'));
    expect(find.text('On this device, with a copy in Google Drive'), findsOneWidget);
    await shot(t, 'life-copy-on');
    await tap(t, find.text('Turn off'));
    expect(find.text('Kept on this device only'), findsOneWidget);
  });

  testWidgets('finds documents and what ends', (t) async {
    final d = FakeDevice.full(), app = await start(t, d, tab: Tab.find);
    await t.enterText(find.byType(TextField).first, 'insurance');
    await settle(t);
    await shot(t, 'life-find');
    expect(find.text('Renewals'), findsWidgets);
    expect(find.text('Documents'), findsWidgets);
    expect(app.tab, Tab.find);
  });

  final missed = <String>{};
  for (final (name, size) in [('hi', const Size(390, 844)), ('hi-small', const Size(320, 568))]) {
    testWidgets('all of it in Hindi, $name', (t) async {
      final d = FakeDevice.full()..notes['language'] = 'hi', app = await start(t, d, size: size, tab: Tab.today);
      final context = t.element(find.byType(Shell));
      Future<void> look(String at) async {
        await settle(t);
        for (final w in t.widgetList<Txt>(find.byType(Txt, skipOffstage: false))) {
          if (RegExp('[A-Za-z]{3}').hasMatch(w.text) && say(w.text) == w.text) missed.add(w.text);
        }
        await shot(t, 'life-$name-$at');
      }

      Future<void> close() async {
        while (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
          await settle(t);
        }
      }

      await look('today');
      d.photos.add((name: 'photo.jpg', bytes: (await t.runAsync(picture))!));
      d.written.add(bill);
      await tap(t, key(say('Add something')));
      await look('add');
      await tap(t, find.text(say('Photograph a document')));
      await look('found');
      await tap(t, find.text(say('Change something')));
      await look('change');
      await close();
      app.go(Tab.renewals);
      await look('renewals');
      await tap(t, find.text(say('Rent agreement')));
      await look('renewal');
      await tap(t, find.text(say('I have renewed it')));
      await look('renewed');
      await close();
      await tap(t, key(say('Add something')));
      await tap(t, find.text(say('Type a renewal date')));
      await look('new');
      await close();
      app.go(Tab.documents);
      await look('documents');
      await tap(t, find.text(say('PAN card')));
      await look('locked');
      await tap(t, find.text(say('Unlock')));
      await look('paper');
      await tap(t, find.text(say('Change the details')));
      await look('details');
      await close();
      await tap(t, find.text(say('A copy in your Google Drive')));
      await look('copy');
      expect(missed.where((m) => !const {'Croma', 'ABCDE1234F'}.contains(m)), isEmpty);
    });
  }
}
