import 'package:flutter/foundation.dart';

import '../core/columns.dart';
import '../core/invest.dart';
import '../core/savings.dart';
import '../core/statement.dart';
import '../core/tables.dart';
import 'ocr.dart';
import 'pdf.dart';

/// What a file turned out to be: a bank or card statement, or a report on investments.
/// [scanned] is true when it was read from pictures, where a letter can be read wrong.
typedef Found = ({Statement? statement, Report? report, bool scanned});

/// Reads a file on this device. Throws a [StatementProblem] with what to do when that is not possible.
Future<Found> readFile(Uint8List b, String password, String today, {String name = '', List<ColumnMap> maps = const []}) async {
  Found found;
  if (isPdf(b) || isPicture(b)) {
    var lines = isPicture(b) ? const <TextLine>[] : await readPdf(b, password), scanned = false;
    if (lines.length < 5) {
      if (readLetters == null) throw const StatementProblem('This file holds only pictures of the pages, such as a scan. Sorted can read those on Android. Or download the statement from your bank’s app or website.');
      lines = await _scan(b, password);
      scanned = true;
      if (lines.isEmpty) throw const StatementProblem('No text could be read in the pictures of this file. Try a sharper scan, or download the statement from your bank’s app or website.');
    }
    found = await compute<(List<TextLine>, String, bool), Found>(_fromLines, (lines, today, scanned));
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
  return _sorted(r, r != null ? null : fromTable([for (final r in rows) if (r.firstOrNull != sheetMark) r], x.$2), x.$2, false);
}

Found _sorted(Report? r, Statement? s, String today, bool scanned) {
  final saved = r ?? asSavings(s, today);
  return (statement: saved != null ? null : s, report: saved, scanned: scanned);
}

/// A long scan takes some seconds for each page.
const _mostPages = 40;
Future<List<TextLine>> _scan(Uint8List b, String password) async {
  if (isPicture(b)) return linesInPicture(b, 0, 0, 0);
  final out = <TextLine>[];
  for (var i = 0; i < _mostPages; i++) {
    final p = await drawPage(b, password, i);
    if (p == null) break;
    out.addAll(await linesInPicture(p.data, p.w, p.h, i));
  }
  return out;
}

Found _fromLines((List<TextLine>, String, bool) x) {
  final r = fromCas(x.$1, x.$2) ?? fromSavings(x.$1, x.$2);
  return _sorted(r, r != null ? null : fromPages(x.$1, x.$2), x.$2, x.$3);
}
