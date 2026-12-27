import 'dart:convert';
import 'dart:io';

const canFetch = true;

/// AMFI's list of all fund values of the day, which also tells the price of gold and silver.
///
/// It is the same list for everyone, about 260 KB packed, and nothing about you goes along.
Future<String> fetchFundList() => _load(Uri.https('portal.amfiindia.com', '/spages/NAVAll.txt'), 'Scheme Code');

/// CoinDCX's list of the prices of all coins, only where that is switched on. It is the same for everyone too.
Future<String> fetchCoinList() => _load(Uri.https('api.coindcx.com', '/exchange/ticker'), '[');

/// These two lists are all that Sorted ever loads from the internet.
Future<String> _load(Uri from, String start) async {
  final c = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'Sorted';
  try {
    final r = await (await c.getUrl(from)).close().timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) throw HttpException('${r.statusCode}');
    final s = await utf8.decoder.bind(r).join().timeout(const Duration(seconds: 60));
    if (!s.startsWith(start)) throw const FormatException();
    return s;
  } finally {
    c.close(force: true);
  }
}
