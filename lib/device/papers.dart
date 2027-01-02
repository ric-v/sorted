import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import '../core/json.dart';
import '../core/statement.dart';
import '../core/tables.dart';
import 'device.dart';
import 'files.dart';
import 'local_device.dart';
import 'ocr.dart';
import 'pdf.dart';

/// Documents of a device: papers.json says what they are, and the folder "papers" has their pictures and PDFs.
/// Neither is part of finance.json, so nothing about an ID leaves the device with it.
mixin Papers on Device {
  Json _papers = {}, _copy = {};
  Future<void> _turn = Future.value();
  static const _list = 'papers.json', _state = 'papers-copy.json', _folder = 'papers', copyName = 'sorted-documents.zip';

  /// More than this in one copy would be too much for the memory of small phones.
  static const _most = 150000000;

  @protected
  int get now;
  @protected
  void show();

  @override
  bool get keepsPapers => Files.keepsBytes;

  Json get paperState => {'papers': _papers, 'paperCopy': _copy};

  @protected
  Future<void> openPapers() async {
    if (!keepsPapers) return;
    _papers = await _read(_list);
    _copy = await _read(_state);
  }

  static Future<Json> _read(String name) async {
    try {
      return jsonDecode(await Files.read(name) ?? '{}') as Json;
    } on FormatException {
      await Files.setAside(name);
      return {};
    }
  }

  /// One change at a time, so that an older list never lands last.
  Future<bool> _change(Future<void> Function() run) {
    final r = _turn.then((_) async {
      try {
        await run();
        return true;
      } catch (e) {
        debugPrint('document not saved: ${e.runtimeType}');
        return false;
      } finally {
        show();
      }
    });
    _turn = r;
    return r;
  }

  Future<void> _write(Json next) async {
    await Files.write(_list, jsonEncode(next));
    _papers = next;
    if (yes(_copy, 'on')) {
      await _note({'waiting': true});
      queuePapers();
    }
  }

  Future<void> _note(Json changes) async {
    _copy = {..._copy, ...changes};
    await Files.write(_state, jsonEncode(_copy));
  }

  @override
  Future<bool> keepPaper(String id, Json paper, [List<Picked> pages = const []]) => _change(() async {
    final names = [...?list(paper, 'pages')];
    for (final p in pages) {
      final kind = isPdf(p.bytes) ? 'pdf' : p.bytes.length > 3 && p.bytes[0] == 0x89 ? 'png' : 'jpg', name = '$id-${names.length + 1}-${now.toRadixString(36)}.$kind';
      await Files.writeBytes('$_folder/$name', p.bytes);
      names.add(name);
    }
    final gone = {...?list(map(_papers, id), 'pages')}.difference({...names});
    await _write({..._papers, id: {...paper, 'pages': names, 'ut': now}});
    for (final x in gone) {
      await Files.delete('$_folder/$x');
    }
  });

  @override
  Future<void> dropPaper(String id) => _change(() async {
    final x = map(_papers, id);
    await _write({..._papers}..remove(id));
    for (final p in list(x, 'pages') ?? const []) {
      await Files.delete('$_folder/$p');
    }
  });

  @override
  Future<Uint8List?> paperPage(String name) => _named.hasMatch(name) ? Files.readBytes('$_folder/$name') : Future.value();
  static final _named = RegExp(r'^[\w-]{1,80}\.(?:jpg|png|pdf)$'), _id = RegExp(r'^[\w-]{1,40}$');

  @override
  Future<Picked?> pickPaper() async {
    final l = await Files.pickAny(papers: true);
    return l.isEmpty ? null : l.first;
  }

  @override
  Future<bool> share(List<Picked> files) => Files.share(files);

  @override
  Future<bool> saveFile(Picked f) async {
    if (!Files.linked) return share([f]);
    final at = await Files.placeFor(f.name);
    if (at == null) return false;
    await Files.writeBytesAt(at, f.bytes);
    return true;
  }

  @override
  Future<List<String>> linesOfPaper(Uint8List bytes, String password) async {
    var lines = isPicture(bytes) ? const <TextLine>[] : await readPdf(bytes, password);
    if (lines.length < 5 && readLetters != null) {
      if (isPicture(bytes)) {
        lines = await linesInPicture(bytes, 0, 0, 0);
      } else {
        // The first pages have it all. The rest of a policy is small print.
        for (var i = 0; i < 3; i++) {
          final p = await drawPage(bytes, password, i);
          if (p == null) break;
          lines = [...lines, ...await linesInPicture(p.data, p.w, p.h, i)];
        }
      }
    }
    return [for (final l in lines) if (l.page < 4) l.text];
  }

  // ---- The copy somewhere else ----
  /// Asks for the place of the copy. The answer comes to [paperPlace].
  @protected
  Future<void> askPaperPlace() async {}
  @protected
  Future<void> writePapers(String at, Uint8List data) => Files.writeBytesAt(at, data);

  /// Copies soon.
  @protected
  void queuePapers() => savePapers();

  @override
  Future<void> copyPapers(bool on) => on ? askPaperPlace() : _change(() => _note({'on': false, 'waiting': false, 'error': ''}));

  @protected
  Future<void> paperPlace(String at, String place) async {
    await _change(() => _note({'on': true, 'to': at, 'where': place, 'waiting': true, 'error': ''}));
    // The first copy at once, so that you see that it works.
    if (!await savePapers()) queuePapers();
  }

  @protected
  Future<void> paperProblem(String text) => _change(() => _note({'error': text}));

  /// Writes the copy if something changed. False when it is worth trying again.
  @protected
  Future<bool> savePapers() async {
    var again = false;
    await _change(() async {
      if (!yes(_copy, 'on') || !yes(_copy, 'waiting')) return;
      try {
        await writePapers(str(_copy, 'to'), await _pack());
        await _note({'waiting': false, 'at': now, 'error': ''});
      } on SaveProblem catch (e) {
        again = e.again;
        await _note({'error': e.text});
      } on StatementProblem catch (e) {
        await _note({'error': e.text});
      } catch (_) {
        again = true;
        await _note({'error': 'The copy of your documents could not be saved. Sorted will try again.'});
      }
    });
    return !again;
  }

  /// All documents in one zip. Pictures and PDFs are packed already, so they go in as they are.
  Future<Uint8List> _pack() async => compute(zipPapers, await papersToPack());

  /// What a copy has in it: the list without passwords, and the files by name.
  @protected
  Future<(String, List<(String, Uint8List)>)> papersToPack() async {
    final files = <(String, Uint8List)>[];
    var size = 0;
    for (final x in _papers.values.cast<Json>()) {
      for (final p in list(x, 'pages') ?? const []) {
        final b = await Files.readBytes('$_folder/$p');
        if (b == null) continue;
        if ((size += b.length) > _most) throw const StatementProblem('Your documents are too large for one copy. Remove a large PDF, or save it yourself.');
        files.add(('$p', b));
      }
    }
    // The password of a PDF stays on the phone.
    final about = {for (final e in _papers.entries) e.key: {...e.value as Json, if (str(e.value as Json, 'pass').isNotEmpty) 'needsPass': true}..remove('pass')};
    return (jsonEncode(about), files);
  }

  /// Takes in a copy. What is here already stays, unless the copy has a newer version.
  @protected
  Future<void> takePapers(Uint8List data) async {
    var n = 0;
    final ok = await _change(() async {
      n = await _takeIn(await compute(unzipPapers, data));
      await _note({'brought': n, 'error': ''});
    });
    if (!ok) await paperProblem('That file is not a copy of your documents. Nothing was changed.');
  }

  /// The same for documents that are unpacked already. False when they could not be saved.
  @protected
  Future<bool> bringIn(Json about, Map<String, Uint8List> files) => _change(() => _takeIn((about, files)));

  Future<int> _takeIn((Json, Map<String, Uint8List>) x) async {
    final (about, files) = x;
    final next = {..._papers};
    var n = 0;
    for (final e in about.entries) {
      final x = e.value, had = map(_papers, e.key);
      if (x is! Map || !_id.hasMatch(e.key) || had != null && whole(had, 'ut') >= whole(x.cast(), 'ut')) continue;
      final pages = [for (final p in x['pages'] is List ? x['pages'] as List : const []) if (_named.hasMatch('$p') && files.containsKey('$p')) '$p'];
      if (pages.isEmpty) continue;
      for (final p in pages) {
        await Files.writeBytes('$_folder/$p', files[p]!);
      }
      next[e.key] = {...x.cast<String, dynamic>(), 'pages': pages, 'pass': ?had?['pass']};
      n++;
    }
    if (n > 0) await _write(next);
    return n;
  }
}

Uint8List zipPapers((String, List<(String, Uint8List)>) x) {
  final a = Archive()..addFile(ArchiveFile.string('documents.json', x.$1));
  for (final (name, b) in x.$2) {
    a.addFile(ArchiveFile.noCompress('papers/$name', b.length, b));
  }
  return ZipEncoder().encodeBytes(a);
}

(Json, Map<String, Uint8List>) unzipPapers(Uint8List b) {
  final zip = ZipDecoder().decodeBytes(b), about = zip.findFile('documents.json');
  if (about == null || about.size > 5000000) throw const FormatException('no list');
  final files = <String, Uint8List>{};
  var size = 0;
  for (final f in zip.files) {
    if (!f.isFile || !f.name.startsWith('papers/')) continue;
    if ((size += f.size) > Papers._most * 2) throw const FormatException('too large');
    files[f.name.substring(7)] = f.readBytes()!;
  }
  return (jsonDecode(utf8.decode(about.readBytes()!)) as Json, files);
}
