import 'categories.dart' show loose;
import 'json.dart';
import 'parser.dart' show categoryOf;

// Reads a payment from a few typed words, such as "250 lunch", and from a screenshot of a payment app.

/// What is known of a payment that is about to be added.
class Draft {
  const Draft({this.paise = 0, this.payee = '', this.category = '', this.account = '', this.day = '', this.ref = '', this.out = true, this.at = 0, this.since = 0});
  final int paise;
  final String payee, category, account, day, ref;
  final bool out;

  /// The time it is put at, when it fills a gap that began at [since]. 0 for now.
  final int at, since;
}

/// Everyday words that are no shop.
final _words = <(String, RegExp)>[
  for (final (c, w) in const [
    ('Eating out and delivery', 'lunch|dinner|breakfast|snacks?|chai|tea|coffee|juice|meals?|thali|dosa|parcel|चाय|खाना|नाश्ता|कॉफ़ी'),
    ('Groceries', 'veg(?:gies|etables?)?|sabzi|fruits?|milk|eggs?|bread|curd|ration|सब्ज़ी|सब्जी|दूध|राशन|फल|किराना'),
    ('Cabs', 'auto|cab|taxi|rickshaw|ऑटो|टैक्सी'),
    ('Public transport', 'bus|metro|train|ticket|बस|मेट्रो|ट्रेन'),
    ('Fuel', 'petrol|diesel|cng|fuel|पेट्रोल|डीज़ल'),
    ('Car', 'parking|toll|puncture'),
    ('Health', 'medicines?|doctor|tablets?|दवा|दवाई|डॉक्टर'),
    ('Personal care', 'hair ?cut|shave|बाल'),
    ('Entertainment', 'movie|cinema|फ़िल्म'),
    ('Shopping', 'clothes|shirt|shoes|कपड़े|जूते'),
    (loose, 'tips?'),
  ])
    (c, RegExp('(?<!\\S)(?:$w)(?!\\S)', caseSensitive: false)),
];

/// The category that the name of a shop, or an everyday word, points to. Empty when neither does.
String categoryOfWords(String s) => _words.where((w) => w.$2.hasMatch(s)).firstOrNull?.$1 ?? categoryOf(s);

final _sum = RegExp(r'(?<![\w.])(?:₹|rs\.?|inr)? ?(\d[\d,]*(?:\.\d{1,2})?)(k)?(?:/-)?(?![\w.])', caseSensitive: false);
final _when = RegExp(r'(?<!\S)(today|yesterday|आज|कल)(?!\S)', caseSensitive: false), _small = RegExp(r'^(?:(?:for|at|on|to|from|by|with|using|in|via|paid)\b ?)+|(?: ?\b(?:for|at|on|to|from|by|with|using|in|via|paid))+$', caseSensitive: false);

/// Reads "250 lunch", "tea 20 cash" or "1.5k shoes yesterday card". [accounts] are your own.
Draft typed(String text, List<String> accounts, String today) {
  var s = text.replaceAll(RegExp(r'\s+'), ' ').trim(), day = today, account = '';
  final m = _sum.firstMatch(s);
  final paise = m == null ? 0 : roundUp(double.parse(m[1]!.replaceAll(',', '')) * (m[2] == null ? 100 : 100000));
  if (m != null) s = s.replaceRange(m.start, m.end, ' ');
  s = s.replaceFirstMapped(_when, (m) {
    if (const ['yesterday', 'कल'].contains(m[1]!.toLowerCase())) day = dayOf(dayNumber(today) - 1);
    return ' ';
  });
  // The longest name first, so that "kotak card" is not taken for "kotak". A bank's first word is enough.
  final names = <(String, String)>[
    for (final a in accounts) ...[(a.toLowerCase(), a), if (!a.toLowerCase().contains('card') && a.contains(' ')) (a.toLowerCase().split(' ').first, a)],
  ]..sort((a, b) => b.$1.length - a.$1.length);
  for (final (n, a) in names) {
    final at = RegExp('(?<!\\S)${RegExp.escape(n)}(?!\\S)', caseSensitive: false).firstMatch(s);
    if (at == null || n.length < 2) continue;
    account = a;
    s = s.replaceRange(at.start, at.end, ' ');
    break;
  }
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim().replaceFirst(_small, '').trim();
  // "for lunch with" can have such words at both ends.
  s = s.replaceFirst(_small, '').trim();
  return Draft(paise: paise, payee: s.isEmpty ? '' : '${s[0].toUpperCase()}${s.substring(1)}', category: categoryOfWords(s), account: account, day: day);
}

RegExp _p(String s) => RegExp(s, caseSensitive: false);

final _done = _p(r'\b(?:completed|success(?:ful(?:ly)?)?|paid (?:to|successfully)|payment (?:done|complete)|money sent|transferred|debited from|received from|credited to|sent to)\b');
final _isUpi = _p(r'\bupi\b|\butr\b|google pay|phonepe|paytm|\bbhim\b|@[a-z]{2,}|debited from|transaction id'), _failed = _p(r'\b(?:failed|declined|pending|processing|unsuccessful|request(?:ed)?)\b');
// The rupee sign is read as another letter now and then.
final _rupees = _p(r'(?:₹|\brs\.?|\binr)\s?(\d[\d,]*(?:\.\d{1,2})?)(?![\d:])'), _alone = RegExp(r'^\W{0,2}[₹RFZTt<&]?\s?(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d{1,6}(?:\.\d{1,2})?)\W{0,2}$');
final _utr = _p(r'(?:upi (?:transaction|txn|ref(?:erence)?)|utr|rrn|ref(?:erence)?)[ .:]*(?:id|no|number)?[ .:#]*(\d{12})\b'), _twelve = RegExp(r'(?<!\d)(\d{12})(?!\d)');
final _who = _p(r'^(?:paid to|money sent to|sent to|transferred to|to|banking name)\s*:?\s*(.*)$'), _whoIn = _p(r'^(?:received from|from|money received from)\s*:?\s*(.*)$');
final _noName = _p(r'^(?:₹|rs\b|\d|upi|utr|google|phonepe|transaction|completed|paid|a/c|xx|x{2,}|\*|from\b|to\b|debited|credited|banking)|^\W*$|@');
final _words1 = _p(r'^rupees? (.+?)(?: only)?$');
const _units = {'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16, 'seventeen': 17, 'eighteen': 18, 'nineteen': 19, 'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90};

/// "Two Hundred Forty" as a number, or 0 when a word is no number.
int _spoken(String s) {
  var sum = 0, part = 0;
  for (final w in s.toLowerCase().split(RegExp(r'[^a-z]+'))) {
    if (w.isEmpty || w == 'and') continue;
    final n = _units[w];
    if (n != null) {
      part += n;
    } else if (w == 'hundred') {
      part *= 100;
    } else if (w == 'thousand' || w == 'lakh') {
      sum += part * (w == 'lakh' ? 100000 : 1000);
      part = 0;
    } else {
      return 0;
    }
  }
  return sum + part;
}

/// Reads a screenshot that a UPI app shows after a payment. Null when it is something else, or says that nothing was paid.
///
/// [accountOf] finds your account in the line that names it, and [dayOf] a day in a line.
Draft? paidOn(List<String> lines, String Function(String) accountOf, String Function(String) dayIn) {
  final text = lines.join('\n');
  if (!_done.hasMatch(text) || !_isUpi.hasMatch(text) || _failed.hasMatch(text)) return null;
  var paise = 0;
  final spoken = lines.map((l) => _words1.firstMatch(l.trim())).nonNulls.map((m) => _spoken(m[1]!)).where((n) => n > 0).firstOrNull;
  int read(Match m) => roundUp(double.parse(m[1]!.replaceAll(',', '')) * 100);
  if (spoken != null) {
    paise = spoken * 100;
  } else if (_rupees.firstMatch(text) case final m?) {
    paise = read(m);
  } else {
    // Without its sign: a figure that has a line to itself.
    for (final l in lines) {
      if (_alone.firstMatch(l.trim()) case final m?) {
        paise = read(m);
        break;
      }
    }
  }
  if (paise <= 0) return null;
  final into = _p(r'received from|credited to|you received|money received').hasMatch(text) && !_p(r'paid to|debited from|sent to').hasMatch(text);
  var payee = '';
  for (final (i, l) in lines.indexed) {
    final m = (into ? _whoIn : _who).firstMatch(l.trim());
    if (m == null) continue;
    for (final s in [m[1]!, if (i + 1 < lines.length) lines[i + 1], if (i + 2 < lines.length) lines[i + 2]]) {
      // The amount can stand on the same line.
      final name = s.replaceFirst(RegExp(r'\s*[₹RFZ]?\s?\d[\d,]*(?:\.\d{1,2})?\s*$'), '').trim();
      if (name.length < 2 || _noName.hasMatch(name)) continue;
      payee = name.length > 60 ? name.substring(0, 60) : name;
      break;
    }
    if (payee.isNotEmpty) break;
  }
  var account = '';
  final mark = into ? _p('credited to|^to\\b') : _p('debited from|^from\\b|paid (?:from|with|using)');
  for (final (i, l) in lines.indexed) {
    if (!mark.hasMatch(l.trim())) continue;
    account = [l, if (i + 1 < lines.length) lines[i + 1], if (i + 2 < lines.length) lines[i + 2]].map(accountOf).where((a) => a.isNotEmpty).firstOrNull ?? '';
    if (account.isNotEmpty) break;
  }
  if (account.isEmpty) account = lines.where((l) => !_who.hasMatch(l.trim())).map(accountOf).where((a) => a.isNotEmpty).firstOrNull ?? '';
  return Draft(paise: paise, payee: payee, category: into ? '' : categoryOfWords(payee), account: account, day: lines.map(dayIn).where((d) => d.isNotEmpty).firstOrNull ?? '', ref: (_utr.firstMatch(text) ?? _twelve.firstMatch(text))?[1] ?? '', out: !into);
}
