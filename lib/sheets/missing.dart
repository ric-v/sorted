import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../core/ledger.dart' show keyOf;
import '../core/missing.dart';
import '../core/typed.dart';
import '../icons.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'payment.dart';
import 'sheet.dart';
import 'statements.dart' show openStatements;

// Payments that no alert told about, found by the balances that banks state.

/// What a gap is called: "₹240 from Kotak is not listed".
String gapTitle(Gap g) => g.out ? '${rs(g.paise)} from ${g.account} is not listed' : '${rs(g.paise)} into ${g.account} is not listed';

/// The line on Today and in Money. Gaps of more than two weeks ago stay in the list only.
Widget? gapLine(BuildContext context) {
  final b = context.app.book, l = context.look, all = [for (final g in b.gaps) if (b.now - g.to < 14 * dayMs) g];
  if (all.isEmpty) return null;
  final g = all.first, more = b.gaps.length - 1;
  return Line(lead: Badge(Ico.search, l.warn), title: gapTitle(g), detail: more > 0 ? 'And $more more like it' : 'Fill it in with a tap', onTap: () => more > 0 ? openGaps(context) : openGap(context, g));
}

String _span(Book b, Gap g) {
  final a = dayAt(g.from), z = dayAt(g.to);
  return a == z ? '${dayName(b, a)}, ${clockAt(g.from)} to ${clockAt(g.to)}' : '${dayMon(a)} to ${dayMon(z)}';
}

/// All that is missing, by account.
void openGaps(BuildContext context) => openSheet(context, (c) {
  final app = c.app, b = app.book, l = c.look;
  return [
    SheetTop(b.gaps.isEmpty ? 'Nothing is missing' : 'Not listed yet', above: 'By the balances your banks state'),
    Panel(
      child: b.gaps.isEmpty
          ? const Nothing(Ico.ok, 'All filled in', 'The payments here explain every balance.')
          : Column(children: [for (final g in b.gaps.take(30)) Line(lead: BankMark(g.account, size: 38), title: g.account, detail: _span(b, g), value: rs(g.paise, g.out ? '' : '+'), valueColor: g.out ? null : l.good, onTap: () => openGap(c, g))]),
    ),
    if (b.gaps.length > 2) ...[
      const Note('A statement fills in everything up to its last day.', inset: 4),
      Pills([
        Btn('Add a statement', () => openStatements(c), primary: true),
        Btn('Leave them all', () async {
          final keys = [for (final g in b.gaps) g.key];
          for (final k in keys) {
            await app.device.leaveGap(k);
          }
          app.tell('${many(keys.length, 'gap')} put aside', () async {
            for (final k in keys) {
              await app.device.leaveGap(k, false);
            }
          });
          if (c.mounted) Navigator.pop(c);
        }),
      ]),
    ],
  ];
});

typedef Guess = ({String payee, String category, int count});

/// Who it may have been: places that cost the same before, then for a small sum the ones you pay most.
List<Guess> likelyPayees(Book b, Gap g) {
  final same = <String, List<Entry>>{}, often = <String, List<Entry>>{}, from = addDays(b.today, -120);
  for (final e in b.all) {
    if (e.day.compareTo(from) < 0) break;
    if (e.out != g.out || !e.isOk || e.payee.isEmpty || e.isOwn || g.out && !e.counts) continue;
    if (e.paise == g.paise) (same[keyOf(e.payee)] ??= []).add(e);
    if (e.paise <= 50000) (often[keyOf(e.payee)] ??= []).add(e);
  }
  final out = <String, Guess>{};
  for (final m in [same, if (g.out && g.paise <= 50000) often]) {
    for (final l in sorted(m.values, (a, b) => b.length - a.length)) {
      if (out.length == 4) break;
      if (identical(m, often) && l.length < 3) continue;
      out.putIfAbsent(keyOf(l.first.payee), () => (payee: l.first.payee, category: l.first.category, count: l.length));
    }
  }
  return out.values.toList();
}

void openGap(BuildContext context, Gap g) => openSheet(context, (c) {
  final app = c.app, b = app.book, l = c.look, now = b.gaps.where((x) => x.key == g.key).firstOrNull;
  if (now == null) return [const SheetTop('That is filled in'), const SizedBox(height: 14), Btn('Done', () => Navigator.pop(c), primary: true, wide: true)];
  final at = now.to - 1000, who = likelyPayees(b, now);
  Future<void> add(String payee, String category) async {
    Navigator.pop(c);
    final before = {for (final e in b.all) e.id};
    if (!await app.device.add({'amount': plain(now.paise / 100), 'payee': payee, 'category': category, 'account': now.account, 'out': now.out, 'at': at, 'exact': true, 'since': now.from})) return;
    final e = app.book.all.where((e) => !before.contains(e.id)).firstOrNull;
    app.tell('${rs(now.paise)} ${now.out ? 'to' : 'from'} $payee added', e == null ? null : () async => app.device.edit(e.id, {'status': 'ignored'}));
  }

  Line pick(String payee, String category, String detail) => Line(lead: Badge(l.signFor(category).$1, l.signFor(category).$2), title: plainName(payee), detail: detail, arrow: false, onTap: () => add(payee, category));
  return [
    SheetTop(gapTitle(now), above: _span(b, now), lead: BankMark(now.account, size: 46)),
    const SizedBox(height: 10),
    Txt(now.out ? 'The balance fell by this much more than the payments here.' : 'The balance is this much higher than the payments here say.', size: 15),
    if (who.isNotEmpty || !now.out)
      Panel(
        title: 'Was it one of these?',
        child: Column(
          children: [
            for (final x in who) pick(x.payee, x.category, shortName(x.category)),
            if (!now.out) ...[if (!who.any((x) => x.payee == 'Interest')) pick('Interest', 'Interest', 'From the bank'), pick('Money back', 'Other money in', 'A refund or cashback')],
          ],
        ),
      ),
    Two(
      Btn('Leave it', () {
        app.device.leaveGap(now.key);
        app.tell('Put aside', () => app.device.leaveGap(now.key, false));
        Navigator.pop(c);
      }, wide: true),
      Btn(now.out && who.isNotEmpty ? 'Something else' : 'Type it in', () {
        final nav = Navigator.of(c), host = nav.context;
        nav.pop();
        openPayment(host, null, draft: Draft(paise: now.paise, account: now.account, day: dayAt(at), at: at, since: now.from, out: now.out));
      }, primary: true, wide: true),
    ),
    Note(now.out ? 'Some messages of your bank say what is left in the account. Sorted adds up the payments between two of them. A small payment without an SMS or a bank charge is the usual reason. If it was several payments, add one and the rest stays here.' : 'Some messages of your bank say what is left in the account. Sorted adds up the payments between two of them. It can also mean that a payment is here twice.', line: 'How Sorted knows', inset: 4),
  ];
});
