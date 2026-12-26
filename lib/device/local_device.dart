import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/bills.dart';
import '../core/finance_file.dart';
import '../core/json.dart';
import '../core/ledger.dart';
import '../core/rows.dart';
import '../core/similar.dart';
import 'device.dart';
import 'files.dart';

/// Keeps the ledger in the app's own files, and in step with the finance.json you picked.
class LocalDevice extends Device {
  LocalDevice({this.wait = const Duration(seconds: 2)});

  /// How long to wait after a change before the file is written, so that several changes go out together.
  final Duration wait;
  var _ledger = Ledger();
  StatementIndex? _index;
  Json _dup = {};
  Timer? _timer;
  Future<void> _busy = Future.value(), _saving = Future.value();
  bool _closed = false;

  @override
  bool get linksFile => Files.linked;

  int get _now => DateTime.now().millisecondsSinceEpoch;

  @override
  Future<void> open() async {
    final s = await Files.read('ledger.json');
    try {
      _ledger = Ledger(s);
    } catch (_) {
      // Never overwrite a file that cannot be read: set it aside.
      await Files.setAside('ledger.json');
    }
    final f = await Files.read('finance.json');
    if (f != null) {
      try {
        _setHistory(historyOf(jsonDecode(f) as Json));
      } on FormatException {
        await Files.setAside('finance.json');
      }
    }
    _show();
    if (_link.isNotEmpty) unawaited(sync());
  }

  @override
  Future<void> resumed() async {
    if (_link.isNotEmpty) await sync();
  }

  String get _link => str(_ledger.d, 'cloud');
  void _setHistory(Json h) {
    history = h;
    _index = StatementIndex(h);
  }

  /// One write at a time, each with the latest state, so that an older one never lands last.
  Future<void> _save() => _saving = _saving.catchError((_) {}).then((_) => Files.write('ledger.json', jsonEncode(_ledger.d)));

  void _show() {
    if (_closed) return;
    _dup = _index?.match(_ledger.entries) ?? {};
    final now = _now;
    state = {..._ledger.d, 'dup': _dup, 'now': now, 'full': history != null, 'upcoming': upcomingBills(_ledger, allPayments(history, _ledger, _dup), dayAt(now))};
    notifyListeners();
  }

  /// Runs a change, saves it, then queues the file.
  Future<bool> _change(FutureOr<bool> Function(Ledger l) run, {bool file = true}) async {
    try {
      if (!await run(_ledger)) return false;
      if (file) _ledger.d['pending'] = true;
      await _save();
    } catch (e) {
      debugPrint('not saved: ${e.runtimeType}');
      return false;
    }
    _show();
    if (file && history != null) {
      _timer?.cancel();
      _timer = Timer(wait, sync);
    }
    return true;
  }

  Future<bool> _do(void Function(Ledger l) run, {bool file = true}) => _change((l) {
    run(l);
    return true;
  }, file: file);

  @override
  Future<bool> edit(String id, Json changes, {bool remember = false}) => _do((l) => l.edit(id, changes, remember, _now));
  @override
  Future<bool> add(Json entry) => _do((l) => l.addManual(entry, _now));
  @override
  Future<bool> limit(Json line) => _do((l) => l.limit(line, _now));
  @override
  Future<bool> pref(String id, dynamic value) => _do((l) => l.pref(id, value, _now));
  @override
  Future<bool> bill(Json b) => _do((l) => myBill(l, b, _now));
  @override
  Future<void> billDone(String key, String due) => _do((l) => due.isEmpty ? l.box('billsOff')[key] = true : l.box('billsPaid')['$key|$due'] = true, file: false);
  @override
  Future<bool> category(String name) => _change((l) {
    final n = name.trim().replaceAll(RegExp(r'\s+'), ' '), have = l.d['cats'] as List;
    if (n.length < 2 || n.length > newCategoryLimit) return false;
    if (!have.contains(n)) have.add(n);
    return true;
  });
  @override
  Future<void> markSorted(String id) => _do((l) => l.markSorted(id, _now), file: false);
  @override
  Future<int> similar(String id) async {
    var n = 0;
    await _do((l) => n = applySimilar(history, l, _dup, id, _now));
    return n;
  }

  @override
  Future<void> undoSimilar() => _do((l) => undoSimilarIn(history, l, _dup, _now));
  @override
  Future<void> keepSimilar() => _do((l) => l.d.remove('auto'), file: false);

  // ---- The data file ----
  /// One save at a time.
  Future<void> _next(Future<void> Function() run) => _busy = _busy.then((_) => run());

  /// Merges a file with the ledger. Returns what to write back, or null when nothing changed. Nothing is touched when the file is wrong.
  Future<String?> _merge(String latest, String? loaded) async {
    final l = Ledger(jsonEncode(_ledger.d)), out = mergeFile(latest, loaded, l, _now), h = historyOf(jsonDecode(out ?? latest) as Json);
    if (jsonEncode(h) != jsonEncode(history)) {
      l.history(h, _now);
      _setHistory(h);
    }
    _ledger = l;
    await Files.write('finance.json', out ?? latest);
    await _save();
    return out;
  }

  @override
  Future<void> sync() => _next(() async {
    var error = '';
    try {
      final link = _link, loaded = await Files.read('loaded.json');
      if (link.isEmpty) {
        final s = await Files.read('finance.json');
        if (s == null) return;
        await _merge(s, loaded);
      } else {
        var latest = await Files.readAt(link);
        for (var again = 0; ; again++) {
          final out = await _merge(latest, loaded);
          if (out == null) break;
          // Someone else may have saved the file while it was merged.
          final now = await Files.readAt(link);
          if (now != latest && again < 3) {
            latest = now;
            continue;
          }
          await Files.keep(latest);
          await Files.writeAt(link, out);
          break;
        }
      }
      if (loaded != null) await Files.delete('loaded.json');
    } on FormatException {
      error = 'That is not a finance.json the app can read, so nothing was changed in it. Choose the right file.';
    } catch (_) {
      error = 'Could not save to the file. Your changes are safe in the app, and it will try again.';
    }
    await _do((l) {
      l.d['syncError'] = error;
      if (error.isEmpty) {
        l.d['synced'] = _now;
        l.d['pending'] = false;
      }
    }, file: false);
  });

  Future<void> _tell(String k, String text) => _do((l) => l.d[k] = text, file: false);

  @override
  Future<void> chooseFile({bool make = false}) async {
    if (make) {
      final s = await Files.read('finance.json'), at = s == null ? null : await Files.save('finance.json', s);
      if (at != null && linksFile) {
        await _linkTo(at);
        await sync();
      }
      return;
    }
    final f = await Files.pick();
    if (f != null && await _load(f.text) && linksFile) {
      await _linkTo(f.path);
      await sync();
    }
  }

  Future<void> _linkTo(String path) => _do((l) => l.d.addAll({'cloud': path, 'cloudWhere': Files.placeOf(path)}), file: false);

  @override
  Future<void> loadUpdate() async {
    final f = await Files.pick();
    if (f != null && await _load(f.text)) await sync();
  }

  /// Takes in a finance.json made elsewhere. It is kept until its changes have reached the file you picked.
  Future<bool> _load(String text) async {
    try {
      final have = await Files.read('finance.json'), earlier = await Files.read('loaded.json');
      await _merge(have ?? text, have == null ? null : text);
      await Files.write('loaded.json', earlier == null ? text : mergeFile(earlier, text, Ledger(), _now) ?? text);
      await _tell('histError', '');
      return true;
    } catch (_) {
      await _tell('histError', 'That file is not a finance.json the app can read. Nothing was changed.');
      return false;
    }
  }

  @override
  Future<void> saveCopy([String name = '']) async {
    try {
      final s = name.isEmpty ? await Files.read('finance.json') : await Files.copy(name);
      if (s == null) return;
      final out = name.isEmpty ? mergeFile(s, null, Ledger(jsonEncode(_ledger.d)), _now) ?? s : s, at = await Files.save('finance.json', out);
      if (at != null) await _do((l) => l.d.addAll({'dataError': '', 'dataSaved': _now, 'dataWhere': linksFile ? Files.placeOf(at) : at}), file: false);
    } catch (_) {
      await _tell('dataError', 'Could not save the copy. Try again, or choose another place.');
    }
  }

  @override
  Future<List<String>> copies() => Files.copies();
  @override
  Future<String?> note(String k) => Files.read('note-$k');
  @override
  Future<void> setNote(String k, String v) => Files.write('note-$k', v);
  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    super.dispose();
  }
}
