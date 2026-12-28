import 'dart:typed_data';
import 'dart:ui' as ui;

import '../core/papers.dart';
import 'ocr.dart';
import 'pdf.dart';

/// A page as a picture. PDFs are drawn. Null when there is no such page.
Future<ui.Image?> pictureOf(Uint8List b, {bool pdf = false, String password = '', int page = 0, int? wide}) async {
  if (!pdf) {
    if (page > 0) return null;
    return (await (await ui.instantiateImageCodec(b, targetWidth: wide, allowUpscaling: false)).getNextFrame()).image;
  }
  final p = await drawPage(b, password, page);
  return p == null ? null : _raw(p.data, p.w, p.h, wide);
}

Future<ui.Image> _raw(Uint8List data, int w, int h, int? wide) async {
  final d = ui.ImageDescriptor.raw(await ui.ImmutableBuffer.fromUint8List(data), width: w, height: h, pixelFormat: ui.PixelFormat.rgba8888);
  return (await (await d.instantiateCodec(targetWidth: wide != null && wide < w ? wide : null)).getNextFrame()).image;
}

/// The pages with all but the last four of [number] covered, as PNG pictures, and whether the number was on any of them.
///
/// What is covered is painted over, so it is not in the picture any more.
Future<({List<Uint8List> pages, bool found})> coverNumber(Uint8List b, String number, {bool pdf = false, String password = ''}) async {
  final out = <Uint8List>[];
  var found = false;
  for (var i = 0; i < 6; i++) {
    final image = await pictureOf(b, pdf: pdf, password: password, page: i);
    if (image == null) break;
    // The reader gets the same points that are painted on, so that the places fit.
    final points = (await image.toByteData())!.buffer.asUint8List(), hide = lettersToHide(await readLetters!(points, image.width, image.height), number);
    final r = ui.PictureRecorder(), c = ui.Canvas(r)..drawImage(image, ui.Offset.zero, ui.Paint());
    for (final (x0, y0, x1, y1) in hide) {
      found = true;
      // A little more than the letter, because the box can cut its edges.
      final pad = (y1 - y0) * .12;
      c.drawRect(ui.Rect.fromLTRB(x0 - 2, y0 - pad, x1 + 2, y1 + pad), ui.Paint()..color = const ui.Color(0xff202329));
    }
    final done = await r.endRecording().toImage(image.width, image.height);
    out.add((await done.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    image.dispose();
    done.dispose();
  }
  return (pages: out, found: found);
}
