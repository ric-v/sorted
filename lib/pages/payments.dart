import '../app.dart';
import '../book.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../search.dart';
import '../sheets/payment.dart';
import '../ui.dart';
import '../words.dart';
import 'home.dart' show Means, MonthBars;

const _shows = [
  ('def', 'All but transfers'),
  ('spending', 'Spending'),
  ('oneOff', 'One-offs'),
  ('moneyIn', 'Money in'),
  ('investing', 'Investments'),
  ('family', 'Family'),
  ('transfer', 'Transfers'),
  ('all', 'Everything'),
];

/// Every payment, with filters. A long list is drawn as it is scrolled.
class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key, required this.scroll, required this.pad});
  final ScrollController scroll;
  final EdgeInsets pad;
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, f = app.filter, search = f.words.isEmpty ? null : Search(f.words, b.today);
    final base = b.all
        .where(
          (e) =>
              (f.show == 'all' || (f.show == 'def' ? e.group != Group.transfer : e.group.name == f.show)) &&
              (f.account.isEmpty || (f.account.startsWith('*') ? Means.of(e).name == f.account.substring(1) : e.account == f.account)) &&
              (f.category.isEmpty || e.category == f.category) &&
              (f.tag.isEmpty || e.tagList.contains(f.tag)) &&
              (search == null || search.fits(e)),
        )
        .toList();
    final es = f.month.isEmpty ? base : base.where((e) => e.day.startsWith(f.month)).toList(), ok = es.where((e) => e.isOk), spent = es.where((e) => e.counts).toList();
    final got = ok.where((e) => !e.out && const [Group.moneyIn, Group.investing, Group.family].contains(e.group)), out = ok.where((e) => e.out), into = ok.where((e) => !e.out);
    final line = f.tag.isNotEmpty
        ? '${r0(total(ok.where((e) => e.group != Group.transfer)))} spent on #${f.tag}'
        : const ['oneOff', 'investing', 'family', 'transfer'].contains(f.show)
        ? '${r0(total(out))} out · ${r0(-total(into))} in'
        : f.show == 'moneyIn'
        ? '${r0(-total(ok))} in'
        : '${r0(total(spent))} spent${got.isEmpty ? '' : ' · ${r0(-total(got))} in'}';
    final mix = f.category.isEmpty && f.words.isEmpty && f.tag.isEmpty && const ['def', 'spending'].contains(f.show) ? Book.byCategory(spent) : const <(String, int)>[], months = Book.byMonth(base);
    final chart = (f.category.isNotEmpty || f.words.isNotEmpty || f.account.isNotEmpty) && b.usualMonths.length > 1 && b.usualMonths.any((m) => (months[m] ?? 0) > 0);
    final accounts = {for (final e in b.all) e.account}, means = {for (final e in b.all) Means.of(e)};
    Widget remove(String text, Filter to) => Pill(text, () => app.setFilter(to), on: true, trail: Ico.x);
    final top = [
      const Heading('Payments'),
      Pills([
        if (f.words.isNotEmpty) remove('“${f.words}”', f.copy(words: '')),
        if (f.category.isNotEmpty) remove(categoryName(f.category), f.copy(category: '')),
        Choose(label: 'Month', value: f.month, options: [('', 'All months'), for (final m in {for (final e in b.all) e.day.substring(0, 7)}) (m, monthYear(m))], set: (v) => app.setFilter(f.copy(month: v))),
        Choose(label: 'Show', value: f.show, start: 'def', options: _shows, set: (v) => app.setFilter(f.copy(show: v))),
        Choose(
          label: 'Account',
          value: f.account,
          options: [
            ('', 'All accounts'),
            for (final m in Means.values) if (means.contains(m) || f.account == '*${m.name}') ('*${m.name}', m.choice),
            for (final a in b.accounts) if (accounts.contains(a) && a != 'Cash') (a, a),
            if (f.account.isNotEmpty && !f.account.startsWith('*') && !b.accounts.contains(f.account)) (f.account, f.account),
          ],
          set: (v) => app.setFilter(f.copy(account: v)),
        ),
        if (b.allTags.isNotEmpty) Choose(label: 'Tag', value: f.tag, options: [('', 'All tags'), for (final t in b.allTags) (t, '#$t')], set: (v) => app.setFilter(f.copy(tag: v, show: v.isEmpty ? null : 'all'))),
      ]),
      Padding(padding: const EdgeInsets.fromLTRB(2, 14, 2, 0), child: Txt('${number(es.length)} ${es.length == 1 ? 'payment' : 'payments'} · $line', color: l.quiet)),
      if (mix.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 12, 2, 0),
          child: Strip([for (final (c, v) in mix.take(4)) (shortName(c), l.of(c), v), ('Other', l.hue('grey'), mix.skip(4).fold(0, (t, x) => t + x.$2))]),
        ),
      if (chart)
        Panel(
          title: f.category.isNotEmpty ? categoryName(f.category) : f.words.isNotEmpty ? '“${f.words}”' : f.account.startsWith('*') ? Means.values.byName(f.account.substring(1)).title : f.account,
          right: const Txt.quiet('by month'),
          pad: true,
          child: MonthBars(months, f.month, (m) => app.setFilter(f.copy(month: f.month == m ? '' : m))),
        ),
      if (es.isEmpty) const Panel(child: Nothing(Ico.search, 'Nothing matches', 'Try another word or filter.')),
    ];
    final days = <String, List<Entry>>{};
    for (final e in es) {
      (days[e.day] ??= []).add(e);
    }
    final list = days.entries.toList();
    return CustomScrollView(
      controller: scroll,
      slivers: [
        SliverPadding(padding: pad.copyWith(bottom: 0), sliver: SliverList.list(children: top)),
        SliverPadding(
          padding: pad.copyWith(top: 0),
          sliver: SliverList.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final MapEntry(key: d, value: v) = list[i];
              final s = total(v.where((e) => e.counts));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Label(dayName(b, d), right: s != 0 ? r0(s) : null),
                  Panel(top: 0, child: Column(children: [for (final e in v) PaymentLine(e)])),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
