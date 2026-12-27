import 'json.dart';
import 'own_things.dart' show coinOf, listDay;

// Values of mutual funds and ETFs from the list that AMFI, the association of the fund houses, publishes each day.

/// The values of the funds in [isins], from the whole list: {"INF…": [31.4089, "2026-12-24"]}.
Json fundValues(String list, Set<String> isins) {
  final o = <String, dynamic>{};
  var first = 1, second = 2, price = -2, date = -1;
  for (final l in list.split('\n')) {
    final c = l.split(';').map((x) => x.trim()).toList();
    if (c.length < 5) continue;
    if (c.first.toLowerCase().startsWith('scheme code')) {
      // Columns were added before, so go by the headings.
      int of(String s, int or) => switch (c.indexWhere((x) => x.toLowerCase().contains(s))) { -1 => or, final i => i };
      (first, second, price, date) = (of('growth', first), of('reinvest', second), of('net asset', price), of('date', date));
      continue;
    }
    String at(int i) => c.elementAtOrNull(i < 0 ? c.length + i : i) ?? '';
    final v = double.tryParse(at(price)), d = listDay(at(date));
    if (v == null || v <= 0 || d.isEmpty) continue;
    for (final k in [at(first), at(second)]) {
      if (isins.contains(k)) o[k] = [v, d];
    }
  }
  return o;
}

/// The ISINs of funds and ETFs that are held.
Set<String> fundsIn(Iterable<Json> holdings) => {for (final h in holdings) if (str(h, 'isin').startsWith('INF') && real(h, 'units') > 0) str(h, 'isin')};

/// A holding at its newest value. What the report said stays in the file.
Json atValue(Json h, Json? values) {
  final v = values?[h['isin']];
  if (v is! List || v.length != 2 || v[0] is! num || real(h, 'units') <= 0 || '${v[1]}'.compareTo(str(h, 'as_of')) <= 0) return h;
  final value = double.parse((real(h, 'units') * (v[0] as num)).toStringAsFixed(2)), was = real(h, 'value');
  return {...h, 'value': plain(value), 'latest_price': v[0], 'valued_on': v[1], if (real(h, 'pledged_value') > 0 && was > 0) 'pledged_value': plain(double.parse((real(h, 'pledged_value') * value / was).toStringAsFixed(2)))};
}

/// The coins in reports and those you typed in.
Set<String> coinsIn(Iterable<Json> holdings, Iterable<Json> mine) => {for (final h in holdings) if (h['asset'] == 'crypto' && real(h, 'units') > 0) coinOf(str(h, 'name')), for (final x in mine) str(x, 'coin')}..remove('');

/// Coins that a report of an exchange lists, at the newest price.
Json atCoinPrice(Json h, Json? coins) {
  final v = h['asset'] == 'crypto' && real(h, 'units') > 0 ? (coins ?? const {})[coinOf(str(h, 'name'))] : null;
  if (v is! List || v.length != 2 || v[0] is! num || '${v[1]}'.compareTo(str(h, 'as_of')) < 0) return h;
  return {...h, 'value': plain(double.parse((real(h, 'units') * (v[0] as num)).toStringAsFixed(2))), 'latest_price': v[0], 'valued_on': v[1]};
}
