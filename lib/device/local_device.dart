import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../core/bills.dart';
import '../core/finance_file.dart';
import '../book.dart' show Book;
import '../core/fund_values.dart';
import '../core/imports.dart';
import '../core/intake.dart' show readAgain, readings;
import '../core/json.dart';
import '../core/own_things.dart';
import '../core/ledger.dart';
import '../core/rows.dart';
import '../core/similar.dart';
import '../core/holdings.dart';
import '../core/home_file.dart' show homeName;
import '../core/home_sums.dart' show OurHome;
import '../core/invest.dart' show Report;
import '../core/statement.dart';
import '../core/transfers.dart' as transfers;
import '../core/transfers.dart' show markOwn, refusePair, settleOwn;
import 'backup.dart';
import 'device.dart';
import 'fetch.dart' as net;
import 'files.dart';
import 'home_share.dart';
import 'papers.dart';

typedef _Work = ({String latest, String? loaded, String ledger, String history, int now});

/// [out] is what to write back, or null when nothing changed.
typedef _Merged = ({String? out, String history, String ledger});

/// Runs away from the screens, because a merge takes a moment. It throws when the file is wrong.
_Merged _mergeAll(_Work w) {
  final l = Ledger(w.ledger);
  var out = mergeFile(w.latest, w.loaded, l, w.now), rows = historyOf(jsonDecode(out ?? w.latest) as Json);
  // New rows can be the other side of a payment that was here already.
  if (settleOwn(rows, l, StatementIndex(rows).match(l.entries), w.now).isNotEmpty) {
    out = mergeFile(out ?? w.latest, null, l, w.now) ?? out;
    rows = historyOf(jsonDecode(out ?? w.latest) as Json);
  }
  final h = jsonEncode(rows);
  if (h != w.history) l.history(jsonDecode(h) as Json, w.now);
  return (out: out, history: h, ledger: jsonEncode(l.d));
}

/// Takes the statement rows out of a finance.json, away from the screens.
({String text, Json rows}) _readHistory(String file) {
  final h = historyOf(jsonDecode(file) as Json);
  return (text: jsonEncode(h), rows: h);
}

/// Why the shared file could not be saved, and whether trying again can help.
class SaveProblem implements Exception {
  const SaveProblem(this.text, {this.again = true});
  final String text;
  final bool again;
  static const wrongFile = SaveProblem('That is not a finance.json the app can read, so nothing was changed in it. Choose the right file.', again: false);
  static const other = SaveProblem('Could not save to the file. Your changes are safe in the app, and it will try again.');
}

/// Keeps the ledger in the app's own files, and in step with the finance.json you picked.
class LocalDevice extends Device with Papers, Backup, HomeShare {
  LocalDevice({this.wait = const Duration(seconds: 2)});

  /// How long to wait after a change before the file is written, so that several changes go out together.
  final Duration wait;
  @protected
  Ledger ledger = Ledger();
  String _historyText = '';
  StatementIndex? _index;
  Json _dup = {};
  Timer? _timer;
  Future<void> _busy = Future.value(), _saving = Future.value();
  bool _closed = false;

  /// Goes up with every change, so that a merge that ran meanwhile is done again.
  int _changes = 0, _dupAt = -1;
  String _nextAt = '';
  List<Json> _next = const [];

  /// Something here has not been merged with the shared file yet.
  bool _waiting = false;

  /// Prices: {"daily": true, "withCoins": true, "at": when they were fetched, "values": {isin: [value, day]}, "metals": {"gold": [a gram, day]}, "coins": {"BTC": [price, day]}}
  Json _funds = {};
  bool _fetching = false;

  @override
  bool get linksFile => Files.linked;

  @override
  @protected
  int get now => DateTime.now().millisecondsSinceEpoch;

  @override
  Future<void> open() async {
    final s = await Files.read('ledger.json');
    try {
      ledger = Ledger(s);
    } catch (_) {
      // Never overwrite a file that cannot be read: set it aside.
      await Files.setAside('ledger.json');
    }
    final f = await Files.read('finance.json');
    if (f != null) {
      try {
        final h = await compute(_readHistory, f);
        _setHistory(h.text, h.rows);
        // Older ledgers have no account names.
        if (!ledger.d.containsKey('accounts')) ledger.names(history!);
      } on FormatException {
        await Files.setAside('finance.json');
      }
    }
    _waiting = yes(ledger.d, 'pending');
    try {
      _funds = jsonDecode(await Files.read('funds.json') ?? '{}') as Json;
    } catch (_) {}
    await openPapers();
    await openBackup();
    await openHomeState();
    if (ledger.entries.isNotEmpty && whole(ledger.d, 'readings') < readings) await put((l) => readAgain(l, now));
    show();
    started();
  }

  /// The data is read.
  @protected
  void started() {
    if (link.isNotEmpty) unawaited(sync());
    unawaited(syncHome());
    unawaited(daily());
  }

  @override
  Future<void> resumed() async {
    unawaited(daily());
    unawaited(syncHome());
    if (link.isNotEmpty) await sync();
  }

  @protected
  String get link => str(ledger.d, 'cloud');
  void _setHistory(String text, Json rows) {
    _historyText = text;
    history = rows;
    _index = StatementIndex(history!);
  }

  /// One write at a time, each with the latest state, so that an older one never lands last.
  Future<void> _save() => _saving = _saving.catchError((_) {}).then((_) => Files.write('ledger.json', jsonEncode(ledger.d)));

  /// Captured payments that are on a statement already.
  Json get _matches {
    if (_dupAt != _changes) {
      _dup = _index?.match(ledger.entries) ?? {};
      _dupAt = _changes;
    }
    return _dup;
  }

  @protected
  Json get matches => _matches;
  @protected
  List<Payment> get payments {
    final l = allPayments(history, ledger, _matches);
    return lessHome(l, homeIn(homeState, l, ledger.prefOf, dayAt(now)));
  }

  /// What this device knows about itself, for the screens.
  @protected
  Json get about => const {};

  /// False when nobody looks, so that nothing needs to be worked out.
  @protected
  bool get watched => true;

  @override
  @protected
  void show() {
    if (_closed || !watched) return;
    final at = now, day = '$_changes ${dayAt(at)}';
    if (_nextAt != day) {
      _next = upcomingBills(ledger, payments, dayAt(at));
      _nextAt = day;
    }
    state = {...ledger.d, 'dup': _matches, 'now': at, 'full': history != null, 'upcoming': _next, 'funds': _funds, ...paperState, ...backupState, ...homeState, ...about};
    notifyListeners();
  }

  // ---- Prices ----
  @override
  bool get canFetch => net.canFetch;
  @protected
  Future<String> fundList() => net.fetchFundList();
  @protected
  Future<String> coinList() => net.fetchCoinList();

  @override
  Future<void> fetchDaily(bool on) async {
    _funds = {..._funds, 'daily': on};
    await Files.write('funds.json', jsonEncode(_funds));
    show();
    if (on) await daily();
  }

  @override
  Future<void> fetchCoins(bool on) async {
    _funds = {..._funds, 'withCoins': on};
    if (!on) _funds.remove('coins');
    await Files.write('funds.json', jsonEncode(_funds));
    show();
  }

  /// Once a day, where that is switched on.
  @protected
  Future<void> daily() async {
    if (yes(_funds, 'daily') && now - whole(_funds, 'at') > 20 * 3600000) await fetchValues();
  }

  @override
  Future<String> fetchValues({bool metals = false, String coin = ''}) async {
    // Only what the button that you tapped is about.
    final b = Book(state, history), one = metals || coin.isNotEmpty, held = one ? const <String>{} : fundsIn(b.holdings), coins = coin.isNotEmpty ? {coin} : one || !yes(_funds, 'withCoins') ? const <String>{} : coinsIn(b.holdings, b.myAssets), gold = metals || !one && b.myAssets.any((x) => kindOf(x).how == Worthy.weight);
    if (held.isEmpty && coins.isEmpty && !gold) return 'There is nothing here whose price could be fetched.';
    if (_fetching) return '';
    _fetching = true;
    var wrong = '';
    try {
      if (held.isNotEmpty || gold) {
        try {
          final (values, prices) = await compute<(String, Set<String>), (Json, Json)>((x) => (fundValues(x.$1, x.$2), metalPrices(x.$1)), (await fundList(), held));
          if (held.isNotEmpty && values.isEmpty) wrong = 'AMFI’s list does not have the funds you hold.';
          _funds = {..._funds, if (!one) 'at': now, if (values.isNotEmpty) 'values': values, if (prices.isNotEmpty) 'metals': prices};
        } catch (e) {
          debugPrint('no fund values: ${e.runtimeType}');
          wrong = 'The values could not be fetched. Check the connection and try again.';
        }
      }
      if (coins.isNotEmpty) {
        try {
          final got = await compute<(String, Set<String>, String), Json>((x) => coinPrices(jsonDecode(x.$1), x.$2, x.$3), (await coinList(), coins, dayAt(now)));
          if (got.isEmpty && wrong.isEmpty) wrong = 'CoinDCX’s list does not have your coins.';
          _funds = {..._funds, if (!one) 'at': now, 'coins': {...?map(_funds, 'coins'), ...got}};
        } catch (e) {
          debugPrint('no coin prices: ${e.runtimeType}');
          if (wrong.isEmpty) wrong = 'The crypto prices could not be fetched. Check the connection and try again.';
        }
      }
      await Files.write('funds.json', jsonEncode(_funds));
      show();
      return wrong;
    } finally {
      _fetching = false;
    }
  }

  /// Saves to the shared file soon.
  @protected
  void queue() {
    if (history == null) return;
    _timer?.cancel();
    _timer = Timer(wait, sync);
  }

  /// Called after every change, for what shows outside the app.
  @protected
  void changed() {}

  /// Marks that the shared file does not have everything yet.
  @protected
  void toFile() => ledger.d['pending'] = _waiting = true;

  /// Runs a change and saves it here. With [file] it goes to the shared file too. False when there was nothing to save.
  @protected
  Future<bool> change(bool Function(Ledger l) run, {bool file = true, bool shown = true}) async {
    try {
      _changes++;
      if (!run(ledger)) return false;
      if (file) toFile();
      await _save();
    } catch (e) {
      debugPrint('not saved: ${e.runtimeType}');
      return false;
    }
    if (shown) show();
    if (file) queue();
    if (file && homeLinked) queueHome();
    changed();
    return true;
  }

  @protected
  Future<bool> put(void Function(Ledger l) run, {bool file = true, bool shown = true}) => change((l) {
    run(l);
    return true;
  }, file: file, shown: shown);

  @override
  Future<bool> edit(String id, Json changes, {bool remember = false}) => put((l) => l.edit(id, changes, remember, now));
  @override
  Future<bool> add(Json entry) => put((l) => l.addManual(entry, now));
  @override
  Future<bool> limit(Json line) => put((l) => l.limit(line, now));
  @override
  Future<bool> pref(String id, dynamic value) => put((l) => l.pref(id, value, now));
  @override
  Future<bool> bill(Json b) => put((l) => myBill(l, b, now));
  @override
  Future<void> billDone(String key, String due) => put((l) => due.isEmpty ? l.box('billsOff')[key] = true : l.box('billsPaid')['$key|$due'] = true, file: false);
  @override
  Future<void> leaveGap(String key, [bool on = true]) => put((l) => on ? l.box('gapsOff')[key] = now : l.box('gapsOff').remove(key), file: false);
  @override
  Future<bool> category(String name) => change((l) {
    final n = name.trim().replaceAll(RegExp(r'\s+'), ' '), have = l.d['cats'] as List;
    if (n.length < 2 || n.length > newCategoryLimit) return false;
    if (!have.any((x) => '$x'.toLowerCase() == n.toLowerCase())) have.add(n);
    return true;
  });
  @override
  Future<bool> moveCategory(String from, String to, Map<String, Json> rows) => put((l) => l.moveCategory(from, to, rows, now));
  @override
  Future<bool> setBalance(String account, int paise) => put((l) => l.setBalance(account, paise, now));
  @override
  Future<bool> joinAccount(String from, String into) => put((l) => l.joinAccount(from, into, now));
  @override
  Future<void> markSorted(String id) => put((l) => l.markSorted(id, now), file: false);
  @override
  Future<int> similar(String id) async {
    var n = 0;
    await put((l) => n = applySimilar(history, l, _matches, id, now));
    return n;
  }

  @override
  Future<int> own(List<String> ids, bool on, {String name = ''}) async {
    var n = 0;
    await put((l) => n = markOwn(history, l, _matches, ids, on, name, now));
    return n;
  }

  @override
  Future<void> notPair(String out, String into) async => put((l) => refusePair(history, l, _matches, out, into, now));
  @override
  Future<void> undoOwn() async => put((l) => transfers.undoOwn(history, l, now));

  @override
  Future<void> undoSimilar() => put((l) => undoSimilarIn(history, l, _matches, now));
  @override
  Future<void> keepSimilar() => put((l) => l.d.remove('auto'), file: false);

  // ---- The data file ----
  /// One save at a time.
  Future<T> _inTurn<T>(Future<T> Function() run) {
    final r = _busy.then((_) => run());
    _busy = r.then((_) {}, onError: (_) {});
    return r;
  }

  /// Merges a file with the ledger. Returns what to write back, or null when nothing changed. Nothing is touched when the file is wrong.
  Future<String?> _merge(String latest, String? loaded) async {
    // A file that lost all its payments is a damaged one, not a new one.
    if ((list(history, 'rows') ?? const []).isNotEmpty && hasNoPayments(latest)) throw const FormatException('empty');
    _Work work() => (latest: latest, loaded: loaded, ledger: jsonEncode(ledger.d), history: _historyText, now: now);
    late _Merged r;
    // When something was changed meanwhile it is done again. The last time nothing can come between.
    for (var i = 0; ; i++) {
      final at = _changes;
      r = i < 2 ? await compute(_mergeAll, work()) : _mergeAll(work());
      if (at == _changes) break;
    }
    ledger = Ledger(r.ledger);
    if (r.history != _historyText) _setHistory(r.history, jsonDecode(r.history) as Json);
    _changes++;
    _waiting = false;
    await Files.write('finance.json', r.out ?? latest);
    await _save();
    return r.out;
  }

  @protected
  Future<Uint8List> readShared(String at) => Files.readAt(at);
  @protected
  Future<void> writeShared(String at, String text) => Files.writeAt(at, text);

  /// True when [part] is an unfinished copy of [all]. Compared as bytes, because a cut can fall inside a character.
  static bool _begins(List<int> all, List<int> part) => part.length < all.length && listEquals(all.sublist(0, part.length), part);

  /// Reads the shared file, merges, writes it back and checks it. A file that cannot be understood is never written to.
  @override
  Future<void> sync() => syncNow();

  // ---- The copy of the documents ----
  @override
  bool get copiesPapers => Files.linked;
  @override
  Future<void> askPaperPlace() async {
    final at = await Files.placeFor(Papers.copyName);
    if (at != null) await paperPlace(at, Files.placeOf(at));
  }

  @override
  Future<void> bringPapers() async {
    final l = await Files.pickAny(zip: true);
    if (l.isNotEmpty) await takePapers(l.first.bytes);
  }

  // ---- The home for two ----
  Timer? _homeTimer;
  @override
  OurHome? get home => homeOn ? homeIn(homeState, allPayments(history, ledger, _matches), ledger.prefOf, dayAt(now)) : null;
  @override
  String get firstDay => payments.fold(dayAt(now), (d, p) => p.day.compareTo(d) < 0 ? p.day : d);
  static const _homeState = 'our-home.json';
  @override
  Future<String?> readHomeState() => Files.read(_homeState);
  @override
  Future<void> writeHomeState(String? text) => text == null ? Files.delete(_homeState) : Files.write(_homeState, text);
  @override
  Future<HomePlace?> askHomeFile({required bool make}) async {
    if (make) {
      final at = await Files.placeFor(homeName);
      return at == null ? null : (at: at, where: Files.placeOf(at), bytes: Uint8List(0));
    }
    return await Files.pickWhole();
  }

  @override
  Future<Uint8List> readHomeFile(String at) => Files.readAt(at);
  @override
  Future<void> writeHomeFile(String at, Uint8List data) => Files.writeBytesAt(at, data);
  @override
  void queueHome() {
    if (!homeLinked) return;
    _homeTimer?.cancel();
    _homeTimer = Timer(wait, syncHome);
  }

  // ---- The backup ----
  @override
  bool get backsUp => Files.linked;
  @override
  Future<void> backupPlace() async {
    final at = await Files.placeFor(Backup.backupName);
    if (at != null) await backupPlaceIs(at, Files.placeOf(at));
  }

  @override
  Future<String?> wholeFile() => copyOfAll('');
  @override
  Future<bool> takeFile(String text) async {
    if (!await load(text)) return false;
    queue();
    return true;
  }

  /// False when it is worth trying again.
  @protected
  Future<bool> syncNow() => _inTurn(() async {
    SaveProblem? problem;
    try {
      final at = link, loaded = await Files.read('loaded.json');
      if (at.isEmpty) {
        final s = await Files.read('finance.json');
        if (s == null) return true;
        await _merge(s, loaded);
      } else {
        await _exchange(at, loaded);
      }
      // Something else may have been loaded meanwhile. That goes out with the next save.
      if (loaded != null && loaded == await Files.read('loaded.json')) await Files.delete('loaded.json');
    } on SaveProblem catch (e) {
      problem = e;
    } on FormatException {
      problem = SaveProblem.wrongFile;
    } catch (_) {
      problem = SaveProblem.other;
    }
    await put((l) {
      l.d['syncError'] = problem?.text ?? '';
      if (problem == null) l.d['synced'] = now;
      l.d['pending'] = _waiting || problem != null;
    }, file: false);
    // A payment captured during the save goes out with the next one.
    if (problem == null && _waiting) queue();
    return problem == null || !problem.again;
  });

  Future<void> _exchange(String at, String? loaded) async {
    // A file this app has just made is still empty, and an unfinished save left only the start of what was sent.
    final made = yes(ledger.d, 'made'), sent = made || yes(ledger.d, 'sending') ? await Files.read('finance.json') : null;
    for (var again = 0; ; again++) {
      final raw = made ? Uint8List(0) : await readShared(at), cut = sent != null && _begins(utf8.encode(sent), raw), latest = cut ? sent : utf8.decode(raw);
      final out = await _merge(latest, loaded) ?? (cut ? sent : null);
      if (out == null) break;
      // Someone else may have saved the file while it was merged.
      if (!made && again < 3 && !listEquals(await readShared(at), raw)) continue;
      if (!cut) await Files.keep(latest);
      await put((l) => l.d['sending'] = true, file: false, shown: false);
      await writeShared(at, out);
      break;
    }
    if (made || yes(ledger.d, 'sending')) await put((l) => l.d..remove('made')..remove('sending'), file: false, shown: false);
  }

  Future<void> _tell(String k, String text) => put((l) => l.d[k] = text, file: false);

  @override
  Future<void> chooseFile({bool make = false}) async {
    if (make) {
      final s = await Files.read('finance.json'), at = s == null ? null : await Files.save('finance.json', s);
      if (at != null && linksFile) {
        await linkTo(at, Files.placeOf(at));
        await sync();
      }
      return;
    }
    final f = await Files.pick();
    if (f != null && await load(f.text) && linksFile) {
      await linkTo(f.path, Files.placeOf(f.path));
      await sync();
    }
  }

  @override
  Future<void> startFresh() async {
    final s = newFile(await rootBundle.loadString('docs/format.json'));
    await _inTurn(() async {
      if (history == null && await Files.read('finance.json') == null) await _merge(s, null);
    });
    show();
  }

  @protected
  Future<void> linkTo(String at, String place, {bool made = false}) async {
    // The file you choose does not have the statements you added here yet.
    final here = made ? null : await Files.read('finance.json'), mine = here == null ? null : importedIn(here);
    if (mine != null) await Files.write('loaded.json', _both(await Files.read('loaded.json'), mine));
    await put(
    (l) => l.d
      ..addAll({'cloud': at, 'cloudWhere': place, 'syncError': '', 'made': made})
      ..remove('synced')
      ..remove('sending'),
    file: false,
  );
  }

  @override
  Future<void> loadUpdate() async {
    final f = await Files.pick();
    if (f != null && await load(f.text)) await sync();
  }

  /// Takes in a finance.json made elsewhere. It is kept until its changes have reached the file you picked.
  @protected
  Future<bool> load(String text) => _inTurn(() async {
    try {
      final have = await Files.read('finance.json'), earlier = await Files.read('loaded.json');
      await _merge(have ?? text, have == null ? null : text);
      await Files.write('loaded.json', _both(earlier, text));
      await put((l) => l.d['histError'] = '');
      return true;
    } catch (_) {
      await _tell('histError', 'That file is not a finance.json the app can read. Nothing was changed.');
      return false;
    }
  });

  /// Two loaded files as one. What a statement adds goes on top of a whole file, whichever came first.
  String _both(String? a, String b) {
    if (a == null) return b;
    return isPart(a) && !isPart(b) ? mergeFile(b, a, Ledger(), now) ?? b : mergeFile(a, b, Ledger(), now) ?? a;
  }

  @override
  Future<Import?> addStatement(Statement s, String account, bool card) async {
    if (history == null) await startFresh();
    final file = await Files.read('finance.json');
    if (file == null) return null;
    final r = await compute(_importOf, (file, s, account, card, jsonEncode(ledger.d), now));
    if (!await load(r.part)) return null;
    queue();
    return r;
  }

  @override
  Future<Import?> addReport(Report r, String source, {String year = ''}) async {
    if (history == null) await startFresh();
    final file = await Files.read('finance.json');
    if (file == null) return null;
    final x = investOf(file, r, source, now, year: year);
    if (!await load(x.part)) return null;
    queue();
    return x;
  }

  @override
  Future<Import?> dropTrades() async {
    final file = await Files.read('finance.json');
    if (file == null) return null;
    final x = withoutTrades(file, now);
    if (!await load(x.part)) return null;
    queue();
    return x;
  }

  @override
  Future<bool> undoStatement(Import r) async {
    final done = await load(undoAt(r, now));
    if (done) queue();
    return done;
  }

  @override
  Future<List<Picked>> pickStatements() => Files.pickAny();

  /// All data as it is now, or an earlier version when a name is given. Null when there is none.
  @protected
  Future<String?> copyOfAll(String name) async {
    if (name.isNotEmpty) return Files.copy(name);
    final s = await Files.read('finance.json');
    return s == null ? null : mergeFile(s, null, Ledger(jsonEncode(ledger.d)), now) ?? s;
  }

  @protected
  Future<void> copySaved(String place) => put((l) => l.d.addAll({'dataError': '', 'dataSaved': now, 'dataWhere': place}), file: false);
  @protected
  Future<void> copyNotSaved() => _tell('dataError', 'Could not save the copy. Try again, or choose another place.');

  @override
  Future<void> saveCopy([String name = '']) async {
    try {
      final s = await copyOfAll(name), at = s == null ? null : await Files.save('finance.json', s);
      if (at != null) await copySaved(linksFile ? Files.placeOf(at) : at);
    } catch (_) {
      await copyNotSaved();
    }
  }

  @override
  Future<List<String>> copies() => Files.copies();
  @override
  Future<String?> note(String k) => Files.read('note-$k');
  @override
  Future<void> setNote(String k, String v) => Files.write('note-$k', v);
  @override
  void dispose() {
    _closed = true;
    _homeTimer?.cancel();
    _timer?.cancel();
    super.dispose();
  }
}

Import _importOf((String, Statement, String, bool, String, int) x) => importOf(x.$1, x.$2, x.$3, x.$4, Ledger(x.$5), x.$6);
