/// The banks and cards the app knows. To add one, add a line to [banks].
library;

RegExp _p(String s) => RegExp(s, caseSensitive: false);

class Bank {
  Bank(this.name, this.card, String words, String headers) : said = _p(words), _headers = headers;

  /// What its account and its credit card are called until you, or finance.json, name them otherwise. A card's name has to contain "card".
  final String name, card;

  /// How messages, app names and account names spell it.
  final RegExp said;

  /// How the names it sends SMS from start, such as SBIUPI in AX-SBIUPI-S.
  final String _headers;
  late final RegExp _from = _p('^(?:$_headers)');
}

/// A word that is not part of another one, or of a UPI address such as name@axisbank.
String _w(String s) => '(?<![@\\w])(?:$s)(?!\\w)';

final banks = [
  Bank('Federal Bank', 'Scapia card', r'scapia|federal|fedbnk', 'SCAPIA|FEDSCP|FEDBNK|FEDFIB|FEDER'),
  Bank('Kotak', 'Kotak card', r'kotak', 'KOTAK'),
  Bank('HDFC Bank', 'HDFC card', r'hdfc', 'HDFCB'),
  Bank('ICICI Bank', 'ICICI card', r'icici', 'ICICI[TB]'),
  Bank('IDFC Bank', 'IDFC card', r'idfc', 'IDFC'),
  Bank('Yes Bank', 'Yes Bank card', r'yes ?bank|yesbnk', 'YESB'),
  Bank('SBI', 'SBI card', _w('sbi|state bank of india|yono|sbi card'), '(?:ATM|CBS)?SBI(?!LIF|MF|GEN)|SBYONO|SBGMBS|ATMSMS'),
  Bank('Axis Bank', 'Axis card', _w('axis(?: bank)?|axisbk'), 'AXIS[BI]'),
  Bank('Canara Bank', 'Canara card', _w('canara(?: bank)?|canbnk'), 'CANBNK|CANARA|CANCRD'),
  Bank('PNB', 'PNB card', _w('pnb|punjab national(?: bank)?'), 'PNB(?!HFL|MET)|PUNBNK'),
  Bank('Bank of Baroda', 'BOB card', _w('bank of baroda|bob'), 'BOB(?!CAP)'),
  Bank('Union Bank', 'Union Bank card', _w('(?<!city )union bank'), 'UNIONB|UBOI'),
  Bank('IndusInd Bank', 'IndusInd card', _w('indus ?ind'), 'INDUS[ABIO]'),
  Bank('RBL Bank', 'RBL card', _w('rbl'), 'RBL'),
  Bank('AU Bank', 'AU card', _w('au (?:small finance )?bank|au ?0101'), 'AUBANK|AUBMSG|AUBSMS|AUSFB'),
  Bank('South Indian Bank', 'South Indian Bank card', _w('south indian bank'), 'SIBSMS|SIBCNP|SIBLTD'),
  Bank('Indian Overseas Bank', 'IOB card', _w('indian overseas bank|iob'), 'IOB'),
  Bank('Indian Bank', 'Indian Bank card', r'(?<!south )\bindian bank\b', 'INDBNK|INBUPI|INDIAN'),
  Bank('Bank of India', 'BOI card', r'(?<!state )\bbank of india\b|(?<![@\w])boi(?!\w)', 'BOI|STARBI'),
  Bank('Central Bank', 'Central Bank card', _w('central bank(?: of india)?'), 'CENTBK|CBIOTP|CBOI'),
  Bank('UCO Bank', 'UCO card', _w('uco(?: bank)?'), 'UCOBNK|UCOBK'),
  Bank('Bank of Maharashtra', 'Bank of Maharashtra card', _w('bank of maharashtra|mahabank'), 'MAHABK'),
  Bank('Punjab & Sind Bank', 'Punjab & Sind card', _w('punjab (?:&|and) sind(?: bank)?'), 'PSBANK|PSBNK'),
  Bank('IDBI Bank', 'IDBI card', _w('idbi'), 'IDBI'),
  Bank('Bandhan Bank', 'Bandhan card', _w('bandhan'), 'BNDNBK|BDNSMS|BANDHN'),
  Bank('Karnataka Bank', 'Karnataka Bank card', _w('karnataka bank|ktkbank'), 'KBLBNK|KARBNK|KTKBNK|KRNBNK'),
  Bank('Karur Vysya Bank', 'KVB card', _w('karur vysya|kvb'), 'KVB'),
  Bank('City Union Bank', 'CUB card', _w('city union|cub'), 'CUB(?:ANK|SMS|UPI|LTD|OTP)'),
  Bank('Tamilnad Mercantile Bank', 'TMB card', _w('tamilnad mercantile|tmb'), 'TMB'),
  Bank('CSB Bank', 'CSB card', _w('csb'), 'CSBBNK'),
  Bank('DCB Bank', 'DCB card', _w('dcb'), 'DCBANK|DCBBNK'),
  Bank('J&K Bank', 'J&K Bank card', _w('j ?& ?k bank|jammu (?:&|and) kashmir bank|jkbank'), 'JKBANK|JKCARD'),
  Bank('Dhanlaxmi Bank', 'Dhanlaxmi card', _w('dhanlaxmi'), 'DHANBK'),
  Bank('Equitas Bank', 'Equitas card', _w('equitas'), 'EQUTAS|EQBANK'),
  Bank('Ujjivan Bank', 'Ujjivan card', _w('ujjivan'), 'UJJIVN'),
  Bank('Jana Bank', 'Jana card', _w('jana (?:small finance )?bank'), 'JANABK|JANATX'),
  Bank('ESAF Bank', 'ESAF card', _w('esaf'), 'ESAF'),
  Bank('Suryoday Bank', 'Suryoday card', _w('suryoday'), 'SRYLTD|SURYOD'),
  Bank('Utkarsh Bank', 'Utkarsh card', _w('utkarsh'), 'UTKBNK|UTKSFB'),
  Bank('HSBC', 'HSBC card', _w('hsbc'), 'HSBC'),
  Bank('Standard Chartered', 'Standard Chartered card', _w('standard chartered|stanchart'), 'SCBANK'),
  Bank('DBS Bank', 'DBS card', _w('dbs|digibank'), 'DBSBNK'),
  Bank('Amex card', 'Amex card', _w('amex|american express'), 'AMEX|MYAMEX|MIAMEX'),
  Bank('OneCard credit card', 'OneCard credit card', _w('onecard'), 'ONECRD|ONECARD'),
  Bank('slice', 'slice card', _w('slice'), 'SLICE|SLCEIT|NESFB'),
  Bank('Unity Bank', 'Unity card', _w('unity (?:small finance )?bank'), 'UNITYB|UNTYBK|UNTSFB'),
  Bank('Capital Bank', 'Capital Bank card', _w('capital small finance bank|capital bank'), 'CAPSFB|CSFBNK'),
  Bank('Shivalik Bank', 'Shivalik card', _w('shivalik'), 'SHIVLK|SHVLIK|SMCBNK'),
  Bank('Nainital Bank', 'Nainital Bank card', _w('nainital bank'), 'NTBANK|NAINTL|NTLBNK'),
  Bank('SBM Bank', 'SBM card', _w('sbm bank'), 'SBMIND|SBMBNK'),
  Bank('Citibank', 'Citi card', _w('citi(?:bank)?'), 'CITI(?!ZN|ZE)'),
  Bank('Deutsche Bank', 'Deutsche Bank card', _w('deutsche bank'), 'DEUTSC|DEUTBK|DBINDI'),
  Bank('Saraswat Bank', 'Saraswat card', _w('saraswat'), 'SARASW|SARBNK|SRCBNK'),
  Bank('SVC Bank', 'SVC card', _w('svc (?:co-?op.{0,12})?bank|shamrao vithal'), 'SVCBNK|SVCBKM|SVCBAN'),
  Bank('Cosmos Bank', 'Cosmos card', _w('cosmos (?:co-?op.{0,12})?bank'), 'COSMOS|COSBNK'),
  Bank('NSDL Payments Bank', 'NSDL card', _w('nsdl payments bank'), 'NSDLPB|NSDLPY'),
  Bank('Jio Payments Bank', 'Jio card', _w('jio payments bank'), 'JIOPBL|JIOPAY|JIOPBS'),
  Bank('Amazon Pay', 'Amazon Pay card', _w('amazon pay (?:balance|wallet)'), 'AMZNPY|AMAZPY'),
  Bank('Kiwi card', 'Kiwi card', _w('kiwi (?:rupay|credit|card)'), 'KIWICR|GOKIWI|KIWIPY'),
  Bank('Jupiter card', 'Jupiter card', _w('jupiter (?:edge|rupay|credit|card)'), 'JUPITR|JUPTER'),
  Bank('Bajaj Finserv card', 'Bajaj Finserv card', _w('bajaj finserv.{0,20}card'), 'BAJAJF|BAJFIN|BFLEMI'),
  Bank('Paytm Payments Bank', 'Paytm card', _w('paytm payments bank'), 'PAYTMB'),
  Bank('Airtel Payments Bank', 'Airtel card', _w('airtel payments bank'), 'AIRBNK|AIRBS[EI]'),
  Bank('India Post Payments Bank', 'India Post card', _w('india post payments bank|ippb'), 'IPB|MYIPPB'),
  Bank('Fino Bank', 'Fino card', _w('fino'), 'FINO(?:BK|PB)'),
  // The regional rural banks. How their messages are signed is not known, so the app asks when one arrives.
  for (final (name, words) in _rural) Bank(name, '$name card', _w(words), '(?!)'),
];

const _rural = [
  ('Andhra Pradesh Grameena Bank', 'andhra pradesh gram\\w+ (?:vikas )?bank|apgvb|apgb'), ('Arunachal Pradesh Rural Bank', 'arunachal pradesh rural bank'), ('Assam Gramin Bank', 'assam gramin (?:vikash )?bank'),
  ('Bihar Gramin Bank', 'bihar gramin bank'), ('Chhattisgarh Gramin Bank', 'chhattisgarh (?:rajya )?gramin bank'), ('Gujarat Gramin Bank', 'gujarat gramin bank'), ('Haryana Gramin Bank', '(?:sarva )?haryana gramin bank'),
  ('Himachal Pradesh Gramin Bank', 'himachal pradesh gramin bank'), ('Jammu and Kashmir Grameen Bank', 'j ?& ?k grameen bank|jammu (?:&|and) kashmir grameen bank'), ('Jharkhand Gramin Bank', 'jharkhand (?:rajya )?gramin bank'),
  ('Karnataka Grameena Bank', 'karnataka (?:vikas )?gram\\w+ bank'), ('Kerala Grameena Bank', 'kerala gram\\w+ bank|kgb'), ('Madhya Pradesh Gramin Bank', 'madhya (?:pradesh|bharat) gramin bank'), ('Maharashtra Gramin Bank', 'maharashtra gramin bank'),
  ('Manipur Rural Bank', 'manipur rural bank'), ('Meghalaya Rural Bank', 'meghalaya rural bank'), ('Mizoram Rural Bank', 'mizoram rural bank'), ('Nagaland Rural Bank', 'nagaland rural bank'), ('Odisha Grameen Bank', 'odisha gram\\w+ bank'),
  ('Puducherry Grama Bank', 'puducherry grama bank|puduvai bharathiar grama bank'), ('Punjab Gramin Bank', 'punjab gramin bank'), ('Rajasthan Gramin Bank', 'rajasthan (?:marudhara )?gramin bank'), ('Tamil Nadu Grama Bank', 'tamil ?nadu grama bank'),
  ('Telangana Grameena Bank', 'telangana gram\\w+ bank'), ('Tripura Gramin Bank', 'tripura gramin bank'), ('Uttar Pradesh Gramin Bank', 'uttar pradesh gramin bank|baroda u\\.?p\\.? bank'), ('Uttarakhand Gramin Bank', 'uttarakhand gramin bank'),
  ('West Bengal Gramin Bank', 'west bengal gramin bank'),
];

/// How the branch codes (IFSC) of each bank start, as statements print them.
const ifsc = {
  'FDRL': 'Federal Bank', 'KKBK': 'Kotak', 'HDFC': 'HDFC Bank', 'ICIC': 'ICICI Bank', 'IDFB': 'IDFC Bank', 'YESB': 'Yes Bank',
  'SBIN': 'SBI', 'UTIB': 'Axis Bank', 'PUNB': 'PNB', 'BARB': 'Bank of Baroda', 'CNRB': 'Canara Bank', 'UBIN': 'Union Bank',
  'INDB': 'IndusInd Bank', 'RATN': 'RBL Bank', 'AUBL': 'AU Bank', 'IDIB': 'Indian Bank', 'BKID': 'Bank of India', 'CBIN': 'Central Bank',
  'IOBA': 'Indian Overseas Bank', 'UCBA': 'UCO Bank', 'MAHB': 'Bank of Maharashtra', 'IBKL': 'IDBI Bank', 'BDBL': 'Bandhan Bank', 'SIBL': 'South Indian Bank',
  'KARB': 'Karnataka Bank', 'KVBL': 'Karur Vysya Bank', 'CIUB': 'City Union Bank', 'TMBL': 'Tamilnad Mercantile Bank', 'CSBK': 'CSB Bank', 'DCBL': 'DCB Bank',
  'JAKA': 'J&K Bank', 'DLXB': 'Dhanlaxmi Bank', 'ESFB': 'Equitas Bank', 'UJVN': 'Ujjivan Bank', 'JSFB': 'Jana Bank', 'ESMF': 'ESAF Bank',
  'SURY': 'Suryoday Bank', 'UTKS': 'Utkarsh Bank', 'HSBC': 'HSBC', 'SCBL': 'Standard Chartered', 'DBSS': 'DBS Bank', 'PSIB': 'Punjab & Sind Bank',
  'NESF': 'slice', 'UNBA': 'Unity Bank', 'CLBL': 'Capital Bank', 'SMCB': 'Shivalik Bank', 'NTBL': 'Nainital Bank', 'STCB': 'SBM Bank', 'CITI': 'Citibank', 'DEUT': 'Deutsche Bank',
  'SRCB': 'Saraswat Bank', 'SVCB': 'SVC Bank', 'COSB': 'Cosmos Bank', 'NSPB': 'NSDL Payments Bank', 'JIOP': 'Jio Payments Bank',
  'PYTM': 'Paytm Payments Bank', 'AIRP': 'Airtel Payments Bank', 'IPOS': 'India Post Payments Bank', 'FINO': 'Fino Bank',
};

/// Any of the names above, for use inside a larger pattern.
final bankWords = banks.map((b) => b.said.pattern).join('|');
final anyBank = _p(bankWords);

/// Names of apps that tell about payments: banks, cards and UPI.
final payingApps = _p('$bankWords' r'|imobile|\biris\b|canara|pnb|\bbob\b|axis|indus|vyom|\bau \b|fi money|\bjupiter\b|slice|\bkiwi\b|gpay|google pay|phonepe|paytm|\bcred\b|bhim|amazon pay|supermoney|navi');

final _operator = RegExp(r'^[A-Z0-9]{2}-', caseSensitive: false), _oldNames = _p(r'kotak|hdfc|icici|idfc|yesbnk|scapia|fedbnk');

/// The bank or card with this name, as listed here or in your own words. A name of your own makes a bank that only you have.
Bank bankCalled(String name) => banks.where((b) => b.name == name || b.card == name).firstOrNull ?? Bank(name, name.toLowerCase().contains('card') ? name : '$name card', _w(RegExp.escape(name)), '(?!)');

/// The bank an account belongs to, by the account's name.
Bank? bankOfAccount(String account) => banks.where((b) => b.name == account || b.card == account).firstOrNull ?? banks.where((b) => b.said.hasMatch(account)).firstOrNull;

/// The name in a sender without the operator and the ending: SVCBNK in AD-SVCBNK-S. Empty for phone numbers and advertising.
String senderName(String from) {
  final s = from.trim().toUpperCase();
  if (s.endsWith('-P') || !_named.hasMatch(s)) return '';
  final core = s.replaceFirst(_operator, '').replaceFirst(_ending, '');
  return core == s && s.length == 8 ? s.substring(2) : core;
}

final _named = RegExp(r'^(?:[A-Z0-9]{2}-)?(?=[A-Z0-9]*[A-Z]{3})[A-Z0-9]{3,11}(?:-[STG])?$'), _ending = RegExp(r'-[STG]$');

/// Sender names that a bank or card issuer may have.
final maybeBank = _p(r'ba?nk|bnk|bk[a-z]?$|sfb|nbfc|co-?op|gram|gb$|gbk|cred|crd|card|fin|pay|wallet');

/// The bank behind an SMS sender such as VM-HDFCBK-S, or VMHDFCBK as some phones show it, or null. [own] holds the sender names that you said are yours, with the bank of each.
Bank? bankOfSender(String from, [Map<String, String> own = const {}]) {
  final mine = own.isEmpty ? null : own[senderName(from)];
  if (mine != null) return bankCalled(mine);
  final whole = from.trim(), core = whole.length == 8 && !whole.contains('-') && !banks.any((b) => b._from.hasMatch(whole)) ? whole.substring(2) : whole.replaceFirst(_operator, '');
  if (whole.contains(' ')) return null;
  return banks.where((b) => b._from.hasMatch(core)).firstOrNull ?? (_oldNames.hasMatch(core) ? banks.where((b) => b.said.hasMatch(core)).firstOrNull : null);
}
