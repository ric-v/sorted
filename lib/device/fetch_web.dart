/// AMFI does not let web pages read its list.
const canFetch = false;
Future<String> fetchFundList() async => throw UnsupportedError('');
