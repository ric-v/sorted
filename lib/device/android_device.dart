import 'dart:convert';

import 'package:flutter/services.dart';

import '../core/json.dart';
import 'device.dart';

/// The app's own Android part: it reads alerts and SMS, keeps the ledger and the shared file, and shows the reminders.
class AndroidDevice extends Device {
  static const _channel = MethodChannel('sorted/phone');
  String _seen = '';
  int _histAt = -1;

  @override
  bool get captures => true;
  @override
  bool get linksFile => true;
  @override
  bool get hasReceipts => true;

  @override
  Future<dynamic> ask(String what, [List<Object?> args = const []]) => _channel.invokeMethod(what, args);

  @override
  Future<void> open() async {
    _channel.setMethodCallHandler((c) async {
      if (c.method == 'changed') await _read();
    });
    await _read();
  }

  @override
  Future<void> resumed() => _read(always: true);

  Future<void> _read({bool always = false}) async {
    final s = await ask('state') as String;
    final same = s.replaceFirst(RegExp(r'"now":\d+'), '');
    if (same == _seen && !always) return;
    _seen = same;
    state = jsonDecode(s) as Json;
    final at = whole(state, 'histAt');
    if (at != _histAt) {
      final h = await ask('history') as String;
      history = h.isEmpty ? null : jsonDecode(h) as Json;
      _histAt = at;
    }
    notifyListeners();
  }

  Future<bool> _change(String what, List<Object?> args) async {
    final ok = await ask(what, args) != false;
    await _read();
    return ok;
  }

  @override
  Future<bool> edit(String id, Json changes, {bool remember = false}) => _change('edit', [id, jsonEncode(changes), remember]);
  @override
  Future<bool> add(Json entry) => _change('add', [jsonEncode(entry)]);
  @override
  Future<bool> limit(Json line) => _change('limit', [jsonEncode(line)]);
  @override
  Future<bool> pref(String id, dynamic value) => _change('pref', [id, jsonEncode({'value': value})]);
  @override
  Future<bool> bill(Json b) => _change('bill', [jsonEncode(b)]);
  @override
  Future<void> billDone(String key, String due) => _change('billDone', [key, due]);
  @override
  Future<bool> category(String name) => _change('category', [name]);
  @override
  Future<void> markSorted(String id) => _change('sorted', [id]);
  @override
  Future<int> similar(String id) async {
    final n = await ask('similar', [id]) as int? ?? 0;
    await _read();
    return n;
  }

  @override
  Future<void> undoSimilar() => _change('undoSimilar', []);
  @override
  Future<void> keepSimilar() => _change('keepSimilar', []);
  @override
  Future<void> chooseFile({bool make = false}) => ask('chooseFile', [make]);
  @override
  Future<void> loadUpdate() => ask('loadChanges');
  @override
  Future<void> saveCopy([String name = '']) => ask('saveCopy', [name]);
  @override
  Future<List<String>> copies() async => (jsonDecode(await ask('copies') as String) as List).cast<String>();
  @override
  Future<void> sync() => ask('sync');
  @override
  Future<String?> note(String k) async => await ask('note', [k]) as String?;
  @override
  Future<void> setNote(String k, String v) => ask('setNote', [k, v]);
  @override
  Future<String> wanted() async => await ask('opening') as String? ?? '';
}
