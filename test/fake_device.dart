import 'dart:convert';
import 'dart:io';

import 'package:sorted/core/bills.dart';
import 'package:sorted/core/finance_file.dart';
import 'package:sorted/core/imports.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/ledger.dart';
import 'package:sorted/core/rows.dart';
import 'package:sorted/core/similar.dart';
import 'package:sorted/core/statement.dart';
import 'package:sorted/device/device.dart';

/// Half past eight in the evening of 26 December 2026.
final now = DateTime(2026, 12, 26, 20, 30).millisecondsSinceEpoch;
Json sample() => jsonDecode(File('test/sample.json').readAsStringSync()) as Json;

/// Keeps everything in memory. Plays an Android phone when [phone] is set.
class FakeDevice extends Device {
  FakeDevice({bool file = true, this.phone = false, Json? extra}) : extra = extra ?? {} {
    if (file) _file(jsonEncode(sample()));
    show();
  }
  final bool phone;
  final Json extra;
  final ledger = Ledger();
  final notes = <String, String>{}, asked = <String>[];
  StatementIndex? index;
  Json dup = {};

  @override
  bool get captures => phone;
  @override
  bool get linksFile => true;
  @override
  bool get hasReceipts => phone;
  List<Json> upi = [{'pkg': 'pay.one', 'label': 'Bharat Pay'}, {'pkg': 'pay.two', 'label': 'Quick UPI'}, {'pkg': 'gone', 'label': 'Old Pay'}];
  String? text;

  /// The last message handed to another app.
  String shared = '';
  void _file(String s) {
    text = s;
    history = historyOf(jsonDecode(s) as Json);
    index = StatementIndex(history!);
  }

  /// What the file picker gives back.
  List<Picked> picked = [];
  @override
  Future<List<Picked>> pickStatements() async => picked;
  @override
  Future<Import?> addStatement(Statement s, String account, bool card) async {
    final r = importOf(text!, s, account, card, ledger, now);
    _file(mergeFile(text!, r.part, ledger, now) ?? text!);
    show();
    return r;
  }

  @override
  Future<bool> undoStatement(Import r) async => _do(() => _file(mergeFile(text!, undoAt(r, now), ledger, now) ?? text!));
  void show() {
    dup = index?.match(ledger.entries) ?? {};
    state = {...ledger.d, 'dup': dup, 'now': now, 'full': history != null, 'upcoming': upcomingBills(ledger, allPayments(history, ledger, dup), dayAt(now)), ...extra};
    notifyListeners();
  }

  bool _do(void Function() f) {
    f();
    show();
    return true;
  }

  @override
  Future<void> open() async {}
  @override
  Future<bool> edit(String id, Json changes, {bool remember = false}) async => _do(() => ledger.edit(id, changes, remember, now));
  @override
  Future<bool> add(Json entry) async => _do(() => ledger.addManual(entry, now));
  @override
  Future<bool> limit(Json line) async => _do(() => ledger.limit(line, now));
  @override
  Future<bool> pref(String id, dynamic value) async => _do(() => ledger.pref(id, value, now));
  @override
  Future<bool> bill(Json b) async => _do(() => myBill(ledger, b, now));
  @override
  Future<void> billDone(String key, String due) async => _do(() => due.isEmpty ? ledger.box('billsOff')[key] = true : ledger.box('billsPaid')['$key|$due'] = true);
  @override
  Future<bool> category(String name) async => _do(() => (ledger.d['cats'] as List).add(name));
  @override
  Future<bool> moveCategory(String from, String to, Map<String, Json> rows) async => _do(() => ledger.moveCategory(from, to, rows, now));
  @override
  Future<void> markSorted(String id) async => _do(() => ledger.markSorted(id, now));
  @override
  Future<int> similar(String id) async {
    var n = 0;
    _do(() => n = applySimilar(history, ledger, dup, id, now));
    return n;
  }

  @override
  Future<void> undoSimilar() async => _do(() => undoSimilarIn(history, ledger, dup, now));
  @override
  Future<void> keepSimilar() async => _do(() => ledger.d.remove('auto'));
  @override
  Future<void> chooseFile({bool make = false}) async => asked.add('chooseFile');
  @override
  Future<void> startFresh() async {
    asked.add('startFresh');
    _file(newFile(File('docs/format.json').readAsStringSync()));
    show();
    // As on a phone, the screens are drawn again before this returns.
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }

  @override
  Future<void> loadUpdate() async => asked.add('loadUpdate');
  @override
  Future<void> saveCopy([String name = '']) async => asked.add('saveCopy');
  @override
  Future<List<String>> copies() async => ['$now.gz'];
  @override
  Future<void> sync() async => asked.add('sync');
  @override
  Future<String?> note(String k) async => notes[k];
  @override
  Future<void> setNote(String k, String v) async => notes[k] = v;
  @override
  Future<dynamic> ask(String what, [List<Object?> args = const []]) async {
    asked.add(what);
    if (what == 'shareText') {
      shared = '${args.first}';
      return true;
    }
    if (what == 'openApp') return args.first != 'gone';
    if (what == 'upiApps') return jsonEncode(upi);
    return what == 'apps' ? jsonEncode([for (final (p, n) in [('com.kotak', 'Kotak811'), ('com.hdfc', 'HDFC Bank'), ('com.msg', 'Messages'), ('com.game', 'Chess')]) {'pkg': p, 'label': n}]) : null;
  }
}
