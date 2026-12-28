import '../app.dart';
import '../book.dart';
import '../core/transfers.dart' show canBeOwnName, isOwnName;
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'payment.dart';

/// Asks about sums that left one of your accounts and reached another one.
class OwnPairs extends StatefulWidget {
  const OwnPairs({super.key});
  @override
  State<OwnPairs> createState() => _OwnPairsState();
}

class _OwnPairsState extends State<OwnPairs> {
  bool all = false;
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, ps = b.ownPairs, shown = all ? ps : ps.take(3).toList();
    return Panel(
      title: 'Between your own accounts?',
      right: ps.length > 1 ? Link('Yes to all ${ps.length}', () => app.own([for (final p in ps) ...[p.out, p.into]], true)) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 6), child: Txt.quiet('Then it counts as neither spending nor income.')),
          for (final p in shown) ...[
            Line(
              lead: Badge(Ico.swap, l.primary),
              title: 'From ${p.out.account} to ${p.into.account}',
              wrap: true,
              detail: [dayName(b, p.out.day), if (p.out.payee.isNotEmpty) plainName(p.out.payee)].join(' · '),
              value: rs(p.out.paise),
              onTap: () => openPayment(context, p.out),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Two(top: 0, Btn('No', () => app.device.notPair(p.out.id, p.into.id), wide: true), Btn('Yes', () => app.own([p.out, p.into], true, name: _you(p)), primary: true, wide: true)),
            ),
          ],
          if (ps.length > shown.length) Link('Show ${ps.length - shown.length} more', () => setState(() => all = true), middle: true),
        ],
      ),
    );
  }
}

/// Your name, when both sides of a transfer have it.
String _you(({Entry out, Entry into}) p) => canBeOwnName(p.out.payee) && isOwnName(p.into.payee, [p.out.payee]) ? p.out.payee : '';

/// Your names and UPI IDs, by which payments to yourself are recognised.
class OwnNames extends StatefulWidget {
  const OwnNames({super.key});
  @override
  State<OwnNames> createState() => _OwnNamesState();
}

class _OwnNamesState extends State<OwnNames> {
  bool adding = false, wrong = false;
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, names = app.book.ownNames;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Txt.quiet('Money you send to yourself is left out of spending and income. Add your name as your bank writes it, or your UPI ID.'),
        for (final n in names) Fact(n, '', action: Key2(Ico.x, 'Remove $n', () => app.device.own(const [], false, name: n), plain: false)),
        const SizedBox(height: 10),
        if (adding)
          OneLineForm(
            hint: 'Your name or UPI ID',
            ok: 'Add',
            back: () => setState(() => adding = wrong = false),
            done: (v) async {
              if (!canBeOwnName(v)) {
                setState(() => wrong = true);
                return false;
              }
              setState(() => adding = wrong = false);
              await app.own(const [], true, name: v);
              return true;
            },
          )
        else
          Pills(top: 0, [Btn('Add a name', () => setState(() => adding = true), icon: Ico.plus)]),
        if (wrong) Padding(padding: const EdgeInsets.only(top: 6), child: Txt('Use a name, or a UPI ID without a phone number in it.', size: 14, color: l.warn)),
      ],
    );
  }
}
