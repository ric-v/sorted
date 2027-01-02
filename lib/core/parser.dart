import 'categories.dart';
import 'banks.dart';
import 'currency.dart';
import 'languages.dart';

enum Kind { drop, payment, unsure }

/// What one alert says.
class Alert {
  Kind kind = Kind.drop;
  String why = '';
  bool out = true;
  int paise = 0;
  String payee = '', account = '', ref = '', category = '', text = '';

  /// The last 3 or 4 digits of your account or card, where the message has them.
  String number = '';

  /// An amount in another currency, such as USD 12.50. [paise] is then only a guess.
  String foreign = '';

  /// False for own transfers, card bill payments and money received.
  bool spending = true;
}

RegExp _p(String s) => RegExp(s, caseSensitive: false);

const _num = r'([0-9][0-9,]*(?:\.[0-9]{1,2})?)';
const _end = r'(?=\s+(?:on|via|using|from|for|dated|dt|thru|ref ?no|ref|upi|avl|avbl|bal|not|if|at \d|by (?:upi|using)|is|was|has|credited|successfully|towards)\b|\s*(?:\.(?!\w+@)|[;,(\n])|\s*-\s|\s*$)';

/// Login codes. A match is dropped before anything is kept.
final _otp = _p(r"\bO\.?T\.?P\b|one[- ]?time[- ]?(pass|pin|code)|verification code|security code|login code|passcode|\b(code|password|pin) (is|:)|\bis (your|the) .{0,30}(code|password|pin)\b|(do not|don't|never) share (this|the|your) (code|pin|password)");
final _codeOnly = _p(r'\bcode\b.{0,20}\b\d{4,8}\b|\b\d{4,8}\b.{0,20}\bcode\b');
final _amt = _p(r'(?:\bRs[.:]?|\bINR|₹)\s*' + _num + r'|\b' + _num + r'\s*(?:INR|rupees)\b');

/// SBI leaves out the currency: "A/C X1234 debited by 450.0 on date 17Dec26".
final _bare = _p(r'\ba/?c\b.{0,24}\b(?:debited|credited) (?:by|with|for) ' + _num + r'(?=\s)');
final _balance = _p(r'(bal(ance)?|limit|lmt|avl|avbl|available|outstanding|total due|o/s)\W*(is|of|:)?\W*$');
final _notDone = _p(r"\bdeclined\b|\bfailed\b|unsuccessful|not successful|could not be|couldn't|has requested|requested (money|rs|inr|₹)|collect request|payment request|\bwill be (auto[- ]?)?(debited|deducted|charged)|\bto be debited|\bis due\b|due (on|date|by)|\bdue:|overdue|statement (is|for|has)|bill (is )?generated|minimum (amount|due)|min(imum)? amt|upcoming|scheduled|reminder|mandate (is |has been )?(created|registered|set)|autopay (is |has been )?(set|created|registered)");
final _promo = _p(r'\b(offer|win|flat|upto|up to|get|earn|save|apply now|pre-?approved|eligible|discount|coupon|voucher|click here|t&c|invest now|hurry|limited period)\b');
final _out = _p(r'\b(debited|spent|sent|paid|withdrawn|deducted|charged|purchase[d]?|dr\.?)\b|\bdebit (of|for|alert)\b|\b(txn|transaction|payment) (of|for)\b|\b(?:txn|debit) ?:? ?(?:rs|inr|₹)|\btransaction number \w+ (?:of|for) (?:rs|inr|₹)|thank you for using\b.{0,60}\bfor (?:rs|inr|₹)|\byour payment (?:on|at)\b.{0,80}\busing your\b.{0,90}\b(?:processed|successful)');
final _into = _p(r'\b(credited|received|refund(ed)?|reversed|reversal|deposited|cashback of)\b|\bcredit (of|alert|by)\b|\bcredit ?:? ?(?:rs|inr|₹)|\bpaid you\b|\bsent you\b');
final _toMe = _p(r'\byour?\b.{0,60}\bcredited\b|\bcredited (to|in) (your|a/c|ac|acct|account)|\breceived\b|\brefund|\breversed\b|\breversal\b|\bpaid you\b|\bsent you\b|\bcredit (of|alert|by)\b|\bcredit ?:? ?(?:rs|inr|₹)|\bdeposited\b');
final _strongOut = _p(r"\bdr\.? from\b|\b(debited|spent|withdrawn|deducted|charged)\b|^\W*sent (rs|inr|₹)|\bsent (rs|inr|₹)|\byou(?:'ve| have)? (paid|sent)\b|\bpaid (rs|inr|₹)");
final _maybe = _p(r'\b(txn|transaction|payment|a/c|acct|upi|card)\b');
final _acctMask = _p(r'(a/?c|acct?|account|card|ending)\.?\s*(no\.?|number|with|in|ending)?[\s:]*[xX*.]*\s*\d{3,6}\b');

/// Scapia's SMS give no card number: "your txn of ₹450.00 at X on your Scapia Federal RuPay credit card was successful".
final _myCard = _p(r'\byour [^\n.]{0,40}\b(?:credit|debit) card\b');
final _cardBill = _p(r'payment .{0,60}(received|credited).{0,60}(credit )?card|received .{0,60}towards your .{0,40}card|(credit )?card (bill )?payment|bill ?payment|cred\.?club|\bcred club|card bill');
final _own = _p(r'own account|self transfer|sweep|to self\b');
final _invest = _p(r'zerodha|indian clearing|indmoney|bse ?star|groww|nextbillion|upstox|angel (?:one|broking)|5paisa|dhan\b|smallcase|et ?money|kuvera|nse clearing|(?:icici|hdfc|kotak|sbi|axis) ?(?:direct|sec(?:urities)?\b)|mutual fund|\bnach.{0,20}(mf|sip)\b|\bsip\b|\bppf\b|public provident|sukanya|\be?nps\b|national pension|protean|safe ?gold|digi(?:tal)? ?gold|augmont|coin ?dcx|neblio|coin ?switch|bitcipher|wazir ?x|zanmai|zeb ?pay|mudrex|giottus');
final _ref = _p(r'(?:ref(?:erence)?|rrn|utr|txn id|transaction id|upi)\.?\s*(?:no|id|number)?\.?\s*(?:is\b)?\s*[:\-#]?\s*(\d{9,16})');
final _bal = _p(r'\b(?:avl|avbl|avail(?:able)?|clear|closing|current|updated|a/c|net|total)?\.? ?bal(?:ance)?\b[^0-9\n₹]{0,40}?(?:Rs\.?|INR|₹)\s*' + _num);

/// "Available Bal in HDFC Bank A/c XX1234 as on 31-DEC-26 is INR 5,000.00": other figures stand before the balance.
final _balIn = _p(r'\bbal(?:ance)?\.? (?:in|of|for)\b[^\n₹]{0,40}?\b(?:a/?c|acct?|account)\b[^\n₹]{0,60}?(?:\bis|:) ?(?:Rs\.?|INR|₹)\s*' + _num);
/// "Available Balance on 04-01-2027 is INR 12,000.00", from Yes Bank.
final _balOn = _p(r'\bbal(?:ance)?\.? (?:as )?on [\w/:.,\- ]{6,24}?\s*(?:is|:)\s*(?:Rs\.?|INR|₹)\s*' + _num);
final _limit = _p(r'\b(?:avl|avbl|avail(?:able)?)\.? ?(?:credit )?(?:limit|lmt|lt)\b[^0-9\n₹]{0,30}?(?:Rs\.?|INR|₹)\s*' + _num);
/// Axis Bank: UPI/P2M/629555556666/CHAAYOS.
final _payeeUpi = _p(r'\b(?:UPI|IMPS)[/:-] ?(?:(?:P2[AM]|DR|CR)/)?\d{6,}/([^\n/]{2,60}?)(?=/|\s*\n|\.(?![\w.-]*@)(?:\s|[A-Z][a-z]|$)|\s+(?:not you|avl|aval|bal|value)|\s*$)');

/// "Info: UPI/DMART. IDFC FIRST Bank" and Axis Bank cards, which give the shop a line of its own under the time.
final _payeeInfo = _p(r'\binfo ?[:-]* ?UPI/([a-z][^\n/]{1,50}?)(?=[/.\n]|$)'), _payeeLine = _p(r'\n\d\d-\d\d-\d{2,4},? \d\d:\d\d(?::\d\d)?(?: IST)?\n(?!UPI/|not you|avl|bal)([^\n]{2,50})\n');

/// "Amount ₹406.00 Merchant Swiggy Not you?" from Scapia, and "towards VPA cafe@okbank (COPPER CAFE)" from HDFC Bank.
final _payeeShop = _p(r'\bmerchant ?:?\s+(?!name\b)([^\n]{2,58}?)(?=\s+(?:not you|date|time|card|transaction|category|if |for |head |in case)\b|\.(?:\s|$)|\s*\n|\s*$)'), _payeeVpa = _p(r'\bVPA\s+\S+\s*\(([^()\n]{2,50})\)');

/// "on account of NEFT-ASHA" from Yes Bank, and "by ACH-DR-COPPER FUND 22102026" from Axis Bank.
final _payeeFor = _p(r'\b(?:on account of|by(?=\s+(?:ach|nach|autobpay|neft|imps|rtgs)\b))\s+(?:(?:ach|nach|neft|imps|rtgs|upi|autobpay|dr|cr|trf)\b[-/: ]*)*(?:[a-z]{0,6}\d{6,}[-/: ]+)?([a-z][^\n/]{1,58}?)(?=\s+\d{6,}|/|\.(?:\s|$)|\s+(?:avl|available|not you|if)\b|\s*[(;\n]|\s*$)');
final _payeeOut = [
  _payeeShop,
  _payeeVpa,
  _payeeUpi,
  _payeeInfo,
  _payeeLine,
  _payeeFor,
  // Emails of ICICI Bank and of Axis Bank.
  _p(r'\binfo ?: ?(?!UPI[/:-])([a-z][^\n]{1,58}?)(?=\.(?:\s|$)|\s*\n|\s*$)'),
  _p(r'\bmerchant name ?: ?([^\n]{2,58}?)(?=\s+(?:(?:' + bankWords + r')\b|card\b|date\b|available\b)|\s*\n|\s*$)'),
  _p(r'\bpayee\s+([^\n]{2,50}?)\s+for\s+(?:rs|inr|₹)'),
  _p(r';\s*([^;\n]{2,50}?)\s+credited\b'),
  _p(r'\b(?:paid|sent|debited|transferred|payment|trf|transfer)\b[^\n]{0,90}?\bto\s+(?!your\b|a/c|ac\b)([^\n]{2,60}?)' + _end),
  _p(r'(?:^|\n)\s*to\s+([^\n]{2,60}?)' + _end),
  _p(r'\bat\s+(?!\d)([^\n]{2,60}?)' + _end),
  _p(r'\bcard\b[^\n]{0,24}?\bon\s+\d[\w\-/]+\s+(?:on|at)\s+([^\n]{2,60}?)' + _end),
  _p(r'\bcard\s*[xX*]*\d{3,4}\s+@\s*([^\n]{2,60}?)(?=\s+\d|' + _end + r')'),
  _p(r'\btowards\s+([^\n]{2,60}?)' + _end),
  _p(r'\bto\s+(?!your\b|a/c|ac\b|block|report|\d)([^\n]{2,60}?)' + _end),
];
final _payeeIn = [
  _payeeUpi,
  _p(r'\bsender ?: ?([^\n]{2,50}?)(?=\s*\(|\s+[a-z]\. |\s*\n|\s*$)'),
  _payeeFor,
  _p(r'^\s*([^\n]{2,50}?)\s+(?:paid|sent) you\b'),
  _p(r'\bfrom\s+(?!your\b)([^\n]{2,60}?)' + _end),
  _p(r'\bby\s+(?!your\b)([^\n]{2,60}?)' + _end),
];
final _categories = [
  ('Groceries', _p(r'instamart|blinkit|grofers|zepto|bigbasket|grocer|supermar|lulu|hypermar|fresh|\bmart\b|dmart|milk|kirana|provision store|home needs|basket|stop n shop|dunzo|country delight|reliance (?:fresh|smart)|spencer.?s|star bazaar|ratnadeep|vishal mega')),
  ('Fuel and car', _p(r'shell|fuel|petrol|indian ?oil|bpcl|hpcl|hindustan petro|car wash|parkplus|fastag|parking|honda|maruti|hyundai|tata motors|toyota|mahindra auto|bajaj auto|hero moto|royal enfield|nayara|\bev charg')),
  ('Travel and entertainment', _p(r'agoda|flight|redbus|irctc|railway|airbnb|makemytrip|mmt|easemytrip|indigo|rapido|roppen|namma|uber|blusmart|\bbmtc|tummoc|\bola\b|pvr|bookmyshow|cinepolis|playstation|playo|district|resort|metro|\bbmrc|\bdmrc|movie|cinema|cleartrip|goibibo|ixigo|yatra|air ?india|akasa|spicejet|abhibus|\binox\b|ksrtc|msrtc|tsrtc|apsrtc')),
  ('Eating out and delivery', _p(r'swiggy|zomato|eternal|cafe|coffee|restau|pizza|kfc|bake|dining|dineout|food|brew|domino|\btea\b|chaayos|biriy|hotel|burger|mcdonald|starbucks|liquor|wine|\bbar\b|kabab|kebab|eatclub|faasos|behrouz|subway|haldiram|barbeque|dhaba|sweets|bakery|ice ?cream')),
  ('Internet, rentals, subscriptions', _p(r'rentomojo|furlenco|\bjio|airtel|google|youtube|netflix|prime video|spotify|cursor|claude|anthropic|openai|godaddy|vercel|hotstar|bsnl|vodafone|\bvi (?:prepaid|postpaid)|fibernet|hathway|sony ?liv|zee5|tata ?(?:play|sky)|dish ?tv|sun direct|apple\.com|icloud|microsoft|adobe')),
  ('Health', _p(r'hospit|superhealth|pharma|medical|apollo|clinic|optical|1mg|netmeds|diagnost|pharmeasy|medplus|practo|lal path|thyrocare|dental')),
  ('Insurance', _p(r'insur|hdfc ?ergo|acko|\blic\b|star health|niva bupa|care health|(?:tata aia|max|sbi) life|go digit|assurance|icici ?pru|\bipru|policybazaar')),
  ('Rent', _p(r'cred\.?rent|house rent')),
  ('Shopping', _p(r'amazon|myntra|nykaa|flipkart|ajio|meesho|cred ?store|asics|h ?& ?m\b|xiaomi|fashion|croma|ikea|decathlon|tata ?cliq|lifestyle|pantaloons|westside|zudio|reliance (?:digital|trends)|vijay sales|firstcry|lenskart|jewel')),
  // These come last, so that older files keep the category they know.
  ('Household bills', _p(r'electric|bescom|msedcl|mahavitaran|tangedco|tneb|\bbses\b|tata power|adani (?:elec|gas)|torrent power|kseb|\w+pdcl\b|\bcesc\b|vvnl\b|\bvcl\b|indane|bharat ?gas|\bhp ?gas|gas (?:agency|service)|\b[im]gl\b|water (?:board|supply|tax)|jal board|bwssb|property tax')),
  ('Education', _p(r'school|college|universit|academy|tuition|vidyalaya|vedantu|udemy|coursera')),
  ('Personal care', _p(r'salon|\bspa\b|parlou?r|barber|urban ?(?:company|clap)')),
  (homeCare, _p(r'hardware|plumb|electrician|carpent|pest control|\bmaid\b|housekeep|appliance repair|home triangle|nobroker')),
  ('Kids', _p(r'\bkids?\b|kidz|\btoys?\b|hamleys|daycare|day care|creche|pre ?school')),
  ('Pets', _p(r'\bpets?\b|supertails|heads up for tails|\bvet\b|veterinar')),
  ('Fitness', _p(r'\bgym\b|cult\.?fit|fitness|\bifit\b|betterme|yoga|pilates')),
  (taxes, _p(r'income ?tax|passport seva|challan|cleartax|parivahan|\bgst payment|e-?gov|municipal')),
  ('Gifts and donations', _p(r'\bdonat(?:e|ions?)\b|temple|mandir|church|masjid|gurudwara|charit|ketto|milaap|give ?india|ferns n petals')),
];

bool isLoginCode(String text) {
  final s = inEnglish(text);
  return _otp.hasMatch(s) || !_amt.hasMatch(s) && !_bare.hasMatch(s) && _codeOnly.hasMatch(s);
}

/// Reads one alert.
///
/// [bankApp] is true for a bank or payment app, and false for shared apps such as SMS and email.
/// [known] holds the account names in finance.json, so that a payment gets the name used there.
Alert parse(bool bankApp, String appLabel, String title, String body, [List<String> known = const [], Map<String, String> own = const {}]) {
  final r = Alert();
  title = clean(title);
  body = _cut(clean(body), 4000);
  appLabel = clean(appLabel);
  final shown = _cut(title.isEmpty ? body : '$title\n$body', 4000);
  title = inEnglish(title);
  body = inEnglish(body);
  final all = title.isEmpty ? body : '$title\n$body';
  if (isLoginCode(all)) return r..why = 'code';
  if (!bankApp && !((bankOfSender(title, own) != null || anyBank.hasMatch(all)) && (_acctMask.hasMatch(all) || _strongOut.hasMatch(all) || _myCard.hasMatch(all) && (_out.hasMatch(all) || _toMe.hasMatch(all))))) return r..why = 'not a bank message';

  var amt = _amount(body);
  if (amt <= 0) amt = _amount(title);
  if (amt <= 0) {
    final f = _strongOut.hasMatch(all) || _toMe.hasMatch(all) || _out.hasMatch(all) ? foreignIn(body) : null;
    if (f == null) return r..why = 'no amount';
    r.foreign = f.text;
    amt = f.paise;
  }
  if (_notDone.hasMatch(all)) return r..why = 'not a completed payment';
  final strong = _strongOut.hasMatch(all), toMe = _toMe.hasMatch(all), out = _out.hasMatch(all), into = _into.hasMatch(all);
  if (!strong && !toMe && _promo.hasMatch(all)) return r..why = 'promotion';
  if (!out && !into && !_maybe.hasMatch(all)) return r..why = 'no payment words';
  r
    ..paise = amt
    ..text = _mask(shown)
    ..ref = _ref.firstMatch(all)?[1] ?? ''
    ..account = account(all, bankApp ? appLabel : '', known, title, own)
    ..number = numberIn(all);
  if (!out && !into) {
    r
      ..kind = Kind.unsure
      ..payee = _payee(_payeeOut, body);
    return r..category = categoryOf('${r.payee} $all');
  }
  r.kind = Kind.payment;
  // "Your a/c debited for Rs 240; SWIGGY credited" is money out: the strong outgoing word wins unless it is a refund.
  final refund = _refund.hasMatch(all);
  r.out = !(refund || toMe && !strong || into && !out);
  r.payee = _payee(r.out ? _payeeOut : _payeeIn, body);
  if (r.payee.isEmpty && title.isNotEmpty) r.payee = _payee(r.out ? _payeeOut : _payeeIn, title);
  final other = _cardBill.hasMatch(all)
      ? 'Card bill'
      : _own.hasMatch(all)
      ? 'Own transfer'
      : _invest.hasMatch(r.payee)
      ? 'Investment'
      : !r.out
      ? 'Money in'
      : '';
  r.spending = other.isEmpty;
  return r..category = r.spending ? categoryOf(r.payee) : other;
}

final _refund = _p(r'refund|revers'), _phone = RegExp(r'[+]?\d{7,}');

/// A bank's sender name, such as AX-KOTAKB-S. Phone numbers and advertising senders (ending in -P) never match, so their messages are not opened.
bool bankSender(String? from, [Map<String, String> own = const {}]) => from != null && !_phone.hasMatch(from) && !from.toUpperCase().endsWith('-P') && bankOfSender(from, own) != null;

final _cardNumber = _p(r'card(?: ?(?:no\b\.?|number|ending|with|in|account|member))*[\s.:#(]*[xX*•\s-]*?(\d{3,5})(?![\d,]|\.\d|[-/:]\d)');
final _bankNumber = _p(r'(?<!loan )(?<!deposit )(?<!\bfd )(?<!\brd )\b(?:a ?/? ?c|acct?|account)(?:\b|(?=[xX*]))\.?(?: ?(?:no\b\.?|number|ending|with|in\b|:|-))* *((?:[xXn*•.\d-]*\D)?\d{3,})(?![\d,]|\.\d|[-/:]\d)');
final _theirs = _p(r'\b(?:to|cr\.? to|credited to)\s*$'), _fromThem = _p(r'\bfrom\s*$');

/// The last digits of your own account or card in a message, or empty. The number of a debit card is not that of its account.
String numberIn(String s) {
  s = inEnglish(s);
  final card = _isCard(s), into = _toMe.hasMatch(s) && !_strongOut.hasMatch(s);
  for (final m in (card ? _cardNumber : _bankNumber).allMatches(s)) {
    if (!card && (into ? _fromThem : _theirs).hasMatch(s.substring(m.start < 20 ? 0 : m.start - 20, m.start))) continue;
    final d = RegExp(r'\d+$').firstMatch(m[1]!)![0]!;
    return d.length > 4 ? d.substring(d.length - 4) : d;
  }
  return '';
}

/// The balance of a bank account, or the limit left on a card, in paise. -1 when the message has none.
int balance(String body, bool card) {
  final s = inEnglish(clean(body)), m = card ? _limit.firstMatch(s) ?? (_credit.hasMatch(s) ? _bal.firstMatch(s) : null) : _bal.firstMatch(s) ?? _balOn.firstMatch(s) ?? _balIn.firstMatch(s);
  return m == null ? -1 : (double.parse(m[1]!.replaceAll(',', '')) * 100).round();
}

String _cut(String s, int n) => s.length > n ? s.substring(0, n) : s;

final _invisible = RegExp('[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]'), _blanks = RegExp(r'[ \t\r]+'), _breaks = RegExp(r' ?\n ?');
String clean(String? s) => (s ?? '').replaceAll(_invisible, '').replaceAll('\u00A0', ' ').replaceAll(_blanks, ' ').replaceAll(_breaks, '\n').trim();

/// The first amount that is not a balance or a limit.
int _amount(String s) {
  final told = _balIn.firstMatch(s);
  for (final m in _amt.allMatches(s)) {
    if (_balance.hasMatch(s.substring(m.start < 28 ? 0 : m.start - 28, m.start)) || told != null && m.start >= told.start && m.start < told.end) continue;
    final v = double.parse((m[1] ?? m[2])!.replaceAll(',', '')) * 100;
    if (v > 0 && v < 1e11) return v.round();
  }
  final bare = _bare.firstMatch(s);
  return bare == null ? 0 : (double.parse(bare[1]!.replaceAll(',', '')) * 100).round();
}

/// Emails give the UPI address and then the name.
final _address = RegExp(r'^[\w.-]+@\w+\s+(?=[A-Za-z])');
final _titles = RegExp(r'^(?:VPA|UPI|M/s\.?|Mr\.?|Ms\.?|Mrs\.?)[\s:]+|^UPI_'), _tail = RegExp(r'[\s*:_-]+$'), _letter = RegExp('[A-Za-z]');
final _notPayee = _p(r'^(?:your|the|an?|a/c|ac|acct|account|you|us|this|it|rs|inr|support|customer care|(?:check|click|know|block|report|contact|call|reach|view|avoid|dispute|log ?in|ensure|stop)(?= |$))(?![\w-])|^(?:₹|(kotak|idfc)( first)? ?bank|' + bankWords + r')');

/// False for what no shop or person is called, such as "Support" from "Head to Support", and for a name with a code of the bank in front.
bool isPayee(String s) => s.isNotEmpty && !_notPayee.hasMatch(s) && !_coded.hasMatch(s);
final _coded = _p(r'^(?:UPI_|(?:IMPS|NEFT|RTGS|UPI)/)');
String _payee(List<RegExp> patterns, String s) {
  for (final p in patterns) {
    for (final m in p.allMatches(s)) {
      final v = m[1]!.trim().replaceFirst(_titles, '').replaceFirst(_address, '').replaceFirst(_tail, '').trim();
      if (v.length < 2 || !_letter.hasMatch(v) || _notPayee.hasMatch(v)) continue;
      return _cut(v, 60);
    }
  }
  return '';
}

final _near = _p(r'(?:from|using|on|in|your|via)\s+(your\s+)?((?:' + bankWords + r')[^\n.;]{0,60})');
final _credit = _p('credit ?card'), _creditCard = _p(r'credit ?card|\bcard\b'), _atm = _p(r'\bwithdrawn\b|\bcash withdrawal\b'), _debitCard = _p('debit card'), _card = _p('card');

/// The account a message is about, by its name in finance.json, or empty. [from] is the sender or the title.
///
/// A bank that has no account yet gets one under the bank's own name.
String account(String s, String label, List<String> known, [String from = '', Map<String, String> own = const {}]) {
  s = inEnglish(s);
  final m = _near.firstMatch(s), near = m?[2] ?? '', sender = bankOfSender(from, own);
  Bank? bankIn(String w) => w.isEmpty ? null : banks.where((b) => b.said.hasMatch(w)).firstOrNull;
  // Read the "from" / "on your" side first, so a payee's bank is not taken for yours.
  final first = bankIn(near), others = [bankIn(label), sender ?? bankIn(from)];
  for (final b in [first, ...others]) {
    final a = b == null ? '' : _mine(b, s, known);
    if (a.isNotEmpty) return a;
  }
  // "Received from HDFC Bank" names the bank of whoever paid.
  final sure = m != null && (m[1] != null || m[0]!.toLowerCase().startsWith('your') || !_toMe.hasMatch(s)) ? first : null;
  for (final b in [...others, sure]) {
    if (b != null) return _isCard(s) ? b.card : b.name;
  }
  if (known.isEmpty) {
    final b = bankIn(s);
    return b == null ? '' : _isCard(s) ? b.card : b.name;
  }
  for (final b in banks) {
    final a = b.said.hasMatch(s) ? _mine(b, s, known) : '';
    if (a.isNotEmpty) return a;
  }
  return '';
}

/// Cash comes from an account, also where the message says only "Bank Card".
bool _isCard(String s) => _creditCard.hasMatch(s) && !_debitCard.hasMatch(s) && (_credit.hasMatch(s) || !_atm.hasMatch(s));

/// Your account of the right kind with this bank, or else another one with it.
String _mine(Bank b, String all, List<String> known) {
  final card = _isCard(all), mine = known.where((n) => n == b.name || n == b.card || b.said.hasMatch(n)).toList(), same = mine.where((n) => _card.hasMatch(n) == card).firstOrNull;
  if (same != null) return same;
  // The app gave the other one its name, so this is a second account and not another name for the first.
  if (card ? _credit.hasMatch(all) : mine.contains(b.card)) return '';
  return mine.firstOrNull ?? '';
}

/// Empty when nothing fits, which puts the payment on the review list.
String categoryOf(String s) {
  for (final (name, p) in _categories) {
    if (p.hasMatch(s)) return finer(name, s);
  }
  return '';
}

final _link = RegExp(r'https?://\S+'), _long = RegExp(r'(?<![\d.,])\d{7,}(?![\d]*[.,]\d)');

/// Hides all but the last 4 digits of long numbers, and links. Amounts keep their digits.
String _mask(String s) => _cut(s.replaceAll(_link, '[link]').replaceAllMapped(_long, (m) => 'xx${m[0]!.substring(m[0]!.length - 4)}'), 400);
