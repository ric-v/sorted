/// What cards charge in rupees for payments abroad, about: selling rates of a bank on 24 December 2026, with a usual 2% to 4% fee on top.
///
/// The app has no internet access, so this is only a first guess. The card statement brings the exact amount.
const _rates = {
  'USD': 96.5, 'EUR': 103.0, 'GBP': 123.0, 'CHF': 111.5, 'CAD': 67.0, 'AUD': 63.0, 'NZD': 52.0, 'JPY': .6, 'SGD': 74.0, 'HKD': 12.3, 'CNY': 14.4, 'AED': 26.3, 'SAR': 25.7, 'KWD': 308.0, 'THB': 2.84, 'SEK': 9.2, 'DKK': 13.8,
  'NOK': 9.7, 'ZAR': 5.4, 'MXN': 4.85, 'HUF': .28, 'PLN': 23.3, 'TRY': 1.87, 'CZK': 4.2, 'ILS': 29.4,
};

/// Rupees for a dollar in a holding, about: without a card's fees.
const dollarRate = 94.5;
final _codes = _rates.keys.join('|');
final _foreign = RegExp(
  r'(?<![A-Za-z])(?:(' '$_codes' r')\s?[.:]?|(US\$|\$|€|£))\s?([0-9][0-9,]*(?:\.[0-9]{1,2})?)(?![\d])|(?<![\d.,])([0-9][0-9,]*(?:\.[0-9]{1,2})?)\s?(' '$_codes' r')\b',
  caseSensitive: false,
);

/// An amount in another currency, such as "USD 12.50", with a guess in paise.
({String text, int paise})? foreignIn(String s) {
  final m = _foreign.firstMatch(s);
  if (m == null) return null;
  final code = (m[1] ?? m[5])?.toUpperCase() ?? switch (m[2]) { '€' => 'EUR', '£' => 'GBP', _ => 'USD' }, n = double.tryParse((m[3] ?? m[4])!.replaceAll(',', '')) ?? 0;
  if (n <= 0) return null;
  final paise = (n * _rates[code]! * 100).round();
  return paise > 1e11 ? null : (text: '$code ${(m[3] ?? m[4])!}', paise: paise);
}

/// How far the real amount may be from the guess and still be the same payment.
bool nearGuess(int guess, int paise) => (guess - paise).abs() <= guess * .1;
