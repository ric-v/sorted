import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/digests/sha256.dart';

import 'categories.dart' show loose;
import 'json.dart';
import 'locked.dart';

// The one file that two phones of a home share. Only what each of them chose to share is in it.
//
// {"home": 1, "id", "name", "since": "2027-01", "people": {"a": {"name", "u"}, "b": {…}},
//  "own": {"a": {"u", "pays": [[id, day, payee, paise, category, for]], "moves": [[id, day, paise, out]], "left"}},
//  "shared": {"limit:Groceries": {"v", "u", "by"}}}
//
// Each phone writes only its own part under "own", so nobody can change what the other one paid. What both may change is under "shared", where the newest counts.

const homeName = 'our-home.sorted', people = ['a', 'b'];
String otherOf(String who) => who == 'a' ? 'b' : 'a';

/// It is the file of another home.
class AnotherHome implements Exception {
  const AnotherHome();
}

/// Made by a later version, in a way this one does not know.
class NewerHome implements Exception {
  const NewerHome();
}

/// Who a payment is for: everyone at home, or one of the two.
const both = 'both';

// ---- The code ----
/// No letters and digits that look alike.
const _letters = '23456789ABCDEFGHJKMNPQRSTVWXYZ';
String newCode() {
  final r = Random.secure();
  return [for (var i = 0; i < 12; i++) _letters[r.nextInt(_letters.length)]].join();
}

/// The code as it was typed or read out: in any case, with or without gaps.
String codeOf(String s) => s.toUpperCase().replaceAll(RegExp('[^0-9A-Z]'), '');
bool isCode(String s) => s.length == 12 && s.split('').every(_letters.contains);
List<String> inGroups(String code) => [for (var i = 0; i < code.length; i += 4) code.substring(i, min(i + 4, code.length))];

// ---- The file ----
Json newHome({required String id, required String name, required String mine, required String other, required String since, required int now}) => {
  'home': 1, 'id': id, 'name': name, 'since': since,
  'people': {'a': {'name': mine, 'u': now}, 'b': {'name': other, 'u': now}},
  'own': <String, dynamic>{}, 'shared': <String, dynamic>{},
};

Uint8List lockHome(Json doc, LockKey key) => lockUp(utf8.encode(jsonEncode(doc)), key, words: homeWords);
bool isHomeFile(Uint8List b) => isLocked(b, words: homeWords);

/// What is in the file. Throws [WrongPassword] when the code is another one, and [NotABackup] when the file is damaged.
Json openHome(Uint8List b, LockKey key) {
  final Object? x;
  try {
    x = jsonDecode(utf8.decode(openWith(b, key, words: homeWords)));
  } on FormatException {
    throw const NotABackup();
  }
  return x is Map<String, dynamic> ? cleanHome(x) : throw const NotABackup();
}

final _day = RegExp(r'^20\d\d-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])$'), _month = RegExp(r'^20\d\d-(?:0[1-9]|1[0-2])$'), _newline = RegExp(r'[\x00-\x1f]+');
String _text(Object? v, [int most = 80]) {
  final s = v is String ? v.replaceAll(_newline, ' ').trim() : '';
  return s.length > most ? s.substring(0, most) : s;
}

int? _sum(Object? v) => v is int && v > 0 && v < 100000000000 ? v : null;

/// Only what this version knows, in the shape it expects. The other phone wrote it, so nothing in it is taken as it is.
Json cleanHome(Json x) {
  if (x['home'] is! int || _text(x['id']).isEmpty) throw const NotABackup();
  if (whole(x, 'home') != 1) throw const NewerHome();
  final own = map(x, 'own'), who = map(x, 'people'), shared = map(x, 'shared'), since = _text(x['since']);
  return {
    'home': 1,
    'id': _text(x['id']),
    'name': _text(x['name'], 40),
    'since': _month.hasMatch(since) ? since : '2026-01',
    'people': {for (final p in people) p: {'name': _text(map(who, p)?['name'], 30), 'u': whole(map(who, p), 'u')}},
    'own': {
      for (final p in people)
        if (map(own, p) case final o?)
          p: {
            'u': whole(o, 'u'),
            if (yes(o, 'left')) 'left': true,
            'pays': [
              for (final r in (list(o, 'pays') ?? const []).take(20000))
                if (r is List && r.length >= 6 && _day.hasMatch('${r[1]}') && _sum(r[3]) != null)
                  [_text(r[0], 24), r[1], _text(r[2]), r[3], _text(r[4], 60).isEmpty ? loose : _text(r[4], 60), people.contains(r[5]) ? r[5] : both],
            ],
            'moves': [
              for (final r in (list(o, 'moves') ?? const []).take(2000))
                if (r is List && r.length >= 4 && _day.hasMatch('${r[1]}') && _sum(r[2]) != null) [_text(r[0], 24), r[1], r[2], r[3] == true],
            ],
          },
    },
    'shared': {
      for (final e in (shared ?? const <String, dynamic>{}).entries.take(4000))
        if (e.key.length <= 80 && e.value is Map && jsonEncode(e.value).length < 1000) e.key: {'v': (e.value as Map)['v'], 'u': whole((e.value as Map).cast<String, dynamic>(), 'u'), 'by': '${(e.value as Map)['by']}' == 'b' ? 'b' : 'a'},
    },
  };
}

/// Two copies of the same home as one. Each part comes from the copy that has the newer one, whichever way round they are given.
Json mergeHome(Json a, Json b) {
  if (a['id'] != b['id']) throw const AnotherHome();
  Json newest(Json? x, Json? y) {
    final out = <String, dynamic>{...?x};
    for (final e in (y ?? const <String, dynamic>{}).entries) {
      final had = map(out, e.key), new_ = e.value as Json, d = whole(new_, 'u') - whole(had, 'u');
      if (had == null || d > 0 || d == 0 && jsonEncode(new_).compareTo(jsonEncode(had)) > 0) out[e.key] = new_;
    }
    return out;
  }

  return {...a, for (final k in const ['people', 'own', 'shared']) k: newest(map(a, k), map(b, k))};
}

bool sameHome(Json a, Json b) => jsonEncode(_inOrder(a)) == jsonEncode(_inOrder(b));
Object? _inOrder(Object? x) => x is Map ? {for (final k in x.keys.map((k) => '$k').toList()..sort()) k: _inOrder(x[k])} : x is List ? x.map(_inOrder).toList() : x;

/// The name of a payment in the file. What the app calls it can hold the bank, so that does not go out.
String awayId(String home, String id) => SHA256Digest().process(utf8.encode('$home|$id')).take(8).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Puts in what you share now. The same object when nothing changed.
Json withOwn(Json doc, String me, List<List<Object>> pays, List<List<Object>> moves, int now) {
  final had = map(map(doc, 'own'), me), next = <String, dynamic>{'u': max(now, whole(had, 'u') + 1), 'pays': pays, 'moves': moves};
  if (had != null && !yes(had, 'left') && jsonEncode(had['pays']) == jsonEncode(pays) && jsonEncode(had['moves']) == jsonEncode(moves)) return doc;
  return {...doc, 'own': {...?map(doc, 'own'), me: next}};
}

Json withShared(Json doc, String me, String key, Object? v, int now) => {
  ...doc,
  'shared': {...?map(doc, 'shared'), key: {'v': v, 'u': max(now, whole(map(map(doc, 'shared'), key), 'u') + 1), 'by': me}},
};

/// Takes out all that you put in, and your name.
Json withoutMe(Json doc, String me, int now) => {
  ...doc,
  'own': {...?map(doc, 'own'), me: {'u': max(now, whole(map(map(doc, 'own'), me), 'u') + 1), 'left': true, 'pays': const <dynamic>[], 'moves': const <dynamic>[]}},
};
