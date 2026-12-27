import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../pages/home.dart' show DayGrid;
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'others.dart';
import 'sheet.dart';

/// Picks the month to show. With [days] you can also go straight to a day.
void openMonthPicker(BuildContext context, {bool days = false}) => openSheet(context, (_) => [_When(days, context)]);

class _When extends StatefulWidget {
  const _When(this.days, this.page);
  final bool days;

  /// The page underneath, which opens the day once this sheet is gone.
  final BuildContext page;
  @override
  State<_When> createState() => _WhenState();
}

class _WhenState extends State<_When> {
  late String month = context.act.month;
  bool byDay = false;

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, first = b.all.isEmpty ? b.thisMonth : b.all.last.day.substring(0, 7), last = b.thisMonth, year = int.parse(month.substring(0, 4));
    final from = byDay ? first : first.substring(0, 4), to = byDay ? last : last.substring(0, 4), at = byDay ? month : '$year', by = byDay ? const <String, int>{} : Book.byMonth(b.all);
    void go(int n) => setState(() => month = addMonth(month, byDay ? n : 12 * n));
    void show(String m) {
      Navigator.pop(context);
      app.showMonth(m);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(widget.days ? 'Go to a month or day' : 'Go to a month'),
        if (widget.days) Pills([Pill('Month', () => setState(() => byDay = false), on: !byDay), Pill('Day', () => setState(() => byDay = true), on: byDay)]),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Key2(Ico.left, byDay ? 'Month before' : 'Year before', at.compareTo(from) <= 0 ? null : () => go(-1)),
            SizedBox(width: 166, child: Txt(byDay ? monthYear(month) : '$year', weight: 550, align: TextAlign.center)),
            Key2(Ico.right, byDay ? 'Month after' : 'Year after', at.compareTo(to) >= 0 ? null : () => go(1)),
          ],
        ),
        const SizedBox(height: 10),
        if (byDay)
          DayGrid(month, pick: (d) {
            show(d.substring(0, 7));
            openDay(widget.page, d);
          })
        else
          LayoutBuilder(
            builder: (_, c) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 1; i <= 12; i++)
                  () {
                    final m = '$year-${two(i)}', off = m.compareTo(first) < 0 || m.compareTo(last) > 0, on = m == app.month, v = by[m] ?? 0;
                    return Press(
                      onTap: off ? null : () => show(m),
                      firm: false,
                      selected: on,
                      label: '${monthYear(m)}${v > 0 ? ' ${r0(v)}' : ''}',
                      child: Opacity(
                        opacity: off ? .35 : 1,
                        child: Container(
                          width: ((c.maxWidth - 16) / 3).floorToDouble(),
                          height: 62,
                          decoration: BoxDecoration(color: on ? l.button : l.lift, borderRadius: BorderRadius.circular(14), border: m == last && !on ? Border.all(color: l.primary, width: 1.5) : null),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Txt(monthNames[i - 1].substring(0, 3), weight: 550, height: 1.25, color: on ? Colors.white : l.text), if (v > 0) Txt(k(v), size: 13, height: 1.25, color: on ? Colors.white : l.quiet)]),
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ),
        if (app.month != last || byDay) ...[
          const SizedBox(height: 16),
          Btn(byDay ? 'Today' : 'This month', () {
            show(last);
            if (byDay) openDay(widget.page, b.today);
          }, wide: true),
        ],
      ],
    );
  }
}
