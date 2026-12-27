import '../app.dart';
import '../core/columns.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import 'sheet.dart';

/// What you said about columns before, newest first.
List<ColumnMap> savedColumns(BuildContext context) => [
  for (final x in sorted((map(context.act.device.state, 'prefs') ?? const {}).entries.where((x) => x.key.startsWith('cols:')), (a, b) => b.key.compareTo(a.key))) ?ColumnMap.from((x.value as Map)['value']),
];

/// Asks what each column of a file is. Gives back the answer, or null.
Future<ColumnMap?> openColumns(BuildContext context, String name, List<List<String>> rows) async {
  ColumnMap? made;
  await openSheet(context, (_) => [_Columns(name, rows, (m) => made = m)]);
  return made;
}

class _Columns extends StatefulWidget {
  const _Columns(this.name, this.rows, this.done);
  final String name;
  final List<List<String>> rows;
  final ValueChanged<ColumnMap> done;
  @override
  State<_Columns> createState() => _ColumnsState();
}

class _ColumnsState extends State<_Columns> {
  late int? head = guessHead(widget.rows);
  bool holdings = false;
  int open = -1;
  late Map<int, String> columns = _guess();

  List<List<String>> get _data => widget.rows.skip(head == null ? 0 : head! + 1).where((r) => r.where((c) => c.isNotEmpty).length > 2).toList();
  Map<int, String> _guess() => guessColumns(_data, holdings);
  int get _wide => [if (head != null) widget.rows[head!].length, for (final r in _data.take(40)) r.length].fold(0, (a, b) => a > b ? a : b);

  /// The heading row can also be another of the rows that could be one.
  void _move(int by) {
    var i = (head ?? -1) + by;
    while (i >= 0 && i < widget.rows.length && headOf(widget.rows[i]).isEmpty) {
      i += by;
    }
    if (i < widget.rows.length) {
      setState(() {
        head = i < 0 ? null : i;
        open = -1;
        columns = _guess();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look, data = _data, m = ColumnMap(head == null ? '#${data.firstOrNull?.length ?? 0}' : headOf(widget.rows[head!]), columns), names = holdings ? holdingColumns : paymentColumns;
    String heading(int i) => head == null || i >= widget.rows[head!].length || widget.rows[head!][i].isEmpty ? 'Column ${i + 1}' : widget.rows[head!][i];
    String samples(int i) => {for (final r in data.take(12)) if (i < r.length && r[i].isNotEmpty) r[i]}.take(3).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop('What is in each column?', above: widget.name),
        const SizedBox(height: 6),
        const Txt.quiet('Tap a column and say what it holds. Sorted remembers it for files of this kind.'),
        Pills([
          for (final (h, n) in const [(false, 'Payments'), (true, 'Investments')])
            Pill(n, () => setState(() {
              holdings = h;
              open = -1;
              columns = _guess();
            }), on: holdings == h),
        ]),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < _wide && i < 24; i++)
                if (samples(i).isNotEmpty) ...[
                  Line(
                    lead: Badge(columns[i] == null ? Ico.dots : Ico.ok, columns[i] == null ? l.quiet : l.good, size: 34),
                    title: heading(i).replaceAll('\n', ' '),
                    detail: samples(i),
                    value: columns[i] ?? '',
                    onTap: () => setState(() => open = open == i ? -1 : i),
                  ),
                  if (open == i)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Pills(top: 2, [
                        for (final n in names)
                          Pill(n, () => setState(() {
                            columns.removeWhere((_, v) => v == n);
                            columns[i] = n;
                            open = -1;
                          }), on: columns[i] == n),
                        Pill('Nothing I need', () => setState(() {
                          columns.remove(i);
                          open = -1;
                        })),
                      ]),
                    ),
                ],
            ],
          ),
        ),
        Pills([Btn('Headings are higher up', head == null ? null : () => _move(-1), small: true), Btn('Headings are further down', () => _move(1), small: true)]),
        if (!m.enough) Note(holdings ? 'It needs at least the name, the quantity, and the price or the current value.' : 'It needs at least the date, the details, and an amount.', inset: 4),
        Two(
          Btn('Cancel', () => Navigator.pop(context), wide: true),
          Btn('Read the file', !m.enough ? null : () async {
            final d = context.act.device, nav = Navigator.of(context), id = m.head.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0x3fffffff);
            await d.pref('cols:$id', m.toJson());
            widget.done(m);
            nav.pop();
          }, primary: m.enough, wide: true),
        ),
      ],
    );
  }
}
