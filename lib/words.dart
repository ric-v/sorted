import 'core/json.dart';

// Words for amounts and days, in Indian English.

String _grouped(int n) {
  final s = '$n', b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final left = s.length - i;
    if (i > 0 && (left == 3 || left > 3 && left.isOdd)) b.write(',');
    b.write(s[i]);
  }
  return '$b';
}

String number(int n) => _grouped(n);

/// Whole rupees. A minus shows only when it is not rounded away.
String r0(num paise) => '${paise < -49 ? '−' : ''}₹${_grouped((paise.abs() / 100).round())}';

/// Rupees with paise where there are any.
String rs(int paise, [String sign = '']) {
  final p = paise.abs(), rest = p % 100;
  return '${paise < 0 ? '−' : sign}₹${_grouped(p ~/ 100)}${rest == 0 ? '' : '.${two(rest)}'}';
}

/// Short amounts for charts: 950, 1.2k, 45k, 1.3L.
String k(num paise) {
  final v = paise / 100;
  return v >= 1e5
      ? '${(v / 1e5).toStringAsFixed(1)}L'
      : v >= 1e4
      ? '${(v / 1000).round()}k'
      : v >= 1000
      ? '${(v / 1000).toStringAsFixed(1)}k'
      : '${v.round()}';
}

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
List<String> get monthNames => _months;

int _y(String d) => int.parse(d.substring(0, 4));
int _m(String d) => int.parse(d.substring(5, 7));
int dayIn(String d) => int.parse(d.substring(8, 10));

/// 0 for Monday to 6 for Sunday.
int weekday(String d) => (dayNumber(d) + 3) % 7;

String monthName(String m) => _months[_m(m) - 1];
String mon3(String m) => monthName(m).substring(0, 3);
String mon1(String m) => monthName(m)[0];
String monthYear(String m) => '${monthName(m)} ${m.substring(0, 4)}';
String monYear(String m) => '${mon3(m)} ${m.substring(0, 4)}';
String dayMon(String d) => '${dayIn(d)} ${mon3(d)}';
String dayMonth(String d) => '${dayIn(d)} ${monthName(d)}';
String dayMonYear(String d) => '${dayMon(d)} ${_y(d)}';
String dayMonthYear(String d) => '${dayMonth(d)} ${_y(d)}';
String weekdayName(String d) => _days[weekday(d)];
String weekdayDay(String d) => '${weekdayName(d).substring(0, 3)}, ${dayMon(d)}';

String addDays(String d, int n) => dayOf(dayNumber(d) + n);
String addMonth(String m, int n) => addMonths('$m-01', n, 1).substring(0, 7);
int daysIn(String m) => dayNumber('${addMonth(m, 1)}-01') - dayNumber('$m-01');

String clock(int h, int m) => '${h % 12 == 0 ? 12 : h % 12}:${two(m)} ${h < 12 ? 'am' : 'pm'}';
String clockAt(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return clock(d.hour, d.minute);
}

/// When a bill is due, from the number of days left.
String whenDue(int n) => switch (n) {
  -1 => '1 day late',
  < 0 => '${-n} days late',
  0 => 'Today',
  1 => 'Tomorrow',
  _ => 'In $n days',
};

String dueText(int n) => n < 0 ? whenDue(n) : 'Due ${whenDue(n).toLowerCase()}';

String upper(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
/// 12.5 units, without zeros at the end.
String unitsText(num v) {
  final whole = v.truncate(), rest = (v - whole).abs();
  return '${_grouped(whole)}${rest < .0005 ? '' : rest.toStringAsFixed(3).substring(1).replaceFirst(RegExp(r'0+$'), '')}';
}

String many(int n, String one, [String? more]) => '$n ${n == 1 ? one : more ?? '${one}s'}';

/// The same as in pubspec.yaml, which a test checks.
const appVersion = '0.22.0';
