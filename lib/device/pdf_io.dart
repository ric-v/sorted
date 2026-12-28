import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_flutter/pdfium_flutter.dart';

import '../core/statement.dart';
import '../core/tables.dart';

Future<void> _last = Future.value();

/// PDFium can do one thing at a time. Two at once end the whole app, so each waits for the one before it.
Future<T> _alone<T>(Future<T> Function() work) => Zone.root.run(() {
  final r = _last.then((_) => work());
  _last = r.then((_) {}, onError: (_) {});
  return r;
});

/// A page as a picture, with four bytes for each point. Null when the PDF has no such page.
Future<({Uint8List data, int w, int h})?> drawPage(Uint8List b, String password, int page) => _alone(() => Isolate.run(() => _draw(b, password, page)));

({Uint8List data, int w, int h})? _draw(Uint8List b, String password, int page) {
  final pdf = pdfiumBindings..FPDF_InitLibrary();
  return using((a) {
    final data = a<Uint8>(b.length)..asTypedList(b.length).setAll(0, b);
    final doc = pdf.FPDF_LoadMemDocument(data.cast(), b.length, password.isEmpty ? nullptr : password.toNativeUtf8(allocator: a).cast());
    if (doc == nullptr) return null;
    try {
      final p = page < pdf.FPDF_GetPageCount(doc) ? pdf.FPDF_LoadPage(doc, page) : nullptr;
      if (p == nullptr) return null;
      // About 220 dots an inch, which is enough for small print.
      final wide = pdf.FPDF_GetPageWidthF(p), high = pdf.FPDF_GetPageHeightF(p), by = min(220 / 72, 3600 / max(wide, high)), w = (wide * by).round(), h = (high * by).round();
      final m = pdf.FPDFBitmap_Create(w, h, 0);
      try {
        pdf.FPDFBitmap_FillRect(m, 0, 0, w, h, 0xffffffff);
        pdf.FPDF_RenderPageBitmap(m, p, 0, 0, w, h, 0, FPDF_REVERSE_BYTE_ORDER);
        final out = Uint8List.fromList(pdf.FPDFBitmap_GetBuffer(m).cast<Uint8>().asTypedList(w * h * 4));
        for (var i = 3; i < out.length; i += 4) {
          out[i] = 255;
        }
        return (data: out, w: w, h: h);
      } finally {
        pdf.FPDFBitmap_Destroy(m);
        pdf.FPDF_ClosePage(p);
      }
    } finally {
      pdf.FPDF_CloseDocument(doc);
    }
  });
}

/// The text of a PDF with the place of every letter. It runs away from the screens, and on this device only.
Future<List<TextLine>> readPdf(Uint8List b, String password) async {
  final r = await _alone(() => Isolate.run(() {
    try {
      return (_read(b, password), null);
    } on StatementProblem catch (e) {
      return (const <TextLine>[], e);
    }
  }));
  return r.$2 == null ? r.$1 : throw r.$2!;
}

const _wrongPassword = 4;

List<TextLine> _read(Uint8List b, String password) {
  final pdf = pdfiumBindings..FPDF_InitLibrary();
  return using((a) {
    final data = a<Uint8>(b.length)..asTypedList(b.length).setAll(0, b);
    final doc = pdf.FPDF_LoadMemDocument(data.cast(), b.length, password.isEmpty ? nullptr : password.toNativeUtf8(allocator: a).cast());
    if (doc == nullptr) {
      if (pdf.FPDF_GetLastError() == _wrongPassword) throw StatementProblem(password.isEmpty ? '' : 'That password does not open the file. Check capitals and spaces.', locked: true);
      throw const StatementProblem('This PDF is damaged or not complete. Download it again.');
    }
    try {
      final out = <TextLine>[], box = a<FS_RECTF>();
      for (var p = 0, n = pdf.FPDF_GetPageCount(doc); p < n; p++) {
        final page = pdf.FPDF_LoadPage(doc, p);
        if (page == nullptr) continue;
        final text = pdf.FPDFText_LoadPage(page), glyphs = <Glyph>[];
        for (var i = 0, n = text == nullptr ? 0 : pdf.FPDFText_CountChars(text); i < n; i++) {
          final c = pdf.FPDFText_GetUnicode(text, i);
          if (c <= 32 || c == 0xa0 || c >= 0xfffe || pdf.FPDFText_GetLooseCharBox(text, i, box) == 0) continue;
          glyphs.add((c: c, x0: box.ref.left, x1: box.ref.right, y0: box.ref.bottom, y1: box.ref.top));
        }
        if (text != nullptr) pdf.FPDFText_ClosePage(text);
        pdf.FPDF_ClosePage(page);
        out.addAll(linesOf(glyphs, p));
      }
      return out;
    } finally {
      pdf.FPDF_CloseDocument(doc);
    }
  });
}
