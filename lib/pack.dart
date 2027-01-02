import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'core/json.dart';
import 'parts.dart' show numberText;
import 'tax.dart';
import 'words.dart';

// Papers to hand over: the tax pack, the proofs for an employer, and rent receipts. They are in English, because offices and accountants read them.
// The rupee sign is not in the font that goes into the PDF, so amounts stand without it.

/// One table, which is a part of the PDF and a sheet of its own in Excel. Numbers are rupees. A row that starts with [bold] is a sum.
class Table2 {
  Table2(this.name, this.head, this.rows, {this.note = '', this.wide = 1});
  final String name, note;
  final List<String> head;
  final List<List<Object>> rows;

  /// How much wider the first column is than each of the others.
  final double wide;
}

const bold = '\u0001';
String _clean(Object x) => x is String && x.startsWith(bold) ? x.substring(1) : '$x';
bool _isBold(List<Object> r) => r.isNotEmpty && r.first is String && (r.first as String).startsWith(bold);

/// Whole rupees, grouped the Indian way.
String inRupees(num v) => r0(v.round() * 100).replaceAll('₹', '');
double _whole(double v) => v.roundToDouble();

/// What goes into the tax pack.
List<Table2> taxPack(TaxYear t, {bool workings = true, bool differences = true}) {
  final b = t.b, x = t.tax, y = t.start, open = t.compared.where((d) => !d.same).toList();
  String from(String k, String other) => t.says[k] == 'ais' ? 'AIS of the tax department' : other;
  Iterable<Json> items(String kind) => (list(t.base.year, 'items') ?? const []).cast<Json>().where((i) => i['kind'] == kind && real(i, 'amount') != 0);
  String broker(String kind) => {for (final i in items(kind)) str(i, 'source')}.join(', ');
  const kinds = {
    'equity_short_term': 'Share and equity fund gains, held up to a year', 'equity_long_term': 'Share and equity fund gains, held over a year', 'other_short_term': 'Other funds and US stocks, short term', 'other_long_term': 'Other funds, long term',
    'fno': 'F&O after charges', 'intraday': 'Intraday shares', 'crypto': 'Crypto sold at a profit', 'crypto_loss': 'Crypto sold at a loss', 'foreign_tax_paid': 'Tax paid abroad',
  };
  final named = {
    'interest': ('Interest', x.sumOf('interest'), from('interest', 'Bank accounts')),
    'dividends': ('Dividends', x.sumOf('dividends'), from('dividends', broker('dividends').isEmpty ? 'Bank accounts' : broker('dividends'))),
  };
  final income = Table2('Income', ['', 'Source', 'Rupees'], wide: 2.2, note: 'April $y to March ${y + 1}. Each figure names its source.', [
    ['Salary before tax', t.says['salary'] == 'ais' ? 'AIS of the tax department' : real(t.paper, 'gross') > 0 ? 'Form 130' : 'Entered by hand', _whole(t.salary)],
    for (final e in kinds.entries) if (x.sumOf(e.key) != 0) [e.value, broker(e.key), _whole(x.sumOf(e.key))],
    for (final (n, v, s) in named.values) if (v != 0) [n, s, _whole(v)],
    ['${bold}Tax already paid', '', _whole(t.taken.amount + t.paid)],
    ['Taken from the salary', t.says['tds'] == 'ais' ? 'AIS of the tax department' : real(t.paper, 'tds') > 0 ? 'Form 130' : t.taken.guess ? 'Estimate from the salary' : 'Entered by hand', _whole(t.taken.amount)],
    ['Paid by yourself', t.says['advance'] == 'ais' ? 'AIS of the tax department' : 'Bank accounts and what was entered', _whole(t.paid)],
  ]);
  final n = x.bySlabs(true), o = x.bySlabs(false), less = t.deductions;
  final missing = [
    for (final m in t.needs) if (!m.done) [m.name, m.detail],
    for (final m in t.missing) [m, 'Not in the figures'],
    for (final d in open) if (d.open) [d.name, 'Differs from the AIS, not settled'],
  ];
  return [
    income,
    if (missing.isNotEmpty) Table2('What is missing', ['', 'Why'], [for (final m in missing) m]),
    Table2('The tax', ['', 'New regime', 'Old regime'], wide: 2, note: 'An estimate for a person under 60, without surcharge. Rules checked on ${str(t.base.rules, 'checked_on').isEmpty ? 'an unknown day' : dayMonthYear(str(t.base.rules, 'checked_on'))}.', [
      ['Salary', _whole(t.salary), _whole(t.salary)],
      ['Standard deduction', -x.standard(true), -x.standard(false)],
      if (less > 0) ['Deductions and rent', 0, -_whole(less)],
      ['F&O, intraday, short-term other gains, dividends, interest', _whole(x.others), _whole(x.others)],
      ['${bold}Income taxed by the slabs', _whole(n.income), _whole(o.income)],
      ['Tax by the slabs', _whole(n.tax), _whole(o.tax)],
      if (x.onGains > 0) ['Tax on gains with a rate of their own', _whole(x.onGains), _whole(x.onGains)],
      if (x.onCrypto > 0) ['Tax on crypto, 30%', _whole(x.onCrypto), _whole(x.onCrypto)],
      ['Cess, ${numberText(((x.cess - 1) * 100).roundToDouble())}%', _whole(x.newRegime - x.newRegime / x.cess), _whole(x.oldRegime - x.oldRegime / x.cess)],
      ['${bold}Tax for the year', _whole(x.newRegime), _whole(x.oldRegime)],
    ]),
    if (t.lowers.isNotEmpty) Table2('Old regime deductions', ['', 'From', 'Rupees'], wide: 1.4, [for (final l in t.lowers) [l.name, l.detail.replaceAll('₹', 'Rs. '), _whole(l.amount)], ['${bold}Together', '', _whole(less)]]),
    if (t.payments.any((p) => p.counts) || t.needsAdvance)
      Table2('Advance tax', ['Due by', 'Share', 'Due in all', 'Paid by then'], [for (final d in t.dues) [dayMonthYear(d.day), '${(d.share * 100).round()}%', _whole(d.need), _whole(d.paid)]], note: 'On ${inRupees(t.extra)} of tax that the salary does not cover.'),
    if (t.payments.any((p) => p.counts)) Table2('Tax paid by yourself', ['Day', 'From', 'Rupees'], [for (final p in t.payments) if (p.counts) [dayMonthYear(p.day), p.typed ? 'Entered by hand' : b.all.firstWhere((e) => e.id == p.id).account, p.amount]]),
    if (differences && t.ais != null)
      Table2('Differences from the AIS', ['', 'AIS', 'Sorted', 'Settled as'], wide: 1.3, note: open.isEmpty ? 'None. The AIS was read on ${dayMonthYear(t.ais!.day)}.' : 'The AIS was read on ${dayMonthYear(t.ais!.day)}.', [
        for (final d in t.compared) [d.name, _whole(d.there), _whole(d.here), d.same ? 'The same' : d.say == 'ais' ? 'AIS is right' : d.say == 'mine' ? 'Sorted is right' : 'Open'],
      ]),
    if (workings) ...[
      if (x.gains.equityLong + x.gains.equityShort + x.gains.otherLong + x.gains.otherShort > 0)
        Table2('Gains after losses', ['', 'Rupees'], wide: 2, note: 'Long-term gains on shares and equity funds are free of tax up to ${inRupees(real(map(t.base.rules, 'equity_long_term'), 'tax_free'))}.', [
          for (final (n, v) in [('Shares and equity funds, over a year', x.gains.equityLong), ('Shares and equity funds, up to a year', x.gains.equityShort), ('Others, long term', x.gains.otherLong), ('Others, short term', x.gains.otherShort)]) if (v != 0) [n, _whole(v)],
        ]),
      () {
        final all = [for (final e in kinds.entries) for (final i in items(e.key)) [e.value, str(i, 'name'), str(i, 'source'), _whole(real(i, 'amount'))]];
        return Table2('Gains by report', ['Kind', 'What', 'Report', 'Rupees'], all, note: t.through.isEmpty ? '' : 'Reports up to ${dayMonthYear(t.through)}.');
      }(),
      Table2('F&O by month', ['Month', 'Trades', 'Charges', 'Result after charges'], [for (final m in b.foMonths.reversed) if (yearOfMonth(m.month) == t.name) [monthYear(m.month), m.trades, _whole(m.charges / 100), _whole(m.net / 100)]]),
      Table2('Interest by bank', ['Bank', 'AIS', 'Sorted'], [for (final s in t.banksSide) [s.name, s.there == null ? '' : _whole(s.there!), s.here == null ? '' : _whole(s.here!)]]),
      () {
        final by = <String, double>{};
        for (final e in b.all) {
          if (e.isOk && !e.out && e.category == 'Interest' && e.day.compareTo(t.from) >= 0 && e.day.compareTo(t.end) <= 0) by['${e.day.substring(0, 7)} ${e.account}'] = (by['${e.day.substring(0, 7)} ${e.account}'] ?? 0) + e.paise / 100;
        }
        return Table2('Interest by month', ['Month', 'Account', 'Rupees'], [for (final k in by.keys.toList()..sort()) [monthYear(k.substring(0, 7)), k.substring(8), by[k]!]]);
      }(),
      Table2('Dividends by company', ['Company', 'Rupees in the AIS'], wide: 2, [for (final e in (t.ais?.dividends ?? const <String, double>{}).entries) [e.key, e.value]]),
    ],
  ].where((t) => t.rows.isNotEmpty).toList();
}

String yearOfMonth(String m) {
  final y = int.parse(m.substring(0, 4)) - (int.parse(m.substring(5, 7)) < 4 ? 1 : 0);
  return '$y-${two((y + 1) % 100)}';
}

// ---- PDF ----

/// A picture of a page of another paper: JPEG or PNG.
typedef Page2 = Uint8List;

const _ink = PdfColor.fromInt(0xff282e3e), _soft = PdfColor.fromInt(0xff616775), _rule = PdfColor.fromInt(0xffd9dce3), _shade = PdfColor.fromInt(0xfff4f5f8);

Future<pw.ThemeData> _fonts() async {
  final other = pw.Font.ttf(await rootBundle.load('assets/Devanagari.ttf'));
  return pw.ThemeData.withFont(base: pw.Font.helvetica(), bold: pw.Font.helveticaBold(), fontFallback: [other]);
}

/// Only what the font has. Others would leave a box in the PDF.
String _plain(Object x) => _clean(x).replaceAll('₹', 'Rs. ').replaceAll('’', '\'').replaceAll('−', '-').replaceAll('–', '-').replaceAll('·', '-');
pw.Widget _text(Object x, {double size = 9.5, bool strong = false, PdfColor color = _ink, pw.TextAlign? align}) => pw.Text(_plain(x), textAlign: align, style: pw.TextStyle(fontSize: size, color: color, lineSpacing: 1.5, fontWeight: strong ? pw.FontWeight.bold : null));

/// The tables one after the other, then pages of other papers.
Future<Uint8List> pdfOf(String title, String under, List<Table2> tables, {List<(String, Page2)> papers = const [], RentWho? who, List<Receipt> receipts = const [], String today = ''}) async {
  final doc = pw.Document(title: title, creator: 'Sorted', theme: await _fonts());
  pw.Widget table(Table2 t) {
    bool right(int i) => i > 0 && t.rows.every((r) => i >= r.length || r[i] is num || r[i] == '') && t.rows.any((r) => i < r.length && r[i] is num);
    pw.Widget cell(Object x, int i, {bool strong = false, bool head = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 5),
      child: pw.Align(alignment: right(i) ? pw.Alignment.topRight : pw.Alignment.topLeft, child: _text(x is num ? inRupees(x) : x, strong: strong, size: head ? 8.5 : 9.5, color: head ? _soft : _ink, align: right(i) ? pw.TextAlign.right : null)),
    );
    return pw.Table(
      columnWidths: {for (var i = 0; i < t.head.length; i++) i: pw.FlexColumnWidth(i == 0 ? t.wide + .4 : 1)},
      border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _rule, width: .5)),
      children: [
        pw.TableRow(repeat: true, decoration: const pw.BoxDecoration(color: _shade), children: [for (final (i, h) in t.head.indexed) cell(h, i, head: true)]),
        for (final r in t.rows) pw.TableRow(children: [for (var i = 0; i < t.head.length; i++) cell(i < r.length ? r[i] : '', i, strong: _isBold(r))]),
      ],
    );
  }

  if (tables.isNotEmpty) {
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(44, 44, 44, 36),
        maxPages: 200,
        footer: (c) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 12),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [_text('Made with Sorted${today.isEmpty ? '' : ' on ${dayMonthYear(today)}'}. Amounts in rupees.', size: 8, color: _soft), _text('${c.pageNumber} of ${c.pagesCount}', size: 8, color: _soft)]),
        ),
        build: (_) => [
          _text(title, size: 20, strong: true),
          pw.SizedBox(height: 3),
          _text(under, size: 10.5, color: _soft),
          for (final t in tables) ...[
            // A heading stays with the first lines of its table.
            pw.NewPage(freeSpace: 90),
            pw.SizedBox(height: 20),
            _text(t.name, size: 13, strong: true),
            if (t.note.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 3), child: _text(t.note, size: 9, color: _soft)),
            pw.SizedBox(height: 6),
            table(t),
          ],
        ],
      ),
    );
  }
  if (who != null) _receipts(doc, who, receipts);
  for (final (name, p) in papers) {
    final picture = pw.MemoryImage(p);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [_text(name, size: 9, color: _soft), pw.SizedBox(height: 8), pw.Expanded(child: pw.Center(child: pw.Image(picture, fit: pw.BoxFit.contain)))]),
      ),
    );
  }
  return doc.save();
}

/// What a receipt needs. [pan] is empty when it is not needed, or not known.
typedef Receipt = ({String month, int paise, List<String> paidOn, String account});
typedef RentWho = ({String tenant, String landlord, String pan, String related, String address});

/// Rent receipts, three on a page. The landlord signs them.
void _receipts(pw.Document doc, RentWho who, List<Receipt> all) {
  pw.Widget fact(String a, String b) => pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.SizedBox(width: 92, child: _text(a, color: _soft)), pw.Expanded(child: _text(b))]));
  pw.Widget receipt(int i, Receipt r) => pw.Container(
    height: 236,
    margin: const pw.EdgeInsets.only(bottom: 14),
    padding: const pw.EdgeInsets.all(16),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: _rule)),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [_text('Rent receipt', size: 13, strong: true), _text('No. ${i + 1}', color: _soft)]),
        pw.SizedBox(height: 6),
        _text('Received Rs. ${inRupees(r.paise / 100)} (${inWords(r.paise ~/ 100)} rupees) from ${who.tenant} as rent for ${monthYear(r.month)}.', size: 10.5),
        pw.SizedBox(height: 4),
        fact('Home', who.address),
        fact('Paid', '${r.account == 'Cash' ? 'In cash' : 'From ${r.account}'} on ${r.paidOn.map(dayMonthYear).join(' and ')}'),
        fact('Landlord', who.landlord),
        fact('PAN of landlord', who.pan.isEmpty ? '-' : who.pan),
        pw.Spacer(),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            _text('Date: ____________________', color: _soft),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [pw.Container(width: 170, height: .7, color: _ink), pw.SizedBox(height: 3), _text('Signature of ${who.landlord}', size: 8.5, color: _soft)]),
          ],
        ),
      ],
    ),
  );
  for (var i = 0; i < all.length; i += 3) {
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(36), build: (_) => pw.Column(children: [for (var k = i; k < all.length && k < i + 3; k++) receipt(k, all[k])])));
  }
}

const _ones = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'];
const _tens = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];

/// A whole number in words, the Indian way: "one lakh twenty thousand".
String inWords(int n) {
  if (n < 20) return _ones[n];
  if (n < 100) return '${_tens[n ~/ 10]}${n % 10 == 0 ? '' : '-${_ones[n % 10]}'}';
  for (final (size, name) in const [(10000000, 'crore'), (100000, 'lakh'), (1000, 'thousand'), (100, 'hundred')]) {
    if (n >= size) return '${inWords(n ~/ size)} $name${n % size == 0 ? '' : ' ${inWords(n % size)}'}';
  }
  return '$n';
}

// ---- Excel ----

/// A workbook with one sheet for each table.
Uint8List excelOf(List<Table2> tables) {
  String esc(String s) => const HtmlEscape(HtmlEscapeMode.element).convert(s).replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
  String column(int i) => String.fromCharCode(65 + i);
  // Excel allows 31 letters in the name of a sheet, and some signs not at all.
  final names = [for (final t in tables) t.name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ')].map((n) => n.length > 31 ? n.substring(0, 31) : n).toList();
  String cell(Object x, int i, int row, {bool strong = false}) {
    final at = '${column(i)}$row';
    if (x is num) return '<c r="$at" s="${strong ? 3 : 2}"><v>$x</v></c>';
    final s = _clean(x);
    return s.isEmpty ? '' : '<c r="$at" t="inlineStr" s="${strong ? 1 : 0}"><is><t xml:space="preserve">${esc(s)}</t></is></c>';
  }

  String sheet(Table2 t) {
    final rows = <String>[];
    void add(List<Object> r, {bool strong = false}) => rows.add('<row r="${rows.length + 1}">${[for (final (i, x) in r.indexed) cell(x, i, rows.length + 1, strong: strong)].join()}</row>');
    add([t.head.first.isEmpty ? t.name : t.head.first, ...t.head.skip(1)], strong: true);
    for (final r in t.rows) {
      add(r, strong: _isBold(r));
    }
    if (t.note.isNotEmpty) {
      add([]);
      add([t.note]);
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols>${[for (var i = 0; i < t.head.length; i++) '<col min="${i + 1}" max="${i + 1}" width="${i == 0 ? 46 : 24}" customWidth="1"/>'].join()}</cols><sheetData>${rows.join()}</sheetData></worksheet>';
  }

  const ns = 'http://schemas.openxmlformats.org', start = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  // The Indian way of grouping, for amounts of a lakh and of a crore.
  const style = r'[&gt;=10000000]##\,##\,##\,##0;[&gt;=100000]##\,##\,##0;#,##0';
  final files = {
    '[Content_Types].xml': '$start<Types xmlns="$ns/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>${[for (var i = 1; i <= tables.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}</Types>',
    '_rels/.rels': '$start<Relationships xmlns="$ns/package/2006/relationships"><Relationship Id="rId1" Type="$ns/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml': '$start<workbook xmlns="$ns/spreadsheetml/2006/main" xmlns:r="$ns/officeDocument/2006/relationships"><sheets>${[for (final (i, n) in names.indexed) '<sheet name="${esc(n)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}</sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '$start<Relationships xmlns="$ns/package/2006/relationships">${[for (var i = 1; i <= tables.length; i++) '<Relationship Id="rId$i" Type="$ns/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}<Relationship Id="rId${tables.length + 1}" Type="$ns/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>',
    'xl/styles.xml': '$start<styleSheet xmlns="$ns/spreadsheetml/2006/main"><numFmts count="1"><numFmt numFmtId="164" formatCode="$style"/></numFmts><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border/></borders><cellStyleXfs count="1"><xf/></cellStyleXfs><cellXfs count="4"><xf/><xf fontId="1" applyFont="1"/><xf numFmtId="164" applyNumberFormat="1"/><xf numFmtId="164" fontId="1" applyNumberFormat="1" applyFont="1"/></cellXfs></styleSheet>',
    for (final (i, t) in tables.indexed) 'xl/worksheets/sheet${i + 1}.xml': sheet(t),
  };
  return zipOf([for (final e in files.entries) (name: e.key, bytes: utf8.encode(e.value))]);
}

/// Several files as one.
Uint8List zipOf(List<({String name, Uint8List bytes})> files) {
  final a = Archive();
  for (final f in files) {
    a.addFile(ArchiveFile.bytes(f.name, f.bytes));
  }
  return ZipEncoder().encodeBytes(a);
}
