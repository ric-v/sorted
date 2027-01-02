import '../app.dart';
import '../book.dart';
import '../core/report.dart';
import '../look.dart';
import '../marks.dart';
import '../parts.dart';
import '../say.dart';
import '../ui.dart';
import '../words.dart';
import 'payment.dart' show DayField;
import 'sheet.dart';

/// Puts right what was read wrong from a message, and offers to tell the makers.
void openWrong(BuildContext context, Entry e) => openSheet(context, (_) => [_WrongReading(e, context)]);

class _WrongReading extends StatefulWidget {
  const _WrongReading(this.e, this.page);
  final Entry e;

  /// What is below this sheet, to open the report on.
  final BuildContext page;
  @override
  State<_WrongReading> createState() => _WrongReadingState();
}

class _WrongReadingState extends State<_WrongReading> {
  Entry get e => widget.e;
  final wrong = <Wrong>{};
  late final amount = TextEditingController(text: numberText(e.paise / 100)), payee = TextEditingController(text: e.payee);
  late String account = e.account, day = e.day;
  late bool out = e.out;
  @override
  void dispose() {
    amount.dispose();
    payee.dispose();
    super.dispose();
  }

  Future<bool> _fix() {
    final v = amountOf(amount.text) ?? 0, t = DateTime.fromMillisecondsSinceEpoch(e.at), d = DateTime.parse(day);
    return context.act.device.edit(e.id, {
      'fix': true,
      if (wrong.contains(Wrong.amount) && v > 0) 'paise': (v * 100).round(),
      if (wrong.contains(Wrong.payee)) 'payee': payee.text.trim(),
      if (wrong.contains(Wrong.account)) 'account': account,
      if (wrong.contains(Wrong.date) && day != e.day) 'at': DateTime(d.year, d.month, d.day, t.hour, t.minute).millisecondsSinceEpoch,
      if (wrong.contains(Wrong.way)) 'out': out,
      if (wrong.contains(Wrong.none)) 'status': 'ignored',
    });
  }

  Future<void> _done({required bool report}) async {
    final nav = Navigator.of(context), app = context.act;
    if (!await _fix()) return;
    nav.pop();
    if (report) {
      if (widget.page.mounted) _openReport(widget.page, e, {...wrong});
    } else {
      app.tell('Put right');
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, none = wrong.contains(Wrong.none);
    final fields = <Widget>[
      if (!none) ...[
        if (wrong.contains(Wrong.amount)) Field(label: 'Amount', text: amount, number: true),
        if (wrong.contains(Wrong.payee)) Field(label: e.out ? 'Paid to' : 'From', text: payee, max: 80),
        if (wrong.contains(Wrong.account)) ChooseField(label: e.out ? 'Paid with' : 'Into', value: account, options: [if (account.isNotEmpty && !b.accounts.contains(account)) account, ...b.accounts], lead: (a) => BankMark(a, size: 26), set: (v) => setState(() => account = v)),
        if (wrong.contains(Wrong.date)) DayField(label: 'Day', value: day, last: b.today, set: (d) => setState(() => day = d)),
        if (wrong.contains(Wrong.way)) Pills([Pill('Money went out', () => setState(() => out = true), on: out), Pill('Money came in', () => setState(() => out = false), on: !out)]),
      ] else
        const Padding(padding: EdgeInsets.only(top: 8), child: Txt('It is taken out of your payments.')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop('What did Sorted read wrong?', above: '${rs(e.paise)}${e.payee.isEmpty ? '' : e.out ? ' to ${e.payee}' : ' from ${e.payee}'}'),
        const Padding(padding: EdgeInsets.only(top: 8), child: Txt.quiet('Tap all that are wrong.')),
        Pills([for (final w in Wrong.values) Pill(w == Wrong.payee && !e.out ? 'Who it came from' : w.text, () => setState(() => wrong.contains(w) ? wrong.remove(w) : wrong.add(w)), on: wrong.contains(w))]),
        if (wrong.isNotEmpty) Panel(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Txt.quiet('Put it right here. This changes only your own list.'), ...fields])),
        Padding(padding: const EdgeInsets.fromLTRB(6, 14, 6, 0), child: Txt('You can also tell the makers, so that it is read right for everyone. You see first what is sent.', size: 15, color: l.text2)),
        Two(Btn('Only fix it', wrong.isEmpty ? null : () => _done(report: false), wide: true), Btn('See the report', wrong.isEmpty ? null : () => _done(report: true), primary: true, wide: true)),
      ],
    );
  }
}

void _openReport(BuildContext context, Entry e, Set<Wrong> wrong) => openSheet(context, (_) => [_Report(e, wrong)]);

/// Exactly what would be sent, with each word to tap.
class _Report extends StatefulWidget {
  const _Report(this.e, this.wrong);
  final Entry e;
  final Set<Wrong> wrong;
  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  late final pieces = covered(widget.e.text);
  final hidden = <int>{};
  bool failed = false;
  String _shown(int i) => hidden.contains(i) ? '***' : pieces[i].text;

  Future<void> _go() async {
    final nav = Navigator.of(context), at = issueFor(message: [for (var i = 0; i < pieces.length; i++) _shown(i)].join(), sender: widget.e.by, wrong: widget.wrong, app: 'Sorted $appVersion, $language');
    if (await context.act.device.ask('openWeb', [at]) == true) return nav.pop();
    if (mounted) setState(() => failed = true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTop('This is all that is sent', above: 'Report'),
        Panel(
          pad: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Txt.quiet('The bank’s message'),
              const SizedBox(height: 6),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final (i, p) in pieces.indexed)
                    p.word
                        ? Press(
                            onTap: () => setState(() => hidden.contains(i) ? hidden.remove(i) : hidden.add(i)),
                            scale: 1,
                            radius: 6,
                            firm: false,
                            child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(_shown(i), style: type(16, color: hidden.contains(i) || p.text.toLowerCase() == 'abcdef' ? l.warn : l.text))),
                          )
                        : Text(p.text, style: type(16, color: p.text.startsWith('0') ? l.warn : l.text)),
                ],
              ),
            ],
          ),
        ),
        Panel(
          pad: true,
          child: Facts([
            Fact('Sender', widget.e.by.isEmpty ? 'not known' : widget.e.by),
            for (final w in Wrong.values) if (widget.wrong.contains(w)) Fact(w == Wrong.values.firstWhere(widget.wrong.contains) ? 'Wrong' : '', w.text),
            Fact('App', '$appVersion, ${languages[language]!.$1}'),
          ]),
        ),
        const Padding(padding: EdgeInsets.fromLTRB(6, 12, 6, 0), child: Txt('Amounts, names, dates and numbers are replaced. Tap a word to cover it too.', size: 15)),
        const Padding(padding: EdgeInsets.fromLTRB(6, 8, 6, 0), child: Txt.quiet('It opens on GitHub, where everyone can read it. You need an account there, and nothing is sent until you press Create.')),
        if (failed) Padding(padding: const EdgeInsets.fromLTRB(6, 8, 6, 0), child: Txt('No browser opened. Try again later.', size: 14, color: l.warn)),
        Two(Btn('Cancel', () => Navigator.pop(context), wide: true), Btn('Open GitHub', _go, primary: true, wide: true)),
      ],
    );
  }
}
