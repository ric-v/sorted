import 'dart:convert';

import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/home_sums.dart';
import '../core/json.dart';
import '../core/typed.dart';
import '../core/transfers.dart' show canBeOwnName, ownTransfer;
import '../device/device.dart' show Picked;
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../words.dart';
import 'categories.dart';
import 'ours.dart' show HomeChoice, openHomePay;
import 'own.dart' show openOwing;
import 'pay.dart';
import 'sheet.dart';
import 'wrong.dart';

/// A payment in a list.
class PaymentLine extends StatelessWidget {
  const PaymentLine(this.e, {super.key, this.detail, this.before});
  final Entry e;
  final String? detail;
  final VoidCallback? before;
  @override
  Widget build(BuildContext context) {
    final l = context.look, m = e.missing;
    final (icon, color) = l.signOf(e);
    return Line(
      lead: Badge(icon, color),
      title: e.payee.isNotEmpty ? plainName(e.payee) : e.out ? 'Unknown payee' : 'Money received',
      detail: m.isNotEmpty ? m : detail ?? [if (e.foreign.isNotEmpty) 'about, ${e.foreign}', shortName(e.category), e.account, for (final t in e.tagList) '#$t', if (e.id.startsWith('home:')) 'your part, ${e.by} paid' else if (e.mine != e.paise) 'your part ${r0(e.mine)}'].where((s) => s.isNotEmpty).join(' · '),
      detailColor: m.isNotEmpty ? l.warn : null,
      value: rs(e.paise, e.out ? '' : '+'),
      valueColor: !e.out ? l.good : e.counts ? null : l.quiet,
      onTap: () {
        before?.call();
        openPayment(context, e);
      },
    );
  }
}

/// Picture buttons for categories: the ones used most, then the rest.
class CategoryPicker extends StatefulWidget {
  const CategoryPicker({super.key, required this.options, required this.value, required this.pick});
  final List<String> options;
  final String value;
  final ValueChanged<String> pick;
  @override
  State<CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<CategoryPicker> {
  bool all = false;
  @override
  Widget build(BuildContext context) {
    final l = context.look, used = context.app.book.used;
    final list = sorted({...widget.options}, (a, b) {
      final x = (b == widget.value ? 1 : 0) - (a == widget.value ? 1 : 0);
      return x != 0 ? x : (used[b] ?? 0) - (used[a] ?? 0);
    });
    return CategoryTiles([
      for (final c in all ? list : list.take(7)) CategoryTile.of(l, c, () => widget.pick(c), on: c == widget.value),
      if (all) ...[
        CategoryTile(Ico.plus, l.primary, 'New', () async {
          final c = await openCategory(context);
          if (c != null) widget.pick(c);
        }),
        CategoryTile(Ico.gear, l.hue('grey'), 'Edit', () => openOwnCategories(context)),
      ] else
        CategoryTile(Ico.dots, l.hue('grey'), 'More', () => setState(() => all = true)),
    ]);
  }
}

/// A one-line form that takes the place of the buttons it came from.
class OneLineForm extends StatefulWidget {
  const OneLineForm({super.key, required this.hint, required this.ok, required this.done, required this.back, this.least = 2});
  final String hint, ok;
  final int least;
  final Future<bool> Function(String) done;
  final VoidCallback back;
  @override
  State<OneLineForm> createState() => _OneLineFormState();
}

class _OneLineFormState extends State<OneLineForm> {
  final text = TextEditingController(), node = FocusNode();
  @override
  void dispose() {
    text.dispose();
    node.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final v = text.text.trim();
    if (v.length < widget.least || !await widget.done(v)) node.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Row(children: [Expanded(child: Field(text: text, node: node, hint: widget.hint, max: 40, focus: true, done: _go)), const SizedBox(width: 8), Btn(widget.ok, _go, primary: true), const SizedBox(width: 8), Key2(Ico.x, 'Cancel', widget.back, plain: false)]);
}

/// Opens one payment to look at or change, or an empty one to add when [e] is null.
/// With [split] it starts at the name of the person to split it with. [draft] is what is known of a new one, and [from] the picture it was read from.
Future<void> openPayment(BuildContext context, Entry? e, {bool split = false, Draft? draft, Picked? from}) {
  context.act.hideToast();
  // Your part of what the other one paid for the home.
  if (e != null && e.id.startsWith('home:')) {
    final p = context.act.book.ours?.theirs.where((p) => 'home:${p.id}' == e.id).firstOrNull;
    if (p != null) openHomePay(context, p);
    return Future.value();
  }
  return openSheet(context, (_) => [_Payment(e, split, draft, from)]);
}

class _Payment extends StatefulWidget {
  const _Payment(this.e, this.startSplit, this.draft, this.picture);
  final Entry? e;
  final Draft? draft;
  final Picked? picture;
  final bool startSplit;
  @override
  State<_Payment> createState() => _PaymentState();
}

class _PaymentState extends State<_Payment> {
  Entry? get e => widget.e;
  Draft? get draft => widget.draft;

  /// Money that came in. A new payment is one that went out, unless the draft says otherwise.
  bool get into => e == null ? draft?.out == false : !e!.out;
  late final amount = TextEditingController(text: (draft?.paise ?? 0) > 0 ? numberText(draft!.paise / 100) : ''), payee = TextEditingController(text: e?.payee ?? draft?.payee ?? ''), note = TextEditingController(text: e?.note ?? ''), name = TextEditingController(), owes = TextEditingController();
  final amountNode = FocusNode(), nameNode = FocusNode();
  late String category = e?.category ?? draft?.category ?? '', account = e?.account ?? (draft == null ? 'Cash' : draft!.account);
  late final tags = [...?e?.tagList], split = [for (final s in e?.split ?? const []) copyOf(s as Json)];
  late bool spending = e?.spending ?? true, more = widget.startSplit || tags.isNotEmpty || split.isNotEmpty;
  late bool own = e?.isOwn ?? false;
  // Whether it is for the home, and for whom. The category decides until you do.
  late final OurHome? _home = context.act.book.ours;
  late final Json? _said = e == null ? null : OurHome.map(context.act.book.pref('$homePref${e!.id}')) ?? (e!.alert == null ? null : OurHome.map(context.act.book.pref('$homePref${e!.alert!.id}')));
  late bool? home = _said == null ? null : _said['no'] == true ? false : _said['for'] != null ? true : null;
  late String whose = str(_said, 'for', 'both');
  late bool between = _home?.moves.any((r) => r.id == e?.id) ?? false;
  late final bool _wasBetween = between;
  bool get _forHome => home ?? (_home?.cats.contains(category) ?? false);

  /// Money between you and the other one in the home.
  bool get _ofOther => e != null && _home != null && (_wasBetween || _home.maybe.any((r) => r.id == e!.id) || _said?['no'] == true && !e!.out);
  Future<void> _saveHome() async {
    final h = _home;
    if (h == null || e == null || e!.day.compareTo('${h.since}-01') < 0) return;
    final d = context.act.device, auto = h.cats.contains(category);
    final Json? now = _ofOther && (between || _wasBetween)
        ? between ? {'move': true} : {'no': true}
        : !e!.out || own
        ? _said
        : home == null && whose == 'both'
        ? null
        : !_forHome
        ? auto ? {'no': true} : null
        : whose == 'both' && auto
        ? null
        : {'for': whose};
    if (jsonEncode(now) == jsonEncode(_said)) return;
    // What was said of the bank's alert goes over to the line of the statement.
    final a = e!.alert, old = a != null && OurHome.map(context.act.book.pref('$homePref${a.id}')) != null;
    await d.pref('$homePref${e!.id}', now);
    if (old) await d.pref('$homePref${a.id}', null);
  }

  bool remember = true, newTag = false, adding = false;
  String wrong = '';
  late String day = draft == null || draft!.day.isEmpty ? context.act.book.today : draft!.day;

  @override
  void initState() {
    super.initState();
    if (widget.startSplit) _startSplit();
  }

  void _startSplit() {
    final half = (_total - _owed) ~/ 2;
    name.clear();
    owes.text = half > 0 ? numberText(half / 100) : '';
    adding = true;
  }

  @override
  void dispose() {
    for (final c in [amount, payee, note, name, owes]) {
      c.dispose();
    }
    amountNode.dispose();
    nameNode.dispose();
    super.dispose();
  }

  /// Closes this and opens another sheet.
  void _instead(void Function(BuildContext) open) {
    final page = Navigator.of(context).context;
    Navigator.pop(context);
    open(page);
  }

  int get _total => e?.paise ?? ((amountOf(amount.text) ?? 0) * 100).round();
  int get _owed => split.fold(0, (t, s) => t + roundUp(real(s, 'amount') * 100));

  void _addPerson() {
    final v = amountOf(owes.text), left = _total - _owed;
    if (name.text.trim().isEmpty) {
      setState(() => wrong = 'Enter a name.');
      nameNode.requestFocus();
    } else if (v == null || v <= 0 || (v * 100).round() > left) {
      setState(() => wrong = 'Enter an amount up to ${r0(left)}.');
    } else {
      setState(() {
        split.add({'name': name.text.trim(), 'amount': plain((v * 100).round() / 100), 'settled': false});
        adding = false;
        wrong = '';
      });
    }
  }

  Future<void> _save() async {
    final app = context.act, nav = Navigator.of(context), x = <String, dynamic>{'payee': payee.text.trim(), 'category': category, 'account': account, 'note': note.text.trim(), 'tags': tags.join(', '), 'split': split};
    if (split.isNotEmpty && _owed >= _total && e == null) return amountNode.requestFocus();
    if (e == null) {
      final v = amountOf(amount.text);
      if (v == null || v <= 0) return amountNode.requestFocus();
      final now = DateTime.now(), d = DateTime.parse(day), gap = draft != null && draft!.at > 0 && day == draft!.day && account == draft!.account;
      if (account.isEmpty) return setState(() => wrong = into ? 'Choose the account it went into.' : 'Choose what you paid with.');
      if (!await app.device.add({...x, 'amount': plain(v), if (into) 'out': false, if ((draft?.ref ?? '').isNotEmpty) 'ref': draft!.ref, if (gap) ...{'at': draft!.at, 'exact': true, 'since': draft!.since} else if (day != app.book.today) 'at': DateTime(d.year, d.month, d.day, now.hour, now.minute).millisecondsSinceEpoch})) return;
      nav.pop();
      return;
    }
    await _saveHome();
    if (own != e!.isOwn) {
      // Its other details first. What it counts as comes with the switch.
      final y = {...x, 'category': e!.category}, ok = await app.device.edit(e!.id, e!.onStatement ? {...e!.toEdit(), ...y, 'account': e!.account} : y);
      if (!ok) return;
      nav.pop();
      return app.own([e!], own, name: remember ? payee.text.trim() : '');
    }
    // An uncategorised payment passes its new category on, which counts what it changes and can be undone.
    final passes = e!.out && remember && App.passesOn(category) && category != e!.category && (e!.category.isEmpty || e!.category == loose), rule = remember && !passes;
    final ok = await app.device.edit(e!.id, e!.onStatement ? {...e!.toEdit(), ...x, 'account': e!.account} : {...x, 'status': 'ok', 'spending': spending, if (e!.foreign.isNotEmpty && (amountOf(amount.text) ?? 0) > 0) 'paise': (amountOf(amount.text)! * 100).round()}, remember: rule);
    if (!ok) return;
    if (category.isNotEmpty) await app.device.markSorted(e!.id);
    nav.pop();
    if (passes) await app.spread(e!, category);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look, b = context.app.book, e = this.e, all = {...tags, ...b.allTags}, options = e != null && e.onStatement ? b.statementCategories : into ? b.incomeCategories : b.categories;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(
          e == null ? into ? 'Add money that came in' : 'Add an expense' : '${rs(e.paise)}${e.out ? ' paid' : ' received'}',
          above: e == null ? draft?.paise == null || draft!.paise == 0 ? 'Cash or anything missed' : 'Check it before you save' : '${dayName(b, e.day)}, ${e.onStatement ? e.account : clockAt(e.at)}',
          lead: e == null ? null : Badge(l.signOf(e).$1, l.signOf(e).$2),
        ),
        if (e != null && e.text.isNotEmpty)
          Container(margin: const EdgeInsets.only(top: 14), padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11), decoration: BoxDecoration(color: l.lift.withValues(alpha: .6), borderRadius: BorderRadius.circular(14)), child: Txt(e.text, size: 14, color: l.text2)),
        if (e != null && e.text.isNotEmpty && !e.onStatement && !context.app.sample) Link('Is something read wrong?', () => _instead((page) => openWrong(page, e))),
        if (e != null && e.foreign.isNotEmpty) ...[
          Field(label: 'Amount in rupees', text: amount, node: amountNode, hint: rs(e.paise), number: true),
          Note('This was ${e.foreign}. The amount in rupees is a guess until your card statement is in. You can type the right one here.', line: 'Why the amount is only about right', inset: 4),
        ],
        if (e == null && widget.picture != null) _Shared(widget.picture!),
        if (e == null && draft == null)
          Pills([
            if (context.act.device.captures) Btn('Pay with UPI', () => _instead(openPay), icon: Ico.phone),
            Btn('I owe', () => _instead(openOwing), icon: Ico.split),
          ]),
        if (e == null) Field(label: 'Amount', text: amount, node: amountNode, hint: '₹0', number: true, big: true, focus: (draft?.paise ?? 0) == 0, changed: (_) => setState(() {})),
        Field(label: into ? 'From' : 'Paid to', text: payee, max: 80),
        if (e != null && !isCard(e.account)) ...[
          const SizedBox(height: 8),
          SwitchLine('Between my own accounts', own, (v) => setState(() => own = v)),
          if (own) const Txt.quiet('Counts as neither spending nor income.'),
        ],
        if (!own) ...[
        const SizedBox(height: 14),
        const Txt.quiet('Category'),
        const SizedBox(height: 10),
        CategoryPicker(options: [if (category.isNotEmpty && category != ownTransfer && !options.contains(category)) category, ...options], value: category, pick: (c) => setState(() => category = c == category ? '' : c)),
        ],
        if (e != null && _ofOther) ...[
          const SizedBox(height: 8),
          SwitchLine(e.out ? 'Sent to ${_home!.theirName} for the home' : '${_home!.theirName}’s share for the home', between, (v) => setState(() => between = v)),
        ],
        if (e != null && _home != null && e.out && !own && !between && e.day.compareTo('${_home.since}-01') >= 0 && (e.onStatement || spending) && e.paise > _owed)
          HomeChoice(h: _home, payee: payee.text.trim(), day: e.day, paise: e.paise - _owed, category: category.isEmpty ? noCategory : category, on: _forHome, whose: whose, set: (on, w) => setState(() {
            home = on;
            whose = w;
          })),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: e != null && e.onStatement
                  ? Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt.quiet(e.out ? 'Paid with' : 'Into'), const SizedBox(height: 6), Container(height: 50, width: double.infinity, alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 14), decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(14)), child: Row(children: [BankMark(e.account, size: 26), const SizedBox(width: 9), Expanded(child: Txt(e.account, lines: 1))]))]),
                    )
                  : ChooseField(label: into ? 'Into' : 'Paid with', value: account, options: [if (account.isNotEmpty && !b.accounts.contains(account)) account, ...b.accounts], lead: (a) => BankMark(a, size: 26), set: (v) => setState(() => account = v)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Field(label: 'Note', text: note, max: 120)),
          ],
        ),
        if (e == null) DayField(label: 'Day', value: day, last: b.today, set: (d) => setState(() => day = d)),
        if (e == null && !adding && wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
        const SizedBox(height: 8),
        Press(
          onTap: () => setState(() => more = !more),
          scale: 1,
          child: SizedBox(height: 48, child: Row(children: [const Expanded(child: Txt('Tags, split and receipt', weight: 500)), AnimatedRotation(turns: more ? .25 : 0, duration: const Duration(milliseconds: 200), child: Sign(Ico.right, size: 16, color: l.quiet))])),
        ),
        Unfold(
          open: more,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Txt.quiet('Tags, such as a trip'),
              const SizedBox(height: 8),
              if (newTag)
                OneLineForm(
                  hint: 'Beach trip',
                  ok: 'Add',
                  least: 1,
                  back: () => setState(() => newTag = false),
                  done: (v) async {
                    final t = v.replaceAll(RegExp('[#,]'), '').trim();
                    if (t.isEmpty) return false;
                    setState(() {
                      if (!tags.contains(t)) tags.add(t);
                      newTag = false;
                    });
                    return true;
                  },
                )
              else
                Pills(top: 0, [for (final t in all) Pill('#$t', () => setState(() => tags.contains(t) ? tags.remove(t) : tags.add(t)), on: tags.contains(t)), Pill('New tag', () => setState(() => newTag = true), icon: Ico.plus)]),
              if (!into) ..._splitPart(l),
              if (e != null && context.act.device.hasReceipts) _Receipt(e),
            ],
          ),
        ),
        if (e != null && e.out && !e.onStatement && !own && !e.isOwn) SwitchLine('Count as spending', spending, (v) => setState(() => spending = v)),
        if (e != null && (own != e.isOwn ? canBeOwnName(payee.text) : !own && (e.out || e.onStatement))) SwitchLine('Use for payments like this', remember, (v) => setState(() => remember = v)),
        Two(
          e != null && !e.onStatement
              ? Btn('Not a payment', () {
                  context.act.device.edit(e.id, {'status': 'ignored'});
                  Navigator.pop(context);
                }, wide: true)
              : Btn('Cancel', () => Navigator.pop(context), wide: true),
          Btn('Save', _save, primary: true, wide: true),
        ),
      ],
    );
  }

  List<Widget> _splitPart(Look l) => [
    const SizedBox(height: 8),
    for (final (i, s) in split.indexed)
      Fact(str(s, 'name'), '${r0(real(s, 'amount') * 100)}${yes(s, 'settled') ? ' paid back' : ' owed'}', color: yes(s, 'settled') ? l.good : null, action: Key2(Ico.x, 'Remove ${str(s, 'name')}', () => setState(() => split.removeAt(i)), plain: false)),
    if (adding) ...[
      Two(top: 4, Field(text: name, node: nameNode, hint: 'Name', max: 40, focus: true), Field(text: owes, hint: '₹ they owe', number: true, done: _addPerson)),
      if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Txt(wrong, size: 14, color: l.warn)),
      Pills([Btn('Cancel', () => setState(() => adding = false)), Btn('Add', _addPerson, primary: true)]),
    ] else
      Pills(top: 6, [
        Btn(split.isEmpty ? 'Split with someone' : 'Add another person', () => setState(_startSplit), icon: Ico.split),
      ]),
    if (split.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 7), child: Txt.quiet('Your part is ${r0(_total - _owed)}. Only that counts as spending.')),
  ];
}

/// The screenshot that a payment was read from, to compare. It is not kept.
class _Shared extends StatelessWidget {
  const _Shared(this.p);
  final Picked p;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Container(color: context.look.lift, height: 180, child: InteractiveViewer(maxScale: 5, child: Image.memory(p.bytes, fit: BoxFit.contain, semanticLabel: 'Picture', errorBuilder: (_, _, _) => const SizedBox())))),
  );
}

/// The photo of a receipt. It stays on the phone.
class _Receipt extends StatefulWidget {
  const _Receipt(this.e);
  final Entry e;
  @override
  State<_Receipt> createState() => _ReceiptState();
}

class _ReceiptState extends State<_Receipt> {
  String? id;
  Future<String>? picture;
  @override
  Widget build(BuildContext context) {
    final app = context.app, s = app.book.s, have = map(s, 'receipts') ?? {}, now = [widget.e.id, ?widget.e.alert?.id].where(have.containsKey).firstOrNull;
    if (now != id) {
      id = now;
      picture = now == null ? null : app.device.ask('receipt', [now]).then((v) => v as String? ?? '');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        if (picture != null)
          FutureBuilder(
            future: picture,
            builder: (_, f) => (f.data ?? '').isEmpty ? const SizedBox() : ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(base64Decode(f.data!.split(',').last), fit: BoxFit.contain, height: 320, semanticLabel: 'Receipt')),
          ),
        Pills(
          id != null
              ? [Btn('Remove photo', () => app.device.ask('dropReceipt', [id]))]
              : [Btn('Photograph receipt', () => app.device.ask('addReceipt', [widget.e.id, true]), icon: Ico.cam), Btn('Choose picture', () => app.device.ask('addReceipt', [widget.e.id, false]))],
        ),
        if (str(s, 'receiptError') == widget.e.id) Padding(padding: const EdgeInsets.only(top: 6), child: Txt('That picture could not be saved. Try again.', size: 14, color: context.look.warn)),
      ],
    );
  }
}

/// A day, picked from a calendar.
class DayField extends StatelessWidget {
  const DayField({super.key, required this.label, required this.value, required this.set, this.last, this.first = 2020});
  final String label;

  /// Can be empty, when no day is chosen yet.
  final String value;
  final String? last;
  final int first;
  final ValueChanged<String> set;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt.quiet(label),
          const SizedBox(height: 6),
          Press(
            scale: 1,
            label: value.isEmpty ? label : '$label, ${dayMonthYear(value)}',
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: DateTime.parse(value.isEmpty ? context.act.book.today : value), firstDate: DateTime(first), lastDate: last == null ? DateTime(2040) : DateTime.parse(last!));
              if (d != null) set('${d.year}-${two(d.month)}-${two(d.day)}');
            },
            child: Container(height: 50, padding: const EdgeInsets.symmetric(horizontal: 14), alignment: Alignment.centerLeft, decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(14)), child: value.isEmpty ? const Txt.quiet('Choose a day') : Txt(dayMonYear(value), lines: 1)),
          ),
        ],
      ),
    );
  }
}

/// Today, Yesterday, or the day itself.
String dayName(Book b, String d) => d == b.today
    ? 'Today'
    : d == addDays(b.today, -1)
    ? 'Yesterday'
    : d.substring(0, 4) == b.today.substring(0, 4)
    ? weekdayDay(d)
    : '${weekdayDay(d)} ${d.substring(0, 4)}';
