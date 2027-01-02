import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/car_papers.dart';
import '../core/car_rules.dart';
import '../core/json.dart';
import '../core/ledger.dart' show newId;
import '../core/renewals.dart';
import '../device/device.dart';
import '../icons.dart';
import '../look.dart';
import '../pages/car.dart';
import '../parts.dart';
import '../vehicle.dart';
import '../words.dart';
import 'paper.dart';
import 'payment.dart' show DayField;
import 'sheet.dart';

// Adding a vehicle, a fill and a service, what the costs are made of, and help after an accident.

void openVehicle(BuildContext context, [Vehicle? v]) => openSheet(context, (_) => [_VehicleForm(v)]);
void openFill(BuildContext context, Vehicle v, [Fill? f]) => openSheet(context, (_) => [_FillForm(v, f)]);
/// With [pay], a payment that was for it.
void openServed(BuildContext context, Vehicle v, [Served? s, bool photo = false, Entry? pay]) => openSheet(context, (_) => [_ServedForm(v, s, photo, pay)]);
void openHelp(BuildContext context, Vehicle v) => openSheet(context, (_) => [_Help(v.id)]);

/// The fill of a payment that a notification asked about.
void openFillOf(BuildContext context, String id) {
  for (final v in context.act.book.vehicles) {
    final f = v.fills.where((f) => f.id == id || f.e?.id == id || f.e?.alert?.id == id).firstOrNull;
    if (f != null) return openFill(context, v, f);
  }
}

/// A photo, or a file where there is no camera, with the text on it. Null when it was called off.
Future<({Picked file, List<String> lines})?> _photo(BuildContext context) async {
  final d = context.act.device;
  try {
    final p = d.hasCamera ? await d.photograph() : await d.pickPaper();
    if (p == null) return null;
    try {
      return (file: p, lines: await d.linesOfPaper(p.bytes, ''));
    } catch (_) {
      return (file: p, lines: const <String>[]);
    }
  } on FormatException {
    if (context.mounted) context.act.tell('The photo could not be taken. Try again.');
    return null;
  }
}

Widget _problem(BuildContext context, String s) => s.isEmpty ? const SizedBox() : Padding(padding: const EdgeInsets.only(top: 10), child: Txt(s, size: 14, color: context.look.warn));

// ---- A vehicle ----

class _VehicleForm extends StatefulWidget {
  const _VehicleForm(this.old);
  final Vehicle? old;
  @override
  State<_VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends State<_VehicleForm> {
  late final v = widget.old, x = {...?v?.x};
  late String type = v?.type ?? 'Car', fuel = v?.fuel ?? 'Petrol', since = v?.since ?? '', loan = str(x, 'loan');
  late final name = TextEditingController(text: str(x, 'name')), km = TextEditingController(text: v?.meter == null ? '' : number(v!.meter!.km.round()));
  late final String kmWas = km.text;
  Picked? rc;
  String until = '', plate = '', wrong = '', said = '';
  bool removing = false, reading = false, picked = false;

  @override
  void dispose() {
    name.dispose();
    km.dispose();
    super.dispose();
  }

  /// The loan that is for it, going by its name.
  LoanNow? _loan(Book b) {
    // A loan that is with another vehicle stays there.
    final taken = {for (final o in b.vehicles) if (o.id != v?.id) str(o.x, 'loan')}, free = b.loans.where((l) => !taken.contains(Book.loanId(l.loan)));
    return free.where((l) => Book.loanId(l.loan) == loan).firstOrNull ?? free.where((l) => RegExp(type == 'Car' ? r'\b(car|auto|vehicle)\b' : r'\b(bike|scooter|two.?wheeler|vehicle|motor\w*)\b', caseSensitive: false).hasMatch(str(l.loan, 'name'))).firstOrNull;
  }

  Future<void> _rc() async {
    setState(() => reading = true);
    final p = await _photo(context);
    if (!mounted) return;
    setState(() {
      reading = false;
      if (p == null) return;
      final r = readRc(p.lines, context.act.book.today);
      rc = p.file;
      if (r.type.isNotEmpty) type = r.type;
      if (r.fuel.isNotEmpty) fuel = r.fuel;
      if (r.since.isNotEmpty) since = r.since;
      if (r.name.isNotEmpty && name.text.trim().isEmpty) name.text = r.name;
      until = r.until;
      plate = r.number;
      said = r.since.isEmpty && r.fuel.isEmpty ? 'Sorted could not read much on it. Please fill in the rest.' : 'Filled in from the photo. Please check it.';
    });
  }

  Future<void> _save() async {
    final app = context.act, b = app.book, nav = Navigator.of(context), now = kmOf(km.text), id = v?.id ?? newId(), fresh = v == null;
    if (km.text.trim().isNotEmpty && km.text != kmWas) {
      final bad = now == null ? 'Enter the kilometres on the meter.' : v?.wrongKm(now, b.today) ?? '';
      if (bad.isNotEmpty) return setState(() => wrong = bad);
      x
        ..['km'] = plain(now!)
        ..['kmOn'] = b.today;
    }
    x
      ..['type'] = type
      ..['fuel'] = fuel
      ..['name'] = name.text.trim()
      ..['since'] = since
      ..['loan'] = loan
      ..putIfAbsent('at', () => whole(b.s, 'now'))
      ..removeWhere((_, v) => v == '' || v == false);
    if (!await app.device.pref('$carPref$id', x)) {
      if (mounted) setState(() => wrong = 'That could not be saved. Try again, with a shorter name.');
      return;
    }
    if (rc != null && app.shows(Part.documents)) {
      final paper = newId(), had = app.book.vehicles.where((v) => v.id == id).firstOrNull?.rc;
      if (await app.device.keepPaper(paper, {'kind': 'rc', 'name': lifeKind('rc').name, 'at': whole(b.s, 'now'), if (plate.isNotEmpty) 'number': plate, if (until.isNotEmpty) 'due': until, if (until.isNotEmpty) 'renewal': had?.id ?? 'rc-$id'}, [rc!]) && until.isNotEmpty) {
        await app.device.pref('$renewPref${had?.id ?? 'rc-$id'}', {...?had?.x, 'kind': 'rc', 'name': had?.name ?? lifeKind('rc').name, 'due': until, 'paper': paper, 'car': id});
      }
    }
    await app.keepService();
    nav.pop();
    if (fresh) {
      app.goCar(CarPage.main, id);
      app.tell('Added', () => app.device.pref('$carPref$id', null));
    }
  }

  Future<void> _remove() async {
    if (!removing) return setState(() => removing = true);
    final app = context.act, nav = Navigator.of(context), old = v!.x, service = app.book.renewal(v!.serviceId)?.x;
    await app.device.pref('$carPref${v!.id}', null);
    if (service != null) await app.device.pref('$renewPref${v!.serviceId}', null);
    nav.pop();
    app.go(app.shows(Part.renewals) ? Tab.renewals : Tab.car);
    app.tell('${v!.name} removed', () async {
      await app.device.pref('$carPref${v!.id}', old);
      if (service != null) await app.device.pref('$renewPref${v!.serviceId}', service);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, first = v?.main ?? b.vehicles.isEmpty, bank = _loan(b);
    // A new one takes its loan along, unless it is switched off.
    if (v == null && !picked) loan = bank == null ? '' : Book.loanId(bank.loan);
    final tanks = !first ? const <Entry>[] : [for (final e in b.all) if (e.isOk && e.out && e.category == 'Fuel' && (since.isEmpty || e.day.compareTo(since) >= 0)) e], places = {for (final e in tanks) e.payee}.toList(), rest = !first ? 0 : b.all.where((e) => e.isOk && e.out && e.category == 'Car').length;
    final cover = type == 'Car' ? 'car' : 'bike', policy = b.renewals.where((r) => r.kind.id == cover && (str(r.x, 'car').isEmpty || str(r.x, 'car') == v?.id)).firstOrNull;
    Widget found(String text, String detail, String key) => SwitchFact(text, detail, x['no$key'] != true, (on) => setState(() => x['no$key'] = !on));
    final owed = b.section('loans').where((x) => Book.loanId(x) == loan).firstOrNull;
    final finds = [
      if (tanks.isNotEmpty) found(many(tanks.length, 'fuel payment'), places.length == 1 ? places.single : '${places.first} and ${many(places.length - 1, 'other')}', 'fuel'),
      if (rest > 0) found(many(rest, 'other car payment'), 'Service, FASTag and parking', 'rest'),
      if (policy != null) found(policy.name, 'In Renewals', 'insurance'),
      if (bank != null)
        SwitchFact(str(bank.loan, 'name', 'Loan'), bank.emi > 0 ? '${r0(bank.emi * 100)} a month' : 'In Plan', loan.isNotEmpty, (on) => setState(() {
          picked = true;
          loan = on ? Book.loanId(bank.loan) : '';
        })),
      if (v != null && loan.isNotEmpty && (bank != null || owed != null)) SwitchFact('The loan is paid off', 'Shows what is left to do with the bank', x['loanPaid'] == true, (on) => setState(() => x['loanPaid'] = on)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(v == null ? 'Add a vehicle' : v!.name, above: v == null ? '' : 'Change', lead: v == null ? null : Badge(rideSign(v!), l.hue('blue'))),
        const SizedBox(height: 6),
        Pills([for (final t in vehicleTypes) Pill(t, () => setState(() => type = t), on: t == type)]),
        const Padding(padding: EdgeInsets.only(top: 14), child: Txt.quiet('Runs on')),
        Pills(top: 8, [for (final f in fuels) Pill(f, () => setState(() => fuel = f), on: f == fuel)]),
        Field(label: 'What you call it', text: name, hint: 'Blue hatchback', max: 30),
        Two(top: 0, DayField(label: 'First registered', value: since, first: 1980, last: b.today, set: (d) => setState(() => since = d)), Field(label: 'Kilometres now', text: km, hint: '27,960', number: true, max: 10)),
        if (finds.isNotEmpty) ...[const Padding(padding: EdgeInsets.only(top: 18), child: Txt.quiet('Found in Sorted')), ...finds],
        if (said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Txt(said, size: 14, color: l.warn)),
        _problem(context, wrong),
        const Padding(padding: EdgeInsets.only(top: 12), child: Txt.quiet('The number plate is not needed. A photo of the RC fills this in.')),
        Two(Btn(reading ? 'One moment' : rc != null ? 'Photo added' : app.device.hasCamera ? 'Photo of the RC' : 'File of the RC', reading || !app.device.keepsPapers ? null : _rc, wide: true), Btn('Save', _save, primary: true, wide: true)),
        if (v != null) Link(removing ? 'Yes, remove it' : 'Remove this vehicle', _remove, middle: true),
        if (removing) const Txt.quiet('Your payments, renewals and documents stay.', align: TextAlign.center),
      ],
    );
  }
}

// ---- A fill ----

class _FillForm extends StatefulWidget {
  const _FillForm(this.v, this.f);
  final Vehicle v;
  final Fill? f;
  @override
  State<_FillForm> createState() => _FillFormState();
}

class _FillFormState extends State<_FillForm> {
  late Vehicle v = widget.v;
  late final Fill? f = widget.f;
  late String day = f?.day ?? v.b.today;
  late bool full = f?.full ?? true;
  late final km = TextEditingController(text: (f?.km ?? 0) > 0 ? number(f!.km.round()) : ''), paid = TextEditingController(text: f == null ? '' : numberText(f!.paise / 100));
  late final price = TextEditingController(), litres = TextEditingController();
  String wrong = '', said = '';
  bool reading = false, removing = false;

  /// Comes from a payment, so its sum and day stand.
  bool get bank => f?.e != null;

  @override
  void initState() {
    super.initState();
    final p = (f?.price ?? 0) > 0 ? f!.price : v.priceOn(day);
    if (p > 0) price.text = p.toStringAsFixed(2);
    _litres();
  }

  @override
  void dispose() {
    for (final t in [km, paid, price, litres]) {
      t.dispose();
    }
    super.dispose();
  }

  double get _paid => bank ? f!.paise / 100 : amountOf(paid.text) ?? 0;
  double get _price => double.tryParse(price.text.replaceAll(RegExp('[₹, ]'), '')) ?? 0;
  double get _much => double.tryParse(litres.text.replaceAll(RegExp('[, ]'), '')) ?? 0;

  /// The price stays, and the litres follow. Typed litres change the price instead.
  void _litres() => litres.text = _price > 0 && _paid > 0 ? one(_paid / _price) : '';
  void _prices() {
    if (_much > 0 && _paid > 0) price.text = (_paid / _much).toStringAsFixed(2);
  }

  Future<void> _meter() async {
    setState(() => reading = true);
    final p = await _photo(context);
    if (!mounted) return;
    setState(() {
      reading = false;
      if (p == null) return;
      final n = readMeter(p.lines, near: v.kmNow ?? 0, least: v.meter == null || day.compareTo(v.meter!.day) < 0 ? 0 : v.meter!.km);
      said = n == null ? 'Sorted could not read the number. Please type it in.' : 'Read from the photo. Please check it.';
      if (n != null) km.text = number(n.round());
    });
  }

  Future<void> _save() async {
    final app = context.act, nav = Navigator.of(context), n = kmOf(km.text), bad = n == null ? 'Enter the kilometres on the meter.' : v.wrongKm(n, day, but: f?.id ?? '');
    if (bad.isNotEmpty) return setState(() => wrong = bad);
    if (_paid <= 0) return setState(() => wrong = 'Enter what you paid.');
    // Typed in although its payment is here: they are one.
    final pay = bank ? f : v.fills.where((x) => x.e != null && !x.said && x.id != f?.id && x.paise == (_paid * 100).round() && daysBetween(x.day, day).abs() <= 3).firstOrNull;
    final id = bank ? f!.id : pay?.id ?? f?.id ?? newId(), old = map(map(v.b.s, 'prefs'), '$kmPref$id')?['value'];
    final ok = await app.device.pref('$kmPref$id', {'car': v.id, 'km': plain(n!), if (_price > 0) 'price': plain(_price), 'full': full, if (pay == null) ...{'day': day, 'paid': plain(_paid)}});
    if (!ok) {
      if (mounted) setState(() => wrong = 'That could not be saved. Try again.');
      return;
    }
    if (f != null && !bank && id != f!.id) await app.device.pref('$kmPref${f!.id}', null);
    await app.keepService();
    nav.pop();
    final now = app.book.vehicles.where((x) => x.id == v.id).firstOrNull, got = now?.stretches.where((s) => s.id == id).firstOrNull;
    app.tell(got == null ? 'Saved' : '${one(got.far)} km a ${v.unit}', () async {
      await app.device.pref('$kmPref$id', old);
      await app.keepService();
    });
  }

  Future<void> _remove() async {
    if (!removing) return setState(() => removing = true);
    final app = context.act, nav = Navigator.of(context), x = f!.x;
    // A payment stays. Only what the meter said goes.
    await app.device.pref('$kmPref${f!.id}', null);
    nav.pop();
    app.tell('Removed', () => app.device.pref('$kmPref${f!.id}', x));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, all = app.book.vehicles, n = kmOf(km.text) ?? 0, tried = full && n > 0 ? v.tried(f?.id ?? '', day, n, _much) : null;
    final ok = tried != null && tried.far > 1.5 && tried.far < 150;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(v.electric ? 'Charging' : v.fuel, above: bank ? '${r0(f!.paise)}${f!.place.isEmpty ? '' : ' at ${f!.place}'}, ${dayMonth(day)}' : v.name, lead: Badge(Ico.fuel, l.primary)),
        if (all.length > 1) Pills([for (final o in all) Pill(o.name, () => setState(() {
          v = o;
          _litres();
        }), on: o.id == v.id)]),
        if (!bank)
          Two(top: 0, DayField(label: 'Day', value: day, last: app.book.today, set: (d) => setState(() => day = d)), Field(label: 'You paid', text: paid, hint: '₹3,150', number: true, max: 10, changed: (_) => setState(_litres))),
        Field(label: 'Kilometres on the meter', text: km, hint: v.kmNow == null ? '27,960' : 'about ${number((v.kmNow! / 10).round() * 10)}', number: true, max: 10, focus: bank && n == 0, changed: (_) => setState(() => wrong = '')),
        Two(
          top: 0,
          Field(label: v.unit == 'unit' ? 'Price of a unit' : 'Price of a ${v.unit}', text: price, hint: '₹0', number: true, max: 8, changed: (_) => setState(_litres)),
          Field(label: v.unit == 'kg' ? 'Kilograms' : v.electric ? 'Units' : 'Litres', text: litres, hint: '0', number: true, max: 8, changed: (_) => setState(_prices)),
        ),
        const SizedBox(height: 6),
        SwitchFact(v.electric ? 'The battery is full' : 'The tank is full', 'Needed to work out km a ${v.unit}', full, (on) => setState(() => full = on)),
        if (ok)
          Panel(
            top: 8,
            pad: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Txt.quiet(v.electric ? 'Since the last full charge' : 'Since the last full tank'), Txt('${one(tried.far)} km a ${v.unit}', size: 26, weight: 600, height: 1.3), Txt.quiet('${kms(tried.km)} on ${much(tried.litres)} ${units(v, tried.litres)}')],
            ),
          ),
        if (app.device.keepsPapers && app.device.hasCamera) Panel(top: 8, child: Line(lead: Badge(Ico.cam, l.violet), title: reading ? 'One moment' : 'Photograph the meter', detail: 'Sorted reads the number on this phone', wrap: true, onTap: reading ? null : _meter)),
        if (said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Txt.quiet(said)),
        _problem(context, wrong),
        const SizedBox(height: 16),
        Btn('Save', _save, primary: true, wide: true),
        if (f != null && (!bank || f!.said)) Link(removing ? 'Yes, remove it' : bank ? 'Remove the reading' : 'Remove this fill', _remove, middle: true),
        if (!bank) const Padding(padding: EdgeInsets.only(top: 10), child: Txt.quiet('It counts for this vehicle only. When the payment comes in from your bank, the two become one.')),
      ],
    );
  }
}

// ---- A service ----

class _ServedForm extends StatefulWidget {
  const _ServedForm(this.v, this.s, this.photo, this.pay);
  final Entry? pay;
  final Vehicle v;
  final Served? s;

  /// Opens the camera at once.
  final bool photo;
  @override
  State<_ServedForm> createState() => _ServedFormState();
}

class _ServedFormState extends State<_ServedForm> {
  late final v = widget.v, s = widget.s;
  late String day = s?.day ?? widget.pay?.day ?? v.b.today;
  late final km = TextEditingController(text: (s?.km ?? 0) > 0 ? number(s!.km.round()) : ''), cost = TextEditingController(text: (s?.paise ?? widget.pay?.paise ?? 0) > 0 ? numberText((s?.paise ?? widget.pay!.paise) / 100) : ''), what = TextEditingController(text: s?.what);
  Picked? bill;
  String wrong = '', said = '';
  bool reading = false, removing = false, saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.photo) WidgetsBinding.instance.addPostFrameCallback((_) => _bill());
  }

  @override
  void dispose() {
    for (final t in [km, cost, what]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _bill() async {
    setState(() => reading = true);
    final p = await _photo(context);
    if (!mounted) return;
    setState(() {
      reading = false;
      if (p == null) return;
      bill = p.file;
      final r = readService(p.lines, context.act.book.today);
      if (r.day.isNotEmpty) day = r.day;
      if (r.km > 0) km.text = number(r.km.round());
      if (r.paise > 0) cost.text = numberText(r.paise / 100);
      if (r.what.isNotEmpty) what.text = r.what;
      said = r.day.isEmpty && r.km == 0 && r.paise == 0 ? 'Sorted could not read much on it. Please fill in the rest.' : 'Filled in from the photo. Please check it.';
    });
  }

  Future<void> _save() async {
    if (saving) return;
    final app = context.act, nav = Navigator.of(context), typed = km.text.trim().isNotEmpty, n = kmOf(km.text), paid = amountOf(cost.text);
    final bad = typed && n == null ? 'Enter the kilometres on the meter.' : typed ? v.wrongKm(n!, day, but: s?.id ?? '') : cost.text.trim().isNotEmpty && paid == null ? 'Enter an amount in rupees, such as 12000.' : '';
    if (bad.isNotEmpty) return setState(() => wrong = bad);
    setState(() => saving = true);
    final id = s?.id ?? newId(), old = s?.x;
    var paper = s?.paper ?? '';
    if (bill != null && app.shows(Part.documents)) {
      final to = newId();
      if (await app.device.keepPaper(to, {'kind': 'service', 'name': lifeKind('service').paperName, 'at': whole(v.b.s, 'now'), 'from': day, if (paid != null) 'price': plain(paid)}, [bill!])) paper = to;
    }
    final ok = await app.device.pref('$servedPref$id', {'car': v.id, 'day': day, if (n != null) 'km': plain(n), if (paid != null && paid > 0) 'cost': plain(paid), if (what.text.trim().isNotEmpty) 'what': what.text.trim(), if (paper.isNotEmpty) 'paper': paper});
    if (!ok) {
      if (mounted) {
        setState(() {
          saving = false;
          wrong = 'That could not be saved. Try again.';
        });
      }
      return;
    }
    await app.device.pref('$carPref${v.id}', {...v.x, 'reminds': false});
    await app.keepService();
    nav.pop();
    final next = app.book.vehicles.where((x) => x.id == v.id).firstOrNull?.nextService ?? '';
    app.tell(next.isEmpty ? 'Saved' : 'Saved. The next service is by ${dayMonthYear(next)}', () async {
      await app.device.pref('$servedPref$id', old);
      await app.keepService();
    });
  }

  Future<void> _remove() async {
    if (!removing) return setState(() => removing = true);
    final app = context.act, nav = Navigator.of(context), x = s!.x;
    await app.device.pref('$servedPref${s!.id}', null);
    await app.keepService();
    nav.pop();
    app.tell('Removed', () async {
      await app.device.pref('$servedPref${s!.id}', x);
      await app.keepService();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, paper = app.shows(Part.documents) ? app.book.paper(s?.paper ?? '') : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(s == null ? 'A service' : 'Service', above: v.name, lead: Badge(Ico.tool, l.violet)),
        Two(top: 0, DayField(label: 'Day', value: day, first: 1990, last: app.book.today, set: (d) => setState(() => day = d)), Field(label: 'Kilometres', text: km, hint: '20,200', number: true, max: 10, changed: (_) => setState(() => wrong = ''))),
        Field(label: 'What it cost (you can leave it empty)', text: cost, hint: '₹0', number: true, max: 10),
        Field(label: 'What was done (you can leave it empty)', text: what, hint: 'Oil, oil filter', max: 120),
        if (paper != null)
          Panel(top: 14, child: Line(lead: Badge(Ico.doc, l.primary), title: 'See the bill', detail: 'Kept on this device', onTap: () => openPaper(context, paper.id)))
        else if (app.device.keepsPapers)
          Panel(top: 14, child: Line(lead: Badge(app.device.hasCamera ? Ico.cam : Ico.doc, l.violet), title: reading ? 'One moment' : bill != null ? 'Photo added' : app.device.hasCamera ? 'Photograph the bill' : 'Choose the bill', detail: 'Sorted reads the date, km and amount', wrap: true, onTap: reading ? null : _bill)),
        if (said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Txt(said, size: 14, color: l.warn)),
        _problem(context, wrong),
        const SizedBox(height: 16),
        Btn('Save', saving ? null : _save, primary: true, wide: true),
        if (s != null) Link(removing ? 'Yes, remove it' : 'Remove this service', _remove, middle: true),
      ],
    );
  }
}

/// The kilometres between two services, where none of the usual ones fits.
void openEveryKm(BuildContext context, Vehicle v) => openSheet(context, (c) {
  final app = c.act, nav = Navigator.of(c);
  return [
    SheetTop('Kilometres between services', above: v.name),
    SaveField('Kilometres', v.everyKm.toDouble(), (n) async {
      if (n < 500 || n > 100000) return;
      await app.device.pref('$carPref${v.id}', {...v.x, 'everyKm': n.round(), 'reminds': false});
      await app.keepService();
      nav.pop();
    }, hint: '10,000'),
  ];
});

// ---- What the costs are made of ----

void openCosts(BuildContext context, Vehicle v0) => openSheet(context, (c) {
  final app = c.app, l = c.look, v = app.book.vehicles.where((v) => v.id == v0.id).firstOrNull ?? v0, nav = Navigator.of(c), per = v.perKm(), lost = v.perKm(lost: true), tag = v.tagCost, parking = v.roadCost - tag, loan = v.loan;
  void list(String category) {
    nav.pop();
    app.openList(Filter(show: 'all', category: category));
  }

  final work = v.repairs.length + v.paidApart.length, lastWork = [for (final e in v.repairs) e.day, for (final s in v.paidApart) s.day]..sort();
  return [
    SheetTop('What it costs', above: '${v.name}, ${v.wholeYear ? 'the last 12 months' : 'since ${dayMonth(v.from)}'}'),
    const SizedBox(height: 10),
    Panel(
      top: 4,
      child: Column(
        children: [
          if (v.fuelCost > 0) Line(lead: Badge(Ico.fuel, l.primary), title: v.electric ? 'Charging' : 'Fuel', detail: many(v.fuelled.length, 'payment'), value: r0(v.fuelCost), onTap: () => list('Fuel')),
          for (final (r, from) in v.covers) Line(lead: Badge(r.kind.id == 'puc' ? Ico.leaf : Ico.shield, l.hue('teal')), title: r.kind.id == 'puc' ? 'PUC certificate' : 'Insurance', detail: 'Since ${dayMonth(from)}', value: r0(r.cost)),
          if (v.serviceCost > 0) Line(lead: Badge(Ico.tool, l.violet), title: 'Service and repairs', detail: work == 1 ? dayMonth(lastWork.last) : '$work times', value: r0(v.serviceCost)),
          if (v.roadCost > 0) Line(lead: Badge(Ico.tag, l.warn), title: 'FASTag and parking', detail: parking <= 0 ? 'FASTag only' : tag <= 0 ? 'Parking only' : 'FASTag ${r0(tag)}, parking ${r0(parking)}', value: r0(v.roadCost)),
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: Row(children: [const Expanded(child: Txt('Together')), Txt(r0(v.cost), weight: 600)])),
        ],
      ),
    ),
    if (v.loss case final loss?)
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchFact('Count what it loses in value', 'About ${r0((loss / 10000).round() * 10000)} a year, an estimate', v.countsLoss, (on) => app.device.pref('$carPref${v.id}', {...v.x, 'loss': on})),
            if (per != null && lost != null) Txt.quiet('With it, a kilometre costs ${perKmText(lost)} instead of ${perKmText(per)}.'),
          ],
        ),
      ),
    if (loan != null && !v.loanPaid)
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [const Txt('Your loan is not in it'), const SizedBox(height: 4), Txt.quiet('${r0(loan.emi * 100)} a month pays for the ${v.isCar ? 'car' : 'vehicle'} itself. You find it under Plan.')],
        ),
      ),
    if (v.isCar && tag > 0 && app.book.today.compareTo(passUntil) <= 0)
      Panel(
        pad: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Txt('The highway pass'),
            const SizedBox(height: 4),
            Txt.quiet('${r0(passPrice * 100)} for $passTrips toll trips in a year, on national highways only. ${tag < passPrice * 100 ? 'You put ${r0(tag)} on your FASTag, which is less than that.' : 'You put ${r0(tag)} on your FASTag, so it pays only if most of that went there.'}'),
          ],
        ),
      ),
    if (!v.main && v.fuelCost == 0) const Padding(padding: EdgeInsets.only(top: 12), child: Txt.quiet('Payments count for your first vehicle, unless you choose another one in the fill.')),
  ];
});

// ---- If something happens ----

class _Help extends StatefulWidget {
  const _Help(this.id);
  final String id;
  @override
  State<_Help> createState() => _HelpState();
}

class _HelpState extends State<_Help> {
  final phone = TextEditingController();
  bool typing = false;
  String wrong = '', photos = '';
  int taken = 0;
  @override
  void dispose() {
    phone.dispose();
    super.dispose();
  }

  Future<void> _number(Vehicle v) async {
    final n = phone.text.replaceAll(RegExp(r'[^\d+]'), ''), app = context.act;
    if (!RegExp(r'^\+?\d{3,15}$').hasMatch(n)) return setState(() => wrong = 'Enter the number of the claims line, on your policy.');
    await app.device.pref('$carPref${v.id}', {...v.x, 'insurer': n});
    if (mounted) {
      setState(() {
        typing = false;
        wrong = '';
      });
    }
  }

  /// Each photo is kept at once, so that nothing is lost when the phone is put away.
  Future<void> _take() async {
    final app = context.act, now = DateTime.now(), p = await _photo(context);
    if (p == null) return;
    if (photos.isEmpty) photos = newId();
    final had = app.book.paper(photos)?.x ?? {'kind': 'other', 'name': 'Accident, ${dayMonthYear(app.book.today)}, ${two(now.hour)}:${two(now.minute)}', 'at': whole(app.book.s, 'now'), 'from': app.book.today};
    final ok = await app.device.keepPaper(photos, had, [p.file]);
    if (mounted) setState(() => ok ? taken++ : wrong = 'It could not be saved. Check that the phone has space left.');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, v = app.book.vehicles.where((v) => v.id == widget.id).firstOrNull;
    if (v == null) return const SheetTop('This is gone');
    final insurer = str(v.x, 'insurer'), docs = app.shows(Part.documents), policy = docs ? v.paper(v.cover, v.insurance)?.number ?? '' : '', show = !docs ? const <Paper>[] : [for (final (k, r) in [(v.cover, v.insurance), ('rc', v.rc), ('licence', v.licence)]) ?v.paper(k, r)];
    Widget call(String title, String detail, String n, [String? label]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title), Txt.quiet(detail)])),
          const SizedBox(width: 12),
          // Opens the number in the phone app. You press the call button there.
          if (app.device.captures) Btn(label ?? n, () => app.device.ask('dial', [n]), primary: true, icon: Ico.call) else Txt(n, weight: 600),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop('If something happens', above: v.name),
        const SizedBox(height: 10),
        call('Emergency', 'Police, ambulance, fire', emergency),
        call('Highway help', 'On national highways', highwayHelp),
        if (insurer.isNotEmpty && !typing)
          call('Your insurer', policy.length > 4 ? 'Policy ending ${policy.substring(policy.length - 4)}' : 'The claims line', insurer, 'Call')
        else if (!typing)
          Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt('Your insurer'), Txt.quiet('The claims line, on your policy')])), const SizedBox(width: 12), Btn('Add number', () => setState(() => typing = true))]))
        else
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: Field(label: 'Number of your insurer', text: phone, number: true, focus: true, max: 18, done: () => _number(v))), const SizedBox(width: 8), Btn('Save', () => _number(v))]),
        if (insurer.isNotEmpty && !typing)
          Align(alignment: Alignment.centerLeft, child: Link('Change the number', () => setState(() {
            phone.text = insurer;
            typing = true;
          }))),
        _problem(context, wrong),
        const Padding(padding: EdgeInsets.only(top: 14), child: Txt.quiet('After an accident', weight: 500)),
        Panel(
          top: 8,
          child: Column(
            children: [
              Line(lead: Badge(Ico.shield, l.good), title: '1. Get people safe', detail: 'Then call 112 if anyone is hurt', wrap: true),
              Line(
                lead: Badge(Ico.cam, l.violet),
                title: '2. Take photos',
                detail: taken > 0 ? '${many(taken, 'photo')} in Documents. Tap for the next one' : 'Both vehicles, number plates, the road',
                wrap: true,
                onTap: docs && app.device.hasCamera ? _take : null,
              ),
              Line(lead: Badge(Ico.call, l.primary), title: '3. Tell your insurer', detail: 'Before any repair, the same day', wrap: true),
            ],
          ),
        ),
        if (show.isNotEmpty) Panel(top: 12, child: Line(lead: Badge(Ico.doc, l.primary), title: 'Policy, RC and licence', detail: 'Ready to show', onTap: () => showPapers(context, show, 'Papers'))),
        Padding(padding: const EdgeInsets.only(top: 12), child: Txt.quiet('This page works without internet.${docs && app.device.hasCamera ? ' The photos go to Documents, with date and time.' : ''}')),
      ],
    );
  }
}
