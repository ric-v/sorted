import 'package:flutter/foundation.dart';

import '../core/statement.dart';
import '../core/tables.dart';
import 'pdf.dart';

/// Reads a bank or card statement on this device. Throws a [StatementProblem] with what to do when that is not possible.
Future<Statement> readStatement(Uint8List b, String password, String today) async {
  const nothing = StatementProblem('No payments were found in this file. Choose the account or card statement that your bank sends or lets you download.');
  if (!isPdf(b)) {
    final s = await compute<(Uint8List, String), Statement?>(_fromSheet, (b, today));
    return s ?? (throw nothing);
  }
  final lines = await readPdf(b, password);
  if (lines.isEmpty) throw const StatementProblem('This PDF holds only pictures of the pages, such as a scan. Download the statement from your bank’s app or website instead.');
  final s = await compute<(List<TextLine>, String), Statement?>(_fromLines, (lines, today));
  return s ?? (throw nothing);
}

Statement? _fromSheet((Uint8List, String) x) => fromTable(readTable(x.$1), x.$2);
Statement? _fromLines((List<TextLine>, String) x) => fromPages(x.$1, x.$2);
