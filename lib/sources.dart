import 'book.dart';
import 'core/banks.dart';
import 'core/json.dart';

// How each of your banks tells this phone about payments, and what would be missed.

/// Apps that show emails.
final mailApps = RegExp(r'^(?:gmail|outlook|email|mail|yahoo mail|samsung email|proton mail)$', caseSensitive: false);
final _mailIds = RegExp(r'android\.gm$|mail|outlook');

/// The name of an app and its id.
typedef AppName = ({String pkg, String label});

class BankSource {
  BankSource(this.bank, this.accounts, {required this.smsOn, required this.sms, required this.app, required this.appOn, required this.appAt, required this.mailOn, required this.mail});
  final Bank bank;
  final List<String> accounts;
  final bool smsOn, appOn, mailOn;

  /// When each last told about a payment, or 0.
  final int sms, appAt, mail;

  /// The bank's own app on this phone, or null.
  final AppName? app;

  /// Banks may leave small payments out of their SMS, but not out of their app and their emails.
  bool get small => appOn || mail > 0;
  bool get any => smsOn || appOn || mailOn;
}

/// Your banks, those that may miss something first. [installed] are the apps on this phone.
List<BankSource> bankSources(Book b, List<AppName> installed) {
  final on = map(b.s, 'sources') ?? const {}, by = <Bank, List<String>>{}, from = b.now - 60 * dayMs;
  for (final a in {for (final p in b.pots(b.thisMonth)) p.name}) {
    if (a == 'Cash') continue;
    if (bankOfAccount(a) case final x?) (by[x] ??= []).add(a);
  }
  final mailOn = on.entries.any((e) => mailApps.hasMatch(str((e.value as Map).cast(), 'label')));
  return sorted([
    for (final MapEntry(key: bank, value: accounts) in by.entries)
      () {
        final app = installed.where((a) => bank.said.hasMatch(a.label)).toList(), mine = app.where((a) => on.containsKey(a.pkg)).firstOrNull ?? app.firstOrNull;
        var sms = 0, appAt = 0, mail = 0;
        for (final e in (list(b.s, 'entries') ?? const []).cast<Json>()) {
          if (whole(e, 'at') < from || !accounts.contains(e['account'])) continue;
          for (final s in (list(e, 'src') ?? const []).whereType<Map>()) {
            final p = '${s['p']}', w = s['w'] is int ? s['w'] as int : 0;
            if (p == 'sms') {
              if (w > sms) sms = w;
            } else if (_mailIds.hasMatch(p)) {
              if (w > mail) mail = w;
            } else if (mine?.pkg == p && w > appAt) {
              appAt = w;
            }
          }
        }
        return BankSource(bank, accounts, smsOn: yes(b.s, 'smsOn'), sms: sms, app: mine, appOn: mine != null && on.containsKey(mine.pkg) && yes(b.s, 'allowed'), appAt: appAt, mailOn: mailOn && yes(b.s, 'allowed'), mail: mail);
      }(),
  ], (a, b) => (a.small ? 1 : 0) - (b.small ? 1 : 0));
}
