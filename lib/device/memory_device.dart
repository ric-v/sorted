import 'dart:convert';
import 'dart:typed_data';

import '../core/bills.dart';
import '../core/finance_file.dart';
import '../core/imports.dart';
import '../core/json.dart';
import '../core/ledger.dart';
import '../core/rows.dart';
import '../core/sample_data.dart';
import '../core/similar.dart';
import '../core/holdings.dart';
import '../core/invest.dart' show Report;
import '../core/statement.dart' show Statement;
import '../core/tables.dart' show isPdf;
import '../core/transfers.dart' as transfers;
import '../core/transfers.dart' show markOwn, refusePair;
import 'device.dart';

/// Keeps everything in memory only. The sample data uses it, and so do the tests.
class MemoryDevice extends Device {
  final ledger = Ledger();
  final notes = <String, String>{};
  StatementIndex? index;
  Json dup = {};

  /// The data file, once there is one.
  String? text;
  int get now => DateTime.now().millisecondsSinceEpoch;

  /// What the device tells about itself.
  Json get about => const {};

  // ---- Documents, in memory too ----
  Json papers = {};
  final pictures = <String, Uint8List>{};
  @override
  bool get keepsPapers => true;
  @override
  Future<bool> keepPaper(String id, Json paper, [List<Picked> pages = const []]) async => put(() {
    final names = [...?list(paper, 'pages')];
    for (final p in pages) {
      final name = '$id-${names.length + 1}.${isPdf(p.bytes) ? 'pdf' : 'jpg'}';
      pictures[name] = p.bytes;
      names.add(name);
    }
    papers = {...papers, id: {...paper, 'pages': names}};
  });
  @override
  Future<void> dropPaper(String id) async => put(() => papers = {...papers}..remove(id));
  @override
  Future<Uint8List?> paperPage(String name) async => pictures[name];

  void take(String s) {
    text = s;
    history = historyOf(jsonDecode(s) as Json);
    index = StatementIndex(history!);
  }

  void show() {
    dup = index?.match(ledger.entries) ?? {};
    state = {...ledger.d, 'papers': papers, 'dup': dup, 'now': now, 'full': history != null, 'upcoming': upcomingBills(ledger, allPayments(history, ledger, dup), dayAt(now)), ...about};
    notifyListeners();
  }

  bool put(void Function() f) {
    f();
    show();
    return true;
  }

  @override
  Future<void> open() async {}
  @override
  Future<bool> edit(String id, Json changes, {bool remember = false}) async => put(() => ledger.edit(id, changes, remember, now));
  @override
  Future<bool> add(Json entry) async => put(() => ledger.addManual(entry, now));
  @override
  Future<bool> limit(Json line) async => put(() => ledger.limit(line, now));
  @override
  Future<bool> pref(String id, dynamic value) async => put(() => ledger.pref(id, value, now));
  @override
  Future<bool> bill(Json b) async => put(() => myBill(ledger, b, now));
  @override
  Future<void> billDone(String key, String due) async => put(() => due.isEmpty ? ledger.box('billsOff')[key] = true : ledger.box('billsPaid')['$key|$due'] = true);
  @override
  Future<void> leaveGap(String key, [bool on = true]) async => put(() => on ? ledger.box('gapsOff')[key] = now : ledger.box('gapsOff').remove(key));
  @override
  Future<bool> category(String name) async => put(() => (ledger.d['cats'] as List).add(name));
  @override
  Future<bool> moveCategory(String from, String to, Map<String, Json> rows) async => put(() => ledger.moveCategory(from, to, rows, now));
  @override
  Future<bool> setBalance(String account, int paise) async => put(() => ledger.setBalance(account, paise, now));
  @override
  Future<bool> joinAccount(String from, String into) async => put(() => ledger.joinAccount(from, into, now));
  @override
  Future<void> markSorted(String id) async => put(() => ledger.markSorted(id, now));
  @override
  Future<int> similar(String id) async {
    var n = 0;
    put(() => n = applySimilar(history, ledger, dup, id, now));
    return n;
  }

  @override
  Future<int> own(List<String> ids, bool on, {String name = ''}) async {
    var n = 0;
    put(() => n = markOwn(history, ledger, dup, ids, on, name, now));
    return n;
  }

  @override
  Future<void> notPair(String out, String into) async => put(() => refusePair(history, ledger, dup, out, into, now));
  @override
  Future<void> undoOwn() async => put(() => transfers.undoOwn(history, ledger, now));

  @override
  Future<void> undoSimilar() async => put(() => undoSimilarIn(history, ledger, dup, now));
  @override
  Future<void> keepSimilar() async => put(() => ledger.d.remove('auto'));
  @override
  Future<List<Picked>> pickStatements() async => const [];
  @override
  Future<Import?> addStatement(Statement s, String account, bool card) async {
    final r = importOf(text!, s, account, card, ledger, now);
    put(() => take(mergeFile(text!, r.part, ledger, now) ?? text!));
    return r;
  }

  @override
  Future<Import?> addReport(Report r, String source, {String year = ''}) async {
    final x = investOf(text!, r, source, now, year: year);
    put(() => take(mergeFile(text!, x.part, ledger, now) ?? text!));
    return x;
  }

  @override
  Future<Import?> dropTrades() async {
    final x = withoutTrades(text!, now);
    put(() => take(mergeFile(text!, x.part, ledger, now) ?? text!));
    return x;
  }

  @override
  Future<bool> undoStatement(Import r) async => put(() => take(mergeFile(text!, undoAt(r, now), ledger, now) ?? text!));
  @override
  Future<void> chooseFile({bool make = false}) async {}
  @override
  Future<void> startFresh() async {}
  @override
  Future<void> loadUpdate() async {}
  @override
  Future<void> saveCopy([String name = '']) async {}
  @override
  Future<List<String>> copies() async => const [];
  @override
  Future<void> sync() async {}
  @override
  Future<String?> note(String k) async => notes[k];
  @override
  Future<void> setNote(String k, String v) async => notes[k] = v;
}

/// Made-up data to look around in. Nothing in it is saved.
class SampleDevice extends MemoryDevice {
  /// [format] is docs/format.json.
  SampleDevice(String format, [int? at]) : _at = at {
    final today = dayAt(now);
    take(sampleFile(format, today));
    samplePrefs(today).forEach((id, v) => ledger.pref(id, v, now));
    sampleLimits.forEach((c, v) => ledger.limit({'category': c, 'limit': v, 'now': 0}, now));
    sampleCar(history, today).forEach((id, v) => ledger.pref(id, v, now));
    sampleCards(ledger, today, now);
    papers = samplePapers(today, now);
    for (final (payee, amount, split) in [('Lakeside Grill', 1240, true), ('Paper Moon Books', 560, false)]) {
      ledger.addManual({
        'payee': payee, 'amount': amount, 'category': split ? 'Eating out and delivery' : '', 'account': 'HDFC Bank', 'note': '', 'tags': '',
        'split': [if (split) {'name': 'Asha', 'amount': amount / 2, 'settled': false}],
      }, now);
    }
    show();
  }
  final int? _at;
  @override
  int get now => _at ?? super.now;
}
