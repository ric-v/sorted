import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Files on a computer or an iPhone.
class Files {
  /// Can keep pictures and PDFs in a folder of the app.
  static const keepsBytes = true;
  static final linked = Platform.isLinux || Platform.isMacOS || Platform.isWindows;

  /// Where the app keeps its own files. Android says so itself, because it also works without a window.
  static String? home;
  static Future<String> _home() async => home ?? (await getApplicationSupportDirectory()).path;
  static Future<File> _own(String name) async => File('${await _home()}/$name');

  /// The app's own files. Written beside the old one first, so that a crash never leaves half a file.
  static Future<String?> read(String name) async {
    final f = await _own(name);
    return await f.exists() ? f.readAsString() : null;
  }

  static Future<void> write(String name, String text) async => _replace(await _own(name), text);
  static Future<void> _replace(File f, String text) async {
    await f.parent.create(recursive: true);
    final part = File('${f.path}.part');
    await part.writeAsString(text, flush: true);
    await part.rename(f.path);
  }

  static Future<void> delete(String name) async {
    final f = await _own(name);
    if (await f.exists()) await f.delete();
  }

  static Future<void> rename(String name, String to) async {
    final f = await _own(name);
    if (await f.exists()) await f.rename((await _own(to)).path);
  }

  /// A file of its own kind, such as a photo, in a folder of the app.
  static Future<Uint8List?> readBytes(String name) async {
    final f = await _own(name);
    return await f.exists() ? f.readAsBytes() : null;
  }

  static Future<void> writeBytes(String name, List<int> data) async {
    final f = await _own(name), part = File('${f.path}.part');
    await f.parent.create(recursive: true);
    await part.writeAsBytes(data, flush: true);
    await part.rename(f.path);
  }

  static Future<void> setAside(String name) async => (await _own(name)).rename((await _own('${DateTime.now().millisecondsSinceEpoch}-unreadable-$name')).path);

  // ---- The file you picked ----
  static Future<Uint8List> readAt(String path) => File(path).readAsBytes();
  static Future<void> deleteAt(String path) => File(path).delete();

  /// Writes in place, because a synced or remote folder may not allow a rename, and checks what arrived.
  static Future<void> writeAt(String path, String text) async {
    await File(path).writeAsString(text, flush: true);
    if (await File(path).readAsString() != text) throw const FileSystemException('differs');
  }

  static String placeOf(String path) {
    final p = path.toLowerCase();
    return p.contains('onedrive') ? 'OneDrive' : p.contains('dropbox') ? 'Dropbox' : p.contains('mobile documents') || p.contains('icloud') ? 'iCloud Drive' : p.contains('google') || p.contains('drive') ? 'Google Drive' : File(path).parent.path;
  }

  static const _json = XTypeGroup(label: 'finance.json', extensions: ['json'], mimeTypes: ['application/json'], uniformTypeIdentifiers: ['public.json']);
  static Future<({String text, String path})?> pick() async {
    final f = await openFile(acceptedTypeGroups: const [_json]);
    return f == null ? null : (text: utf8.decode(await f.readAsBytes()), path: f.path);
  }

  /// Any files, because phones and browsers name the kinds of a statement in many ways.
  static Future<List<({String name, Uint8List bytes})>> pickAny({bool papers = false, bool zip = false, bool any = false}) async {
    const kinds = XTypeGroup(label: 'Statements', extensions: ['pdf', 'xlsx', 'xls', 'csv', 'txt'], uniformTypeIdentifiers: ['com.adobe.pdf', 'org.openxmlformats.spreadsheetml.sheet', 'com.microsoft.excel.xls', 'public.comma-separated-values-text', 'public.plain-text']);
    const archive = XTypeGroup(label: 'Copy of documents', extensions: ['zip'], mimeTypes: ['application/zip', 'application/octet-stream'], uniformTypeIdentifiers: ['public.zip-archive']);
    const pictures = XTypeGroup(label: 'Documents', extensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp'], mimeTypes: ['application/pdf', 'image/*'], uniformTypeIdentifiers: ['com.adobe.pdf', 'public.image']);
    final files = any ? [?await openFile()] : papers || zip ? [?await openFile(acceptedTypeGroups: [if (papers) pictures else archive])] : await openFiles(acceptedTypeGroups: Platform.isAndroid ? const [] : const [kinds]), out = [for (final f in files) (name: f.name, bytes: await f.readAsBytes())];
    // Phones hand over a copy. It is not needed any more.
    if (!linked) {
      for (final f in files) {
        try {
          await File(f.path).delete();
        } on FileSystemException {
          // It was not a copy, or it is gone already.
        }
      }
    }
    return out;
  }

  /// One file of any kind, and its place where that stays open to the app.
  static Future<({String at, String where, Uint8List bytes})?> pickWhole() async {
    final f = await openFile();
    return f == null ? null : (at: linked ? f.path : '', where: linked ? placeOf(f.path) : '', bytes: await f.readAsBytes());
  }

  /// Writes any file at a place you chose, and checks what arrived.
  static Future<void> writeBytesAt(String path, List<int> data) async {
    await File(path).writeAsBytes(data, flush: true);
    if (await File(path).length() != data.length) throw const FileSystemException('differs');
  }

  /// A place for a file of this name, on a computer. Null when it was called off.
  static Future<String?> placeFor(String name) async => (await getSaveLocation(suggestedName: name))?.path;

  /// Hands files to an app that you pick. They wait in a folder of their own, which is emptied before the next time.
  static Future<bool> share(List<({String name, Uint8List bytes})> files) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/share');
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final out = <XFile>[];
    for (final f in files) {
      final at = File('${dir.path}/${f.name}');
      await at.writeAsBytes(f.bytes, flush: true);
      out.add(XFile(at.path, mimeType: mimeOf(f.name)));
    }
    if (Platform.isLinux) return false;
    return (await SharePlus.instance.share(ShareParams(files: out))).status != ShareResultStatus.unavailable;
  }

  /// Asks where to save. Returns the place, or null when it was called off.
  static Future<String?> save(String name, String text) async {
    if (!linked) {
      final f = await _own(name);
      await _replace(f, text);
      final r = await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/json')]));
      return r.status == ShareResultStatus.dismissed ? null : 'the place you chose';
    }
    final to = await getSaveLocation(suggestedName: name, acceptedTypeGroups: const [_json]);
    if (to == null) return null;
    await writeAt(to.path, text);
    return to.path;
  }

  // ---- Earlier versions: the last 10, and one a day for 30 days ----
  static Future<Directory> _copies() async => Directory('${await _home()}/copies').create(recursive: true);
  static Future<List<String>> copies() async => [await for (final f in (await _copies()).list()) if (f.path.endsWith('.gz')) f.uri.pathSegments.last]..sort((a, b) => b.compareTo(a));
  static Future<String> copy(String name) async => utf8.decode(gzip.decode(await File('${(await _copies()).path}/$name').readAsBytes()));
  static Future<void> keep(String text) async {
    final dir = await _copies(), days = <int>{};
    await File('${dir.path}/${DateTime.now().millisecondsSinceEpoch}.gz').writeAsBytes(gzip.encode(utf8.encode(text)), flush: true);
    for (final (n, name) in (await copies()).indexed) {
      final first = days.add((int.tryParse(name.split('.').first) ?? 0) ~/ 86400000);
      if (n >= 10 && !(first && days.length <= 30)) await File('${dir.path}/$name').delete();
    }
  }
}

String mimeOf(String name) => switch (name.split('.').last.toLowerCase()) { 'pdf' => 'application/pdf', 'png' => 'image/png', 'webp' => 'image/webp', 'zip' => 'application/zip', 'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', _ => 'image/jpeg' };
