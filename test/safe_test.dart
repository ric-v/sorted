import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/core/intake.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/locked.dart';
import 'package:sorted/core/report.dart';
import 'package:sorted/device/android_device.dart';
import 'package:sorted/device/device.dart';
import 'package:sorted/device/files_io.dart';
import 'package:sorted/device/notices.dart';
import 'package:sorted/device/widget.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/say.dart';
import 'package:sorted/ui.dart';
import 'package:sorted/words.dart';

import 'android_device_test.dart' show Phone, base, kotak;
import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot, start;

/// The lock, the backup and the report of a wrong reading, on made-up data.
const _sms = 'Rs.240.00 debited from Kotak Bank A/c XX1111 to Copper Kettle on 26-12-26. UPI Ref 412345678901. Avl Bal Rs.4,960.00';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);
  setUp(Fold.open.clear);
  tearDown(() => speak('en'));
  final missed = <String>{};
  void hindi(WidgetTester t) {
    speak('hi');
    for (final w in t.widgetList<Txt>(find.byType(Txt))) {
      if (RegExp('[A-Za-z]{3}').hasMatch(say(w.text).replaceAll(RegExp('["“”]|Sorted|Google Drive|finance.json|SMS|GitHub|PUC|EPFO|English|Kotak|Copper Kettle( Cafe)?|Panda Bank'), ''))) missed.add('${w.text}  ->  ${say(w.text)}');
    }
    speak('en');
  }

  Future<void> tap(WidgetTester t, String s) async {
    await t.ensureVisible(find.text(s).last);
    await t.pumpAndSettle();
    await t.tap(find.text(s).last);
    await t.pumpAndSettle();
  }

  // ---- The file ----
  test('only the password opens a locked file', () {
    final data = Uint8List.fromList([for (var i = 0; i < 1000; i++) i * 7 & 255]), key = LockKey.of('correct horse', randomBytes(16), const [4, 8, 1]), b = lockUp(data, LockKey.fromText(key.toText()));
    expect(isLocked(b), true);
    expect(openUp(b, 'correct horse'), data);
    expect(openUp(lockUp(Uint8List(0), key), 'correct horse'), isEmpty);
    expect(lockUp(data, key), isNot(b), reason: 'each one starts at another place');
    expect(() => openUp(b, 'correct horsf'), throwsA(isA<WrongPassword>()));
    for (final at in [70, 500, b.length - 1]) {
      expect(() => openUp(Uint8List.fromList(b)..[at] ^= 1, 'correct horse'), throwsA(isA<NotABackup>()), reason: 'changed at $at');
    }
    expect(() => openUp(b.sublist(0, b.length - 40), 'correct horse'), throwsA(isA<NotABackup>()));
    expect(() => openUp(Uint8List.fromList(utf8.encode('{"format": "personal-finance"}')), 'x'), throwsA(isA<NotABackup>()));
    // A file that asks for far too much memory.
    expect(() => openUp(Uint8List.fromList(b)..[32] = 30, 'correct horse'), throwsA(isA<NotABackup>()));
  });

  test('the version in reports is the one that is built', () => expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+')));

  // ---- On a phone ----
  group('backup', () {
    final made = <Directory>[], open = <AndroidDevice>[];
    Future<(Phone, AndroidDevice, Directory)> phone({String? file}) async {
      final dir = Directory.systemTemp.createTempSync('safe'), p = Phone(dir);
      made.add(dir);
      if (file != null) File('${dir.path}/finance.json').writeAsStringSync(file);
      final d = AndroidDevice()..addListener(() {});
      open.add(d);
      await d.open();
      return (p, d, dir);
    }

    tearDown(() async {
      for (final d in open) {
        d.dispose();
      }
      open.clear();
      Files.home = null;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      for (final x in made) {
        x.deleteSync(recursive: true);
      }
      made.clear();
    });

    test('goes to a new phone with documents and receipts, and nothing of it can be read', () async {
      final (a, d, dir) = await phone(file: base);
      await a.tell('alert', ['sms', kotak, _sms, now]);
      final id = str(((d.state['entries'] as List).single as Json), 'id');
      File('${dir.path}/receipts/$id.jpg')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      await a.tell('receipt', [id, true]);
      await d.keepPaper('p1', {'name': 'PAN card', 'number': 'ABCDE1234F', 'pass': 'secret'}, [(name: 'x.jpg', bytes: Uint8List.fromList([255, 216, 9, 9]))]);
      await d.pref('renew:x', {'name': 'Passport', 'due': '2027-03-01'});
      await d.backupPassword('correct horse');
      await d.backupWeekly(true);
      await a.tell('picked', ['backup', 'content://b', 'com.google.android.apps.docs', '', '']);
      final st = map(d.state, 'backup')!;
      expect((st['error'], st['where'], a.weekly), ('', 'Google Drive', true));
      expect(map(st, 'counts'), {'payments': (jsonDecode(base)['transactions'] as List).length + 1, 'renewals': 1, 'documents': 1});
      expect(st.containsKey('key'), false);
      final data = Uint8List.fromList(a.cloud), plain = latin1.decode(data);
      for (final s in ['Copper', 'ABCDE1234F', 'transactions', 'PAN card']) {
        expect(plain, isNot(contains(s)));
      }
      // The password itself is nowhere on the phone.
      for (final f in dir.listSync(recursive: true).whereType<File>()) {
        expect(latin1.decode(f.readAsBytesSync()), isNot(contains('correct horse')), reason: f.path);
      }

      final (_, e, other) = await phone();
      await expectLater(e.lookIn(data, 'wrong horse'), throwsA(isA<WrongPassword>()));
      final f = await e.lookIn(data, 'correct horse');
      expect((f.fresh, f.payments, f.newPapers, f.renewals), (f.payments, whole(map(st, 'counts'), 'payments'), 1, 1));
      expect(await e.bringBack(f), true);
      expect((e.history!['rows'] as List).length, greaterThan(0));
      expect([for (final x in (e.state['entries'] as List).cast<Json>()) x['payee']], ['Copper Kettle']);
      expect(map(map(e.state, 'papers'), 'p1')!['number'], 'ABCDE1234F');
      expect(map(map(e.state, 'papers'), 'p1')!.containsKey('pass'), false);
      expect(File('${other.path}/receipts/$id.jpg').readAsBytesSync(), [1, 2, 3]);
      expect(map(e.state, 'receipts')!.keys, [id]);
      expect(map(map(e.state, 'prefs'), 'renew:x'), isNotNull);
      // A second time there is nothing new.
      final again = await e.lookIn(data, 'correct horse');
      expect((again.fresh, again.newPapers), (0, 0));
      expect(await e.bringBack(again), true);
      expect((e.state['entries'] as List), hasLength(1));
    });

    test('tries again when offline, and keeps a newer edit when it is brought back', () async {
      final (a, d, _) = await phone(file: base);
      await a.tell('alert', ['sms', kotak, _sms, now]);
      await d.backupPassword('correct horse');
      a.online = false;
      await a.tell('picked', ['backup', 'content://b', 'com.google.android.apps.docs', '', '']);
      expect(str(map(d.state, 'backup'), 'error'), contains('try again'));
      expect(await a.tell('backup'), false);
      a.online = true;
      expect(await a.tell('backup'), true);
      expect(str(map(d.state, 'backup'), 'error'), '');
      final data = Uint8List.fromList(a.cloud), id = str(((d.state['entries'] as List).single as Json), 'id');
      await d.edit(id, {'note': 'later'});
      expect(await d.bringBack(await d.lookIn(data, 'correct horse')), true);
      expect(((d.state['entries'] as List).single as Json)['note'], 'later');
      await d.stopBackup();
      expect((a.weekly, map(d.state, 'backup')!['on']), (false, null));
    });

    test('notifications and the widget can leave amounts out', () async {
      final (a, d, _) = await phone(file: base);
      a.widget = '';
      await d.setNote('quiet', 'yes');
      await d.setNote('widget', 'quiet');
      await a.tell('alert', ['sms', kotak, _sms, DateTime.now().millisecondsSinceEpoch]);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      final n = a.shown.entries.firstWhere((x) => x.key.startsWith('ask:')).value;
      expect(jsonEncode(n), isNot(contains('240')));
      expect(jsonEncode(n), isNot(contains('Copper')));
      expect((n['title'], (n['buttons'] as List).isEmpty), ('A payment to tag', false));
      expect(a.widget, allOf(contains('Add a payment'), isNot(contains('₹'))));
    });
  });

  test('a quiet notice and widget have no amount', () {
    final d = FakeDevice(phone: true), n = evening(Ledger(jsonEncode(d.ledger.d)), now).quiet.toMap();
    expect(jsonEncode(n), isNot(contains('₹')));
    expect(widgetDays(d.state, d.history, now, quiet: true).every((x) => x['sum'] == ''), true);
  });

  // ---- The lock ----
  testWidgets('the app opens behind its lock, and asks again after a while away', (t) async {
    final d = FakeDevice(phone: true)..notes['lock'] = 'on'..lock = Unlocked.refused;
    final app = await start(t, d, tab: Tab.today);
    expect(find.text('Sorted is locked'), findsOneWidget);
    hindi(t);
    await shot(t, 'lock');
    await tap(t, 'Unlock');
    expect(app.closed, true);
    d.lock = Unlocked.open;
    await tap(t, 'Unlock');
    expect(find.text('Sorted is locked'), findsNothing);

    void go(List<AppLifecycleState> l) {
      for (final s in l) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
    }

    const out = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused], back = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];
    go([...out, ...back]);
    await t.pumpAndSettle();
    expect(app.closed, false, reason: 'not a minute yet');
    // At once, with a sheet open.
    app.setLockAfter(0);
    app.ask.value = 'quick';
    await t.pumpAndSettle();
    d.lock = Unlocked.refused;
    go([...out, AppLifecycleState.hidden]);
    expect(app.closed, true, reason: 'before the first picture');
    go([AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await t.pumpAndSettle();
    expect(find.text('Sorted is locked').hitTestable(), findsOneWidget);
    expect(find.byType(TextField).hitTestable(), findsNothing);
    d.lock = Unlocked.noLock;
    await tap(t, 'Unlock');
    expect(app.closed, false, reason: 'a phone without a lock any more');
  });

  testWidgets('what a notification asks for waits for the lock', (t) async {
    final d = _Asked()..notes['lock'] = 'on'..lock = Unlocked.refused, app = await start(t, d, tab: Tab.today);
    expect((app.tab, d.page), (Tab.today, 'renewals'));
    d.lock = Unlocked.open;
    await tap(t, 'Unlock');
    expect(app.tab, Tab.renewals);
  });

  testWidgets('the lock is set in Setup', (t) async {
    final d = FakeDevice(phone: true)..lock = Unlocked.noLock, app = await start(t, d, tab: Tab.setup);
    await tap(t, 'Lock Sorted');
    await tap(t, 'Ask before it opens');
    expect(app.lockOn, false);
    expect(find.textContaining('no screen lock'), findsOneWidget);
    hindi(t);
    d.lock = Unlocked.open;
    await tap(t, 'Ask before it opens');
    await tap(t, '10 minutes');
    await tap(t, 'Hide it in recent apps');
    await tap(t, 'Hide amounts in notifications');
    await tap(t, 'Hide the amount on the widget');
    expect([for (final k in ['lock', 'lockAfter', 'secure', 'quiet', 'widget']) d.notes[k]], ['on', '10', 'on', 'yes', 'quiet']);
    expect(d.asked, contains('secure'));
    hindi(t);
    await shot(t, 'lock-setup');
  });

  // ---- The backup, tapped through ----
  testWidgets('a backup is made, looked at and brought back', (t) async {
    final d = FakeDevice.full(), app = await start(t, d, tab: Tab.setup);
    hindi(t);
    await tap(t, 'Backup');
    await shot(t, 'backup-new');
    hindi(t);
    await t.enterText(find.byType(TextField).at(1), 'short');
    await tap(t, 'Choose where to keep it');
    expect(find.textContaining('at least 8'), findsOneWidget);
    hindi(t);
    await t.enterText(find.byType(TextField).at(1), 'right one');
    await tap(t, 'Choose where to keep it');
    expect(find.text('The two are not the same.'), findsOneWidget);
    hindi(t);
    await t.enterText(find.byType(TextField).at(2), 'right one');
    await tap(t, 'Choose where to keep it');
    expect(find.text('3,912'), findsOneWidget);
    await shot(t, 'backup');
    hindi(t);
    d
      ..backupFile = lockUp(Uint8List(3), LockKey.of('x', Uint8List(16), const [4, 1, 1]))
      ..found = Found(made: now, payments: 3912, fresh: 212, renewals: 9, papers: {'a': <String, dynamic>{}, 'b': <String, dynamic>{}}, newPapers: 2);
    await tap(t, 'Bring a backup back');
    hindi(t);
    await t.enterText(find.byType(TextField).last, 'nope');
    await tap(t, 'Open it');
    expect(find.text('That is not its password.'), findsOneWidget);
    hindi(t);
    await t.enterText(find.byType(TextField).last, 'right one');
    await tap(t, 'Open it');
    expect(find.text('212 payments are new here'), findsOneWidget);
    await shot(t, 'bring-back');
    hindi(t);
    await tap(t, 'Bring it back');
    expect((d.asked.last, app.done?.text), ('bringBack', '212 payments brought back'));
    await tap(t, 'Change the password');
    hindi(t);
    await tap(t, 'Save');
    await t.tap(find.bySemanticsLabel('Close').last);
    await t.pumpAndSettle();
    d.backupFile = Uint8List(200);
    await tap(t, 'Bring a backup back');
    expect(find.textContaining('not a backup of Sorted'), findsOneWidget);
    hindi(t);
    await t.pump(const Duration(seconds: 9));
  });

  testWidgets('a new phone can start from a backup', (t) async {
    final d = FakeDevice(file: false, phone: true);
    await start(t, d, guide: true);
    await tap(t, 'I already use Sorted');
    hindi(t);
    expect(find.text('I have a locked backup'), findsOneWidget);
  });

  // ---- A wrong reading ----
  test('a report has nothing of yours in it', () {
    for (final (s, want) in [
      (_sms, 'Rs.000.00 debited from Kotak Bank A/c XX0000 to Abcdef Abcdef on 00-00-00. UPI Ref 000000000000. Avl Bal Rs.0,000.00'),
      ('INR 99 spent on HDFC Bank Card x1234 at GREEN PANTRY on 26-Dec-26. Not you? SMS BLOCK 1234 to 7300000080', 'INR 00 spent on HDFC Bank Card x0000 at ABCDEF ABCDEF on 00-Jan-00. Not you? SMS BLOCK 0000 to 0000000000'),
      // A bank's name inside an address is part of the address, and May is a person here.
      ('Sent Rs 20 to info.kotak@okaxis by May Fernandes', 'Sent Rs 00 to info.abcdef@abcdef by Abcdef Abcdef'),
      ('आपके खाते से Rs.5 कटे', 'abcdef abcdef abcdef Rs.0 abcdef'),
    ]) {
      expect(covered(s).map((p) => p.text).join(), want);
    }
    final at = Uri.parse(issueFor(message: 'a ``` b', sender: 'KOTAKB', wrong: {Wrong.way, Wrong.amount}, app: 'Sorted 1'));
    expect((at.host, at.path, at.queryParameters['title']), ('github.com', '/ric-v/sorted/issues/new', 'Wrong reading of KOTAKB: The amount, In or out'));
    expect('```'.allMatches(at.queryParameters['body']!), hasLength(2));
  });

  test('what is put right stays, also when the same message is read again', () {
    final l = Ledger();
    takeIn(l, 'sms', false, 'SMS', kotak, _sms, now);
    final e = (l.d['entries'] as List).single as Json;
    expect(e['by'], 'KOTAKB');
    l.edit(str(e, 'id'), {'fix': true, 'paise': 2400, 'out': false, 'at': now - dayMs}, false, now);
    expect((e['paise'], e['out'], e['spending'], e['category'], e['at']), (2400, false, false, 'Money in', now - dayMs));
    takeIn(l, 'sms', false, 'SMS', kotak, _sms, now);
    expect(l.d['entries'], hasLength(1));
    // Without the mark an amount cannot be changed.
    l.edit(str(e, 'id'), {'paise': 1}, false, now);
    expect(e['paise'], 2400);
  });

  testWidgets('a wrong reading is fixed here and reported on GitHub', (t) async {
    final d = FakeDevice(phone: true);
    takeIn(d.ledger, 'sms', false, 'SMS', kotak, _sms, now);
    d.show();
    final app = await start(t, d, tab: Tab.today), id = str((d.ledger.d['entries'] as List).cast<Json>().firstWhere((e) => e['payee'] == 'Copper Kettle'), 'id');
    app.ask.value = id;
    await t.pumpAndSettle();
    await tap(t, 'Is something read wrong?');
    for (final s in ['The amount', 'Who it went to', 'The account', 'The date', 'In or out']) {
      await tap(t, s);
    }
    hindi(t);
    await tap(t, 'The date');
    await tap(t, 'The account');
    await tap(t, 'In or out');
    await shot(t, 'wrong');
    await t.enterText(find.byType(TextField).at(1), '24');
    await t.enterText(find.byType(TextField).at(2), 'Copper Kettle Cafe');
    await tap(t, 'See the report');
    final e = d.ledger.entry(id)!;
    expect((e['paise'], e['payee']), (2400, 'Copper Kettle Cafe'));
    hindi(t);
    await shot(t, 'report');
    await tap(t, 'Kotak');
    await tap(t, 'Open GitHub');
    final body = Uri.parse(d.shared).queryParameters['body']!;
    expect(body, contains('Rs.000.00 debited from *** Bank A/c XX0000 to Abcdef Abcdef'));
    for (final s in ['240', '1111', 'Copper', '4123', '4,960']) {
      expect(d.shared, isNot(contains(s)));
    }
    app.ask.value = id;
    await t.pumpAndSettle();
    await tap(t, 'Is something read wrong?');
    await tap(t, 'It is no payment');
    hindi(t);
    await tap(t, 'Only fix it');
    expect(d.ledger.entry(id)!['status'], 'ignored');
    await t.pump(const Duration(seconds: 9));
  });

  tearDownAll(() {
    // ignore: avoid_print
    print('MISSED\n${missed.join('\n')}');
    if (Platform.environment['STRICT'] != null) expect(missed, isEmpty);
  });
}

class _Asked extends FakeDevice {
  _Asked() : super(phone: true);
  String page = 'renewals';
  @override
  Future<String> wanted() async {
    final p = page;
    page = '';
    return p;
  }
}
