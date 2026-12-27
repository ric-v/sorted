import 'package:flutter/foundation.dart';

import '../core/columns.dart';
import '../core/invest.dart';
import '../core/savings.dart';
import '../core/statement.dart';
import '../core/tables.dart';
import 'pdf.dart';

/// What a file turned out to be: a bank or card statement, or a report on investments.
typedef Found = ({Statement? statement, Report? report});

/// Reads a file on this device. Throws a [StatementProblem] with what to do when that is not possible.
Future<Found> readFile(Uint8List b, String password, String today, {String name = '', List<ColumnMap> maps = const []}) async {
  Found found;
  if (isPdf(b)) {
    final lines = await readPdf(b, password);
    if (lines.isEmpty) throw const StatementProblem('This PDF holds only pictures of the pages, such as a scan. Download the statement from your bank’s app or website instead.');
    found = await compute<(List<TextLine>, String), Found>(_fromLines, (lines, today));
  } else {
    found = await compute<(Uint8List, String, String, String, List<ColumnMap>), Found>(_fromSheet, (b, today, name, password, maps));
  }
  if (found.statement == null && found.report == null) throw const StatementProblem('No payments or investments were found in this file. Choose the statement that your bank or broker sends or lets you download.');
  return found;
}

/// Reads a bank or card statement.
Future<Statement> readStatement(Uint8List b, String password, String today) async => (await readFile(b, password, today)).statement!;

/// The rows of an Excel or CSV file, to say what its columns are.
Future<List<List<String>>> readRows(Uint8List b, String password) => compute<(Uint8List, String), List<List<String>>>((x) => readTable(x.$1, password: x.$2), (b, password));

Found _fromSheet((Uint8List, String, String, String, List<ColumnMap>) x) {
  final rows = withColumns(readTable(x.$1, sheets: true, password: x.$4), x.$5), r = fromRows(rows, x.$2, file: x.$3);
  return (statement: r != null ? null : fromTable([for (final r in rows) if (r.firstOrNull != sheetMark) r], x.$2), report: r);
}

Found _fromLines((List<TextLine>, String) x) {
  final r = fromCas(x.$1, x.$2) ?? fromSavings(x.$1, x.$2);
  return (statement: r != null ? null : fromPages(x.$1, x.$2), report: r);
}
