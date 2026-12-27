import 'json.dart';

// For files whose headings say nothing to the app: you say once what each column is, and files of that kind are read from then on.

/// What a column can be. The words are headings that the readers know.
const paymentColumns = ['Date', 'Details', 'Money out', 'Money in', 'Amount', 'Dr / Cr', 'Balance', 'Reference'], holdingColumns = ['Name', 'ISIN', 'Quantity', 'Average price', 'Invested', 'Price', 'Current value'];

/// Which column is what, for files with one heading row.
class ColumnMap {
  ColumnMap(this.head, this.columns);

  /// The heading row as [headOf] writes it. Files without headings have only the number of columns here.
  final String head;
  final Map<int, String> columns;

  static ColumnMap? from(dynamic v) => v is Map && v['head'] is String && v['columns'] is Map ? ColumnMap(v['head'] as String, {for (final x in (v['columns'] as Map).entries) ?int.tryParse('${x.key}'): '${x.value}'}) : null;
  Json toJson() => {'head': head, 'columns': {for (final x in columns.entries) '${x.key}': x.value}};

  /// Enough to read payments or holdings with.
  bool get enough {
    final v = columns.values.toSet();
    return v.containsAll(const ['Date', 'Details']) && v.any(const {'Amount', 'Money out', 'Money in'}.contains) || v.containsAll(const ['Name', 'Quantity']) && v.any(const {'Current value', 'Price'}.contains);
  }
}

/// How a heading row is told from others. Empty for a row that cannot be one.
String headOf(List<String> row) {
  final t = row.map((c) => c.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim()).join('|');
  return row.where((c) => c.trim().isNotEmpty).length < 3 ? '' : t.length > 400 ? t.substring(0, 400) : t;
}

/// The place of the row that has the headings of [m], or -1. Without headings it is the first row with enough cells.
int rowOf(List<List<String>> cells, ColumnMap m) => cells.indexWhere((r) => m.head.startsWith('#') ? '#${r.length}' == m.head && r.where((c) => c.isNotEmpty).length > 2 : headOf(r) == m.head);

/// The rows with headings that the readers know, where one of [maps] fits this file.
List<List<String>> withColumns(List<List<String>> cells, List<ColumnMap> maps) {
  for (final m in maps) {
    final at = rowOf(cells, m);
    if (at < 0) continue;
    final n = cells[at].length, head = [for (var i = 0; i < n; i++) m.columns[i] ?? ''];
    return [...cells.take(at), head, ...cells.skip(m.head.startsWith('#') ? at : at + 1)];
  }
  return cells;
}

final _date = RegExp(r'^\d{1,4}[-/. ][\dA-Za-z]{1,9}[-/. ,]+\d{2,4}'), _sum = RegExp(r'^[-+(₹ ]*(?:Rs\.?|INR)?\s*\d[\d,]*(?:\.\d+)?\)?\s*(?:cr|dr)?\.?$', caseSensitive: false), _isin = RegExp(r'^IN[A-Z0-9]{10}$');

/// The row that most likely has the headings: words only, with rows of the same width below. Null when the first full row is data already.
int? guessHead(List<List<String>> cells) {
  bool data(List<String> r) => r.where((c) => _date.hasMatch(c) || _sum.hasMatch(c)).length > 1;
  final first = cells.indexWhere(data);
  for (var i = first < 0 ? -1 : first - 1; i >= 0 && i > first - 4; i--) {
    if (headOf(cells[i]).isNotEmpty) return i;
  }
  return null;
}

/// A first guess for each column from what is in it.
Map<int, String> guessColumns(List<List<String>> rows, bool holdings) {
  final out = <int, String>{}, n = rows.fold(0, (n, r) => r.length > n ? r.length : n);
  void put(int i, String s) => out.containsValue(s) ? null : out[i] = s;
  var longest = -1, most = 0.0;
  for (var i = 0; i < n; i++) {
    final v = [for (final r in rows.take(40)) if (i < r.length && r[i].trim().isNotEmpty) r[i].trim()];
    if (v.isEmpty) continue;
    bool all(RegExp p) => v.where(p.hasMatch).length * 10 >= v.length * 8;
    if (!holdings && all(_date)) {
      put(i, 'Date');
    } else if (holdings && all(_isin)) {
      put(i, 'ISIN');
    } else if (!all(_sum)) {
      final size = v.fold(0, (t, s) => t + s.length) / v.length;
      if (size > most && size > 2.5) (longest, most) = (i, size);
    }
  }
  if (longest >= 0) put(longest, holdings ? 'Name' : 'Details');
  return out;
}
