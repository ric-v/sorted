import 'banks.dart' show ifsc;
import 'categories.dart';
import 'parser.dart';

// Finds the payee, the reference and the category in the wording of a statement line.

typedef Wording = ({String payee, String ref, String category, bool sure});

RegExp _p(String s) => RegExp(s, caseSensitive: false);

final _interest = _p(r'\bint(?:erest)?\.? ?(?:paid|pd|credit|cr\b|on\b)|credit interest|interest credited|\bint\.pd|^interest\b'),
    _salary = _p(r'\bsalary\b|\bsal(?:ary)? (?:cr|credit|for)\b|\bpayroll\b'),
    _cash = _p(r'^(?:atm|nwd|eaw|atw|cash)\b.{0,12}\b(?:wdl|withdrawal|wd)|\batm[ /-]?(?:wdl|wd|cash|withdrawal)|\bcash withdrawal|^(?:nwd|eaw|atw)[- ]'),
    _charge = _p(r'\b(?:chrg|charges?|fees?|gst|penalty|amc)\b|annual fee'),
    _cardBill = _p(r'cred\.?club|\bcred club|cc ?bill ?pay|\bib billpay|credit ?card ?(?:bill|payment|pymt|pmt|bi\b)|billdesk.{0,20}card|card (?:bill )?payment|autopay.{0,20}card|\bcc\d{6,}|cheqonline|\bcheq\b|^upi/scapia'),
    _cardPaid = _p(r'payment.{0,12}(?:receiv|recie|thank)|(?:cc|card) pay(?:ment)?|bill ?payment|^payment\b|bbps|bppy|neft payment|autopay|auto debit|^(?:ift|imps|neft|upi)[/ -](?!credit)'),
    _money = _p(r'mutual fund|\bmf\b|redemption|redemp|zerodha|groww|upstox|clearing corp|indian clearin|\biccl\b|\bnsccl\b|securities|upstox|angel (?:one|broking)|5paisa|dhan\b|indmoney|bsestar|nextbillion|smallcase|et ?money|kuvera|kotak neo|nse clearing|\bppf\b|public provident|sukanya|\bssy\b|\be?nps\b|national pension|protean|safe ?gold|digi(?:tal)? ?gold|mmtc|augmont|sovereign gold|coin ?dcx|neblio|coin ?switch|bitcipher|wazir ?x|zanmai|zeb ?pay|mudrex|giottus'),
    _deposit = _p(r'\bfd (?:premat|matur|book|thr|open|clos)|fixed deposit|\bfd proceeds|\brd (?:instal|closure)'),
    _own = _p(r'\bsweep\b|^kotak811/|ac xfr|own a/?c|self transfer|to self\b|auto ?sweep|fund transfer self'),
    _loan = _p(r'\bemi\b|\bloan\b.{0,20}(?:recov|repay|inst)|nach.{0,30}(?:loan|finance|emi)'),
    _reversal = _p(r'^(?:rev|reversal|refund)\b|\brefund\b|\breversal\b|\brev-');
final _ref = RegExp(r'(?<!\d)0*(\d{12})(?!\d)');

/// Parts that name the way of paying, a bank or a purpose, and not a payee.
final _skip = _p(
  r'^(?:upi(?:cc)?|upi ?intent|p2[amp]|rev|dr|cr|to|by|from|transfer|trf|tfr|to transfer|by transfer|transfer (?:to|from)|imps|neft|rtgs|nach|ach|ecs|ift|mmt|inb|inf|inft|bil|onl|net|ib|mb|mob|pos|pcd|ecom|vps|ips|vsi|visa|rupay|master|debit card|sent|sent using|paid|paid ?via.*|pay|pay ?to.*|payment.*|paymen?t?|paymt|collect|request|recd|received|money|na|null|no remarks|ok|txn|ref|refno|mandate(?:execute|request)?|autopay|oid.*|[a-z]{4}0[a-z0-9]{2,}|[a-z]|(?:value )?date.*|value|convert|savings.*|ac|a/c|in|ind|india|inr|nft|cms|bank|utr|tpt|chq|clg|npci|bharatpe|general|others?|miscellaneous|personal|self)$',
);
final _bankName = _p(r'^(?:' + _banks + r')(?: (?:bank|limited|ltd|small finance|payments|first|of|india|mahindra).*)?$');
const _banks = r'yes|axis|hdfc|icici|state|sbi|kotak|idfc|punjab national|pnb|canara|union|federal|indusind|bank of (?:baroda|india|maharashtra)|baroda|indian(?: overseas)?|uco|central|idbi|rbl|au|bandhan|city union|karnataka|south indian|karur vysya|airtel|paytm|jio|fino|india post|dbs|hsbc|standard chartered|equitas|ujjivan|jammu|dhanlaxmi|csb|dcb';
final _gateways = _p(r'^(?:raz|razorpay|payu|pyu|pay|ptm|paytm|cca|cas|bil|ccavenue|easebuzz|wli|ind|www|ecom|rsp|zpl|int|vin|sq|tst|goog?l?e?)\s?[*.]+\s?|^(?:razp|raz\*|payu|phonepe|bharatpe)[ *]+(?=\S{3})');
final _place = _p(r'\s+(?:(?:new )?delhi|mumbai|bom|bangalore|bengaluru|blr|chennai|kolkata|hyderabad|pune|gurgaon|gurugram|noida|kochi|ernakulam|ahmedabad|jaipur|thane|navi mumbai)?\s*(?:ind?|india)?$');
final _joined = _p(r'(?<=[a-z]{3})(?:bangalore|bengaluru|mumbai|chennai|kolkata|hyderabad|gurgaon|gurugram|new delhi|noida|pune)(?:\s+ind?)?$');

/// Reads one line. [names] are the names that may be the account holder's.
Wording readWording(String text, {required bool out, required bool card, List<String> names = const [], String printedRef = ''}) {
  // On a scan the narrow I of UPI is easily lost.
  final s = clean(text).replaceAll('\n', ' ').replaceFirst(RegExp(r'^UP-(?:I )?(?=[A-Z])'), 'UPI-'), ref = (_ref.firstMatch(printedRef) ?? _ref.firstMatch(s))?[1] ?? '', back = !out && _reversal.hasMatch(s);
  Wording done(String payee, String category, [bool sure = true]) => (payee: payee, ref: RegExp(r'^0+$').hasMatch(ref) ? '' : ref, category: category, sure: sure);
  final payee = card ? _shop(s) : _party(s);
  if (_interest.hasMatch(s) && !out && !card) return done('Interest', 'Interest');
  if (card && !out && !back && _cardPaid.hasMatch(s)) return done('Card bill payment', 'Card bill (itemised)');
  if (card && out && _p(r'^(?:i?gst|[cs]gst|tax|finance charges?|late (?:payment )?fee|interest)\b').hasMatch(s)) return done('Card charges', bankFees);
  if (card && out && _p(r'\bemi\b').hasMatch(s)) return done(payee.isEmpty ? 'Card EMI' : payee, cardEmi);
  if (!card) {
    if (_own.hasMatch(s) || isHolder(payee, names)) return done('Own transfer', 'Own transfer');
    if (_deposit.hasMatch(s)) return done('Fixed deposit', 'Own transfer');
    if (out && _cardBill.hasMatch(s)) return done('Card bill payment', 'Card bill (itemised)');
    if (out && _cash.hasMatch(s)) return done('Cash withdrawal', cash);
    if (!out && _salary.hasMatch(s)) return done(payee.isEmpty ? 'Salary' : payee, 'Salary');
    if (_money.hasMatch(s)) return done(payee.isEmpty ? 'Investment' : payee, out ? 'Investment' : 'Investment money back');
    if (out && _loan.hasMatch(s)) return done(payee.isEmpty ? 'Loan EMI' : payee, 'Car loan EMI');
  }
  final known = categoryOf(payee).isEmpty ? categoryOf(s) : categoryOf(payee);
  if (!out) return done(payee.isEmpty ? 'Money in' : payee, back || card ? (known.isEmpty ? loose : known) : 'Other money in', back || card);
  if (known.isNotEmpty) return done(payee.isEmpty ? 'Payment' : payee, known);
  if (_charge.hasMatch(s) && !s.contains('/')) return done('Bank charges', bankFees);
  return done(payee.isEmpty ? (s.toLowerCase().contains('upi') ? 'UPI payment' : 'Payment') : payee, loose, false);
}

String _squash(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z]'), '');

/// True when a payee is the account holder. Banks cut long names short.
bool isHolder(String payee, List<String> names) {
  final p = _squash(payee);
  return p.length >= 7 && names.any((n) {
    final x = _squash(n);
    return x == p || x.startsWith(p) && p.length * 2 >= x.length || p.startsWith(x) && x.length >= 8;
  });
}

/// The other side of a bank payment: the first part that is a name.
String _party(String s) {
  var t = s.replaceFirst(_p(r'\(value date.*?\)'), ' ').replaceAll(RegExp(r'\b\d\d?[-/][A-Za-z\d]{2,3}[-/]\d{2,4}\b'), ' ').replaceAll('*', '/');
  final code = _p(r'^(?:neft|rtgs|imps)[ -]*(?:(?:cr|dr|inw?|out)[ -]+)?[a-z]{4}[a-z]?\d{6,}[a-z0-9]*[ -]+(.+)').firstMatch(t);
  if (code != null) t = code[1]!;
  // Handles hold dashes of their own, so take them out before splitting.
  final handle = RegExp(r'[\w.#-]{2,}@\s?[a-zA-Z]{2,}').firstMatch(t.replaceAll('/', ' / ').replaceAll(RegExp(r'(?<=[A-Za-z\d])-(?=[\w.]+@)'), ' - '))?[0];
  final parts = t.split(RegExp(r'/|\s-\s|(?<=[A-Za-z .])-(?=[A-Za-z\d. ])|(?<=\d)-|-(?=\d)|:')).map((x) => x.trim().replaceAll(RegExp(r'\s+'), ' ')).where((x) => x.isNotEmpty);
  for (final x in parts) {
    final v = x.replaceFirst(_p(r'^sentimps\d+'), '').replaceAll(RegExp(r'\b(?:[xX*]*|[A-Za-z]{1,5})\d{5,}\w*\b'), ' ').replaceFirst(_p(r'^(?:upi|neft|imps|rtgs|pos|ach d|nach|to|by|from|trf|transfer to|transfer from|mr|mrs|ms|m/s|cr|dr)\b[ .]+(?=\S{2})'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (v.length < 2 || v.contains('@') || !RegExp('[A-Za-z]{2}').hasMatch(v) || _skip.hasMatch(v) || ifsc.containsKey(v) || v == 'PAYT' || _bankName.hasMatch(v)) continue;
    return tidy(v.replaceFirst(_p(r'\s+(?:salary|sal)\b.*$'), ''));
  }
  if (handle == null) return '';
  final h = handle.split('@').first.replaceAll(RegExp(r'[\d#]{4,}|[._-]+'), ' ').trim();
  return RegExp('[A-Za-z]{4}').hasMatch(h) && !_p('^(?:paytmqr|bharatpe|gpay|vyapar|ybl|merchant)').hasMatch(h) ? tidy(h) : '';
}

/// A shop on a card statement, without points, places and payment services.
String _shop(String s) {
  var t = s.replaceFirst(RegExp(r'^\d{6,}\s+'), '').replaceFirst(_p(r'^emi\s+(?=\S{3})'), '').replaceAll(_p(r'\s+convert\b'), '').replaceFirst(RegExp(r'\s*[+-]\s?\d+$'), '').replaceFirst(RegExp(r'\s+-?\d{1,4}$'), '').replaceFirst(RegExp(r'\s+[\d.,]*\s*(?:USD|EUR|GBP|AED|SGD|THB|AUD|CAD|JPY)$'), '');
  t = t.replaceFirst(_gateways, '').replaceFirst(_p(r'^upi(?:cc)?[/-](?:dr|cr)?[/-]?\d*[/-]?'), '').split('/').first.replaceAll(RegExp(r'\b\d{7,}\b'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  t = t.replaceFirst(_joined, '').trim();
  final short = t.replaceFirst(_place, '').trim();
  return tidy(short.length > 2 ? short : t);
}

const _capitals = {'KFC', 'PVR', 'LIC', 'IRCTC', 'BSNL', 'BESCOM', 'HDFC', 'ICICI', 'SBI', 'HP', 'IOCL', 'BPCL', 'HPCL', 'ATM', 'CRED', 'NPS', 'TV', 'UPI', 'MMT', 'IKEA', 'BMTC', 'DMRC', 'BMRCL'};

/// "MEERA STORES" is written "Meera Stores". Names that have small letters already stay as they are.
String tidy(String s) {
  final t = s.replaceAll(RegExp(r'^[\s*.,:_-]+|[\s*,:_-]+$'), '').trim(), v = t.length > 60 ? t.substring(0, 60).trim() : t;
  return RegExp('[a-z]').hasMatch(v) ? v : v.split(' ').map((w) => w.length < 2 || _capitals.contains(w) ? w : w[0] + w.substring(1).toLowerCase()).join(' ');
}
