import '../ui.dart';

import '../app.dart';
import '../core/json.dart';
import '../core/ledger.dart' show newId;
import '../core/papers.dart' show hiddenNumber;
import '../core/car_rules.dart';
import '../core/renewals.dart';
import '../icons.dart';
import '../look.dart';
import '../pages/life_look.dart';
import '../pages/today.dart' show endText;
import '../parts.dart';
import '../vehicle.dart';
import '../words.dart';
import 'add.dart';
import 'car.dart' show openServed;
import 'paper.dart';
import 'payment.dart' show DayField;
import 'sheet.dart';

// Something with an end date: what it says, renewing it, and typing one in.

void openRenewal(BuildContext context, String id) => openSheet(context, (c) => [_Renewal(id)]);
void openNewRenewal(BuildContext context, {LifeKind? kind, String car = ''}) => openSheet(context, (_) => [_Form(kind: kind, car: car)]);

/// On which days before the end you hear of it.
class ReminderPills extends StatelessWidget {
  const ReminderPills(this.on, this.set, {super.key});
  final List<int> on;
  final ValueChanged<List<int>> set;
  @override
  Widget build(BuildContext context) {
    final app = context.app, quiet = app.device.captures && !yes(app.book.s, 'notify');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(padding: EdgeInsets.only(top: 18), child: Txt.quiet('Remind me before it ends')),
        Pills(top: 8, [for (final d in remindDays) Pill(d == 1 ? '1 day' : '$d days', () => set(on.contains(d) ? [for (final x in on) if (x != d) x] : [...on, d]..sort((a, b) => b - a)), on: on.contains(d))]),
        if (quiet && on.isNotEmpty)
          Row(children: [const Expanded(child: Txt.quiet('Allow notifications so that the reminder can show.')), Link('Allow', () => app.device.ask('askPost'))])
        else if (!app.device.captures && !app.sample && on.isNotEmpty)
          const Padding(padding: EdgeInsets.only(top: 8), child: Txt.quiet('Your Android phone reminds you. Here it shows under Today.')),
      ],
    );
  }
}

class _Renewal extends StatefulWidget {
  const _Renewal(this.id);
  final String id;
  @override
  State<_Renewal> createState() => _RenewalState();
}

class _RenewalState extends State<_Renewal> {
  bool renewing = false, removing = false;
  int? months;
  String? end;
  final cost = TextEditingController();
  String wrong = '';
  @override
  void dispose() {
    cost.dispose();
    super.dispose();
  }

  /// Saves the new end. The old one comes back with Undo.
  Future<String?> _save(Renewal r) async {
    final app = context.act, m = months ?? r.months, paid = amountOf(cost.text), next = end ?? nextEnd(r.due, m, app.book.today), old = {...r.x};
    if (cost.text.trim().isNotEmpty && paid == null) {
      setState(() => wrong = 'Enter an amount in rupees, such as 12000.');
      return null;
    }
    final ok = await app.device.pref('$renewPref${r.id}', {...r.x, 'due': next, 'was': r.due, 'months': m, if (paid != null) 'cost': plain(paid)});
    if (!ok) {
      if (mounted) setState(() => wrong = 'That could not be saved. Try again.');
      return null;
    }
    app.tell('${r.name} renewed until ${dayMonthYear(next)}', () => app.device.pref('$renewPref${r.id}', old));
    return next;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, r = b.renewal(widget.id);
    if (r == null) return const SheetTop('This is gone');
    final (icon, color) = lifeLook(r.kind, l);
    final paper = app.shows(Part.documents) ? b.paper(r.paper) : null;
    final ride = b.vehicles.where((v) => v.puc?.id == r.id || str(r.x, 'car') == v.id).firstOrNull, rule = r.kind.id == 'puc' && ride != null ? pucFor(ride.since, r.due.compareTo(b.today) > 0 ? r.due : b.today) : null;
    if (renewing) {
      if (rule != null && rule.months > 0) months ??= rule.months;
      final m = months ?? r.months, next = end ?? nextEnd(r.due, m, b.today);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTop('Renewed', above: r.name, lead: Badge(icon, color)),
          const Padding(padding: EdgeInsets.only(top: 18), child: Txt.quiet('How long is it good for now?')),
          Pills(top: 8, [
            for (final n in {if (!const [6, 12, 24, 36].contains(m)) m, 6, 12, 24, 36})
              Pill(n % 12 == 0 ? many(n ~/ 12, 'year') : many(n, 'month'), () => setState(() {
                months = n;
                end = null;
              }), on: end == null && n == m),
          ]),
          if (rule != null && rule.why.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt.quiet('${rule.months == 0 ? '' : '${rule.months % 12 == 0 ? many(rule.months ~/ 12, 'year') : many(rule.months, 'month')} '}${rule.why}')),
          DayField(label: 'Next end date', value: next, first: 2000, set: (d) => setState(() => end = d)),
          Field(label: 'What it cost (you can leave it empty)', text: cost, hint: r.cost > 0 ? '${r0(r.cost)} last time' : '₹0', number: true, max: 12),
          if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
          Two(
            app.shows(Part.documents)
                ? Btn(app.device.hasCamera ? 'Take its photo' : 'Add its file', () async {
                    final nav = Navigator.of(context), host = nav.context;
                    if (await _save(r) == null) return;
                    nav.pop();
                    if (host.mounted) addPaper(host, camera: app.device.hasCamera, renewal: r.id);
                  }, wide: true)
                : Btn('Back', () => setState(() => renewing = false), wide: true),
            Btn('Save', () async {
              final nav = Navigator.of(context);
              if (await _save(r) != null) nav.pop();
            }, primary: true, wide: true),
          ),
        ],
      );
    }
    final bought = str(r.x, 'from'), number = paper?.number ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(r.name, above: r.kind.group, lead: Badge(icon, color)),
        const SizedBox(height: 16),
        Txt(r.days < 0 ? 'Ended' : r.days < 2 ? timeLeft(r.days) : '${timeLeft(r.days)} left', size: 34, weight: 600, height: 1.2, spacing: -.03, color: r.days < 0 ? l.warn : null),
        Txt.quiet(endText(r), size: 15),
        if (r.cost > 0 || bought.isNotEmpty || number.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Facts([
              if (r.cost > 0) Fact('Last paid', r0(r.cost)),
              if (bought.isNotEmpty) Fact(r.kind.id == 'warranty' ? 'Bought' : 'Since', dayMonthYear(bought)),
              if (number.isNotEmpty) Fact('Number', hiddenNumber(number)),
            ]),
          ),
        ReminderPills(r.remind, (x) => app.device.pref('$renewPref${r.id}', {...r.x, 'remind': x})),
        const SizedBox(height: 10),
        if (paper != null)
          Panel(top: 6, child: Line(lead: Badge(Ico.doc, l.primary), title: 'See the document', detail: 'Kept on this device', onTap: () => openPaper(context, paper.id)))
        else if (app.shows(Part.documents))
          Panel(top: 6, child: Line(lead: Badge(app.device.hasCamera ? Ico.cam : Ico.doc, l.primary), title: 'Add its document', detail: 'A photo or a PDF', onTap: () => openAdd(context, renewal: r.id))),
        const SizedBox(height: 16),
        r.kind.id == 'service' && ride != null ? Btn('The service is done', () => openServed(context, ride), primary: true, wide: true) : Btn('I have renewed it', () => setState(() => renewing = true), primary: true, wide: true),
        Two(
          top: 10,
          Btn(removing ? 'Yes, remove it' : 'Remove', () async {
            if (!removing) return setState(() => removing = true);
            final nav = Navigator.of(context), old = {...r.x};
            await app.device.pref('$renewPref${r.id}', null);
            app.tell('${r.name} removed', () => app.device.pref('$renewPref${r.id}', old));
            nav.pop();
          }, wide: true),
          Btn('Change', () => openSheet(context, (_) => [_Form(old: r)]), wide: true),
        ),
      ],
    );
  }
}

/// Typing one in, or changing [old].
class _Form extends StatefulWidget {
  const _Form({this.kind, this.old, this.car = ''});
  /// The vehicle it is for, if it was opened from one.
  final String car;
  final LifeKind? kind;
  final Renewal? old;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late LifeKind? kind = widget.old?.kind ?? widget.kind;
  late String due = widget.old?.due ?? '';
  late List<int> remind = widget.old?.remind ?? usualReminders;
  late final name = TextEditingController(text: widget.old?.name), cost = TextEditingController(text: (widget.old?.cost ?? 0) > 0 ? numberText(widget.old!.cost / 100) : '');
  String wrong = '';
  @override
  void dispose() {
    name.dispose();
    cost.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final app = context.act, k = kind, paid = amountOf(cost.text), nav = Navigator.of(context), typed = name.text.trim();
    final problem = k == null ? 'Choose what it is.' : due.isEmpty ? 'Choose the day it ends.' : k.id == 'other' && typed.isEmpty ? 'Give it a name.' : cost.text.trim().isNotEmpty && paid == null ? 'Enter an amount in rupees, such as 12000.' : '';
    if (problem.isNotEmpty) return setState(() => wrong = problem);
    final id = widget.old?.id ?? newId(), x = {...?widget.old?.x, 'kind': k!.id, 'name': typed.isEmpty ? k.name : typed, 'due': due, 'remind': remind, if (widget.car.isNotEmpty) 'car': widget.car}..remove('cost');
    if (paid != null && paid > 0) x['cost'] = plain(paid);
    if (!await app.device.pref('$renewPref$id', x)) {
      if (mounted) setState(() => wrong = 'That could not be saved. Try again, with a shorter name.');
      return;
    }
    if (widget.old == null) app.tell('${x['name']} added', () => app.device.pref('$renewPref$id', null));
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look, k = kind;
    if (k == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTop('What ends?', above: 'Add a renewal'),
          for (final g in lifeGroups.where((g) => lifeKinds.any((k) => k.group == g && k.ends))) ...[
            Padding(padding: const EdgeInsets.only(top: 16), child: Txt.quiet(g)),
            Pills(top: 8, [for (final x in lifeKinds) if (x.group == g && x.ends) Pill(x.name, () => setState(() => kind = x), icon: lifeLook(x, l).$1)]),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(widget.old?.name ?? k.name, above: widget.old == null ? 'Add a renewal' : 'Change', lead: Badge(lifeLook(k, l).$1, lifeLook(k, l).$2)),
        DayField(label: 'Ends on', value: due, first: 2000, set: (d) => setState(() => due = d)),
        Field(label: 'Name', text: name, hint: k.id == 'warranty' ? 'Washing machine warranty' : k.id == 'other' ? 'Library card' : k.name, max: 60),
        Field(label: 'What it costs (you can leave it empty)', text: cost, hint: '₹0', number: true, max: 12),
        ReminderPills(remind, (x) => setState(() => remind = x)),
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
        Two(
          Btn('Back', () => widget.old != null || widget.kind != null ? Navigator.pop(context) : setState(() {
            kind = null;
            wrong = '';
          }), wide: true),
          Btn('Save', _save, primary: true, wide: true),
        ),
      ],
    );
  }
}
