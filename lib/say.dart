import 'dart:ui';

import 'device/device.dart';
import 'lang/hi.dart';

// The languages of the app. The code is written in English, and texts are looked up just before they show.
// For another language, add a file like lang/hi.dart and a line here. A text that is not in the file stays English.
const languages = <String, (String, Map<String, String>)>{
  'en': ('English', {}),
  'hi': ('हिन्दी', hindi),
};

String _now = 'en';
String get language => _now;
var _words = _Words(const {});

void speak(String code) {
  final c = languages.containsKey(code) ? code : 'en';
  if (c == _now) return;
  _now = c;
  _words = _Words(languages[c]!.$2);
}

/// Speaks the language that was chosen, or the one of the device.
Future<void> listen(Device d) async => speak(await d.note('language') ?? PlatformDispatcher.instance.locale.languageCode);

/// [text] in the language of the app. Names, notes and other things that people typed come back as they are.
String say(String text) => _now == 'en' ? text : _words.say(text);

class _Pattern {
  _Pattern(String en, this.to) {
    final parts = en.split(_gap), gaps = [for (final m in _gap.allMatches(en)) m[0]!];
    final b = StringBuffer('^');
    for (final (i, p) in parts.indexed) {
      b.write(RegExp.escape(p));
      if (i == gaps.length) break;
      // Two gaps in a row are read as one, and parted later.
      if (i > 0 && p.isEmpty) {
        pair = i - 1;
      } else {
        b.write(gaps[i] == '{n}' ? r'([₹−-]?\d[\d.,LkCr]*)' : '(.*?)');
      }
    }
    find = RegExp('$b\$', caseSensitive: false, dotAll: true);
    longest = parts.reduce((a, b) => b.length > a.length ? b : a).toLowerCase();
    weight = parts.join().replaceAll(RegExp('[^A-Za-z]'), '').length;
    places = gaps.length;
    // A name follows "Ask", and no shop is called that.
    exact = gaps.contains('{n}') || en.startsWith('Ask ');
  }
  static final _gap = RegExp(r'\{n?\}');
  final String to;
  late final RegExp find;
  late final String longest;
  late final int weight, places;

  /// Has a place where only a number fits, or is as sure in another way.
  late final bool exact;

  /// The first of two gaps with nothing between them. The second is often empty, or something like " from Asha".
  int? pair;
}

class _Words {
  _Words(Map<String, String> m) {
    for (final e in m.entries) {
      e.key.contains(_Pattern._gap) ? _patterns.add(_Pattern(e.key, e.value)) : _exact[e.key.toLowerCase()] = e.value;
    }
    // The most exact pattern first.
    _patterns.sort((a, b) => a.weight != b.weight ? b.weight - a.weight : a.places != b.places ? a.places - b.places : (a.exact ? 1 : 0) - (b.exact ? 1 : 0));
  }
  final _exact = <String, String>{};
  final _patterns = <_Pattern>[];
  final _seen = <String, String?>{};
  static final _letters = RegExp('[A-Za-z]{2}'), _spaces = RegExp(r'^(\s*)(.*?)(\s*)$', dotAll: true), _fill = RegExp(r'\{(\d?)\}');
  static final _date = RegExp(r'^(?:(Mon|Tue|Wed|Thu|Fri|Sat|Sun), )?(\d{1,2} )?(January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Oct|Nov|Dec)( \d{2,4})?$');

  String say(String s) {
    if (!_letters.hasMatch(s)) return s;
    if (_seen.length > 4000) _seen.clear();
    return _find(s) ?? s;
  }

  String? _find(String s) => _seen.containsKey(s) ? _seen[s] : _seen[s] = _look(s);

  /// Null when there is nothing for it.
  String? _look(String s) {
    final m = _spaces.firstMatch(s)!, t = m[2]!;
    if (t.isEmpty) return null;
    final r = _exact[t.toLowerCase()] ?? _day(t) ?? _pattern(t) ?? _pieces(t);
    return r == null ? null : '${m[1]}$r${m[3]}';
  }

  String? _day(String t) {
    final m = _date.firstMatch(t);
    return m == null ? null : '${m[1] == null ? '' : '${_exact['${m[1]}.'.toLowerCase()]}, '}${m[2] ?? ''}${_exact[m[3]!.toLowerCase()] ?? _exact['${m[3]}.'.toLowerCase()]}${m[4] ?? ''}';
  }

  String? _pattern(String t) {
    final low = t.toLowerCase();
    for (final p in _patterns) {
      if (!low.contains(p.longest)) continue;
      final m = p.find.firstMatch(t);
      if (m == null) continue;
      final got = [for (var i = 1; i <= m.groupCount; i++) m[i]!];
      if (p.pair case final at?) got.replaceRange(at, at + 1, _part(got[at]));
      final own = [for (final g in got) _letters.hasMatch(g) ? _find(g) : g];
      // A short one such as "{} of {}" is also in many names, so it needs parts that the app knows.
      if (p.weight < 4 && !p.exact && own.contains(null)) continue;
      var next = 0;
      return p.to.replaceAllMapped(_fill, (f) {
        final i = f[1]!.isEmpty ? next++ : int.parse(f[1]!) - 1;
        return own[i] ?? got[i];
      });
    }
    return null;
  }

  /// Parts a text in two where the app knows both. The first is as long as it can be.
  List<String> _part(String s) {
    bool known(String x) => !_letters.hasMatch(x) || _find(x) != null;
    if (known(s)) return [s, ''];
    for (final m in RegExp(r'[ ,]').allMatches(s).toList().reversed) {
      final a = s.substring(0, m.start), b = s.substring(m.start);
      if (a.isNotEmpty && known(a) && known(b)) return [a, b];
    }
    return [s, ''];
  }

  /// Several texts in one, such as "3 Dec · Groceries".
  String? _pieces(String t) {
    for (final by in const [' · ', '. ', ': ', ', ']) {
      if (!t.contains(by)) continue;
      final parts = t.split(by), own = [for (final p in parts) _letters.hasMatch(p) ? _find(p) : p];
      if (!parts.indexed.any((x) => own[x.$1] != null && own[x.$1] != x.$2)) continue;
      return [for (final (i, p) in parts.indexed) own[i] ?? p].join(by);
    }
    return null;
  }
}
