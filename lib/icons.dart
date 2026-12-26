import 'dart:ui';

import 'package:path_parsing/path_parsing.dart';

/// The icons, as line drawings on a 24 by 24 grid.
enum Ico {
  target('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 12h.01'),
  wallet('M3 7a2 2 0 0 1 2-2h13v4M3 7v10a2 2 0 0 0 2 2h15V9H5a2 2 0 0 1-2-2zM16 14h.01'),
  home('M4 13h6V4H4zM14 20h6v-9h-6zM4 20h6v-3H4zM14 7h6V4h-6z'),
  list('M9 6h12M9 12h12M9 18h12M4 6h.01M4 12h.01M4 18h.01'),
  plus('M12 5v14M5 12h14'),
  alert('M12 9v4M12 17h.01M10.3 4 2.6 17.5A2 2 0 0 0 4.3 20.500h15.400a2 2 0 0 0 1.700-3L13.700 4a2 2 0 0 0-3.400 0z'),
  gear('M4 7h10M18 7h2M4 17h2M10 17h10M16 5v4M8 15v4'),
  sun('M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 2v2M12 20v2M4 12H2M22 12h-2M5 5l1.500 1.500M17.500 17.500 19 19M19 5l-1.500 1.500M6.500 17.500 5 19'),
  search('M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20 20l-4-4'),
  left('M15 6l-6 6 6 6'),
  right('M9 6l6 6-6 6'),
  x('M6 6l12 12M18 6 6 18'),
  up('M7 17 17 7M9 7h8v8'),
  down('M7 7l10 10M17 9v8H9'),
  ok('M5 12.500l4.500 4.500L19 7.500'),
  food('M6 3v8M4 3v5a2 2 0 0 0 4 0V3M6 11v10M17 3c-2 1-3 4-3 7h3zM17 10v11'),
  bag('M5 8h14l1 13H4zM9 11V7a3 3 0 0 1 6 0v4'),
  cart('M3 4h2l2.500 11h10L20 7H6M9 20h.01M16 20h.01'),
  dots('M4.4 12a.6.6 0 1 0 1.2 0 .6.6 0 1 0-1.2 0zM11.4 12a.6.6 0 1 0 1.2 0 .6.6 0 1 0-1.2 0zM18.4 12a.6.6 0 1 0 1.2 0 .6.6 0 1 0-1.2 0z'),
  key('M4 11 12 4l8 7v9H4zM10 20v-5h4v5'),
  car('M4 16v-4l2-5h12l2 5v4zM4 16v2M20 16v2M7.500 13h.01M16.500 13h.01'),
  shield('M12 3l8 3v6c0 5-3.500 8-8 9-4.500-1-8-4-8-9V6z'),
  wifi('M3 9a14 14 0 0 1 18 0M6.500 12.500a9 9 0 0 1 11 0M10 16a3.500 3.500 0 0 1 4 0M12 19h.01'),
  plane('M3 13l18-9-6 17-3-7z'),
  heart('M12 20S4 15 4 9a4 4 0 0 1 8-1.500A4 4 0 0 1 20 9c0 6-8 11-8 11z'),
  star('M12 4l2.400 5 5.600.7-4.100 3.800 1.100 5.500-5-2.800L7 19l1.100-5.500L4 9.700 9.600 9z'),
  msg('M4 5h16v11H9l-5 4z'),
  cam('M4 8h3l2-3h6l2 3h3v11H4zM12 10a3 3 0 1 0 0 6 3 3 0 0 0 0-6z'),
  tag('M4 4h8l8 8-8 8-8-8zM8 8h.01'),
  split('M8 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM3 19a5 5 0 0 1 10 0M16 11a2.500 2.500 0 1 0 0-5M16 14a5 5 0 0 1 5 5'),
  bell('M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 21h4'),
  aup('M12 19V5M6 11l6-6 6 6'),
  adown('M12 5v14M6 13l6 6 6-6'),
  swap('M4 9h14l-3-3M20 15H6l3 3');

  const Ico(this.data);
  final String data;
  static final _paths = <Ico, Path>{};
  Path get path => _paths[this] ??= svgPath(data);
}

Path svgPath(String data) {
  final p = _Builder();
  writeSvgPathDataToPath(data, p);
  return p.path;
}

class _Builder extends PathProxy {
  final path = Path();
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) => path.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void close() => path.close();
}
