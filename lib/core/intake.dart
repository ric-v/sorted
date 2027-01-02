import 'banks.dart' show senderName;
import 'categories.dart' show loose;
import 'bills.dart';
import 'json.dart';
import 'ledger.dart';
import 'missing.dart';
import 'own_things.dart';
import 'parser.dart';
import 'transfers.dart';

enum Took { nothing, payment, other }

/// What one alert or bank SMS changes in the ledger: a payment, a bill that is due, a balance.
///
/// [through] is the last statement day of each account, to leave out older messages when past SMS are read. It is null for a new message.
Took takeIn(Ledger l, String pkg, bool bank, String label, String title, String body, int when, [Json? through]) {
  if (!bank && pfSender(title)) return _provident(l, body, when);
  final r = parse(bank, label, title, body, l.accounts, l.senders);
  // Only counts are kept for what is dropped, never the text.
  void count(String k) => l.box('stats')[k] = whole(l.box('stats'), k) + 1;
  // Nothing of a login code or of a message that is not from a bank is looked at any further.
  if (r.why == 'code' || r.why == 'not a bank message') {
    if (through == null) count(r.why == 'code' ? 'codes' : 'skipped');
    return Took.nothing;
  }
  final t = clean(title), named = r.kind == Kind.drop ? account(t.isEmpty ? clean(body) : '$t\n${clean(body)}', bank ? label : '', l.accounts, t, l.senders) : r.account, no = r.kind == Kind.drop ? numberIn('$t\n${clean(body)}') : r.number;
  // Which of your accounts at that bank it is. It is remembered once the message turns out to say something.
  final acct = l.numbered(named, no, keep: r.kind != Kind.drop);
  r.account = acct;
  var got = Took.nothing;
  if (r.kind == Kind.drop) {
    final b = readBill(title, body, acct, when);
    if (b != null && keepBill(l, b)) {
      got = Took.other;
      if (b['src'] == 'card' && (DateTime.now().millisecondsSinceEpoch - when).abs() < dayMs) l.fresh.add(b);
    }
  } else if (through == null || r.account.isEmpty || dayAt(when).compareTo(str(through, r.account)) > 0) {
    // Money to or from yourself is neither spending nor income, and never the salary.
    if (r.kind == Kind.payment && r.account.isNotEmpty && !r.account.contains('card') && (r.spending || r.category == 'Money in') && isOwnName(r.payee, ownNames(l))) {
      r
        ..category = ownTransfer
        ..spending = false;
    }
    // The salary is money into the usual account that is at least 70% of the last one.
    final pay = l.box('salary');
    if (r.kind == Kind.payment && !r.out && r.category == 'Money in' && pay.containsKey('paise') && r.account == pay['account'] && r.paise * 10 >= whole(pay, 'paise') * 7) r.category = 'Salary';
    final first = r.kind == Kind.payment && l.likeSalary(r.out, r.category, r.account, r.paise);
    if (first) r.category = 'Salary';
    if (l.add(pkg, r, when)) got = Took.payment;
    if (got == Took.payment) l.entry(l.touched)?.putIfAbsent('by', () => pkg == 'sms' ? senderName(title) : label);
    if (first && got == Took.payment) l.d['salary'] = <String, dynamic>{'account': r.account, 'paise': r.paise};
  }
  final left = acct.isEmpty ? -1 : balance(body, acct.contains('card')), have = map(l.box('balances'), acct);
  if (left >= 0 && (have == null || whole(have, 'at') < when)) {
    l.box('balances')[acct] = <String, dynamic>{'paise': left, 'at': when};
    if (got == Took.nothing) got = Took.other;
  }
  // Every balance of a bank account is kept for a while, to find payments that no alert told about. What is left on a card says less, because cards can share a limit.
  if (left >= 0 && !acct.contains('card')) {
    final e = got == Took.payment ? l.entry(l.touched) : null;
    markBalance(l.box('marks'), acct, left, e == null ? balanceAt(body, when) : whole(e, 'at'), str(e, 'id'));
  }
  if (got != Took.nothing && r.kind == Kind.drop) l.numbered(named, no);
  if (got == Took.nothing && r.kind == Kind.drop && through == null) count('skipped');
  return got;
}

/// Reads what was saved by older versions once more where they missed the name, or whether it was a payment. What you changed stays.
///
/// To do it again after a change to the reading, raise [readings].
const readings = 2;
void readAgain(Ledger l, int now) {
  if (whole(l.d, 'readings') >= readings) return;
  l.d['readings'] = readings;
  for (final e in l.entries) {
    final text = str(e, 'text'), unsure = e['status'] == 'unsure';
    if (text.isEmpty || yes(e, 'edited') || yes(e, 'manual') || e['status'] == 'ignored' || !unsure && isPayee(str(e, 'payee'))) continue;
    final at = text.indexOf('\n'), r = parse(true, str(e, 'by'), at < 0 ? '' : text.substring(0, at), text.substring(at + 1), l.accounts, l.senders);
    if (r.kind != Kind.payment || r.paise != e['paise'] || r.out != e['out'] || !unsure && r.payee.isEmpty && str(e, 'payee').isEmpty) continue;
    e['payee'] = r.payee;
    if (unsure || r.out && (str(e, 'category').isEmpty || e['category'] == loose) && r.spending) {
      e['category'] = r.spending ? l.guess(r.payee, r.category) : r.category;
      e['spending'] = r.spending;
    }
    e['status'] = 'ok';
    Ledger.touch(e, now);
  }
}

/// The balance that EPFO tells each month, and when you ask it by a missed call. Nothing else of its messages is kept.
Took _provident(Ledger l, String body, int when) {
  final b = isLoginCode(body) ? null : pfBalance(body);
  if (b == null) return Took.nothing;
  final id = 'epf:${b.id}', had = map(map(l.box('prefs'), id), 'value');
  if (had != null && whole(had, 'at') >= when) return Took.nothing;
  l.pref(id, {'paise': b.paise, 'at': when}, when);
  return Took.other;
}
