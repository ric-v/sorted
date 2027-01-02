import 'dart:convert';
import 'dart:isolate';
import 'dart:ui' as img show ImageByteFormat;

import 'package:image/image.dart' as pic;

import '../app.dart';
import '../core/ais.dart';
import '../core/json.dart';
import '../core/ledger.dart' show newId;
import '../core/tables.dart' show StatementProblem, isPdf;
import '../core/tax_rules.dart';
import '../device/cover.dart' show pictureOf;
import '../device/device.dart' show Device, Picked;
import '../device/pdf.dart';
import '../icons.dart';
import '../look.dart';
import '../pack.dart';
import '../pages/tax.dart';
import '../parts.dart';
import '../tax.dart';
import '../ui.dart';
import '../words.dart';
import 'payment.dart' show DayField;
import 'sheet.dart';
import 'statements.dart' show openStatements;

const taxSite = 'https://www.incometax.gov.in/iec/foportal/';
const _kinds = {
  'equity_long_term': 'Shares and equity funds, over a year',
  'equity_short_term': 'Shares and equity funds, up to a year',
  'other_long_term': 'Other funds, long term',
  'other_short_term': 'Other funds and US stocks, short term',
  'fno': 'F&O after charges',
  'intraday': 'Intraday shares',
  'dividends': 'Dividends',
  'interest': 'Bank interest',
  'crypto': 'Crypto sold at a profit',
  'crypto_loss': 'Crypto sold at a loss, which reduces no tax',
};

Future<void> _web(BuildContext context) async {
  final act = context.act;
  if (await act.device.ask('openWeb', [taxSite]) != true) act.tell('The address is www.incometax.gov.in');
}

/// A few words below what they belong to.
class _Small extends StatelessWidget {
  const _Small(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Txt.quiet(text));
}

/// What the estimate is worked out from, and what it leaves out.
void openTaxFigures(BuildContext context) => openSheet(context, (c) {
  final t = TaxYear.of(c.app.book), d = c.act.device, l = c.look, x = t.tax, missing = t.missing;
  final paper = real(t.paper, 'gross') > 0;
  return [
    const SheetTop('How it is worked out', above: 'Tax'),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (paper || t.says['salary'] == 'ais') Fact('Yearly salary before tax', money(t.salary), detail: t.says['salary'] == 'ais' ? 'From the tax department’s list' : 'From your salary certificate') else SaveField('Yearly salary before tax', t.base.salary, (v) => d.pref('taxSalary:${t.name}', plain(v))),
          if (!paper && t.says['tds'] != 'ais')
            SaveField('Tax taken from it so far', t.taken.guess ? null : t.taken.amount.round(), (v) => d.pref('taxTaken:${t.name}', {'amount': plain(v), 'months': t.paidMonths}), hint: money(t.taken.amount), clear: () => d.pref('taxTaken:${t.name}', null)),
          if (t.taken.guess) const Note('It goes by your yearly salary, month by month. Your last payslip has the exact sum.', line: 'How it is guessed'),
        ],
      ),
    ),
    Panel(
      pad: true,
      title: 'Investments and trading',
      child: Facts([
        for (final k in _kinds.entries) if (x.sumOf(k.key) != 0) Fact(k.value, '${x.sumOf(k.key) > 0 ? '+' : ''}${money(x.sumOf(k.key))}', color: x.sumOf(k.key) < 0 ? l.bad : null),
        Fact('Tax these add, new regime', money(x.onInvestments)),
      ]),
    ),
    if (missing.isNotEmpty) Panel(pad: true, title: 'Not in this estimate', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final m in missing) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Txt(m))])),
    const _Small('It is for people under 60, and leaves out the surcharge above ₹50 lakh. Your certificate and a tax adviser have the final word.'),
    if (str(t.base.rules, 'checked_on').isNotEmpty) _Small('Tax rules checked on ${dayMonthYear(str(t.base.rules, 'checked_on'))}.'),
  ];
});

void openFreeGains(BuildContext context) => openSheet(context, (c) {
  final t = TaxYear.of(c.app.book);
  return [
    const SheetTop('Gains you can still book', above: 'Tax'),
    Panel(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Txt.quiet('Without tax, until 31 March'), Big(t.tax.freeGains * 100)])),
    const Panel(pad: true, child: Txt('Each year ₹1,25,000 of gains on shares and equity funds held over a year is free of tax. What you do not use is gone in April.')),
    const _Small('Selling and buying again has costs, and the holding time starts again. This is no advice to sell.'),
  ];
});

void openOldLoss(BuildContext context, String year, double loss) => openSheet(context, (c) => [
  const SheetTop('Loss from last year', above: 'Tax'),
  Panel(pad: true, child: Txt('$year closed at ${money(loss)} in F&O.')),
  const Panel(pad: true, child: Txt('A loss like this can reduce tax on later F&O profit for up to 8 years, but only if that year’s return was filed on time and reported it. Check that yours did.')),
  const _Small('It is not in the estimate.'),
]);

// ---- Old or new regime ----

void openRegimes(BuildContext context) => openSheet(context, (c) {
  final t = TaxYear.of(c.app.book), l = c.look, x = t.tax, most = [x.newRegime, x.oldRegime, 1.0].reduce((a, b) => a > b ? a : b), need = x.deductionsToSwitch, typed = t.lowers.any((w) => w.id == 'typed');
  Widget side(String name, double v, bool best) => BarLine(name, '', [(v / most, best ? l.good : l.hue('grey'))], rich: Txt(money(v), weight: 600));
  const signs = {'c80': Ico.wallet, 'rent': Ico.key, 'health': Ico.shield, 'nps': Ico.leaf, 'typed': Ico.pen, 'other': Ico.pen};
  return [
    const SheetTop('Old or new regime', above: 'Tax'),
    Panel(pad: true, child: Column(children: [side('New', x.newRegime, t.isNew), side('Old', x.oldRegime, !t.isNew)])),
    const Label('What would count in the old one'),
    Panel(
      top: 0,
      child: Column(
        children: [
          if (t.lowers.isEmpty) const Padding(padding: EdgeInsets.fromLTRB(16, 16, 16, 12), child: Txt.quiet('Nothing found in your payments yet.')),
          for (final w in t.lowers) Line(lead: Badge(signs[w.id], l.hue(w.id == 'rent' ? 'teal' : w.id == 'health' ? 'sand' : 'blue')), title: w.name, detail: w.detail, detailColor: w.id == 'rent' && t.rentAsks ? l.warn : null, value: w.id == 'rent' && t.rentAsks ? '' : money(w.amount), wrap: true, onTap: () => openParts(c)),
          if (t.lowers.length > 1) Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 14), child: Row(children: [const Expanded(child: Txt('Together')), Txt(money(t.deductions), weight: 600)])),
        ],
      ),
    ),
    Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: t.isNew
            ? [
                Txt(need >= t.salary ? 'The old one does not win with any deductions' : 'The old one wins from about ${money(need)}'),
                const SizedBox(height: 6),
                Txt.quiet('${need >= t.salary ? '' : 'You are ${money((need - t.deductions).clamp(0, double.infinity))} away. '}Tell your employer “new” and you need to hand in no rent or investment proofs.'),
              ]
            : [
                Txt('The old one saves you ${money(t.saves)}'),
                const SizedBox(height: 6),
                const Txt.quiet('Tell your employer “old”, and hand in the proofs in time. Without them more tax is taken, and it comes back only with the return.'),
              ],
      ),
    ),
    Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 4, top: 6), child: Link(typed ? 'Enter the parts instead' : 'Add something that is missing', () => openParts(c)))),
    if (t.trades) const _Small('With F&O income you can leave the new regime and return to it only once. Ask an adviser before you choose the old one.'),
  ];
});

/// What payments do not show: PF from the payslip, the rent allowance, and other deductions.
void openParts(BuildContext context) => openSheet(context, (_) => const [_Parts()]);

class _Parts extends StatefulWidget {
  const _Parts();
  @override
  State<_Parts> createState() => _PartsState();
}

class _PartsState extends State<_Parts> {
  static const ids = ['pf', 'c80', 'basic', 'hra', 'health', 'parents', 'nps', 'other'];
  late final TaxYear t = TaxYear.of(context.act.book);
  late final text = {for (final k in ids) k: TextEditingController(text: t.parts.containsKey(k) ? numberText(real(t.parts, k)) : '')};
  late bool? city = t.parts['city'] is bool ? t.parts['city'] as bool : null;
  String wrong = '';
  @override
  void dispose() {
    for (final x in text.values) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final out = <String, dynamic>{};
    for (final e in text.entries) {
      if (e.value.text.trim().isEmpty) continue;
      final v = amountOf(e.value.text);
      if (v == null) return setState(() => wrong = 'Enter amounts in rupees, such as 12000.');
      out[e.key] = plain(v);
    }
    if (city != null) out['city'] = city;
    final act = context.act, nav = Navigator.of(context);
    // The one sum of an older version gives way to the parts.
    if (out.isNotEmpty) await act.device.pref('taxDeductions:${t.name}', null);
    if (await act.device.pref('taxParts:${t.name}', out.isEmpty ? null : out)) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final had = (t.found['c80'] ?? const []).fold(0, (s, e) => s + e.paise), rent = t.rentMonths.isEmpty ? '' : 'Your rent payments are found: ${money(t.rent)} for the year. ';
    Field field(String k, String label, [String hint = '₹0']) => Field(label: label, text: text[k]!, number: true, hint: hint);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('What lowers your tax', above: 'In the old regime'),
        Panel(
          pad: true,
          title: 'From your payslip, each month',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field('pf', 'Your own PF'),
              Two(top: 0, field('basic', 'Basic pay'), field('hra', 'HRA')),
              const SizedBox(height: 12),
              const Txt.quiet('Where you live'),
              Pills([Pill('One of 8 big cities', () => setState(() => city = true), on: city == true), Pill('Elsewhere', () => setState(() => city = false), on: city == false)]),
              Note('${rentCities.sublist(0, rentCities.length - 1).join(', ')} and ${rentCities.last}. Half of your basic pay counts there for rent, and 40% elsewhere.', line: 'Which cities'),
              if (rent.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Txt.quiet('${rent}The part that is free of tax follows from that.')),
            ],
          ),
        ),
        Panel(
          pad: true,
          title: 'For the whole year',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field('c80', 'Life insurance, school fees, home loan principal'),
              if (had > 0) Note('${r0(had)} into PPF, tax-saving funds or life insurance is found in your payments. Do not add it again.', line: 'What is found already'),
              field('health', 'Health insurance for you and your family', t.found['health'] == null ? '₹0' : numberText((t.found['health']!.fold(0, (s, e) => s + e.paise) / 100).round())),
              field('parents', 'Health insurance for your parents'),
              field('nps', 'Your own NPS'),
              field('other', 'Home loan interest, donations and others'),
            ],
          ),
        ),
        Note('Savings count up to ${r0(mostSavings * 100)} together, your own NPS up to ${r0(mostNps * 100)} more, health insurance up to ${r0(mostHealth * 100)} for you and ${r0(mostParents * 100)} for parents over 60. Your employer’s NPS counts in both regimes and is not asked here.', line: 'How much counts', inset: 4),
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Txt(wrong, size: 14, color: context.look.warn)),
        Padding(padding: const EdgeInsets.only(top: 16), child: Btn('Save', _save, primary: true, wide: true)),
      ],
    );
  }
}

// ---- Advance tax ----

void openAdvance(BuildContext context) => openSheet(context, (_) => const [_Advance()]);

class _Advance extends StatefulWidget {
  const _Advance();
  @override
  State<_Advance> createState() => _AdvanceState();
}

class _AdvanceState extends State<_Advance> {
  bool open = false;
  final amount = TextEditingController();
  String day = '', wrong = '';
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _save(TaxYear t) async {
    final v = amountOf(amount.text), d = context.act.device, old = t.pref('taxPaid');
    if (v == null || v <= 0) return setState(() => wrong = 'Enter an amount in rupees, such as 12000.');
    if (await d.pref('taxPaid:${t.name}', [...?old is List ? old : null, {'id': newId(), 'day': day, 'amount': plain(v)}]) && mounted) setState(() => open = false);
  }

  @override
  Widget build(BuildContext context) {
    final b = context.app.book, d = context.act.device, t = TaxYear.of(b), l = context.look, due = t.due;
    Widget date(DueDay x) {
      final good = x.state == Due.enough, now = x.state == Due.next && x.need - t.paid >= 1, later = x.state == Due.later || x.state == Due.next && !now, little = x.state == Due.little;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Badge(good || x.state == Due.next && !now ? Ico.ok : little ? Ico.alert : Ico.cal, good || x.state == Due.next && !now ? l.good : later ? l.hue('grey') : l.warn),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(dayMonth(x.day)), Txt.quiet(x.share == 1 ? 'All of it' : x.state == Due.enough || little ? '${(x.share * 100).round()}% by then' : '${(x.share * 100).round()}% by then')])),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Txt(money(now ? x.need - t.paid : good ? x.now : little ? x.need - x.paid : x.need), size: 15),
                Txt(good ? 'Enough' : little ? 'Too little' : now ? 'To pay' : x.state == Due.next ? 'Paid' : 'In all', size: 14, color: now || little ? l.warn : l.quiet),
              ],
            ),
          ],
        ),
      );
    }

    final why = t.extra < 1
        ? 'Your employer takes all of it from your salary.'
        : 'Your employer covers the tax on your salary. F&O, share gains, dividends and interest add ${money(t.extra)}, and you have paid ${money(t.paid)} of it.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('Advance tax', above: 'Tax'),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt.quiet(due != null ? 'For ${dayMonth(due.day)}' : t.isOver || !t.needsAdvance ? 'With your return' : 'For now', size: 15),
              Big((due?.amount ?? (t.isOver || !t.needsAdvance ? t.left : 0)) * 100),
              const SizedBox(height: 6),
              Txt.quiet(why),
              if (t.extra >= 1 && !t.needsAdvance) const Padding(padding: EdgeInsets.only(top: 6), child: Txt.quiet('It is below ₹10,000, so it can wait for the return.')),
            ],
          ),
        ),
        if (t.needsAdvance) ...[
          Panel(pad: true, child: Column(children: [for (final x in t.dues) date(x)])),
          if (t.dues.any((x) => x.state == Due.little)) const Note('For each date with too little the tax department adds interest, about 1% a month. It adds none where a gain came only later and you paid on the next date.', line: 'What too little costs', inset: 4),
        ],
        if (t.payments.isNotEmpty)
          Panel(
            pad: true,
            title: 'Paid to the tax department',
            child: Column(
              children: [
                for (final p in t.payments)
                  if (p.typed)
                    Fact(dayMonth(p.day), money(p.amount), detail: 'You entered it', action: Key2(Ico.x, 'Take it out', () => d.pref('taxPaid:${t.name}', [for (final x in t.pref('taxPaid') as List) if (x is Map && x['id'] != p.id) x])))
                  else
                    SwitchFact('${money(p.amount)}, ${dayMonth(p.day)}', p.counts ? 'Counts for this year' : 'For another year', p.counts, (on) => d.pref('taxOther:${t.name}', {...t.box('taxOther'), p.id: on})),
              ],
            ),
          ),
        if (t.needsAdvance) Panel(pad: true, child: Txt.quiet('A later gain changes the last payment. Sorted works it out again after each broker report${d.captures ? ' and reminds you a week before each date' : ''}.')),
        const _Small('You pay on the tax department’s website. Sorted only opens it, and sees the payment in your bank’s alert.'),
        if (open) ...[
          Two(Field(label: 'Amount', text: amount, number: true, hint: '₹0'), DayField(label: 'Day', value: day, first: t.start, last: b.today, set: (v) => setState(() => day = v))),
          if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
          Two(Btn('Cancel', () => setState(() => open = false), wide: true), Btn('Save', () => _save(t), primary: true, wide: true)),
        ] else
          Two(
            Btn('I paid it', () => setState(() {
              open = true;
              wrong = '';
              day = b.today;
              amount.text = due == null ? '' : numberText(due.amount.round());
            }), wide: true),
            Btn('Open the website', () => _web(context), primary: true, wide: true),
          ),
      ],
    );
  }
}

// ---- The papers behind the return ----

void openInterest(BuildContext context) => openSheet(context, (c) {
  final b = c.app.book, t = TaxYear.of(b);
  return [
    const SheetTop('Interest', above: 'Your return'),
    Panel(
      pad: true,
      child: t.interestHere.isEmpty
          ? const Txt.quiet('No interest was seen in your accounts this year. Savings accounts pay it every three months.')
          : Facts([for (final e in t.interestHere.entries) Fact(e.key, money(e.value), detail: str(b.through, e.key).isEmpty ? 'From alerts' : 'Statement up to ${dayMonthYear(str(b.through, e.key))}')]),
    ),
    const _Small('Interest on a deposit is taxed each year, also when the bank pays it out later. The tax department’s list has it.'),
    Padding(padding: const EdgeInsets.only(top: 16), child: Btn('Add a statement', () => openStatements(c), primary: true, wide: true)),
  ];
});

void openBroker(BuildContext context, String name) => openSheet(context, (c) {
  final t = TaxYear.of(c.app.book), d = c.act.device, silent = t.silent.contains(name);
  return [
    SheetTop(name, above: 'Your return'),
    Panel(pad: true, child: Txt(silent ? 'You hold shares or funds there, and Sorted has no results for this year.' : t.through.isEmpty ? 'The report does not say up to which day it goes.' : 'The report goes up to ${dayMonthYear(t.through)}.')),
    const _Small('Download the tax P&L or the realised P&L for the whole year from your broker, as Excel or PDF, and add it here.'),
    Two(
      silent ? Btn('I sold nothing', () {
        d.pref('taxNothing:${t.name}', {...t.box('taxNothing'), name: true});
        Navigator.pop(c);
      }, wide: true) : Btn('Close', () => Navigator.pop(c), wide: true),
      Btn('Add the report', () => openStatements(c), primary: true, wide: true),
    ),
  ];
});

/// Reads the AIS, or the salary certificate.
void openTaxPaper(BuildContext context, {required bool ais}) => openSheet(context, (_) => [_TaxPaper(ais)]);

class _TaxPaper extends StatefulWidget {
  const _TaxPaper(this.ais);
  final bool ais;
  @override
  State<_TaxPaper> createState() => _TaxPaperState();
}

class _TaxPaperState extends State<_TaxPaper> {
  final password = TextEditingController(), gross = TextEditingController(), tds = TextEditingController();
  Picked? file;
  String pass = '', wrong = '';
  bool busy = false, locked = false, typing = false, keep = true;
  AisList? found;
  @override
  void initState() {
    super.initState();
    final p = TaxYear.of(context.act.book).paper;
    if (!widget.ais && p.isNotEmpty) {
      typing = true;
      gross.text = numberText(real(p, 'gross'));
      tds.text = numberText(real(p, 'tds'));
    }
  }

  @override
  void dispose() {
    password.dispose();
    gross.dispose();
    tds.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final f = (await context.act.device.pickStatements()).firstOrNull;
    if (f == null || !mounted) return;
    file = f;
    password.clear();
    await _read('');
  }

  Future<void> _read(String p) async {
    final f = file!, t = TaxYear.of(context.act.book);
    setState(() {
      busy = true;
      wrong = '';
    });
    try {
      if (!isPdf(f.bytes)) throw StatementProblem(widget.ais ? 'This is not a PDF. Download the AIS as a PDF.' : 'This is not a PDF. You can type the two amounts instead.');
      final lines = await readPdf(f.bytes, p);
      if (widget.ais) {
        final a = readAis(lines, context.mounted ? t.b.today : '');
        if (a == null) throw const StatementProblem('This is not the AIS. Its first page says Annual Information Statement.');
        if (a.year != t.name) throw StatementProblem('This list is for ${a.year}. The page is about ${t.name}.');
        if (a.isEmpty) throw const StatementProblem('No amounts were found in it. Early in the year the list is often empty.');
        found = a;
      } else {
        final c = readCertificate(lines);
        if (c == null) throw const StatementProblem('This is not a salary certificate. It says Form 130 or Form 16 at the top.');
        if (c.year.isNotEmpty && c.year != t.name) throw StatementProblem('This certificate is for ${c.year}. The page is about ${t.name}.');
        typing = true;
        gross.text = c.gross > 0 ? numberText(c.gross) : '';
        tds.text = c.tds > 0 ? numberText(c.tds) : '';
        if (c.gross == 0 || c.tds == 0) wrong = 'Not all of it could be read. Type what is missing.';
      }
      pass = p;
      locked = false;
    } on StatementProblem catch (e) {
      locked = e.locked;
      wrong = e.text;
    } catch (_) {
      wrong = 'This file could not be read.';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _save() async {
    final act = context.act, d = act.device, t = TaxYear.of(act.book), nav = Navigator.of(context);
    if (widget.ais) {
      // An answer stays only where the figures are the same as before.
      final had = t.ais, a = found!;
      double sum(Map<String, double> m) => m.values.fold(0.0, (x, y) => x + y);
      final stay = {if (had != null) ...{'interest': sum(had.interest) == sum(a.interest), 'dividends': sum(had.dividends) == sum(a.dividends), 'salary': had.salary == a.salary, 'tds': had.tds == a.tds, 'advance': had.advance == a.advance}};
      await d.pref('aisSay:${t.name}', {for (final e in t.says.entries) if (stay[e.key] == true) e.key: e.value});
      if (!await d.pref('ais:${t.name}', a.toJson())) return;
      nav.pop();
      act.goPlan(Plan.ais);
      return;
    }
    final g = amountOf(gross.text), x = amountOf(tds.text);
    if (g == null || g <= 0 || x == null || x > g) return setState(() => wrong = 'Enter both amounts in rupees, as the certificate has them.');
    if (!await d.pref('taxPaper:${t.name}', {'gross': plain(g), 'tds': plain(x), 'day': act.book.today})) return;
    if (file != null && keep && d.keepsPapers) await d.keepPaper(newId(), {'kind': 'form130', 'name': 'Form 130, ${t.name}', 'at': whole(act.book.s, 'now'), 'due': '', 'pass': pass}, [file!]);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = TaxYear.of(context.app.book), d = context.act.device, l = context.look, a = found;
    Widget problem() => wrong.isEmpty ? const SizedBox() : Padding(padding: const EdgeInsets.only(top: 12), child: Txt(wrong, size: 14, color: l.warn));
    double sum(Map<String, double> m) => m.values.fold(0.0, (x, y) => x + y);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(widget.ais ? 'The tax department’s list' : 'Salary certificate', above: widget.ais ? 'AIS' : 'Form 130, which was Form 16'),
        if (busy)
          const Padding(padding: EdgeInsets.symmetric(vertical: 28), child: Center(child: Txt.quiet('Reading the file')))
        else if (locked) ...[
          Panel(
            pad: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Txt('The file has a password'),
                Txt.quiet(widget.ais ? 'It is your PAN in small letters, and then your date of birth, such as 05121990.' : 'It is often your PAN. Your employer’s email says it.'),
                Field(label: 'Password', text: password, hidden: true, done: () => _read(password.text)),
                const Note('It is used only to open this file, and is kept nowhere.'),
              ],
            ),
          ),
          problem(),
          Padding(padding: const EdgeInsets.only(top: 16), child: Btn('Open', () => _read(password.text), primary: true, wide: true)),
        ] else if (a != null) ...[
          Panel(
            pad: true,
            child: Facts([
              for (final (n, v) in [('Salary', a.salary), ('Tax from your salary', a.tds), ('Interest', sum(a.interest)), ('Dividends', sum(a.dividends)), ('Shares and funds sold', a.sold), ('Advance tax', a.advance)]) if (v > 0) Fact(n, money(v)),
            ]),
          ),
          const _Small('Compare this with the file before you save. Sorted keeps these amounts and the names of banks and companies, not your PAN or the file.'),
          Two(Btn('Cancel', () => Navigator.pop(context), wide: true), Btn('Save and compare', _save, primary: true, wide: true)),
        ] else if (typing) ...[
          Panel(
            pad: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Field(label: 'Salary before tax, for the year', text: gross, number: true, hint: '₹0'),
                Field(label: 'Tax taken from it', text: tds, number: true, hint: '₹0'),
                if (file != null && d.keepsPapers) SwitchFact('Keep it in Documents', 'On this device only', keep, (v) => setState(() => keep = v)),
              ],
            ),
          ),
          problem(),
          const _Small('Look at both before you save. They are on the first pages of the certificate.'),
          Two(
            t.paper.isNotEmpty && file == null ? Btn('Take it out', () {
              d.pref('taxPaper:${t.name}', null);
              Navigator.pop(context);
            }, wide: true) : Btn('Choose a file', _pick, wide: true),
            Btn('Save', _save, primary: true, wide: true),
          ),
        ] else ...[
          Panel(
            pad: true,
            child: Txt(widget.ais ? 'The AIS lists what banks, companies and your employer told the tax department about you. Comparing it before you file avoids a letter later.' : 'Your employer gives it by 15 June. It says what you earned and how much tax was taken from it.'),
          ),
          if (widget.ais)
            Panel(
              pad: true,
              title: 'Where to get the AIS',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final s in const ['1. Sign in on www.incometax.gov.in.', '2. Open AIS in the menu and go on to the compliance page.', '3. Choose the year and download the AIS as a PDF.']) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Txt(s)),
                  Link('Open the website', () => _web(context)),
                ],
              ),
            ),
          problem(),
          _Small(widget.ais ? 'The file is read on this device and goes nowhere.' : 'The file is read on this device. You can also type two amounts from it.'),
          if (widget.ais) Padding(padding: const EdgeInsets.only(top: 16), child: Btn('Choose the PDF', _pick, primary: true, wide: true)) else Two(Btn('Type it in', () => setState(() => typing = true), wide: true), Btn('Choose the PDF', _pick, primary: true, wide: true)),
        ],
      ],
    );
  }
}

// ---- One difference ----

void openDiffers(BuildContext context, String id) => openSheet(context, (_) => [_Differs(id)]);

class _Differs extends StatefulWidget {
  const _Differs(this.id);
  final String id;
  @override
  State<_Differs> createState() => _DiffersState();
}

class _DiffersState extends State<_Differs> {
  String? say;
  @override
  Widget build(BuildContext context) {
    final t = TaxYear.of(context.app.book), l = context.look, x = t.compared.where((d) => d.id == widget.id).firstOrNull;
    if (x == null) return const SheetTop('AIS');
    final now = say ?? (x.say.isEmpty ? 'open' : x.say), names = {'interest': t.ais!.interest, 'dividends': t.ais!.dividends}[x.id] ?? const <String, double>{};
    final rows = x.id == 'interest' ? [for (final s in t.banksSide) (s.name, s.there, s.here)] : <(String, double?, double?)>[for (final e in names.entries) (e.key, e.value, double.nan), (names.isEmpty ? x.name : 'Together', x.there, x.here)];
    final unknown = x.id == 'interest' ? t.banksSide.where((s) => s.there != null && (s.here == null || (s.there! - s.here!).abs() > 10)).firstOrNull : null;
    final (title, text) = switch (x.id) {
      'interest' when unknown != null && unknown.here == null && unknown.name.endsWith('deposit') => ('A deposit that Sorted does not know', 'Interest on a deposit is taxed each year, also when the bank pays it out later.'),
      'interest' when unknown != null && unknown.here == null => ('An account that Sorted does not know', 'Add its statement to see it here.'),
      'interest' when x.more < 0 => ('More came in than the bank reported', 'Banks can report late. What you got is taxed in any case.'),
      'interest' => ('Two sums for the same bank', 'A bank can count interest on the day it is earned, and pay it out later.'),
      'dividends' => ('Companies report what they declared', 'Tax of 10% can be taken first, so that less reaches your account. The whole dividend is taxed.'),
      'salary' => ('Your salary in two figures', 'A bonus, a change of employer or perks can make the difference. Your certificate decides.'),
      'tds' => ('Tax taken from your salary', 'Your employer reports it every three months, so the last months can be missing. Your certificate decides.'),
      _ => ('Tax you paid yourself', 'It can take a week until a payment stands in the list. Check its year on the receipt.'),
    };
    Widget cell(String s, {Color? color, bool head = false}) => Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Txt(s, size: head ? 14 : 15, color: color ?? (head ? l.quiet : null), align: TextAlign.end));
    Widget choice(String id, String name, String detail) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Press(
        onTap: () => setState(() => say = id),
        selected: now == id,
        firm: false,
        radius: 18,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(color: l.lift.withValues(alpha: .7), borderRadius: BorderRadius.circular(18)),
          child: Row(
            children: [
              Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: now == id ? l.primary : l.quiet, width: now == id ? 7 : 2))),
              const SizedBox(width: 13),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(name), Txt.quiet(detail)])),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(x.name, above: '${money(x.more.abs())} ${x.more > 0 ? 'more' : 'less'} at the tax department'),
        Panel(
          pad: true,
          child: Table(
            columnWidths: const {0: FlexColumnWidth(), 1: IntrinsicColumnWidth(), 2: IntrinsicColumnWidth()},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(children: [const SizedBox(), cell('AIS', head: true), Padding(padding: const EdgeInsets.only(left: 18), child: cell('Sorted', head: true))]),
              for (final (name, there, here) in rows)
                TableRow(
                  children: [
                    Txt(name, size: 15),
                    Padding(padding: const EdgeInsets.only(left: 12), child: cell(there == null ? 'none' : money(there), color: there == null ? l.quiet : here == null || !here.isNaN && (there - here).abs() > x.near ? l.warn : null)),
                    Padding(padding: const EdgeInsets.only(left: 18), child: cell(here == null ? 'none' : here.isNaN ? '' : money(here), color: here == null ? l.quiet : null)),
                  ],
                ),
            ],
          ),
        ),
        Panel(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title), const SizedBox(height: 6), Txt.quiet(text)])),
        const Label('What is right?'),
        choice('ais', 'The tax department', '${money(x.there)} goes into the pack and the estimate'),
        choice('mine', 'Sorted', 'The pack notes it. Tell them on the AIS page too'),
        choice('open', 'Not sure yet', 'Stays on the list for your accountant'),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Btn('Save', () async {
            final nav = Navigator.of(context);
            if (await context.act.device.pref('aisSay:${t.name}', {...t.says, x.id: now}..removeWhere((_, v) => v == 'open'))) nav.pop();
          }, primary: true, wide: true),
        ),
      ],
    );
  }
}

// ---- The pack ----

void openPack(BuildContext context) => openSheet(context, (_) => const [_Pack()]);

class _Pack extends StatefulWidget {
  const _Pack();
  @override
  State<_Pack> createState() => _PackState();
}

class _PackState extends State<_Pack> {
  bool workings = true, differences = true, papers = false, busy = false;
  String as = 'Both', wrong = '';

  Future<List<Picked>> _make() async {
    final act = context.act, t = TaxYear.of(act.book), tables = taxPack(t, workings: workings, differences: differences), name = 'Tax pack ${t.name}';
    return [
      if (as != 'Excel') (name: '$name.pdf', bytes: await pdfOf('Tax pack', inYear(t), tables, today: act.book.today)),
      if (as != 'PDF') (name: '$name.xlsx', bytes: excelOf(tables)),
      if (papers)
        for (final p in taxPapers(act))
          for (final (i, x) in p.pages.indexed)
            if (await act.device.paperPage(x) case final bytes?) (name: '${p.name.replaceAll(RegExp(r'[^\w ()-]'), '').trim()}${p.pages.length > 1 ? ' ${i + 1}' : ''}.${x.split('.').last}', bytes: bytes),
    ];
  }

  Future<void> _go(bool share) async {
    setState(() {
      busy = true;
      wrong = '';
    });
    final t = TaxYear.of(context.act.book);
    final files = await _make();
    if (!mounted) return;
    final w = await handOver(context, files, 'Tax pack ${t.name}', share: share);
    if (mounted) {
      setState(() {
        busy = false;
        wrong = w;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = TaxYear.of(context.app.book), l = context.look, first = taxPack(t).first, open = t.compared.where((x) => !x.same).toList(), own = taxPapers(context.act), notSettled = open.where((x) => x.open).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop('Tax pack', above: inYear(t)),
        PaperLook(first),
        Panel(
          pad: true,
          child: Column(
            children: [
              SwitchFact('The workings', 'Gains by report, F&O by month, interest by bank', workings, (v) => setState(() => workings = v)),
              SwitchFact('Differences from the AIS', t.ais == null ? 'The AIS is not added yet' : open.isEmpty ? 'None' : '${open.length - notSettled} settled, $notSettled open', differences, (v) => setState(() => differences = v)),
              if (own.isNotEmpty) SwitchFact('Papers as well', '${many(own.length, 'tax paper')} from Documents. They can show your PAN', papers, (v) => setState(() => papers = v)),
            ],
          ),
        ),
        Panel(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Txt.quiet('As'), Pills(top: 8, [for (final x in const ['PDF', 'Excel', 'Both']) Pill(x, () => setState(() => as = x), on: as == x)])])),
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Txt(wrong, size: 14, color: l.warn)),
        _Small('${papers ? '' : 'Your PAN is not in it. '}Nothing leaves this device until you choose where it goes.'),
        Two(Btn(busy ? 'Working' : 'Save', busy ? null : () => _go(false), wide: true), Btn('Share', busy ? null : () => _go(true), primary: true, wide: true)),
      ],
    );
  }
}

List taxPapers(App act) => [for (final p in act.book.papers) if (p.kind.group == 'Tax') p];

/// Saves or shares what was made. Several files go into one for saving. Gives back what went wrong.
Future<String> handOver(BuildContext context, List<Picked> files, String name, {required bool share}) async {
  final act = context.act, d = act.device;
  if (files.isEmpty) return 'There is nothing in it.';
  try {
    if (share) return await d.share(files) ? '' : 'Sharing does not work on this device. Save it instead.';
    final ok = await d.saveFile(files.length == 1 ? files.single : (name: '$name.zip', bytes: zipOf(files)));
    if (ok) act.tell('Saved');
    return '';
  } catch (_) {
    return 'That did not work. Try again.';
  }
}

/// How the first page looks, white as paper.
class PaperLook extends StatelessWidget {
  const PaperLook(this.t, {super.key});
  final Table2 t;
  @override
  Widget build(BuildContext context) {
    const ink = Color(0xff282e3e), soft = Color(0xff616775);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xffd9dce3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Txt(t.name, size: 15, weight: 600, color: ink),
          Txt(t.note, size: 11, color: soft),
          const SizedBox(height: 6),
          for (final r in t.rows)
            Container(
              decoration: '${r.first}'.startsWith(bold) ? const BoxDecoration(border: Border(top: BorderSide(color: Color(0xffd9dce3)))) : null,
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [Expanded(child: Txt('${r.first}'.replaceAll(bold, ''), size: 12, color: ink, weight: '${r.first}'.startsWith(bold) ? 600 : 400)), const SizedBox(width: 8), Txt(money((r.last as num).toDouble()), size: 12, color: ink, weight: '${r.first}'.startsWith(bold) ? 600 : 400)]),
            ),
        ],
      ),
    );
  }
}

// ---- Rent and proofs ----

/// What the receipts need about the landlord. It stays on this device, outside the data file.
class RentNote extends StatefulWidget {
  const RentNote({super.key, required this.build});
  final Widget Function(BuildContext, Json) build;
  static const _key = 'rentWho';
  static final changed = ValueNotifier(0);
  static Future<void> save(Device d, Json x) async {
    await d.setNote(_key, jsonEncode(x));
    changed.value++;
  }

  static Future<Json> read(Device d) async {
    try {
      final x = jsonDecode(await d.note(_key) ?? '{}');
      return x is Json ? x : {};
    } on FormatException {
      return {};
    }
  }

  @override
  State<RentNote> createState() => _RentNoteState();
}

class _RentNoteState extends State<RentNote> {
  Json? note;
  @override
  void initState() {
    super.initState();
    RentNote.changed.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    RentNote.changed.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final x = await RentNote.read(context.act.device);
    if (mounted) setState(() => note = x);
  }

  @override
  Widget build(BuildContext context) => note == null ? const SizedBox(height: 200) : widget.build(context, note!);
}

final _pan = RegExp(r'^[A-Z]{5}\d{4}[A-Z]$');

/// What is still needed before rent counts.
List<String> missingFor(TaxYear t, Json note) => [
  if (t.rentAsks) 'basic',
  if (str(note, 'landlord').isEmpty) 'landlord',
  if (t.rent > panRent && str(note, 'pan').isEmpty) 'pan',
  if (str(note, 'related').isEmpty) 'related',
];

List<Receipt> receiptsFor(TaxYear t) => [
  for (final m in t.rentMonths.keys.toList()..sort())
    () {
      final l = [for (final e in t.found['rent']!) if (e.day.startsWith(m)) e]..sort((a, b) => a.day.compareTo(b.day));
      return (month: m, paise: t.rentMonths[m]!, paidOn: [for (final e in l) e.day], account: l.first.account);
    }(),
];

RentWho _whoIn(Json x) => (tenant: str(x, 'tenant'), landlord: str(x, 'landlord'), pan: str(x, 'pan'), related: str(x, 'related'), address: str(x, 'address'));

void openRent(BuildContext context) => openSheet(context, (_) => [RentNote(build: (_, note) => _Rent(note))]);

class _Rent extends StatefulWidget {
  const _Rent(this.note);
  final Json note;
  @override
  State<_Rent> createState() => _RentState();
}

class _RentState extends State<_Rent> {
  late final text = {for (final k in const ['tenant', 'landlord', 'pan', 'address']) k: TextEditingController(text: str(widget.note, k))};
  late String related = str(widget.note, 'related');
  String wrong = '';
  bool busy = false;
  @override
  void dispose() {
    for (final x in text.values) {
      x.dispose();
    }
    super.dispose();
  }

  Future<Json?> _keep(TaxYear t, {required bool whole}) async {
    final x = <String, dynamic>{for (final e in text.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(), if (related.isNotEmpty) 'related': related};
    if (x['pan'] != null) x['pan'] = '${x['pan']}'.toUpperCase().replaceAll(' ', '');
    final bad = x['pan'] != null && !_pan.hasMatch('${x['pan']}')
        ? 'A PAN has five letters, four digits and a letter.'
        : whole && (x['tenant'] == null || x['landlord'] == null || x['address'] == null)
        ? 'The receipts need both names and the address.'
        : '';
    if (bad.isNotEmpty) {
      setState(() => wrong = bad);
      return null;
    }
    setState(() => wrong = '');
    await RentNote.save(context.act.device, x);
    return x;
  }

  Future<void> _make(TaxYear t, bool share) async {
    final x = await _keep(t, whole: true);
    if (x == null || !mounted) return;
    setState(() => busy = true);
    final b = await pdfOf('', '', const [], who: _whoIn(x), receipts: receiptsFor(t));
    if (!mounted) return;
    final w = await handOver(context, [(name: 'Rent receipts ${t.name}.pdf', bytes: b)], 'Rent receipts', share: share);
    if (mounted) {
      setState(() {
        busy = false;
        wrong = w;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = TaxYear.of(context.app.book), l = context.look, n = t.rentMonths.length, last = n == 0 ? 0 : t.rentMonths[(t.rentMonths.keys.toList()..sort()).last]!, needsPan = t.rent > panRent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('Rent receipts', above: 'Proofs for your employer'),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [Expanded(child: Txt('${many(n, 'month')} paid')), Txt.quiet('${r0(last)} a month', size: 15)]),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (i, m) in t.months.indexed) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(
                      child: Semantics(
                        label: '${monthYear(m)}, ${t.rentMonths.containsKey(m) ? 'paid' : 'not paid'}',
                        excludeSemantics: true,
                        child: Column(children: [Container(height: 26, decoration: BoxDecoration(color: t.rentMonths.containsKey(m) ? l.good : l.lift, borderRadius: BorderRadius.circular(6))), const SizedBox(height: 5), Txt.quiet(mon1(m), size: 12)]),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              const Txt.quiet('A receipt is made only for a month whose payment is in Sorted.'),
            ],
          ),
        ),
        if (t.rentAsks) Panel(child: Line(lead: Badge(Ico.pen, l.warn), title: 'Add your basic pay and HRA', detail: 'Without them the rent lowers no tax', wrap: true, onTap: () => openParts(context))),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Field(label: 'Landlord', text: text['landlord']!),
              Field(label: needsPan ? 'Their PAN, needed above ₹1 lakh of rent a year' : 'Their PAN, if you have it', text: text['pan']!, max: 10),
              const SizedBox(height: 12),
              const Txt.quiet('Are they related to you?'),
              Pills([for (final (id, name) in const [('no', 'No'), ('parent', 'Parent'), ('other', 'Other')]) Pill(name, () => setState(() => related = id), on: related == id)]),
              if (related == 'parent' || related == 'other') const Note('You have to tell your employer. Rent to family counts only if it is really paid, and they pay tax on it.'),
              Field(label: 'Your name', text: text['tenant']!),
              Field(label: 'Address of the home', text: text['address']!),
            ],
          ),
        ),
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Txt(wrong, size: 14, color: l.warn)),
        const _Small('Your landlord has to sign the receipts. Names, address and PAN stay on this device, outside your data file.'),
        if (n == 0) Padding(padding: const EdgeInsets.only(top: 16), child: Btn('Save', () => _keep(t, whole: false), primary: true, wide: true)) else ...[
          Padding(padding: const EdgeInsets.only(top: 16), child: Btn(busy ? 'Working' : 'Make ${many(n, 'receipt')}', busy ? null : () => _make(t, true), primary: true, wide: true)),
          Two(top: 10, Btn('Save only', () => _keep(t, whole: false), wide: true), Btn('To a file', busy ? null : () => _make(t, false), wide: true)),
        ],
      ],
    );
  }
}

/// The figures of Form 124 and the payments behind them.
List<Table2> proofTables(TaxYear t, Json note) {
  final who = _whoIn(note), low = t.lowers;
  double of(String id) => low.where((x) => x.id == id).fold(0.0, (s, x) => s + x.amount);
  List<List<Object>> paid(String k) => [for (final e in (t.found[k] ?? const []).reversed) [dayMonthYear(e.day), e.payee, e.account, e.paise / 100]];
  return [
    Table2('Figures for Form 124', ['', 'Detail', 'Rupees'], wide: 1.3, note: 'Form 124 was Form 12BB until March 2026.', [
      if (t.rent > 0) ...[
        ['Rent for the year', '${t.rentMonths.length} months paid so far', t.rent],
        ['Landlord', who.landlord.isEmpty ? 'Missing' : who.landlord, ''],
        ['PAN of landlord', who.pan.isEmpty ? (t.rent > panRent ? 'Missing' : 'Not needed') : who.pan, ''],
        ['Related to you', switch (who.related) { 'no' => 'No', 'parent' => 'Yes, a parent', 'other' => 'Yes', _ => 'Missing' }, ''],
        if (who.address.isNotEmpty) ['Address of the home', who.address, ''],
      ],
      if (of('c80') > 0) ['PF, PPF, tax-saving funds, life insurance', 'Up to ${inRupees(mostSavings)} counts', of('c80')],
      if (of('nps') > 0) ['Your own NPS', 'On top of it', of('nps')],
      if (of('health') > 0) ['Health insurance', '', of('health')],
      if (of('other') > 0) ['Other', 'As entered', of('other')],
    ]),
    for (final (k, name) in const [('rent', 'Rent paid'), ('c80', 'Savings and life insurance paid'), ('nps', 'NPS paid'), ('health', 'Health insurance paid')]) Table2(name, const ['Day', 'To', 'From', 'Rupees'], paid(k)),
  ].where((x) => x.rows.isNotEmpty).toList();
}

void openProofs(BuildContext context, Json note) => openSheet(context, (_) => [_Proofs(note)]);

class _Proofs extends StatefulWidget {
  const _Proofs(this.note);
  final Json note;
  @override
  State<_Proofs> createState() => _ProofsState();
}

class _ProofsState extends State<_Proofs> {
  bool receipts = true, papers = true, busy = false;
  String wrong = '';

  /// Insurance policies in Documents that prove a payment.
  List get own => [for (final p in context.act.book.papers) if (const {'health', 'life'}.contains(p.kind.id)) p];
  bool get canReceipt => str(widget.note, 'landlord').isNotEmpty && str(widget.note, 'tenant').isNotEmpty && str(widget.note, 'address').isNotEmpty;

  Future<void> _go(bool share) async {
    setState(() {
      busy = true;
      wrong = '';
    });
    final act = context.act, t = TaxYear.of(act.book), pages = <(String, Page2)>[];
    var lost = '';
    if (papers) {
      for (final p in own) {
        try {
          pages.addAll([for (final x in await pagesOf(act.device, p.pages, str(p.x, 'pass'))) (p.name as String, x)]);
        } catch (_) {
          lost = '${p.name} could not be added. ';
        }
      }
    }
    final who = receipts && canReceipt && t.rentMonths.isNotEmpty ? _whoIn(widget.note) : null;
    final b = await pdfOf('Proofs for my employer', inYear(t), proofTables(t, widget.note), papers: pages, who: who, receipts: receiptsFor(t), today: act.book.today);
    if (!mounted) return;
    final w = await handOver(context, [(name: 'Tax proofs ${t.name}.pdf', bytes: b)], 'Tax proofs', share: share);
    if (mounted) {
      setState(() {
        busy = false;
        wrong = '$lost$w'.trim();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = TaxYear.of(context.app.book), l = context.look, n = t.rentMonths.length, missing = missingFor(t, widget.note);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('One file with all proofs', above: 'Proofs for your employer'),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Txt('The figures for Form 124, and the payments behind them'),
              if (n > 0) SwitchFact(many(n, 'rent receipt'), canReceipt ? 'Your landlord signs them' : 'Names and address are missing', receipts && canReceipt, (v) => canReceipt ? setState(() => receipts = v) : openRent(context)),
              if (own.isNotEmpty) SwitchFact('Insurance papers', '${many(own.length, 'document')} from Documents', papers, (v) => setState(() => papers = v)),
            ],
          ),
        ),
        if (missing.isNotEmpty && t.rent > 0) Panel(child: Line(lead: Badge(Ico.alert, l.warn), title: '${many(missing.length, 'thing')} missing for the rent', detail: 'It is named in the file', onTap: () => openRent(context))),
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Txt(wrong, size: 14, color: l.warn)),
        const _Small('PF on your payslip needs no other proof. Your employer can ask for the rent agreement too.'),
        Two(Btn(busy ? 'Working' : 'Save', busy ? null : () => _go(false), wide: true), Btn('Share', busy ? null : () => _go(true), primary: true, wide: true)),
      ],
    );
  }
}

/// The pages of a document as pictures that fit into a PDF.
Future<List<Page2>> pagesOf(Device d, List<String> names, String password) async {
  final out = <Page2>[];
  for (final name in names) {
    final b = await d.paperPage(name);
    if (b == null) continue;
    final pdf = isPdf(b);
    for (var i = 0; i < 40; i++) {
      final p = await pictureOf(b, pdf: pdf, password: password, page: i, wide: 1400);
      if (p == null) {
        if (i == 0) throw const FormatException('no picture');
        break;
      }
      final w = p.width, h = p.height, points = (await p.toByteData(format: img.ImageByteFormat.rawRgba))!.buffer;
      p.dispose();
      out.add(await Isolate.run(() => pic.encodeJpg(pic.Image.fromBytes(width: w, height: h, bytes: points, numChannels: 4), quality: 82)));
      if (!pdf) break;
    }
  }
  return out;
}
