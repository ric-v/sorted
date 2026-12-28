import 'json.dart';

const loose = 'Other day-to-day', noDetails = 'Card bills without details';
const subscriptions = 'Subscriptions', internet = 'Internet and phone', rentals = 'Rentals';

/// What comes back every month on its own.
const regular = {subscriptions, internet, rentals};

/// The wide categories of files made before 0.17, and what each was split into. Such a file keeps its names: the app sorts the payments into the parts as it reads them.
const wide = {
  'Fuel and car': ['Fuel', 'Car'],
  'Travel and entertainment': ['Cabs', 'Public transport', 'Trips', 'Entertainment'],
  'Internet, rentals, subscriptions': [internet, subscriptions, rentals],
};
final _parts = {for (final l in wide.values) ...l};

RegExp _p(String s) => RegExp(s, caseSensitive: false);

// The first that fits counts. The last of each kind is for everything else.
final _finer = {
  'Fuel and car': [('Fuel', _p(r'shell|fuel|petrol|\bpetro\b|indian ?oil|bpcl|hpcl|nayara|\bev charg|\bcng\b')), ('Car', _p(''))],
  'Travel and entertainment': [
    ('Public transport', _p(r'metro|\b[bd]mrc|\bbmtc|ksrtc|msrtc|tsrtc|apsrtc|tummoc')),
    ('Cabs', _p(r'uber|\bola\b|rapido|roppen|namma|blusmart|\bcabs?\b|\btaxi')),
    (
      'Trips',
      _p(r'agoda|flight|redbus|irctc|railway|airbnb|makemytrip|\bmmt|easemytrip|\bemt\b|indigo|\bresor|cleartrip|goibibo|ixigo|confirmtkt|yatra|air ?india|akasa|spicejet|abhibus|\bktdc|booking\.com|\bhotel|homestay|travel|airline|airport'),
    ),
    ('Entertainment', _p('')),
  ],
  'Internet, rentals, subscriptions': [
    (rentals, _p(r'rentomojo|furlenco|rent(?:al|ickle)')),
    (subscriptions, _p(r'jio ?(?:hotstar|cinema|saavn)|airtel ?(?:xstream|black)')),
    (internet, _p(r'\bjio(?!p)|reliance jio|airtel(?! ?(?:payments )?bank)|bsnl|vodafone|\bvi (?:prepaid|postpaid)|fiber ?net|hathway|broadband|\bact fibernet')),
    (loose, _p(r'annual fee|program fee|debit card annual|^chrg')),
    (subscriptions, _p('')),
  ],
};

/// The narrow category of a payment that has a wide one. Other categories stay as they are. [text] is what the bank wrote, for payees that say nothing.
String finer(String category, String payee, [String text = '']) {
  final l = _finer[category];
  if (l == null) return category;
  final last = l.length - 1;
  for (final s in [payee, text]) {
    for (final (name, p) in l.take(last)) {
      if (p.hasMatch(s)) return name;
    }
  }
  return l[last].$1;
}

/// [names] and, for a wide category among them, its parts.
List<String> withParts(Iterable<String> names) => [for (final c in names) ...[c, ...?wide[c]]];

/// The line of a budget that [category] counts for. A line of its own wins over one for a wide category.
int lineOf(List<List<String>> lines, String category) {
  final own = lines.indexWhere((l) => l.contains(category));
  return own >= 0 || !_parts.contains(category) ? own : lines.indexWhere((l) => withParts(l).contains(category));
}

/// Whether a budget line for a wide category was replaced by lines for its parts.
bool isRetired(List<String> line, num? limit) => limit == 0 && line.length == 1 && wide.containsKey(line.single);
const _transfer = {'Own transfer', 'Card bill (itemised)'}, _income = {'Salary', 'Interest', 'Other money in'}, _investing = {'Investment', 'Investment money back'};
const _oneOff = {'Wedding', 'House move', 'One-off purchase', 'One-off money back', 'To confirm'};

/// "Sent to family" can name someone too, such as "Sent to Sam and family".
final _family = RegExp(r'^(Sent to|From) (.+ )?family$');
bool isFamily(String category) => _family.hasMatch(category);

/// Categories that a file made before 0.6 does not have, and the last ones that came with 0.18. In such a file the app gives one to payments only after you picked it once, because a limit there may count on the old ones.
const newerCategories = ['Household bills', 'Education', 'Personal care', 'Gifts and donations', homeCare, 'Kids', 'Pets', 'Fitness', cardEmi, bankFees, taxes, cash];
const homeCare = 'Home help and repairs', cardEmi = 'Card EMI', bankFees = 'Bank charges', taxes = 'Taxes and government fees', cash = 'Cash withdrawals';

/// Whether the app may give a payment the category [c] by itself, in a file with the categories [names].
bool mayGive(String c, Iterable<Object?> names) => !newerCategories.contains(c) || names.contains(c) || names.contains(newerCategories.first);

/// Some files have these one-off categories. A new one starts without them.
const eventCategories = ['Wedding', 'House move'];

/// The categories of a new file.
const startCategories = [
  'Eating out and delivery', 'Shopping', 'Groceries', loose, 'Rent', 'Car loan EMI', 'Insurance', internet, subscriptions, rentals, 'Fuel', 'Car', 'Cabs', 'Public transport', 'Trips', 'Entertainment', 'Health', ...newerCategories, noDetails,
  'One-off purchase', 'One-off money back', 'To confirm', 'Sent to family', 'From family', 'Investment', 'Investment money back', 'Salary', 'Interest', 'Other money in', 'Own transfer', 'Card bill (itemised)',
];

/// What you changed about categories: name, icon, colour, and whether one counts as one-off. The key is the name in the file, which never changes, so that payments, limits and rules keep their category.
Map<String, Json> _own = const {};
Json? ownLook(String c) => _own[c];
String lookId(String c) => 'cat:$c';

/// Takes the changes from the settings kept in the ledger. Call it before anything counts or names categories.
void readLooks(Json? prefs) => _own = {
  for (final MapEntry(:key, :value) in (prefs ?? const {}).entries)
    if (key.startsWith('cat:') && value is Map && value['value'] is Map) key.substring(4): (value['value'] as Map).cast<String, dynamic>(),
};
bool isGone(String c) => yes(_own[c], 'gone');

/// Whether the category [c] of an alert also counts for the statement row that replaces it, which has [row]. [mine] when you chose it.
bool carries(String c, String row, bool mine, bool spending) => c == 'Own transfer' ? mine || row == loose || row == 'Other money in' : mine && spending && c.isNotEmpty;

/// How a category counts, by the group names in finance.json.
String groupOf(String c) => _transfer.contains(c)
    ? 'transfer'
    : _income.contains(c)
    ? 'income'
    : _investing.contains(c)
    ? 'investing'
    : isFamily(c)
    ? 'family'
    : _oneOff.contains(c) || yes(_own[c], 'oneOff')
    ? 'one_off'
    : 'everyday';

/// Whether you took the limit of a budget line away. The line stays in the file, with null as its limit, so that your other devices learn of it.
bool isRemoved(Json line) => line.containsKey('limit') && line['limit'] == null;
