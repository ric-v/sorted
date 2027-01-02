import 'dart:async';
import 'dart:math';

import 'look.dart';
import 'pages/home.dart' show homeRing, todayRing;
import 'ui.dart';

/// The opening screen: a payment drops into the ring, gets its tick, and the ring grows into the one on the first page.
/// A tap goes straight in. While a finger rests on it, the logo leans towards the finger and waits.
class Hello extends StatefulWidget {
  const Hello({super.key, required this.load, required this.done});

  /// Loads the data while the logo stands still, so that nothing stutters. True when Home shows next.
  final Future<bool> Function() load;
  final VoidCallback done;
  @override
  State<Hello> createState() => _HelloState();
}

class _HelloState extends State<Hello> with TickerProviderStateMixin {
  late final play = AnimationController(vsync: this, duration: const Duration(milliseconds: 800)), lift = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  Offset lean = Offset.zero;
  bool ready = false, held = false, leaving = false;
  Rect? to;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final home = await widget.load();
    if (!mounted) return;
    ready = true;
    if (context.still || !home) return _leave(fast: true);
    await play.forward().orCancel.catchError((_) {});
    if (mounted && !held) _leave();
  }

  Future<void> _leave({bool fast = false}) async {
    if (leaving || !ready) return;
    leaving = true;
    final ring = (todayRing.currentContext ?? homeRing.currentContext)?.findRenderObject();
    if (!fast && ring is RenderBox && ring.attached) to = ring.localToGlobal(Offset.zero) & ring.size;
    if (!context.still) await lift.animateTo(1, duration: Duration(milliseconds: to == null ? 220 : 560)).orCancel.catchError((_) {});
    widget.done();
  }

  void _lean(Offset p) => setState(() => lean = (p - MediaQuery.sizeOf(context).center(Offset.zero)) * .07);
  void _release() {
    held = false;
    setState(() => lean = Offset.zero);
    if (ready) _leave(fast: play.isAnimating);
  }

  @override
  void dispose() {
    play.dispose();
    lift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        held = true;
        _lean(e.position);
      },
      onPointerMove: (e) => _lean(e.position),
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: TweenAnimationBuilder(
        tween: Tween(end: lean),
        duration: const Duration(milliseconds: 250),
        curve: soft,
        builder: (_, at, _) => AnimatedBuilder(animation: Listenable.merge([play, lift]), builder: (c, _) => CustomPaint(size: Size.infinite, painter: _Logo(play.value, lift.value, at, to, c.look))),
      ),
    ),
  );
}

class _Logo extends CustomPainter {
  _Logo(this.t, this.up, this.lean, this.to, this.look);
  final double t, up;
  final Offset lean;
  final Rect? to;
  final Look look;
  double _in(double a, double b, [Curve c = Curves.linear]) => c.transform(((t - a) / (b - a)).clamp(0, 1));
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = look.back.withValues(alpha: 1 - Curves.easeOut.transform(to == null ? up : ((up - .3) / .5).clamp(0, 1))));
    // The logo is drawn on a 108 grid with the ring's middle at 54, 56.
    final g = soft.transform(up), scale0 = (look.dark ? 288 : 240) / 108, start = size.center(Offset.zero) + lean + Offset(0, 2 * scale0);
    final scale = to == null ? scale0 * (1 + .12 * g) : scale0 + (to!.width / 2 / 26.5 - scale0) * g, middle = to == null ? start : Offset.lerp(start, to!.center, g)!;
    final shown = to == null ? 1 - g : 1 - ((up - .62) / .38).clamp(0.0, 1.0), small = 1 - (up / .25).clamp(0.0, 1.0);
    Color fade(Color c, [double a = 1]) => c.withValues(alpha: (a * shown).clamp(0, 1));
    canvas
      ..save()
      ..translate(middle.dx, middle.dy)
      ..scale(scale)
      ..translate(-54, -56);
    if (!look.dark) canvas.drawCircle(const Offset(54, 54), 36, Paint()..color = fade(const Color(0xFF12151C), small));
    final give = t < .55 ? 0.0 : 2.5 * sin(pi * _in(.55, 1, Curves.easeOut)), close = _in(.45, 1, soft);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawArc(Rect.fromCircle(center: Offset(54, 56 + give), radius: 23), (-48 - 42 * close) * pi / 180, (276 + 84 * close) * pi / 180, false, line..color = fade(const Color(0xFF7AA3DC))..strokeWidth = 7);
    final gone = _in(.56, .7);
    if (gone < 1) {
      final y = t < .24 ? -7 * _in(0, .24, Curves.easeOut) : -7 + 29 * _in(.24, .58, const Cubic(.5, 0, .9, .6));
      canvas.drawCircle(Offset(54, 33.5 + y), 5.5, Paint()..color = fade(const Color(0xFFD6B878), (1 - gone) * small));
    }
    final tick = Path()..addPolygon(const [Offset(45.5, 56.5), Offset(51.5, 62.5), Offset(63, 51)], false), part = t < .18 ? 1.0 : _in(.57, 1, Curves.easeOut), m = tick.computeMetrics().first;
    final shade = t < .18 ? 1 - _in(0, .18) : 1.0;
    if (part > 0) canvas.drawPath(m.extractPath(0, m.length * part), line..color = fade(const Color(0xFFF1F4FA), shade * small)..strokeWidth = 4.5);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Logo o) => o.t != t || o.up != up || o.lean != lean || o.look != look;
}
