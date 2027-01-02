import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import '../core/json.dart';
import '../core/locked.dart';
import '../core/renewals.dart' show renewPref;
import '../core/tables.dart' show StatementProblem;
import 'device.dart';
import 'files.dart';
import 'local_device.dart' show SaveProblem;
import 'papers.dart';

/// Everything in one file that only a password opens: finance.json, the documents and the photos of receipts.
///
/// What the password turns into stays in backup.json of the app, so that the backup of each week needs no typing. It is in no other file.
mixin Backup on Device, Papers {
  Json _b = {};
  static const _state = 'backup.json', backupName = 'sorted-backup.sorted';
  Future<void> _going = Future.value();

  /// finance.json as it is now, or null when there is none yet.
  @protected
  Future<String?> wholeFile();

  /// Merges a finance.json in.
  @protected
  Future<bool> takeFile(String text);

  /// The payments that have a photo of a receipt.
  @protected
  Iterable<String> get receiptIds => const [];
  @protected
  Future<void> receiptsBack(List<String> ids) async {}

  /// Without the key, which no screen needs.
  Json get backupState => {'backup': {..._b, 'ready': str(_b, 'key').isNotEmpty}..remove('key')};

  @protected
  Future<void> openBackup() async {
    try {
      _b = jsonDecode(await Files.read(_state) ?? '{}') as Json;
    } on FormatException {
      await Files.setAside(_state);
    }
    // It was cut off in the middle of one.
    _b.remove('busy');
  }

  Future<void> _put(Json changes) async {
    _b = {..._b, ...changes};
    await Files.write(_state, jsonEncode({..._b}..remove('busy')));
    show();
  }

  @override
  Future<void> backupPassword(String password) async => _put({'key': await compute((p) => LockKey.of(p, randomBytes(16)).toText(), password)});
  @override
  Future<void> backupWeekly(bool on) async {
    await _put({'weekly': on});
    planBackup(yes(_b, 'on') && on);
  }

  @override
  Future<void> stopBackup() async {
    planBackup(false);
    _b = {};
    await Files.delete(_state);
    show();
  }

  /// Switches the backup of each week on or off, where the device can do that.
  @protected
  void planBackup(bool on) {}
  @protected
  Future<void> writeBackup(String at, Uint8List data) => Files.writeBytesAt(at, data);

  @protected
  Future<void> backupPlaceIs(String at, String place) async {
    await _put({'on': true, 'to': at, 'where': place, 'error': ''});
    planBackup(yes(_b, 'weekly'));
    await backUp();
  }

  @protected
  Future<void> backupProblem(String text) => _put({'error': text});

  @override
  Future<bool> backUp() {
    final r = _going.then((_) => _backUp());
    _going = r.then((_) {});
    return r;
  }

  Future<bool> _backUp() async {
    final key = str(_b, 'key'), to = str(_b, 'to');
    if (key.isEmpty || to.isEmpty) return true;
    _b = {..._b, 'busy': true};
    show();
    try {
      final text = await wholeFile();
      final (about, files) = await papersToPack();
      final photos = <(String, Uint8List)>[];
      for (final id in receiptIds) {
        final b = await Files.readBytes(_receipt(id));
        if (b != null) photos.add((id, b));
      }
      final (data, counts) = await compute(_make, (text: text, papers: about, files: files, receipts: photos, key: key, now: now));
      await writeBackup(to, data);
      await _put({'busy': false, 'at': now, 'size': data.length, 'error': '', 'counts': counts});
      return true;
    } on SaveProblem catch (e) {
      await _put({'busy': false, 'error': e.again ? 'The last backup was not saved. Sorted will try again.' : 'The app lost access to the backup. Choose its place again.'});
      return !e.again;
    } on StatementProblem catch (e) {
      await _put({'busy': false, 'error': e.text});
    } catch (e) {
      debugPrint('no backup: ${e.runtimeType}');
      await _put({'busy': false, 'error': 'The last backup was not saved. Try again, or choose another place.'});
    }
    return true;
  }

  static String _receipt(String id) => 'receipts/${id.replaceAll(RegExp('[^A-Za-z0-9-]'), '_')}.jpg';

  @override
  Future<Uint8List?> pickBackup() async => (await Files.pickAny(any: true)).firstOrNull?.bytes;
  @override
  Future<Found> lookIn(Uint8List data, String password) async => compute(_look, (data, password, await wholeFile(), jsonEncode(paperState['papers'])));

  @override
  Future<bool> bringBack(Found f) async {
    if (f.text.isNotEmpty && !await takeFile(f.text)) return false;
    if (f.papers.isNotEmpty && !await bringIn(f.papers, f.files)) return false;
    final had = receiptIds.toSet(), ids = <String>[];
    for (final e in f.receipts.entries) {
      if (had.contains(e.key)) continue;
      await Files.writeBytes(_receipt(e.key), e.value);
      ids.add(e.key);
    }
    if (ids.isNotEmpty) await receiptsBack(ids);
    return true;
  }
}

typedef _Parts = ({String? text, String papers, List<(String, Uint8List)> files, List<(String, Uint8List)> receipts, String key, int now});

Json _countsOf(String? text, String papers) {
  final f = text == null ? null : jsonDecode(text) as Json;
  return {
    'payments': (list(f, 'transactions') ?? const []).length,
    'renewals': (list(f, 'settings') ?? const []).where((x) => x is Map && '${x['id']}'.startsWith(renewPref) && x['value'] is Map).length,
    'documents': (jsonDecode(papers) as Json).length,
  };
}

(Uint8List, Json) _make(_Parts p) {
  final counts = _countsOf(p.text, p.papers), a = Archive()
    ..addFile(ArchiveFile.string('about.json', jsonEncode({'sorted': 1, 'made': p.now, ...counts})))
    ..addFile(ArchiveFile.string('documents.json', p.papers));
  if (p.text != null) a.addFile(ArchiveFile.string('finance.json', p.text!));
  // Pictures and PDFs are packed already.
  for (final (folder, l) in [('papers', p.files), ('receipts', p.receipts)]) {
    for (final (name, b) in l) {
      a.addFile(ArchiveFile.noCompress('$folder/$name', b.length, b));
    }
  }
  return (lockUp(ZipEncoder().encodeBytes(a), LockKey.fromText(p.key)), counts);
}

Found _look((Uint8List, String, String?, String) x) {
  final zip = ZipDecoder().decodeBytes(openUp(x.$1, x.$2));
  String? text(String name) => switch (zip.findFile(name)?.readBytes()) { final b? => utf8.decode(b), _ => null };
  final about = text('about.json');
  if (about == null) throw const NotABackup();
  final a = jsonDecode(about) as Json;
  // Made by a later version, in a way that this one does not know.
  if (whole(a, 'sorted') != 1) throw const StatementProblem('This backup is from a newer Sorted. Update the app first.');
  final file = text('finance.json') ?? '', papers = jsonDecode(text('documents.json') ?? '{}') as Json, files = <String, Uint8List>{}, receipts = <String, Uint8List>{};
  for (final f in zip.files) {
    if (!f.isFile) continue;
    if (f.name.startsWith('papers/')) files[f.name.substring(7)] = f.readBytes()!;
    if (f.name.startsWith('receipts/') && _rowId.hasMatch(f.name.substring(9))) receipts[f.name.substring(9)] = f.readBytes()!;
  }
  Set<String> ids(String? s) => s == null || s.isEmpty ? const {} : {for (final t in (jsonDecode(s) as Json)['transactions'] as List? ?? const []) '${(t as Map)['id']}'};
  final there = ids(file), here = ids(x.$3), counts = _countsOf(file.isEmpty ? null : file, jsonEncode(papers)), have = jsonDecode(x.$4) as Json;
  return Found(text: file, papers: papers, files: files, receipts: receipts, made: whole(a, 'made'), payments: there.length, renewals: whole(counts, 'renewals'), fresh: there.difference(here).length, newPapers: papers.keys.where((k) => !have.containsKey(k)).length);
}

final _rowId = RegExp(r'^[\w:-]{1,80}$');
