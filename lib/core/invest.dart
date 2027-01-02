import 'dart:math';

import 'currency.dart';
import 'json.dart';
import 'statement.dart';
import 'tables.dart';

// Reads what you own and what you made: consolidated account statements (CAS) as PDF, and the reports of any broker as Excel or CSV.

const shares = 'indian_equity', funds = 'mutual_fund', usShares = 'us_equity', retirement = 'retirement', crypto = 'crypto';

/// The two kinds of account statement. A depository's has everything held in demat accounts and folios, a registrar's only fund folios.
const cas = 'CAS', fundCas = 'Fund CAS';

/// The passbook of the provident fund, the pension statement, and the tax office's list of income.
const epf = 'EPF', nps = 'NPS', ppf = 'PPF', ssy = 'Sukanya', ais = 'AIS';

/// One thing you own, in rupees. [invested] is null where the report does not say what you paid.
class Holding {
  Holding(this.name, {this.isin = '', this.type = '', this.asset = '', required this.units, this.invested, required this.value, this.price, this.pledged = 0, this.pension = 0});
  final String name, isin, type;

  /// One of the kinds that the app knows, or empty for bonds and others.
  final String asset;

  /// 0 when the report does not say it.
  double units, value, pledged;

  /// What went into the pension fund (EPS). It is no savings of yours, so it is not part of [value].
  double pension;
  double? invested, price;
}

/// What kind of profit it is, which decides how it is taxed.
enum Gain { sharesLong, sharesShort, otherLong, otherShort, fundsLong, fundsShort, options, futures, commodityOptions, commodityFutures, intraday, dividends, usLong, usShort, usDividends, foreignTax, debtLong, debtShort, crypto, cryptoLoss, interest }

/// Everything from mutual funds.
const fundGains = {Gain.fundsLong, Gain.fundsShort, Gain.debtLong, Gain.debtShort};

const gainNames = {
  Gain.sharesLong: 'Shares held over a year', Gain.sharesShort: 'Shares held up to a year', Gain.otherLong: 'Gold and other ETFs, long term', Gain.otherShort: 'Gold and other ETFs, short term', Gain.debtLong: 'Other funds, long term', Gain.debtShort: 'Other funds, short term', Gain.fundsLong: 'Equity funds held over a year', Gain.fundsShort: 'Equity funds held up to a year',
  Gain.options: 'Options', Gain.futures: 'Futures', Gain.commodityOptions: 'Commodity options', Gain.commodityFutures: 'Commodity futures', Gain.intraday: 'Intraday shares', Gain.dividends: 'Dividends',
  Gain.crypto: 'Crypto sold at a profit', Gain.cryptoLoss: 'Crypto sold at a loss', Gain.interest: 'Bank interest',
  Gain.usLong: 'US shares, long term', Gain.usShort: 'US shares, short term', Gain.usDividends: 'Dividends from the US', Gain.foreignTax: 'Tax taken in the US',
};

/// Profit of one kind in one month, or in a whole year where the report has no dates. Charges are positive.
class Result {
  Result(this.gain, this.year, this.month);
  final Gain gain;
  final String year, month;
  double profit = 0, charges = 0;
  int trades = 0;
}

class Report {
  Report({required this.source, required this.day, this.holdings = const [], this.results = const [], this.checked = false, this.yearSaid = true, this.guessed = false, this.allFunds = false, this.rate});

  /// CAS, Fund CAS, or the broker. Empty when the report does not say whose it is.
  final String source;

  /// The day of the holdings, or the last day of the results.
  final String day;
  final List<Holding> holdings;
  final List<Result> results;

  /// The sums fit a total printed in the report.
  final bool checked;

  /// False when the report has no dates, so that its year is only a guess.
  final bool yearSaid;

  /// Some funds were taken for equity or not by their name alone.
  final bool guessed;

  /// It has the profits on mutual funds of all brokers, not only its own.
  final bool allFunds;

  /// Rupees for a dollar, where the report was in dollars.
  final double? rate;

  /// The same report with another rate.
  Report at(double to) {
    final by = to / rate!;
    double? x(double? v) => v == null ? null : v * by;
    return Report(
      source: source, day: day, checked: checked, yearSaid: yearSaid, guessed: guessed, allFunds: allFunds, rate: to,
      holdings: [for (final h in holdings) Holding(h.name, isin: h.isin, type: h.type, asset: h.asset, units: h.units, invested: x(h.invested), value: h.value * by, price: x(h.price), pledged: h.pledged * by)],
      results: [
        for (final r in results)
          Result(r.gain, r.year, r.month)
            ..profit = r.profit * by
            ..charges = r.charges * by
            ..trades = r.trades,
      ],
    );
  }

  /// It says itself whose it is.
  bool get named => isCas || const {epf, nps, ppf, ssy, ais}.contains(source);
  bool get isCas => source == cas || source == fundCas;
  double get value => holdings.fold(0, (t, h) => t + h.value);
}

RegExp _p(String s) => RegExp(s, caseSensitive: false);
final _isin = RegExp(r'\b[A-Z]{2}[0-9A-Z]{9}\d\b'), _isinHere = RegExp(r'\bIN[0-9EF][0-9A-Z]{8}\d\b');
final _etf = _p(r'\betf\b|bees\b|exchange traded'), _bond = _p(r'\bbonds?\b|debenture|\bncd\b|\bsgb|\bgoi\b|treasury|\bsdl\b|g-?sec|\bgs ?20');

/// Funds and ETFs that are not taxed like shares.
final _notEquity = _p(r'gold|silver|liquid|debt|gilt|bond|overnight|money market|duration|floater|floating|credit risk|nasdaq|s&p 500|fang|hang seng|global|international|overseas|\bus\b|fund of funds?|\bfof\b|corporate|banking (?:and|&) psu|commodit|1d rate|treasury|income fund|arbitrage fof');
String _assetOf(String isin, String name, {bool fund = false}) =>
    isin.startsWith('INF') || fund ? (_etf.hasMatch(name) && !fund ? shares : funds) : isin.startsWith('US') ? usShares : isin.startsWith('INE') && !_bond.hasMatch(name) || isin.isEmpty && !_bond.hasMatch(name) ? shares : '';

/// The financial year of a day, such as 2026-27.
String yearOf(String day) {
  final y = int.parse(day.substring(0, 4)) - (day.substring(5, 7).compareTo('04') < 0 ? 1 : 0);
  return '$y-${two((y + 1) % 100)}';
}

/// ₹1,234.50, (1,234.50) or -1234.5. Null for anything that is not one number.
double? numberIn(String s) {
  final m = _whole.firstMatch(s.trim());
  if (m == null) return null;
  final v = double.parse(m[3]!.replaceAll(',', ''));
  return m[1]!.contains(RegExp('[-−–(]')) || m[2]!.contains(RegExp('[-−–]')) ? -v : v;
}

final _whole = RegExp(r'^([+\-−–(]?)\s*(?:₹|Rs\.?|INR|US\$|\$|USD)?\s*([+\-−–]?)\s*(\d[\d,]*(?:\.\d+)?|\.\d+)\s*\)?$');
bool _near(double a, double b, [double by = 0]) => (a - b).abs() <= max(by, b.abs() * .0005 + .02);

/// Prices are printed with two to four decimals, so units times price is only about the value.
bool _times(double units, double price, double value) => units > 0 && price > 0 && value > 0 && (units * price - value).abs() <= max(1, units * .006) && (units * price - value).abs() <= max(.02, value * .02);

/// RELIANCE INDUSTRIES LIMITED becomes Reliance Industries.
String tidyName(String s) {
  var t = s.replaceAll(RegExp(r'\s+'), ' ').replaceAll(_p(r'^[#*\s·-]+|\b(new )?(eq(uity)?|ordinary) shares?\b.*|\bnew fv.*|\bface value.*|\bfv (rs|re)\b.*|\((formerly|erstwhile).*|\s*-\s*direct( plan)?(?=\s*-|$)|\(non-?demat\)|\(demat\)'), '').trim();
  t = t.replaceAll(RegExp(r'[\s,.·#(-]+$'), '').replaceAll(_p(r'\s+(limited|ltd\.?)$'), '').replaceAll(RegExp(r'[\s,·#(-]+$'), '');
  if (t.contains(' ') && t == t.toUpperCase()) t = t.split(' ').map((w) => !RegExp('[AEIOU]').hasMatch(w) || w.length < 3 && w != 'OF' || w.contains(RegExp(r'\d')) || _capitals.contains(w) ? w : w[0] + w.substring(1).toLowerCase()).join(' ');
  return t.length > 80 ? t.substring(0, 80).trim() : t;
}

const _capitals = {'IDCW', 'LIC', 'ITC', 'SBI', 'UTI', 'IDBI', 'IDFC', 'AMC', 'NCD', 'SGB', 'ETF', 'PSU', 'IT', 'MRF', 'BEML', 'ACC', 'IIFL', 'JIO', 'ABB', 'AIA', 'EIH', 'UPL', 'HDFC', 'ICICI', 'NIFTY', 'BEES', 'NHPC', 'IRFC', 'IRCTC', 'NTPC', 'ELSS', 'UTIAMC', 'BHEL', 'CDSL', 'NSDL', 'ONGC', 'GAIL', 'SAIL', 'NMDC', 'HUDCO'};

// ---- CAS ----

final _number = RegExp(r'(?<![\w/.:,-])-?(?:\d[\d,]*(?:\.\d+)?|\.\d+)(?![\w/:%-]|,\d|\.\d)');
List<double> _numbers(String s) => [for (final m in _number.allMatches(s)) double.parse(m[0]!.replaceAll(',', ''))];

final _casTitle = _p(r'consolidated account (statement|summary)|consolidated (mutual fund )?(account )?statement|\bcamscasws|\bkfincasws');

/// Reads a consolidated account statement. Null when the pages are something else.
Report? fromCas(List<TextLine> lines, String today) {
  final head = lines.where((l) => l.page < 3).map((l) => l.text).join('\n'), text = lines.map((l) => l.text).join('\n');
  if (!_casTitle.hasMatch(head) || !_isinHere.hasMatch(text) && !_p('closing unit balance').hasMatch(text)) return null;
  final demat = _p(r'\bNSDL\b|\bCDSL\b|central depository|national securities depository').hasMatch(head) && !_p('camscasws|kfincasws').hasMatch(text), detailed = _p(r'closing unit balance\s*:?\s*[\d,.]+').hasMatch(text);
  var all = !demat && detailed ? _folios(lines) : _held(lines, !demat);
  if (all.isEmpty) return null;
  final printed = [for (final l in lines) if (_p(r'total|portfolio value|consolidated').hasMatch(l.text)) ..._numbers(l.text)];
  bool fits(List<Holding> l) => l.length > 1 && printed.any((v) => _near(v, l.fold(0.0, (t, h) => t + h.value), .02 * l.length + 1));
  if (!fits(all)) {
    // Some statements list the same holding in an overview and again in its account.
    final seen = <String>{}, once = [for (final h in all) if (seen.add('${h.isin} ${h.name} ${h.units} ${h.value}')) h];
    if (fits(once)) all = once;
  }
  final checked = fits(all);
  final days = [
    for (final s in [r'\b(?:as on|as of|nav on|value on|valuation on)\b[\s:]*([^\n]{6,24})', r'\bto\b[\s:]*([^\n]{6,24})'])
      for (final m in _p(s).allMatches(s.startsWith(r'\bto') ? head : text)) dayIn(m[1]!),
  ].where((d) => d.isNotEmpty && d.compareTo(today) <= 0).toList();
  return Report(source: demat ? cas : fundCas, day: days.isEmpty ? today : days.reduce((a, b) => b.compareTo(a) > 0 ? b : a), holdings: _together(all), checked: checked);
}

/// The same thing in two folios or accounts is one holding.
List<Holding> _together(List<Holding> all) {
  final by = <String, Holding>{};
  for (final h in all) {
    final k = h.isin.isEmpty ? h.name.toLowerCase() : h.isin, o = by[k];
    if (o == null) {
      by[k] = h;
      continue;
    }
    o
      ..units += h.units
      ..value += h.value
      ..pledged += h.pledged
      ..invested = o.invested == null || h.invested == null ? null : o.invested! + h.invested!
      ..price ??= h.price;
  }
  return by.values.toList();
}

/// A registrar's statement with all transactions: each scheme ends with its units, cost and value.
List<Holding> _folios(List<TextLine> lines) {
  final out = <Holding>[];
  var head = '', isin = '', open = false;
  double? after(String s, String label) => switch (_p('$label[^\\d]{0,12}([\\d,]+(?:\\.\\d+)?)').firstMatch(s)) { final m? => numberIn(m[1]!), _ => null };
  for (final (i, l) in lines.indexed) {
    final t = l.text;
    if (_p(r'folio no').hasMatch(t)) {
      head = isin = '';
      open = true;
      continue;
    }
    if (_p(r'opening unit balance|^\s*date\b.*(amount|units)').hasMatch(t)) open = false;
    if (_p(r'isin\s*:|registrar\s*:').hasMatch(t)) {
      if (!open) head = isin = '';
      open = true;
    }
    if (open && !_p(r'^\s*(nominee|pan\b|kyc|page\b)').hasMatch(t)) {
      head = '$head $t';
      isin = _isin.firstMatch(head)?[0] ?? isin;
    }
    if (!_p('closing unit balance').hasMatch(t)) continue;
    open = false;
    final end = StringBuffer(t);
    for (var k = i + 1; k < lines.length && k < i + 4 && !_p('folio no|registrar|closing unit').hasMatch(lines[k].text); k++) {
      end.write(' ${lines[k].text}');
    }
    final s = '$end', units = after(s, 'closing unit balance') ?? 0, price = after(s, r'nav on\s+\S+'), value = after(s, r'(?:market value|valuation) on\s+\S+') ?? units * (price ?? 0), cost = after(s, 'total cost value');
    if (units > 0 && value > 0) {
      final name = _schemeName(head);
      out.add(Holding(name, isin: isin, type: 'Mutual fund', asset: funds, units: units, invested: cost, value: value, price: price));
    }
    head = isin = '';
  }
  return out;
}

/// "B123DG-Parag Parikh Flexi Cap Fund - Direct Plan - Growth (Non-Demat) - ISIN: …(Advisor: …) Registrar : CAMS"
String _schemeName(String s) {
  final t = s.replaceFirst(_p(r'[-\s]*\bISIN\b.*'), '').replaceFirst(_p(r'\(?\s*(advisor|registrar)\s*:.*'), '').trim();
  // The holder's name can stand before the code of the scheme.
  final code = RegExp(r'(?:^|\s)[A-Z0-9]{2,12}\s?-\s?(?=[A-Za-z])').firstMatch(t);
  return tidyName(code == null ? t : t.substring(code.end));
}

final _titleLine = _p(r'company name|isin description|scheme name|market price|\barn code|face value|no\.? of|value in\b|cumulative|\(units\)|per unit|frozen|unrealised|\btotal\b|\bpage \d|portfolio value');

/// Tables with an ISIN in each row. Finds the units, price and value by what they multiply to, so the order of the columns does not matter much.
List<Holding> _held(List<TextLine> lines, bool costFirst) {
  var moves = false;
  final rows = <({TextLine line, String isin})>[], rest = <TextLine>[];
  for (final l in lines) {
    final t = l.text;
    if (_p(r'holding statement|holdings?\s+as\s+on|units held|mutual fund folios \(f\)|statement of holdings?|value of holdings?').hasMatch(t)) {
      moves = false;
    } else if (_p(r'statement of transactions?|transactions? (details|statement|for the period)|\bopening balance\b').hasMatch(t)) {
      moves = true;
    }
    if (moves) continue;
    final m = _isinHere.firstMatch(t);
    if (m == null && _titleLine.hasMatch(t)) continue;
    m == null ? rest.add(l) : rows.add((line: l, isin: m[0]!));
  }
  final out = <Holding>[];
  for (final (i, r) in rows.indexed) {
    final l = r.line, before = i > 0 && rows[i - 1].line.page == l.page ? rows[i - 1].line : null, next = i + 1 < rows.length && rows[i + 1].line.page == l.page ? rows[i + 1].line : null;
    // Lines of wrapped cells belong to the nearest ISIN, up to a few lines away.
    final near = [
      for (final x in rest)
        if (x.page == l.page && (x.y - l.y).abs() < l.height * 6 && (before == null || x.y - before.y > l.y - x.y) && (next == null || next.y - x.y >= x.y - l.y - 1)) x,
    ];
    final at = l.text.indexOf(r.isin) + r.isin.length;
    var found = _owned(_numbers(l.text.substring(at)), costFirst);
    if (found == null) {
      final below = near.where((x) => x.y > l.y).map((x) => x.text).join(' ');
      found = _owned([..._numbers(l.text.substring(at)), ..._numbers(below)], costFirst);
    }
    if (found == null) continue;
    final raw = _nameAt(l, at, near), name = tidyName(raw.replaceFirst(RegExp(r'^[A-Z0-9]{1,8} - (?=\w)'), '')), fund = r.isin.startsWith('INF') && !_etf.hasMatch(raw), asset = _assetOf(r.isin, raw);
    out.add(Holding(name.isEmpty ? r.isin : name, isin: r.isin, type: fund ? 'Mutual fund' : asset == shares ? (r.isin.startsWith('INF') ? 'ETF' : 'Share') : 'Bond', asset: asset, units: found.units, invested: found.cost, value: found.value, price: found.price));
  }
  return out;
}

/// Finds units × price = value in the numbers of one row, and what was paid if that is there too.
({double units, double price, double value, double? cost})? _owned(List<double> n, bool costFirst) {
  ({double units, double price, double value, double? cost})? best;
  var most = 0.0;
  for (final (i, u) in n.indexed) {
    final pairs = <(int, double, double)>[
      for (var j = i + 1; j < n.length - 1; j++)
        for (final k in [j + 1, j + 2]) if (k < n.length && _times(u, n[j], n[k])) (j, n[j], n[k]),
    ];
    if (pairs.isEmpty) continue;
    final last = pairs.last;
    double? cost;
    if (pairs.length > 1 && pairs.first.$1 != last.$1) {
      cost = pairs.first.$3;
    } else {
      // Price, amount invested, value.
      final a = last.$1, gap = a + 2 < n.length && !_times(u, n[a], n[a + 1]) ? n[a + 1] : null;
      cost = gap ?? (costFirst && i > 0 ? n[i - 1] : null);
    }
    // A face value or a repeated price can also fit once. More that fits, and then the larger value, is the real one.
    final score = pairs.length * 1e13 + last.$3;
    if (score >= most) {
      most = score;
      best = (units: u, price: last.$2, value: last.$3, cost: cost);
    }
  }
  return best;
}

String _nameAt(TextLine l, int at, List<TextLine> near) {
  bool words(String s) => RegExp('[A-Za-z]{3}').hasMatch(s) && !RegExp(r'^[A-Z0-9&-]+\.(NSE|BSE)\b').hasMatch(s) && !_p(r'^(isin|page|total|sub|folio|arn-|not available|nil|kyc|ucc|note)\b').hasMatch(s);
  final all = phrasesOf(l), from = at <= l.x0.length && at > 0 ? l.x1[at - 1] : 0.0;
  String clean(String s) => s.replaceAll(_isinHere, ' ').replaceAll(RegExp(r'(?<=\s)[\d,]+\.\d+(\s+[\d,.]+)*\s*$'), '').trim();
  final right = [for (final p in all) if (p.x1 > from && words(clean(p.text))) (text: clean(p.text), x0: p.x0, x1: p.x1)], left = [for (final p in all) if (p.x1 <= from && words(clean(p.text))) (text: clean(p.text), x0: p.x0, x1: p.x1)];
  // The name stands on one side of the ISIN, and the other side can hold a short word such as DIRECT.
  final main = [...right.take(1), ...left.reversed.take(1)].fold<({String text, double x0, double x1})?>(null, (a, b) => a == null || b.text.length > a.text.length ? b : a);
  bool under(({String text, double x0, double x1}) p) => main == null ? p.x0 < 400 : (p.x0 - main.x0).abs() < l.height * 3;
  String side(bool up) => [
    for (final x in near)
      if (up ? x.y < l.y : x.y > l.y)
        for (final p in phrasesOf(x)) if (under(p) && words(clean(p.text)) && !_p(r'\btotal\b|value in|as on|statement|market price').hasMatch(p.text)) clean(p.text),
  ].take(3).join(' ');
  return '${side(true)} ${main?.text ?? ''} ${side(false)}'.trim();
}

// ---- Reports of brokers ----

enum _Is { name, isin, units, more, average, invested, price, value, open, type, folio, buyDay, sellDay, buy, sell, profit, short, long, longPlain, charge }

final _headings = <(_Is?, RegExp)>[
  (null, _p(r'%|percent|\bpct\b|\bnet chg|\bday chg|day.?s|1d |xirr|return|turnover|unreali[sz]ed.*pct|intra-?day|52|taxable|fair market|\bfmv\b|grandfather|long term\)|discrepant|early')),
  (_Is.isin, _p(r'^isin')),
  (_Is.open, _p(r'^open |unreali[sz]ed|closing (date|value)|\bas on\b')),
  (_Is.buyDay, _p(r'^(entry|buy|purchase|acquisition|open)[a-z ]*date|date of (purchase|acquisition)|^purchased on')),
  (_Is.sellDay, _p(r'^(exit|sell|sale|redeem|redemption|close|transfer)[a-z ]*date|date of (sale|transfer|redemption)|^sold on')),
  (_Is.short, _p(r'^short.?term|^stcg')),
  (_Is.longPlain, _p(r'^long.?term.*without|^ltcg.*without')),
  (_Is.long, _p(r'^long.?term|^ltcg')),
  (_Is.profit, _p(r'^income from transfer|^(net )?(reali[sz]ed|booked) ?(p&l|p/l|pnl|profit|gain)|^(net |total |gross )?(profit|p&l|p/l|pnl)( ?(/|and|&|or) ?loss)?\b|^(capital |total )?gains?( ?/ ?loss)?$|^gain ?/ ?loss')),
  (_Is.charge, _p(r'^(brokerage|exchange transaction|transaction charge|ipft|sebi|cgst|sgst|igst|gst|stamp|stt|ctt|security transaction|securities transaction|other charge|total charges|charges)')),
  (_Is.buy, _p(r'^(total )?(buy|purchase|acquisition|entry)[a-z ]*(value|amount|cost)|^cost of acquisition')),
  (_Is.sell, _p(r'^(total )?(sell|sale|exit|redeem|redemption)[a-z ]*(value|amount|consideration)|^(sale )?consideration')),
  (null, _p(r'^(buy|sell|sale|purchase|redeem|redemption|entry|exit)[a-z ]*(price|rate|nav|qty|quantity|units)$')),
  (_Is.average, _p(r'av(era)?g|^cost price|^buy price|^cost per|^purchase price|^unit cost')),
  (_Is.invested, _p(r'^(total )?(invest|cost value|cost$|total cost|buy value|purchase value|holding cost|value at cost|amount invested|book value)|^inv\.? ?(val|amt|amount)|value at cost|^cost of holding|^cost basis')),
  (_Is.more, _p(r'pledged|^t1|t\+1|unsettled|collateral')),
  (null, _p(r'long.?term|lock|blocked|earmark|^free|in transit|frozen')),
  (_Is.units, _p(r'^(quantity available|available q|total q|net q|holding q|balance|closing unit|units?$|no\.? of (units|shares)|qty|quantity|shares$|unit balance|matched q|units (held|sold))')),
  (_Is.price, _p(r'ltp|cmp|last (traded )?price|current (market )?(price|nav|rate)|market (price|rate)|closing price|close price|^nav\b|^price$|latest nav|previous clos|prev')),
  (_Is.value, _p(r'^(current|market|present|holding|closing|total|cur\.?) ?(market )?val|^value|^valuation|market value|^mkt')),
  (_Is.folio, _p(r'folio')),
  (_Is.name, _p(r'^(stock|scrip|trading|trade)?[ _]?symbol|^(stock|scrip|scheme|fund|company|security|instrument|share|script|contract|mutual fund)( name)?$|^name|^(scrip|security|company|scheme|instrument)[ /]|description|^particulars|asset name|^(crypto|coin|token|asset|vda)( ?(name|currency|asset))?$')),
  (_Is.type, _p(r'^sector|instrument type|^category|sub.?category|asset (class|type)|^type|industry')),
];

_Is? _role(String s) {
  final t = s.replaceAll(RegExp(r'[\s_]+'), ' ').trim();
  return t.length < 2 || t.length > 70 || numberIn(t) != null ? null : _headings.where((h) => h.$2.hasMatch(t)).firstOrNull?.$1;
}

/// Names that only a report's own text or its file name would have. Funds are called after some of the others, so those need more words.
final _brokers = <(String, RegExp)>[
  ('Zerodha', _p(r'zerodha|\bkite\b|quantity pledged \(margin\)|tradewise exits|\bcoin\b')),
  ('Groww', _p(r'groww|nextbillion')), ('Upstox', _p(r'upstox|rksv')), ('Angel One', _p(r'angel (one|broking)|angelone')), ('Dhan', _p(r'\bdhan\b|moneylicious|raise securities')), ('INDmoney', _p(r'ind ?money|indstocks')),
  ('ICICI Direct', _p(r'icici ?direct|icici securities')), ('HDFC Securities', _p(r'hdfc (securities|sky)|hdfcsec')), ('Kotak Securities', _p(r'kotak (securities|neo)|kotaksecurities')), ('SBI Securities', _p('sbi ?(securities|cap)|sbicapsec')),
  ('Axis Direct', _p('axis ?(direct|securities)')), ('5paisa', _p('5 ?paisa')), ('Motilal Oswal', _p(r'motilal oswal financial|\bmofsl\b|riise')), ('Sharekhan', _p('sharekhan')), ('Paytm Money', _p('paytm ?money')), ('Fyers', _p('fyers')),
  ('Nuvama', _p('nuvama|edelweiss (broking|wealth)')), ('IIFL', _p('iifl')), ('Kuvera', _p('kuvera|arevuk')), ('ET Money', _p('et ?money')), ('Scripbox', _p('scripbox')), ('MF Central', _p('mf ?central')), ('Alice Blue', _p('alice ?blue')), ('Geojit', _p('geojit')),
  ('Anand Rathi', _p('anand ?rathi')), ('Nirmal Bang', _p('nirmal ?bang')), ('CoinDCX', _p('coin ?dcx')), ('CoinSwitch', _p('coin ?switch')), ('WazirX', _p('wazir ?x')), ('ZebPay', _p('zeb ?pay')), ('Mudrex', _p('mudrex')), ('KoinX', _p('koin ?x')), ('Binance', _p('binance')), ('Delta Exchange', _p('delta exchange')),
  ('Vested', _p(r'\bvested\b')), ('Interactive Brokers', _p(r'interactive brokers|\bibkr\b')), ('Charles Schwab', _p('schwab')), ('Fidelity', _p(r'\bfidelity (investments|brokerage|netbenefits)|netbenefits')), ('Morgan Stanley', _p(r'stockplan ?connect|morgan stanley at work')), ('Choice', _p('choice (equity|broking)|finx')), ('Samco', _p('samco')), ('Shoonya', _p('shoonya|finvasia')), ('Religare', _p('religare')), ('Bajaj Broking', _p('bajaj (broking|financial securities)')),
];

/// The brokers to choose from when a report does not name one.
final List<String> brokers = [for (final b in _brokers) b.$1];
String? _broker(String s) => _brokers.where((b) => b.$2.hasMatch(s)).firstOrNull?.$1;

typedef _Table = ({Map<_Is, int> at, List<int> more, List<int> charges, String about, List<List<String>> rows});

/// Titles that say what the table below them is about.
final _telling = _p(r'term|intra|f&o|fno|future|option|commodit|mutual|\bmf\b|fund|equity|stock|share|\betf|reali|currency|debt|bond|holding|specul');
final _dollar = _p(r'\$|\busd\b'), _coin = _p(r'\bcrypto|\bcoins?\b(?! *(?:by|zerodha))|\btokens?\b|\bvda\b|virtual digital'), _exchanges = const {'CoinDCX', 'CoinSwitch', 'WazirX', 'ZebPay', 'Mudrex', 'KoinX', 'Binance', 'Delta Exchange'};

/// The side, the time and the number of a trade: a table with two of them lists what was bought and sold, not what is owned.
final _tradeColumns = [
  _p(r'^((trade|transaction|txn|order) ?type|(buy|b) ?/ ?(sell|s)|side|action|transaction|buy or sell)$'),
  _p(r'^(trade|transaction|txn|order|execution) ?(execution )?(date|time|day)( and time|time)?$|^order execution time$'),
  _p(r'^(trade|order|transaction|txn|exchange order|settlement) ?(id|no\.?|number|ref(erence)?( no\.?)?)$'),
];
bool _tradeList(List<String> head) => _tradeColumns.where((p) => head.any((c) => p.hasMatch(c.replaceAll(RegExp(r'[\s_]+'), ' ').trim()))).length > 1;
const tradebook = StatementProblem('This is a tradebook. It lists each time you bought and sold, not what you own now, so nothing is added. For what you own, choose your broker’s Holdings report. For your results, also in futures and options, choose Profit and loss or Tax P&L.');

/// Reads holdings or profits from the rows of a file. Null when it has neither, such as a bank statement.
Report? fromRows(List<List<String>> cells, String today, {String file = ''}) {
  if (cells.any((r) => r.firstOrNull == sheetMark && r[1] == 'LTCG')) {
    final all = cells.map((r) => r.join(' ')).join('\n'), r = _taxPack(cells, today, _broker('$file $all'.replaceAll(RegExp('[_-]'), ' ')) ?? '');
    if (r != null) return r;
  }
  final tables = <_Table>[], notes = <List<String>>[];
  var sheet = '', section = <String>[], head = <String>[], dollars = false, coins = false;
  _Table? on;
  var traded = false;
  for (final r in cells) {
    final full = [for (final c in r) if (c.isNotEmpty) c];
    if (r.firstOrNull == sheetMark) {
      sheet = r[1];
      section = [];
      on = null;
      continue;
    }
    final roles = r.map(_role).toList(), has = roles.toSet();
    final owns = has.contains(_Is.units) && (has.contains(_Is.average) || has.contains(_Is.invested) || has.contains(_Is.price) || has.contains(_Is.buy) || has.contains(_Is.value)) && (has.contains(_Is.value) || has.contains(_Is.price) || has.contains(_Is.invested));
    final sold = has.contains(_Is.profit) && (has.contains(_Is.sell) || has.contains(_Is.sellDay)) || has.contains(_Is.sell) && has.contains(_Is.buy) || has.contains(_Is.short) && (has.contains(_Is.long) || has.contains(_Is.longPlain));
    if (has.contains(_Is.units) && !sold && !has.contains(_Is.value) && _tradeList(full)) {
      traded = true;
      on = null;
      continue;
    }
    if ((has.contains(_Is.name) || has.contains(_Is.isin)) && (owns || sold) && full.every((c) => numberIn(c) == null)) {
      final at = <_Is, int>{};
      for (final (i, x) in roles.indexed) {
        if (x != null) at.putIfAbsent(x, () => i);
      }
      dollars = dollars || _dollar.hasMatch(full.join(' '));
      coins = coins || full.any(_coin.hasMatch);
      on = (at: at, more: [for (final (i, x) in roles.indexed) if (x == _Is.more) i], charges: [for (final (i, x) in roles.indexed) if (x == _Is.charge) i], about: '$sheet ${section.lastWhere(_telling.hasMatch, orElse: () => '')}', rows: []);
      tables.add(on);
      head = r;
      continue;
    }
    if (full.isEmpty) {
      continue;
    }
    // One or two cells are a title or a total, not a row of the table.
    if (on == null || full.length < 3 || r.length <= (on.at[_Is.name] ?? on.at[_Is.isin]!)) {
      if (full.length == 1) section = [if (on == null) ...section, full.single];
      notes.add(['$sheet ${section.lastOrNull ?? ''}', ...full]);
      // A title starts another part, whose heading may come again or not.
      if (full.length == 1) on = null;
      continue;
    }
    if (_p(r'^\s*(grand |sub ?)?total').hasMatch(full.first)) {
      notes.add([sheet, ...full]);
      continue;
    }
    if (head.join() != r.join()) {
      on.rows.add(r);
      dollars = dollars || full.any((c) => c == 'USD' || c.startsWith(r'$'));
    }
  }
  if (tables.isEmpty) return traded ? throw tradebook : null;
  final said = notes.map((n) => n.join(' ')).join('\n'), titles = tables.map((t) => t.about).join(' ');
  final source = _broker(file.replaceAll(RegExp('[_-]'), ' ')) ?? _broker(said) ?? _broker(titles) ?? cells.expand((r) => r).where((c) => c.length < 18).map((c) => _brokers.where((b) => b.$2.stringMatch(c) == c).firstOrNull?.$1).nonNulls.firstOrNull ?? _broker(cells.where((r) => r.map(_role).toSet().length > 4).map((r) => r.join(' ')).take(6).join(' ')) ?? (tables.any(_isKite) ? 'Zerodha' : '');
  bool sold(_Table t) => t.at.containsKey(_Is.sell) || t.at.containsKey(_Is.sellDay) || t.at.containsKey(_Is.short) || t.at.containsKey(_Is.profit) && t.at.containsKey(_Is.buy);
  final gains = [for (final t in tables) if (sold(t) && !(_p('unreali[sz]ed').hasMatch(t.about))) t], own = [for (final t in tables) if (!sold(t)) t];
  if (gains.isNotEmpty) {
    final r = _profits(gains, notes, source, today, file, abroad: dollars, coins: coins || _exchanges.contains(source));
    if (r != null) return dollars ? _inRupees(r) : r;
  }
  final held = _holdings(own, asset: coins || _exchanges.contains(source) ? crypto : dollars ? usShares : null);
  if (held.isEmpty) return null;
  final sums = [for (final n in notes) for (final c in n.skip(1)) numberIn(c)].nonNulls.toList(), sum = held.fold(0.0, (t, h) => t + h.value);
  final checked = sums.any((v) => _near(v, sum, .01 * held.length + 1)) || {for (final h in held) h.asset}.every((a) => sums.any((v) => _near(v, held.where((h) => h.asset == a).fold(0.0, (t, h) => t + h.value), .01 * held.length + 1)));
  final day = [for (final m in _p(r'\b(?:as on|as of|as at|date)\b[\s:]*(.{6,24})').allMatches('$file\n$said\n$titles')) dayIn(m[1]!)].where((d) => d.isNotEmpty && d.compareTo(today) <= 0).firstOrNull;
  final r = Report(source: source, day: day ?? today, holdings: held, checked: checked, yearSaid: day != null);
  return dollars ? _inRupees(r) : r;
}

/// Turns dollars into rupees with the rate in the app, which can be corrected before the report is added.
Report _inRupees(Report r) => Report(source: r.source, day: r.day, holdings: r.holdings, results: r.results, checked: r.checked, yearSaid: r.yearSaid, guessed: r.guessed, rate: 1).at(dollarRate);

/// Whether each table adds up to a figure in the report, as a whole or by its kinds of profit.
bool _printed(List<Map<Gain, double>> tables, List<double> printed) {
  bool has(double s) => s.abs() < 1 || printed.any((v) => _near(v, s, 1));
  double all(Map<Gain, double> t) => t.values.fold(0.0, (a, b) => a + b);
  final total = tables.fold(0.0, (t, x) => t + all(x));
  return total.abs() >= 1 && has(total) || tables.every((t) => has(all(t)) || t.values.every(has));
}

/// A tax report with a sheet for each kind of income, such as INDmoney's. Its list of foreign assets also has the US shares you hold, in rupees.
Report? _taxPack(List<List<String>> cells, String today, String source) {
  final sheets = <String, List<List<String>>>{};
  var on = <List<String>>[];
  for (final r in cells) {
    if (r.firstOrNull == sheetMark) {
      sheets[r[1]] = on = [];
    } else {
      final full = [for (final c in r) if (c.isNotEmpty) c];
      if (full.isNotEmpty) on.add(full);
    }
  }
  final long = sheets['LTCG'], short = sheets['STCG'], dividends = sheets['Dividend'] ?? const [], foreign = sheets['Schedule FA'] ?? const [];
  if (long == null || short == null) return null;
  final year = RegExp(r'20\d\d-\d\d').firstMatch(long.where((r) => _p('^(tax|financial) year').hasMatch(r.first)).firstOrNull?.join(' ') ?? '')?[0], results = <Gain, Result>{};
  if (year == null) return null;
  void add(Gain g, double v) {
    if (v == 0) return;
    results.putIfAbsent(g, () => Result(g, year, ''))
      ..profit += v
      ..trades = 1;
  }

  var fits = true;
  for (final (isLong, rows) in [(true, long), (false, short)]) {
    final at = rows.indexWhere((r) => _p('^asset ?- ?wise').hasMatch(r.first));
    var equity = true, sum = 0.0;
    for (final r in at < 0 ? const <List<String>>[] : rows.skip(at + 1)) {
      final v = r.length > 1 ? numberIn(r[1]) : null, name = r.first.replaceFirst(RegExp(r'^[\s-]+'), '');
      if (_p('^total').hasMatch(name)) {
        fits = fits && v != null && _near(v, sum, 1);
        break;
      }
      if (v == null) {
        equity = !_p('^non').hasMatch(name);
        continue;
      }
      sum += v;
      add(_p(r'^us\b').hasMatch(name) ? (isLong ? Gain.usLong : Gain.usShort) : !equity ? (name.startsWith('Mutual') ? (isLong ? Gain.debtLong : Gain.debtShort) : isLong ? Gain.otherLong : Gain.otherShort) : name.startsWith('Mutual') ? (isLong ? Gain.fundsLong : Gain.fundsShort) : isLong ? Gain.sharesLong : Gain.sharesShort, v);
    }
  }
  final end = dividends.indexWhere((r) => _p('^total').hasMatch(r.first)), us = dividends.indexWhere((r) => _p('^dividends from us').hasMatch(r.first));
  for (final r in dividends.take(max(0, end))) {
    final v = r.length > 1 ? numberIn(r[1]) : null;
    if (v != null) add(_p(r'^us\b').hasMatch(r.first) ? Gain.usDividends : Gain.dividends, v);
  }
  final taken = us < 0 ? null : dividends.skip(us).where((r) => _p('^total').hasMatch(r.first) && r.length > 3).firstOrNull;
  if (taken != null) add(Gain.foreignTax, numberIn(taken.last) ?? 0);

  final held = <String, Holding>{};
  final head = foreign.where((r) => r.any((c) => _p('^name of the entity').hasMatch(c)) && r.any((c) => _p('^closing').hasMatch(c))).firstOrNull;
  if (head != null) {
    int of(String s) => head.indexWhere((c) => _p(s).hasMatch(c));
    final name = of('^name of the entity'), kind = of('^nature of entity'), paid = of('^initial value'), left = of('^closing');
    for (final r in foreign.skip(foreign.indexOf(head) + 1).where((r) => r.length == head.length)) {
      final v = numberIn(r[left]) ?? 0, cost = paid < 0 ? null : numberIn(r[paid]);
      if (v <= 0) continue;
      final h = held.putIfAbsent(r[name], () => Holding(tidyName(r[name]), type: kind >= 0 && r[kind] == 'ETF' ? 'US-listed ETF' : 'US share', asset: usShares, units: 0, invested: 0, value: 0));
      h
        ..value += v
        ..invested = cost == null || h.invested == null ? null : h.invested! + cost;
    }
  }
  if (results.isEmpty && held.isEmpty) return null;
  // Days here are written day first.
  final days = [for (final r in long.take(12)) if (r.length > 2) tableDay(r[2], today)].where((d) => d.isNotEmpty && d.compareTo(today) <= 0);
  return Report(source: source, day: days.fold(days.firstOrNull ?? today, (a, b) => b.compareTo(a) > 0 ? b : a), holdings: held.values.toList(), results: results.values.toList(), checked: fits, allFunds: long.any((r) => r.first == 'Mutual Funds' && r.length > 1 && _p('all brokers').hasMatch(r[1])));
}

/// Kite's own short headings.
bool _isKite(_Table t) => t.at.containsKey(_Is.average) && t.at.containsKey(_Is.price) && t.rows.isNotEmpty && !t.at.containsKey(_Is.isin) && t.about.trim().isEmpty && t.at[_Is.name] == 0 && t.at[_Is.units] == 1 && t.at[_Is.average] == 2 && t.at[_Is.price] == 3;

/// With [asset], everything is of that kind.
List<Holding> _holdings(List<_Table> tables, {String? asset}) {
  final every = asset;
  final all = <Holding>[], seen = <String>{};
  for (final t in tables) {
    final here = <Holding>[], fundTable = _p(r'mutual|\bmf\b|scheme').hasMatch(t.about) || t.at.containsKey(_Is.folio);
    for (final r in t.rows) {
      String cell(_Is k) => t.at[k] == null || t.at[k]! >= r.length ? '' : r[t.at[k]!];
      double? n(_Is k) => numberIn(cell(k));
      final isin = _isin.firstMatch(cell(_Is.isin))?[0] ?? '', name = cell(_Is.name).isEmpty ? isin : cell(_Is.name), more = [for (final i in t.more) if (i < r.length) numberIn(r[i]) ?? 0].fold(0.0, (a, b) => a + b);
      var units = n(_Is.units) ?? 0;
      if (name.isEmpty || _p(r'^(grand )?total').hasMatch(name)) continue;
      final value0 = n(_Is.value), average = n(_Is.average), paid = n(_Is.invested) ?? n(_Is.buy);
      // Shares on their way or pledged are still yours. Some brokers count them in, which the value or the cost shows.
      if (more > 0) {
        final price = n(_Is.price);
        final apart = value0 != null && price != null ? !_times(units, price, value0) || units == 0 : paid != null && average != null ? !_times(units, average, paid) || units == 0 : true;
        if (apart) units += more;
      }
      final value = value0 ?? units * (n(_Is.price) ?? 0), invested = paid ?? (average == null ? null : average * units);
      if (units <= 0 || value <= 0 && (invested ?? 0) <= 0) continue;
      final kind = cell(_Is.type), asset = every ?? _assetOf(isin, '$name $kind', fund: fundTable && !_etf.hasMatch('$name $kind') || isin.isEmpty && _p(r'\bfund\b').hasMatch(name) && !_etf.hasMatch(name));
      here.add(Holding(tidyName(name), isin: isin, type: every != null ? (every == crypto ? 'Crypto' : 'US share') : kind.isEmpty || kind.length > 40 ? (asset == funds ? 'Mutual fund' : asset == shares ? (_etf.hasMatch(name) ? 'ETF' : 'Share') : 'Bond') : kind, asset: asset, units: units, invested: invested, value: value > 0 ? value : 0, price: n(_Is.price) ?? (value > 0 ? value / units : null), pledged: more > 0 && value > 0 && units > 0 ? value / units * _pledged(t, r) : 0));
    }
    String key(Holding h) => h.isin.isEmpty ? h.name.toLowerCase() : h.isin;
    // A sheet that puts the others together says nothing new.
    if (here.isNotEmpty && seen.isNotEmpty && here.every((h) => seen.contains(key(h)))) continue;
    seen.addAll(here.map(key));
    all.addAll(here);
  }
  return _together(all);
}

double _pledged(_Table t, List<String> r) => t.more.where((i) => i < r.length).map((i) => numberIn(r[i]) ?? 0).fold(0, (a, b) => a + b);

final _option = _p(r'\d(ce|pe)$|\b(ce|pe|call|put)\b(?!.*\bfund\b)'), _future = _p(r'\d\d[a-z]{3}\d*fut$|\bfut(ures?)?\b(?!.*\bfund\b)');

/// Profits by kind and month. Tables with a sale date win, because the others only sum them up again.
Report? _profits(List<_Table> tables, List<List<String>> notes, String source, String today, String file, {bool abroad = false, bool coins = false}) {
  final dated = tables.where((t) => t.at.containsKey(_Is.sellDay) && t.rows.isNotEmpty).toList(), use = dated.isEmpty ? tables : dated, by = <String, Result>{}, said = notes.map((n) => n.join(' ')).join('\n');
  final all = '$file\n$said\n${tables.map((t) => t.about).join('\n')}', period = _p(r'from\s+(\S+(?: \S+ \d{4})?)\s+(?:to|till|-)\s+(\S+(?: \S+ \d{4})?)').firstMatch(all), to = period == null ? '' : dayIn(period[2]!), fy = _p(r'(?:fy|year|a\.?y)?\D{0,3}(20\d\d)\s?[-/–]\s?(?:20)?(\d\d)\b(?![-/]\d)').firstMatch(all);
  final ofFy = fy == null || int.parse(fy[2]!) != (int.parse(fy[1]!) + 1) % 100 ? '' : '${fy[1]}-${fy[2]}';
  final year = to.isNotEmpty ? yearOf(to) : ofFy.isNotEmpty ? ofFy : yearOf(today);
  var guessed = false, last = '', anyDay = false;
  Result of(Gain g, String y, String m) => by['$g $y $m'] ??= Result(g, y, m);
  final printed = [for (final n in notes) for (final c in n.skip(1)) numberIn(c)].nonNulls.toList(), sums = <Map<Gain, double>>[], seen = <String>{};
  for (final t in use) {
    final sum = <Gain, double>{};
    if (dated.isEmpty && t.rows.isNotEmpty && !seen.add(t.rows.map((r) => r.join('|')).join('\n'))) continue;
    for (final r in t.rows) {
      String cell(_Is k) => t.at[k] == null || t.at[k]! >= r.length ? '' : r[t.at[k]!];
      double? n(_Is k) => numberIn(cell(k));
      final name = cell(_Is.name), isin = _isin.firstMatch(cell(_Is.isin))?[0] ?? '', a = tableDay(cell(_Is.buyDay), today), b = tableDay(cell(_Is.sellDay), today);
      if (name.isEmpty && isin.isEmpty || _p(r'^(grand )?total').hasMatch(name)) continue;
      final y = b.isEmpty ? year : yearOf(b), m = b.isEmpty ? '' : b.substring(0, 7);
      if (b.isNotEmpty) anyDay = true;
      if (b.compareTo(last) > 0) last = b;
      final fees = [for (final i in t.charges) if (i < r.length) (numberIn(r[i]) ?? 0).abs()].fold(0.0, (x, y) => x + y), about = t.about, kind = cell(_Is.type);
      void add(Gain g, double v, {bool first = true}) {
        final x = of(g, y, m)..profit += v;
        if (first) {
          x.trades++;
          x.charges += fees;
        }
        sum[g] = (sum[g] ?? 0) + v;
      }

      final title = _p(r'equity|stock|share|\betf').hasMatch(about) && !_p(r'mutual|\bmf\b|scheme').hasMatch(about);
      final fund = !title && isin.startsWith('INF') && !_etf.hasMatch(name) || _p(r'mutual|\bmf\b|scheme').hasMatch(about) || t.at.containsKey(_Is.folio) || isin.isEmpty && _p(r'\bfund\b').hasMatch(name);
      bool other() {
        final k = '$kind $name';
        if (_p('equity|elss').hasMatch(kind)) return false;
        if (fund) guessed = true;
        return _notEquity.hasMatch(k);
      }

      // Funds have one column for each kind of gain.
      final short = n(_Is.short), long = n(_Is.longPlain) ?? n(_Is.long);
      if (t.at.containsKey(_Is.short)) {
        final o = other();
        if ((short ?? 0) != 0) add(o ? (fund ? Gain.debtShort : Gain.otherShort) : fund ? Gain.fundsShort : Gain.sharesShort, short!);
        if ((long ?? 0) != 0) add(o ? (fund ? Gain.debtLong : Gain.otherLong) : fund ? Gain.fundsLong : Gain.sharesLong, long!, first: (short ?? 0) == 0);
        continue;
      }
      final buy = n(_Is.buy), sell = n(_Is.sell), v = n(_Is.profit) ?? (buy != null && sell != null ? sell - buy : null);
      if (v == null || v == 0 && (sell ?? 0) == 0) continue;
      if (coins) {
        add(v < 0 ? Gain.cryptoLoss : Gain.crypto, v);
        continue;
      }
      if (_option.hasMatch(name) || _future.hasMatch(name) || _p(r'\bf&o\b|\bfno\b|futures|options|derivative').hasMatch(about) && isin.isEmpty) {
        final goods = _p(r'commodit|\bmcx\b').hasMatch(about) || _p(r'^(crude|gold|silver|naturalgas|copper|zinc|aluminium|lead|nickel|menthaoil|cotton)').hasMatch(name) && !_p('bees|etf').hasMatch(name), option = _option.hasMatch(name) || !_future.hasMatch(name) && _p('option').hasMatch(about) && !_p('future').hasMatch(about);
        add(goods ? (option ? Gain.commodityOptions : Gain.commodityFutures) : option ? Gain.options : Gain.futures, v);
        continue;
      }
      if (abroad) {
        // Shares listed abroad are long term after two years.
        if (a.isEmpty || b.isEmpty) guessed = true;
        final held = a.isNotEmpty && b.isNotEmpty ? b.compareTo(addMonths(a, 24, int.parse(a.substring(8)))) > 0 : _p('long.?term').hasMatch(about) && !_p('short.?term').hasMatch(about);
        add(held ? Gain.usLong : Gain.usShort, v);
        continue;
      }
      if (_p('intra-?day|speculat').hasMatch(about) || a.isNotEmpty && a == b && !fund && !_p(r'term|\betf').hasMatch(about)) {
        add(Gain.intraday, v);
        continue;
      }
      final longHeld = _p(r'long.?term').hasMatch(about) && !_p(r'short.?term').hasMatch(about) || !_p(r'short.?term').hasMatch(about) && a.isNotEmpty && b.isNotEmpty && b.compareTo(addMonths(a, 12, int.parse(a.substring(8)))) > 0;
      if (a.isEmpty && !_p('(short|long).?term').hasMatch(about)) guessed = true;
      final o = _p(r'non.?equity|debt').hasMatch(about) || other();
      add(o ? (fund ? (longHeld ? Gain.debtLong : Gain.debtShort) : longHeld ? Gain.otherLong : Gain.otherShort) : fund ? (longHeld ? Gain.fundsLong : Gain.fundsShort) : longHeld ? Gain.sharesLong : Gain.sharesShort, v);
    }
    sums.add(sum);
  }
  if (by.isEmpty) return null;
  final list = by.values.toList();
  // Without charges next to each trade, take the ones the report sums up, once for each part.
  if (list.every((r) => r.charges == 0)) {
    final parts = <String, double>{};
    for (final n in notes) {
      final v = n.length == 3 ? numberIn(n[2]) : null;
      if (v != null && _p(r'^(total )?(charges|charges? and taxes|brokerage and charges)$').hasMatch(n[1])) parts.putIfAbsent(n[0], () => v.abs());
    }
    for (final MapEntry(key: k, value: v) in parts.entries) {
      bool fo(Gain g) => g.index >= Gain.options.index && g.index <= Gain.commodityFutures.index;
      final wantFo = _p(r'f&o|fno|future|option|commodit').hasMatch(k), to = list.where((r) => fo(r.gain) == wantFo).firstOrNull ?? list.first;
      to.charges += v;
    }
  }
  for (final n in notes) {
    final v = n.length == 3 ? numberIn(n[2]) : null;
    if (v != null && v != 0 && _p('^total dividend').hasMatch(n[1])) list.add(Result(Gain.dividends, year, '')..profit = v);
  }
  final fits = _printed(sums, printed);
  return Report(source: source, day: to.isNotEmpty && to.compareTo(today) <= 0 ? to : last.isNotEmpty ? last : today, results: list, checked: fits, yearSaid: anyDay || to.isNotEmpty || ofFy.isNotEmpty, guessed: guessed);
}
