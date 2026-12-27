import 'dart:math';

import 'book.dart';
import 'core/json.dart';
import 'core/tax_rules.dart';

/// An income tax estimate. Rates come from the file, so a new year needs no new app. Rupees. The surcharge above ₹50 lakh is left out.
class Tax {
  Tax(this.rules, this.year, this.salary, this.deductions);
  final Json rules, year;
  final double salary, deductions;

  /// The latest year in the file, with the salary and deductions you entered. Without rules in the file it uses the ones in the app.
  static Tax of(Book b) {
    final r = sorted(b.section('tax_rules'), (a, b) => str(b, 'year').compareTo(str(a, 'year'))).firstOrNull, y = b.section('tax_years').where((y) => y['year'] == (r ?? taxRules)['year']).firstOrNull;
    if (r == null || y == null) return Tax(taxRules, y ?? const {}, b.prefOr('taxSalary:${taxRules['year']}', 0), b.prefOr('taxDeductions:${taxRules['year']}', 0));
    final own = _items(y).where((i) => i['kind'] == 'deduction').fold(0.0, (t, i) => t + real(i, 'amount'));
    return Tax(r, y, b.prefOr('taxSalary:${r['year']}', real(y, 'salary')), b.prefOr('taxDeductions:${r['year']}', own));
  }

  static Iterable<Json> _items(Json y) => (list(y, 'items') ?? const []).cast<Json>();
  double sumOf(String kind) => _items(year).where((i) => i['kind'] == kind).fold(0.0, (t, i) => t + real(i, 'amount'));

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
