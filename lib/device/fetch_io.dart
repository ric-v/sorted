import 'dart:convert';
import 'dart:io';

const canFetch = true;

/// AMFI's list of all fund values of the day. This is the only thing that Sorted ever loads from the internet.
///
/// It is the same list for everyone, about 260 KB packed, and nothing about you goes along.
Future<String> fetchFundList() async {
  final c = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'Sorted';
  try {
    final r = await (await c.getUrl(Uri.https('portal.amfiindia.com', '/spages/NAVAll.txt'))).close().timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) throw HttpException('${r.statusCode}');
    final s = await utf8.decoder.bind(r).join().timeout(const Duration(seconds: 60));
    if (!s.startsWith('Scheme Code')) throw const FormatException();
    return s;
  } finally {
    c.close(force: true);
  }
}
