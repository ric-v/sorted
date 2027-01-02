import '../core/home_sums.dart';
import '../core/json.dart';
import '../core/ledger.dart';
import 'device.dart';
import 'notices.dart';

// The three notifications of a home for two, and what their buttons do. There is none for each payment of the other one.

String _month(String m) => const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][int.parse(m.substring(5, 7)) - 1];
Json _button(String label, String id, String does) => {'label': label, 'id': id, 'does': does};
String homeTag(String id) => 'home:$id';

/// The other one's money for the home has come in.
Notice? shareIn(OurHome? h, String id) {
  final r = h?.moves.where((r) => !r.out && (r.id == id || r.alt == id)).firstOrNull;
  return r == null
      ? null
      : Notice(
          tag: homeTag(id), channel: 'homeShare', name: 'Money for the home', title: '${h!.theirName}’s share is in', text: '${rupees(r.paise)}, for ${_month(r.day.substring(0, 7))} at home.', plain: 'Money for the home is in', page: 'ours', once: true,
          buttons: [{'label': 'Open our home', 'page': 'ours'}, _button('It is something else', id, 'homeno')],
        );
}

/// Bills that nobody has taken: once within five days of the due day, and once more a day before. What was told is kept in the ledger.
List<Notice> openBills(OurHome? h, Ledger l) => [
  if (h != null)
    for (final b in _near(h))
      if (b.who.isEmpty && b.paid == null)
        if (_first(l, 'take:${b.id}', '${b.due}${daysBetween(b.due, h.today) <= 1 ? ' again' : ''}'))
          Notice(
            tag: homeTag(b.id), channel: 'homeBill', name: 'Home bills that nobody took', title: '${b.name} has nobody', text: 'Due on ${int.parse(b.due.substring(8))} ${_month(b.due.substring(0, 7))}. Will you take it?', plain: 'A home bill has nobody', page: 'ours',
            buttons: [_button('I pay it', '${b.id}:${b.due.substring(0, 7)}', 'hometake'), _button('Later', b.id, 'homelater')],
          ),
];

/// How the month before went, on one of the first days of a month, when everything of it is in.
Notice? monthAtHome(OurHome? h, Ledger l) {
  if (h == null || int.parse(h.today.substring(8)) > 5) return null;
  final m = addMonths('${h.thisMonth}-01', -1, 1).substring(0, 7);
  if (m.compareTo(h.since) < 0 || h.inMonth(m).isEmpty || !_first(l, 'homeMonth', m)) return null;
  final all = h.together(m), left = h.limit - all, owed = h.owes(m), t = h.theirName;
  return Notice(
    tag: homeTag('month'), channel: 'homeMonth', name: 'How the month at home ended', title: '${_month(m)} at home: ${rupees(all)}',
    text: '${h.limit <= 0 ? '' : '${rupees(left.abs())} ${left < 0 ? 'over' : 'under'} the limit. '}${owed.abs() < 50 ? 'Nothing is open between you.' : owed > 0 ? '$t owes you ${rupees(owed)}.' : 'You owe $t ${rupees(-owed)}.'}',
    plain: 'How the month at home ended', page: owed.abs() < 50 ? 'ours' : 'settle',
    buttons: [if (owed >= 50) {'label': 'Ask $t', 'page': 'askhome'}, if (owed.abs() >= 50) _button('Carry it over', 'month', 'homecarry')],
  );
}

/// Lines for the morning note: bills you pay, 3 days and a day before and on the day, and one of the other that is still open the day before.
List<String> homeDue(OurHome? h) => [
  if (h != null)
    for (final b in _near(h))
      if (b.paid == null && b.who.isNotEmpty)
        if (daysBetween(b.due, h.today) case final n when b.who == h.me ? const [0, 1, 3].contains(n) : n == 1)
          '${b.name}, ${rupees(b.paise)}${n == 0 ? ' today' : n == 1 ? ' tomorrow' : ' in 3 days'}${b.who == h.me ? '' : ', still open for ${h.theirName}'}',
];

/// Bills due from today to five days on, also when that is next month.
List<HomeBill> _near(OurHome h) => [
  for (final m in {h.thisMonth, dayOf(dayNumber(h.today) + 5).substring(0, 7)})
    for (final b in h.bills(m))
      if (daysBetween(b.due, h.today) case final n when n >= 0 && n <= 5) b,
];

bool _first(Ledger l, String k, String v) {
  if (l.box('nudged')[k] == v) return false;
  l.box('nudged')[k] = v;
  return true;
}

/// Does what was tapped. Gives the notification that goes away then.
Future<String> homeAnswer(Device d, String id, String does) async {
  switch (does) {
    case 'homeno':
      await d.pref('$homePref$id', {'no': true});
    case 'hometake':
      final me = '${(d.state['ours'] as Map?)?['me']}';
      await d.homeSet('took:$id', me);
      return homeTag(id.substring(0, id.lastIndexOf(':')));
    case 'homecarry':
      await d.homeSet('carry', true);
  }
  return homeTag(id);
}
