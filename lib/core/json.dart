import 'dart:convert';

/// Small helpers for reading loosely typed JSON, and for days and money.
typedef Json = Map<String, dynamic>;

const dayMs = 86400000;

String str(Json? m, String k, [String or = '']) {
  final v = m?[k];
  return v == null ? or : '$v';
}

int whole(Json? m, String k, [int or = 0]) {
  final v = m?[k];
  return v is num ? v.toInt() : or;
}

double real(Json? m, String k, [double or = 0]) {
  final v = m?[k];
  return v is num ? v.toDouble() : or;
}

bool yes(Json? m, String k) => m?[k] == true;
Json? map(Json? m, String k) => m?[k] is Map ? m![k] as Json : null;
List? list(Json? m, String k) => m?[k] is List ? m![k] as List : null;

/// Changes the value of a key, or removes the key when the text is empty.
void setOrDrop(Json m, String k, String v) => v.isEmpty ? m.remove(k) : m[k] = v;

Json copyOf(Json m) => jsonDecode(jsonEncode(m)) as Json;

/// Halves go up, also below zero, so that every platform rounds money the same way.
int roundUp(double v) => (v + 0.5).floor();

/// Whole numbers are written without ".0", so that saving a file does not change numbers that stayed the same.
num plain(double v) => v == v.truncateToDouble() && v.abs() < 1e15 ? v.toInt() : v;
num rupeesOf(int paise) => plain(paise / 100);

/// A sort that keeps the order of equal items. List.sort does not promise that.
List<T> sorted<T>(Iterable<T> items, int Function(T, T) by) {
  final l = items.indexed.toList()
    ..sort((a, b) {
      final c = by(a.$2, b.$2);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final x in l) x.$2];
}

String two(int n) => n.toString().padLeft(2, '0');
String _day(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';

/// The day, yyyy-MM-dd, and the time, HH:mm, that the clock here shows.
String dayAt(int ms) => _day(DateTime.fromMillisecondsSinceEpoch(ms));
String timeAt(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${two(d.hour)}:${two(d.minute)}';
}

final _dayShape = RegExp(r'^(\d{4})-(\d\d?)-(\d\d?)');

/// Days since 1970 for a day, and back.
int dayNumber(String day) {
  final m = _dayShape.firstMatch(day);
  if (m == null) throw const FormatException('date');
  return DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!)).millisecondsSinceEpoch ~/ dayMs;
}

String dayOf(int number) => _day(DateTime.fromMillisecondsSinceEpoch(number * dayMs, isUtc: true));
int daysBetween(String a, String b) => dayNumber(a) - dayNumber(b);

/// The same day n months later, or the last day of a shorter month.
String addMonths(String day, int n, int dayOfMonth) {
  final x = int.parse(day.substring(0, 4)) * 12 + int.parse(day.substring(5, 7)) - 1 + n, y = x ~/ 12, m = x % 12 + 1;
  final last = DateTime.utc(y, m + 1, 0).day;
  return _day(DateTime.utc(y, m, dayOfMonth < last ? dayOfMonth : last));
}

/// An updated_at time in milliseconds, or 0 when there is none.
int stamp(String s) => s.isEmpty ? 0 : (DateTime.tryParse(s.replaceFirst(RegExp(r'\.\d+'), ''))?.millisecondsSinceEpoch ?? 0);
String iso(int ms) => '${DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String().substring(0, 19)}+00:00';

/// Rupees with Indian grouping, such as ₹1,23,456.
String rupees(int paise) {
  final n = roundUp(paise / 100), s = n.abs().toString(), b = StringBuffer(n < 0 ? '₹-' : '₹');
  for (var i = 0; i < s.length; i++) {
    final left = s.length - i;
    if (i > 0 && (left == 3 || left > 3 && left.isOdd)) b.write(',');
    b.write(s[i]);
  }
  return '$b';
}
