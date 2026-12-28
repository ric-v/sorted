import 'json.dart';

const loose = 'Other day-to-day', subscriptions = 'Internet, rentals, subscriptions', noDetails = 'Card bills without details';
const _transfer = {'Own transfer', 'Card bill (itemised)'}, _income = {'Salary', 'Interest', 'Other money in'}, _investing = {'Investment', 'Investment money back'};
const _oneOff = {'Wedding', 'House move', 'One-off purchase', 'One-off money back', 'To confirm'};

/// "Sent to family" can name someone too, such as "Sent to Sam and family".
final _family = RegExp(r'^(Sent to|From) (.+ )?family$');
bool isFamily(String category) => _family.hasMatch(category);

/// Categories that a file made before 0.6 does not have. The app gives them to payments only where the file has them.
const newerCategories = ['Household bills', 'Education', 'Personal care', 'Gifts and donations'];

/// Some files have these one-off categories. A new one starts without them.
const eventCategories = ['Wedding', 'House move'];

/// The categories of a new file.
const startCategories = [
  'Eating out and delivery', 'Shopping', 'Groceries', loose, 'Rent', 'Car loan EMI', 'Insurance', subscriptions, 'Fuel and car', 'Travel and entertainment', 'Health', ...newerCategories, noDetails,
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
