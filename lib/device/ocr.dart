import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
  return linesOf([for (var i = 0; i + 4 < n.length; i += 5) (c: n[i], x0: n[i + 1].toDouble(), x1: n[i + 2].toDouble(), y0: 100000.0 - n[i + 4], y1: 100000.0 - n[i + 3])], page);
}
