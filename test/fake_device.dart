import 'dart:convert';
import 'dart:io';

import 'package:sorted/core/finance_file.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/device/device.dart';
import 'package:sorted/device/memory_device.dart';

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
  List<Json> upi = [{'pkg': 'pay.one', 'label': 'Bharat Pay'}, {'pkg': 'pay.two', 'label': 'Quick UPI'}, {'pkg': 'gone', 'label': 'Old Pay'}];

  /// The last message handed to another app.
  String shared = '';

  /// What happens when the bank messages are allowed.
  void Function()? onSms;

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
    if (what == 'openApp') return args.first != 'gone';
    if (what == 'upiApps') return jsonEncode(upi);
    return what == 'apps' ? jsonEncode([for (final (p, n) in [('com.kotak', 'Kotak811'), ('com.hdfc', 'HDFC Bank'), ('com.msg', 'Messages'), ('com.game', 'Chess')]) {'pkg': p, 'label': n}]) : null;
  }
}
