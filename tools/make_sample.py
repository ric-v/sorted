#!/usr/bin/env python3
"""Writes a made-up finance.json for the tests and the preview. Every name and amount in it is invented.

Usage: make_sample.py <out.json>
"""
import collections, datetime as dt, json, pathlib, random, sys

R = random.Random(7)
fmt = json.loads((pathlib.Path(__file__).parent.parent / 'docs' / 'format.json').read_text(encoding='utf-8'))
GROUPS = {
    'everyday': ['Eating out and delivery', 'Shopping', 'Groceries', 'Other day-to-day', 'Rent', 'Car loan EMI', 'Insurance', 'Internet, rentals, subscriptions',
                 'Fuel and car', 'Travel and entertainment', 'Health', 'Card bills without details'],
    'one_off': ['Wedding', 'House move', 'One-off purchase', 'One-off money back', 'To confirm'], 'family': ['Sent to Sam and family', 'From family'],
    'investing': ['Investment', 'Investment money back'], 'income': ['Salary', 'Interest', 'Other money in'], 'transfer': ['Own transfer', 'Card bill (itemised)']}
FIRST, LAST = dt.date(2025, 1, 1), dt.date(2026, 12, 25)
THROUGH = {'IDFC Bank': '2026-12-03', 'Kotak': '2026-12-25', 'HDFC card': '2026-12-14', 'ICICI Travel card': '2026-11-30'}
SALARY, RENT, EMI = 120000, 24000, 9500

# Payee, category, account, lowest and highest amount, times a month.
HABITS = [
    ('Swiggy', 'Eating out and delivery', 'HDFC card', 180, 650, 9), ('Corner Cafe', 'Eating out and delivery', 'Kotak', 60, 320, 8), ('Zomato', 'Eating out and delivery', 'ICICI Travel card', 200, 700, 4),
    ('Amazon', 'Shopping', 'ICICI Travel card', 250, 2400, 4), ('Myntra', 'Shopping', 'HDFC card', 600, 2500, 1), ('Paper and Pens', 'Shopping', 'Kotak', 120, 480, 1),
    ('Blinkit', 'Groceries', 'HDFC card', 150, 900, 6), ('Greenleaf Supermarket', 'Groceries', 'Kotak', 300, 1400, 3),
    ('Kadalmanal', 'Other day-to-day', 'Kotak', 30, 250, 4), ('Blue Door Traders', 'Other day-to-day', 'Kotak', 50, 900, 5), ('Hema V', 'Other day-to-day', 'Kotak', 100, 700, 3),
    ('Shell', 'Fuel and car', 'HDFC card', 1200, 2200, 2), ('Uber', 'Travel and entertainment', 'Kotak', 90, 420, 5), ('PVR', 'Travel and entertainment', 'ICICI Travel card', 350, 900, 1), ('Apollo Pharmacy', 'Health', 'Kotak', 120, 800, 1)]
MONTHLY = [  # Day, payee, category, account, amount.
    (1, 'Lakeview Apartments', 'Rent', 'Kotak', -RENT), (3, 'Car loan', 'Car loan EMI', 'IDFC Bank', -EMI), (5, 'Netflix', 'Internet, rentals, subscriptions', 'HDFC card', -649), (7, 'Airtel', 'Internet, rentals, subscriptions', 'Kotak', -999),
    (8, 'Sofa rental', 'Internet, rentals, subscriptions', 'Kotak', -1500), (10, 'Index fund', 'Investment', 'Kotak', -20000), (12, 'Priya', 'Sent to Sam and family', 'Kotak', -3000),
    (2, 'Own transfer', 'Own transfer', 'IDFC Bank', -85000), (2, 'Own transfer', 'Own transfer', 'Kotak', 85000)]

rows, n = [], 0
def row(day, payee, cat, acct, amount):
    global n
    if not FIRST <= day <= LAST or day.isoformat() > THROUGH[acct]: return
    n += 1
    rows.append({'id': f'demo{n:06d}', 'date': day.isoformat(), 'account': acct, 'payee': payee, 'amount': round(float(amount), 2), 'category': cat, 'source': 'statement', 'ref': f'{100000000000 + n * 7919}', 'text': f'DEMO/{payee.upper()}/#'})
for k in range(24):
    y, m = 2025 + k // 12, k % 12 + 1
    end = (dt.date(y + m // 12, m % 12 + 1, 1) - dt.timedelta(1)).day
    for d, *r in MONTHLY: row(dt.date(y, m, d), *r)
    row(dt.date(y, m, end), 'Example Employer', 'Salary', 'IDFC Bank', SALARY)
    for payee, cat, acct, lo, hi, times in HABITS:
        for _ in range(times): row(dt.date(y, m, R.randint(1, end)), payee, cat, acct, -R.randint(lo, hi))
    for acct in ('HDFC card', 'ICICI Travel card'):
        for a, sign in ((acct, 1), ('Kotak', -1)): row(dt.date(y, m, 20), acct + ' payment', 'Card bill (itemised)', a, sign * 9000)
row(dt.date(2026, 4, 11), 'Shield Insurance', 'Insurance', 'Kotak', -14000)
row(dt.date(2026, 6, 6), 'Moving Van Co', 'House move', 'Kotak', -18000)
row(dt.date(2026, 12, 9), 'Corner Cafe', 'Eating out and delivery', 'Kotak', -640)
rows.sort(key=lambda t: t['date'])

everyday = collections.defaultdict(float)
for t in rows:
    if t['category'] in GROUPS['everyday']: everyday[t['date'][:7]] -= t['amount']
def line(cat, limit, name=None, **k): return {'category': name or cat, 'now': limit, 'limit': limit, 'note': k.pop('note', ''), 'categories': [cat], **k}
def hold(group, name, typ, asset, units, paid, price): return {'group': group, 'name': name, 'type': typ, 'units': units, 'average_price': paid, 'latest_price': price, 'invested': units * paid, 'value': units * price, 'asset': asset, 'as_of': '2026-12-24'}
def asset(name, value, day='2026-12-24', **k): return {'name': name, 'value': value, 'as_of': day, **k}
holdings = [hold('Mutual funds', 'Sample Index Fund', 'Index', 'mutual_fund', 2000, 90, 104), hold('Mutual funds', 'Sample Flexi Cap Fund', 'Flexi cap', 'mutual_fund', 900, 60, 71),
            hold('Indian equity', 'Sample Motors', 'Shares', 'indian_equity', 40, 500, 470), hold('US equity', 'Sample Cloud Inc.', 'Shares', 'us_equity', 3, 8000, 9100)]
trades = [('2026-09', 4200, 900), ('2026-10', -2600, 1100), ('2026-11', 3100, 1000), ('2026-12', 800, 700)]

f = {
    'format': 'personal-finance', 'version': 1, 'currency': 'INR', 'timezone': 'Asia/Kolkata', 'updated_at': '2026-12-26T06:00:00+00:00', 'last_full_month': '2026-11', **fmt,
    'goals': ['Spend less than last year', 'Invest 30% of take-home pay'],
    'accounts': [{'name': 'IDFC Bank', 'type': 'bank', 'note': 'Salary account.'}, {'name': 'Kotak', 'type': 'bank', 'note': 'Main spending account.', 'balance': 25000.0, 'balance_as_of': '2026-12-25'},
                 {'name': 'HDFC card', 'type': 'credit_card'}, {'name': 'ICICI Travel card', 'type': 'credit_card'}, {'name': 'Cash', 'type': 'cash'}],
    'categories': [{'name': c, 'group': g} for g, l in GROUPS.items() for c in l],
    'loans': [{'name': 'Car loan', 'original_amount': 500000, 'balance': 380000.0, 'balance_as_of': '2026-12-03', 'yearly_rate': 0.09, 'emi': EMI, 'emi_day': 3, 'paid_from': 'IDFC Bank', 'note': 'The loan letter says 9%, the bank app 9.25%.'}],
    'plan': {'starts': '2027-01', 'fixed_costs': {'Rent': RENT, 'Maintenance': 1000, 'Less a share of the rent from Sam': -8000}, 'monthly_in_hand': SALARY, 'extra_loan_payment': 5000, 'emergency_fund_target': 90000, 'investment_target_share': 0.3},
    'budget': [line('Rent', RENT + 1000 - 8000, 'Rent, maintenance, sofa rental', payees=['sofa rental']), line('Car loan EMI', EMI), line('Insurance', 1200), line('Other day-to-day', 5000), line('Eating out and delivery', 7000, note='About ₹1,600 a week.'),
               line('Shopping', 5000), line('Groceries', 6000), line('Internet, rentals, subscriptions', 1700), line('Fuel and car', 4000), line('Travel and entertainment', 2500), line('Health', 1000)],
    'expected_money': [{'id': 'sam-rent', 'name': 'Sam', 'amount': 8000, 'starts': '2027-01-01', 'monthly': True, 'category': 'From family'}],
    'holdings_as_of': '2026-12-24', 'holdings': holdings,
    'realised_results': [{'group': 'F&O', 'item': 'Index options', 'kind': 'result', 'by_year': {'2026-27': 5500}}, {'group': 'F&O', 'item': 'Charges', 'kind': 'charges', 'by_year': {'2026-27': -3700}}],
    'trading_months': [{'month': m, 'segment': 'index_stock_options', 'result': r, 'charges': c, 'net': r - c, 'trades': 12} for m, r, c in trades],
    'card_bills': [{'account': 'HDFC card', 'month': '2026-12', 'from': '2026-11-15', 'to': '2026-12-14', 'total_due': 9400.0, 'status': 'Itemised'}],
    'credit_scores': [{'date': '2026-11-01', 'score': 760, 'source': 'Sample report'}],
    'tax_years': [{'year': '2026-27', 'through': '2026-12-24', 'regime': None, 'salary': 1700000, 'items': [{'kind': 'fno', 'name': 'F&O after charges', 'amount': 1800, 'source': 'Sample'}, {'kind': 'equity_long_term', 'name': 'Index fund', 'amount': 12000, 'source': 'Sample'}], 'missing': ['Bank interest']}],
    'tax_rules': [{'year': '2026-27', 'checked_on': '2026-12-26', 'cess': 0.04, 'equity_long_term': {'rate': 0.125, 'tax_free': 125000}, 'equity_short_term': {'rate': 0.2},
                   'new_regime': {'slabs': [[400000, 0], [800000, 0.05], [1200000, 0.1], [1600000, 0.15], [2000000, 0.2], [2400000, 0.25], [None, 0.3]], 'standard_deduction': 75000, 'zero_tax_up_to': 1200000},
                   'old_regime': {'slabs': [[250000, 0], [500000, 0.05], [1000000, 0.2], [None, 0.3]], 'standard_deduction': 50000, 'zero_tax_up_to': 500000}}],
    'other_assets': [{'id': 'car', 'name': 'Car', 'value': 450000.0, 'as_of': '2026-12-01', 'estimate': True}],
    'net_worth_history': [{'date': '2026-12-24', 'assets': [asset('Investments', sum(h['value'] for h in holdings)), asset('Kotak', 25000.0), asset('Car', 450000.0, estimate=True)], 'debts': [asset('Car loan', 380000.0)],
                           'total': sum(h['value'] for h in holdings) + 95000.0, 'missing': ['IDFC Bank']}],
    'payee_categories': {t['payee'].lower(): t['category'] for t in rows if t['category'] in GROUPS['everyday']},
    'checks': {'transactions': len(rows), 'sum_of_amounts': round(sum(t['amount'] for t in rows), 2), 'everyday_spending_by_month': {m: round(v, 2) for m, v in sorted(everyday.items())}},
    'transactions': rows}
for a in f['accounts']:
    if a['name'] in THROUGH: a['statements_from'], a['statements_through'] = FIRST.isoformat(), THROUGH[a['name']]
pathlib.Path(sys.argv[1]).write_text(json.dumps(f, ensure_ascii=False, indent=1), encoding='utf-8')
