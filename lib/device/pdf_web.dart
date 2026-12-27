import 'dart:typed_data';

import '../core/statement.dart';
import '../core/tables.dart';

Future<List<TextLine>> readPdf(Uint8List b, String password) async => throw const StatementProblem('PDFs cannot be read in the browser version. Choose the statement as Excel or CSV, or use the app on a phone or computer.');

Future<({Uint8List data, int w, int h})?> drawPage(Uint8List b, String password, int page) async => null;
