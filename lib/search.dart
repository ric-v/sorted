import 'book.dart';
import 'words.dart';

/// What was typed into search: words, and "over 5000", "under 200", "october", "oct 2025", "today", "last month".
class Search {
  Search._(this.words, this.when, this.least, this.most);
  factory Search(String text, String today) {
    var t = ' ${text.toLowerCase().replaceAll(RegExp('[₹,]'), '')} ', when = '', least = 0.0, most = double.infinity;
    double amount(Match m) => double.parse(m[1]!) * switch (m[2]) { 'k' => 1e3, 'l' => 1e5, _ => 1 } * 100;
    t = t.replaceFirstMapped(RegExp(r'\s(?:over|above|more than|>)\s*(\d+(?:\.\d+)?)(k|l)?(?=\s)'), (m) {
      least = amount(m);
      return ' ';
    });
    t = t.replaceFirstMapped(RegExp(r'\s(?:under|below|less than|<)\s*(\d+(?:\.\d+)?)(k|l)?(?=\s)'), (m) {
      most = amount(m);
      return ' ';
    });
    final now = today.substring(0, 7);
    t = t.replaceFirstMapped(RegExp(r'\s(today|yesterday|this month|last month)(?=\s)'), (m) {
      when = switch (m[1]) { 'today' => today, 'yesterday' => addDays(today, -1), 'this month' => now, _ => addMonth(now, -1) };
      return ' ';
    });
    if (when.isEmpty) {
      t = t.replaceAllMapped(RegExp(r'\s([a-z]{3,9})(?:\s+(20\d\d))?(?=\s)'), (m) {
        final i = monthNames.indexWhere((n) => n.toLowerCase() == m[1] || n.toLowerCase().substring(0, 3) == m[1]);
        if (i < 0 || when.isNotEmpty) return m[0]!;
        final month = '-${'${i + 1}'.padLeft(2, '0')}', year = m[2] ?? (now.substring(4).compareTo(month) >= 0 ? now.substring(0, 4) : '${int.parse(now.substring(0, 4)) - 1}');
        when = '$year$month';
        return ' ';
      });
    }
    return Search._([for (final w in t.split(RegExp(r'\s+'))) if (w.isNotEmpty) w], when, least, most);
  }
  final List<String> words;
  final String when;
  final double least, most;

  /// True when it asks for more than words, so that only payments can match.
  bool get special => when.isNotEmpty || least > 0 || most < double.infinity;
  bool fits(Entry e) => (when.isEmpty || e.day.startsWith(when)) && (least == 0 || e.paise > least) && e.paise < most && words.every(e.searchText.contains);
  bool hits(String s) => words.isNotEmpty && words.every(s.toLowerCase().contains);

  /// Matches the start of words, so that short searches do not bring up every page.
  bool starts(String s) => words.isNotEmpty && words.every((w) => ' ${s.toLowerCase()}'.contains(' $w'));
}
