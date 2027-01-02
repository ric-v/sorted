import 'dart:convert';
import 'dart:math';

import 'bills.dart' show keepBill;
import 'finance_file.dart';
import 'json.dart';
import 'ledger.dart' show Ledger;

// Five months of made-up payments, so that someone can look around before giving the app anything of their own.

/// A finance.json with sample data up to [today]. [format] is docs/format.json.
String sampleFile(String format, String today) {
  final f = jsonDecode(newFile(format)) as Json, rows = <Json>[], dice = Random(11);
  void add(String day, String account, String payee, num amount, String category) {
    if (day.compareTo(today) > 0) return;
    final n = '${rows.length}'.padLeft(5, '0');
    rows.add({'id': 'sample$n', 'date': day, 'account': account, 'payee': payee, 'amount': amount, 'category': category, 'source': 'statement', 'text': 'SAMPLE/${payee.toUpperCase()}'});
  }

  const bank = 'HDFC Bank', card = 'HDFC card', saving = 'SBI', other = 'ICICI card';
  const often = [
    ('Corner Cafe', 'Eating out and delivery', 120, 420, 3), ('Spice Route', 'Eating out and delivery', 350, 1100, 7), ('Swiggy', 'Eating out and delivery', 220, 640, 4),
    ('Fresh Basket', 'Groceries', 380, 1500, 5), ('Daily Mart', 'Groceries', 90, 450, 6), ('Metro Card', 'Public transport', 100, 200, 9),
    ('City Fuels', 'Fuel', 800, 2000, 11), ('Myntra', 'Shopping', 700, 2600, 13), ('Green Cross Pharmacy', 'Health', 150, 700, 17), ('Star Cinemas', 'Entertainment', 400, 900, 19),
  ];
  final first = addMonths('${today.substring(0, 7)}-01', -4, 1);
  for (var m = 0; m < 5; m++) {
    String on(int d) => addMonths(first, m, 1).substring(0, 8) + two(d);
    add(on(1), bank, 'Bright Path Technologies', 78000, 'Salary');
    add(on(2), bank, 'Palm Grove Apartments', -18000, 'Rent');
    add(on(3), bank, 'Mutual fund SIP', -10000, 'Investment');
    add(on(5), bank, 'City Power', -(1100 + dice.nextInt(600)), 'Household bills');
    add(on(6), bank, 'Home Broadband', -799, 'Internet and phone');
    add(on(8), card, 'Netflix', -649, 'Subscriptions');
    add(on(12), card, 'Spotify', -139, 'Subscriptions');
    add(on(4), bank, 'To savings account', -8000, 'Own transfer');
    add(on(4), saving, 'From salary account', 8000, 'Own transfer');
    add(on(18), other, 'Cloud Kitchen', -(380 + dice.nextInt(300)), 'Eating out and delivery');
    add(on(9), other, 'Home Centre', -(900 + dice.nextInt(900)), 'Shopping');
    add(on(15), bank, 'Sent to parents', -5000, 'Sent to family');
  }
  for (var d = 0, day = first; day.compareTo(today) <= 0; d++, day = dayOf(dayNumber(first) + d)) {
    for (final (i, (name, category, low, high, every)) in often.indexed) {
      if ((d + i * 2) % every == 0) add(day, i.isEven ? card : bank, name, -(low + dice.nextInt(high - low)), category);
    }
  }
  // One that nobody has said anything about yet.
  final moved = dayOf(dayNumber(today) - 2);
  add(moved, bank, 'Payment', -12000, 'Other day-to-day');
  add(moved, other, 'Money in', 12000, 'Other money in');
  f['transactions'] = sorted(rows, (a, b) => str(a, 'date').compareTo(str(b, 'date')));
  f['accounts'] = [
    ...(f['accounts'] as List),
    {'name': bank, 'type': 'bank', 'last4': '4321', 'balance': 64250, 'balance_as_of': '${today}T00:00:00+05:30', 'statements_from': first, 'statements_through': today},
    {'name': card, 'type': 'credit_card', 'last4': '7781', 'statements_from': first, 'statements_through': today},
    {'name': saving, 'type': 'bank', 'last4': '2210', 'balance': 118400, 'balance_as_of': '${today}T00:00:00+05:30', 'statements_from': first, 'statements_through': today},
    {'name': other, 'type': 'credit_card', 'last4': '5006', 'statements_from': first, 'statements_through': today},
  ];
  f['last_full_month'] = addMonths('${today.substring(0, 7)}-01', -1, 1).substring(0, 7);
  return jsonEncode(f);
}

/// What the sample person typed in the app.
Map<String, dynamic> samplePrefs(String today) => {
  'inHand': 78000,
  'accounts': ['HDFC Bank', 'HDFC card', 'SBI', 'ICICI card'],
  'loans': [{'id': 'sample', 'name': 'Bike loan', 'original_amount': 90000, 'balance': 52000, 'balance_as_of': today, 'emi': 3400, 'emi_day': 7, 'yearly_rate': .105}],
  'assets': [{'id': 'sample', 'name': 'Scooter', 'value': 55000, 'as_of': today}],
  for (final (id, kind, name, days, cost, paper) in const [
    ('a1', 'puc', 'PUC certificate', 6, 110, true), ('a2', 'car', 'Car insurance', 12, 14200, true), ('a3', 'rent', 'Rent agreement', 34, 0, true), ('a4', 'health', 'Health insurance', 52, 21500, true),
    ('a5', 'plan', 'Streaming, yearly plan', 84, 1499, false), ('a6', 'warranty', 'Washing machine warranty', 137, 0, true), ('a7', 'licence', 'Driving licence', 1688, 0, true),
  ])
    'renew:$id': {'kind': kind, 'name': name, 'due': dayOf(dayNumber(today) + days), if (cost > 0) 'cost': cost, if (paper) 'paper': id},
  'owe:sample': {'name': 'Meera', 'amount': 320, 'note': 'Movie night', 'upi': 'meera@bank', 'day': dayOf(dayNumber(today) - 2)},
};
/// The sample car: what the meter said after each payment for fuel, and its last service.
Map<String, dynamic> sampleCar(Json? history, String today) {
  // Each row is a list: its id, day, account, payee, paise and category.
  final fuel = sorted([for (final r in (list(history, 'rows') ?? const []).cast<List>()) if (r[5] == 'Fuel') r], (a, b) => '${a[1]}'.compareTo('${b[1]}')), out = <String, dynamic>{};
  var km = 21400.0;
  for (final (i, r) in fuel.indexed) {
    if (i > 0) km += ((r[4] as int).abs() / 10500 * const [16.2, 15.1, 15.8, 16.6, 15.4][i % 5]).roundToDouble();
    // The last one waits for its number.
    if (i < fuel.length - 1) out['km:h:${r[0]}'] = {'car': 'sample', 'km': km.round(), 'price': 105, 'full': true};
  }
  return {
    ...out,
    'car:sample': {'type': 'Car', 'fuel': 'Petrol', 'name': 'Blue hatchback', 'since': addMonths(today, -33, 14), 'at': 1},
    'served:sample': {'car': 'sample', 'day': addMonths(today, -9, 12), 'km': 15200, 'cost': 8600, 'what': 'Oil, oil filter, air filter'},
  };
}

/// Documents of the sample person. They have no pictures, so the app draws a page.
Json samplePapers(String today, int now) => {
  for (final (i, (id, kind, name, days, number)) in const [
    ('a6', 'warranty', 'Washing machine', 137, ''), ('a1', 'puc', 'PUC certificate', 6, ''), ('a2', 'car', 'Car insurance', 12, '2311/2004471'), ('a4', 'health', 'Health insurance', 52, 'HI-88217'), ('a3', 'rent', 'Rent agreement', 34, ''), ('a7', 'licence', 'Driving licence', 1688, 'MH12 20110000382'), ('a8', 'pan', 'PAN card', 0, 'ABCDE1234F'),
  ].indexed)
    id: <String, dynamic>{'kind': kind, 'name': name, if (days > 0) 'due': dayOf(dayNumber(today) + days), if (number.isNotEmpty) 'number': number, 'at': now - i * 86400000, 'renewal': id},
};
const sampleLimits = {'Eating out and delivery': 9000, 'Groceries': 8000, 'Shopping': 5000, 'Fuel': 5000, 'Entertainment': 2000, 'Public transport': 2000};

/// The bills and card limits that alerts would have told.
void sampleCards(Ledger l, String today, int now) {
  for (final (card, paise, days, left) in [('HDFC card', 1184000, 6, 13816000), ('ICICI card', 206500, 14, 9793500)]) {
    keepBill(l, {'name': '$card bill', 'account': card, 'paise': paise, 'due': dayOf(dayNumber(today) + days), 'at': today, 'src': 'card'});
    l.box('balances')[card] = <String, dynamic>{'paise': left, 'at': now - 3 * 3600000};
  }
}
