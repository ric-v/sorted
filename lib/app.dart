import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'book.dart';
import 'core/categories.dart' show groupOf;
import 'core/json.dart';
import 'core/renewals.dart' show Part;
import 'device/device.dart';
import 'device/memory_device.dart' show SampleDevice;
import 'device/widget.dart' show Stay;
import 'say.dart';
import 'vehicle.dart';
import 'words.dart';

/// The pages. Home is the first one of Money.
enum Tab { today, home, money, find, payments, plan, review, renewals, car, documents, setup }

/// Those in Money, with buttons at the top to go between them.
const moneyTabs = {Tab.home, Tab.money, Tab.payments, Tab.plan, Tab.review};

enum Plan { overview, budget, payday, ahead, goals, next, loan, wealth, subs, week, shared, fo, tax, giveIn, ais, proofs, ours, homeBudget, homeBills, homeShared }

/// The page that [p] was opened from.
Plan planAbove(Plan p) => switch (p) { Plan.next => Plan.goals, Plan.giveIn || Plan.proofs => Plan.tax, Plan.ais => Plan.giveIn, Plan.homeBudget || Plan.homeShared => Plan.ours, Plan.homeBills => Plan.homeBudget, _ => Plan.overview };

/// The pages about a car or bike.
enum CarPage { main, mileage, service, papers, loan }

/// What the list of payments shows.
class Filter {
  const Filter({this.show = 'def', this.month = '', this.account = '', this.category = '', this.tag = '', this.words = ''});

  /// A group's name, "def" for all but transfers, or "all". An account starting with "*" is a kind of account.
  final String show, month, account, category, tag, words;
  Filter copy({String? show, String? month, String? account, String? category, String? tag, String? words}) => Filter(show: show ?? this.show, month: month ?? this.month, account: account ?? this.account, category: category ?? this.category, tag: tag ?? this.tag, words: words ?? this.words);
}

/// Whose colours the app has. The names are what the device remembers.
enum Skin { phone, dark, light }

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
  CarPage carPage = CarPage.main;
  String _car = '';

  /// The vehicle that shows, or null when there is none.
  Vehicle? get car => book.vehicles.where((v) => v.id == _car).firstOrNull ?? book.vehicles.firstOrNull;
  String month = '', words = '';
  /// The colours that were chosen: those of the phone unless someone picks.
  Skin skin = Skin.phone;
  bool get dark => skin == Skin.phone ? WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark : skin == Skin.dark;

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
    skin = Skin.values.asNameMap()[await device.note('mode')] ?? Skin.phone;
    await _readLock();
    await listen(_own);
    await _own.open();
    final at = await _own.note('guide');
    guide = Stage.values.asNameMap()[at] ?? (at == null && book.isNew ? Stage.start : null);
    month = book.thisMonth;
    opened = true;
    notifyListeners();
    if (closed) return enter();
    await _wanted();
  }

  Future<void> resumed() async {
    if (!opened) return;
    final away = _left != null;
    _back();
    if (closed && away) unawaited(enter());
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
    // What a notification asked for waits behind the lock.
    if (closed) return;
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
      case 'find':
        go(Tab.find);
      case 'settle' || 'askhome':
        goPlan(Plan.ours);
        ask.value = p;
      case 'week' || 'payday' || 'shared' || 'ahead' || 'tax' || 'ours':
        goPlan(Plan.values.byName(p));
      case 'car':
        goCar();
      case _ when p.startsWith('fill:'):
        goCar();
        ask.value = p;
      case _ when p.startsWith('renew:'):
        go(Tab.renewals);
        ask.value = p;
      default:
        go(const {'add', 'quick', 'offered', 'gaps', 'pay', 'photo'}.contains(p) ? Tab.today : Tab.review);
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
    if (t == Tab.car) carPage = CarPage.main;
    _turn(dir);
  }

  void goCar([CarPage p = CarPage.main, String? id]) {
    final dir = tab == Tab.car ? (p.index - carPage.index).sign : (Tab.car.index - tab.index).sign;
    tab = Tab.car;
    carPage = p;
    words = '';
    if (id != null) _car = id;
    _turn(dir);
  }

  /// Saves the reminder for the next service, as your kilometres stand now.
  Future<void> keepService() async {
    for (final e in serviceReminders(book).entries) {
      await device.pref(e.key, e.value);
    }
  }

  void goPlan(Plan p) {
    final dir = tab == Tab.plan ? (p == Plan.overview || p == planAbove(plan) ? -1 : 1) : (Tab.plan.index - tab.index).sign;
    tab = Tab.plan;
    plan = p;
    words = '';
    month = book.thisMonth;
    _turn(dir);
  }

  /// Opens one of your payments by its id.
  void showEntry(String id) => ask.value = id;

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
      goPlan(planAbove(plan));
    } else if (tab == Tab.car) {
      carPage != CarPage.main ? goCar() : go(shows(Part.renewals) ? Tab.renewals : Tab.today);
    } else if (tab == Tab.find) {
      go(_from);
    } else if (tab == Tab.today) {
      return false;
    } else {
      go(moneyTabs.contains(tab) && tab != Tab.home ? Tab.home : Tab.today);
    }
    return true;
  }

  void setSkin(Skin to) {
    skin = to;
    _own.setNote('mode', to.name);
    skinned();
  }

  /// Tells the window which colours are behind the app, also when the phone changed them.
  void skinned() {
    _own.ask('theme', [!dark, skin == Skin.phone]);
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

  /// Android may cover the app with its own screen to ask for the lock. That is not leaving.
  void left() {
    if (!_asking) _left = DateTime.now();
  }

  /// Comes before the first picture after a return, so that nothing of the app shows in between.
  void coming() {
    if (_left == null || !lockOn || closed || DateTime.now().difference(_left!).inMinutes < lockAfter) return;
    closed = true;
    unlocked = false;
    notifyListeners();
  }

  void _back() {
    coming();
    if (_left != null && DateTime.now().difference(_left!).inSeconds >= 60) unlocked = false;
    _left = null;
  }

  // ---- The lock of the whole app ----
  /// The app is behind its lock now.
  bool closed = false;
  bool lockOn = false, secure = false, quietNotices = false, quietWidget = false;

  /// Minutes away from the app before it asks again.
  int lockAfter = 1;
  bool _asking = false;

  /// Why the lock could not be switched on, or empty.
  String lockProblem = '';
  bool get canLock => _own.locks;

  Future<void> _readLock() async {
    stay = Stay.of(await _own.note('stay'));
    if (!canLock) return;
    lockOn = await _own.note('lock') == 'on';
    lockAfter = int.tryParse(await _own.note('lockAfter') ?? '') ?? 1;
    secure = await _own.note('secure') == 'on';
    quietNotices = await _own.note('quiet') == 'yes';
    quietWidget = await _own.note('widget') == 'quiet';
    closed = lockOn;
  }

  /// Asks for the lock of the phone, and opens the app. A phone that has no lock any more opens it too.
  Future<void> enter() async {
    if (!closed || _asking) return;
    if (await _ask('Unlock Sorted') == Unlocked.refused) return;
    closed = false;
    unlocked = true;
    notifyListeners();
    await _wanted();
  }

  Future<Unlocked> _ask(String why) async {
    _asking = true;
    try {
      return await device.unlock(why);
    } finally {
      _asking = false;
    }
  }

  /// Switches the lock on or off, after the phone's own lock was opened. False when it was not, or when the phone has none.
  Future<bool> setLock(bool on) async {
    final r = await _ask(on ? 'Lock Sorted' : 'Turn the lock off');
    if (r == Unlocked.refused || on && r == Unlocked.noLock) {
      lockProblem = r == Unlocked.noLock ? 'This phone has no screen lock. Set one in its settings first.' : '';
      notifyListeners();
      return false;
    }
    lockProblem = '';
    lockOn = on;
    await _own.setNote('lock', on ? 'on' : 'off');
    notifyListeners();
    return true;
  }

  void setLockAfter(int minutes) {
    lockAfter = minutes;
    _own.setNote('lockAfter', '$minutes');
    notifyListeners();
  }

  void setSecure(bool on) {
    secure = on;
    _own.setNote('secure', on ? 'on' : 'off');
    _own.ask('secure', [on]);
    notifyListeners();
  }

  void setQuietNotices(bool on) {
    quietNotices = on;
    _own.setNote('quiet', on ? 'yes' : 'no');
    notifyListeners();
  }

  // ---- What shows outside the app ----
  Stay stay = const Stay();
  Future<void> setStay(Stay s) async {
    final first = s.on && !stay.on;
    stay = s;
    await _own.setNote('stay', '$s');
    notifyListeners();
    if (first && !yes(book.s, 'notify')) await _own.ask('askPost');
  }

  void setQuietWidget(bool on) {
    quietWidget = on;
    _own.setNote('widget', on ? 'quiet' : 'full');
    notifyListeners();
  }

  /// True when the IDs may show.
  Future<Unlocked> unlock() async {
    final r = unlocked || !device.locks ? Unlocked.open : await _ask('Unlock your IDs');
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
