import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sorted/book.dart';
import 'package:sorted/core/categories.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/device/local_device.dart';
import 'package:sorted/device/pdf.dart';
import 'package:sorted/device/statements.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationSupportPath() async => dir;
}

class _Picker extends FileSelectorPlatform {
  String? next;
  @override
  Future<XFile?> openFile({List<XTypeGroup>? acceptedTypeGroups, String? initialDirectory, String? confirmButtonText}) async => next == null ? null : XFile(next!);
  @override
  Future<List<XFile>> openFiles({List<XTypeGroup>? acceptedTypeGroups, String? initialDirectory, String? confirmButtonText}) async => [XFile(next!)];
  @override
  Future<FileSaveLocation?> getSaveLocation({List<XTypeGroup>? acceptedTypeGroups, SaveDialogOptions options = const SaveDialogOptions()}) async => next == null ? null : FileSaveLocation(next!);
}

class _Online extends LocalDevice {
  _Online() : super(wait: Duration.zero);
  int loads = 0;
  bool offline = false;
  @override
  Future<String> fundList() async {
    loads++;
    if (offline) throw const SocketException('');
    return 'Scheme Code;ISIN Div Payout/ ISIN Growth;ISIN Div Reinvestment;Scheme Name;Net Asset Value;Date\n1;INF444D01AB1;-;River Fund;55.5;24-Dec-2026';
  }
}

class _Copies extends LocalDevice {
  _Copies() : super(wait: Duration.zero);
  Future<void> place(String at, String name) => paperPlace(at, name);
  Future<void> bring(Uint8List data) => takePapers(data);
  Future<bool> settled() => savePapers();
}

/// The computer version on real files: one finance.json in a synced folder, shared with another device.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late File file;
  final picker = _Picker();
  setUp(() {
    dir = Directory.systemTemp.createTempSync('sorted');
    file = File('${dir.path}/My Drive/finance.json')..createSync(recursive: true)..writeAsStringSync(File('test/sample.json').readAsStringSync());
    PathProviderPlatform.instance = _Paths('${dir.path}/app');
    FileSelectorPlatform.instance = picker;
    picker.next = file.path;
  });
  tearDown(() => dir.deleteSync(recursive: true));
  Future<LocalDevice> open() async {
    final d = LocalDevice(wait: Duration.zero);
    await d.open();
    return d;
  }

  Map<String, dynamic> inFile() => jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  Iterable<dynamic> rows() => inFile()['transactions'] as List;

  test('a PDF can be drawn and read at the same time', () async {
    final b = File('test/statements/hdfc.pdf').readAsBytesSync(), locked = File('test/statements/sbi.pdf').readAsBytesSync();
    final all = await Future.wait([
      for (var i = 0; i < 6; i++) ...[
        readPdf(b, '').then((l) => l.length),
        drawPage(b, '', 0).then((p) => p!.w),
        readPdf(locked, '').then((l) => -1, onError: (Object e) => 0),
      ],
    ]);
    expect({for (var i = 0; i < all.length; i += 3) (all[i] > 5, all[i + 1] > 1000, all[i + 2])}, {(true, true, 0)});
  });

  test('documents stay out of finance.json, and come back from a copy', () async {
    final photo = Uint8List.fromList([0xff, 0xd8, 0xff, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
    final d = _Copies();
    await d.open();
    await d.chooseFile();
    expect(await d.keepPaper('p1', {'kind': 'pan', 'name': 'PAN card', 'number': 'ABCDE1234F', 'pass': 'secret'}, [(name: 'photo.jpg', bytes: photo)]), true);
    expect(file.readAsStringSync(), isNot(contains('ABCDE1234F')));
    // It is there after a restart, with its picture.
    final again = _Copies();
    await again.open();
    final p = Book(again.state, again.history).paper('p1')!;
    expect((p.name, p.number), ('PAN card', 'ABCDE1234F'));
    expect(await again.paperPage(p.pages.single), photo);
    expect(await again.paperPage('../finance.json'), null);
    // Nothing is copied until it is switched on, then after each change.
    final to = File('${dir.path}/My Drive/sorted-documents.zip');
    expect(to.existsSync(), false);
    await again.place(to.path, 'My Drive');
    await again.keepPaper('p2', {'kind': 'car', 'name': 'Car insurance', 'due': '2027-01-07'}, [(name: 'photo.jpg', bytes: photo)]);
    await again.settled();
    final about = again.state['paperCopy'] as Map;
    expect((about['on'], about['waiting'], about['where']), (true, false, 'My Drive'));
    expect(utf8.decode(to.readAsBytesSync(), allowMalformed: true), isNot(contains('secret')));
    // A new phone takes the copy in, once.
    PathProviderPlatform.instance = _Paths('${dir.path}/new phone');
    final other = _Copies();
    await other.open();
    await other.bring(to.readAsBytesSync());
    expect([for (final x in Book(other.state, other.history).papers) x.name]..sort(), ['Car insurance', 'PAN card']);
    expect(await other.paperPage(Book(other.state, other.history).paper('p2')!.pages.single), photo);
    await other.bring(to.readAsBytesSync());
    expect((other.state['paperCopy'] as Map)['brought'], 0);
    await other.bring(Uint8List.fromList([1, 2, 3]));
    expect((other.state['papers'] as Map).length, 2);
    // Deleting one deletes its picture too.
    final page = Book(other.state, other.history).paper('p1')!.pages.single;
    await other.dropPaper('p1');
    expect(await other.paperPage(page), null);
    expect((other.state['papers'] as Map).keys, ['p2']);
  });

  test('fund values are fetched only when asked for, and once a day when that is on', () async {
    final f = inFile();
    f['holdings'] = [{'group': 'Mutual funds (CAS)', 'name': 'River Fund', 'type': 'Mutual fund', 'units': 10, 'invested': 400, 'value': 500, 'isin': 'INF444D01AB1', 'asset': 'mutual_fund', 'as_of': '2020-01-01', 'source': 'CAS'}];
    file.writeAsStringSync(jsonEncode(f));
    final d = _Online();
    await d.open();
    await d.chooseFile();
    await d.resumed();
    expect(d.loads, 0);
    expect(Book(d.state, d.history).worth.invested, 50000);
    expect(await d.fetchValues(), '');
    expect((d.loads, Book(d.state, d.history).worth.invested), (1, 55500));
    // The file keeps what the report said.
    expect(((inFile()['holdings'] as List).single as Json)['value'], 500);
    await d.fetchDaily(true);
    await d.resumed();
    expect(d.loads, 1);
    d.offline = true;
    expect(await d.fetchValues(), contains('Check the connection'));
    expect(Book(d.state, d.history).worth.invested, 55500);
    final again = _Online();
    await again.open();
    expect(Book(again.state, again.history).worth.invested, 55500);
  });

  test('changes reach the picked file, and what others wrote comes back', () async {
    final a = await open();
    expect(a.history, isNull);
    await a.chooseFile();
    expect(a.state['syncError'], '');
    expect(a.state['cloudWhere'], 'Google Drive');
    final before = rows().length;
    expect(await a.add({'payee': 'Corner Cafe', 'amount': 250, 'category': 'Eating out and delivery', 'account': 'Cash', 'note': '', 'tags': '', 'split': []}), true);
    await a.sync();
    expect(rows().length, before + 1);

    // Another device adds a row and changes a limit.
    final other = inFile(), row = Map<String, dynamic>.of((other['transactions'] as List).last as Map<String, dynamic>);
    (other['transactions'] as List).add({...row, 'id': 'other-1', 'payee': 'From elsewhere', 'updated_at': '2027-01-01T00:00:00Z'});
    file.writeAsStringSync(jsonEncode(other));
    await a.resumed();
    expect(Book(a.state, a.history).all.any((e) => e.payee == 'From elsewhere'), true);
    expect(rows().length, before + 2);
    expect(await a.copies(), isNotEmpty);
    a.dispose();

    // Opened again, everything is still there and nothing is counted twice.
    final b = await open();
    await b.sync();
    final cafe = Book(b.state, b.history).all.where((e) => e.payee == 'Corner Cafe' && e.paise == 25000 && e.account == 'Cash');
    expect(cafe.length, 1);
    expect(rows().length, before + 2);
    b.dispose();
  });

  test('a file that is not ours is left alone', () async {
    final a = await open();
    file.writeAsStringSync('{"hello": 1}');
    await a.chooseFile();
    expect(a.history, isNull);
    expect(a.state['histError'], isNotEmpty);
    expect(file.readAsStringSync(), '{"hello": 1}');
    file.writeAsStringSync(File('test/sample.json').readAsStringSync());
    await a.chooseFile();
    file.writeAsStringSync('half a fi');
    await a.pref('saving', 100);
    await a.sync();
    expect(a.state['syncError'], isNotEmpty);
    expect(file.readAsStringSync(), 'half a fi');
    a.dispose();
  });

  test('someone who starts new can open an older file later, and an emptied file is not taken', () async {
    final a = await open();
    await a.startFresh();
    expect((a.history != null, a.state['syncError'] ?? '', File('${dir.path}/app/finance.json').existsSync()), (true, '', true));
    await a.pref('inHand', 80000);
    await a.limit({'category': 'Groceries', 'limit': 6000, 'now': 0});
    await a.add({'payee': 'Corner Cafe', 'amount': 250, 'category': 'Eating out and delivery', 'account': 'SBI', 'note': '', 'tags': '', 'split': []});
    final before = rows().length;
    await a.chooseFile();
    expect((a.state['syncError'], rows().length), ('', before + 1));
    final b = Book(a.state, a.history);
    expect((b.loans.length, b.inHand, b.all.any((e) => e.payee == 'Corner Cafe')), (1, 8000000, true));

    final good = file.readAsStringSync(), empty = jsonDecode(good) as Map<String, dynamic>;
    empty['transactions'] = <dynamic>[];
    file.writeAsStringSync(jsonEncode(empty));
    await a.pref('saving', 100);
    await a.sync();
    expect(a.state['syncError'], isNotEmpty);
    expect(Book(a.state, a.history).all.length, greaterThan(before));
    a.dispose();
  });

  test('a monthly update is merged and keeps your edits', () async {
    final a = await open();
    await a.chooseFile();
    final e = Book(a.state, a.history).all.firstWhere((e) => e.onStatement && e.category == 'Shopping');
    await a.edit(e.id, {...e.toEdit(), 'category': 'Groceries'});
    await a.sync();
    final update = File('${dir.path}/finance-update.json')..writeAsStringSync(File('test/sample.json').readAsStringSync());
    picker.next = update.path;
    await a.loadUpdate();
    await a.sync();
    expect(Book(a.state, a.history).all.firstWhere((x) => x.day == e.day && x.payee == e.payee && x.paise == e.paise).category, 'Groceries');
    expect(a.state['cloud'], file.path);
    a.dispose();
  });

  test('statements added here reach a file that is chosen later, once', () async {
    final a = await open();
    picker.next = 'test/statements/sbi.xlsx';
    final s = await readStatement((await a.pickStatements()).single.bytes, '', '2026-12-27'), r = await a.addStatement(s, 'SBI', false);
    expect((r?.added, r?.pay, a.state['histError'] ?? ''), (4, 60000, ''));
    expect(File('test/statements/sbi.xlsx').existsSync(), true);
    expect((await a.addStatement(s, 'SBI', false))?.known, 4);
    expect(Book(a.state, a.history).all.length, 4);

    final before = rows().length, loans = (inFile()['loans'] as List).length;
    picker.next = file.path;
    await a.chooseFile();
    expect((a.state['syncError'], rows().length, (inFile()['loans'] as List).length), ('', before + 4, loans));
    expect(inFile().containsKey('part'), false);
    expect((inFile()['accounts'] as List).where((x) => (x as Map)['name'] == 'SBI').length, 1);
    await a.sync();
    expect(rows().length, before + 4);

    final e = Book(a.state, a.history).all.firstWhere((e) => e.payee == 'Meera Stores' && e.account == 'SBI');
    await a.edit(e.id, {...e.toEdit(), 'category': 'Shopping'});
    await a.sync();
    expect(await a.undoStatement(r!), true);
    await a.sync();
    expect(Book(a.state, a.history).all.any((e) => e.account == 'SBI'), false);
    a.dispose();
  });

  test('changed categories reach the file and another device', () async {
    final a = await open();
    picker.next = file.path;
    await a.chooseFile();
    final old = Book(a.state, a.history), n = old.all.where((e) => e.category == 'Shopping').length, sum = total(old.all);
    await a.category('School trip');
    await a.pref(lookId('School trip'), {'name': 'Trips', 'icon': 'bus', 'hue': 'teal', 'oneOff': true});
    await a.moveCategory('Shopping', 'School trip', {for (final e in old.all) if (e.category == 'Shopping') e.id: e.toEdit()});
    await a.sync();
    Json group() => (inFile()['categories'] as List).cast<Json>().firstWhere((c) => c['name'] == 'School trip');
    expect((n > 0, group()['group'], rows().where((r) => r['category'] == 'Shopping').length), (true, 'one_off', 0));
    // Its last save in the background has to be done, because both devices write through the same Files here.
    await Future<void>.delayed(Duration.zero);
    await a.sync();
    a.dispose();

    readLooks(null);
    PathProviderPlatform.instance = _Paths('${dir.path}/other');
    final b = await open();
    picker.next = file.path;
    await b.chooseFile();
    final now = Book(b.state, b.history), moved = now.all.where((e) => e.category == 'School trip');
    expect((moved.length, moved.first.group, categoryName('School trip'), total(now.all)), (n, Group.oneOff, 'Trips', sum));
    await b.pref(lookId('School trip'), {'name': 'Trips', 'oneOff': false});
    await b.sync();
    expect(group()['group'], 'everyday');
    b.dispose();
    readLooks(null);
  });
}
