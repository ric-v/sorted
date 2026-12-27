import 'json.dart';

/// The Indian income tax rules the app knows, for people under 60. Rules in finance.json for the same or a later year come first.
/// Every April: add the new year here, with the day you checked it.
const Json taxRules = {
  'year': '2026-27',
  'checked_on': '2026-12-27',
  'cess': 0.04,
  'equity_long_term': {'rate': 0.125, 'tax_free': 125000},
  'equity_short_term': {'rate': 0.2},
  'new_regime': {
    'slabs': [[400000, 0], [800000, 0.05], [1200000, 0.1], [1600000, 0.15], [2000000, 0.2], [2400000, 0.25], [null, 0.3]],
    'standard_deduction': 75000,
    'zero_tax_up_to': 1200000,
  },
  'old_regime': {
    'slabs': [[250000, 0], [500000, 0.05], [1000000, 0.2], [null, 0.3]],
    'standard_deduction': 50000,
    'zero_tax_up_to': 500000,
  },
};
