import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../core/ledger.dart' show newId;
import '../core/own_things.dart';
import '../device/device.dart' show Device;
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'payment.dart' show DayField;
import 'sheet.dart';

// What you own, typed in: first what it is, then only the fields that matter for it.

(Ico, Color) lookOf(OwnKind k, Look l) => switch (k.id) {
  'home' || 'land' => (Ico.key, l.hue('cyan')),
  'vehicle' => (Ico.car, l.hue('blue')),
  'gadget' => (Ico.laptop, l.hue('sky')),
  'policy' => (Ico.shield, l.hue('teal')),
  'lent' => (Ico.split, l.hue('mauve')),
  'coin' || 'digital' => (Ico.globe, l.hue('indigo')),
  'gold' => (Ico.prize, l.hue('amber')),
  'silver' => (Ico.prize, l.hue('grey')),
  'valuable' => (Ico.star, l.hue('pink')),
  _ => switch (k.group) { retirementGroup => (Ico.leaf, l.hue('green')), depositGroup => (Ico.wallet, l.hue('teal')), _ => (Ico.star, l.hue('sand')) },
};

/// Adds something, or changes [own], which is worth [worth] today. [kind] comes from a hint in your payments.
void openAsset(BuildContext context, {Json? own, OwnKind? kind, int worth = 0}) => openSheet(context, (_) => [_Thing(own, own == null ? kind : kindOf(own), worth)]);

class _Thing extends StatefulWidget {
  const _Thing(this.own, this.kind, this.worth);
  final Json? own;
  final OwnKind? kind;
  final int worth;
  @override
  State<_Thing> createState() => _ThingState();
}

class _ThingState extends State<_Thing> {
  late OwnKind? kind = widget.kind;
  late double purity = real(widget.own, 'purity', 1);
  late String since = str(widget.own, 'since'), until = str(widget.own, 'until');
  final name = TextEditingController(), value = TextEditingController(), rate = TextEditingController(), monthly = TextEditingController(), amount = TextEditingController(), wage = TextEditingController();
  String wrong = '';
  bool busy = false;
  late final fields = [name, value, rate, monthly, amount, wage];

  @override
  void initState() {
    super.initState();
    final x = widget.own;
    String had(String k) => real(x, k) == 0 ? '' : numberText(real(x, k));
    name.text = str(x, 'name');
    // With the interest so far, because the day of the figure becomes today.
    value.text = widget.worth > 0 ? numberText((widget.worth / 100).roundToDouble()) : had('value');
    monthly.text = had('monthly');
    amount.text = had('amount');
    wage.text = had('wage');
    rate.text = x == null ? _usual(kind) : had('rate');
  }

  String _usual(OwnKind? k) => k?.rate == null ? '' : numberText(k!.rate!);

  @override
  void dispose() {
    for (final f in fields) {
      f.dispose();
    }
    super.dispose();
  }

  /// A number with any decimals, and below zero for what loses value. Null when it is none.
  double? _n(TextEditingController t) => double.tryParse(t.text.replaceAll(RegExp(r'[₹,%\s]'), '').replaceFirst('−', '-'));

  /// What the fields say, or null with [wrong] set.
  Json? _read(OwnKind k, Book b) {
    Json? no(String s) {
      wrong = s;
      return null;
    }

    final v = _n(value) ?? 0, n = name.text.trim().isEmpty ? k.name : name.text.trim(), x = <String, dynamic>{'kind': k.id, 'name': n, 'as_of': b.today};
    if ([value, rate, monthly, amount, wage].any((t) => t.text.trim().isNotEmpty && _n(t) == null) || v < 0 || v > 1e12) return no('One of the numbers cannot be read.');
    switch (k.how) {
      case Worthy.pension:
        if ((_n(wage) ?? 0) <= 0 || since.isEmpty) return no('Fill in your monthly wage and the day you joined.');
        return x..addAll({'value': 0, 'wage': plain(_n(wage)!), 'since': since});
      case Worthy.weight:
        if ((_n(amount) ?? 0) <= 0) return no('Fill in the weight in grams.');
        x.addAll({'amount': plain(_n(amount)!), 'purity': purity});
      case Worthy.coins:
        final c = coinOf(n);
        if ((_n(amount) ?? 0) <= 0) return no('Fill in how much you have.');
        x.addAll({'amount': plain(_n(amount)!), if (c.isNotEmpty) 'coin': c});
      case Worthy.value:
        if (v <= 0) return no('Fill in what it is worth.');
        final r = _n(rate) ?? 0;
        if (r < -90 || r > 60) return no('Enter the growth in % a year, such as 7.1.');
        x.addAll({if (r != 0) 'rate': plain(r), if (k.monthly && (_n(monthly) ?? 0) > 0) 'monthly': plain(_n(monthly)!), if (_ends(k) && until.isNotEmpty) 'until': until});
    }
    x['value'] = plain(v);
    if (k.how != Worthy.value && v <= 0 && !worthOf(x, b.today, b.prices).priced) {
      return no(k.how == Worthy.weight ? 'Fill in what it is worth, or get the price of gold and silver first.' : 'Fill in what it is worth, or get the crypto prices first.');
    }
    return x;
  }

  static bool _ends(OwnKind k) => const {'fd', 'rd', 'nsc'}.contains(k.id);

  /// The price of today from the internet, because you tapped the button.
  Future<void> _price(String coin) async {
    if (kind!.how == Worthy.coins && coin.isEmpty) return setState(() => wrong = 'Fill in the short name of the coin, such as BTC.');
    setState(() => busy = true);
    final w = await context.act.device.fetchValues(metals: kind!.how == Worthy.weight, coin: coin);
    if (mounted) {
      setState(() {
        busy = false;
        wrong = w;
      });
    }
  }

  Future<void> _save() async {
    final app = context.act, d = app.device, nav = Navigator.of(context), x = _read(kind!, app.book), own = widget.own, id = str(own, 'id');
    if (x == null) return setState(() {});
    if (!await d.pref(id.startsWith('own:') ? id : 'own:${newId()}', x)) {
      if (mounted) setState(() => wrong = 'That could not be saved. Try again, with a shorter name.');
      return;
    }
    if (id.isNotEmpty && !id.startsWith('own:')) await _drop(app.book, d);
    nav.pop();
  }

  /// Older versions kept everything in one list.
  Future<void> _drop(Book b, Device d) => d.pref('assets', [for (final x in b.pref('assets') is List ? b.pref('assets') as List : const []) if (x is Map && x['id'] != widget.own!['id']) x]);

  Future<void> _remove() async {
    final app = context.act, nav = Navigator.of(context), id = str(widget.own, 'id');
    id.startsWith('own:') ? await app.device.pref(id, null) : await _drop(app.book, app.device);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, k = kind;
    if (k == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTop('What do you own?', above: 'For your net worth'),
          for (final g in ownGroups) ...[
            Padding(padding: const EdgeInsets.only(top: 16), child: Txt.quiet(g)),
            Pills(top: 8, [
              for (final x in ownKinds)
                if (x.group == g)
                  Pill(x.name, () => setState(() {
                    kind = x;
                    rate.text = _usual(x);
                  }), icon: lookOf(x, l).$1),
            ]),
          ],
          const Note('A CAS, a holdings report, an EPF passbook or an NPS statement fills these in by itself. Add the file under Net worth instead of typing it here, so that nothing counts twice.', line: 'What Sorted can fill in by itself', inset: 4),
        ],
      );
    }
    final weight = k.how == Worthy.weight, coins = k.how == Worthy.coins, pension = k.how == Worthy.pension;
    // The price is known, so show what the fields come to.
    final w = (weight || coins) && (_n(amount) ?? 0) > 0 ? worthOf({'kind': k.id, 'amount': _n(amount), 'purity': purity, 'coin': coinOf(name.text.trim().isEmpty ? k.name : name.text)}, b.today, b.prices) : null;
    final told = pension && since.isNotEmpty ? pensionOf({'since': since, 'wage': _n(wage) ?? 0}, b.today) : null;
    void again(String _) => setState(() {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(widget.own == null ? k.name : str(widget.own, 'name'), above: widget.own == null ? 'Add something you own' : k.name),
        Field(label: coins ? 'Which coin' : 'Name', text: name, hint: k.hint, max: 60, changed: coins ? again : null),
        if (weight) ...[
          Field(label: 'Weight in grams', text: amount, hint: '10', number: true, max: 12, changed: again),
          const Padding(padding: EdgeInsets.only(top: 14), child: Txt.quiet('Purity')),
          Pills(top: 6, [
            for (final (t, p) in k.id == 'gold' ? const [('24 carat', 1.0), ('22 carat', .916), ('18 carat', .75), ('14 carat', .585)] : const [('999, coins and bars', 1.0), ('925, sterling', .925)]) Pill(t, () => setState(() => purity = p), on: purity == p),
          ]),
        ],
        if (coins) Field(label: 'How much you have', text: amount, hint: '0.05', number: true, max: 20, changed: again),
        if (pension) ...[
          Field(label: 'Monthly wage for the provident fund (basic and DA)', text: wage, hint: '₹15,000', number: true, max: 12, changed: again),
          DayField(label: 'Member since', value: since, set: (d) => setState(() => since = d), last: b.today, first: 1970),
          if (told != null) Padding(padding: const EdgeInsets.only(top: 14), child: Fact('Pension from 58, for your service so far', 'about ${r0(told * 100)} a month')),
          if (since.isNotEmpty && told == null && (_n(wage) ?? 0) > 0) const Padding(padding: EdgeInsets.only(top: 14), child: Txt.quiet('A monthly pension needs ten years of service. Before that you can take the money out when you leave.')),
        ] else if (w != null && w.priced)
          Padding(padding: const EdgeInsets.only(top: 14), child: Fact('Worth today', r0(w.value * 100), detail: 'at the price of ${dayMon(w.day)}'))
        else ...[
          Field(label: weight || coins ? 'Worth today, if you know it' : 'Worth today', text: value, hint: '₹0', number: true, max: 16),
          if ((weight || coins) && context.app.device.canFetch) Pills([Btn(busy ? 'One moment' : weight ? 'Get today’s price' : 'Get the price from CoinDCX', busy ? null : () => _price(weight ? '' : coinOf(name.text)))]),
        ],
        if (k.how == Worthy.value) ...[
          if (k.rate != null || k.id == 'vehicle' || k.id == 'home' || k.id == 'land') Field(label: k.group == thingGroup ? 'Changes by, in % a year (you can leave it empty)' : 'Interest, in % a year', text: rate, hint: k.id == 'vehicle' ? '-12' : '5', max: 6),
          if (k.monthly) Field(label: 'Added each month (you can leave it empty)', text: monthly, hint: '₹0', number: true, max: 12),
          if (_ends(k)) DayField(label: 'Matures on (you can leave it empty)', value: until, set: (d) => setState(() => until = d)),
        ],
        Note(switch (k.how) {
          Worthy.pension => 'EPS is a pension and no savings, so it is not part of your net worth. This is an estimate: wage times years of service, divided by 70. Wages count up to ₹15,000 until 16 September 2026 and up to ₹25,000 since. EPFO works with your average wage of the last 60 months.',
          Worthy.weight => 'Only the metal counts, without making charges, stones and tax. The price is worked out from the fund values that AMFI publishes, so it can be a few percent below that of a shop.',
          Worthy.coins => 'With the crypto prices on, the worth follows the market. Otherwise it stays as you typed it.',
          _ when k.about.isNotEmpty => k.about,
          _ when const {'ppf', 'ssy'}.contains(k.id) => 'It grows by the interest from today. What you pay in later is added when it shows in your payments.',
          _ when k.id == 'nps' => 'What you pay in later is added when it shows in your payments. An NPS statement brings the real value.',
          _ when k.rate != null => 'It grows by the interest from today. Correct it whenever you see the real figure.',
          _ => 'It keeps this value until you change it.',
        }, inset: 4),
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
        Two(
          widget.own != null ? Btn('Remove', _remove, wide: true) : Btn('Back', () => widget.kind != null ? Navigator.pop(context) : setState(() {
            kind = null;
            wrong = '';
          }), wide: true),
          Btn('Save', _save, primary: true, wide: true),
        ),
      ],
    );
  }
}
