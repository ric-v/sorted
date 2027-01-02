import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../book.dart' show Book, likelyCategory, shortName;
import '../core/bills.dart' show upcomingBills;
import '../core/banks.dart' show payingApps, senderName, bankOfSender, maybeBank;
import '../core/categories.dart';
import '../core/intake.dart';
import '../core/home_file.dart' show homeName;
import '../core/json.dart';
import '../core/ledger.dart';
import '../core/missing.dart';
import '../core/own_things.dart' show pfSender;
import '../core/parser.dart' show bankSender;
import '../core/tables.dart' show isPdf;
import '../core/transfers.dart' show settleOwn;
import '../core/finance_file.dart' show StatementIndex;
import '../core/typed.dart' show typed;
import '../say.dart';
import '../tax.dart' show taxNews;
import '../vehicle.dart' show kmPref, vehicleNews;
import '../words.dart' show rs, r0;
import 'backup.dart';
import 'device.dart';
import 'files.dart';
import 'home_notes.dart';
import 'home_share.dart' show borneIn;
import 'local_device.dart';
import 'meter.dart';
import 'notices.dart';
import 'papers.dart';
import 'widget.dart';

/// Android: also reads payment alerts and bank SMS, tells about bills and budgets, and saves to a file in a cloud app.
///
/// The phone starts this side when an alert arrives, often without a window. See Engine.java, which sends the events, and Phone.java, which answers the calls.
class AndroidDevice extends LocalDevice {
  /// [show] is called every time a window opens.
  AndroidDevice({VoidCallback? show}) {
    _phone.setMethodCallHandler((c) async {
      if (c.method == 'show') {
        show?.call();
        return null;
      }
      await _opened;
      return _event(c.method, c.arguments is List ? c.arguments as List : const []);
    });
    _phone.invokeMethod<void>('ready');
  }

  static const _phone = MethodChannel('sorted/phone'), _cloud = MethodChannel('sorted/files');
  static const _oldFiles = ['ledger.json', 'finance.json', 'loaded.json'], _backup = 'ledger-before-0.3.json';
  late final Future<void> _opened = _start();
  String _outside = '', _times = '';
  Json _rights = {};

  /// True once Android has said no to reading SMS, by itself or for you.
  bool _smsRefused = false;
  Future<void>? _reading;

  @override
  bool get captures => true;
  @override
  bool get linksFile => true;
  @override
  bool get hasReceipts => true;

  /// Without a window there is nobody to work the pages out for.
  @override
  bool get watched => hasListeners;
  @override
  Json get about => {..._rights, 'smsOn': _smsOn, 'smsRefused': _smsRefused};
  bool get _smsOn => yes(_rights, 'smsAllowed') && !yes(ledger.box('sms'), 'off');

  @override
  Future<void> open() async {
    await _opened;
    show();
  }

  Future<void> _start() async {
    final [String home, String outside] = (await _phone.invokeListMethod<String>('places'))!;
    Files.home = home;
    _outside = outside;
    // The versions before 0.3 kept the same files, and history.json beside them.
    final older = await Files.read('history.json') != null;
    if (older) {
      for (final f in _oldFiles) {
        // What Android 10 and older leave when a write was cut off: the last good version.
        await Files.rename('$f.bak', f);
      }
      final s = await Files.read('ledger.json');
      if (s != null && await Files.read(_backup) == null) await Files.write(_backup, s);
    }
    await _look();
    await super.open();
    if (older && history != null) {
      await Files.delete('history.json');
      await Files.delete('last.json');
    }
    await _watch();
  }

  @override
  void started() {
    if (watched) unawaited(daily());
  }

  @override
  Future<void> resumed() async {
    await _opened;
    unawaited(daily());
    await _look();
    await _switchOn();
    show();
    await _pickUp();
    if (link.isNotEmpty) queue();
    if (homeLinked) unawaited(syncHome());
    await _wake();
  }

  /// Once app alerts are allowed, the bank and UPI apps on this phone start switched on.
  Future<void> _switchOn() async {
    if (!yes(ledger.d, 'wantsApps') || !yes(_rights, 'allowed')) return;
    final l = await _phone.invokeListMethod<List<Object?>>('apps') ?? const [];
    await put((x) {
      x.d.remove('wantsApps');
      if (x.box('sources').isNotEmpty) return;
      for (final a in l) {
        if (payingApps.hasMatch('${a[1]}')) x.box('sources')['${a[0]}'] = <String, dynamic>{'label': a[1], 'bank': true};
      }
    }, file: false);
    await _watch();
  }

  Future<void> _look() async {
    final was = _rights;
    _rights = (await _phone.invokeMapMethod<String, dynamic>('rights')) ?? {};
    // What stays could not show before it was allowed.
    if (was.isNotEmpty && !yes(was, 'notify') && yes(_rights, 'notify') && Stay.of(await note('stay')).on) await _phone.invokeMethod('stay');
  }
  Future<void> _watch() => _phone.invokeMethod('watch', ledger.box('sources').keys.toList());
  Future<void> _wake() async {
    await _alarms();
    await _catchUp();
    changed();
  }

  /// Whose messages are opened: your banks and the provident fund (EPFO).
  bool _opens(String from) => bankSender(from, ledger.senders) || pfSender(from);

  /// What the phone tells. The answer goes back to it.
  Future<Object?> _event(String what, List<dynamic> a) async {
    switch (what) {
      case 'wake':
        await _wake();
      case 'widget':
        _shownThere = '';
        await _widget();
        await _look();
        show();
      case 'alert':
        await _alert(a[0] as String, a[1] as String, a[2] as String, a[3] as int);
      case 'isBank':
        return !yes(ledger.box('sms'), 'off') && _opens(a[0] as String);
      case 'evening':
        if (wants(ledger, 'on')) await _tell(evening(ledger, now, _gaps));
        await _wake();
      case 'morning':
        await _morning();
        await _wake();
      case 'tag':
        await _tag(a[0] as String, a[1] as String);
      case 'meter':
        await _meter(a[0] as String, a[1] as String, a[2] as String);
      case 'sync':
        final saved = link.isEmpty || await syncNow(), home = await syncHome();
        await _shown();
        return await savePapers() && saved && home;
      case 'typed':
        return _typed(a[0] as String);
      case 'undoTyped':
        await edit(a[0] as String, {'status': 'ignored'});
        await _shown();
      case 'backup':
        return await backUp();
      case 'photo':
        _photo?.complete((a[0] is Uint8List ? a[0] as Uint8List : null, a[1] as String));
        _photo = null;
      case 'unlocked':
        _unlock?.complete(a[0] as String);
        _unlock = null;
      case 'rights':
        await _look();
        show();
      case 'smsAsked':
        await _look();
        _smsRefused = !yes(_rights, 'smsAllowed');
        await _sms(true);
      case 'clock':
        await _remind({'on': true, 'h': a[0], 'm': a[1]});
      case 'picked':
        await _picked(a[0] as String, a[1] as String, a[2] as String, a[3] as String, a[4] as String? ?? '');
      case 'receipt':
        final id = a[0] as String, ok = a[1] == true;
        await put((l) {
          if (ok) l.box('receipts')[id] = now;
          l.d['receiptError'] = ok ? '' : id;
        }, file: false);
      default:
        throw MissingPluginException(what);
    }
    return null;
  }

  // ---- Alerts ----
  Future<void> _alert(String app, String title, String body, int when) async {
    final from = map(ledger.box('sources'), app), sms = app == 'sms';
    if (from == null && !(sms && _smsOn)) return;
    if (!sms && body.toLowerCase().contains('sensitive notification content hidden')) {
      await put((l) {
        l.box('stats')['last'] = now;
        l.box('hidden')[app] = whole(l.box('hidden'), app) + 1;
      }, file: false);
      return;
    }
    var took = Took.nothing, id = '';
    await put((l) {
      l.box('stats')['last'] = now;
      took = takeIn(l, app, yes(from, 'bank'), sms ? 'SMS' : str(from, 'label'), title, body, when);
      if (took == Took.payment) {
        id = l.touched;
        settleOwn(history, l, StatementIndex(history ?? const {'rows': <dynamic>[]}).match(l.entries), now);
      }
      if (took != Took.nothing) toFile();
    }, file: false);
    if (took != Took.nothing) queue();
    await _newBills();
    // An alert still showing from hours ago is taken in, without a question about it.
    if (id.isEmpty || now - when >= 3600000) return;
    await _question(id);
    await _askMeter(id);
    if (homeOn && wants(ledger, 'homeShare')) await _tell(shareIn(home, id));
    await _budget();
    if (wants(ledger, 'payday')) await _tell(salaryIn(ledger.entry(id)));
  }

  List<Gap> get _gaps => findGaps(ledger.box('marks'), ledger.box('gapsOff'), list(history, 'rows') ?? const [], ledger.entries, matches, now - 30 * dayMs);
  String get _today => dayAt(now);
  Future<void> _tell(Notice? n) async {
    if (n == null) return;
    await listen(this);
    await _phone.invokeMethod('notify', [(await note('quiet') == 'yes' ? n.quiet : n).toMap()]);
  }


  /// What is told only once waits until notifications are allowed.
  Future<bool> _mayTell() async {
    await _look();
    return yes(_rights, 'notify');
  }

  Future<void> _newBills() async {
    final l = [...ledger.fresh];
    ledger.fresh.clear();
    if (wants(ledger, 'newBill')) await Future.forEach(l, (b) => _tell(newBill(b)));
  }

  Future<void> _question(String id) async {
    final e = ledger.entry(id);
    if (!isOpen(ledger, e)) return _answered(id);
    if (wants(ledger, 'ask')) await _tell(askAbout(e!, payments, _today));
  }

  Future<void> _answered(String id) => _phone.invokeMethod('cancel', [askTag(id)]);

  Future<void> _budget() async {
    if (!wants(ledger, 'limits') || !await _mayTell()) return;
    Notice? n;
    await change((l) => (n = budgetNews(history, l, [...payments, ...borneIn(home, _today.substring(0, 7))], _today.substring(0, 7))) != null, file: false);
    await _tell(n);
  }

  Future<void> _morning() async {
    if (!await _mayTell()) return;
    Notice? n;
    final h = home, more = <Notice?>[];
    if (h != null) {
      await put((l) {
        if (wants(l, 'homeBill')) more.addAll(openBills(h, l));
        if (wants(l, 'homeMonth')) more.add(monthAtHome(h, l));
      }, file: false);
    }
    final tax = wants(ledger, 'tax') ? taxNews(Book({..._forBook, 'now': now}, history)) : const <(String, String)>[];
    final car = wants(ledger, 'meter') ? vehicleNews(Book({..._forBook, 'now': now}, history)) : const <(String, String)>[];
    await put((l) => n = morning(history, l, payments, _today, now: now, tax: tax, car: car, ours: h), file: false);
    for (final x in [n, ...more]) {
      await _tell(x);
    }
  }

  /// A category button on the question was tapped.
  Future<void> _tag(String id, String category) async {
    await edit(id, {'category': category}, remember: category == loose);
    await markSorted(id);
    await similar(id);
    await _askMeter(id);
    await _budget();
  }

  /// Asks for the kilometres after a payment for fuel.
  Future<void> _askMeter(String id) async {
    if (str(ledger.entry(id), 'category') != 'Fuel' || !wants(ledger, 'meter')) return;
    await _tell(askMeter(_book, id));
  }

  /// The notification itself is being answered, so it is not taken away.
  bool _answering = false;
  Book get _book => Book({..._forBook, 'now': now}, history);

  /// Something was typed or tapped on that question. Android waits for the notification to change, so it does in any case.
  Future<void> _meter(String id, String does, String text) async {
    if (does.startsWith('home')) return _phone.invokeMethod('cancel', [await homeAnswer(this, id, does)]);
    Notice? n;
    _answering = true;
    try {
      n = await meterAnswer(this, () => _book, id, does, text);
    } catch (_) {
      n = askMeter(_book, id, wrong: 'That could not be saved. Try again.');
    } finally {
      _answering = false;
    }
    if (n == null) return _phone.invokeMethod('cancel', [meterTag(id)]);
    await _tell(n);
  }

  @override
  Future<bool> pref(String id, dynamic value) async {
    final ok = await super.pref(id, value);
    if (ok && !_answering && id.startsWith(kmPref)) await _phone.invokeMethod('cancel', [meterTag(id.substring(kmPref.length))]);
    return ok;
  }

  @override
  Future<bool> edit(String id, Json changes, {bool remember = false}) async {
    final ok = await super.edit(id, changes, remember: remember);
    if (ok) await _answered(id);
    return ok;
  }

  // ---- The evening reminder and the morning note ----
  Future<void> _alarms() async {
    final r = ledger.box('remind'), at = [Ledger.next(now, 9, 0), if (yes(r, 'on')) Ledger.next(now, whole(r, 'h'), whole(r, 'm')) else 0];
    // Opening the app asks for this several times in a row. The same times need no second setting.
    if (_times == '$at') return;
    await _phone.invokeMethod('alarms', at);
    _times = '$at';
  }

  Future<void> _remind(Json changes) async {
    await put((l) => l.box('remind').addAll(changes), file: false);
    await _alarms();
  }

  // ---- Bank SMS ----
  Future<void> _sms(bool on) async {
    await put((l) => l.box('sms')['off'] = !on, file: false);
    await _catchUp();
  }

  /// Reads bank SMS that came since the last look. The first time it goes back to the end of the statements, at most 120 days, or 90 days when there are none.
  Future<void> _catchUp() => _reading ??= _scan().catchError((Object e) => debugPrint('SMS not read: ${e.runtimeType}')).whenComplete(() => _reading = null);

  Future<void> _scan() async {
    if (!_smsOn) return;
    final at = now, upto = whole(ledger.box('sms'), 'upto'), known = map(history, 'through');
    // Past messages wait for the statements, or they would show twice.
    if (upto == 0 && known == null) return;
    final through = known ?? <String, dynamic>{};
    var from = upto - 10 * 60000;
    if (upto == 0) {
      from = [at - (through.isEmpty ? 90 : 30) * dayMs, for (final d in through.values) (dayNumber('$d') - 1) * dayMs].reduce((a, b) => a < b ? a : b);
      if (from < at - 120 * dayMs) from = at - 120 * dayMs;
    }
    final all = await _phone.invokeListMethod<List<Object?>>('smsList', [from]);
    if (all == null) return;
    final banks = [for (final m in all) if (_opens(m[1] as String? ?? '')) m], texts = <String?>[], new_ = _unknown(all);
    for (final m in banks) {
      texts.add(await _phone.invokeMethod<String>('smsBody', [m[0]]));
    }
    void maybe(Ledger l) {
      final m = map(l.box('sms'), 'others') ?? <String, dynamic>{};
      new_.forEach((k, n) => maybeBank.hasMatch(k) ? m[k] = whole(m, k) + n : null);
      l.box('sms')['others'] = m;
    }

    if (banks.isEmpty && upto != 0) {
      await put((l) {
        l.box('sms')['upto'] = at;
        maybe(l);
      }, file: false, shown: new_.keys.any(maybeBank.hasMatch));
      return;
    }
    var got = 0, paid = 0;
    await put((l) {
      for (final (i, m) in banks.indexed) {
        final body = texts[i];
        if (body == null) continue;
        final k = takeIn(l, 'sms', false, 'SMS', m[1] as String, body, m[2] as int, through);
        if (k != Took.nothing) got++;
        if (k == Took.payment) paid++;
      }
      if (paid > 0) settleOwn(history, l, StatementIndex(history ?? const {'rows': <dynamic>[]}).match(l.entries), now);
      if (upto == 0) l.box('sms').addAll({'found': paid, 'since': banks.isEmpty ? at : banks.first[2]});
      l.box('sms')['upto'] = at;
      maybe(l);
      if (got > 0) toFile();
    }, file: false);
    if (got > 0) queue();
    await _newBills();
  }

  /// How often each sender wrote that is no person, no advertiser and no bank the app knows. Only the names are looked at.
  Map<String, int> _unknown(List<List<Object?>> all) {
    final n = <String, int>{};
    for (final m in all) {
      final from = m[1] as String? ?? '', name = senderName(from);
      if (name.isNotEmpty && bankOfSender(from, ledger.senders) == null) n[name] = (n[name] ?? 0) + 1;
    }
    return n;
  }

  Future<List<List<Object?>>> _lastMonths() async => !yes(_rights, 'smsAllowed') ? const [] : await _phone.invokeListMethod<List<Object?>>('smsList', [now - 90 * dayMs]) ?? const [];

  /// You said that a sender is your bank: from now on its messages are opened, and those of the last 90 days are read once.
  Future<void> _addSender(String name, String bank) async {
    await _reading;
    await put((l) {
      l.pref('senders', {...l.senders, name: bank}, now);
      map(l.box('sms'), 'others')?.remove(name);
    });
    final those = [for (final m in await _lastMonths()) if (senderName(m[1] as String? ?? '') == name) m], through = map(history, 'through') ?? <String, dynamic>{}, texts = [for (final m in those) await _phone.invokeMethod<String>('smsBody', [m[0]])];
    await put((l) {
      for (final (i, m) in those.indexed) {
        if (texts[i] case final body?) takeIn(l, 'sms', false, 'SMS', m[1] as String, body, m[2] as int, through);
      }
      toFile();
    }, file: false);
    queue();
    await _newBills();
  }

  // ---- The shared file ----
  /// A job of the phone saves, so that it also happens when the app is closed or offline now.
  @override
  void queue() {
    if (link.isNotEmpty) _plan();
  }

  @override
  void queueHome() {
    if (homeLinked) _plan();
  }

  void _plan() => unawaited(_phone.invokeMethod<void>('schedule').catchError((Object e) => debugPrint('no save planned')));

  @override
  Future<Uint8List> readShared(String at) => _asCloud(() async => (await _cloud.invokeMethod<Uint8List>('readFile', [at, true]))!);
  @override
  Future<void> writeShared(String at, String text) => _asCloud(() => _cloud.invokeMethod<void>('writeFile', [at, utf8.encode(text), true]));

  static Future<T> _asCloud<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PlatformException catch (e) {
      throw switch (e.code) {
        'offline' => const SaveProblem('No connection. Your changes are safe on the phone and will be saved when you are online.'),
        'access' => const SaveProblem('The app lost access to the file. Choose it again.', again: false),
        _ => SaveProblem.other,
      };
    }
  }

  static String _place(String app) => app.contains('google.android.apps.docs') ? 'Google Drive' : app.contains('skydrive') ? 'OneDrive' : app.contains('dropbox') ? 'Dropbox' : app.startsWith('com.android.') || app.isEmpty ? 'this phone' : 'the app you chose';

  @override
  Future<void> chooseFile({bool make = false}) => _phone.invokeMethod('pick', [make ? 'make' : 'open', 'finance.json', '']);
  @override
  Future<void> startFresh() async {
    await super.startFresh();
    await _catchUp();
  }

  @override
  Future<void> loadUpdate() => _phone.invokeMethod('pick', ['update', '', '']);
  @override
  Future<void> saveCopy([String name = '']) {
    final t = DateTime.fromMillisecondsSinceEpoch(int.tryParse(name.split('.').first) ?? now);
    return _phone.invokeMethod('pick', ['copy', 'finance-copy-${dayAt(t.millisecondsSinceEpoch)}-${two(t.hour)}${two(t.minute)}.json', name]);
  }

  // ---- The home for two ----
  Completer<HomePlace?>? _homeAt;
  @override
  Future<HomePlace?> askHomeFile({required bool make}) async {
    if (!(_homeAt?.isCompleted ?? true)) _homeAt!.complete(null);
    final c = _homeAt = Completer();
    await _phone.invokeMethod('pick', [make ? 'homeMake' : 'homeOpen', homeName, '']);
    return c.future;
  }

  @override
  Future<Uint8List> readHomeFile(String at) => _asHome(() async => (await _cloud.invokeMethod<Uint8List>('readFile', [at, true]))!);
  @override
  Future<void> writeHomeFile(String at, Uint8List data) => _asHome(() => _cloud.invokeMethod<void>('writeFile', [at, data, true]));
  static Future<T> _asHome<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PlatformException catch (e) {
      throw switch (e.code) {
        'offline' => const SaveProblem('No connection. Our home is brought up to date when you are online.'),
        'access' => const SaveProblem('The app lost access to the home file. Choose it again.', again: false),
        _ => const SaveProblem('The home file could not be saved. Sorted will try again.'),
      };
    }
  }

  Future<void> _homePicked(String kind, String at, String app, String refused) async {
    final c = _homeAt;
    _homeAt = null;
    if (c == null || c.isCompleted) return;
    if (at.isEmpty) return c.complete(null);
    // A file that cannot be saved to can still be read once, such as one that came in a chat.
    final kept = refused.isEmpty;
    try {
      if (!kept && kind == 'homeMake') throw const SaveProblem('That place does not let the app save in the background. Choose another, such as Google Drive.', again: false);
      final bytes = kind == 'homeMake' ? Uint8List(0) : (await _cloud.invokeMethod<Uint8List>('readFile', [at, false]))!;
      c.complete((at: kept ? at : '', where: kept ? _place(app) : '', bytes: bytes));
    } on SaveProblem catch (e) {
      c.completeError(e);
    } catch (_) {
      c.completeError(const SaveProblem('That file could not be opened.', again: false));
    }
  }

  Picked? _toSave;
  Completer<bool>? _saved;

  @override
  Future<bool> saveFile(Picked f) async {
    if (!(_saved?.isCompleted ?? true)) _saved!.complete(false);
    _toSave = f;
    final done = _saved = Completer<bool>();
    await _phone.invokeMethod('pick', ['file', f.name, '']);
    return done.future;
  }

  /// A file was chosen. [which] is the earlier version to save, if any.
  Future<void> _picked(String kind, String at, String app, String refused, String which) async {
    switch (kind) {
      case 'make' || 'open':
        if (refused.isNotEmpty) {
          await put((l) => l.d['syncError'] = 'That place does not let the app save in the background. Choose another, such as Google Drive.', file: false);
          return;
        }
        await linkTo(at, _place(app), made: kind == 'make');
        await put((l) {});
        await syncNow();
      case 'homeMake' || 'homeOpen':
        await _homePicked(kind, at, app, refused);
      case 'update':
        var text = '';
        try {
          text = utf8.decode((await _cloud.invokeMethod<Uint8List>('readFile', [at, false]))!);
        } catch (_) {
          // It is reported as a file that cannot be read.
        }
        if (await load(text)) queue();
      case 'papers':
        if (refused.isNotEmpty) return paperProblem('That place does not let the app save in the background. Choose another, such as Google Drive.');
        await paperPlace(at, _place(app));
      case 'backup':
        if (refused.isNotEmpty) return backupProblem('That place does not let the app save in the background. Choose another, such as Google Drive.');
        await backupPlaceIs(at, _place(app));
      case 'bring':
        Uint8List? data;
        try {
          data = await _cloud.invokeMethod<Uint8List>('readFile', [at, false]);
        } catch (_) {
          // It is reported as a file that cannot be read.
        }
        await takePapers(data ?? Uint8List(0));
      case 'file':
        final f = _toSave, done = _saved;
        _toSave = null;
        try {
          if (f == null || at.isEmpty) throw StateError('nothing to save');
          await _cloud.invokeMethod<void>('writeFile', [at, f.bytes, false]);
          done?.complete(true);
        } catch (_) {
          if (!(done?.isCompleted ?? true)) done!.complete(false);
        }
      case 'copy':
        try {
          await _cloud.invokeMethod<void>('writeFile', [at, utf8.encode((await copyOfAll(which))!), false]);
          await copySaved(_place(app));
        } catch (_) {
          await copyNotSaved();
        }
    }
  }

  /// Takes in a file that was copied over USB into the app's own folder.
  Future<void> _pickUp() async {
    final at = '$_outside/finance.json';
    final Uint8List s;
    try {
      s = await Files.readAt(at);
    } catch (_) {
      return;
    }
    if (!await load(utf8.decode(s, allowMalformed: true))) return;
    await Files.deleteAt(at);
    queue();
  }

  // ---- Documents ----
  Completer<(Uint8List?, String)>? _photo;
  Completer<String>? _unlock;
  @override
  bool get hasCamera => true;
  @override
  bool get locks => true;
  @override
  bool get copiesPapers => true;

  @override
  Future<Picked?> photograph() async {
    _photo?.complete((null, 'off'));
    final c = _photo = Completer();
    await _phone.invokeMethod('photo');
    final (data, why) = await c.future;
    if (data == null && why != 'off') throw const FormatException('photo');
    return data == null ? null : (name: 'photo.jpg', bytes: data);
  }

  /// Pictures are turned upright and made smaller, which leaves out where they were taken too.
  @override
  Future<Picked?> pickPaper() async {
    final f = await super.pickPaper();
    if (f == null || isPdf(f.bytes)) return f;
    final small = await _cloud.invokeMethod<Uint8List>('page', [f.bytes]).catchError((Object e) => null);
    if (small == null) throw const FormatException('picture');
    return (name: f.name, bytes: small);
  }

  @override
  Future<Unlocked> unlock(String why) async {
    _unlock?.complete('refused');
    final c = _unlock = Completer();
    await _phone.invokeMethod('unlock', [say(why)]);
    return switch (await c.future) { 'open' => Unlocked.open, 'none' => Unlocked.noLock, _ => Unlocked.refused };
  }

  @override
  void queuePapers() => _plan();
  @override
  Future<void> askPaperPlace() => _phone.invokeMethod('pick', ['papers', Papers.copyName, '']);
  @override
  Future<void> writePapers(String at, Uint8List data) => _asCloud(() => _cloud.invokeMethod<void>('writeFile', [at, data, true]));
  @override
  Future<void> bringPapers() => _phone.invokeMethod('pick', ['bring', '', '']);

  // ---- The backup ----
  @override
  bool get backsUp => true;
  @override
  Future<void> backupPlace() => _phone.invokeMethod('pick', ['backup', Backup.backupName, '']);
  @override
  Future<void> writeBackup(String at, Uint8List data) => _asCloud(() => _cloud.invokeMethod<void>('writeFile', [at, data, true]));
  @override
  void planBackup(bool on) => unawaited(_phone.invokeMethod<void>('weekly', [on]).catchError((Object e) => debugPrint('no backup planned')));
  @override
  Iterable<String> get receiptIds => ledger.box('receipts').keys;
  @override
  Future<void> receiptsBack(List<String> ids) => put((l) => l.box('receipts').addAll({for (final id in ids) id: now}), file: false);

  // ---- What the pages ask ----
  @override
  Future<dynamic> ask(String what, [List<Object?> args = const []]) async {
    bool on(int i) => args[i] == true;
    switch (what) {
      case 'apps' || 'upiApps':
        final l = await _phone.invokeListMethod<List<Object?>>(what) ?? const [];
        return jsonEncode([for (final a in l) {'pkg': a[0], 'label': a[1]}]);
      case 'askNotifications':
        if (ledger.box('sources').isEmpty) await put((l) => l.d['wantsApps'] = true, file: false);
        return _phone.invokeMethod(what);
      case 'source':
        final app = args[0] as String;
        await put((l) {
          if (on(3)) {
            l.box('sources')[app] = <String, dynamic>{'label': args[1], 'bank': on(2)};
          } else {
            l.box('sources').remove(app);
            l.box('hidden').remove(app);
          }
        }, file: false);
        return _watch();
      case 'sms':
        return on(0) && !yes(_rights, 'smsAllowed') ? _phone.invokeMethod('askSms') : _sms(on(0));
      case 'senders':
        return jsonEncode(_unknown(await _lastMonths()));
      case 'addSender':
        return _addSender('${args[0]}', '${args[1]}');
      case 'option':
        return put((l) => l.box('remind')[args[0] as String] = on(1), file: false);
      case 'remind':
        return _remind({'on': on(0)});
      case 'remindAt':
        final r = ledger.box('remind');
        return _phone.invokeMethod('clock', [whole(r, 'h', 22), whole(r, 'm')]);
      case 'remindTest':
        return _tell(evening(ledger, now, _gaps));
      case 'askPost':
        final first = !yes(ledger.d, 'askedPost');
        if (first) await put((l) => l.d['askedPost'] = true, file: false);
        return _phone.invokeMethod('askPost', [first]);
      case 'dropReceipt':
        await put((l) => l.box('receipts').remove(args[0]), file: false);
        return _phone.invokeMethod(what, args);
      default:
        return _phone.invokeMethod(what, args);
    }
  }

  @override
  Future<String?> note(String k) => _phone.invokeMethod<String>('note', [k]);
  @override
  Future<void> setNote(String k, String v) async {
    await _phone.invokeMethod('setNote', [k, v]);
    if (const ['widget', 'quiet', 'stay', 'language'].contains(k)) changed();
    // Switched off or on, it shows at once.
    if (k == 'stay') await _phone.invokeMethod('stay');
  }

  /// Files that another app shared. They are read right away, because Android takes the right to them back once the app closes.
  @override
  Future<List<Picked>> offered() async {
    final l = await _phone.invokeListMethod<List<Object?>>('offered') ?? const [], out = <Picked>[];
    for (final f in l) {
      try {
        final b = await _cloud.invokeMethod<Uint8List>('readFile', [f[0], false]);
        if (b != null && b.isNotEmpty) out.add((name: '${f[1]}', bytes: b));
      } catch (e) {
        debugPrint('a shared file was not read: ${e.runtimeType}');
      }
    }
    return out;
  }

  // ---- The home screen widget ----
  String _shownThere = '';

  /// Works out what the widgets and the notification that stays say, today and on the next days in case nothing wakes the app. Nothing happens when there is neither.
  Future<void> _widget() async {
    final stay = Stay.of(await note('stay'));
    if (await _phone.invokeMethod<bool>('hasWidget') != true && !stay.on) return;
    await listen(this);
    final w = jsonEncode(glance(_forBook, history, now, stay: stay, quiet: await note('widget') == 'quiet', quietNotice: await note('quiet') == 'yes'));
    if (w == _shownThere) return;
    _shownThere = w;
    await _phone.invokeMethod('widget', [w]);
  }

  Json get _forBook => {...ledger.d, ...homeState, 'dup': matches, 'upcoming': upcomingBills(ledger, payments, _today)};
  Future<void> _shown() {
    _later?.cancel();
    return _widget().catchError((Object e) => debugPrint('no widget: ${e.runtimeType}'));
  }

  /// A payment typed into the notification. Gives back what to say there, and its id to take it back, or an empty one when no amount was in it.
  Future<List<String>> _typed(String text) async {
    await listen(this);
    final b = Book({..._forBook, 'now': now}, history), d = typed(text, b.accounts, b.today);
    if (d.paise <= 0) return [say('There was no amount in that'), say('An amount and what for: 250 lunch'), ''];
    final had = {for (final e in ledger.entries) e['id']}, c = likelyCategory(b, d.payee), t = DateTime.fromMillisecondsSinceEpoch(now), day = DateTime.parse(d.day);
    if (!await add({'amount': d.paise / 100, 'payee': d.payee, 'category': c, 'account': d.account.isEmpty ? 'Cash' : d.account, if (d.day != b.today) 'at': DateTime(day.year, day.month, day.day, t.hour, t.minute).millisecondsSinceEpoch})) return [say('It could not be saved'), say('Open Sorted and try again.'), ''];
    await _shown();
    final safe = Book({..._forBook, 'now': now}, history).safe, quiet = await note('quiet') == 'yes', name = c.isEmpty ? '' : shortName(c);
    return [
      say(quiet ? 'Added' : '${rs(d.paise)} added${name.isEmpty ? '' : ', $name'}'),
      quiet || safe == null ? say('In ${d.account.isEmpty ? 'Cash' : d.account}') : say(safe.now < 0 ? '${r0(-safe.now)} over for today' : '${r0(safe.now)} left for today'),
      '${ledger.entries.firstWhere((e) => !had.contains(e['id']), orElse: () => const {})['id'] ?? ''}',
    ];
  }

  Timer? _later;

  /// Several changes in a row change the widget once.
  @override
  @protected
  void changed() {
    _later?.cancel();
    _later = Timer(const Duration(milliseconds: 400), () => unawaited(_widget().catchError((Object e) => debugPrint('no widget: ${e.runtimeType}'))));
  }

  @override
  void dispose() {
    _later?.cancel();
    super.dispose();
  }

  @override
  Future<String> wanted() async => await _phone.invokeMethod<String>('opening') ?? '';
}
