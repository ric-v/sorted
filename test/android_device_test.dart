import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/device/android_device.dart';
import 'package:sorted/device/files_io.dart';

final base = File('test/sample.json').readAsStringSync();
const kotak = 'AX-KOTAKB-S', pay = 'com.pay', eating = 'Eating out and delivery';

/// A pretend phone with a pretend cloud file.
class Phone {
  Phone(this.dir) {
    messenger.setMockMethodCallHandler(const MethodChannel('sorted/phone'), _call);
    messenger.setMockMethodCallHandler(const MethodChannel('sorted/files'), _call);
  }
  static final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final Directory dir;
  final rights = <String, dynamic>{'allowed': true, 'smsAllowed': true, 'notify': true, 'battery': true};
  final shown = <String, Json>{}, inbox = <List<Object?>>[], opened = <Object?>[], calls = <String>[];
  final notes = <String, String>{};

  /// Whether the backup of each week is planned.
  bool weekly = false;
  List<Object?> watching = const [], alarms = const [];
  List<int> cloud = [];

  /// What the home screen widget says, or null when there is none.
  String? widget;
  List<List<Object?>> offered = const [];
  int writes = 0, planned = 0;

  /// How often the notification that stays was asked to show.
  int stays = 0;

  /// The next write stops after so many bytes.
  int? cut;
  bool online = true, access = true;

  Directory get outside => Directory('${dir.path}/ext')..createSync();

  Future<Object?> _call(MethodCall c) async {
    final a = c.arguments is List ? c.arguments as List : const [];
    calls.add(c.method);
    switch (c.method) {
      case 'places':
        return [dir.path, outside.path];
      case 'rights':
        return rights;
      case 'apps':
        return [['com.hdfc', 'HDFC Bank'], ['com.upi', 'Google Pay'], ['com.game', 'Chess']];
      case 'note':
        return notes[a[0]];
      case 'setNote':
        notes[a[0] as String] = a[1] as String;
      case 'weekly':
        weekly = a[0] == true;
      case 'hasWidget':
        return widget != null;
      case 'widget':
        widget = a[0] as String;
      case 'stay':
        stays++;
      case 'offered':
        return offered;
      case 'watch':
        watching = a;
      case 'alarms':
        alarms = a;
      case 'schedule':
        planned++;
      case 'notify':
        shown[(a[0] as Map)['tag'] as String] = jsonDecode(jsonEncode(a[0])) as Json;
      case 'cancel':
        shown.remove(a[0]);
      case 'smsList':
        return [for (final m in inbox) if ((m[2] as int) > (a[0] as int)) m.sublist(0, 3)];
      case 'smsBody':
        opened.add(a[0]);
        return inbox.firstWhere((m) => m[0] == a[0])[3];
      case 'readFile':
        if (a[1] == true && !online) throw PlatformException(code: 'offline');
        if (!access) throw PlatformException(code: 'access');
        return Uint8List.fromList(cloud);
      case 'writeFile':
        if (a[2] == true && !online) throw PlatformException(code: 'offline');
        writes++;
        final data = a[1] as Uint8List, n = cut;
        cut = null;
        cloud = n == null ? data : data.sublist(0, n);
        if (n != null) throw PlatformException(code: 'failed');
    }
    return null;
  }

  /// Sends an event as the Java side does, and waits for the answer.
  Future<Object?> tell(String what, [List<Object?>? args]) {
    final done = Completer<Object?>();
    const codec = StandardMethodCodec();
    messenger.handlePlatformMessage('sorted/phone', codec.encodeMethodCall(MethodCall(what, args)), (d) => done.complete(d == null ? null : codec.decodeEnvelope(d)));
    return done.future;
  }

  String get text => utf8.decode(cloud);
  set text(String s) => cloud = utf8.encode(s);
  List<Json> get rows => ((jsonDecode(text) as Json)['transactions'] as List).cast<Json>();
  bool has(String payee) => rows.any((r) => r['payee'] == payee);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Phone phone;
  late AndroidDevice d;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('phone');
    phone = Phone(dir);
  });
  tearDown(() {
    d.dispose();
    Files.home = null;
    dir.deleteSync(recursive: true);
  });

  File own(String name) => File('${dir.path}/$name');
  Json ledger() => jsonDecode(own('ledger.json').readAsStringSync()) as Json;
  List<Json> entries() => (ledger()['entries'] as List).cast<Json>();
  String error() => str(ledger(), 'syncError');
  Future<void> start([Json l = const {}]) async {
    if (l.isNotEmpty) own('ledger.json').writeAsStringSync(jsonEncode(l));
    d = AndroidDevice();
    await phone.tell('wake');
  }

  Future<void> add(String payee) => d.add({'amount': 12.25, 'payee': payee, 'category': 'Groceries', 'account': 'Cash'});
  Future<Object?> sync() => phone.tell('sync');
  int now() => DateTime.now().millisecondsSinceEpoch;
  Future<void> bank(String body, {String from = kotak, int ago = 0}) => phone.tell('alert', ['sms', from, body, now() - ago]);
  String paid(String to, {String ref = '636112345678', String amount = '250.00'}) => 'Sent Rs.$amount from Kotak Bank AC X1111 to $to on 26-12-26.UPI Ref $ref.';

  group('alerts without a window', () {
    test('a bank SMS becomes a payment, with a question', () async {
      await start();
      expect(await phone.tell('isBank', [kotak]), true);
      expect(await phone.tell('isBank', ['VM-SWIGGY-S']), false);
      await bank(paid('somebody@ybl'));
      expect(entries().single['paise'], 25000);
      final n = phone.shown.values.single;
      expect([n['title'], n['text'], n['plain'], n['once']], ['₹250 to somebody@ybl', 'What was it for?', 'A payment to tag', true]);
      expect([for (final b in n['buttons'] as List) b['label']], ['Eating out', 'Groceries', 'Shopping']);
      expect(d.state, isEmpty, reason: 'nothing is worked out for pages nobody sees');

      // A tap on a button of the question.
      await phone.tell('tag', [entries().single['id'], 'Groceries']);
      expect([entries().single['category'], phone.shown], ['Groceries', isEmpty]);
      await bank(paid('somebody@ybl', ref: '636112345679', amount: '90.00'));
      expect([entries().last['category'], phone.shown], ['Groceries', isEmpty], reason: 'it knows the payee now');
    });
    test('a payment that no alert told about is named in the evening', () async {
      await start();
      await bank('Rs.100.00 debited from Kotak Bank A/c XX1111 to Lotus Books on 26-12-26. Avl Bal Rs.5000.00', ago: 7200000);
      await bank('Rs.300.00 debited from Kotak Bank A/c XX1111 to Green Basket on 26-12-26. Avl Bal Rs.4460.00', ago: 3600000);
      await phone.tell('evening');
      expect(phone.shown['daily']!['text'], endsWith('₹240 from Kotak is not listed.'));
    });
    test('the widget follows a payment, also without a window', () async {
      phone.widget = '';
      await start({'prefs': {'inHand': {'value': 50000, 'ut': 1000}}});
      await Future<void>.delayed(const Duration(milliseconds: 600));
      final before = phone.widget;
      await bank(paid('somebody@ybl'));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(before, contains('Safe to spend today'));
      expect(phone.widget, isNot(before));
    });
    test('the notification that stays takes what is typed into it', () async {
      await start({'prefs': {'inHand': {'value': 50000, 'ut': 1000}}});
      expect(phone.widget, null);
      await d.setNote('stay', 'on|safe|add,sort|back');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      final w = (jsonDecode(phone.widget!) as Json), s = w['stay'] as Json;
      expect((phone.stays, (s['buttons'] as List).join(','), s['back'], ((s['days'] as List).first as Json)['line']), (1, 'add,sort', true, 'Safe to spend today'));
      final said = await phone.tell('typed', ['250 lunch']) as List;
      expect(said.first, '₹250 added, Eating out');
      expect(said[1], endsWith('for today'));
      expect((entries().length, entries().last['paise'], entries().last['category'], said[2]), (1, 25000, eating, entries().last['id']));
      expect((jsonDecode(phone.widget!) as Json), isNot(w), reason: 'the new amount is there before the answer');
      await phone.tell('undoTyped', [said[2]]);
      expect(entries().last['status'], 'ignored');
      expect(await phone.tell('typed', ['lunch']), ['There was no amount in that', 'An amount and what for: 250 lunch', '']);
      expect(entries(), hasLength(1));
      await d.setNote('quiet', 'yes');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(jsonEncode((jsonDecode(phone.widget!) as Json)['stay']), isNot(contains('₹')));
      expect((await phone.tell('typed', ['90 tea']) as List).take(2), ['Added', 'In Cash']);
      await d.setNote('stay', 'off|safe|add,sort|back');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect((jsonDecode(phone.widget!) as Json)['stay'], null, reason: 'that takes it away');
    });
    test('what another app shared is read once it is asked for', () async {
      await start();
      phone
        ..offered = [['content://x/1', 'statement.csv']]
        ..cloud = [1, 2, 3];
      final f = await d.offered();
      expect((f.single.name, [...f.single.bytes].join(' ')), ('statement.csv', '1 2 3'));
    });
    test('a login code leaves nothing but a count', () async {
      await start();
      await bank('445566 is your OTP for Rs.90 at X on Kotak Bank card. Do not share');
      expect([entries(), phone.shown, (ledger()['stats'] as Json)['codes']], [isEmpty, isEmpty, 1]);
      expect([for (final f in dir.listSync(recursive: true).whereType<File>()) f.readAsStringSync()].join(), isNot(contains('445566')));
    });
    test('only apps that are on are read', () async {
      await start();
      await phone.tell('alert', [pay, 'Google Pay', 'You paid ₹80.00 to Varun Tester', now()]);
      expect(own('ledger.json').existsSync() ? entries() : const <Json>[], isEmpty);
      await d.ask('source', [pay, 'Google Pay', true, true]);
      expect(phone.watching, [pay]);
      await phone.tell('alert', [pay, 'Google Pay', 'You paid ₹80.00 to Varun Tester', now()]);
      expect(entries().single['payee'], 'Varun Tester');
      await phone.tell('alert', [pay, 'Google Pay', 'Sensitive notification content hidden', now()]);
      expect([entries().length, ledger()['hidden']], [1, {pay: 1}]);
      await d.ask('source', [pay, 'Google Pay', true, false]);
      expect([phone.watching, ledger()['hidden']], [isEmpty, isEmpty]);
    });
    test('an alert from hours ago is taken in quietly', () async {
      await start();
      await bank(paid('somebody@ybl'), ago: 2 * 3600000);
      expect([entries().length, phone.shown], [1, isEmpty]);
    });
    test('alerts at the same moment are all kept', () async {
      await start();
      await Future.wait([for (var i = 0; i < 30; i++) bank(paid('p$i@ybl', ref: '${636112340000 + i}', amount: '${i + 1}.00'))]);
      expect(entries().length, 30);
    });
    test('a new card bill, and the salary', () async {
      await start();
      final due = dayAt(now() + 10 * dayMs).split('-');
      await bank('HDFC Bank Credit Card XX1234 Statement: Total due: Rs.43,000.00 Min due: Rs.2,150.00 Pay by ${due.reversed.join('-')}', from: 'VM-HDFCBK-S');
      final n = phone.shown.values.single;
      expect([n['title'], n['channel'], str(n, 'text').startsWith('Due on ${int.parse(due[2])} ')], ['HDFC card bill: ₹43,000', 'newbill', true]);
      phone.shown.clear();
      await start({...ledger(), 'salary': {'account': 'IDFC Bank', 'paise': 12000000}});
      await bank('INR 1,20,000.00 credited to your IDFC FIRST Bank Ac X2222 on 31-12-26. Avl Bal INR 1,40,000.00', from: 'JX-IDFCFB-S');
      expect(phone.shown['payday']?['lines'], ['₹1,20,000. Tap for your payday steps.'], reason: '${entries().last}');
    });
  });

  group('past SMS', () {
    List<Object?> msg(int id, String from, String body, int ago) => [id, from, now() - ago, body];
    test('are read once, and only those of banks are opened', () async {
      own('finance.json').writeAsStringSync(base);
      phone.inbox.addAll([
        msg(1, '+919876543210', 'hello', 3 * 3600000),
        msg(2, kotak, paid('late@ybl'), 2 * 3600000),
        msg(3, 'AX-KOTAKB-P', 'An offer', 3600000),
      ]);
      await start();
      expect(phone.opened, [2]);
      expect([entries().single['payee'], (ledger()['sms'] as Json)['found']], ['late@ybl', 1]);
      expect(phone.shown, isEmpty);
      await phone.tell('wake');
      expect(phone.opened, [2], reason: 'not again');
      phone.inbox.add(msg(4, kotak, paid('missed@ybl', ref: '636112345999', amount: '75.00'), 0));
      await phone.tell('wake');
      expect(entries().last['payee'], 'missed@ybl');
    });
    test('of the last 90 days are read when someone starts new, and saved to their own file', () async {
      const sbi = 'VK-SBIUPI-S';
      String sent(String to, int n) => 'Dear UPI user A/C X1234 debited by $n.0 on date 17Dec26 trf to $to Refno 41821234567$n -SBI';
      phone.inbox.addAll([msg(1, sbi, sent('TOO OLD', 1), 95 * dayMs), msg(2, sbi, sent('CORNER CAFE', 2), 60 * dayMs), msg(3, 'VM-SBILIF-S', 'Your policy', dayMs), msg(4, sbi, sent('MEERA', 3), dayMs)]);
      await start();
      expect([phone.opened, d.history], [isEmpty, isNull]);
      await d.startFresh();
      expect(phone.opened, [2, 4]);
      expect([for (final e in entries()) (e['payee'], e['account'])], [('CORNER CAFE', 'SBI'), ('MEERA', 'SBI')]);
      await d.startFresh();
      expect(entries().length, 2, reason: 'a second tap changes nothing');
      await d.pref('inHand', 80000);
      await phone.tell('picked', ['make', 'content://x', 'com.google.android.apps.docs.storage', '', '']);
      expect((error(), phone.has('CORNER CAFE'), phone.rows.length), ('', true, 2));
      expect([for (final s in (jsonDecode(phone.text) as Json)['settings'] as List) (s as Map)['id']], contains('inHand'));
    });
    test('of a sender that no list has are read only after you name the bank', () async {
      String sent(String to, int n) => 'A/c XX1234 debited Rs.$n.00 on 20-12-26 to $to';
      phone.inbox.addAll([msg(1, 'AD-MYCOOP-S', sent('TOO OLD', 1), 95 * dayMs), msg(2, 'AD-MYCOOP-S', sent('CORNER CAFE', 2), 40 * dayMs), msg(3, 'JD-MYCOOP-S', '123456 is your OTP', dayMs), msg(4, 'VM-SHOPPY-S', 'Your order', dayMs), msg(5, '+919800000000', 'hello', dayMs)]);
      await start();
      await d.startFresh();
      expect([phone.opened, (ledger()['sms'] as Json)['others']], [isEmpty, {'MYCOOP': 2}]);
      expect(jsonDecode(await d.ask('senders') as String), {'MYCOOP': 2, 'SHOPPY': 1});
      expect(await phone.tell('isBank', ['AD-MYCOOP-S']), false);
      await d.ask('addSender', ['MYCOOP', 'Town Co-op']);
      expect(phone.opened, [2, 3]);
      expect([for (final e in entries()) (e['payee'], e['account'])], [('CORNER CAFE', 'Town Co-op')]);
      expect((ledger()['sms'] as Json)['others'], isEmpty);
      expect(await phone.tell('isBank', ['AD-MYCOOP-S']), true);
    });
    test('wait for the statements, and stop when switched off', () async {
      phone.inbox.add(msg(1, kotak, paid('late@ybl'), 3600000));
      await start();
      expect(phone.calls, isNot(contains('smsList')));
      await d.ask('sms', [false]);
      expect(await phone.tell('isBank', [kotak]), false);
      await bank(paid('x@ybl'));
      expect(entries(), isEmpty);
      phone.rights['smsAllowed'] = false;
      await phone.tell('rights');
      await d.ask('sms', [true]);
      expect(phone.calls.last, 'askSms');
      expect(d.about['smsRefused'], false);
      await phone.tell('smsAsked');
      expect(d.about['smsRefused'], true);
      phone.rights['smsAllowed'] = true;
      await phone.tell('smsAsked');
      expect(await phone.tell('isBank', [kotak]), true);
    });
  });

  test('bank and UPI apps start switched on once alerts are allowed, and only then', () async {
    phone.rights['allowed'] = false;
    await start();
    await d.ask('askNotifications');
    await d.resumed();
    expect((ledger()['sources'] as Map), isEmpty);
    phone.rights['allowed'] = true;
    await d.resumed();
    expect((ledger()['sources'] as Map).keys, ['com.hdfc', 'com.upi']);
    expect(phone.watching, ['com.hdfc', 'com.upi']);
    await d.ask('source', ['com.hdfc', 'HDFC Bank', true, false]);
    await d.ask('source', ['com.upi', 'Google Pay', true, false]);
    await d.resumed();
    expect((ledger()['sources'] as Map), isEmpty);
  });

  group('reminders', () {
    test('are set, changed and switched off', () async {
      await start();
      DateTime t(int i) => DateTime.fromMillisecondsSinceEpoch(phone.alarms[i]! as int);
      expect([t(0).hour, t(1).hour, t(1).isAfter(DateTime.now())], [9, 22, true]);
      await phone.tell('clock', [20, 15]);
      expect([t(1).hour, t(1).minute], [20, 15]);
      final n = phone.calls.where((c) => c == 'alarms').length;
      await phone.tell('wake');
      expect(phone.calls.where((c) => c == 'alarms').length, n, reason: 'the same times are not set again');
      await phone.tell('evening');
      expect([phone.shown['daily']?['title'], phone.shown['daily']?['text']], ['Anything missing from today?', 'Nothing spent today. Tap to finish the day.']);
      phone.shown.clear();
      await d.ask('remind', [false]);
      expect(phone.alarms[1], 0);
      await phone.tell('evening');
      expect(phone.shown, isEmpty);
    });
    test('the morning note names a bill due tomorrow', () async {
      await start();
      await d.bill({'name': 'Gym', 'amount': 1500, 'due': dayAt(now() + dayMs)});
      await d.ask('option', ['week', false]);
      phone.rights['notify'] = false;
      await phone.tell('morning');
      expect(phone.shown, isEmpty);
      phone.rights['notify'] = true;
      await phone.tell('morning');
      expect([phone.shown['morning']?['title'], phone.shown['morning']?['lines']], ['A payment is coming up', ['Gym, ₹1,500 tomorrow']]);
    });
  });

  test('an update from the Java versions keeps everything', () async {
    const old = '{"entries":[{"id":"abc1","at":1798270000000,"paise":5000,"out":true,"payee":"from before","account":"Cash","ref":"","spending":true,"category":"Groceries","status":"ok","text":"","note":"","src":[]}],"sources":{"$pay":{"label":"Google Pay","bank":true}},"cloud":"content://x","cloudWhere":"Google Drive","remind":{"on":true,"h":21,"m":30}}';
    own('ledger.json').writeAsStringSync('{"entries":[{"cut o');
    own('ledger.json.bak').writeAsStringSync(old);
    own('finance.json').writeAsStringSync(base);
    own('history.json').writeAsStringSync('{"v":2}');
    own('last.json').writeAsStringSync('{}');
    await start();
    expect([entries().single['payee'], ledger()['cloud'], phone.watching], ['from before', 'content://x', [pay]]);
    expect(own('ledger-before-0.3.json').readAsStringSync(), old);
    expect([for (final f in ['history.json', 'last.json', 'ledger.json.bak']) own(f).existsSync()], [false, false, false]);
    expect(DateTime.fromMillisecondsSinceEpoch(phone.alarms[1]! as int).minute, 30);
    d.addListener(() {});
    await d.open();
    expect([d.state['full'], (d.history!['rows'] as List).length], [true, (jsonDecode(base)['transactions'] as List).length]);
  });

  group('saving to the shared file', () {
    setUp(() async {
      await start({'entries': [{'id': 'abc1', 'at': 1798270000000, 'paise': 5000, 'out': true, 'payee': 'from before', 'account': 'Cash', 'ref': '', 'spending': true, 'category': 'Groceries', 'status': 'ok', 'text': '', 'note': '', 'src': <dynamic>[]}], 'file': 'content://old.csv'});
      expect([await sync(), phone.writes], [true, 0], reason: 'nothing before a file is chosen');
      File('${phone.outside.path}/finance.json').writeAsStringSync(base);
      await d.resumed();
      expect([File('${phone.outside.path}/finance.json').existsSync(), d.history != null], [false, true], reason: 'taken in over USB');
      await phone.tell('picked', ['make', 'content://x', 'com.google.android.apps.docs.storage', '', '']);
    });

    test('a new file is filled, and written only when needed', () async {
      expect([error(), ledger()['cloudWhere'], ledger().containsKey('made'), ledger()['pending']], ['', 'Google Drive', false, false]);
      expect([phone.has('from before'), phone.rows.length], [true, (jsonDecode(base)['transactions'] as List).length + 1]);
      final w = phone.writes;
      expect([await sync(), phone.writes], [true, w]);
      final planned = phone.planned;
      await add('p');
      expect([phone.planned > planned, ledger()['pending']], [true, true]);
    });
    test('a save that was cut off is reported and repaired', () async {
      await add('p-one');
      phone.cut = 100000;
      expect([await sync(), error(), phone.cloud.length], [false, isNotEmpty, 100000]);
      expect([await sync(), error(), phone.has('p-one')], [true, '', true]);
    });
    test('offline waits', () async {
      phone.online = false;
      await add('p-two');
      final w = phone.writes;
      expect([await sync(), phone.writes, error()], [false, w, contains('No connection')]);
      phone.online = true;
      expect([await sync(), phone.has('p-two'), error()], [true, true, '']);
    });
    test('a wrong or lost file is left alone', () async {
      final good = phone.cloud;
      for (final (i, x) in ['', 'hello', '{"format":"other"}'].indexed) {
        phone.text = x;
        await add('w-$i');
        final w = phone.writes;
        expect([await sync(), phone.writes, phone.text, error()], [true, w, x, isNotEmpty], reason: x);
      }
      phone.access = false;
      expect([await sync(), error()], [true, contains('Choose it again')]);
      phone
        ..access = true
        ..cloud = good;
      await sync();
      expect([['w-0', 'w-1', 'w-2'].every(phone.has), error()], [true, '']);
      expect((await d.copies()).length, greaterThanOrEqualTo(1));
    });
    test('an old copy put back by someone gets the rows again', () async {
      await add('p-one');
      await sync();
      phone.text = base;
      await sync();
      expect([phone.has('from before'), phone.has('p-one')], [true, true]);
    });
    test('changes loaded while offline arrive later', () async {
      final g = jsonDecode(phone.text) as Json, t = (g['transactions'] as List).cast<Json>(), later = iso(now() + 5000), id = t[5]['id'];
      t[5].addAll({'category': 'Health', 'updated_at': later});
      t.add({...t[5], 'id': 'brandnew', 'date': '2026-12-25'});
      g.addAll({'goals': ['new goal'], 'updated_at': later});
      phone.online = false;
      final usb = File('${phone.outside.path}/finance.json')..writeAsStringSync(jsonEncode(g));
      await d.resumed();
      expect(jsonEncode(d.history), contains('brandnew'), reason: 'shown at once');
      phone.online = true;
      await add('p-late');
      await sync();
      expect([phone.rows.firstWhere((r) => r['id'] == id)['category'], phone.rows.any((r) => r['id'] == 'brandnew'), phone.text.contains('new goal'), phone.has('p-late'), own('loaded.json').existsSync()], ['Health', true, true, true, false]);
      usb.writeAsStringSync('junk');
      final w = phone.writes;
      await d.resumed();
      await sync();
      expect([phone.writes, usb.existsSync()], [w, true]);
    });
    test('nothing is lost while it saves, and no change waits long', () async {
      var stop = false, worst = 0;
      final coming = () async {
        for (var i = 0; i < 40; i++) {
          final t = Stopwatch()..start();
          await add('busy$i');
          worst = max(worst, t.elapsedMilliseconds);
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
        stop = true;
      }();
      while (!stop) {
        await sync();
      }
      await coming;
      await sync();
      expect([for (var i = 0; i < 40; i++) if (!phone.has('busy$i')) i], isEmpty);
      expect([entries().where((e) => '${e['payee']}'.startsWith('busy')).length, error()], [40, '']);
      // ignore: avoid_print
      print('longest wait while saving, ms: $worst');
    });
    test('earlier versions are limited, and can be saved', () async {
      for (var i = 0; i < 15; i++) {
        await add('many$i');
        await sync();
      }
      final c = await d.copies();
      expect(c.length, lessThanOrEqualTo(11));
      final keep = phone.cloud;
      await phone.tell('picked', ['copy', 'content://y', 'com.android.externalstorage.documents', '', c.first]);
      expect([phone.has('many13'), phone.has('many14'), ledger()['dataWhere']], [true, false, 'this phone']);
      phone.cloud = keep;
      await phone.tell('picked', ['open', 'content://z', 'local', 'once', '']);
      expect([ledger()['cloud'], error()], ['content://x', contains('does not let the app save')]);
    });
    test('a monthly update opened from Drive', () async {
      final keep = phone.cloud, up = jsonDecode(base) as Json;
      up.addAll({'updated_at': iso(now() + 60000), 'goals': ['from the update']});
      phone.text = jsonEncode(up);
      await phone.tell('picked', ['update', 'content://u', '', '', '']);
      phone.cloud = keep;
      await sync();
      expect([phone.text.contains('from the update'), phone.has('from before')], [true, true]);
      phone.text = 'not a file';
      await phone.tell('picked', ['update', 'content://u', '', '', '']);
      expect(ledger()['histError'], isNotEmpty);
    });
  });

  test('receipts, and what Android asks once', () async {
    await start();
    await phone.tell('receipt', ['abc', true]);
    expect((ledger()['receipts'] as Json).keys, ['abc']);
    await phone.tell('receipt', ['def', false]);
    expect(ledger()['receiptError'], 'def');
    await d.ask('dropReceipt', ['abc']);
    expect([ledger()['receipts'], phone.calls.last], [isEmpty, 'dropReceipt']);
    await d.ask('askPost');
    expect(ledger()['askedPost'], true);
  });
}
