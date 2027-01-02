import 'dart:convert';

import 'imports.dart';
import 'invest.dart';
import 'json.dart';

// Puts an investment report into finance.json, so that nothing counts twice.

/// What the groups of holdings are called, by kind.
const groupNames = {shares: 'Indian shares and ETFs', funds: 'Mutual funds', usShares: 'US shares', retirement: 'EPF, PPF and NPS', crypto: 'Crypto', '': 'Bonds and others'};
double _r2(double v) => (v * 100).roundToDouble() / 100;
num _money(double v) => plain(_r2(v));

/// Whose report a holding came from. Files made elsewhere have it in the name of the group, such as "Mutual funds (held in Zerodha)".
String _from(Json h) => str(h, 'source').isNotEmpty ? str(h, 'source') : RegExp(r'\((?:held in )?(.+)\)').firstMatch(str(h, 'group'))?[1] ?? '';

/// What one report replaces: everything of a kind. Passbooks of the provident fund are kept by employer.
String _slot(String source, String asset, String name) => source == epf || source == ppf || source == ssy ? '$asset $name' : asset;
bool _isCas(Json h) => h['source'] == cas || h['source'] == fundCas;

/// Works out what [r] changes in [file]. [source] is the broker you chose, and [year] the financial year when the report does not say it.
Import investOf(String file, Report r, String source, int now, {String year = ''}) {
  final f = jsonDecode(file) as Json, was = {for (final k in investSections) k: f[k]}, before = holdingsDay(f);
  final newer = {for (final h in (list(f, 'holdings') ?? const []).cast<Json>()) if (_from(h) == source && str(h, 'as_of').compareTo(r.day) > 0) _slot(source, str(h, 'asset'), str(h, 'name'))}, held = [for (final h in r.holdings) if (!newer.contains(_slot(source, h.asset, h.name))) h];
  if (held.isNotEmpty) _own(f, r, held, source);
  if (r.results.isNotEmpty) _gains(f, r, source, year);
  // The clock of the file has seconds, and an undo right after must still win.
  Json part(Json sections, int at) => {'format': 'personal-finance', 'version': 1, 'part': true, 'updated_at': iso(at), 'accounts': <dynamic>[], 'categories': <dynamic>[], 'transactions': <dynamic>[], 'sections': sections};
  bool changed(String k) => jsonEncode(f[k]) != jsonEncode(was[k]);
  return (
    part: jsonEncode(part({for (final k in investSections) if (changed(k)) k: f[k], 'holdings_day': holdingsDay(f)}, now)),
    undo: jsonEncode(part({for (final k in investSections) if (changed(k)) k: was[k], 'holdings_day': before}, now + 1000)),
    added: r.holdings.length + r.results.fold(0, (t, x) => t + x.trades), known: 0, pay: 0,
  );
}

/// Whose holdings are really a list of trades: older versions took each trade of a tradebook for something you still own. Such rows have a price, but nothing about what you paid, which every report of a broker's holdings tells.
Set<String> tradesOf(Iterable<Json> holdings) {
  final by = <String, List<Json>>{};
  for (final h in holdings) {
    final s = str(h, 'source');
    if (brokers.contains(s) && const {shares, funds, ''}.contains(str(h, 'asset'))) (by[s] ??= []).add(h);
  }
  return {for (final x in by.entries) if (x.value.length > 2 && x.value.every((h) => h['cost_known'] == false && h['latest_price'] != null && real(h, 'units') > 0)) x.key};
}

/// Takes those out. What an earlier report said about the same kinds comes back, as far as the file remembers it.
Import withoutTrades(String file, int now) {
  final f = jsonDecode(file) as Json, was = {for (final k in investSections) k: f[k]}, before = holdingsDay(f), all = (list(f, 'holdings') ?? const []).cast<Json>(), from = tradesOf(all);
  bool wrong(Json h) => from.contains(h['source']) && const {shares, funds, ''}.contains(str(h, 'asset'));
  final gone = all.where(wrong).toList(), kept = [for (final h in all) if (!wrong(h)) copyOf(h)], days = {for (final h in gone) '${h['as_of']} ${h['source']}'};
  final hist = [for (final h in (list(f, 'holdings_history') ?? const []).cast<Json>()) if (!days.contains('${h['date']} ${h['source']}')) h];
  for (final s in from) {
    for (final a in {for (final h in gone) if (h['source'] == s && str(h, 'asset').isNotEmpty) str(h, 'asset')}) {
      final mine = [for (final h in hist) if (h['asset'] == a && (h['source'] == s || str(h, 'source').isEmpty)) h], day = mine.fold('', (d, h) => str(h, 'date').compareTo(d) > 0 ? str(h, 'date') : d);
      for (final h in mine.where((h) => h['date'] == day)) {
        if (kept.any((k) => k['asset'] == a && k['name'] == h['name'])) continue;
        kept.add({'group': '${groupNames[a]} ($s)', 'name': h['name'], 'type': a == funds ? 'Mutual fund' : 'Share', if (real(h, 'units') > 0) 'units': h['units'], 'invested': h['invested'], 'value': h['value'], 'asset': a, if (str(h, 'isin').isNotEmpty) 'isin': h['isin'], 'as_of': day, 'source': s});
      }
    }
  }
  f
    ..['holdings'] = _settle(kept)
    ..['holdings_history'] = hist
    ..['holdings_as_of'] = {for (final h in kept) if (str(h, 'as_of').isNotEmpty) str(h, 'group'): str(h, 'as_of')}.entries.map((x) => '${x.key}: ${x.value}').join('; ');
  Json part(Json sections, int at) => {'format': 'personal-finance', 'version': 1, 'part': true, 'updated_at': iso(at), 'accounts': <dynamic>[], 'categories': <dynamic>[], 'transactions': <dynamic>[], 'sections': sections};
  const touched = ['holdings', 'holdings_as_of', 'holdings_history'];
  return (part: jsonEncode(part({for (final k in touched) k: f[k], 'holdings_day': holdingsDay(f)}, now)), undo: jsonEncode(part({for (final k in touched) k: was[k], 'holdings_day': before}, now + 1000)), added: gone.length, known: 0, pay: 0);
}

void _own(Json f, Report r, List<Holding> held, String source) {
  final old = (list(f, 'holdings') ?? const []).cast<Json>(), assets = {for (final h in held) _slot(source, h.asset, h.name)}, codes = {for (final h in held) h.isin}..remove('');
  bool goes(Json h) {
    final mine = _from(h), a = str(h, 'asset');
    // A report that is older than what is here does not push it out.
    if (str(h, 'as_of').compareTo(r.day) > 0 && mine != source) return false;
    return switch (source) {
      // It has everything in demat accounts and folios, so what an older report said about them is over.
      cas => a != usShares && a != retirement && a != crypto,
      fundCas => mine == fundCas || codes.contains(h['isin']) && a == funds,
      _ => mine == source && assets.contains(_slot(source, a, str(h, 'name'))),
    };
  }

  // Depositories do not know what you paid for shares. An older report may, as long as the number is still the same.
  final paid = {for (final h in old) if (h['cost_known'] != false && str(h, 'isin').isNotEmpty && real(h, 'units') > 0) str(h, 'isin'): (real(h, 'units'), real(h, 'invested'))};
  Json row(Holding h) {
    final p = paid[h.isin], cost = h.invested ?? (p != null && (p.$1 - h.units).abs() < .002 ? p.$2 : null);
    return {
      'group': '${groupNames[h.asset]} ($source)', 'name': h.name, 'type': h.type, if (h.units > 0) 'units': plain(h.units), if (cost != null && h.units > 0) 'average_price': _money(cost / h.units), if (h.price != null) 'latest_price': plain(h.price!),
      'invested': _money(cost ?? h.value), if (cost == null) 'cost_known': false, 'value': _money(h.value), if (h.pledged > 0) 'pledged_value': _money(h.pledged), if (h.pension > 0) 'pension_paid': _money(h.pension), if (h.asset.isNotEmpty) 'asset': h.asset, if (h.isin.isNotEmpty) 'isin': h.isin,
      'as_of': r.day, 'source': source,
    };
  }

  final all = [for (final h in old) if (!goes(h)) copyOf(h), for (final h in held) row(h)];
  f['holdings'] = _settle(all);
  final days = <String, String>{for (final h in (f['holdings'] as List).cast<Json>()) if (str(h, 'as_of').isNotEmpty) str(h, 'group'): str(h, 'as_of')};
  f['holdings_as_of'] = days.entries.map((x) => '${x.key}: ${x.value}').join('; ');
  final hist = [
    for (final h in (list(f, 'holdings_history') ?? const []).cast<Json>()) if (!(h['date'] == r.day && h['source'] == source)) h,
    for (final h in held) if (h.asset.isNotEmpty) {'date': r.day, 'asset': h.asset, 'name': h.name, if (h.isin.isNotEmpty) 'isin': h.isin, if (h.units > 0) 'units': plain(h.units), 'invested': _money(h.invested ?? h.value), 'value': _money(h.value), 'source': source},
  ];
  f['holdings_history'] = sorted(hist, (a, b) => str(a, 'date').compareTo(str(b, 'date')));
}

/// What a broker's own report lists is taken off the account statement's row, which covers all brokers together.
List<Json> _settle(List<Json> all) {
  final own = <String, double>{};
  for (final h in all) {
    if (!_isCas(h) && str(h, 'isin').isNotEmpty) own[str(h, 'isin')] = (own[str(h, 'isin')] ?? 0) + real(h, 'units');
  }
  final out = <Json>[];
  for (final h in all) {
    final less = _isCas(h) ? own[h['isin']] ?? 0 : 0.0, full = map(h, 'in_full');
    if (_isCas(h) && full != null) {
      h.addAll(full);
      h.remove('in_full');
    }
    if (less <= 0) {
      out.add(h);
      continue;
    }
    final units = real(h, 'units'), rest = units - less;
    if (rest <= units * .01) continue;
    out.add({...h, 'units': plain(double.parse(rest.toStringAsFixed(4))), 'invested': _money(real(h, 'invested') * rest / units), 'value': _money(real(h, 'value') * rest / units), 'in_full': {for (final k in const ['units', 'invested', 'value']) k: h[k]}});
  }
  return out;
}

const _us = 'US stocks and ETFs', _fo = 'Futures and options (F&O)', _sharesGroup = 'Indian equity investment (shares and ETFs held longer than a day)', _fundsGroup = 'Mutual funds', _day = 'Intraday shares (bought and sold the same day)';

/// Where each kind goes: group and item of the results, kind of tax, and the segment of a trading month.
const _places = <Gain, (String, String, String, String)>{
  Gain.sharesLong: (_sharesGroup, 'Shares and equity ETFs', 'equity_long_term', ''), Gain.sharesShort: (_sharesGroup, 'Shares and equity ETFs', 'equity_short_term', ''),
  Gain.otherLong: (_sharesGroup, 'Gold, silver, liquid and Nasdaq ETFs', 'other_long_term', ''), Gain.otherShort: (_sharesGroup, 'Gold, silver, liquid and Nasdaq ETFs', 'other_short_term', ''),
  Gain.debtLong: (_fundsGroup, 'Funds sold', 'other_long_term', ''), Gain.debtShort: (_fundsGroup, 'Funds sold', 'other_short_term', ''),
  Gain.fundsLong: (_fundsGroup, 'Funds sold', 'equity_long_term', ''), Gain.fundsShort: (_fundsGroup, 'Funds sold', 'equity_short_term', ''),
  Gain.options: (_fo, 'Stock and index options', 'fno', 'index_stock_options'), Gain.futures: (_fo, 'Stock and index futures', 'fno', 'index_stock_futures'),
  Gain.commodityOptions: (_fo, 'Commodity options', 'fno', 'commodity_options'), Gain.commodityFutures: (_fo, 'Commodity futures', 'fno', 'commodity_futures'),
  Gain.usLong: (_us, 'Sold, after charges', 'other_long_term', ''), Gain.usShort: (_us, 'Sold, after charges', 'other_short_term', ''), Gain.usDividends: (_us, 'Dividends', 'dividends', ''), Gain.foreignTax: ('', '', 'foreign_tax_paid', ''),
  Gain.crypto: ('Crypto', 'Sold', 'crypto', ''), Gain.cryptoLoss: ('Crypto', 'Sold', 'crypto_loss', ''), Gain.interest: ('', '', 'interest', ''),
  Gain.intraday: (_day, 'Trades', 'intraday', 'intraday_shares'), Gain.dividends: (_sharesGroup, 'Dividends', 'dividends', ''),
};
const _usNames = {Gain.usLong: 'US Stocks', Gain.usShort: 'US Stocks', Gain.usDividends: 'US shares', Gain.foreignTax: 'Tax taken on US dividends'};
const _taxNames = {'fno': 'F&O after charges', 'intraday': 'Intraday shares after charges', 'dividends': 'Indian shares', 'crypto': 'Crypto sold at a profit', 'crypto_loss': 'Crypto sold at a loss', 'interest': 'Bank interest'};

String _group(Gain g, String source) => _places[g]!.$1 == _us ? '$_us ($source)' : _places[g]!.$1;

void _gains(Json f, Report r, String source, String chosen) {
  String yearFor(Result x) => r.yearSaid || chosen.isEmpty ? x.year : chosen;
  final years = {for (final x in r.results) yearFor(x)}, kinds = {for (final x in r.results) _places[x.gain]!.$3};
  // A report on shares covers all their kinds of gain, also the ones with nothing sold.
  if (kinds.any((k) => k.endsWith('_term'))) kinds.addAll(const ['equity_long_term', 'equity_short_term', 'other_long_term', 'other_short_term']);
  if (kinds.contains('crypto') || kinds.contains('crypto_loss')) kinds.addAll(const ['crypto', 'crypto_loss']);
  final segments = {for (final x in r.results) if (_places[x.gain]!.$4.isNotEmpty) _places[x.gain]!.$4}, groups = {for (final x in r.results) _group(x.gain, source)}..remove('');
  if (kinds.contains('fno')) segments.addAll(const ['index_stock_options', 'index_stock_futures', 'commodity_options', 'commodity_futures']);
  final taxes = [for (final y in (list(f, 'tax_years') ?? const []).cast<Json>()) copyOf(y)];
  // Rows of files made elsewhere do not say whose they are. The tax figures of that year do.
  Set<String> told(String y, Set<String> k) => {for (final t in taxes) if (t['year'] == y) for (final i in (list(t, 'items') ?? const []).cast<Json>()) if (k.contains(i['kind'])) str(i, 'source')};
  final before = {for (final y in years) y: told(y, kinds)};
  // Some tax reports have the funds of all brokers. With one of those here, the funds of a single broker would count twice.
  // The tax office's list does the same with dividends.
  final known = {for (final t in taxes) for (final i in (list(t, 'items') ?? const []).cast<Json>()) if (i['covers_all'] == true && i['source'] != source) '${t['year']} ${i['kind'] == 'dividends' ? 'dividends' : 'funds'}'};
  bool twice(Result x) => fundGains.contains(x.gain) && !r.allFunds && known.contains('${yearFor(x)} funds') || x.gain == Gain.dividends && known.contains('${yearFor(x)} dividends');
  final adds = [for (final x in r.results) if (!twice(x)) x], allDividends = source == ais && adds.any((x) => x.gain == Gain.dividends);
  bool covered(Json i) => r.allFunds && str(i, 'name').startsWith('Mutual funds') || allDividends && i['kind'] == 'dividends' && i['name'] == _taxNames['dividends'];

  final results = [for (final x in (list(f, 'realised_results') ?? const []).cast<Json>()) copyOf(x)];
  for (final y in years) {
    final alone = before[y]!.length == 1 && before[y]!.single == source, shared = before[y]!.length > 1 && before[y]!.contains(source);
    for (final x in results) {
      if (r.allFunds && str(x, 'group').startsWith(_fundsGroup) || allDividends && x['group'] == _sharesGroup && x['item'] == 'Dividends') map(x, 'by_year')?.removeWhere((k, _) => k.startsWith(y));
      if (!groups.contains(x['group']) && !(x['group'] is String && groups.any((g) => g == _fundsGroup) && str(x, 'group').startsWith(_fundsGroup))) continue;
      if (x['source'] == source || str(x, 'source').isEmpty && alone) map(x, 'by_year')?.removeWhere((k, _) => k.startsWith(y));
    }
    // The old rows add up several brokers and cannot be told apart, so they stay as they are.
    final kept = {if (shared) for (final x in results) if (str(x, 'source').isEmpty && (map(x, 'by_year')?.keys.any((k) => k.startsWith(y)) ?? false)) str(x, 'group')};
    void put(String group, String item, String kind, double v) {
      if (v.abs() < .005) return;
      var x = results.where((x) => x['group'] == group && x['item'] == item && x['source'] == source).firstOrNull;
      if (x == null) results.add(x = {'group': group, 'item': item, 'kind': kind, 'by_year': <String, dynamic>{}, 'source': source});
      final by = x['by_year'] as Json;
      by[y] = _money(real(by, y) + v);
    }

    for (final x in adds.where((x) => yearFor(x) == y)) {
      final g = _group(x.gain, source);
      if (g.isEmpty || kept.contains(g)) continue;
      put(g, _places[x.gain]!.$2, 'result', x.profit);
      put(g, 'Charges and taxes', 'charges', -x.charges);
    }
  }
  results.removeWhere((x) => map(x, 'by_year')?.isEmpty ?? false);
  f['realised_results'] = results;

  final months = <String, Json>{};
  for (final x in r.results) {
    final s = _places[x.gain]!.$4;
    if (x.month.isEmpty || s.isEmpty) continue;
    months['${x.month} $s'] = {'month': x.month, 'segment': s, 'result': _money(x.profit), 'charges': _money(x.charges), 'net': _money(x.profit - x.charges), 'trades': x.trades, 'source': source};
  }
  if (months.isNotEmpty) {
    bool same(Json m) => segments.contains(m['segment']) && years.contains(yearOf('${m['month']}-01')) && (m['source'] == source || str(m, 'source').isEmpty && (before[yearOf('${m['month']}-01')]?.contains(source) ?? false));
    f['trading_months'] = sorted([for (final m in (list(f, 'trading_months') ?? const []).cast<Json>()) if (!same(m)) m, ...months.values], (a, b) => str(a, 'month').compareTo(str(b, 'month')));
  }

  for (final y in years) {
    var t = taxes.where((t) => t['year'] == y).firstOrNull;
    if (t == null) taxes.add(t = {'year': y, 'through': r.day, 'items': <dynamic>[], 'missing': <dynamic>[]});
    if (yearOf(r.day) == y && r.day.compareTo(str(t, 'through')) > 0) t['through'] = r.day;
    final sums = <(String, String), double>{};
    for (final x in adds.where((x) => yearFor(x) == y)) {
      final k = _places[x.gain]!.$3, n = _usNames[x.gain] ?? _taxNames[k] ?? (fundGains.contains(x.gain) ? 'Mutual funds' : k.startsWith('other') ? 'Other ETFs' : 'Shares and equity ETFs');
      sums[(k, n)] = (sums[(k, n)] ?? 0) + x.profit - (k == 'fno' || k == 'intraday' ? x.charges : 0);
    }
    t['items'] = [
      for (final i in (list(t, 'items') ?? const []).cast<Json>()) if (!covered(i) && !(i['source'] == source && kinds.contains(i['kind']))) i,
      for (final MapEntry(key: (k, n), value: v) in sums.entries) if (v.abs() >= .005) {'kind': k, 'name': n, 'amount': _money(v), 'source': source, if (r.allFunds && n == 'Mutual funds' || allDividends && n == _taxNames['dividends']) 'covers_all': true},
    ];
  }
  f['tax_years'] = sorted(taxes, (a, b) => str(a, 'year').compareTo(str(b, 'year')));
}
