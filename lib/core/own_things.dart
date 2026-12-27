import 'dart:math';

import 'json.dart';

// What you own besides investments in reports: savings schemes, metals, coins and things. You type it in once, and what can be worked out from then on is.

/// One kind of thing. [group] is where it stands on the page, and [how] is what its value depends on.
class OwnKind {
  const OwnKind(this.id, this.name, this.group, {this.how = Worthy.value, this.rate, this.hint = '', this.about = '', this.monthly = false, this.saving = true});
  final String id, name, group, hint, about;
  final Worthy how;

  /// Usual growth in % a year. Null when it does not grow by a known rate.
  final double? rate;
  final bool monthly;

  /// Counts as an investment, and not as a thing you use.
  final bool saving;
}

enum Worthy { value, weight, coins, pension }

const retirementGroup = 'Retirement savings', depositGroup = 'Deposits and schemes', metalGroup = 'Gold and silver', digitalGroup = 'Crypto and digital', thingGroup = 'Property and things', otherGroup = 'Everything else';
const ownGroups = [retirementGroup, depositGroup, metalGroup, digitalGroup, thingGroup, otherGroup];

/// Rates of October to December 2026. You can change the rate of each item.
const ownKinds = [
  OwnKind('ppf', 'PPF', retirementGroup, rate: 7.1, hint: 'PPF, SBI'),
  OwnKind('epf', 'EPF or PF', retirementGroup, rate: 8.25, hint: 'EPF, my company', monthly: true),
  OwnKind('eps', 'EPS pension', retirementGroup, how: Worthy.pension, hint: 'EPS'),
  OwnKind('nps', 'NPS', retirementGroup, hint: 'NPS, Tier 1', monthly: true),
  OwnKind('fd', 'Fixed deposit', depositGroup, rate: 6.5, hint: 'FD, HDFC Bank'),
  OwnKind('rd', 'Recurring deposit', depositGroup, rate: 6.7, hint: 'RD, post office', monthly: true),
  OwnKind('ssy', 'Sukanya Samriddhi', depositGroup, rate: 8.2, hint: 'Sukanya, Meera'),
  OwnKind('nsc', 'NSC, KVP or bonds', depositGroup, rate: 7.7, hint: 'NSC, 2025'),
  OwnKind('policy', 'Insurance policy', depositGroup, hint: 'LIC Jeevan', about: 'What you would get if you gave the policy up today. Term insurance has no such value.'),
  OwnKind('gold', 'Gold', metalGroup, how: Worthy.weight, hint: 'Bangles, coins, digital gold'),
  OwnKind('silver', 'Silver', metalGroup, how: Worthy.weight, hint: 'Coins, plates'),
  OwnKind('coin', 'Crypto', digitalGroup, how: Worthy.coins, hint: 'Bitcoin'),
  OwnKind('digital', 'Other digital asset', digitalGroup, hint: 'Domain name, NFT, website'),
  OwnKind('home', 'House or flat', thingGroup, hint: 'Flat in Kochi', saving: false),
  OwnKind('land', 'Land', thingGroup, hint: 'Plot, 5 cents', saving: false),
  OwnKind('vehicle', 'Car or bike', thingGroup, hint: 'Scooter', about: 'Cars often lose 10 to 15% a year. Enter -12 to have the value follow that.', saving: false),
  OwnKind('valuable', 'Jewellery, watch or art', thingGroup, hint: 'Diamond ring', saving: false),
  OwnKind('gadget', 'Electronics or furniture', thingGroup, hint: 'Camera', saving: false),
  OwnKind('fund', 'Fund, share or business', otherGroup, hint: 'Shares of a private company'),
  OwnKind('lent', 'Money you lent', otherGroup, hint: 'Loan to Asha'),
  OwnKind('other', 'Something else', otherGroup, hint: 'Security deposit', saving: false),
];

RegExp _p(String s) => RegExp(s, caseSensitive: false);
final _guesses = [
  ('ppf', _p(r'\bppf\b|public provident')), ('eps', _p(r'\beps\b')), ('epf', _p(r'\bv?e?pf\b|provident')), ('nps', _p(r'\bnps\b')), ('ssy', _p(r'sukanya|\bssy\b')), ('rd', _p(r'\brd\b|recurring dep')), ('fd', _p(r'\bfd\b|fixed dep|term dep')),
  ('vehicle', _p(r'\bcar\b|\bbike\b|scooter|motor|honda|maruti|hyundai|\btata (?:nexon|punch|tiago)')), ('home', _p(r'\bhouse\b|\bflat\b|apartment|\bhome\b|villa')), ('land', _p(r'\bland\b|\bplot\b')),
  ('coin', _p(r'crypto|bitcoin|\bbtc\b|ethereum')), ('fund', _p(r'mutual fund|\bshares?\b|stocks?\b')), ('policy', _p(r'\blic\b|insurance|policy')),
];

/// Older files have no kind, so it is told from the name.
OwnKind kindOf(Json x) {
  final id = str(x, 'kind').isNotEmpty ? str(x, 'kind') : _guesses.where((g) => g.$2.hasMatch(str(x, 'name'))).firstOrNull?.$1;
  return ownKinds.where((k) => k.id == id).firstOrNull ?? ownKinds.last;
}

/// Prices from the internet, if you asked for them: [metals] is {"gold": [rupees a gram, day]}, [coins] is {"BTC": [rupees, day]}.
typedef Prices = ({Json? metals, Json? coins});

/// What [x] is worth on [today], in rupees, and the day of the figure or price behind it. [paid] is what you put in since, as payments show it.
({double value, String day, bool priced}) worthOf(Json x, String today, Prices prices, {double paid = 0}) {
  final k = kindOf(x), said = real(x, 'value'), as = str(x, 'as_of');
  if (k.how == Worthy.pension) return (value: 0, day: as, priced: false);
  final price = switch (k.how) { Worthy.weight => prices.metals?[k.id], Worthy.coins => prices.coins?[str(x, 'coin')], _ => null };
  if (price is List && price.length == 2 && price[0] is num && real(x, 'amount') > 0 && (said <= 0 || '${price[1]}'.compareTo(as) >= 0)) {
    return (value: real(x, 'amount') * (k.how == Worthy.weight ? real(x, 'purity', 1) : 1) * (price[0] as num), day: '${price[1]}', priced: true);
  }
  if (as.length != 10) return (value: said + paid, day: as, priced: false);
  final until = str(x, 'until'), end = until.length == 10 && until.compareTo(today) < 0 ? until : today, days = daysBetween(end, as), rate = 1 + max(-99, real(x, 'rate')) / 100;
  double grown(double v, num over) => v * pow(rate, max(0, over) / 365);
  var v = grown(said, days) + paid;
  final each = real(x, 'monthly');
  // The day of the month stays, so a deposit from the 31st is counted on the last day of shorter months.
  for (var i = 1; each > 0 && i <= 1200; i++) {
    final d = addMonths(as, i, int.parse(as.substring(8)));
    if (d.compareTo(end) > 0) break;
    v += grown(each, daysBetween(end, d));
  }
  return (value: max(0, v), day: as, priced: false);
}

/// The wage up to which the pension fund counts, which went from 15,000 to 25,000 rupees on this day.
const pensionChange = '2026-09-17', _before = 15000.0, _after = 25000.0;

/// About what EPS will pay a month from the age of 58, for the service so far: wage x years / 70. Null before ten years.
///
/// Years before the change count with the old ceiling. EPFO works it out from the average wage of the last 60 months, so this is only near it.
double? pensionOf(Json x, String today) {
  final from = str(x, 'since'), wage = real(x, 'wage');
  if (from.length != 10 || wage <= 0) return null;
  final years = daysBetween(today, from) / 365.25;
  if (years < 9.5) return null;
  final early = min(years, max(0.0, daysBetween(pensionChange, from) / 365.25)), late = years - early, bonus = years >= 20 ? 2 : 0;
  return (min(wage, _before) * early + min(wage, _after) * (late + bonus)) / 70;
}

// ---- Messages of the provident fund ----

/// EPFO sends its messages as EPFOHO, such as JD-EPFOHO-G.
bool pfSender(String? from) => from != null && _p(r'^(?:[A-Z0-9]{2}-)?EPFO[A-Z]{0,2}(?:-[STG])?$').hasMatch(from.trim());

/// The balance in a message such as "your passbook balance against KN***1234 is Rs. 1,23,456/-". [id] is the end of the member number.
({int paise, String id})? pfBalance(String body) {
  final m = _p(r'(?:passbook|pf|epf) ?balance\b(.{0,60}?)(?:is|:)?\s*(?:rs\.?|inr|₹)\s*:?\s*([\d,]+(?:\.\d{1,2})?)').firstMatch(body.replaceAll('\n', ' '));
  final v = m == null ? null : double.tryParse(m[2]!.replaceAll(',', ''));
  if (v == null || v <= 0) return null;
  final id = RegExp(r'(\d{3,})\D*$').firstMatch(m![1]!)?[1] ?? '';
  return (paise: (v * 100).round(), id: id.length > 4 ? id.substring(id.length - 4) : id);
}

// ---- Prices ----

/// Rupees for a gram of pure gold and silver, from AMFI's list of fund values.
///
/// A new gold ETF starts with units of exactly a hundredth or a thousandth of a gram, and then loses its yearly costs. So the highest of them is the nearest to the price of the metal.
Json metalPrices(String list) {
  final o = <String, dynamic>{};
  for (final (metal, low) in const [('gold', 3000.0), ('silver', 50.0)]) {
    final all = <(double, String)>[], other = metal == 'gold' ? 'silver' : 'gold';
    for (final l in list.split('\n')) {
      final s = l.toLowerCase();
      if (!s.contains(metal) || s.contains(other) || !_p(r'\betf\b|exchange traded|\bbees\b').hasMatch(s) || _p(r'fund of funds?|\bfof\b').hasMatch(s)) continue;
      final c = l.split(';'), day = c.length < 5 ? '' : listDay(c.last.trim());
      var v = c.length < 5 ? null : double.tryParse(c[c.length - 2].trim());
      if (v == null || v <= 0 || day.isEmpty) continue;
      while (v! < low) {
        v = v * 10;
      }
      while (v! >= low * 10) {
        v = v / 10;
      }
      all.add((v, day));
    }
    final newest = all.fold('', (a, x) => x.$2.compareTo(a) > 0 ? x.$2 : a), now = [for (final x in all) if (x.$2 == newest) x.$1]..sort();
    if (now.length < 3) continue;
    // Some funds cut their units differently. They stand far from the rest.
    final mid = now[now.length ~/ 2], best = now.where((v) => v < mid * 1.25).last;
    o[metal] = [double.parse(best.toStringAsFixed(2)), newest];
  }
  return o;
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// 24-Dec-2026, as AMFI writes it.
String listDay(String s) {
  final p = s.split('-'), m = p.length == 3 ? _months.indexOf(p[1]) : -1;
  return m < 0 ? '' : '${p[2]}-${two(m + 1)}-${p[0].padLeft(2, '0')}';
}

const _coins = {
  'bitcoin': 'BTC', 'ethereum': 'ETH', 'ether': 'ETH', 'tether': 'USDT', 'solana': 'SOL', 'ripple': 'XRP', 'cardano': 'ADA', 'dogecoin': 'DOGE', 'polkadot': 'DOT', 'polygon': 'POL', 'matic': 'POL', 'litecoin': 'LTC', 'tron': 'TRX', 'avalanche': 'AVAX',
  'chainlink': 'LINK', 'shiba inu': 'SHIB', 'bitcoin cash': 'BCH', 'stellar': 'XLM', 'uniswap': 'UNI', 'binance coin': 'BNB', 'bnb': 'BNB', 'usd coin': 'USDC', 'toncoin': 'TON', 'near protocol': 'NEAR', 'cosmos': 'ATOM', 'sui': 'SUI', 'pepe': 'PEPE',
};

/// The short name of a coin: BTC for Bitcoin, "BTC", "Bitcoin (BTC)" and "BTC/INR". Empty when it could be anything.
String coinOf(String name) {
  final s = name.trim(), known = _coins[s.toLowerCase()] ?? _coins[s.replaceFirst(RegExp(r'\s*\(.*\)$'), '').toLowerCase()];
  if (known != null) return known;
  final m = RegExp(r'\(([A-Za-z0-9]{2,10})\)$').firstMatch(s) ?? RegExp(r'^([A-Za-z0-9]{2,10}?)(?:[-/_ ]?INR)?$').firstMatch(s), c = m?[1]?.toUpperCase() ?? '';
  return c == 'MATIC' ? 'POL' : c;
}

/// The prices of the coins in [wanted], from CoinDCX's list of all markets: [{"market": "BTCINR", "last_price": "…"}].
Json coinPrices(dynamic list, Set<String> wanted, String day) {
  final at = <String, double>{};
  for (final x in list is List ? list : const []) {
    final v = x is Map ? double.tryParse('${x['last_price']}') : null;
    if (v != null && v > 0) at['${(x as Map)['market']}'] = v;
  }
  final dollar = at['USDTINR'];
  return {
    for (final c in wanted)
      if (at['${c}INR'] ?? (dollar != null && at['${c}USDT'] != null ? at['${c}USDT']! * dollar : null) case final v?) c: [double.parse(v.toStringAsPrecision(10)), day],
  };
}

// ---- What payments tell ----

/// Payments that go into something you own.
final _paidInto = [
  ('ppf', _p(r'\bppf\b|public provident')), ('ssy', _p(r'sukanya|\bssy\b')), ('nps', _p(r'\be?nps\b|\bpran\b|national pension|protean')),
  ('gold', _p(r'safe ?gold|digi(?:tal)? ?gold|mmtc|augmont|\bjar app\b|gullak|sovereign gold|gold ?(?:saving|sip)')),
  ('coin', _p(r'coin ?dcx|neblio|coin ?switch|bitcipher|wazir ?x|zanmai|zeb ?pay|mudrex|binance|giottus|bitbns|\bcrypto')),
  ('rd', _p(r'\brd (?:instal|a/?c)|recurring dep')), ('fd', _p(r'fixed dep|term dep|\bfd (?:book|open|a/?c|thr)')),
];
String paidInto(String text) => _paidInto.where((x) => x.$2.hasMatch(text)).firstOrNull?.$1 ?? '';

/// A name that says it is gold or silver, such as a gold ETF or a sovereign gold bond.
bool isMetal(Json h) => _p(r'\b(?:gold|silver)\s?(?:bees|etf|bond|fund|exchange|savings|case|ietf)|(?:etf|bees|fund|sovereign|case|sgb).{0,12}\b(?:gold|silver)\b|\bsgb|gold ?bees|silver ?bees').hasMatch(str(h, 'name'));
