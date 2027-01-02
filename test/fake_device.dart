import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sorted/core/finance_file.dart';
import 'package:sorted/core/intake.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/core/locked.dart';
import 'package:sorted/core/sample_data.dart';
import 'package:sorted/core/tables.dart' show isPdf;
import 'package:sorted/device/device.dart';
import 'package:sorted/device/memory_device.dart';
import 'package:sorted/device/pdf.dart';

/// Half past eight in the evening of 26 December 2026.
final _now = DateTime(2026, 12, 26, 20, 30).millisecondsSinceEpoch;
final now = _now;
Json sample() => jsonDecode(File('test/sample.json').readAsStringSync()) as Json;

/// Keeps everything in memory. Plays an Android phone when [phone] is set.
class FakeDevice extends MemoryDevice {
  FakeDevice({bool file = true, this.phone = false, Json? extra}) : extra = extra ?? {} {
    if (file) take(jsonEncode(sample()));
    show();
  }
  /// With renewals and documents of a made-up person as well.
  factory FakeDevice.full({bool phone = true}) {
    final d = FakeDevice(phone: phone);
    for (final e in samplePrefs('2026-12-26').entries) {
      if (e.key.startsWith('renew:')) d.ledger.pref(e.key, e.value, _now);
    }
    d.papers = samplePapers('2026-12-26', _now);
    d.show();
    return d;
  }
  final bool phone;
  final Json extra;
  final asked = <String>[];

  @override
  int get now => _now;
  @override
  Json get about => extra;
  @override
  bool get captures => phone;
  @override
  bool get linksFile => true;
  @override
  bool get hasReceipts => phone;

  /// Fund values that a fetch would bring, by ISIN.
  Json values = {};
  @override
  bool get canFetch => true;
  @override
  Future<String> fetchValues({bool metals = false, String coin = ''}) async {
    extra['funds'] = {...?extra['funds'] as Json?, 'at': _now, 'values': values, 'metals': {'gold': [12000, '2026-12-24'], 'silver': [150, '2026-12-24']}, if (coin.isNotEmpty) 'coins': {coin: [8000000, '2026-12-26']}};
    show();
    return '';
  }

  @override
  Future<void> fetchCoins(bool on) async {
    extra['funds'] = {...?extra['funds'] as Json?, 'withCoins': on};
    show();
  }

  @override
  Future<void> fetchDaily(bool on) async {
    extra['funds'] = {...?extra['funds'] as Json?, 'daily': on};
    show();
  }
  List<Json> upi = [{'pkg': 'pay.one', 'label': 'Bharat Pay'}, {'pkg': 'pay.two', 'label': 'Quick UPI'}, {'pkg': 'gone', 'label': 'Old Pay'}];

  /// Who wrote, for the banks that the app does not know.
  Map<String, int> senders = {};

  /// The last message handed to another app.
  String shared = '';

  /// What happens when the bank messages are allowed.
  void Function()? onSms;

  /// What the camera and the picker give, one after the other, and what is written on them.
  final photos = <Picked>[];
  final written = <String>[];
  Unlocked lock = Unlocked.open;
  final sent = <Picked>[];
  @override
  bool get hasCamera => phone;
  @override
  bool get locks => phone;
  @override
  bool get copiesPapers => phone;
  @override
  Future<Picked?> photograph() async => photos.isEmpty ? null : photos.removeAt(0);
  @override
  Future<Picked?> pickPaper() async => photograph();
  @override
  Future<List<String>> linesOfPaper(Uint8List bytes, String password) async => isPdf(bytes) ? [for (final l in await readPdf(bytes, password)) l.text] : written.isEmpty ? const [] : written.removeAt(0).split('\n');
  @override
  Future<Unlocked> unlock(String why) async => lock;
  @override
  Future<bool> share(List<Picked> files) async {
    sent.addAll(files);
    return true;
  }

  @override
  Future<void> copyPapers(bool on) async {
    asked.add('copyPapers $on');
    extra['paperCopy'] = on ? {'on': true, 'where': 'Google Drive', 'at': _now} : null;
    show();
  }

  // ---- The backup, without a file ----
  Uint8List? backupFile;
  Found found = const Found();
  @override
  bool get backsUp => phone;
  @override
  Future<void> backupPassword(String password) async => asked.add('password');
  @override
  Future<void> backupWeekly(bool on) async {
    extra['backup'] = {...?extra['backup'] as Json?, 'weekly': on};
    show();
  }

  @override
  Future<void> backupPlace() async {
    asked.add('backupPlace');
    extra['backup'] = {...?extra['backup'] as Json?, 'on': true, 'where': 'Google Drive', 'at': _now, 'size': 48000000, 'counts': {'payments': 3912, 'renewals': 9, 'documents': 14}};
    show();
  }

  @override
  Future<void> stopBackup() async {
    extra.remove('backup');
    show();
  }

  @override
  Future<Uint8List?> pickBackup() async => backupFile;
  @override
  Future<Found> lookIn(Uint8List data, String password) async => password == 'right one' ? found : throw const WrongPassword();
  @override
  Future<bool> bringBack(Found f) async {
    asked.add('bringBack');
    return true;
  }

  /// What another app shared.
  List<Picked> shareds = [];
  @override
  Future<List<Picked>> offered() async => shareds;

  /// What the file picker gives back.
  List<Picked> picked = [];
  @override
  Future<List<Picked>> pickStatements() async => picked;
  @override
  Future<void> chooseFile({bool make = false}) async => asked.add('chooseFile');
  @override
  Future<void> startFresh() async {
    asked.add('startFresh');
    take(newFile(File('docs/format.json').readAsStringSync()));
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
  Future<dynamic> ask(String what, [List<Object?> args = const []]) async {
    asked.add(what);
    if (what == 'sms') onSms?.call();
    if (what == 'shareText') {
      shared = '${args.first}';
      return true;
    }
    if (what == 'openWeb') {
      shared = '${args.first}';
      return true;
    }
    if (what == 'openApp') return args.first != 'gone';
    if (what == 'senders') return jsonEncode(senders);
    if (what == 'addSender') {
      ledger.pref('senders', {...ledger.senders, '${args[0]}': args[1]}, now);
      takeIn(ledger, 'sms', false, 'SMS', 'AD-${args[0]}-S', 'A/c XX9876 debited by Rs.75.00 on 26-12-26 to TEA STALL', now);
      return show();
    }
    if (what == 'upiApps') return jsonEncode(upi);
    return what == 'apps' ? jsonEncode([for (final (p, n) in [('com.kotak', 'Kotak811'), ('com.hdfc', 'HDFC Bank'), ('com.msg', 'Messages'), ('com.google.android.gm', 'Gmail'), ('com.game', 'Chess')]) {'pkg': p, 'label': n}]) : null;
  }
}
