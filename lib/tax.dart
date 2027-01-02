import 'dart:math';

import 'book.dart';
import 'core/ais.dart';
import 'core/categories.dart' show taxes;
import 'core/json.dart';
import 'core/tax_rules.dart';
import 'words.dart';

/// An income tax estimate. Rates come from the file, so a new year needs no new app. Rupees. The surcharge above ₹50 lakh is left out.
class Tax {
  Tax(this.rules, this.year, this.salary, this.deductions, [this.instead = const {}]);
  final Json rules, year;
  final double salary, deductions;

  /// Amounts that count instead of those in the reports, by kind.
  final Map<String, double> instead;

  /// The latest year in the file, with the salary and deductions you entered. Without rules in the file it uses the ones in the app.
  static Tax of(Book b) {
    final r = sorted(b.section('tax_rules'), (a, b) => str(b, 'year').compareTo(str(a, 'year'))).firstOrNull, y = b.section('tax_years').where((y) => y['year'] == (r ?? taxRules)['year']).firstOrNull;
    if (r == null || y == null) return Tax(taxRules, y ?? const {}, b.prefOr('taxSalary:${taxRules['year']}', 0), b.prefOr('taxDeductions:${taxRules['year']}', 0));
    final own = _items(y).where((i) => i['kind'] == 'deduction').fold(0.0, (t, i) => t + real(i, 'amount'));
    return Tax(r, y, b.prefOr('taxSalary:${r['year']}', real(y, 'salary')), b.prefOr('taxDeductions:${r['year']}', own));
  }

  Tax change({double? salary, double? deductions, Map<String, double> instead = const {}}) => Tax(rules, year, salary ?? this.salary, deductions ?? this.deductions, {...this.instead, ...instead});

  /// On salary alone, in the regime named.
  double onSalary(bool isNew) => _income(isNew ? 'new_regime' : 'old_regime', 0, isNew ? 0 : deductions);

  /// What is taxed by the slabs, and the tax on it before the cess.
  ({double income, double tax}) bySlabs(bool isNew) {
    final r = isNew ? 'new_regime' : 'old_regime', x = max(0.0, salary - real(map(rules, r), 'standard_deduction') - (isNew ? 0 : deductions) + _extra);
    return (income: x, tax: _slabs(r, x));
  }

  double standard(bool isNew) => real(map(rules, isNew ? 'new_regime' : 'old_regime'), 'standard_deduction');
  double get onGains => _onGains / cess;
  double get onCrypto => _onCrypto / cess;
  double get others => _extra;

  static Iterable<Json> _items(Json y) => (list(y, 'items') ?? const []).cast<Json>();
  double sumOf(String kind) => instead[kind] ?? _items(year).where((i) => i['kind'] == kind).fold(0.0, (t, i) => t + real(i, 'amount'));

  double _slabs(String regime, double income) {
    final r = map(rules, regime)!, zero = real(r, 'zero_tax_up_to');
    var t = 0.0, p = 0.0;
    for (final s in list(r, 'slabs')!) {
      final u = s[0] == null ? double.infinity : (s[0] as num).toDouble();
      if (income > p) t += (min(income, u) - p) * (s[1] as num);
      p = u;
    }
    if (income <= zero) return 0;
    return regime == 'new_regime' ? min(t, income - zero) : t;
  }

  late final double cess = 1 + real(rules, 'cess');
  double _income(String regime, double more, double less) => _slabs(regime, max(0, salary - real(map(rules, regime), 'standard_deduction') - less + more)) * cess;

  /// Gains left after losses. Short-term losses reduce any gain, long-term losses only long-term gains.
  late final ({double equityLong, double equityShort, double otherLong, double otherShort}) gains = () {
    var el = sumOf('equity_long_term'), es = sumOf('equity_short_term'), ol = sumOf('other_long_term'), os = sumOf('other_short_term');
    var short = max(0.0, -es) + max(0.0, -os), long = max(0.0, -el) + max(0.0, -ol);
    double cutLong(double v) {
      final c = min(max(0.0, v), long);
      long -= c;
      return max(0.0, v) - c;
    }

    double cutShort(double v) {
      final c = min(max(0.0, v), short);
      short -= c;
      return max(0.0, v) - c;
    }

    ol = cutLong(ol);
    el = cutLong(el);
    os = cutShort(os);
    es = cutShort(es);
    ol = cutShort(ol);
    el = cutShort(el);
    return (equityLong: el, equityShort: es, otherLong: ol, otherShort: os);
  }();

  late final double _extra = gains.otherShort + max(0.0, sumOf('fno')) + max(0.0, sumOf('intraday')) + sumOf('dividends') + sumOf('interest');
  /// A flat 30%. Losses on crypto reduce nothing, not even other gains on crypto.
  late final double _onCrypto = max(0.0, sumOf('crypto')) * .3 * cess;

  late final double _onGains = () {
    final l = map(rules, 'equity_long_term')!, short = real(map(rules, 'equity_short_term'), 'rate'), rate = real(l, 'rate');
    return (max(0.0, gains.equityLong - real(l, 'tax_free')) * rate + gains.equityShort * short + gains.otherLong * rate) * cess;
  }();

  late final double newRegime = _income('new_regime', _extra, 0) + _onGains + _onCrypto, onInvestments = newRegime - _income('new_regime', 0, 0);
  double oldRegimeWith(double less) => _income('old_regime', _extra, less) + _onGains + _onCrypto;
  late final double oldRegime = oldRegimeWith(deductions);
  bool get newIsBetter => newRegime <= oldRegime;

  /// The deductions from which the old regime costs less.
  double get deductionsToSwitch {
    var need = 0.0;
    while (newIsBetter && need < salary && oldRegimeWith(need) > newRegime) {
      need += 5000;
    }
    return need;
  }

  /// Gains on shares and equity funds held over a year that can still be booked without tax.
  double get freeGains => max(0, real(map(rules, 'equity_long_term'), 'tax_free') - gains.equityLong);
}

/// Something that lowers the tax in the old regime, in rupees a year.
typedef Lowers = ({String id, String name, String detail, double amount});

/// A payment to the tax department. One made between April and May, or in the months of the return, is most often for the year before.
typedef TaxPaid = ({String id, String day, double amount, bool counts, bool typed});

enum Due { enough, little, next, later }

/// One date of the advance tax. [need] is due by then in all, [paid] is what you had paid by then, and [now] what was paid since the date before.
typedef DueDay = ({String day, double share, double need, double paid, double now, Due state});

/// The tax department's figure next to the one in Sorted.
class Differs {
  Differs(this.id, this.name, this.there, this.here, this.say, {this.near = 10});
  final String id, name;
  final double there, here, near;

  /// "ais", "mine" or "open", or empty when you have not said anything.
  final String say;
  double get more => there - here;
  bool get same => more.abs() <= near;
  bool get settled => !same && (say == 'ais' || say == 'mine');
  bool get open => !same && !settled;
}

/// The tax of one year: what comes off the salary, what is left to pay yourself and when, and what the return needs.
class TaxYear {
  TaxYear(this.b) : base = Tax.of(b);
  final Book b;
  final Tax base;
  static TaxYear of(Book b) => _last?.b == b ? _last! : _last = TaxYear(b);
  static TaxYear? _last;

  late final String name = str(base.rules, 'year');
  late final int start = int.parse(name.substring(0, 4));
  late final String from = '$start-04-01', end = '${start + 1}-03-31';
  bool get isOver => b.today.compareTo(end) > 0;
  dynamic pref(String k) => b.pref('$k:$name');
  Json box(String k) => pref(k) is Map ? (pref(k) as Map).cast<String, dynamic>() : const {};
  late final Json parts = box('taxParts'), says = box('aisSay');
  late final List<Entry> _year = [for (final e in b.all) if (e.isOk && e.day.compareTo(from) >= 0 && e.day.compareTo(end) <= 0) e];

  /// Trading in F&O or within a day is a business, which has another form and another last day.
  late final bool trades = base.sumOf('fno') != 0 || base.sumOf('intraday') != 0 || b.foYears.contains(name);
  String get returnDay => '${start + 1}-${trades ? '08' : '07'}-31';

  // ---- What the tax department says ----
  late final AisList? ais = AisList.from(pref('ais'));
  bool _theirs(String k) => ais != null && says[k] == 'ais';

  /// The salary certificate of the year.
  late final Json paper = box('taxPaper');

  // ---- Income ----
  double get _ownSalary => real(paper, 'gross') > 0 ? real(paper, 'gross') : base.salary;
  late final double salary = _theirs('salary') ? ais!.salary : _ownSalary;

  /// Interest that came in, by account.
  late final Map<String, double> interestHere = () {
    final o = <String, double>{};
    for (final e in _year) {
      if (!e.out && e.category == 'Interest') o[e.account] = (o[e.account] ?? 0) + e.paise / 100;
    }
    return o;
  }();
  Iterable<Json> _reports(String kind) => Tax._items(base.year).where((i) => i['kind'] == kind);
  double _mine(String kind) => _reports(kind).where((i) => i['source'] != 'AIS').fold(0.0, (t, i) => t + real(i, 'amount'));
  late final double interestMine = max(_mine('interest'), interestHere.values.fold(0.0, (a, x) => a + x));
  late final double dividendsMine = () {
    final told = _mine('dividends');
    if (told > 0) return told;
    final word = RegExp(r'\bdiv(idend)?s?\b', caseSensitive: false);
    return _year.where((e) => !e.out && word.hasMatch('${e.was} ${e.text}')).fold(0.0, (t, e) => t + e.paise / 100);
  }();
  double _counted(String kind, double mine, Map<String, double>? there) => _theirs(kind) ? there!.values.fold(0.0, (a, x) => a + x) : says[kind] == 'mine' ? mine : max(mine, base.sumOf(kind));
  late final Tax tax = base.change(salary: salary, deductions: deductions, instead: {'interest': _counted('interest', interestMine, ais?.interest), 'dividends': _counted('dividends', dividendsMine, ais?.dividends)});

  // ---- What lowers it in the old regime ----
  bool _says(Entry e, RegExp r) => r.hasMatch('${e.was} ${e.payee} ${e.text}');
  static final _fund = RegExp(r'\belss\b|tax ?sav(er|ing)', caseSensitive: false), _life = RegExp(r'life ins|\blic\b|hdfc life|sbi life|icici pru(dential)? life|max life|axis max|term (plan|insurance)', caseSensitive: false);
  static final _health = RegExp(r'health ins|mediclaim|star health|niva bupa|care health|aditya birla health|manipal ?cigna|health (policy|plan)', caseSensitive: false);

  /// Payments of this year that count in the old regime, by what they are.
  late final Map<String, List<Entry>> found = () {
    final o = <String, List<Entry>>{}, seen = <String>{};
    void add(String k, Iterable<Entry> l) {
      for (final e in l) {
        if (e.day.compareTo(from) >= 0 && e.day.compareTo(end) <= 0 && seen.add(e.id)) (o[k] ??= []).add(e);
      }
    }

    add('c80', [...?b.intoThings['ppf'], ...?b.intoThings['ssy']].where((e) => e.out));
    add('nps', [...?b.intoThings['nps']].where((e) => e.out));
    add('health', _year.where((e) => e.out && _says(e, _health)));
    add('c80', _year.where((e) => e.out && (_says(e, _fund) || _says(e, _life))));
    add('rent', _year.where((e) => e.out && e.category == 'Rent'));
    return o;
  }();
  double _sum(String k) => (found[k] ?? const <Entry>[]).fold(0.0, (t, e) => t + e.paise / 100);

  /// Rent paid by month.
  late final Map<String, int> rentMonths = () {
    final o = <String, int>{};
    for (final e in found['rent'] ?? const <Entry>[]) {
      o[e.day.substring(0, 7)] = (o[e.day.substring(0, 7)] ?? 0) + e.paise;
    }
    return o;
  }();
  List<String> get months => [for (var i = 0; i < 12; i++) addMonth(from.substring(0, 7), i)];

  /// The rent of the whole year: what was paid, and the last rent for each month to come.
  late final double rent = () {
    if (rentMonths.isEmpty) return 0.0;
    final last = (rentMonths.keys.toList()..sort()).last, ahead = months.where((m) => m.compareTo(b.thisMonth) > 0 || m == b.thisMonth && !rentMonths.containsKey(m)).length;
    return (rentMonths.values.fold(0, (a, x) => a + x) + rentMonths[last]! * ahead) / 100;
  }();

  /// The part of the rent that is not taxed: the lowest of the allowance, a share of basic pay, and the rent above a tenth of basic pay.
  late final double rentFree = () {
    final basic = real(parts, 'basic') * 12, hra = real(parts, 'hra') * 12;
    return basic <= 0 || hra <= 0 ? 0.0 : max(0.0, [hra, basic * (yes(parts, 'city') ? .5 : .4), rent - basic / 10].reduce(min));
  }();
  bool get rentAsks => rent > 0 && (real(parts, 'basic') <= 0 || real(parts, 'hra') <= 0);

  /// One sum that an older version asked for, or that the file has. It counts until you enter the parts.
  late final double? _typed = parts.isNotEmpty ? null : (b.pref('taxDeductions:$name') as num?)?.toDouble() ?? (base.deductions > 0 ? base.deductions : null);
  late final List<Lowers> lowers = () {
    if (_typed != null) return [(id: 'typed', name: 'What you entered', detail: 'As one sum', amount: _typed)];
    final pf = real(parts, 'pf') * 12, other80 = real(parts, 'c80'), had = found['c80'] ?? const <Entry>[], all = pf + other80 + _sum('c80');
    final renewal = b.renewals.where((r) => r.kind.id == 'health' && r.cost > 0), insured = found['health'] ?? const <Entry>[];
    final health = parts.containsKey('health') ? real(parts, 'health') : insured.isNotEmpty ? _sum('health') : renewal.fold(0.0, (t, r) => t + r.cost / 100), parents = real(parts, 'parents'), nps = parts.containsKey('nps') ? real(parts, 'nps') : _sum('nps');
    return [
      if (all > 0) (id: 'c80', name: 'PF, PPF and tax-saving funds', detail: all > mostSavings ? '${r0(all * 100)}, of which ${r0(mostSavings * 100)} counts' : had.isEmpty ? 'What you entered' : pf > 0 ? 'From your payments and payslip' : other80 > 0 ? 'From your payments and what you entered' : 'From your payments', amount: min(all, mostSavings.toDouble())),
      if (rent > 0) (id: 'rent', name: 'Rent', detail: rentAsks ? 'Needs your basic pay and HRA' : 'Worked out from rent, basic pay and HRA', amount: rentFree),
      if (health + parents > 0)
        (id: 'health', name: 'Health insurance', detail: parts.containsKey('health') || insured.isEmpty && parents > 0 ? 'What you entered' : insured.isEmpty ? 'From your renewals' : insured.length == 1 ? 'Paid on ${dayMonth(insured.single.day)}' : 'From ${insured.length} payments', amount: min(health, mostHealth.toDouble()) + min(parents, mostParents.toDouble())),
      if (nps > 0) (id: 'nps', name: 'Your own NPS', detail: parts.containsKey('nps') ? 'What you entered' : 'From your payments', amount: min(nps, mostNps.toDouble())),
      if (real(parts, 'other') > 0) (id: 'other', name: 'Other', detail: 'What you entered', amount: real(parts, 'other')),
    ];
  }();
  late final double deductions = lowers.fold(0.0, (t, x) => t + x.amount);

  // ---- What is paid and what is left ----
  bool get isNew => tax.newIsBetter;
  double get total => min(tax.newRegime, tax.oldRegime);
  double get saves => (tax.newRegime - tax.oldRegime).abs();

  /// The tax that an employer takes over a whole year, going by the salary.
  late final double onSalary = tax.onSalary(isNew);

  /// Months of the year whose salary has come.
  late final int paidMonths = isOver ? 12 : months.where((m) => m.compareTo(b.thisMonth) < 0 || m == b.thisMonth && _year.any((e) => !e.out && e.category == 'Salary' && e.day.startsWith(m))).length;
  late final Json _told = box('taxTaken');

  /// Taken from the salary so far, and whether that is a guess.
  late final ({double amount, bool guess}) taken = () {
    if (_theirs('tds')) return (amount: ais!.tds, guess: false);
    if (real(paper, 'tds') > 0) return (amount: real(paper, 'tds'), guess: false);
    if (_told.isNotEmpty) return (amount: real(_told, 'amount') + max(0, paidMonths - whole(_told, 'months')) * onSalary / 12, guess: false);
    return (amount: onSalary * paidMonths / 12, guess: true);
  }();

  /// What still comes off the salary by March.
  late final double comes = isOver || real(paper, 'tds') > 0 ? 0 : _theirs('tds') || _told.isNotEmpty ? onSalary * (12 - paidMonths) / 12 : max(0, onSalary - taken.amount);

  static final _office = RegExp(r'income ?tax|advance tax|direct tax|\bcbdt\b|\bitd\b|tin ?nsdl|nsdl ?tin|e-?pay ?tax', caseSensitive: false);

  /// What you paid to the tax department yourself, oldest first.
  late final List<TaxPaid> payments = () {
    final not = box('taxOther'), typed = pref('taxPaid') is List ? [for (final x in pref('taxPaid') as List) if (x is Map) x.cast<String, dynamic>()] : const <Json>[];
    bool usual(String day) => day.substring(5).compareTo('06-01') >= 0 && day.substring(5).compareTo('06-15') <= 0 || day.substring(5).compareTo('09-01') >= 0 || day.substring(5).compareTo('04-01') < 0;
    final seen = <TaxPaid>[
      for (final e in _year)
        if (e.out && (e.category == taxes || !e.counts) && _says(e, _office)) (id: e.id, day: e.day, amount: e.paise / 100, counts: not[e.id] is bool ? not[e.id] as bool : usual(e.day), typed: false),
    ];
    // One that you entered gives way to the bank's alert for the same payment.
    bool told(Json x) => seen.any((p) => p.counts && (p.amount - real(x, 'amount')).abs() < 1 && daysBetween(p.day, str(x, 'day')).abs() <= 4);
    return sorted([
      ...seen,
      for (final x in typed) if (!told(x)) (id: str(x, 'id'), day: str(x, 'day'), amount: real(x, 'amount'), counts: true, typed: true),
    ], (a, b) => a.day.compareTo(b.day));
  }();
  double _paidBy(String day) => payments.where((x) => x.counts && x.day.compareTo(day) <= 0).fold(0.0, (t, x) => t + x.amount);
  late final double paidMine = _paidBy('9999');
  late final double paid = _theirs('advance') ? ais!.advance : paidMine;

  /// The tax that your salary does not cover.
  late final double extra = max(0, total - taken.amount - comes);
  late final double left = max(0, extra - paid);

  /// Money that comes back with the return.
  late final double back = max(0, taken.amount + comes + paid - total);

  /// Advance tax is due only when your salary leaves enough open.
  bool get needsAdvance => extra >= advanceFrom;
  late final List<DueDay> dues = () {
    final out = <DueDay>[];
    var before = 0.0, next = false;
    for (final (d, share, safe, second) in advanceDays) {
      final day = '${start + (second ? 1 : 0)}-$d', need = extra * share, by = _paidBy(day);
      final past = day.compareTo(b.today) < 0, state = past ? (by + 1 >= extra * safe ? Due.enough : Due.little) : next ? Due.later : Due.next;
      if (!past) next = true;
      out.add((day: day, share: share, need: need, paid: by, now: by - before, state: state));
      before = by;
    }
    return out;
  }();

  /// The next date and what to pay by then. Null when nothing is due, or the year is over.
  late final ({String day, double amount})? due = () {
    if (!needsAdvance || isOver) return null;
    final x = dues.where((x) => x.state == Due.next).firstOrNull;
    // What was missed by 15 March still counts as advance tax until the end of the month.
    return x == null ? (left < 1 ? null : (day: end, amount: left)) : x.need - paid < 1 ? null : (day: x.day, amount: x.need - paid);
  }();

  // ---- The tax department's list next to yours ----
  late final List<Differs> compared = ais == null
      ? const []
      : () {
          final a = ais!;
          double all(Map<String, double> m) => m.values.fold(0.0, (t, x) => t + x);
          String say(String k) => str(says, k);
          return [
            Differs('interest', 'Interest', all(a.interest), interestMine, say('interest')),
            Differs('dividends', 'Dividends', all(a.dividends), dividendsMine, say('dividends')),
            if (a.salary > 0) Differs('salary', 'Salary', a.salary, _ownSalary, say('salary')),
            if (a.tds > 0)
              () {
                final p = real(paper, 'tds') > 0, here = p ? real(paper, 'tds') : _told.isNotEmpty ? real(_told, 'amount') : base.change(salary: _ownSalary, deductions: deductions).onSalary(isNew) * paidMonths / 12;
                // Without a certificate it is only a guess, so a small distance says nothing.
                return Differs('tds', 'Tax from your salary', a.tds, here, say('tds'), near: p ? 10 : max(10, here * .05));
              }(),
            if (a.advance > 0 || paidMine > 0) Differs('advance', 'Advance tax', a.advance, paidMine, say('advance')),
          ].where((x) => x.there > 0 || x.here > 0).toList();
        }();
  List<Differs> get open => [for (final x in compared) if (x.open) x];

  /// Interest by bank: the list, and what came into the accounts. Null where one side has none.
  late final List<({String name, double? there, double? here})> banksSide = () {
    final out = <({String name, double? there, double? here})>[], mine = {...interestHere}, theirs = <String, Map<String, double>>{};
    for (final e in (ais?.interest ?? const <String, double>{}).entries) {
      final deposit = e.key.endsWith(' deposit'), bank = e.key.replaceFirst(RegExp(r' (savings|deposit)$'), '');
      (theirs[bank] ??= {})[deposit ? 'deposit' : 'savings'] = e.value;
    }
    for (final MapEntry(key: bank, value: x) in theirs.entries) {
      final own = mine.keys.where((k) => sameBank(k, bank)).firstOrNull, s = own == null ? null : mine.remove(own), savings = x['savings'], deposit = x['deposit'];
      if (savings == null || deposit == null || s != null && (s - savings - deposit).abs() <= 10) {
        out.add((name: own ?? (deposit != null && savings == null ? '$bank deposit' : bank), there: (savings ?? 0) + (deposit ?? 0), here: s));
      } else {
        out.add((name: '${own ?? bank} savings', there: savings, here: s));
        out.add((name: '${own ?? bank} deposit', there: deposit, here: null));
      }
    }
    return [...out, for (final e in mine.entries) (name: e.key, there: null, here: e.value)];
  }();

  // ---- The return ----
  /// The brokers and other reports behind the figures of the year.
  late final List<String> sources = {for (final i in Tax._items(base.year)) if (!const ['interest', 'deduction'].contains(i['kind']) && i['source'] != 'AIS') str(i, 'source')}.toList()..sort();
  String get through => str(base.year, 'through');

  /// Brokers whose shares or funds you hold, and that sent no results for the year.
  late final List<String> silent = {
    for (final h in b.section('holdings'))
      if (const {'indian_equity', 'us_equity', 'mutual_fund'}.contains(h['asset']))
        if (str(h, 'source').isNotEmpty && !_lists.hasMatch(str(h, 'source')) && box('taxNothing')[str(h, 'source')] != true && !sources.any((s) => s.split(' ').first == str(h, 'source').split(' ').first)) str(h, 'source'),
  }.toList()..sort();

  static final _lists = RegExp(r'cdsl|nsdl|cams|kfin|\bcas\b|mf ?central|sample', caseSensitive: false);

  /// Accounts that paid interest and whose statements stop before the year does.
  late final List<String> shortBanks = [for (final a in interestHere.keys) if (str(b.through, a).compareTo(end) < 0 && str(b.through, a).isNotEmpty) a];

  /// What the return needs. [done] is null while it cannot be there yet.
  late final List<Need> needs = [
    (id: 'paper', name: 'Salary certificate', detail: paper.isNotEmpty ? 'Form 130, which was Form 16' : 'Your employer gives it by 15 June', done: paper.isNotEmpty),
    for (final s in sources) (id: 'gains', name: sources.length == 1 ? 'Shares, funds and F&O' : s, detail: through.compareTo(end) >= 0 ? 'Up to 31 March' : through.isEmpty ? 'No day in the report' : 'Report goes up to ${dayMonth(through)}', done: through.compareTo(end) >= 0),
    for (final s in silent) (id: 'gains', name: s, detail: 'No results for this year', done: false),
    (id: 'interest', name: 'Interest', detail: says['interest'] == 'ais' ? 'From the tax department’s list' : interestHere.isEmpty ? 'None seen in your accounts' : shortBanks.isEmpty || !isOver ? '${interestHere.length == 1 ? interestHere.keys.single : '${interestHere.length} accounts'}, as it came in' : '${shortBanks.first} has no statement up to 31 March', done: isOver && (says['interest'] == 'ais' || shortBanks.isEmpty)),
    (id: 'ais', name: 'The tax department’s list', detail: ais == null ? 'AIS, to compare before you file' : open.isEmpty ? 'AIS, all settled' : 'AIS, ${many(open.length, 'difference')} open', done: ais != null),
  ];
  int get ready => needs.where((n) => n.done).length;

  /// What the file says is missing, without what was found since.
  late final List<String> missing = [for (final m in list(base.year, 'missing') ?? const []) if (!(RegExp('interest', caseSensitive: false).hasMatch('$m') && tax.sumOf('interest') > 0) && !(paper.isNotEmpty && RegExp('form 16|payslip', caseSensitive: false).hasMatch('$m'))) '$m'];

  /// The day on which the employer wants the proofs, and the day to remind you.
  String get proofsBy => '${pref('taxProofs') ?? ''}';
}

typedef Need = ({String id, String name, String detail, bool done});

/// Whether an account of yours is with a bank that the tax department names in full.
bool sameBank(String account, String bank) {
  List<String> words(String s) => [for (final w in s.toLowerCase().replaceAll(RegExp('[^a-z ]'), ' ').split(' ')) if (w.isNotEmpty && !const {'bank', 'of', 'the', 'and', 'limited', 'ltd', 'account', 'savings'}.contains(w)) w];
  final a = words(account), b = words(bank);
  if (a.isEmpty || b.isEmpty) return false;
  final letters = [for (final w in bank.toLowerCase().split(' ')) if (w.isNotEmpty && w != 'of') w[0]].join();
  return a.first == b.first || a.first.length > 2 && b.first.startsWith(a.first) || b.first.length > 2 && a.first.startsWith(b.first) || a.first == letters || a.first == letters.replaceFirst(RegExp(r'b$'), '');
}

/// What the morning note says about tax: a week before each date, and on the day. Each is told once, by its key.
List<(String key, String text)> taxNews(Book b) {
  final t = TaxYear.of(b), out = <(String, String)>[], d = t.due, p = t.proofsBy;
  if (t.salary <= 0) return out;
  void on(String day, String key, String text) {
    final n = daysBetween(day, b.today);
    if (n == 7 || n == 0) out.add(('$key:$day:$n', '$text ${n == 0 ? 'today' : 'by ${dayMonth(day)}'}'));
  }

  if (d != null) on(d.day, 'advance', 'Pay ${r0(d.amount * 100)} advance tax');
  if (p.isNotEmpty && !t.isNew) on(p, 'proofs', 'Your employer wants your tax proofs');
  return out;
}
