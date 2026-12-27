import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'locked_sheet.dart';

// Reads the rows out of the files that banks offer for download: CSV, Excel (new and old), and the web page or tabbed text that some banks call Excel.

/// Why a file could not be read, in words for the person who picked it.
class StatementProblem implements Exception {
  const StatementProblem(this.text, {this.locked = false});
  final String text;

  /// It needs a password, or another one.
  final bool locked;
  static const unknown = StatementProblem('The app cannot read this kind of file. Choose a statement as PDF, Excel or CSV.');
  static const lockedSheet = StatementProblem('This is an old kind of Excel file with a password, which the app cannot open. Download the statement as PDF or CSV instead.');
}

bool isPdf(Uint8List b) => latin1.decode(b.sublist(0, b.length < 1024 ? b.length : 1024)).contains('%PDF-');

/// The first cell of a row that says which sheet the next rows are from.
const sheetMark = '\u0001sheet';

/// Every row of every sheet as text. With [sheets], each sheet of a newer Excel file starts with a row that has its name.
List<List<String>> readTable(Uint8List b, {bool sheets = false, String password = ''}) {
  try {
    if (b.length > 4 && b[0] == 0x50 && b[1] == 0x4b) return _xlsx(b, sheets);
    if (b.length > 8 && b[0] == 0xd0 && b[1] == 0xcf && b[2] == 0x11 && b[3] == 0xe0) {
      final file = _Xls(b), info = file.part(const ['EncryptionInfo']);
      return info == null ? file.rows() : _xlsx(unlockSheet(info, file.part(const ['EncryptedPackage'])!, password), sheets);
    }
    final s = _text(b);
    if (s.contains('\u0000')) throw StatementProblem.unknown;
    if (RegExp('<t(?:able|r)[ >]', caseSensitive: false).hasMatch(s)) return _html(s);
    return readCsv(s);
  } on StatementProblem {
    rethrow;
  } catch (_) {
    throw StatementProblem.unknown;
  }
}

String _text(Uint8List b) {
  if (b.length > 1 && b[0] == 0xff && b[1] == 0xfe) return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) b[i] | b[i + 1] << 8]);
  try {
    return utf8.decode(b).replaceFirst('\uFEFF', '');
  } on FormatException {
    return latin1.decode(b);
  }
}

List<List<String>> readCsv(String s) {
  s = s.replaceAll('~|~', '~');
  final head = s.split('\n').take(60).join('\n'), counts = {for (final c in [',', '\t', ';', '|', '~']) c: c.allMatches(head).length};
  final by = counts.entries.reduce((a, b) => b.value > a.value ? b : a).key, rows = <List<String>>[];
  var row = <String>[], cell = StringBuffer(), quoted = false, begun = false;
  void end() {
    row.add(cell.toString().trim());
    cell = StringBuffer();
    begun = false;
  }

  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (quoted) {
      if (c != '"') {
        cell.write(c);
      } else if (i + 1 < s.length && s[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '=' && !begun && i + 1 < s.length && s[i + 1] == '"') {
      // ="20-12-2026" keeps Excel from changing a cell.
      continue;
    } else if (c == '"' && !begun) {
      quoted = begun = true;
    } else if (c == by) {
      end();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < s.length && s[i + 1] == '\n') continue;
      end();
      rows.add(row);
      row = [];
    } else {
      if (c != ' ') begun = true;
      cell.write(c);
    }
  }
  end();
  return rows..add(row);
}

final _rowTag = RegExp(r'<tr[^>]*>(.*?)</tr>', caseSensitive: false, dotAll: true), _cellTag = RegExp(r'<t[dh][^>]*>(.*?)</t[dh]>', caseSensitive: false, dotAll: true), _tag = RegExp('<[^>]*>'), _gaps = RegExp(r'\s+');
List<List<String>> _html(String s) => [
  for (final r in _rowTag.allMatches(s))
    [for (final c in _cellTag.allMatches(r[1]!)) c[1]!.replaceAll(_tag, ' ').replaceAll('&nbsp;', ' ').replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll(_gaps, ' ').trim()],
];

String _numberText(double v) => v == v.truncateToDouble() && v.abs() < 1e15 ? v.toInt().toString() : v.toStringAsFixed(v.abs() < 1e9 ? 6 : 2).replaceFirst(RegExp(r'0+$'), '');

// ---- Excel since 2007: XML files in a zip ----

/// The name of each sheet by its place in the zip.
Map<String, String> _titles(XmlDocument? book, XmlDocument? links) {
  final at = {for (final e in links?.rootElement.childElements ?? const <XmlElement>[]) e.getAttribute('Id'): 'xl/${(e.getAttribute('Target') ?? '').replaceFirst(RegExp('^/?(xl/)?'), '')}'}, o = <String, String>{};
  for (final e in book?.descendantElements ?? const <XmlElement>[]) {
    if (e.localName != 'sheet') continue;
    final id = e.attributes.where((a) => a.localName == 'id').firstOrNull?.value;
    if (at[id] != null) o[at[id]!] = e.getAttribute('name') ?? '';
  }
  return o;
}

List<List<String>> _xlsx(Uint8List b, bool sheets) {
  final zip = ZipDecoder().decodeBytes(b);
  XmlDocument? part(String name) {
    final f = zip.findFile(name);
    return f == null ? null : XmlDocument.parse(utf8.decode(f.content as List<int>));
  }

  String joined(XmlElement e) => e.descendantElements.where((t) => t.localName == 't' && t.parentElement?.localName != 'rPh').map((t) => t.innerText).join();
  final shared = [for (final e in part('xl/sharedStrings.xml')?.rootElement.childElements ?? const <XmlElement>[]) if (e.localName == 'si') joined(e)];
  final names = [for (final f in zip.files) if (RegExp(r'^xl/worksheets/[^/]+\.xml$').hasMatch(f.name)) f.name]..sort((a, b) => a.length != b.length ? a.length - b.length : a.compareTo(b)), rows = <List<String>>[];
  final titles = _titles(part('xl/workbook.xml'), part('xl/_rels/workbook.xml.rels'));
  for (final n in names) {
    if (sheets) rows.add([sheetMark, titles[n] ?? '']);
    for (final r in part(n)!.descendantElements.where((e) => e.localName == 'row')) {
      final row = <String>[];
      for (final c in r.childElements.where((e) => e.localName == 'c')) {
        final ref = c.getAttribute('r') ?? '', v = c.childElements.where((e) => e.localName == 'v').firstOrNull?.innerText ?? '', at = _column(ref) ?? row.length;
        if (at > 500) continue;
        while (row.length <= at) {
          row.add('');
        }
        row[at] = (switch (c.getAttribute('t')) { 's' => shared[int.parse(v)], 'inlineStr' => joined(c), 'str' || 'b' || 'e' => v, _ => v.isEmpty ? '' : _numberText(double.parse(v)) }).trim();
      }
      rows.add(row);
    }
  }
  return rows;
}

int? _column(String ref) {
  var n = 0;
  for (final c in ref.codeUnits) {
    if (c < 65 || c > 90) break;
    n = n * 26 + c - 64;
  }
  return n == 0 ? null : n - 1;
}

// ---- Excel before 2007: records (BIFF8) in a small file system (OLE2) ----

class _Xls {
  _Xls(Uint8List b) : d = ByteData.sublistView(b), bytes = b;
  final ByteData d;
  final Uint8List bytes;
  int u16(ByteData x, int i) => x.getUint16(i, Endian.little);
  int u32(ByteData x, int i) => x.getUint32(i, Endian.little);

  /// The first of these files inside, or null.
  Uint8List? part(List<String> names) {
    final size = 1 << u16(d, 30), small = 1 << u16(d, 32), limit = u32(d, 56), table = <int>[];
    int at(int sector) => (sector + 1) * size;
    final fat = <int>[for (var i = 0; i < 109; i++) u32(d, 76 + 4 * i)];
    for (var next = u32(d, 68), n = u32(d, 72); n > 0 && next < 0xfffffffa; n--) {
      for (var i = 0; i < size ~/ 4 - 1; i++) {
        fat.add(u32(d, at(next) + 4 * i));
      }
      next = u32(d, at(next) + size - 4);
    }
    for (final s in fat.where((s) => s < 0xfffffffa)) {
      for (var i = 0; i < size ~/ 4; i++) {
        final p = at(s) + 4 * i;
        table.add(p + 4 <= bytes.length ? u32(d, p) : 0xffffffff);
      }
    }
    Uint8List chain(int from, List<int> table, Uint8List of, int step, int first) {
      final out = BytesBuilder(copy: false);
      for (var s = from, n = 0; s < table.length && n <= table.length; s = table[s], n++) {
        final a = first + s * step;
        if (a >= of.length) break;
        out.add(Uint8List.sublistView(of, a, a + step > of.length ? of.length : a + step));
      }
      return out.takeBytes();
    }

    final dir = chain(u32(d, 48), table, bytes, size, size), dd = ByteData.sublistView(dir), found = <String, (int, int)>{};
    var root = (0, 0);
    for (var p = 0; p + 128 <= dir.length; p += 128) {
      final len = u16(dd, p + 64), name = String.fromCharCodes([for (var i = 0; i + 2 < len && i < 64; i += 2) u16(dd, p + i)]), x = (u32(dd, p + 116), u32(dd, p + 120));
      if (dir[p + 66] == 5) root = x;
      if (dir[p + 66] == 2) found[name] = x;
    }
    final f = names.map((n) => found[n]).nonNulls.firstOrNull;
    if (f == null) return null;
    if (f.$2 >= limit) return Uint8List.sublistView(chain(f.$1, table, bytes, size, size), 0, f.$2);
    final mini = ByteData.sublistView(chain(u32(d, 60), table, bytes, size, size));
    return Uint8List.sublistView(chain(f.$1, [for (var i = 0; i + 4 <= mini.lengthInBytes; i += 4) u32(mini, i)], chain(root.$1, table, bytes, size, size), small, 0), 0, f.$2);
  }

  static double _rk(int v) {
    final n = v & 2 != 0 ? (v.toSigned(32) >> 2).toDouble() : (ByteData(8)..setUint32(4, v & 0xfffffffc, Endian.little)).getFloat64(0, Endian.little);
    return v & 1 != 0 ? n / 100 : n;
  }

  List<List<String>> rows() {
    final b = part(const ['Workbook', 'Book']) ?? (throw StatementProblem.unknown), x = ByteData.sublistView(b), out = <List<String>>[];
    var strings = <String>[], cells = <int, Map<int, String>>{};
    (int, int)? waiting;
    void put(int r, int c, String s) => (cells[r] ??= {})[c] = s.trim();
    void sheet() {
      for (final r in cells.keys.toList()..sort()) {
        final last = cells[r]!.keys.reduce((a, b) => a > b ? a : b);
        out.add([for (var i = 0; i <= last; i++) cells[r]![i] ?? '']);
      }
      cells = {};
    }

    for (var p = 0; p + 4 <= b.length;) {
      final kind = u16(x, p), n = u16(x, p + 2), at = p + 4;
      p = at + n;
      if (p > b.length) break;
      switch (kind) {
        case 0x2f:
          throw StatementProblem.lockedSheet;
        case 0x809:
          if (n >= 2 && u16(x, at) < 0x0600) throw const StatementProblem('This Excel file is in a very old format. Download the statement as PDF or CSV instead.');
          sheet();
        case 0xfc:
          final parts = [Uint8List.sublistView(b, at, at + n)];
          while (p + 4 <= b.length && u16(x, p) == 0x3c) {
            final m = u16(x, p + 2);
            parts.add(Uint8List.sublistView(b, p + 4, p + 4 + m));
            p += 4 + m;
          }
          strings = _strings(parts);
        case 0xfd:
          put(u16(x, at), u16(x, at + 2), strings[u32(x, at + 6)]);
        case 0x204:
          put(u16(x, at), u16(x, at + 2), _string(b, at + 6));
        case 0x203:
          put(u16(x, at), u16(x, at + 2), _numberText(x.getFloat64(at + 6, Endian.little)));
        case 0x27e:
          put(u16(x, at), u16(x, at + 2), _numberText(_rk(u32(x, at + 6))));
        case 0xbd:
          for (var i = 0; at + 4 + 6 * i + 6 <= at + n - 2; i++) {
            put(u16(x, at), u16(x, at + 2) + i, _numberText(_rk(u32(x, at + 6 + 6 * i))));
          }
        case 0x06:
          u16(x, at + 12) == 0xffff ? waiting = (u16(x, at), u16(x, at + 2)) : put(u16(x, at), u16(x, at + 2), _numberText(x.getFloat64(at + 6, Endian.little)));
        case 0x207:
          if (waiting != null) put(waiting.$1, waiting.$2, _string(b, at));
          waiting = null;
      }
    }
    sheet();
    return out;
  }

  String _string(Uint8List b, int at) {
    final n = b[at] | b[at + 1] << 8, wide = b[at + 2] & 1 != 0;
    return String.fromCharCodes([for (var i = 0; i < n; i++) wide ? b[at + 3 + 2 * i] | b[at + 4 + 2 * i] << 8 : b[at + 3 + i]]);
  }

  /// The texts that all cells share. A long list goes on in further records, and may break inside a text.
  static List<String> _strings(List<Uint8List> parts) {
    var k = 0, i = 0;
    void turn() {
      while (k < parts.length && i >= parts[k].length) {
        i -= parts[k].length;
        k++;
      }
    }

    int byte() {
      turn();
      return parts[k][i++];
    }

    int word() => byte() | byte() << 8;
    int long() => word() | word() << 16;
    long();
    final count = long(), out = <String>[];
    while (out.length < count) {
      final n = word();
      var flags = byte();
      final runs = flags & 8 != 0 ? word() : 0, more = flags & 4 != 0 ? long() : 0, s = <int>[];
      while (s.length < n) {
        // The first byte of a further record says again how wide its letters are.
        if (i >= parts[k].length) {
          turn();
          flags = byte();
        }
        s.add(flags & 1 != 0 ? word() : byte());
      }
      out.add(String.fromCharCodes(s));
      for (var j = 4 * runs + more; j > 0; j--) {
        byte();
      }
    }
    return out;
  }
}
