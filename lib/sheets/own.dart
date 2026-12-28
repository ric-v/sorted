import '../app.dart';
import '../book.dart';
import '../core/banks.dart' show banks;
import '../core/json.dart';
import '../core/ledger.dart' show newId;
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../suggest.dart';
import '../ui.dart';
import '../words.dart';
import 'payment.dart' show CategoryPicker;
import 'sheet.dart';
import 'statements.dart';

// Everything you can type in about yourself, so that nobody needs a prepared finance.json: accounts, limits, loans, things you own and categories.

/// The first thing someone new sees.
class Welcome extends StatelessWidget {
  const Welcome({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.app, d = app.device;
    return Panel(
      pad: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Txt('Welcome to Sorted', size: 21, weight: 600),
          const SizedBox(height: 6),
          Txt.quiet('${d.captures ? 'It finds your payments in bank alerts and sorts them. ' : 'It sorts your payments and plans your month. '}Everything stays in one file that you own.', size: 15),
          Pills([
            Btn('Set it up', () => app.setGuide(Stage.start), primary: true),
            Btn('Start with a statement', () => openStatements(context)),
            Btn('I already use Sorted', () => app.setGuide(Stage.restore)),
          ]),
          Note('A bank or credit card statement brings your past payments in at once. You can also add statements later. ${d.captures ? '$severalFiles ' : ''}', line: 'Which one to choose'),
        ],
      ),
    );
  }
}

/// A sheet with fields and a Save button. [save] says what is wrong, or null when it is done.
class _Form extends StatefulWidget {
  const _Form({required this.title, required this.fields, required this.save, this.above = '', this.note = '', this.remove, this.more});
  final String title, above, note;
  final List<({String label, String value, String hint, bool number})> fields;
  final Future<String?> Function(List<String>) save;
  final VoidCallback? remove;
  final Widget? more;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late final text = [for (final f in widget.fields) TextEditingController(text: f.value)];
  String wrong = '';
  @override
  void dispose() {
    for (final t in text) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final nav = Navigator.of(context), w = await widget.save([for (final t in text) t.text.trim()]);
    if (w == null) {
      nav.pop();
    } else if (mounted) {
      setState(() => wrong = w);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetTop(widget.title, above: widget.above),
      ?widget.more,
      for (final (i, f) in widget.fields.indexed) Field(label: f.label, text: text[i], hint: f.hint, number: f.number, max: 60),
      if (widget.note.isNotEmpty) Note(widget.note, inset: 4),
      if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: context.look.warn)),
      Two(
        widget.remove == null
            ? Btn('Cancel', () => Navigator.pop(context), wide: true)
            : Btn('Remove', () {
                widget.remove!();
                Navigator.pop(context);
              }, wide: true),
        Btn('Save', _save, primary: true, wide: true),
      ),
    ],
  );
}

({String label, String value, String hint, bool number}) _f(String label, String value, {String hint = '', bool number = false}) => (label: label, value: value, hint: hint, number: number);

/// The list a choice holds, with one item changed, added or removed.
List<Json> _with(dynamic list, Json x, {bool gone = false}) {
  final l = [for (final y in list is List ? list : const []) if (y is Map) y.cast<String, dynamic>()], at = l.indexWhere((y) => y['id'] == x['id']);
  if (at >= 0) {
    gone ? l.removeAt(at) : l[at] = x;
  } else if (!gone) {
    l.add(x);
  }
  return l;
}

const _full = 'That could not be saved. Try again, with shorter names.';

// ---- Loans ----

/// Adds a loan, or changes one that was typed in here.
void openLoan(BuildContext context, [Json? loan]) => openSheet(context, (c) {
  final d = c.act.device, b = c.act.book, list = b.pref('loans');
  String had(String k) => loan == null || loan[k] == null ? '' : numberText(real(loan, k));
  return [
    _Form(
      title: loan == null ? 'Add a loan' : str(loan, 'name'),
      above: loan == null ? 'Car, home, education or personal' : 'Your loan',
      fields: [
        _f('Name', str(loan, 'name'), hint: 'Home loan'),
        _f('Left to pay today', loan == null ? '' : numberText(b.loans.where((x) => Book.loanId(x.loan) == Book.loanId(loan)).firstOrNull?.balance.roundToDouble() ?? 0), hint: '₹0', number: true),
        _f('Amount you borrowed', had('original_amount'), hint: '₹0', number: true),
        _f('EMI', had('emi'), hint: '₹0', number: true),
        _f('Day of the month the EMI goes out', loan == null ? '' : '${whole(loan, 'emi_day', 1)}', hint: '5', number: true),
        _f('Interest rate, in % a year', loan == null ? '' : numberText(double.parse((real(loan, 'yearly_rate') * 100).toStringAsFixed(2))), hint: '8.5', number: true),
      ],
      note: 'Your bank’s app or loan statement shows these.',
      remove: loan == null ? null : () => d.pref('loans', _with(list, loan, gone: true)),
      save: (v) async {
        final [left, took, emi, day, rate] = [for (final x in v.skip(1)) amountOf(x)];
        if (v[0].isEmpty || left == null || left <= 0 || emi == null || emi <= 0) return 'Fill in a name, what is left and the EMI.';
        if (day == null || day < 1 || day > 31 || day != day.roundToDouble()) return 'The EMI day is a number from 1 to 31.';
        if (rate == null || rate > 60) return 'Enter the rate, such as 8.5.';
        final was = took ?? left;
        final x = <String, dynamic>{'id': loan?['id'] ?? newId(), 'name': v[0], 'original_amount': plain(was < left ? left : was), 'balance': plain(left), 'balance_as_of': b.today, 'yearly_rate': rate / 100, 'emi': plain(emi), 'emi_day': day.round()};
        return await d.pref('loans', _with(list, x)) ? null : _full;
      },
    ),
  ];
});

// ---- Shared costs ----

/// Someone who pays you a fixed sum each month, such as a flatmate for the rent.
void openShare(BuildContext context, [Json? share]) => openSheet(context, (c) {
  final d = c.act.device, list = c.act.book.pref('shares');
  return [
    _Form(
      title: share == null ? 'Who shares a cost?' : str(share, 'name'),
      above: 'Such as a flatmate for the rent',
      fields: [_f('Name, as your bank shows it', str(share, 'name'), hint: 'Asha'), _f('Pays you each month', share == null ? '' : numberText(real(share, 'amount')), hint: '₹0', number: true)],
      note: 'It is added to what you can spend. The app shows when the money has arrived.',
      remove: share == null ? null : () => d.pref('shares', _with(list, share, gone: true)),
      save: (v) async {
        final w = amountOf(v[1]);
        if (v[0].isEmpty || w == null || w <= 0) return 'Fill in a name and an amount.';
        return await d.pref('shares', _with(list, {'id': share?['id'] ?? newId(), 'name': v[0], 'amount': plain(w), 'monthly': true})) ? null : _full;
      },
    ),
  ];
});

// ---- What you owe ----

/// Notes your share of a bill that someone else paid.
void openOwing(BuildContext context, [Json? x]) => openSheet(context, (c) {
  final d = c.act.device, b = c.act.book;
  return [
    _Form(
      title: x == null ? 'Who do you owe?' : str(x, 'name'),
      above: 'For a bill they paid',
      fields: [
        _f('Name', str(x, 'name'), hint: 'Asha'),
        _f('Your share', x == null ? '' : numberText(real(x, 'amount')), hint: '₹0', number: true),
        _f('What for', str(x, 'note'), hint: 'Dinner'),
        _f('Their UPI ID, if you know it', str(x, 'upi'), hint: 'asha@bank'),
      ],
      note: 'It counts as spending when you pay it, not before.',
      remove: x == null ? null : () => d.pref(str(x, 'id'), null),
      save: (v) async {
        final w = amountOf(v[1]);
        if (v[0].isEmpty || w == null || w <= 0) return 'Fill in a name and an amount.';
        if (v[3].isNotEmpty && !isUpiId(v[3])) return notUpiId;
        return await d.pref(x == null ? 'owe:${newId()}' : str(x, 'id'), {'name': v[0], 'amount': plain(w), 'note': v[2], 'upi': v[3], 'day': x == null ? b.today : str(x, 'day')}) ? null : _full;
      },
    ),
  ];
});

const notUpiId = 'A UPI ID looks like asha@bank.';
bool isUpiId(String s) => RegExp(r'^[A-Za-z0-9._-]{2,}@[A-Za-z][A-Za-z0-9.]+$').hasMatch(s);

// ---- Budget limits ----

/// Sets a monthly limit for a category that has none yet.
void openLimit(BuildContext context) => openSheet(context, (c) {
  final app = c.act;
  return [_Limit(limited(app.book), usualCosts(app.book), (n, v) => app.device.limit({'category': n, 'limit': plain(v / 100), 'now': 0}))];
});

/// The same for a list that is not saved yet: [has] are the categories in it. With [old] it changes that one, or takes it off.
void openDraftLimit(BuildContext context, Set<String> has, void Function(Limit) done, {Limit? old, VoidCallback? remove}) => openSheet(context, (c) {
  final usual = usualCosts(c.act.book);
  return [
    _Limit(has, usual, (n, v) async {
      done((category: n, usual: usual[n] ?? 0, limit: v));
      return true;
    }, old: old, remove: remove),
  ];
});

class _Limit extends StatefulWidget {
  const _Limit(this.has, this.usual, this.done, {this.old, this.remove});
  final Set<String> has;
  final Map<String, int> usual;
  final Future<bool> Function(String category, int paise) done;
  final Limit? old;
  final VoidCallback? remove;
  @override
  State<_Limit> createState() => _LimitState();
}

class _LimitState extends State<_Limit> {
  late String category = widget.old?.category ?? '';
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, old = widget.old, usual = widget.usual[category] ?? 0;
    return _Form(
      title: old == null ? 'Add a limit' : categoryName(category),
      above: old == null ? 'For each month' : 'Monthly limit',
      remove: widget.remove,
      more: old != null ? null : Padding(padding: const EdgeInsets.only(top: 14), child: CategoryPicker(options: [for (final c in b.spendingCategories) if (!widget.has.contains(c)) c], value: category, pick: (c) => setState(() => category = c))),
      fields: [_f(usual > 0 ? 'Monthly limit, usually ${r0(usual)}' : 'Monthly limit', old == null ? '' : numberText(old.limit / 100), hint: '₹0', number: true)],
      save: (v) async {
        final w = amountOf(v[0]);
        if (category.isEmpty || w == null || w <= 0) return 'Pick a category and enter an amount.';
        return await widget.done(category, (w * 100).round()) ? null : _full;
      },
    );
  }
}

// ---- Accounts and cards ----

/// Your banks and cards, so that they can be picked before the first alert arrives.
void openAccounts(BuildContext context) => openSheet(context, (_) => const [_Accounts()]);

class _Accounts extends StatefulWidget {
  const _Accounts();
  @override
  State<_Accounts> createState() => _AccountsState();
}

class _AccountsState extends State<_Accounts> {
  final text = TextEditingController();
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetTop('Your banks and cards', above: 'Tap the ones you use'),
      const SizedBox(height: 14),
      BankPicker(mine: context.app.book.myAccounts, set: (l) => context.act.device.pref('accounts', l)),
      const Note('A name with “card” in it counts as a credit card. Banks also add themselves when their first alert arrives.', line: 'Good to know', inset: 4),
      const SizedBox(height: 14),
      Btn('Done', () => Navigator.pop(context), primary: true, wide: true),
    ],
  );
}

/// The banks and cards to tap on. [first] come before the others.
class BankPicker extends StatefulWidget {
  const BankPicker({super.key, required this.mine, required this.set, this.first = const []});
  final List<String> mine, first;
  final ValueChanged<List<String>> set;
  @override
  State<BankPicker> createState() => _BankPickerState();
}

class _BankPickerState extends State<BankPicker> {
  final text = TextEditingController();
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = text.text.trim().toLowerCase(), mine = widget.mine, file = {for (final a in context.app.book.section('accounts')) str(a, 'name')};
    final all = {...widget.first, ...mine, for (final x in banks) ...[x.name, x.card]}, shown = [for (final a in all) if (!file.contains(a) || mine.contains(a)) if (t.isEmpty ? mine.contains(a) || widget.first.contains(a) || _common.contains(a) : a.toLowerCase().contains(t)) a];
    void set(String a) => widget.set(mine.contains(a) ? ([...mine]..remove(a)) : [...mine, a]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Field(text: text, hint: 'Find a bank, or type a name of your own', changed: (_) => setState(() {}), max: 40),
        Pills([
          for (final a in shown) Pill(a, () => set(a), on: mine.contains(a), lead: BankMark(a, size: 28)),
          if (t.length > 1 && !all.any((a) => a.toLowerCase() == t)) Pill('Add “${text.text.trim()}”', () {
            set(text.text.trim());
            text.clear();
          }, icon: Ico.plus),
        ]),
      ],
    );
  }
}

const _common = {'SBI', 'HDFC Bank', 'ICICI Bank', 'Axis Bank', 'Kotak', 'PNB', 'Bank of Baroda', 'Canara Bank', 'Union Bank', 'IDFC Bank', 'IndusInd Bank', 'Yes Bank', 'HDFC card', 'ICICI card', 'SBI card', 'Axis card'};
