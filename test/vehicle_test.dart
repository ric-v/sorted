import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sorted/app.dart';
import 'package:sorted/book.dart';
import 'package:sorted/core/car_papers.dart';
import 'package:sorted/core/car_rules.dart';
import 'package:sorted/core/json.dart';
import 'package:sorted/device/memory_device.dart';
import 'package:sorted/device/meter.dart';
import 'package:sorted/device/notices.dart';
import 'package:sorted/parts.dart';
import 'package:sorted/say.dart';
import 'package:sorted/sheets/car.dart';
import 'package:sorted/ui.dart';
import 'package:sorted/vehicle.dart';
import 'package:sorted/words.dart';

import 'fake_device.dart';
import 'shots_test.dart' show loadFonts, shot, start;
import 'tax_test.dart' show inSheet, left, pay, prefsOf;

int at(String day) => DateTime.parse('$day 10:00').millisecondsSinceEpoch;
const car = {'type': 'Car', 'fuel': 'Petrol', 'name': 'Blue hatchback', 'since': '2024-03-14', 'everyKm': 10000, 'everyMonths': 12};

/// The made-up car of the drawings, on 2 January 2027: a tank every two weeks, 480 km on 30 litres.
List<Json> fuel({int n = 20, double Function(int)? price}) => [for (var i = 0; i < n; i++) pay(addDays('2026-12-30', -15 * (n - 1 - i)), 3150, 'City Fuels', 'Fuel')];
Map<String, dynamic> readings(List<Json> l, {double Function(int i)? step, double last = 27960}) {
  var km = last;
  final out = <String, dynamic>{};
  for (var i = l.length - 1; i >= 0; i--) {
    out['km:${l[i]['id']}'] = {'km': km, 'price': 105, 'full': true};
    km -= step?.call(i) ?? 480;
  }
  return out;
}

Book book(List<Json> entries, Map<String, dynamic> prefs, {String today = '2027-01-02', Json? more}) => Book({'now': at(today), 'entries': entries, 'prefs': prefsOf({'car:c1': car, ...prefs})}, {'rows': <dynamic>[], 'more': ?more});

/// A phone on 26 December 2026 with a car, a tank every two weeks, a service, and what ends.
Future<(FakeDevice, List<Json>)> garage({bool set = true}) async {
  final d = FakeDevice.full(), f = [for (var i = 0; i < 24; i++) pay(addDays('2026-12-24', -15 * (23 - i)), 3150, 'City Fuels', 'Fuel')];
  (d.ledger.d['entries'] as List).addAll([...f, pay('2026-03-12', 8600, 'Example Motors', 'Car'), pay('2026-05-01', 3600, 'FASTag recharge', 'Car'), pay('2026-06-01', 600, 'Mall Parking', 'Car')]);
  if (set) {
    const far = [15.2, 16.4, 15.8, 14.9, 16.1, 16.0];
    final p = readings(f, last: 27960, step: (i) => (i >= 18 ? far[i - 18] : 16.0) * 30)..remove('km:${f.last['id']}');
    for (final e in {'car:c1': {...car, 'at': 1}, ...p, 'served:s1': {'car': 'c1', 'day': '2026-03-12', 'km': 20200, 'cost': 8600, 'what': 'Oil, oil filter, air filter'}, 'served:s0': {'car': 'c1', 'day': '2025-03-10', 'km': 10150, 'cost': 5200, 'what': 'Oil, oil filter'}}.entries) {
      d.ledger.pref(e.key, e.value, now);
    }
  }
  d.show();
  return (d, f);
}

void main() {
  setUpAll(loadFonts);
  tearDown(() => speak('en'));

  testWidgets('the pages of a car', (t) async {
    final (d, f) = await garage();
    final app = await start(t, d, size: const Size(390, 1250), tab: Tab.renewals);
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f.first);
      await t.pumpAndSettle();
      await t.tap(f.first);
      await t.pumpAndSettle();
    }

    Future<void> close() => tap(find.bySemanticsLabel('Close'));
    await shot(t, 'car-renewals');
    await tap(find.text('Blue hatchback'));
    await app.keepService();
    await t.pumpAndSettle();
    await shot(t, 'car-main');
    await tap(find.text('The last 12 months cost'));
    expect(find.text('₹3,075 for 200 toll trips in a year, on national highways only. You put ₹3,600 on your FASTag, so it pays only if most of that went there.'), findsOne);
    await shot(t, 'car-costs');
    await close();

    // The payment of two days ago waits for its number.
    await tap(find.text('₹3,150 at City Fuels'));
    await t.enterText(inSheet(0), '27000');
    await tap(find.text('Save'));
    expect(find.textContaining('It cannot be less now.'), findsOne);
    await t.enterText(inSheet(0), '27960');
    await t.pumpAndSettle();
    expect(find.text('16.0 km a litre'), findsOne);
    await shot(t, 'car-fill');
    await tap(find.text('Save'));
    expect(d.ledger.prefOf('km:${f.last['id']}'), {'car': 'c1', 'km': 27960, 'price': 105, 'full': true});
    expect(find.text('₹3,150 at City Fuels'), findsNothing);

    await tap(find.text('27,960 km'));
    await shot(t, 'car-mileage');
    app.back();
    await t.pumpAndSettle();

    // A fill without a payment, the litres typed instead of the price.
    await tap(find.text('Add a fill'));
    await t.enterText(inSheet(0), '1100');
    await t.enterText(inSheet(1), '28120');
    await t.enterText(inSheet(3), '10');
    await t.pumpAndSettle();
    expect(find.text('110.00'), findsOne);
    await shot(t, 'car-typed');
    await tap(find.text('Save'));
    expect(app.car!.meter!.km, 28120);
    await app.undoDone();
    await t.pumpAndSettle();
    expect(app.car!.meter!.km, 27960);

    await tap(find.text('Service'));
    await shot(t, 'car-service');
    await tap(find.text('5,000 km'));
    expect(app.car!.everyKm, 5000);
    expect(find.text('The service is late'), findsOne);
    await tap(find.text('10,000 km'));
    d.photos.add((name: 'bill.jpg', bytes: Uint8List(3)));
    d.written.add('EXAMPLE MOTORS\nJob Card\nDate: 20/12/2026\nOdometer: 27,800 km\nEngine oil\nBrake pads\nGrand Total Rs. 9,400.00');
    await tap(find.text('Add a service bill'));
    await shot(t, 'car-bill');
    await tap(find.text('Save'));
    final s = app.car!.last!;
    expect([s.day, s.km, s.paise, s.what], ['2026-12-20', 27800, 940000, 'Oil, brakes']);
    expect(app.book.paper(s.paper)!.kind.id, 'service');
    // The kilometres come before the year is over.
    expect(app.book.renewal('service-c1')!.due, startsWith('2027-10'));
    app.back();
    await t.pumpAndSettle();

    await tap(find.text('Papers and help'));
    await shot(t, 'car-papers');
    await tap(find.text('Show the papers'));
    await shot(t, 'car-show');
    await close();
    await tap(find.text('If something happens'));
    await tap(find.text('Add number'));
    await t.enterText(inSheet(0), '1800 000 000');
    await tap(find.text('Save'));
    d.photos.add((name: 'a.jpg', bytes: Uint8List(3)));
    await tap(find.text('2. Take photos'));
    d.photos.add((name: 'b.jpg', bytes: Uint8List(3)));
    await tap(find.text('2. Take photos'));
    expect(app.book.papers.where((p) => p.name.startsWith('Accident, 26 December 2026')).single.pages, hasLength(2));
    await tap(find.text('112'));
    expect(d.asked.last, 'dial');
    await shot(t, 'car-help');
    await close();

    await d.pref('car:c1', {...app.car!.x, 'loan': 'l', 'loanPaid': true, 'steps': {'letter': true}});
    app.goCar();
    await t.pumpAndSettle();
    await tap(find.text('The loan is paid'));
    await tap(find.text('NOC and Form 35 from the bank'));
    expect(app.car!.stepsDone, 3);
    await shot(t, 'car-loan');
  });

  testWidgets('adding a car from the photo of its RC, and removing it', (t) async {
    final (d, _) = await garage(set: false);
    final app = await start(t, d, size: const Size(390, 1250), dark: false, tab: Tab.renewals);
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f.first);
      await t.pumpAndSettle();
      await t.tap(f.first);
      await t.pumpAndSettle();
    }

    await tap(find.text('Add your car or bike'));
    d.photos.add((name: 'rc.jpg', bytes: Uint8List(3)));
    d.written.add('CERTIFICATE OF REGISTRATION\nDate of Regn. 14-03-2024\nRegn. Validity 13-03-2039\nFuel: DIESEL\nMaker: HYUNDAI\nMotor Car');
    await tap(find.text('Photo of the RC'));
    await shot(t, 'car-add');
    await tap(find.text('Save'));
    final v = app.car!;
    expect([v.name, v.fuel, v.since, v.rc?.due, v.insurance != null, v.fills.length], ['Hyundai', 'Diesel', '2024-03-14', '2039-03-13', true, app.book.all.where((e) => e.category == 'Fuel').length]);
    await shot(t, 'car-light');
    // No service is known yet, but one of the payments may have been one.
    await tap(find.text('Service'));
    await shot(t, 'car-maybe');
    await tap(find.text('Example Motors'));
    await tap(find.text('Save'));
    expect([app.car!.last!.day, app.car!.last!.paise, app.car!.paidApart.length, app.car!.byDate], ['2026-03-12', 860000, 0, '2027-03-12']);
    app.back();
    await t.pumpAndSettle();
    // The loan is with this one, so another one is not offered it.
    await tap(find.text('Add another'));
    expect([str(app.car!.x, 'loan').isNotEmpty, find.text('Car loan').evaluate().length], [true, 0]);
    Navigator.of(t.element(find.text('What you call it'))).pop();
    await t.pumpAndSettle();
    await tap(find.text('Change this vehicle'));
    await tap(find.text('Remove this vehicle'));
    await tap(find.text('Yes, remove it'));
    expect(app.book.vehicles, isEmpty);
    await app.undoDone();
    expect(app.book.vehicles.single.name, 'Hyundai');
  });

  testWidgets('all of it in Hindi, on a small phone', (t) async {
    final (d, _) = await garage();
    final app = await start(t, d..notes['language'] = 'hi', size: const Size(360, 1500), tab: Tab.renewals), english = <String>{};
    void look() => english.addAll(left(t));
    await d.pref('car:c1', {...app.car!.x, 'loan': 'l', 'loanPaid': true});
    look();
    for (final p in CarPage.values) {
      app.goCar(p);
      await t.pumpAndSettle();
      look();
      await shot(t, 'hi-${p.name}');
    }
    final c = t.element(find.byType(Heading).first);
    for (final open in [() => openVehicle(c, app.car), () => openFill(c, app.car!), () => openServed(c, app.car!, app.car!.last), () => openCosts(c, app.car!), () => openHelp(c, app.car!)]) {
      open();
      await t.pumpAndSettle();
      look();
      await shot(t, 'hi-sheet-${english.length}');
      await t.tap(find.bySemanticsLabel(say('Close')).first);
      await t.pumpAndSettle();
    }
    speak('hi');
    final b = app.book, f = app.car!.open.first.id;
    for (final n in [askMeter(b, f)!, meterSaid(b, app.car!.stretches.last.id)!]) {
      final m = n.toMap();
      for (final x in [m['name'], m['title'], m['text'], m['plain'], for (final y in m['buttons'] as List) (y as Map)['label']]) {
        if (RegExp('[A-Za-z]{3}').hasMatch('$x') && !'$x'.contains('City Fuels')) english.add('$x');
      }
    }
    expect(english.difference({'City Fuels', 'Blue hatchback', 'Example Motors', 'Oil, oil filter', 'Oil, oil filter, air filter'}), isEmpty);
  });

  test('the question in the notification, and its answers', () async {
    final (d, f) = await garage();
    final id = '${f.last['id']}';
    Book now_() => Book(d.state, d.history);
    final n = askMeter(now_(), id)!;
    expect([n.title, n.text, n.page], ['₹3,150 at City Fuels', 'What does the meter say?', 'fill:$id']);
    expect([for (final b in n.buttons) b['does']], ['km', 'skip', 'stop']);
    Future<Notice?> answer(String does, [String text = '']) => meterAnswer(d, now_, id, does, text);
    expect((await answer('km', 'later'))!.text, startsWith('There was no number'));
    expect((await answer('km', '2796'))!.text, contains('It cannot be less now.'));
    final said = (await answer('km', '27,960'))!;
    expect([said.title, said.text], ['16.0 km a litre', '480 km on 30 litres']);
    expect((await answer('part'))!.title, 'Saved as a part fill');
    expect((await answer('full'))!.title, '16.0 km a litre');
    expect((await answer('undo'))!.text, 'What does the meter say?');
    expect(await answer('skip'), null);
    expect(askMeter(now_(), id), null);
    await answer('stop');
    expect(d.asked, contains('option'));
    // The name and the sum stay out of it where that was asked for.
    expect(n.quiet.toMap()['title'], 'What does the meter say?');
  });

  test('km a litre, from one full tank to the next', () {
    final f = fuel(), p = readings(f), v = book(f, p).vehicles.single;
    expect(v.stretches, hasLength(19));
    expect(v.far, closeTo(16, .001));
    expect(v.meter!.km, 27960);
    expect(v.daily! * 30, closeTo(960, 5));
    expect(v.drops, false);
    // A part fill is added to the next full one.
    p['km:${f[18]['id']}'] = {'km': 27480, 'price': 105, 'full': false};
    final w = book(f, p).vehicles.single;
    expect(w.stretches, hasLength(18));
    expect([w.stretches.last.km, w.stretches.last.litres], [960, 60]);
    // And so is a payment that nothing was said about, at the last price.
    p.remove('km:${f[18]['id']}');
    expect(book(f, p).vehicles.single.stretches.last.litres, 60);
    expect(book(f, p).vehicles.single.open.map((x) => x.day), isEmpty);
    p.remove('km:${f[19]['id']}');
    expect(book(f, p).vehicles.single.open.map((x) => x.day), ['2026-12-30']);
  });

  test('says once when three tanks in a row fall short', () {
    final f = fuel();
    Vehicle with_(int low) => book(f, readings(f, step: (i) => i >= 20 - low ? 390 : 480)).vehicles.single;
    expect([for (final n in [2, 3, 4]) with_(n).drops], [false, true, false]);
    expect([for (final n in [2, 3, 4]) with_(n).isLow], [false, true, true]);
    expect(vehicleNews(book(f, readings(f, step: (i) => i >= 17 ? 390 : 480))).single.$1, startsWith('far:c1:'));
  });

  test('refuses a reading that cannot be', () {
    final f = fuel(), v = book(f, readings(f)).vehicles.single;
    expect(v.wrongKm(27000, '2027-01-02'), 'The meter said 27,960 km on 30 December. It cannot be less now.');
    expect(v.wrongKm(28400, '2026-12-20'), 'The meter said 27,960 km on 30 December. It cannot have been more before.');
    expect(v.wrongKm(279600, '2027-01-02'), startsWith('That is'));
    expect(v.wrongKm(0, '2027-01-02'), isNotEmpty);
    expect(v.wrongKm(28100, '2027-01-02'), '');
    expect(v.wrongKm(27900, '2026-12-30', but: '${f.last['id']}'), '');
    expect([kmOf('27,960 km'), kmOf('27960'), kmOf('२७९६०'), kmOf('later')], [27960, 27960, 27960, null]);
  });

  test('what it costs, without counting anything twice', () {
    final f = fuel(n: 30), b = book([
      ...f,
      pay('2026-03-12', 8600, 'Example Motors', 'Car'), pay('2026-05-01', 3600, 'FASTag recharge', 'Car'), pay('2026-06-01', 600, 'Mall Parking', 'Car'),
      pay('2026-02-18', 14200, 'Example Insurance', 'Insurance'),
      pay('2026-06-02', 900, 'Corner Cafe', 'Eating out and delivery'),
    ], {
      ...readings(f),
      // Paid by card, and typed in as a service as well.
      'served:s1': {'day': '2026-03-12', 'km': 20200, 'cost': 8600, 'what': 'Oil, oil filter'},
      'renew:i': {'kind': 'car', 'name': 'Car insurance', 'due': '2027-02-18', 'cost': 14200},
      'renew:p': {'kind': 'puc', 'name': 'PUC certificate', 'due': '2028-03-13', 'cost': 110, 'months': 24},
    }), v = b.vehicles.single;
    final tanks = f.where((e) => dayAt(whole(e, 'at')).compareTo('2026-01-03') >= 0).length;
    expect(v.from, '2026-01-03');
    expect([v.fuelCost, v.serviceCost, v.roadCost, v.tagCost, v.coverCost], [tanks * 315000, 860000, 420000, 360000, 1431000]);
    expect(v.cost, tanks * 315000 + 860000 + 420000 + 1431000);
    expect(v.perKm()! / 100, closeTo(v.cost / 100 / (v.daily! * 365), .01));
    // A new car has no year behind it.
    expect(book(fuel(n: 2), const {}).vehicles.single.wholeYear, false);
  });

  test('the next service by date or by kilometres, and its reminder', () {
    final f = fuel(), b = book(f, {...readings(f, step: (_) => 400), 'served:s1': {'day': '2026-03-12', 'km': 20200, 'cost': 8600}}), v = b.vehicles.single;
    expect([v.nextKm, v.byDate], [30200, '2027-03-12']);
    expect([v.nextService, v.kmFirst], ['2027-03-12', false]);
    final hard = book(f, {...readings(f, step: (_) => 800), 'served:s1': {'day': '2026-09-12', 'km': 22000, 'cost': 8600}}).vehicles.single;
    expect(hard.kmFirst, true);
    expect(hard.nextService, startsWith('2027-03'));
    final r = serviceReminders(b);
    expect(r['renew:service-c1'], {'kind': 'service', 'name': 'Blue hatchback service', 'due': '2027-03-12', 'car': 'c1', 'months': 12});
    // Saved once. Removed by hand, it does not come back.
    final saved = book(f, {...readings(f, step: (_) => 400), 'served:s1': {'day': '2026-03-12', 'km': 20200}, ...r});
    expect(serviceReminders(saved), isEmpty);
    expect(serviceReminders(book(f, {...readings(f, step: (_) => 400), 'served:s1': {'day': '2026-03-12', 'km': 20200}, 'car:c1': r['car:c1']})), isEmpty);
    // No service is known, and the car is old: nothing is made up.
    expect(book(f, readings(f)).vehicles.single.nextService, '');
  });

  test('a fill that was typed in joins its payment', () {
    final p = {'km:t1': {'day': '2026-12-29', 'paid': 3150, 'km': 27960, 'price': 105, 'full': true}};
    expect(book(const [], p).vehicles.single.fills.single.paise, 315000);
    final v = book([pay('2026-12-30', 3150, 'City Fuels', 'Fuel')], p).vehicles.single;
    expect([v.fills.length, v.fills.single.km, v.fills.single.place], [1, 27960, 'City Fuels']);
  });

  test('two vehicles keep apart', () {
    final f = fuel(n: 4), b = book(f, {
      ...readings(f), 'car:c1': {...car, 'at': 1}, 'car:c2': {'type': 'Scooter', 'fuel': 'Petrol', 'at': 2},
      'km:${f[2]['id']}': {'car': 'c2', 'km': 5000, 'price': 105, 'full': true},
      'renew:b': {'kind': 'bike', 'due': '2027-04-01'}, 'renew:p': {'kind': 'puc', 'due': '2027-03-13'},
    });
    expect([for (final v in b.vehicles) v.fills.length], [3, 1]);
    expect([for (final v in b.vehicles) v.insurance?.id], [null, 'b']);
    expect([for (final v in b.vehicles) v.puc?.id], ['p', null]);
    expect(b.vehicles.last.name, 'Your scooter');
  });

  test('how long a PUC certificate lasts', () {
    expect(pucFor('2024-03-14', '2027-03-13').months, 36);
    expect(pucFor('2020-05-01', '2026-12-01').months, 12);
    expect(pucFor('2018-05-01', '2026-12-01').months, 6);
    expect(pucFor('2008-05-01', '2026-12-01').months, 3);
    expect(pucFor('2024-03-14', '2027-03-13', electric: true).months, 0);
    expect(registeredUntil('2024-03-14'), '2039-03-13');
  });

  test('the loan is paid', () {
    final more = {'loans': [{'id': 'l', 'name': 'Car loan', 'original_amount': 500000, 'balance': 0, 'balance_as_of': '2026-12-03', 'emi': 9400, 'yearly_rate': .09}]};
    final v = book(const [], {'car:c1': {...car, 'loan': 'l', 'steps': {'letter': true}}}, more: more).vehicles.single;
    expect([v.loanPaid, v.freeing, v.stepsDone], [true, true, 2]);
    expect(book(const [], {'car:c1': {...car, 'loan': 'l'}}, more: {'loans': [{...more['loans']!.single, 'balance': 90000}]}).vehicles.single.loanPaid, false);
  });

  test('the sample data has a car', () {
    final d = SampleDevice(File('docs/format.json').readAsStringSync(), at('2027-01-02')), v = Book(d.state, d.history).vehicles.single;
    expect(v.stretches.length, greaterThan(5));
    expect(v.far, inInclusiveRange(14, 18));
    expect([v.insurance != null, v.puc != null, v.nextService.isNotEmpty, v.open.length], [true, true, true, 1]);
  });

  test('reads a meter', () {
    expect(readMeter(['ODO', '27960 km', 'TRIP A 312.4', '14:05'], near: 27900), 27960);
    expect(readMeter(['2 7 9 6 0', '88'], near: 27500, least: 27480), 27960);
    expect(readMeter(['RANGE 310 km', '27960'], near: 27500, least: 27480), 27960);
    expect(readMeter(['26.5 C', 'P R N D']), null);
    expect(readMeter(['120'], near: 27900, least: 27480), null);
  });

  test('reads a service bill and a registration', () {
    final s = readService(['EXAMPLE MOTORS', 'Job Card No: JC/2231', 'Date: 12/03/2026', 'Odometer: 20,200 km', 'Engine oil 5W30', 'Oil filter', 'Air filter element', 'Grand Total Rs. 8,600.00', 'Next service at 30,200 km or 12/03/2027'], '2027-01-02');
    expect([s.day, s.km, s.paise, s.what], ['2026-03-12', 20200, 860000, 'Oil, oil filter, air filter']);
    final r = readRc(['CERTIFICATE OF REGISTRATION', 'Regn. No XX01AB1234', 'Date of Regn. 14-03-2024', 'Regn. Validity 13-03-2039', 'Fuel: PETROL', 'Maker: HYUNDAI MOTOR INDIA', 'Vehicle class: Motor Car (LMV)'], '2027-01-02');
    expect([r.since, r.until, r.fuel, r.type, r.name], ['2024-03-14', '2039-03-13', 'Petrol', 'Car', 'Hyundai']);
  });
}
