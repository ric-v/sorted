import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/json.dart';
import '../core/statement.dart';

/// Reads the letters in a picture, on this device. Null where there is no reader, which is everywhere but on Android.
///
/// [w] and [h] are 0 for a picture file, and else [data] has four bytes for each point.
/// The answer has five numbers for each letter: its code, left, right, top and bottom.
Future<List<int>> Function(Uint8List data, int w, int h)? readLetters = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
    ? (data, w, h) async => (await const MethodChannel('sorted/phone').invokeListMethod<int>('letters', [data, w, h])) ?? const []
    : null;

bool isPicture(Uint8List b) => b.length > 12 && (b[0] == 0xff && b[1] == 0xd8 || b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e || String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' && String.fromCharCodes(b.sublist(8, 12)) == 'WEBP');

/// Lines of text from a page that is a picture.
Future<List<TextLine>> linesInPicture(Uint8List data, int w, int h, int page) async {
  final n = await readLetters!(data, w, h);
  return [for (final l in linesOf(straight(n), page)) TextLine(_amounts(l.text), l.x0, l.x1, l.page, l.y, l.height)];
}

/// A small comma can be read as a dot and a zero as an o: 7.230.09 is 7,230.09 and 98.7o is 98.70. Dates have no group of three figures, so they stay.
String _amounts(String s) => s
    .replaceAllMapped(RegExp(r'(?<![\w.,])(\d{1,3}(?:[.,]\d{2,3})*\.)([\doO]{2})(?![\w.,])'), (m) => m[1]! + m[2]!.replaceAll(RegExp('[oO]'), '0'))
    .replaceAllMapped(RegExp(r'(?<![\d.,])(\d{1,3}(?:[.,]\d{2})*[.,]\d{3})(\.\d{2})(?![\d.,])'), (m) => m[1]!.replaceAll('.', ',') + m[2]!);

typedef _Piece = ({List<int> at, double x, double y, double wide, double high});

/// The letters as if the paper had not been at an angle on the scanner, so that rows and columns line up.
/// A third of a degree is enough to put the two ends of a row on different lines.
List<Glyph> straight(List<int> n) {
  // Letters that stand together in one box of the reader.
  final pieces = <_Piece>[];
  for (var i = 0; i + 4 < n.length;) {
    final at = <int>[i], top = n[i + 3], bottom = n[i + 4], high = max(1, bottom - top);
    for (i += 5; i + 4 < n.length && n[i + 3] == top && n[i + 4] == bottom && n[i + 1] >= n[at.last + 1] && n[i + 1] - n[at.last + 2] < 2 * high; i += 5) {
      at.add(i);
    }
    final x0 = n[at.first + 1], x1 = n[at.last + 2];
    pieces.add((at: at, x: (x0 + x1) / 2, y: (top + bottom) / 2, wide: (x1 - x0).toDouble(), high: high.toDouble()));
  }
  if (pieces.isEmpty) return const [];
  final lean = _lean(pieces);
  return [
    for (final p in pieces)
      for (final i in p.at)
        () {
          // The box of a leaning line is taller than its letters.
          final half = max(p.high * .5, p.high - lean.abs() * p.wide) / 2, y = p.y - lean * p.x, shift = lean * p.y;
          return (c: n[i], x0: n[i + 1] + shift, x1: n[i + 2] + shift, y0: 100000 - y - half, y1: 100000 - y + half);
        }(),
  ];
}

/// How far a line falls for each point to the right: the angle at which most letters share their rows, up to about two degrees.
double _lean(List<_Piece> pieces) {
  final high = sorted(pieces, (a, b) => a.high.compareTo(b.high))[pieces.length ~/ 2].high, step = max(1.0, high / 5);
  double fit(double lean) {
    final rows = <int, double>{};
    for (final p in pieces) {
      final at = (p.y - lean * p.x) / step, k = at.floor(), part = at - k, w = min(p.at.length, 12);
      rows[k] = (rows[k] ?? 0) + w * (1 - part);
      rows[k + 1] = (rows[k + 1] ?? 0) + w * part;
    }
    return rows.values.fold(0, (a, b) => a + b * b);
  }

  var best = 0.0, most = fit(0) * 1.02;
  for (var k = -80; k <= 80; k++) {
    final f = fit(k / 2000);
    if (f > most) (best, most) = (k / 2000, f);
  }
  return best;
}
