import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../core/ledger.dart' show keyOf;
import '../core/typed.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'payment.dart';
import 'sheet.dart';

/// Adds a payment from one line, such as "250 lunch". The widget and the Quick Settings tile open it.
Future<void> openQuick(BuildContext context) => openSheet(context, (_) => const [_Quick()]);

/// What you chose for a payee before, or else what the words point to.
String likelyCategory(Book b, String payee) {
  final k = keyOf(payee);
  return k.isEmpty ? '' : b.all.where((e) => e.out && e.category.isNotEmpty && e.category != loose && keyOf(e.payee) == k).firstOrNull?.category ?? categoryOfWords(payee);
}

class _Quick extends StatefulWidget {
  const _Quick();
  @override
  State<_Quick> createState() => _QuickState();
}

class _QuickState extends State<_Quick> {
  final text = TextEditingController(), node = FocusNode();
  bool saving = false;
  @override
  void dispose() {
    text.dispose();
    node.dispose();
    super.dispose();
  }

  Draft get _draft {
    final b = context.act.book, d = typed(text.text, b.accounts, b.today), c = likelyCategory(b, d.payee);
    return Draft(paise: d.paise, payee: d.payee, category: c, account: d.account.isEmpty ? 'Cash' : d.account, day: d.day);
  }

  Future<void> _save() async {
    final app = context.act, d = _draft, nav = Navigator.of(context);
    if (saving || d.paise <= 0) return node.requestFocus();
    saving = true;
    final now = DateTime.now(), day = DateTime.parse(d.day);
    final ok = await app.device.add({'amount': plain(d.paise / 100), 'payee': d.payee, 'category': d.category, 'account': d.account, if (d.day != app.book.today) 'at': DateTime(day.year, day.month, day.day, now.hour, now.minute).millisecondsSinceEpoch});
    saving = false;
    if (!ok) return;
    nav.pop();
    final s = app.book.safe;
    app.tell('${rs(d.paise)}${d.payee.isEmpty ? '' : ' for ${d.payee}'} added${s == null ? '' : '. ${r0(s.now)} left for today'}');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look, b = context.app.book, d = _draft;
    final (icon, color) = l.signFor(d.category);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('Add a payment', above: 'Type it in one line'),
        const SizedBox(height: 14),
        Field(text: text, node: node, hint: '250 lunch', big: true, focus: true, max: 80, changed: (_) => setState(() {}), done: _save),
        const SizedBox(height: 14),
        Row(
          children: [
            Badge(icon, color),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(d.paise > 0 ? rs(d.paise) : 'Start with the amount', weight: 550), Txt.quiet([d.category.isEmpty ? 'No category yet' : shortName(d.category), d.account, dayName(b, d.day)].join(' · '))])),
            if (d.account != 'Cash') BankMark(d.account, size: 30),
          ],
        ),
        const Note('You can also say what you paid with and when: 250 lunch kotak yesterday.', inset: 4),
        Two(
          Btn('More details', () {
            final nav = Navigator.of(context), host = nav.context;
            nav.pop();
            openPayment(host, null, draft: d);
          }, wide: true),
          Btn('Add', d.paise > 0 ? _save : null, primary: true, wide: true),
        ),
      ],
    );
  }
}
