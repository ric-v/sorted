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
  call('M6 4h4l1.500 4-2 1.500a10 10 0 0 0 5 5l1.500-2 4 1.500v4a2 2 0 0 1-2 2A15 15 0 0 1 4 6a2 2 0 0 1 2-2z'),
  meter('M5 18a9 9 0 1 1 14 0M12 14l4-5'),
  car('M4 16v-4l2-5h12l2 5v4zM4 16v2M20 16v2M7.500 13h.01M16.500 13h.01'),
  pen('M4 20l1-4L16 5l3 3L8 19zM14 7l3 3'),
  cloud('M7 18a4 4 0 0 1 0-8 5.500 5.500 0 0 1 10.600 1.300A3.400 3.400 0 0 1 17 18z'),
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
  paw('M12 12c-3 0-5 3-5 5.500S9 21 12 20s5 0 5-2.500S15 12 12 12zM3 10.500a1.500 1.500 0 1 0 3 0 1.500 1.500 0 1 0-3 0zM7 6a1.500 1.500 0 1 0 3 0 1.500 1.500 0 1 0-3 0zM14 6a1.500 1.500 0 1 0 3 0 1.500 1.500 0 1 0-3 0zM18 10.500a1.500 1.500 0 1 0 3 0 1.500 1.500 0 1 0-3 0z'),
  gift('M4 8h16v4H4zM5 12v9h14v-9M12 8v13M12 8C10 2 4 4 7 8M12 8c2-6 8-4 5 0'),
  book('M4 20V5a2 2 0 0 1 2-2h14v15H6a2 2 0 0 0-2 2zM4 20a1 1 0 0 0 1 1h15v-3'),
  cap('M12 5 2 10l10 5 10-5zM6 12v5c3 3 9 3 12 0v-5M22 10v6'),
  gym('M7 7v10M4 9v6M17 7v10M20 9v6M7 12h10'),
  music('M9 18V5l11-2v13M9 18a2.500 2.500 0 1 1-5 0 2.500 2.500 0 0 1 5 0zM20 16a2.500 2.500 0 1 1-5 0 2.500 2.500 0 0 1 5 0z'),
  game('M7 7h10a5 5 0 0 1 5 5v2a4 4 0 0 1-7 2.500H9A4 4 0 0 1 2 14v-2a5 5 0 0 1 5-5zM8 10v4M6 12h4M15 11h.01M17.500 13h.01'),
  film('M4 4h16v16H4zM8 4v16M16 4v16M4 9h4M4 15h4M16 9h4M16 15h4'),
  phone('M7 2h10v20H7zM11 18h2'),
  laptop('M5 5h14v10H5zM2 19h20'),
  tool('M20 7l-3 3-3-3 3-3a5 5 0 0 0-6.500 6.500L4 17a2 2 0 0 0 3 3l6.500-6.500A5 5 0 0 0 20 7z'),
  cut('M6 4a2.500 2.500 0 1 0 0 5 2.500 2.500 0 0 0 0-5zM6 15a2.500 2.500 0 1 0 0 5 2.500 2.500 0 0 0 0-5zM8 8l12 11M8 16 20 5'),
  drop('M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z'),
  bolt('M13 2 5 14h6l-1 8 8-12h-6z'),
  fuel('M5 21V5a2 2 0 0 1 2-2h5a2 2 0 0 1 2 2v16M3 21h13M5 10h9M14 13h2a1 1 0 0 1 1 1v3a1.500 1.500 0 0 0 3 0V9l-3-3'),
  bus('M5 4h14v13H5zM5 11h14M8 17v3M16 17v3M8 14h.01M16 14h.01'),
  cab('M4 16v-4l2-5h12l2 5v4zM4 16v2M20 16v2M7.500 13h.01M16.500 13h.01M10 7V4h4v3'),
  bike('M6 13a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM18 13a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM6 17l3-8h6l3 8M9 9l4 8 2-8-1-4h-2M7 9h3'),
  cup('M4 8h13v7a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5zM17 10h1a3 3 0 0 1 0 6h-1M8 3v2M12 3v2'),
  shirt('M8 4 2 8l3 4 2-1v9h10v-9l2 1 3-4-6-4a4 4 0 0 1-8 0z'),
  pill('M5 12l7-7a5 5 0 0 1 7 7l-7 7a5 5 0 0 1-7-7zM8.500 8.500l7 7'),
  bed('M3 5v15M3 16h18M21 20v-6a3 3 0 0 0-3-3H3M7 8h.01'),
  leaf('M6 18C4 10 10 4 20 4c0 10-5 17-14 14zM4 21c2-5 5-8 9-10'),
  prize('M8 3h8v7a4 4 0 0 1-8 0zM8 5H4v2a3 3 0 0 0 4 3M16 5h4v2a3 3 0 0 1-4 3M12 14v6M8 21h8'),
  work('M3 8h18v12H3zM9 8V5h6v3M3 13h18'),
  cake('M4 20h16v-8H4zM4 16c3 2 5-2 8 0s5-2 8 0M12 12V8M12 5h.01'),
  pram('M4 11h15a7.500 7.500 0 0 1-15 0zM4 11a7 7 0 0 1 7-7v7M19 11l2-4M8 21h.01M15 21h.01'),
  lamp('M4 13h16c0 4-3 7-8 7s-8-3-8-7zM12 3c3 3 3 5 0 7-3-2-3-4 0-7z'),
  globe('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM3 12h18M12 3c4 5 4 13 0 18M12 3c-4 5-4 13 0 18'),
  aup('M12 19V5M6 11l6-6 6 6'),
  adown('M12 5v14M6 13l6 6 6-6'),
  cal('M4 6h16v14H4zM4 10.500h16M8 3v4M16 3v4'),
  doc('M6 3h8l4 4v14H6zM14 3v4h4M9 12h6M9 16h6'),
  lock('M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3'),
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
