import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'book.dart';
import 'core/categories.dart' show groupOf;
import 'core/renewals.dart' show Part;
import 'device/device.dart';
import 'device/memory_device.dart' show SampleDevice;
import 'say.dart';
import 'words.dart';

/// The pages. Home is the first one of Money.
enum Tab { today, home, money, find, payments, plan, review, renewals, documents, setup }

/// Those in Money, with buttons at the top to go between them.
const moneyTabs = {Tab.home, Tab.money, Tab.payments, Tab.plan, Tab.review};

enum Plan { overview, budget, payday, loan, wealth, subs, week, shared, fo, tax }

/// What the list of payments shows.
class Filter {
  const Filter({this.show = 'def', this.month = '', this.account = '', this.category = '', this.tag = '', this.words = ''});

  /// A group's name, "def" for all but transfers, or "all". An account starting with "*" is a kind of account.
  final String show, month, account, category, tag, words;
  Filter copy({String? show, String? month, String? account, String? category, String? tag, String? words}) => Filter(show: show ?? this.show, month: month ?? this.month, account: account ?? this.account, category: category ?? this.category, tag: tag ?? this.tag, words: words ?? this.words);
}

/// The screens of the first setup, in order.
enum Stage { start, restore, banks, read, sort, pay, plan, done }

/// The open page and the data behind it.
class App extends ChangeNotifier {
  App(this._own) {
    device.addListener(_changed);
  }

  /// This device, and the one the pages use: the same, or the sample data.
  final Device _own;
  late Device device = _own;
  bool get sample => !identical(device, _own);
  Book? _book;
  bool opened = false;
  Tab tab = Tab.today, _from = Tab.today;
  Plan plan = Plan.overview;
  Filter filter = const Filter();
  String month = '', words = '';
  bool dark = true;

  /// 1 when the next page comes from the right, -1 from the left, 0 when it rises in place.
  int move = 0;

  /// Goes up when a page is opened anew, so that it starts at the top and moves in.
  int visit = 0;

  /// What was just tagged along, for the message at the bottom.
  ({int count, String like, String category})? tagged;
  Timer? _toast;

  /// A part of the app that is switched on, where this device can do it.
  bool shows(Part p) => book.on(p) && (p != Part.documents || device.keepsPapers);

  /// Switches a part on or off. Nothing in it is deleted.
  Future<void> setPart(Part p, bool on) => device.pref('parts', {'off': [for (final x in Part.values) if (x == p ? !on : !book.on(x)) x.name]});

  Book get book => _book ??= Book(device.state, device.history);

  Future<void> open() async {
    dark = await device.note('mode') != 'light';
    await listen(_own);
    await _own.open();
    final at = await _own.note('guide');
    guide = Stage.values.asNameMap()[at] ?? (at == null && book.isNew ? Stage.start : null);
    month = book.thisMonth;
    opened = true;
    notifyListeners();
    await _wanted();
  }

  Future<void> resumed() async {
    if (!opened) return;
    _back();
    await _own.resumed();
    _changed();
    await _wanted();
  }

  void _changed() {
    _book = null;
    if (opened) notifyListeners();
  }

  /// Speaks another language from now on, also in notifications.
  void setLanguage(String code) {
    speak(code);
    _own.setNote('language', code);
    notifyListeners();
  }

  // ---- The first setup ----
  /// The screen of the first setup that shows, or null. It is remembered, because Android may close the app while you are in its settings.
  Stage? guide;
  void setGuide(Stage? s) {
    guide = s;
    _own.setNote('guide', s?.name ?? 'over');
    if (s == null) {
      tab = Tab.today;
      month = book.thisMonth;
      visit++;
    }
    hideToast();
    notifyListeners();
  }

  /// Shows made-up data. Nothing of yours changes.
  Future<void> trySample() async => _use(SampleDevice(await rootBundle.loadString('docs/format.json')));
  void leaveSample() {
    if (sample) _use(_own);
  }

  void _use(Device d) {
    device.removeListener(_changed);
    if (sample) device.dispose();
    device = d..addListener(_changed);
    _book = null;
    tab = Tab.today;
    filter = const Filter();
    month = book.thisMonth;
    _turn(0);
  }

  /// The payment a notification asked for, or "add" for a new one. The shell opens it.
  final ask = ValueNotifier<String>('');
  Future<void> _wanted() async {
    final p = await _own.wanted();
    if (p.isNotEmpty) leaveSample();
    switch (p) {
      case '':
        return;
      case 'review':
        go(Tab.review);
      case 'plan':
        goPlan(Plan.budget);
      case 'today':
        go(Tab.today);
      case 'home':
        go(Tab.home);
      case 'renewals':
        go(Tab.renewals);
      case 'week' || 'payday' || 'shared':
        goPlan(Plan.values.byName(p));
      case _ when p.startsWith('renew:'):
        go(Tab.renewals);
        ask.value = p;
      default:
        go(const {'add', 'quick', 'offered', 'gaps'}.contains(p) ? Tab.today : Tab.review);
        ask.value = p.startsWith('entry:') ? p.substring(6) : p;
    }
  }

  void _turn(int dir) {
    move = dir;
    visit++;
    hideToast();
    notifyListeners();
  }

  void go(Tab t) {
    if (t == Tab.find && tab != Tab.find) _from = tab;
    if (t != Tab.find) words = '';
    final dir = t == Tab.find || tab == Tab.find ? 0 : (t.index - tab.index).sign;
    tab = t;
    if (t == Tab.home || t == Tab.money || t == Tab.plan) month = book.thisMonth;
    if (t == Tab.plan) plan = Plan.overview;
    _turn(dir);
  }

  void goPlan(Plan p) {
    final dir = tab == Tab.plan ? (p == Plan.overview ? -1 : 1) : (Tab.plan.index - tab.index).sign;
    tab = Tab.plan;
    plan = p;
    words = '';
    month = book.thisMonth;
    _turn(dir);
  }

  void openList(Filter f) {
    filter = f;
    tab = Tab.payments;
    words = '';
    _turn(1);
  }

  void setFilter(Filter f) {
    filter = f;
    notifyListeners();
  }

  void search(String s) {
    words = s;
    notifyListeners();
  }

  void step(int months) {
    month = addMonth(month, months);
    _turn(months);
  }

  void showMonth(String m) {
    if (m == month) return;
    final dir = m.compareTo(month).sign;
    month = m;
    _turn(dir);
  }

  /// One step back. False when there is nowhere to go.
  bool back() {
    if (tab == Tab.plan && plan != Plan.overview) {
      goPlan(Plan.overview);
    } else if (tab == Tab.find) {
      go(_from);
    } else if (tab == Tab.today) {
      return false;
    } else {
      go(moneyTabs.contains(tab) && tab != Tab.home ? Tab.home : Tab.today);
    }
    return true;
  }

  void setDark(bool on) {
    dark = on;
    _own.setNote('mode', on ? 'dark' : 'light');
    _own.ask('theme', [!on]);
    notifyListeners();
  }

  // ---- A message at the bottom ----
  /// What was just done, with a way back where there is one.
  ({String text, Future<void> Function()? undo})? done;
  void tell(String text, [Future<void> Function()? undo]) {
    hideToast();
    done = (text: text, undo: undo);
    _toast = Timer(const Duration(seconds: 8), hideToast);
    notifyListeners();
  }

  Future<void> undoDone() async {
    final u = done?.undo;
    hideToast();
    await u?.call();
  }

  /// Until when the IDs are open. They lock again when the app was left for a minute.
  bool unlocked = false;
  DateTime? _left;
  void left() => _left = DateTime.now();
  void _back() {
    if (_left != null && DateTime.now().difference(_left!).inSeconds >= 60) unlocked = false;
    _left = null;
  }

  /// True when the IDs may show.
  Future<Unlocked> unlock() async {
    final r = unlocked || !device.locks ? Unlocked.open : await device.unlock('Unlock your IDs');
    unlocked = r != Unlocked.refused;
    notifyListeners();
    return r;
  }

  void lock() {
    unlocked = false;
    notifyListeners();
  }

  // ---- Between your own accounts ----
  /// Marks payments as moved between your own accounts, or not, and says what went along.
  Future<void> own(List<Entry> es, bool on, {String name = ''}) async {
    final n = await device.own([for (final e in es) e.id], on, name: name);
    if (!on) return tell('Counts again', device.undoOwn);
    tell(n > 0 ? es.isEmpty ? '${many(n, 'payment')} left out of spending and income' : '${many(n, 'other payment')} left out too' : 'Left out of spending and income', device.undoOwn);
  }

  // ---- Tagging ----
  static bool passesOn(String c) => c.isNotEmpty && c != loose && groupOf(c) != 'one_off';

  Future<void> tag(Entry e, String c) async {
    if (c != e.category) await device.edit(e.id, e.onStatement ? {...e.toEdit(), 'category': c} : {'category': c}, remember: !e.onStatement && c == loose);
    await device.markSorted(e.id);
    await spread(e, c);
  }

  /// Gives the category to the uncategorised payments that look like this one.
  Future<void> spread(Entry e, String c) async {
    final n = passesOn(c) && e.out ? await device.similar(e.id) : 0;
    _toast?.cancel();
    done = null;
    tagged = n > 0 ? (count: n, like: e.payee, category: c) : null;
    if (n > 0) _toast = Timer(const Duration(seconds: 12), hideToast);
    notifyListeners();
  }

  void hideToast() {
    _toast?.cancel();
    if (tagged == null && done == null) return;
    tagged = null;
    done = null;
    notifyListeners();
  }

  Future<void> undoTagged() async {
    hideToast();
    await device.undoSimilar();
  }

  @override
  void dispose() {
    _toast?.cancel();
    device.removeListener(_changed);
    super.dispose();
  }
}

class Sorted extends InheritedNotifier<App> {
  const Sorted({super.key, required App app, required super.child}) : super(notifier: app);
}

extension AppOf on BuildContext {
  /// The app, drawn again when it changes.
  App get app => dependOnInheritedWidgetOfExactType<Sorted>()!.notifier!;

  /// The app, for use in a tap.
  App get act => getInheritedWidgetOfExactType<Sorted>()!.notifier!;
}
