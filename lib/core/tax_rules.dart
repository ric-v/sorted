import 'json.dart';

/// The Indian income tax rules the app knows, for people under 60. Rules in finance.json for the same or a later year come first.
/// Every April: add the new year here, with the day you checked it.
const Json taxRules = {
  'year': '2026-27',
  'checked_on': '2027-01-02',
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

/// Advance tax: the day, the share of the year's tax due by then, the share from which no interest is charged, and whether it is in the second calendar year.
const advanceDays = [('06-15', .15, .12, false), ('09-15', .45, .36, false), ('12-15', .75, .75, false), ('03-15', 1.0, 1.0, true)];

/// Below this, tax that your salary does not cover can wait for the return.
const advanceFrom = 10000;

/// What the old regime allows at most: savings such as PF and PPF, your own NPS on top, and health insurance for you and for your parents, each below 60.
const mostSavings = 150000, mostNps = 50000, mostHealth = 25000, mostParents = 50000;

/// Yearly rent above which the landlord's PAN is needed.
const panRent = 100000;

/// Where half of basic pay counts for rent. Elsewhere it is 40%.
const rentCities = ['Delhi', 'Mumbai', 'Chennai', 'Kolkata', 'Bengaluru', 'Pune', 'Hyderabad', 'Ahmedabad'];
