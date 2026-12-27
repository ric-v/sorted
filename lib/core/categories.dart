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

/// How a category counts, by the group names in finance.json.
String groupOf(String c) => _transfer.contains(c)
    ? 'transfer'
    : _income.contains(c)
    ? 'income'
    : _investing.contains(c)
    ? 'investing'
    : isFamily(c)
    ? 'family'
    : _oneOff.contains(c)
    ? 'one_off'
    : 'everyday';
