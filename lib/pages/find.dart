import 'dart:convert';

import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../core/ledger.dart' show keyOf;
import '../core/renewals.dart' show Part;
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../say.dart';
import '../search.dart';
import '../sheets/banks.dart';
import '../sheets/categories.dart';
import '../sheets/drive.dart';
import '../sheets/others.dart';
import '../sheets/paper.dart';
import '../sheets/pay.dart';
import '../sheets/payment.dart';
import '../sheets/car.dart';
import '../vehicle.dart';
import '../sheets/renewal.dart';
import '../sheets/statements.dart';
import '../ui.dart';
import '../words.dart';
import 'home.dart' show openHomeEditor;
import 'life_look.dart';
import 'today.dart' show RenewalLine;

typedef _Page = (String name, String words, Ico icon, VoidCallback open);

/// Everything the search can take you to.
List<_Page> _pages(BuildContext c) {
  final app = c.act;
  void setup(String fold) {
    Fold.open.add(fold);
    app.go(Tab.setup);
  }

  return [
    ('Today', 'needs you overview', Ico.sun, () => app.go(Tab.today)),
    if (app.shows(Part.renewals)) ...[
      ('Renewals', 'insurance warranty expiry ends expires passport licence puc reminder', Ico.cal, () => app.go(Tab.renewals)),
      ('Add a renewal', 'insurance warranty expiry reminder date', Ico.plus, () => openNewRenewal(c)),
    ],
    if (app.shows(Part.documents)) ('Documents', 'aadhaar pan passport licence policy bill photo scan id copy backup', Ico.doc, () => app.go(Tab.documents)),
    if (app.shows(Part.vehicle)) ...[
      ('Your car or bike', 'vehicle mileage average petrol diesel km service insurance puc rc cost scooter', Ico.car, () => app.goCar()),
      if (app.book.vehicles.isEmpty) ('Add a vehicle', 'car bike scooter', Ico.plus, () => openVehicle(c)) else ...[
        ('Add a fill', 'fuel petrol diesel cng charge tank meter km', Ico.fuel, () => openFill(c, app.car!)),
        ('Kilometres a litre', 'mileage average fuel petrol tank', Ico.fuel, () => app.goCar(CarPage.mileage)),
        ('If something happens', 'accident emergency 112 help highway insurer breakdown', Ico.shield, () => openHelp(c, app.car!)),
      ],
    ],
    if (app.shows(Part.money)) ..._moneyPages(c, setup),
    ('Setup', app.device.captures ? 'permission apps to read sms battery switch parts' : 'settings switch parts', Ico.gear, () => app.go(Tab.setup)),
    (app.dark ? 'Light look' : 'Dark look', 'theme colours mode', Ico.sun, () => app.setSkin(app.dark ? Skin.light : Skin.dark)),
    if (app.skin != Skin.phone) (app.device.captures ? 'Colours follow the phone' : 'Colours follow this device', 'theme dark light look mode auto automatic system', Ico.sun, () => app.setSkin(Skin.phone)),
  ];
}

List<_Page> _moneyPages(BuildContext c, void Function(String) setup) {
  final app = c.act, b = app.book, phone = app.device.captures;
  return [
    ('Safe to spend today', 'left daily allowance', Ico.wallet, () => openSafe(c)),
    ('Money', 'bank accounts credit cards balance dashboard summary limit due', Ico.wallet, () => app.go(Tab.money)),
    ('Budget', 'limits categories left', Ico.target, () => app.goPlan(Plan.budget)),
    (b.ahead.pay == null ? 'The next 30 days' : 'Up to payday', 'balance ahead forecast short low enough salary', Ico.up, () => app.goPlan(Plan.ahead)),
    ('Goals', 'save saving trip emergency fund target early', Ico.star, () => app.goPlan(Plan.goals)),
    ('Where should the next ₹10,000 go?', 'extra money invest loan fund bonus', Ico.swap, () => app.goPlan(Plan.next)),
    ('Payday', 'salary emergency fund plan savings', Ico.wallet, () => app.goPlan(Plan.payday)),
    ('Bills coming up', 'due card bill', Ico.bell, () => openBills(c)),
    ('Loans', 'car loan home emi interest prepay extra', Ico.car, () => app.goPlan(Plan.loan)),
    ('Investments and net worth', 'funds stocks holdings balance bank credit score cibil car shares mutual', Ico.up, () => app.goPlan(Plan.wealth)),
    ('Subscriptions', 'recurring netflix cancel monthly', Ico.wifi, () => app.goPlan(Plan.subs)),
    ('Last week', 'weekly summary cut', Ico.list, () => app.goPlan(Plan.week)),
    (b.ours?.name ?? 'A home for two', 'partner couple household flat share rent groceries family home together', Ico.key, () => app.goPlan(Plan.ours)),
    ('Shared money', 'split owed owes friends rent', Ico.split, () => app.goPlan(Plan.shared)),
    if (app.book.foYears.isNotEmpty) ('F&O results', 'futures options trading loss limit charges broker', Ico.swap, () => app.goPlan(Plan.fo)),
    ('Tax', '80c regime itr capital gains deductions', Ico.shield, () => app.goPlan(Plan.tax)),
    ('Payments to sort', 'review category tag uncategorised', Ico.tag, () => app.go(Tab.review)),
    ('Add an expense', 'cash missing', Ico.plus, () => openPayment(c, null)),
    if (c.act.device.captures) ('Pay with UPI', 'gpay google pay phonepe paytm bhim scan qr send money', Ico.phone, () => openPay(c)),
    ('Splits', 'owe owed split friends share settle', Ico.split, () => app.goPlan(Plan.shared)),
    ('Add a bill', 'due reminder', Ico.plus, () => openBill(c, null)),
    ('One-off payments', 'wedding house', Ico.star, () => app.openList(Filter(show: Group.oneOff.name))),
    ('Family', 'sent received', Ico.heart, () => app.openList(Filter(show: Group.family.name))),
    ('Transfers', 'own card bill payments', Ico.swap, () => app.openList(Filter(show: Group.transfer.name))),
    ('Between your own accounts', 'self transfer own name upi id ignore', Ico.swap, () => setup('Between your own accounts')),
    ('Google Drive', 'sync backup cloud other devices computer laptop connect', Ico.swap, () => openDrive(c)),
    ('Your data file', 'google drive sync save data load monthly update earlier versions copy finance.json', Ico.wallet, () => setup('Your data')),
    if (phone) ('Notifications and reminders', 'alerts daily time', Ico.bell, () => setup('Notifications')),
    ('Add a bank or card statement', 'import upload pdf excel csv statements', Ico.plus, () => openStatements(c)),
    ('Your banks and cards', 'accounts add bank', Ico.wallet, () => setup('Your banks and cards')),
    if (phone) ('My bank’s SMS is missing', 'sender unknown bank message not read', Ico.msg, () => openSenders(c)),
    ('Your categories', 'new own custom edit rename icon colour hide remove', Ico.tag, () => openOwnCategories(c)),
    ('Edit Home', 'customise customize sections', Ico.home, () {
      app.go(Tab.home);
      openHomeEditor(c);
    }),
  ];
}

class FindPage extends StatefulWidget {
  const FindPage({super.key, required this.set});

  /// Puts words into the search box.
  final ValueChanged<String> set;
  @override
  State<FindPage> createState() => _FindPageState();
}

class _FindPageState extends State<FindPage> {
  List<String> recent = const [];
  @override
  void initState() {
    super.initState();
    context.act.device.note('recent').then((s) {
      if (mounted && s != null && s.isNotEmpty) setState(() => recent = (jsonDecode(s) as List).cast<String>());
    });
  }

  void _keep() {
    final app = context.act, t = app.words.trim();
    if (t.length > 1) app.device.setNote('recent', jsonEncode([t, ...recent.where((x) => x.toLowerCase() != t.toLowerCase())].take(5).toList()));
  }

  VoidCallback _run(VoidCallback go) => () {
    _keep();
    go();
  };

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, t = app.words.trim(), pages = _pages(context);
    Widget page(_Page p) => Line(lead: Badge(p.$3, l.primary), title: p.$1, onTap: _run(p.$4));
    Widget body(List<Widget> c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: c);
    if (t.isEmpty) {
      Widget words(List<String> l) => Pills(top: 0, [for (final w in l) Pill(w, () => widget.set(w))]);
      return body([
        if (recent.isNotEmpty) ...[const Label('Recent'), words(recent)],
        const Label('Try'),
        words([if (app.shows(Part.renewals)) 'insurance', if (app.shows(Part.money)) ...const ['over 5000', 'last month']]),
        if (app.shows(Part.money) && questions(b).isNotEmpty) ...[const Label('You can also ask'), words(questions(b))],
        const Label('Go to'),
        Panel(top: 0, child: Column(children: [for (final p in pages.take(12)) page(p)])),
      ]);
    }
    final x = Search(t, b.today), money = app.shows(Part.money), es = money ? b.all.where(x.fits).toList() : const <Entry>[], out = <Widget>[];
    void section(String name, Iterable<Widget> rows) {
      if (rows.isNotEmpty) out.addAll([Label(name), Panel(top: 0, child: Column(children: rows.toList()))]);
    }

    final answer = money ? answerTo(x, b) : null;
    if (answer != null) out.add(AnswerPanel(answer, before: _keep));
    if (x.ask == Ask.enough) return body(out.isEmpty ? const [Panel(child: Nothing(Ico.search, 'Nothing found', ''))] : out);
    if (!x.special) {
      if (app.shows(Part.renewals)) section('Renewals', [for (final r in b.renewals.where((r) => x.hits('${r.searchText} ${say(r.kind.name).toLowerCase()}')).take(4)) RenewalLine(r)]);
      if (app.shows(Part.documents)) {
        section('Documents', [
          for (final p in b.papers.where((p) => x.hits('${p.searchText} ${say(p.kind.name).toLowerCase()}')).take(4)) Line(lead: Badge(lifeLook(p.kind, l).$1, lifeLook(p.kind, l).$2), title: p.name, detail: p.due.isEmpty ? p.kind.group : 'Until ${dayMonYear(p.due)}', onTap: _run(() => openPaper(context, p.id))),
        ]);
      }
      section('Pages', [for (final p in pages.where((p) => x.starts('${p.$1} ${p.$2} ${say(p.$1)}')).take(4)) page(p)]);
    }
    if (!x.special && money) {
      section('Bills', [for (final v in b.upcoming.where((v) => x.hits(str(v, 'name'))).take(3)) BillLine(v)]);
      section('Categories', [
        for (final c in {for (final e in b.all) if (e.category.isNotEmpty) e.category}.where((c) => x.hits('${categoryName(c)} ${say(categoryName(c))}')).take(3))
          Line(lead: Badge(l.sign(c)?.$1 ?? Ico.tag, l.of(c)), title: categoryName(c), detail: 'this month', value: r0(total(b.inMonth(b.thisMonth).where((e) => e.category == c && e.isOk)).abs()), onTap: _run(() => app.openList(Filter(show: 'all', category: c)))),
      ]);
      final by = <String, List<Entry>>{};
      for (final e in es) {
        if (e.payee.isNotEmpty && x.hits(e.payee)) (by[keyOf(e.payee)] ??= []).add(e);
      }
      section('Payees', [
        for (final p in sorted(by.values, (a, b) => b.length.compareTo(a.length)).take(4))
          Line(lead: Badge(l.sign(p.first.category)?.$1 ?? Ico.tag, l.of(p.first.category)), title: p.first.payee, detail: many(p.length, 'payment'), value: r0(total(p).abs()), onTap: _run(() => app.openList(Filter(show: 'all', words: p.first.payee)))),
      ]);
      section('Investments', [
        for (final h in b.holdings.where((h) => x.hits(str(h, 'name'))).take(4))
          Line(lead: Badge(Ico.up, l.hue('teal')), title: str(h, 'name'), detail: str(h, 'type'), value: r0(real(h, 'value') * 100), onTap: _run(() {
            Fold.open.add(Book.holdingGroup(h));
            app.goPlan(Plan.wealth);
          })),
      ]);
    }
    if (es.isNotEmpty) {
      out.addAll([
        Label('${number(es.length)} ${es.length == 1 ? 'payment' : 'payments'}', right: '${r0(total(es.where((e) => e.counts)))} spent'),
        Panel(
          top: 0,
          child: Column(
            children: [
              for (final e in es.take(8)) PaymentLine(e, detail: '${dayName(b, e.day)}${e.category.isEmpty ? '' : ' · ${shortName(e.category)}'}', before: _keep),
              if (es.length > 8) Center(child: Link('See all', _run(() => app.openList(Filter(show: 'all', words: t))))),
            ],
          ),
        ),
      ]);
    }
    return body(out.isEmpty ? const [Panel(child: Nothing(Ico.search, 'Nothing found', 'Try part of a name, an amount, or a month.'))] : out);
  }
}

/// A question answered with a figure.
class AnswerPanel extends StatelessWidget {
  const AnswerPanel(this.a, {super.key, this.before});
  final Answer a;
  final VoidCallback? before;
  @override
  Widget build(BuildContext context) {
    final l = context.look, b = context.app.book;
    final most = [...a.bars, ...a.months].fold(1, (m, x) => x.$2 > m ? x.$2 : m);
    return Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Txt.quiet(a.above, size: 15),
          if (a.top.isNotEmpty)
            for (final e in a.top) Press(onTap: () {
              before?.call();
              openPayment(context, e);
            }, scale: 1, child: Fact(e.payee.isEmpty ? 'Payment' : e.payee, r0(e.mine), detail: dayName(b, e.day)))
          else if (a.months.isNotEmpty) ...[
            for (final (m, v) in a.months) BarLine(monthName(m), r0(v), [(v / most, m == a.months.last.$1 ? l.primary : l.primary.withValues(alpha: .6))], valueColor: l.text),
            Txt.quiet(a.detail),
          ] else ...[
            const SizedBox(height: 2),
            Txt(a.title, size: a.bars.isEmpty && a.count == 0 ? 22 : 34, weight: 600, height: 1.25, spacing: -.02),
            if (a.detail.isNotEmpty) Txt.quiet(a.detail, size: 15),
            if (a.count > 0) Wells([if (a.average != null) ('A full month', r0(a.average!), null), ('Payments', number(a.count), null)]),
            if (a.bars.isNotEmpty) Bars([for (final (m, v) in a.bars) (top: k(v), bottom: mon1(m), label: '${monthYear(m)}, ${r0(v)}', share: v / most, on: m != b.thisMonth, onTap: null)]),
          ],
        ],
      ),
    );
  }
}
