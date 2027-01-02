import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/home_file.dart';
import '../core/home_sums.dart';
import '../core/json.dart';
import '../core/ledger.dart' show newId;
import '../core/locked.dart';
import '../core/rows.dart' show Payment;
import 'device.dart';
import 'local_device.dart' show SaveProblem;

/// The home that two people share: one locked file, in a cloud folder that both can open or sent from one to the other.
///
/// The key of the file stays in the app's own home file here, and so does the code until the other one has used it. Neither is in finance.json or in a backup.
mixin HomeShare on Device {
  Json _h = {};
  Future<void> _homeTurn = Future.value();
  String _key = '';
  @override
  bool get sharesHome => true;

  @protected
  int get now;

  /// Your home as it is now, or null when there is none.
  @protected
  OurHome? get home;
  @protected
  Future<String?> readHomeState();

  /// Null when the home is over.
  @protected
  Future<void> writeHomeState(String? text);

  /// Lets you choose the home file, or a place for a new one. Null when it was called off.
  @protected
  Future<HomePlace?> askHomeFile({required bool make});
  @protected
  Future<Uint8List> readHomeFile(String at);
  @protected
  Future<void> writeHomeFile(String at, Uint8List data);

  /// Something of yours went in or out, so the file is to be saved soon.
  @protected
  void queueHome() {}

  /// How hard the code is to guess. Less in tests.
  @protected
  List<int> get homeCost => const [15, 8, 3];
  @protected
  void show();

  /// Without the key, which no screen needs.
  Json get homeState => _h.isEmpty ? const {} : {'ours': {..._h}..remove('key')};
  @protected
  bool get homeOn => map(_h, 'doc') != null && !yes(_h, 'leaving');

  /// The home goes along by itself.
  bool get homeLinked => map(_h, 'doc') != null && str(_h, 'to').isNotEmpty;

  @protected
  Future<void> openHomeState() async {
    try {
      _h = jsonDecode(await readHomeState() ?? '{}') as Json;
      _key = str(_h, 'key');
    } on FormatException {
      _h = {};
    }
  }

  Future<void> _put(Json changes) async {
    _h = {..._h, ...changes}..removeWhere((_, v) => v == null);
    await writeHomeState(jsonEncode(_h));
    show();
  }

  Future<T> _turn<T>(Future<T> Function() run) {
    final r = _homeTurn.then((_) => run());
    _homeTurn = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<LockKey> _keyOf(String code) => compute((x) => LockKey.of(x.$1, randomBytes(16), x.$2), (code, homeCost));
  static Future<Uint8List> _lock(Json doc, String key) async => lockHome(doc, LockKey.fromText(key));

  // ---- Starting ----
  @override
  Future<String> homeStart({required String name, required String mine, required String other, required bool cloud}) => _turn(() async {
    if (map(_h, 'doc') != null) return 'You have a home already.';
    final code = newCode(), key = (await _keyOf(code)).toText(), doc = newHome(id: newId(), name: name, mine: mine, other: other, since: dayAt(now).substring(0, 7), now: now);
    HomePlace? place;
    if (cloud) {
      try {
        place = await askHomeFile(make: true);
      } on SaveProblem catch (e) {
        return e.text;
      }
      if (place == null) return ' ';
    }
    _key = key;
    _h = {};
    await _put({'key': key, 'code': code, 'me': 'a', 'doc': doc, if (place != null) ...{'to': place.at, 'where': place.where}});
    if (place == null) {
      await _keepMine();
      return '';
    }
    final wrong = await _sync(fresh: true);
    if (wrong == null) return '';
    // Nothing of it stays, so that it can be tried again.
    _h = {};
    await writeHomeState(null);
    show();
    return wrong.text;
  });

  // ---- Joining ----
  @override
  Future<HomePlace?> homeFind({required bool cloud}) => askHomeFile(make: false);

  /// Opens the file with the code. Throws [WrongPassword] and the like.
  @override
  Future<OurHome> homeLook(Uint8List file, String code) async {
    final doc = openHome(file, await compute((x) => keyFor(x.$1, x.$2, words: homeWords), (file, codeOf(code))));
    return OurHome(const {'me': 'b'}, doc, const [], (_) => null, dayAt(now));
  }

  @override
  Future<String> homeJoin(HomePlace place, String code, {required String me, required String name}) => _turn(() async {
    final key = await compute((x) => keyFor(x.$1, x.$2, words: homeWords), (place.bytes, codeOf(code))), doc = openHome(place.bytes, key), had = map(map(doc, 'own'), me), first = firstDay;
    _key = key.toText();
    _h = {};
    await _put({
      'key': _key, 'me': me,
      'doc': {...doc, 'people': {...?map(doc, 'people'), me: {'name': name, 'u': now}}},
      if (place.at.isNotEmpty) ...{'to': place.at, 'where': place.where},
      // This phone may not know what was paid before it: the file does.
      if (had != null && !yes(had, 'left')) 'from': first,
    });
    if (place.at.isEmpty) {
      await _keepMine();
      return '';
    }
    return (await _sync())?.text ?? '';
  });

  /// The first day whose payments this device knows, or today.
  @protected
  String get firstDay;

  // ---- Keeping it in step ----
  Json _withMine(Json doc) {
    final h = home;
    if (h == null) return doc;
    final (pays, moves) = OurHome(h.x, doc, h.rows, h.pref, h.today).send;
    return withOwn(doc, h.me, pays, moves, now);
  }

  /// Puts your part into the copy here.
  Future<void> _keepMine() async {
    final doc = map(_h, 'doc');
    if (doc == null || yes(_h, 'leaving')) return;
    final next = _withMine(doc);
    if (!identical(next, doc)) await _put({'doc': next});
  }

  /// Reads the file, brings both together and saves it. False when it is worth trying again.
  @override
  Future<bool> syncHome() => _turn(() async {
    if (map(_h, 'doc') == null) return true;
    if (str(_h, 'to').isEmpty) {
      await _keepMine();
      return true;
    }
    final wrong = await _sync();
    return wrong == null || !wrong.again;
  });

  Future<SaveProblem?> _sync({bool fresh = false}) async {
    SaveProblem? wrong;
    var newer = false;
    try {
      final at = str(_h, 'to'), key = LockKey.fromText(_key);
      for (var again = 0; ; again++) {
        final raw = fresh ? Uint8List(0) : await readHomeFile(at), there = fresh ? null : openHome(raw, key);
        var doc = there == null ? map(_h, 'doc')! : mergeHome(map(_h, 'doc')!, there);
        doc = yes(_h, 'leaving') ? withoutMe(doc, str(_h, 'me'), now) : _withMine(doc);
        if (there == null || !sameHome(doc, there)) {
          // The other one may have saved it meanwhile.
          if (!fresh && again < 3 && !listEquals(await readHomeFile(at), raw)) continue;
          await writeHomeFile(at, await _lock(doc, _key));
        }
        if (yes(_h, 'leaving')) return await _over();
        final used = map(map(doc, 'own'), otherOf(str(_h, 'me'))) != null;
        // A limit or a bill may have changed here meanwhile.
        await _put({'doc': mergeHome(map(_h, 'doc')!, doc), 'at': now, 'error': null, 'locked': null, if (used && !yes(_h, 'keepCode')) 'code': null});
        return null;
      }
    } on SaveProblem catch (e) {
      wrong = e;
    } on WrongPassword {
      wrong = const SaveProblem('The home has a new code. Type it to go on.', again: false);
      newer = true;
    } on AnotherHome {
      wrong = const SaveProblem('That is the file of another home.', again: false);
    } on NewerHome {
      wrong = const SaveProblem('The home file is from a newer Sorted. Update the app first.', again: false);
    } on NotABackup {
      wrong = const SaveProblem('The home file is damaged or empty. Nothing was changed in it.', again: false);
    } catch (e) {
      debugPrint('home not saved: ${e.runtimeType}');
      wrong = const SaveProblem('The home file could not be saved. Sorted will try again.');
    }
    await _put({'error': wrong.text, 'locked': newer ? true : null});
    return wrong;
  }

  /// Changes something that both may change, such as a limit or a bill. Null removes it.
  @override
  Future<bool> homeSet(String key, Object? value) async {
    final doc = map(_h, 'doc');
    if (doc == null || key.length > 80 || jsonEncode(value).length > 800) return false;
    await _put({'doc': withShared(doc, str(_h, 'me'), key, value, now)});
    queueHome();
    return true;
  }

  // ---- Sent from one to the other ----
  @override
  Future<bool> homeSend() async {
    await _turn(_keepMine);
    final doc = map(_h, 'doc');
    if (doc == null) return false;
    final ok = await share([(name: homeName, bytes: await _lock(doc, _key))]);
    if (ok) await _put({'sent': now});
    return ok;
  }

  @override
  Future<String> homeTake(Uint8List file) => _turn(() async {
    final doc = map(_h, 'doc');
    if (doc == null) return 'You have no home yet.';
    try {
      final next = mergeHome(doc, openHome(file, LockKey.fromText(_key))), used = map(map(next, 'own'), otherOf(str(_h, 'me'))) != null;
      await _put({'doc': _withMine(next), 'at': now, 'error': null, 'locked': null, if (used && !yes(_h, 'keepCode')) 'code': null});
      return '';
    } on WrongPassword {
      await _put({'locked': true, 'error': 'The home has a new code. Type it to go on.'});
      return 'The home has a new code. Type it to go on.';
    } on AnotherHome {
      return 'That is the file of another home.';
    } on NewerHome {
      return 'The home file is from a newer Sorted. Update the app first.';
    } on NotABackup {
      return 'That is not a home file, or it is damaged.';
    }
  });

  // ---- The code ----
  /// Locks the file with a new code. The old one opens nothing from then on. Returns what went wrong, or empty.
  @override
  Future<String> homeNewCode() => _turn(() async {
    final code = newCode(), key = (await _keyOf(code)).toText(), at = str(_h, 'to'), doc = map(_h, 'doc');
    if (doc == null) return 'You have no home yet.';
    var next = doc;
    if (at.isNotEmpty) {
      try {
        next = _withMine(mergeHome(doc, openHome(await readHomeFile(at), LockKey.fromText(_key))));
        await writeHomeFile(at, await _lock(next, key));
      } on SaveProblem catch (e) {
        return e.text;
      } catch (_) {
        return 'The home file could not be saved, so the code is still the old one.';
      }
    }
    _key = key;
    await _put({'key': key, 'code': code, 'keepCode': true, 'doc': next});
    return '';
  });

  /// The code was written down or read out, so it need not show any more.
  @override
  Future<void> homeCodeDone() => _put({'keepCode': null, if (home?.joined ?? false) 'code': null});

  @override
  Future<String> homeUnlock(String code, [Uint8List? file]) => _turn(() async {
    try {
      final raw = file ?? await readHomeFile(str(_h, 'to')), key = await compute((x) => keyFor(x.$1, x.$2, words: homeWords), (raw, codeOf(code))), there = openHome(raw, key);
      mergeHome(map(_h, 'doc')!, there);
      _key = key.toText();
      await _put({'key': _key, 'locked': null, 'error': null, 'doc': mergeHome(map(_h, 'doc')!, there)});
    } on WrongPassword {
      return 'That is not the code. Check each letter.';
    } on SaveProblem catch (e) {
      return e.text;
    } catch (_) {
      return 'The home file could not be opened.';
    }
    if (str(_h, 'to').isNotEmpty) await _sync();
    return '';
  });

  // ---- Leaving ----
  @override
  Future<void> homeLeave() => _turn(() async {
    final h = home;
    if (h == null) return;
    final months = <String, dynamic>{};
    for (var m = h.since; m.compareTo(h.thisMonth) <= 0; m = addMonths('$m-01', 1, 1).substring(0, 7)) {
      if (h.together(m) > 0) months[m] = [h.paidBy(m, h.me), h.paidBy(m, h.other)];
    }
    final past = {'name': h.name, 'mine': h.names[h.me], 'other': h.theirName, 'to': h.thisMonth, 'months': months};
    await _put({'leaving': true, 'past': past, 'code': null, 'doc': withoutMe(h.doc, h.me, now)});
    // Sent by hand, the last file goes out with the next tap, or never.
    if (str(_h, 'to').isEmpty) {
      if (!h.joined) await _over();
    } else {
      await _sync();
    }
    queueHome();
  });

  /// Sends the file a last time, without anything of yours in it, and ends the home here.
  @override
  Future<void> homeEnd({bool send = false}) async {
    if (send && map(_h, 'doc') != null) await share([(name: homeName, bytes: await _lock(map(_h, 'doc')!, _key))]);
    await _turn(() async => _over());
  }

  Future<SaveProblem?> _over() async {
    final past = map(_h, 'past');
    _h = {};
    _key = '';
    await _put({'past': past});
    return null;
  }
}

/// The home that [state] has, worked out from payments without the screens.
OurHome? homeIn(Json state, List<Payment> l, dynamic Function(String) pref, String today) {
  final x = map(state, 'ours'), doc = map(x, 'doc');
  if (doc == null || yes(x, 'leaving')) return null;
  return OurHome(x!, doc, [for (final p in l) (id: p.fromFile ? 'h:${p.id}' : p.id, alt: p.alert, day: p.day, out: p.out, counts: p.out && p.everyday, category: p.category, payee: p.payee, paise: max(0, p.mine))], pref, today);
}

/// Payments as they count for you, when the other one bears some of them.
List<Payment> lessHome(List<Payment> l, OurHome? h) {
  if (h == null) return l;
  final moves = {for (final r in h.moves) r.id};
  for (final p in l) {
    final id = p.fromFile ? 'h:${p.id}' : p.id;
    p.mine -= h.away[id] ?? 0;
    if (moves.contains(id)) p.everyday = false;
  }
  return l;
}

/// Your part of what the other one paid, for the budget.
List<Payment> borneIn(OurHome? h, String month) => [
  for (final (p, n) in h?.bornByMe(month) ?? const <(HomePay, int)>[])
    Payment(id: 'home:${p.id}', day: p.day, payee: p.payee, was: p.payee, account: '', category: p.category, paise: n, out: true, fromFile: true, everyday: true),
];
