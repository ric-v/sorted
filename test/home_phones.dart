import 'dart:io';
import 'dart:typed_data';

import 'package:sorted/book.dart';
import 'package:sorted/core/finance_file.dart' show newFile;
import 'package:sorted/core/home_file.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/device/device.dart' show Picked;

import 'fake_device.dart';
import 'tax_test.dart' show pay;

/// A phone with its own clock, whose drive another one can share.
class HomePhone extends FakeDevice {
  HomePhone(this.clock, List<Json> entries, {super.phone = true}) : super(file: false) {
    take(newFile(File('docs/format.json').readAsStringSync()));
    (ledger.d['entries'] as List).addAll(entries);
    show();
  }
  String clock;

  /// Milliseconds since noon, so that each change is later than the one before.
  int _ms = 0;
  @override
  int get now => DateTime.parse('$clock 12:00').millisecondsSinceEpoch + _ms;
  void later() => _ms += 1000;

  /// No connection, and someone else who saves the file in between.
  bool offline = false;
  void Function()? between;
  @override
  Future<Uint8List> readHomeFile(String at) {
    if (offline) throw StateError('offline');
    final b = super.readHomeFile(at), f = between;
    between = null;
    f?.call();
    return b;
  }


  @override
  Future<bool> share(List<Picked> files) async {
    sent
      ..clear()
      ..addAll(files);
    return true;
  }

  Book get book => Book(state, history);
  @override
  Future<bool> pref(String id, dynamic value) {
    later();
    return super.pref(id, value);
  }

  @override
  Future<bool> homeSet(String key, Object? value) {
    later();
    return super.homeSet(key, value);
  }
}

List<Json> samPays() => [
  pay('2026-12-30', 900, 'Fresh Basket', 'Groceries', account: 'Kotak'),
  pay('2027-01-01', 28000, 'Palm Grove Rent', 'Rent', account: 'Kotak'), pay('2027-01-04', 1000, 'Home Broadband', internet, account: 'Kotak'),
  pay('2027-01-06', 3300, 'Fresh Basket', 'Groceries', account: 'Kotak'), pay('2027-01-12', 1600, 'City Power', 'Household bills', account: 'Kotak'),
  pay('2027-01-07', 640, 'Corner Cafe', 'Eating out and delivery', account: 'Kotak'), pay('2027-01-09', 2500, 'Ring Shop', 'Shopping', account: 'Kotak'),
  pay('2027-01-03', -11000, 'Meera Example', 'Other money in', account: 'Kotak'),
];
List<Json> meeraPays() => [
  pay('2027-01-05', 3000, 'Household Help', 'Home help and repairs'), pay('2027-01-08', 4250, 'Daily Mart', 'Groceries'), pay('2027-01-10', 1000, 'Pipe Repairs', 'Home help and repairs'),
  pay('2027-01-18', 1850, 'Fresh Basket', 'Groceries'), pay('2027-01-11', 3200, 'Paper Moon Books', 'Shopping'), pay('2027-01-03', 11000, 'Sam Example', 'Sent to family'),
];

/// Sam starts a home and Meera joins it, on 19 January 2027, with limits, bills and the sum that is sent each month.
Future<(HomePhone, HomePhone)> twoPhones({bool set = true}) async {
  final a = HomePhone('2027-01-19', samPays()), b = HomePhone('2027-01-19', meeraPays());
  await a.homeStart(name: 'Our home', mine: 'Sam', other: 'Meera', cloud: true);
  b.drive = a.drive;
  final place = (await b.homeFind(cloud: true))!;
  await b.homeJoin(place, str(map(a.state, 'ours'), 'code'), me: 'b', name: 'Meera');
  if (set) {
    await a.homeSet('monthly', {'from': 'b', 'paise': 1100000});
    for (final (c, v) in const [('Rent', 28000), ('Groceries', 14000), ('Home help and repairs', 6000), ('Household bills', 2500), (internet, 1500)]) {
      await a.homeSet('limit:$c', v * 100);
    }
    for (final (id, name, paise, day, who) in const [('1', 'Palm Grove Rent', 28000, 1, 'a'), ('2', 'Household help', 3000, 5, 'b'), ('3', 'City Power', 1600, 12, 'a'), ('4', 'Home Broadband', 1000, 4, 'a'), ('5', 'Cooking gas', 950, 22, 'a'), ('6', 'Water filter service', 1200, 24, '')]) {
      await a.homeSet('bill:$id', {'name': name, 'paise': paise * 100, 'day': day, 'who': who, 'monthly': true, 'from': '2027-01'});
    }
  }
  await a.syncHome();
  await b.syncHome();
  await a.syncHome();
  return (a, b);
}

/// What a home file has in it, read with the key of a phone.
String inside(HomePhone p) => '${map(map(p.state, 'ours'), 'doc')}';
bool locked(Uint8List b) => isHomeFile(b) && !String.fromCharCodes(b).contains('Fresh');
