import 'banks.dart';

/// What can be wrong with a payment that was read from a message.
enum Wrong {
  amount('The amount'),
  payee('Who it went to'),
  account('The account'),
  date('The date'),
  way('In or out'),
  none('It is no payment');

  const Wrong(this.text);
  final String text;
}

/// A piece of a message. Only a [word] can be covered.
typedef Piece = ({String text, bool word});

// The words that bank messages are made of. Any other word could be a name, so it is replaced. A list of names to replace would always miss one.
final _plain = RegExp(
  '^(?:${[
    'a|an|the|of|on|at|in|to|from|by|for|via|with|and|or|is|was|has|have|been|be|are|as|if|not|no|nor|your|you|ur|we|our|it|this|that|will|if|any|only|using|through|towards|against|into|per|up|till|upto|dear|customer|cardholder|user|sir|madam|hi|hello|thank|thanks|please|pls|kindly|do|did|done',
    'c|x|ac|acct|acc|account|accounts|savings|saving|current|salary|card|cards|credit|debit|prepaid|wallet|bank|ending|ends|number|xx|xxx|xxxx|xxxxx|xxxxxx|xxxxxxx|xxxxxxxx',
    'rs|inr|rupees|rupee|usd|eur|gbp|amt|amount|sum|total|min|minimum|max|maximum|bal|balance|avl|avbl|avail|available|aval|clear|clr|limit|lmt|outstanding|os|due|dues|bill|statement|emi|loan|interest|charges|charge|fee|fees|gst|tax|cashback|reward|rewards|points',
    'debited|credited|debit|credit|dr|cr|deducted|added|sent|received|recd|paid|pay|payment|payments|spent|used|made|done|purchase|purchased|withdrawn|withdrawal|deposited|deposit|deposits|transferred|transfer|transaction|transactions|txn|txns|trf|tfr|autopay|mandate|mandates|refund|refunded|reversed|reversal|failed|declined|successful|successfully|success|processed|registered|scheduled|executed|approved|initiated|requested|request|blocked|pending|completed|presented|collected|set|fund|funds|money|cash|cheque|chq',
    'upi|imps|neft|rtgs|nach|ach|ecs|ecom|pos|atm|vpa|qr|utr|rrn|ref|refno|id|info|no|nos|net|netbanking|banking|mobile|online|branch|helpline|toll|free',
    'call|sms|block|report|click|visit|website|app|link|know|more|details|otp|pin|cvv|share|never|dispute|disputed|issue|issues|contact|help|care|reply|forward|avoid|ignore|already|immediately|now|date|dated|dt|time|hrs|am|pm|ist|today|yesterday|tomorrow|day|days|month|year',
    'visa|mastercard|master|rupay|amex|american|express|platinum|gold|signature|classic',
  ].join('|')})\$',
  caseSensitive: false,
);
final _month = RegExp(r'^(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)$', caseSensitive: false);
final _pieces = RegExp(r'[\p{L}\p{M}]+|\p{N}+|[^\p{L}\p{M}\p{N}]+', unicode: true), _letter = RegExp(r'^\p{L}', unicode: true), _digit = RegExp(r'^\p{N}', unicode: true);

/// The names of banks say how a message has to be read, and say nothing about who wrote it.
final _bankWords = {for (final b in banks) for (final w in '${b.name} ${b.card}'.toLowerCase().split(RegExp('[^a-z]+'))) if (w.length > 2) w};

/// A message with everything replaced that could say who you are, whom you paid, how much or when. Its shape stays, because that is what the reading goes by.
List<Piece> covered(String text) {
  final all = [for (final m in _pieces.allMatches(text.length > 1200 ? text.substring(0, 1200) : text)) m[0]!];
  return [
    for (final (i, s) in all.indexed)
      if (_digit.hasMatch(s))
        (text: '0' * s.runes.length, word: false)
      else if (!_letter.hasMatch(s))
        (text: s.replaceAll(RegExp(r'\s+'), ' '), word: false)
      else if (_month.hasMatch(s) && (_near(all, i, -1) || _near(all, i, 1)))
        (text: _as(s, 'jan'), word: true)
      else
        // Next to an @ even a plain word can be part of an address.
        (text: !_at(all, i) && (_plain.hasMatch(s) || _bankWords.contains(s.toLowerCase())) ? s : _as(s, 'abcdef'), word: true),
  ];
}

/// Whether there is a number beside it, with no more than a mark between them.
bool _near(List<String> all, int i, int by) {
  final a = i + by, b = a + by;
  bool digit(int k) => k >= 0 && k < all.length && _digit.hasMatch(all[k]);
  return digit(a) || digit(b) && all[a].trim().length <= 1;
}

bool _at(List<String> all, int i) => i > 0 && all[i - 1].contains('@') || i + 1 < all.length && all[i + 1].startsWith(RegExp(r'[.\-_]*@'));

String _as(String s, String to) => s != s.toLowerCase() && s == s.toUpperCase() && s.length > 1
    ? to.toUpperCase()
    : s[0] != s[0].toLowerCase()
    ? to[0].toUpperCase() + to.substring(1)
    : to;

/// The report as a new issue on GitHub, filled in. Nothing is sent before you submit it there.
String issueFor({required String message, required String sender, required Set<Wrong> wrong, required String app}) {
  final what = [for (final w in Wrong.values) if (wrong.contains(w)) w.text].join(', ');
  return Uri.https('github.com', '/ric-v/sorted/issues/new', {
    'title': 'Wrong reading${sender.isEmpty ? '' : ' of $sender'}: $what',
    'body': '**Message**, with amounts, names, dates and numbers replaced by the app:\n\n```\n${message.replaceAll('`', "'")}\n```\n\n**Sender:** ${sender.isEmpty ? 'not known' : sender}\n**Wrong:** $what\n**App:** $app\n',
  }).toString();
}
