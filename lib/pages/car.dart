import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/car_rules.dart';
import '../core/json.dart';
import '../core/renewals.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../sheets/add.dart';
import '../sheets/car.dart';
import '../sheets/paper.dart';
import '../sheets/payment.dart' show DayField;
import '../sheets/renewal.dart';
import '../vehicle.dart';
import '../words.dart';
import 'renewals.dart' show PageTop;
import 'tax.dart' show ShareBar;

// The pages of a car or bike. The sums are in vehicle.dart.

/// "₹9.40"
/// A day to come, with its year when that is about a year away.
String _by(Book b, String day) => daysBetween(day, b.today) > 330 ? dayMonthYear(day) : dayMonth(day);
String perKmText(double paise) => '₹${(paise / 100).toStringAsFixed(2)}';
Ico rideSign(Vehicle v) => v.isCar ? Ico.car : Ico.bike;

/// The colours of the four kinds of cost: fuel, cover, service and road.
List<(Color, double)> costParts(Look l, Vehicle v) => [(l.primary, v.fuelCost / 100), (l.hue('teal'), v.coverCost / 100), (l.violet, v.serviceCost / 100), (l.warn, v.roadCost / 100)];

/// Your vehicles at the top of the renewals, or a way to add one.
class CarLines extends StatelessWidget {
  const CarLines({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, all = app.book.vehicles;
    return Panel(
      child: Column(
        children: [
          for (final v in all)
            Line(
              lead: Badge(rideSign(v), l.hue('blue')),
              title: v.name,
              detail: v.freeing ? 'The loan is paid, ${v.stepsDone} of 5 steps done' : v.cost > 0 ? '${r0(v.cost)} ${v.wholeYear ? 'in the last 12 months' : 'since ${dayMonth(v.from)}'}' : 'Costs, kilometres and papers',
              onTap: () => app.goCar(CarPage.main, v.id),
            ),
          if (all.isEmpty) Line(lead: Badge(Ico.car, l.hue('blue')), title: 'Add your car or bike', detail: 'What it costs, and when it needs a service', wrap: true, onTap: () => openVehicle(context)),
        ],
      ),
    );
  }
}

List<Widget> carPage(BuildContext context) {
  final app = context.app, v = app.car;
  if (v == null) {
    return [
      const PageTop('Your car or bike', 'What it costs, and what it needs'),
      const Panel(child: Nothing(Ico.car, 'No vehicle yet', 'Add it, and Sorted works out what a kilometre costs, how far a litre takes you and when it is due for a service.')),
      const SizedBox(height: 16),
      Btn('Add a vehicle', () => openVehicle(context), primary: true, wide: true),
    ];
  }
  final main = app.carPage == CarPage.main;
  return [
    if (!main || app.shows(Part.renewals)) Align(alignment: Alignment.centerLeft, child: Link(main ? 'Renewals' : v.name, app.back, back: true)),
    ...switch (app.carPage) {
      CarPage.main => _main(context, v),
      CarPage.mileage => _mileage(context, v),
      CarPage.service => _service(context, v),
      CarPage.papers => _papers(context, v),
      CarPage.loan => _loan(context, v),
    },
  ];
}

List<Widget> _main(BuildContext context, Vehicle v) {
  final app = context.app, l = context.look, all = app.book.vehicles, per = v.perKm(lost: v.countsLoss), far = v.far, daily = v.daily, meter = v.meter, open = v.open.firstOrNull;
  Widget ends(Renewal r, Ico icon, Color color, String name) => Line(lead: Badge(icon, color), title: name, detail: '${r.days < 0 ? 'Ended' : 'Ends'} on ${r.days.abs() > 330 ? dayMonthYear(r.due) : dayMonth(r.due)}', value: timeLeft(r.days), valueColor: r.days <= 60 ? l.warn : null, onTap: () => openRenewal(context, r.id));
  final due = v.nextService, left = due.isEmpty ? 0 : daysBetween(due, app.book.today);
  return [
    PageTop(v.name, '${v.fuel}${v.since.isEmpty ? '' : ', first registered in ${monthYear(v.since.substring(0, 7))}'}'),
    if (all.length > 1) Pills([for (final o in all) Pill(o.name, () => app.goCar(CarPage.main, o.id), on: o.id == v.id, icon: rideSign(o))]),
    Panel(
      child: InkWell(
        onTap: v.cost > 0 ? () => openCosts(context, v) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Txt.quiet(v.wholeYear ? 'The last 12 months cost' : 'Costs since ${dayMonth(v.from)}', size: 15, weight: 500),
              Align(alignment: Alignment.centerLeft, child: Big(v.cost, count: true)),
              const SizedBox(height: 10),
              if (v.cost > 0) ShareBar(costParts(l, v)),
              Wells([
                ('Per km', per == null ? '–' : perKmText(per), null),
                ('Per ${v.unit}', far == null ? '–' : '${one(far)} km', null),
                ('Per month', daily == null ? '–' : kms((daily * 30.4 / 10).round() * 10), null),
              ]),
              if (per == null || far == null) Padding(padding: const EdgeInsets.only(top: 10), child: Txt.quiet(far != null ? 'The rest shows when two readings are three weeks apart.' : v.electric ? 'The rest shows after two full charges with the number on the meter.' : 'The rest shows after two full tanks with the number on the meter.')),
            ],
          ),
        ),
      ),
    ),
    if (v.freeing) Panel(child: Line(lead: Badge(Ico.ok, l.good), title: 'The loan is paid', detail: '${v.stepsDone} of 5 steps done', onTap: () => app.goCar(CarPage.loan))),
    if (v.isLow) Panel(child: Line(lead: Badge(Ico.alert, l.warn), title: 'Three tanks in a row took you less far', detail: 'Check the tyre pressure first', wrap: true, onTap: () => app.goCar(CarPage.mileage))),
    const Label('Coming up'),
    Panel(
      top: 0,
      child: Column(
        children: [
          if (v.insurance case final r?) ends(r, Ico.shield, l.good, 'Insurance'),
          Line(
            lead: Badge(Ico.tool, l.violet),
            title: 'Service',
            detail: due.isEmpty
                ? 'When was the last one?'
                : v.nextKm == null
                ? 'By ${_by(app.book, due)}'
                : v.kmFirst
                ? 'At ${kms(v.nextKm!)}, about ${_by(app.book, due)}'
                : '${_by(app.book, due)}, or at ${kms(v.nextKm!)}',
            value: due.isEmpty ? '' : v.late ? 'Late' : timeLeft(left),
            valueColor: v.late ? l.warn : null,
            wrap: true,
            onTap: () => app.goCar(CarPage.service),
          ),
          if (v.puc case final r?) ends(r, Ico.leaf, l.primary, 'PUC certificate'),
        ],
      ),
    ),
    Panel(
      child: Column(
        children: [
          if (open != null)
            Line(lead: Badge(Ico.fuel, l.warn), title: '${r0(open.paise)}${open.place.isEmpty ? '' : ' at ${open.place}'}', detail: '${dayMonth(open.day)}. What did the meter say?', wrap: true, onTap: () => openFill(context, v, open)),
          Line(lead: Badge(Ico.meter, l.primary), title: meter == null ? 'Kilometres' : kms(meter.km), detail: meter == null ? 'Add a fill to start' : 'Read on ${dayMonth(meter.day)}', onTap: () => app.goCar(CarPage.mileage)),
        ],
      ),
    ),
    Two(Btn(v.electric ? 'Add a charge' : 'Add a fill', () => openFill(context, v), wide: true), Btn('Papers and help', () => app.goCar(CarPage.papers), primary: true, wide: true)),
    Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(child: Link('Change this vehicle', () => openVehicle(context, v), middle: true)),
        Flexible(child: Link('Add another', () => openVehicle(context), middle: true)),
      ],
    ),
  ];
}

// ---- Kilometres a litre ----

List<Widget> _mileage(BuildContext context, Vehicle v) {
  final l = context.look, all = v.stretches, last = all.lastOrNull, far = v.far, shown = all.length > 6 ? all.sublist(all.length - 6) : all, by = {for (final s in all) s.id: s};
  final off = last == null || far == null || far <= 0 ? 0 : ((last.far / far - 1) * 100).round(), most = shown.fold(0.0, (m, s) => s.far > m ? s.far : m);
  return [
    PageTop(
      last == null ? 'Kilometres a ${v.unit}' : '${one(last.far)} km a ${v.unit}',
      last == null ? 'It needs two full tanks' : off.abs() < 3 ? 'The same as over the year' : off > 0 ? '$off% more than over the year' : '${-off}% less than over the year',
    ),
    if (shown.isNotEmpty)
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Txt.quiet(v.electric ? 'Each full charge, in km a unit' : 'Each full tank, in km a ${v.unit}'),
            const SizedBox(height: 8),
            Bars(size: 12.5, [for (final s in shown) (top: one(s.far), bottom: dayMon(s.day), label: '${dayMonth(s.day)}, ${one(s.far)} km a ${v.unit}', share: s.far / most, on: identical(s, last), onTap: null)]),
          ],
        ),
      )
    else
      Panel(child: Nothing(Ico.fuel, 'Fill up twice', 'Fill the ${v.electric ? 'battery' : 'tank'}, enter what the meter says, and do the same the next time. Then you see it here.')),
    if (v.fills.isNotEmpty)
      Panel(
        child: Column(
          children: [
            for (final f in v.fills.reversed.take(12))
              InkWell(
                onTap: () => openFill(context, v, f),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Txt(f.day.substring(0, 4) == context.app.book.today.substring(0, 4) ? dayMonth(f.day) : dayMonthYear(f.day)),
                            Txt.quiet(by[f.id] != null ? '${kms(by[f.id]!.km)} on ${much(by[f.id]!.litres)} ${units(v, by[f.id]!.litres)}, ${r0(by[f.id]!.paise)}' : f.said ? '${kms(f.km)} on the meter, ${r0(f.paise)}' : r0(f.paise)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (by[f.id] case final s?) Txt(one(s.far), size: 15, weight: 550) else Txt.quiet(!f.said ? 'No reading' : f.full ? 'Start' : v.electric ? 'Part charge' : 'Part fill', size: 15),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(v.isLow ? 'It has dropped' : 'Sorted tells you when it drops', color: v.isLow ? l.warn : null, weight: v.isLow ? 550 : 400),
          const SizedBox(height: 4),
          Txt.quiet(v.isLow ? 'The last three tanks are more than 15% below your usual. Low tyre pressure is the first thing to check.' : 'If three tanks in a row stay 15% below your usual, it says so once. Low tyre pressure is the first thing to check.'),
        ],
      ),
    ),
    Padding(padding: const EdgeInsets.fromLTRB(6, 14, 6, 0), child: Txt.quiet(v.electric ? 'A charge counts only from one full battery to the next. A part charge is added to the next full one.' : 'A tank counts only from one full tank to the next. A part fill is added to the next full one.')),
    const SizedBox(height: 16),
    Btn(v.electric ? 'Add a charge' : 'Add a fill', () => openFill(context, v), wide: true),
  ];
}

/// "litres", "kg" or "units".
String units(Vehicle v, [double n = 2]) => v.unit == 'kg' || n == 1 ? v.unit : '${v.unit}s';

// ---- Service ----

List<Widget> _service(BuildContext context, Vehicle v) {
  final app = context.app, l = context.look, due = v.nextService, left = v.kmLeft, perMonth = v.daily == null ? 0 : (v.daily! * 30.4 / 10).round() * 10;
  Future<void> every(Json x) async {
    await app.device.pref('$carPref${v.id}', {...v.x, ...x, 'reminds': false});
    await app.keepService();
  }

  final km = v.isCar ? const [5000, 10000, 15000] : const [3000, 5000, 6000];
  return [
    PageTop(
      due.isEmpty ? 'When was the last service?' : v.late ? 'The service is late' : 'Next service by ${_by(app.book, due)}',
      due.isEmpty ? 'Add it, and Sorted tells you when the next one is due' : v.nextKm == null ? '${many(v.everyMonths, 'month')} after the last one' : 'Or at ${kms(v.nextKm!)}, whichever is first',
    ),
    if (left != null)
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [Expanded(child: Txt(left < 0 ? '${kms(-left)} over' : '${kms(left)} to go', color: left < 0 ? l.warn : null)), Txt.quiet('${number((v.everyKm - left).round())} of ${number(v.everyKm)}', size: 15)]),
            Meter((v.everyKm - left) / v.everyKm, color: left < 0 ? l.warn : null),
            if (perMonth > 0) Padding(padding: const EdgeInsets.only(top: 10), child: Txt.quiet('You drive about ${kms(perMonth)} a month, so ${v.kmFirst ? 'the kilometres come first' : 'the date comes first'}.')),
          ],
        ),
      ),
    if (v.maybeServed.isNotEmpty)
      Panel(
        title: 'Was one of these a service?',
        child: Column(children: [for (final e in v.maybeServed) Line(lead: Badge(Ico.tool, l.violet), title: e.payee, detail: dayMonth(e.day), value: r0(e.paise), onTap: () => openServed(context, v, null, false, e))]),
      ),
    if (v.served.isNotEmpty) ...[
      const Label('Done'),
      Panel(
        top: 0,
        child: Column(
          children: [
            for (final s in v.served)
              InkWell(
                onTap: () => openServed(context, v, s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  child: Row(
                    children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(dayMonthYear(s.day)), if (s.km > 0 || s.what.isNotEmpty) Txt.quiet([if (s.km > 0) kms(s.km), if (s.what.isNotEmpty) s.what].join('. '))])),
                      const SizedBox(width: 12),
                      if (s.paise > 0) Txt(r0(s.paise), size: 15),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
    Panel(
      child: Column(
        children: [
          if (app.device.keepsPapers) Line(lead: Badge(app.device.hasCamera ? Ico.cam : Ico.doc, l.violet), title: 'Add a service bill', detail: 'Sorted reads the date, km and amount', wrap: true, onTap: () => openServed(context, v, null, true)),
          Line(lead: Badge(Ico.pen, l.primary), title: 'Type it in', detail: 'The day and the kilometres', onTap: () => openServed(context, v)),
        ],
      ),
    ),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Txt.quiet('Every'),
          Pills(top: 8, [
            for (final n in {...km, v.everyKm}.toList()..sort()) Pill(kms(n), () => every({'everyKm': n}), on: n == v.everyKm),
            Pill('Other', () => openEveryKm(context, v)),
          ]),
          Pills(top: 8, [for (final n in {6, 12, v.everyMonths}.toList()..sort()) Pill(many(n, 'month'), () => every({'everyMonths': n}), on: n == v.everyMonths)]),
          const SizedBox(height: 10),
          Txt.quiet(v.isCar ? 'Take it from your car’s service book.' : 'Take it from your service book.'),
        ],
      ),
    ),
  ];
}

// ---- Papers ----

List<Widget> _papers(BuildContext context, Vehicle v) {
  final app = context.app, b = app.book, l = context.look, keeps = app.shows(Part.documents), rule = v.puc == null ? null : pucFor(v.since, v.puc!.days < 0 ? b.today : v.puc!.due, electric: v.electric);
  final rows = [
    (Ico.shield, l.good, 'Insurance', v.cover, v.insurance),
    if (!v.electric) (Ico.leaf, l.primary, 'PUC certificate', 'puc', v.puc),
    (rideSign(v), l.violet, 'Registration (RC)', 'rc', v.rc),
    (Ico.doc, l.hue('teal'), 'Driving licence', 'licence', v.licence),
  ];
  String ends(String day) => '${day.compareTo(b.today) < 0 ? 'Ended' : 'Ends'} on ${dayMonthYear(day)}';
  final show = [for (final (k, r) in [('rc', v.rc), (v.cover, v.insurance), ('puc', v.puc), ('licence', v.licence)]) ?v.paper(k, r)];
  return [
    PageTop('Papers', keeps ? 'Kept on this device' : 'What ends, and when'),
    Panel(
      child: Column(
        children: [
          for (final (icon, color, name, kind, r) in rows)
            () {
              final p = keeps ? v.paper(kind, r) : null, day = r?.due ?? p?.due ?? '', about = kind == 'rc' && day.isEmpty ? v.rcEnds : '';
              return Line(
                lead: Badge(icon, color),
                title: name,
                detail: day.isNotEmpty ? ends(day) : about.isNotEmpty ? '${ends(about)}, 15 years' : p != null ? 'In Documents' : 'Not added yet',
                value: r == null && p == null ? 'Add' : '',
                valueColor: l.link,
                detailColor: day.isNotEmpty && day.compareTo(b.today) < 0 ? l.warn : null,
                onTap: () => p != null && p.pages.isNotEmpty ? openPaper(context, p.id) : r != null ? openRenewal(context, r.id) : keeps ? openAdd(context) : openNewRenewal(context, kind: lifeKind(kind), car: v.id),
              );
            }(),
        ],
      ),
    ),
    if (rule != null && rule.months > 0 && rule.why.isNotEmpty)
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Txt('Your next PUC lasts ${rule.months % 12 == 0 ? many(rule.months ~/ 12, 'year') : many(rule.months, 'month')}'),
            const SizedBox(height: 4),
            Txt.quiet('Since November 2026, ${rule.why}.${v.puc!.days >= 0 ? ' Yours stays valid until ${dayMonth(v.puc!.due)}. From ten days before that, renewing loses you no days.' : ''}'),
          ],
        ),
      ),
    if (v.electric) Panel(pad: true, child: Txt.quiet('An electric vehicle needs no PUC certificate.')),
    Panel(
      child: Column(
        children: [
          if (show.isNotEmpty) Line(lead: Badge(Ico.book, l.primary), title: 'Show the papers', detail: 'One after the other', onTap: () => showPapers(context, show, 'Papers')),
          Line(lead: Badge(Ico.call, l.warn), title: 'If something happens', detail: 'Emergency numbers, and what to do', wrap: true, onTap: () => openHelp(context, v)),
        ],
      ),
    ),
    const Padding(padding: EdgeInsets.fromLTRB(6, 14, 6, 0), child: Txt.quiet('An officer may ask for them in DigiLocker or mParivahan. A picture in Sorted does not replace those.')),
  ];
}

// ---- After the last payment of the loan ----

List<Widget> _loan(BuildContext context, Vehicle v) {
  final app = context.app, l = context.look, nocId = '${renewPref}noc-${v.id}', noc = app.book.renewal('noc-${v.id}');
  final paid = app.book.section('loans').where((x) => Book.loanId(x) == v.x['loan']).firstOrNull, seen = str(paid, 'balance_as_of');
  final steps = [
    ('', 'Last payment gone through', isDay(seen) ? 'Zero since ${dayMonth(seen)}' : 'Nothing is left to pay'),
    ('letter', 'Letter that the loan is closed', 'From the bank. Keep it in Documents'),
    ('noc', 'NOC and Form 35 from the bank', 'Signed by the bank. The NOC has an end date'),
    ('rc', 'Take the bank off the RC', 'On the Parivahan website, for a state fee'),
    ('insurer', 'Tell your insurer', 'So that a claim is paid to you'),
  ];
  return [
    PageTop('The loan is paid', v.isCar ? 'Now the car has to be put in your name alone' : 'Now it has to be put in your name alone'),
    Panel(
      pad: true,
      child: Row(
        children: [
          Ring([(l.good, v.stepsDone / 5)], size: 54, width: 20),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt('${v.stepsDone} of 5 done', size: 19, weight: 600), Txt.quiet(yes(v.steps, 'rc') ? 'The bank is off your RC' : 'The bank is still named on your RC')])),
        ],
      ),
    ),
    Panel(
      child: Column(
        children: [
          for (final (id, title, text) in steps)
            Press(
              onTap: id.isEmpty ? null : () => app.device.pref('$carPref${v.id}', {...v.x, 'steps': {...v.steps, id: !yes(v.steps, id)}}),
              toggled: id.isEmpty || yes(v.steps, id),
              label: title,
              firm: false,
              scale: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: id.isEmpty || yes(v.steps, id) ? l.good.withValues(alpha: .2) : null, border: id.isEmpty || yes(v.steps, id) ? null : Border.all(color: l.quiet, width: 2)),
                      child: id.isEmpty || yes(v.steps, id) ? Sign(Ico.ok, size: 16, color: l.good) : null,
                    ),
                    const SizedBox(width: 13),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title), Txt.quiet(text)])),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DayField(label: 'When does the NOC end? Sorted reminds you before', value: noc?.due ?? '', set: (d) => app.device.pref(nocId, {...?noc?.x, 'kind': 'other', 'name': 'NOC from the bank', 'due': d, 'car': v.id})),
          if (app.device.captures) Padding(padding: const EdgeInsets.only(top: 6), child: Link('Open Parivahan', () => app.device.ask('openWeb', ['https://parivahan.gov.in/']))),
        ],
      ),
    ),
    const Padding(padding: EdgeInsets.fromLTRB(6, 14, 6, 0), child: Txt.quiet('This page appears by itself once the loan is down to zero.')),
  ];
}
