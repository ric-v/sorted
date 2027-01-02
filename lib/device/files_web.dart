import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:web/web.dart' as web;

/// Files in a browser. The data stays in this browser until you save a copy.
class Files {
  static const linked = false, keepsBytes = false;
  static String? home;
  static String _key(String name) => 'sorted:$name';
  static Future<String?> read(String name) async => web.window.localStorage.getItem(_key(name));
  static Future<void> write(String name, String text) async => web.window.localStorage.setItem(_key(name), text);
  static Future<void> delete(String name) async => web.window.localStorage.removeItem(_key(name));
  static Future<void> rename(String name, String to) async {}
  static Future<void> setAside(String name) async {
    final s = await read(name);
    if (s != null) await write('unreadable-$name', s);
    await delete(name);
  }

  static Future<Uint8List> readAt(String path) => throw UnsupportedError('no linked file');
  static Future<void> deleteAt(String path) => throw UnsupportedError('no linked file');
  static Future<void> writeAt(String path, String text) => throw UnsupportedError('no linked file');
  static String placeOf(String path) => 'this browser';

  static Future<({String text, String path})?> pick() async {
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'finance.json', extensions: ['json'], mimeTypes: ['application/json'])]);
    return f == null ? null : (text: utf8.decode(await f.readAsBytes()), path: '');
  }

  static Future<({String at, String where, Uint8List bytes})?> pickWhole() async {
    final f = await openFile();
    return f == null ? null : (at: '', where: '', bytes: await f.readAsBytes());
  }

  /// Any files, because phones and browsers name the kinds of a statement in many ways.
  static Future<List<({String name, Uint8List bytes})>> pickAny({bool papers = false, bool zip = false, bool any = false}) async {
    return [for (final f in await openFiles(acceptedTypeGroups: const [XTypeGroup(label: 'Statements', extensions: ['pdf', 'xlsx', 'xls', 'csv', 'txt'])])) (name: f.name, bytes: await f.readAsBytes())];
  }

  static Future<Uint8List?> readBytes(String name) async => null;
  static Future<void> writeBytes(String name, List<int> data) => throw UnsupportedError('no files');
  static Future<void> writeBytesAt(String path, List<int> data) => throw UnsupportedError('no linked file');
  static Future<String?> placeFor(String name) async => null;
  static Future<bool> share(List<({String name, Uint8List bytes})> files) async => false;

  static Future<String?> save(String name, String text) async {
    await XFile.fromData(utf8.encode(text), mimeType: 'application/json', name: name).saveTo(name);
    return 'your downloads';
  }

  static Future<List<String>> copies() async => const [];
  static Future<String> copy(String name) => throw UnsupportedError('no copies');
  static Future<void> keep(String text) async {}
}
