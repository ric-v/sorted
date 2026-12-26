#!/usr/bin/env python3
"""Opens the app's pages in a desktop browser with made-up data and a pretend phone, checks them, and saves pictures.

Needs Playwright with Chromium (pip install playwright; playwright install chromium). Run test/run.sh first: it writes the data used here.
Usage: preview.py <picture folder> [--light]
Set CHROME to use a browser that is already installed.
"""
import json, os, pathlib, sys
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = pathlib.Path(sys.argv[1]); OUT.mkdir(parents=True, exist_ok=True)
NOW, HOUR = 1798290000000, 3600000  # 26 December 2026, 18:30 in India

def entry(i, hours, rupees, payee, cat): return dict(id=i, at=NOW - hours * HOUR, paise=rupees * 100, out=True, payee=payee, category=cat, account='Kotak', spending=True, status='ok', text='', note='', ref='', src=[1], ut=NOW)
state = dict(sources={'bank': {'label': 'Bank app', 'bank': True}}, payees={}, hidden={}, hedits={}, hrules={}, hruleAt={}, limits={}, sorted={}, prefs={}, remind=dict(on=True, h=22, m=0), stats={'last': NOW}, cloud='x', cloudWhere='Google Drive',
             synced=NOW, pending=False, syncError='', allowed=True, smsOn=True, notify=True, battery=True, full=True, now=NOW, histAt=1, dup={},
             entries=[entry('a', 1, 250, 'Blue Door Traders', ''), entry('b', 2, 80, 'Hema V', 'Other day-to-day'), entry('c', 4, 420, 'Swiggy', 'Eating out and delivery')],
             upcoming=[dict(id='u', src='card', account='HDFC card', name='HDFC card', paise=940000, due='2027-01-03', **{'in': 8})])
PHONE = """window.Phone = new Proxy({}, {get: (t, k) => () => k == 'state' ? %s : k == 'history' ? %s : k == 'apps' ? '[]' : k == 'opening' ? '' : k == 'mid' ? 0 : true})"""
bad = []

with sync_playwright() as p:
    page = p.chromium.launch(executable_path=os.environ.get('CHROME')).new_context(viewport={'width': 390, 'height': 844}, device_scale_factor=2, timezone_id='Asia/Kolkata').new_page()
    page.on('pageerror', lambda e: bad.append(f'error: {e}'))
    page.add_init_script(PHONE % (json.dumps(json.dumps(state)), json.dumps(pathlib.Path(os.environ.get('HISTORY', '/tmp/tc/hist.json')).read_text(encoding='utf-8'))))
    page.goto((ROOT / 'assets' / 'index.html').as_uri()); page.wait_for_timeout(2500)
    if '--light' in sys.argv: page.evaluate("setMode('light'); render()")
    def shot(name, js):
        page.evaluate(js); page.wait_for_timeout(700)
        if page.evaluate('document.documentElement.scrollWidth') > 390: bad.append(f'{name} is wider than the screen')
        page.screenshot(path=str(OUT / f'{name}.png'))
        if '--text' in sys.argv: print('##', name, page.locator('body').inner_text())
    shot('home', "go('home')"); shot('safe', 'openSafe()'); shot('payment', "openE(all()[0])"); shot('plan', "close(); go('plan')")
    for tab in ('budget', 'payday', 'loan', 'wealth', 'subs', 'week', 'shared', 'fo', 'tax'): shot(tab, f"goTab('{tab}')")
    shot('rent', "goTab('budget'); openB(budget(month).find(r => r.share).name)"); shot('review', "close(); go('review')"); shot('setup', "go('setup')"); shot('edit-home', "go('home'); openH()")
print('\n'.join(bad) or 'All pages open without errors.'); sys.exit(bool(bad))
