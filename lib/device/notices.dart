import '../core/ahead.dart';
import '../core/bills.dart';
import '../core/categories.dart';
import '../core/home_sums.dart';
import '../core/json.dart';
import '../core/ledger.dart';
import '../core/missing.dart';
import '../core/renewals.dart';
import '../core/rows.dart';
import '../say.dart';
import 'home_notes.dart' show homeDue;

/// What the app tells you in a notification. Nothing here touches the phone, so it can be tested anywhere.
class Notice {
  const Notice({required this.tag, required this.channel, required this.name, required this.title, required this.text, required this.plain, this.page = 'home', this.lines = const [], this.buttons = const [], this.once = false});

  /// A later notice with the same tag replaces this one. The channel is what you can switch off in Android's settings.
  final String tag, channel, name, title, text;

  /// Shown on a locked screen, without amounts.
  final String plain;
  final String page;
  final List<String> lines;
  final List<Json> buttons;
  final bool once;

  /// Several lines under one title.
  Notice.list(this.channel, this.name, this.title, this.lines, this.page, this.plain) : tag = channel, text = '${lines.first}${lines.length > 1 ? ' and more' : ''}', buttons = const [], once = false;

  /// The same without amounts and names, also when the phone is open.
  Notice get quiet => Notice(tag: tag, channel: channel, name: name, title: plain, text: '', plain: plain, page: page, buttons: buttons, once: once);

  Json toMap() => {
    'tag': tag, 'channel': channel, 'name': say(name), 'title': say(title), 'text': say(text), 'plain': say(plain), 'page': page, 'once': once,
    if (lines.isNotEmpty) 'lines': [for (final x in lines) say(x)],
    if (buttons.isNotEmpty) 'buttons': [for (final b in buttons) {...b, 'label': say(str(b, 'label')), if (b['hint'] != null) 'hint': say(str(b, 'hint'))}],
  };
}

/// Whether you want to hear about [k]. What belongs to a part that is switched off stays quiet.
bool wants(Ledger l, String k) => yes(l.box('remind'), k) && !partsOff(l.prefOf('parts')).contains(switch (k) { 'renew' => Part.renewals, 'meter' => Part.vehicle, _ => Part.money });

String askTag(String id) => 'ask:$id';

/// True for a payment that the app cannot tag by itself.
bool isOpen(Ledger l, Json? e) => e != null && e['status'] == 'ok' && yes(e, 'out') && yes(e, 'spending') && (str(e, 'category').isEmpty || l.isLoose(e));

/// Asks for a category right after a payment.
Notice askAbout(Json e, List<Payment> rows, String today) {
  final id = str(e, 'id'), who = str(e, 'payee');
  return Notice(
    tag: askTag(id),
    channel: 'ask',
    name: 'Payments to tag',
    title: '${rupees(whole(e, 'paise'))}${who.isEmpty ? ' paid' : ' to $who'}',
    text: 'What was it for?',
    plain: 'A payment to tag',
    page: 'entry:$id',
    once: true,
    buttons: [for (final c in usual(rows, str(e, 'category'), today)) {'label': _brief(c), 'id': id, 'category': c}],
  );
}

const _fixed = {'Rent', 'Car loan EMI', 'Insurance', ...regular, noDetails, 'Wedding', 'House move', 'One-off purchase', 'One-off money back', 'To confirm'};

/// The three categories used most in the last 60 days, for the buttons.
List<String> usual(List<Payment> rows, String had, String today) {
  final n = {for (final c in ['Eating out and delivery', 'Groceries', 'Shopping']) c: 0}, from = dayOf(dayNumber(today) - 60);
  for (final r in rows) {
    if (r.everyday && r.out && r.category.isNotEmpty && !_fixed.contains(r.category) && r.day.compareTo(from) > 0) n.update(r.category, (x) => x + 1, ifAbsent: () => 1);
  }
  n
    ..remove(had)
    ..remove(loose);
  return [for (final x in sorted(n.entries, (a, b) => b.value - a.value).take(3)) x.key];
}

String _brief(String c) => str(ownLook(c), 'name').isNotEmpty
    ? str(ownLook(c), 'name')
    : c.startsWith('Eating')
    ? 'Eating out'
    : c == 'Public transport'
    ? 'Transport'
    : c;

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// Tells about a card bill as soon as its alert is read.
Notice newBill(Json b) {
  final due = str(b, 'due'), name = str(b, 'name');
  return Notice(tag: 'bill:$name$due', channel: 'newbill', name: 'New card bills', title: '$name: ${rupees(whole(b, 'paise'))}', text: 'Due on ${int.parse(due.substring(8))} ${_months[int.parse(due.substring(5, 7)) - 1]}', plain: 'A new card bill');
}

/// The salary has arrived, so the payday steps are ready.
Notice? salaryIn(Json? e) => e == null || e['category'] != 'Salary' ? null : Notice.list('payday', 'Payday', 'Your salary is in', ['${rupees(whole(e, 'paise'))}. Tap for your payday steps.'], 'payday', 'Payday');

/// Says once when a budget line passes 80%, and once when it is over. Quiet before the month the plan starts. What was told is kept in the ledger.
Notice? budgetNews(Json? hist, Ledger l, List<Payment> rows, String month) {
  final plan = map(hist, 'plan');
  if (plan != null && month.compareTo(str(plan, 'starts')) < 0) return null;
  final news = warnings(budgetOf(hist, l, rows, month), l, month);
  return news.isEmpty ? null : Notice.list('budget', 'Budget warnings', news.length == 1 ? 'Budget' : 'Budget: ${news.length} lines', news, 'plan', 'A budget update');
}

/// The daily reminder: what was spent, and how many payments need a look.
/// With [gaps] it also names what the balances say is missing.
Notice evening(Ledger l, int now, [List<Gap> gaps = const []]) {
  final (spent, look) = l.day(now);
  final late = [for (final g in gaps) if (now - g.to < 36 * 3600000) g];
  final text = '${spent == 0 ? 'Nothing spent today.' : '${rupees(spent)} today.'} ${late.isEmpty ? 'Tap to finish the day.' : late.length > 1 ? '${late.length} payments are not listed.' : '${rupees(late.single.paise)} ${late.single.out ? 'from' : 'into'} ${late.single.account} is not listed.'}';
  return Notice(
    tag: 'daily',
    channel: 'daily',
    name: 'Daily reminder',
    title: look == 0
        ? 'Anything missing from today?'
        : look == 1
        ? '1 payment to sort today'
        : '$look payments to sort today',
    text: text,
    plain: 'Time to check today\'s payments',
    page: look == 0 && late.isNotEmpty ? 'gaps' : 'review',
    buttons: const [{'label': 'Add a payment', 'page': 'add'}],
  );
}

/// One quiet note in the morning for everything there is to say: bills, last week on Mondays, and from the 7th a shared cost that has not come in.
/// The weekly part and the shared cost are told once, which is kept in the ledger.
Notice? morning(Json? hist, Ledger l, List<Payment> rows, String today, {int? now, List<(String, String)> tax = const [], List<(String, String)> car = const [], OurHome? ours}) {
  bool first(String k, String v) {
    if (l.box('nudged')[k] == v) return false;
    l.box('nudged')[k] = v;
    return true;
  }

  final bills = upcomingBills(l, rows, today), atHome = {if (ours != null) for (final b in ours.bills(today.substring(0, 7))) keyOf(b.name)}, news = wants(l, 'bills') ? [...homeDue(ours), ..._due([for (final b in bills) if (!atHome.contains(keyOf(str(b, 'name')))) b])] : <String>[], dayOfMonth = int.parse(today.substring(8));
  var page = 'home', title = news.length == 1 ? 'A payment is coming up' : '${news.length} payments are coming up', kinds = news.isEmpty ? 0 : 1;
  // Day 0, 1 January 1970, was a Thursday.
  if (dayNumber(today) % 7 == 4 && wants(l, 'week') && first('week', today)) {
    final from = dayNumber(today) - 7, spent = weekSpent(rows, dayOf(from));
    var before = 0;
    for (var i = 1; i <= 4; i++) {
      before += weekSpent(rows, dayOf(from - 7 * i));
    }
    before ~/= 4;
    final d = before > 0 ? roundUp((spent - before) * 100 / before) : 0;
    news.add('Last week you spent ${rupees(spent)}${before <= 0 || !weekCovered(hist, l, rows, dayOf(from)) ? '' : d == 0 ? ', about as usual' : ', ${d.abs()}% ${d > 0 ? 'above' : 'below'} usual'}');
    kinds++;
    page = 'week';
    title = 'Your week';
  }
  final late = dayOfMonth >= 7 && dayOfMonth <= 10 && wants(l, 'shared') ? waitingFor(hist, rows, today.substring(0, 7), l.prefOf('shares') is List ? l.prefOf('shares') as List : const [], ours?.theirName ?? '') : null;
  if (late != null && first('shared', today.substring(0, 7))) {
    news.add(late);
    kinds++;
    page = 'shared';
    title = 'Shared money';
  }
  if (wants(l, 'ahead')) {
    final low = _short(aheadOf(hist, l, rows, bills, now ?? startOf(today) + 9 * 3600000), l, today, first);
    if (low.isNotEmpty) {
      news.insertAll(0, low);
      kinds++;
      page = 'ahead';
      title = 'An account runs short';
    }
  }
  final duties = [for (final (k, text) in tax) if (first('tax:$k', today)) text];
  if (duties.isNotEmpty) {
    news.insertAll(0, duties);
    kinds++;
    page = 'tax';
    title = 'Tax';
  }
  final rides = [for (final (k, text) in car) if (first(k, today)) text];
  if (rides.isNotEmpty) {
    news.insertAll(0, rides);
    kinds++;
    page = 'car';
    title = 'Your car or bike';
  }
  if (wants(l, 'renew')) {
    final ends = renewalNews(l, today);
    if (ends.isNotEmpty) {
      // Nothing else is as easy to miss.
      news.insertAll(0, ends);
      kinds++;
      page = 'renewals';
      title = ends.length == 1 ? 'Something ends soon' : '${ends.length} things end soon';
    }
  }
  if (news.isEmpty) return null;
  return kinds > 1 ? Notice.list('morning', 'Morning note', 'Good morning', news, 'today', 'Your morning note') : Notice.list('morning', 'Morning note', title, news, page, 'Your morning note');
}

/// Accounts that run short within two days, each told once, and the reminder to move money that you asked for.
List<String> _short(Ahead a, Ledger l, String today, bool Function(String, String) first) {
  final quiet = l.prefOf(aheadQuiet), move = l.prefOf(aheadMove), out = <String>[];
  for (final x in a.short) {
    final at = a.firstUnderOf(x), fix = a.fix(x)!;
    if (move is Map && move['into'] == x.name && move['by'] == today && fix.from.isNotEmpty) {
      out.add('Move ${rupees(fix.paise)} from ${fix.from} to ${x.name} today');
    } else if (at <= 2 && !(quiet is List && quiet.contains(x.name)) && first('ahead:${x.name}', a.dayOfPoint(at))) {
      out.add('${x.name} may be ${rupees(fix.paise)} short ${at == 0 ? 'today' : at == 1 ? 'tomorrow' : 'in 2 days'}');
    }
  }
  return out;
}

/// Bills due in 3 days, tomorrow and today. Payments the app has only seen repeat are named the day before.
List<String> _due(List<Json> bills) => [
  for (final b in bills)
    if (b['src'] == 'seen' ? b['in'] == 1 : const [0, 1, 3].contains(b['in']))
      '${b['name']}, ${b['src'] == 'seen' ? 'about ' : ''}${rupees(whole(b, 'paise'))}${b['in'] == 0
          ? ' today'
          : b['in'] == 1
          ? ' tomorrow'
          : ' in 3 days'}',
];
