import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'look.dart';
import 'say.dart';
import 'words.dart';

// The pieces that every page is made of.

class Txt extends StatelessWidget {
  const Txt(this.text, {super.key, this.size = 16, this.weight = 400, this.color, this.height = 1.5, this.spacing = 0, this.lines, this.align});
  const Txt.quiet(this.text, {super.key, this.size = 14, this.weight = 400, this.height = 1.5, this.lines, this.align}) : color = _quiet, spacing = 0;
  final String text;
  final double size, weight, height, spacing;
  final Color? color;
  final int? lines;
  final TextAlign? align;
  static const _quiet = Color(0x00000001);
  @override
  Widget build(BuildContext context) => Text(
    say(text),
    maxLines: lines,
    overflow: lines == null ? null : TextOverflow.ellipsis,
    textAlign: align,
    style: type(size, weight: weight, color: color == _quiet ? context.look.quiet : color ?? context.look.text, height: height, spacing: spacing),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.size = 28, this.align});
  final TextAlign? align;
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(header: true, child: Txt(text, size: size, weight: size > 24 ? 650 : 600, height: 1.2, spacing: -.02, align: align));
}

class Big extends StatelessWidget {
  const Big(this.paise, {super.key, this.color, this.count = false});
  final num paise;
  final Color? color;

  /// Counts up to the amount when it first shows.
  final bool count;
  @override
  Widget build(BuildContext context) {
    Widget text(num v) => FittedBox(fit: BoxFit.scaleDown, child: Txt(r0(v), size: 42, weight: 600, height: 1.15, spacing: -.035, color: color));
    if (!count || context.still) return text(paise);
    return TweenAnimationBuilder(tween: Tween(begin: 0.0, end: paise.toDouble()), duration: const Duration(milliseconds: 600), curve: Curves.easeOutCubic, builder: (_, v, _) => text(v));
  }
}

class Sign extends StatelessWidget {
  const Sign(this.icon, {super.key, this.size = 20, this.color});
  final Ico icon;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _SignPainter(icon, color ?? context.look.text));
}

class _SignPainter extends CustomPainter {
  _SignPainter(this.icon, this.color);
  final Ico icon;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      icon.path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SignPainter o) => o.icon != icon || o.color != color;
}

/// A tinted circle with an icon or a letter.
class Badge extends StatelessWidget {
  const Badge(this.icon, this.color, {super.key, this.letter, this.size = 42, this.filled = false});
  final Ico? icon;
  final String? letter;
  final Color color;
  final double size;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final on = filled ? context.look.panel : color;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: filled ? color : color.withValues(alpha: .13)),
      child: icon != null ? Sign(icon!, color: on) : Txt(letter ?? '', weight: 550, color: on),
    );
  }
}

/// A flat, rounded surface.
class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.right, this.pad = false, this.top = 16, required this.child});
  final String? title;
  final Widget? right, child;
  final bool pad;
  final double top;
  @override
  Widget build(BuildContext context) {
    final l = context.look, inSheet = InSheet.of(context), body = pad ? Padding(padding: EdgeInsets.fromLTRB(16, title == null ? 12 : 4, 16, 16), child: child) : child;
    return Container(
      margin: EdgeInsets.only(top: top),
      width: double.infinity,
      decoration: BoxDecoration(color: inSheet ? l.lift.withValues(alpha: .55) : l.panel, borderRadius: BorderRadius.circular(20), boxShadow: l.dark || inSheet ? null : const [BoxShadow(color: Color(0x0D39455F), blurRadius: 2, offset: Offset(0, 1))]),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: title == null
            ? body
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    constraints: const BoxConstraints(minHeight: 50),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Row(children: [Expanded(child: Txt(title!, size: 15, weight: 500, color: l.quiet)), ?right]),
                  ),
                  ?body,
                ],
              ),
      ),
    );
  }
}

/// Tells the parts inside a sheet that they sit on a lighter surface.
class InSheet extends InheritedWidget {
  const InSheet({super.key, required super.child});
  static bool of(BuildContext c) => c.getInheritedWidgetOfExactType<InSheet>() != null;
  @override
  bool updateShouldNotify(InSheet o) => false;
}

class Label extends StatelessWidget {
  const Label(this.text, {super.key, this.right});
  final String text;
  final String? right;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Txt.quiet(text, weight: 500), if (right != null) Txt.quiet(right!, weight: 500)]),
  );
}

/// Shrinks a little while it is pressed.
class Press extends StatefulWidget {
  const Press({super.key, required this.onTap, required this.child, this.scale = .965, this.label, this.firm, this.selected, this.toggled, this.radius = 14});
  final VoidCallback? onTap;
  final Widget child;
  final double scale, radius;
  final String? label;

  /// A touch felt under the finger: true for a firm one, false for a light one, null for none.
  final bool? firm;
  final bool? selected, toggled;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool down = false, focus = false;
  void _tap() {
    if (widget.firm != null) widget.firm! ? HapticFeedback.lightImpact() : HapticFeedback.selectionClick();
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: widget.toggled == null,
    selected: widget.selected,
    toggled: widget.toggled,
    enabled: widget.onTap != null,
    label: widget.label == null ? null : say(widget.label!),
    excludeSemantics: widget.label != null,
    onTap: widget.onTap == null ? null : _tap,
    child: FocusableActionDetector(
      enabled: widget.onTap != null,
      mouseCursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onShowFocusHighlight: (v) => setState(() => focus = v),
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _tap())},
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: widget.onTap == null ? null : _tap,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => down = true),
        onTapUp: (_) => setState(() => down = false),
        onTapCancel: () => setState(() => down = false),
        child: AnimatedScale(
          scale: down && !context.still ? widget.scale : 1,
          duration: const Duration(milliseconds: 160),
          curve: soft,
          child: AnimatedOpacity(
            opacity: down ? .75 : 1,
            duration: const Duration(milliseconds: 120),
            child: DecoratedBox(position: DecorationPosition.foreground, decoration: BoxDecoration(borderRadius: BorderRadius.circular(widget.radius), border: focus ? Border.all(color: context.look.primary, width: 2) : null), child: widget.child),
          ),
        ),
      ),
    ),
  );
}

class Btn extends StatelessWidget {
  const Btn(this.text, this.onTap, {super.key, this.primary = false, this.icon, this.wide = false, this.small = false});
  final String text;
  final VoidCallback? onTap;
  final bool primary, wide, small;
  final Ico? icon;
  @override
  Widget build(BuildContext context) {
    final l = context.look, c = primary ? Colors.white : l.text;
    return Press(
      onTap: onTap,
      firm: primary ? true : null,
      child: Container(
        constraints: BoxConstraints(minHeight: small ? 42 : 48, minWidth: wide ? double.infinity : 0),
        padding: EdgeInsets.symmetric(horizontal: small ? 12 : 17),
        decoration: BoxDecoration(color: primary ? l.button : InSheet.of(context) ? l.back.withValues(alpha: l.dark ? .55 : .9) : l.lift, borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [if (icon != null) ...[Sign(icon!, color: c), const SizedBox(width: 7)], Flexible(child: Txt(text, weight: 550, color: c, lines: 1, size: small ? 14.5 : 16))]),
      ),
    );
  }
}

/// Two buttons next to each other.
class Two extends StatelessWidget {
  const Two(this.a, this.b, {super.key, this.top = 16});
  final Widget a, b;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.only(top: top), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]));
}

class Link extends StatelessWidget {
  const Link(this.text, this.onTap, {super.key, this.middle = false, this.back = false});
  final String text;
  final VoidCallback onTap;
  final bool middle, back;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final b = Press(onTap: onTap, scale: 1, child: Container(constraints: const BoxConstraints(minHeight: 46), padding: EdgeInsets.symmetric(horizontal: middle ? 16 : 2), child: Row(mainAxisSize: MainAxisSize.min, children: [if (back) Sign(Ico.left, size: 16, color: l.link), if (back) const SizedBox(width: 4), Flexible(child: Txt(text, size: 15, weight: 550, color: l.link))])));
    return middle ? Center(child: Padding(padding: const EdgeInsets.only(top: 16), child: b)) : b;
  }
}

/// A round button that shows only an icon.
class Key2 extends StatelessWidget {
  const Key2(this.icon, this.label, this.onTap, {super.key, this.plain = true, this.dot = false, this.on = false});
  final Ico icon;
  final String label;
  final VoidCallback? onTap;
  final bool plain, dot, on;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return Press(
      onTap: onTap,
      label: label,
      scale: .9,
      firm: false,
      child: Opacity(
        opacity: onTap == null ? .25 : 1,
        child: Container(
          width: 46,
          height: 46,
          decoration: plain ? null : BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(14)),
          child: Stack(alignment: Alignment.center, children: [Sign(icon, color: on ? l.primary : plain ? l.quiet : l.text), if (dot) Positioned(top: 10, right: 10, child: Dot(l.warn, size: 8))]),
        ),
      ),
    );
  }
}

class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 9});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class Pill extends StatelessWidget {
  const Pill(this.text, this.onTap, {super.key, this.on = false, this.icon, this.trail, this.lead});
  final String text;
  final VoidCallback? onTap;
  final bool on;
  final Ico? icon, trail;
  final Widget? lead;
  @override
  Widget build(BuildContext context) {
    final l = context.look, c = on ? Colors.white : l.text;
    return Press(
      onTap: onTap,
      firm: false,
      selected: on,
      radius: 22,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 44,
        padding: EdgeInsets.only(left: lead == null ? 15 : 9, right: 15),
        decoration: BoxDecoration(color: on ? l.button : l.lift, borderRadius: BorderRadius.circular(22)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [if (lead != null) ...[lead!, const SizedBox(width: 9)], if (icon != null) ...[Sign(icon!, size: 16, color: c), const SizedBox(width: 7)], Flexible(child: Txt(text, size: 15, weight: 500, color: c, lines: 1)), if (trail != null) ...[const SizedBox(width: 7), Sign(trail!, size: 16, color: c)]]),
      ),
    );
  }
}

/// A row of pills that wraps, or that scrolls sideways when [scroll] is set.
class Pills extends StatelessWidget {
  const Pills(this.children, {super.key, this.top = 11, this.scroll = false});
  final List<Widget> children;
  final double top;
  final bool scroll;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: scroll ? SizedBox(height: 44, child: ListView.separated(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, itemCount: children.length, separatorBuilder: (_, _) => const SizedBox(width: 8), itemBuilder: (_, i) => children[i])) : Wrap(spacing: 8, runSpacing: 8, children: children),
  );
}

/// One line in a list: a picture, a name with a detail, and an amount.
class Line extends StatelessWidget {
  const Line({super.key, required this.lead, required this.title, this.detail = '', this.value = '', this.onTap, this.valueColor, this.detailColor, this.arrow = true, this.wrap = false});
  final Widget lead;
  final String title, detail, value;
  final VoidCallback? onTap;
  final Color? valueColor, detailColor;
  final bool arrow, wrap;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            SizedBox(width: 42, child: Center(child: lead)),
            const SizedBox(width: 13),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title, weight: 550, height: 1.35, lines: wrap ? null : 1), if (detail.isNotEmpty) Txt(detail, size: 14, color: detailColor ?? l.quiet, lines: wrap ? null : 1)]),
            ),
            const SizedBox(width: 13),
            if (value.isNotEmpty) Txt(value, weight: 550, color: valueColor) else if (arrow && onTap != null) Sign(Ico.right, size: 16, color: l.quiet),
          ],
        ),
      ),
    );
  }
}

/// A name and its value, with a thin rule above all but the first.
class Fact extends StatelessWidget {
  const Fact(this.name, this.value, {super.key, this.detail = '', this.color, this.action, this.lead});
  final String name, value, detail;
  final Color? color;
  final Widget? action, lead;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 50),
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(children: [if (lead != null) ...[lead!, const SizedBox(width: 12)], Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(name, weight: 450), if (detail.isNotEmpty) Txt.quiet(detail)])), const SizedBox(width: 10), Txt(value, color: color), if (action != null) ...[const SizedBox(width: 10), action!]]),
  );
}

class Facts extends StatelessWidget {
  const Facts(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, c) in children.indexed) ...[if (i > 0) Divider(height: 1, thickness: 1, color: context.look.rule), c]]);
}

/// Small boxes with one figure each.
class Wells extends StatelessWidget {
  const Wells(this.items, {super.key, this.top = 14});
  final List<(String, String, Color?)> items;
  final double top;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (name, value, color)) in items.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(color: l.lift.withValues(alpha: .6), borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // One long word gets a little smaller instead of breaking in the middle.
                    if (name.contains(' ')) Txt.quiet(name, size: 13) else FittedBox(fit: BoxFit.scaleDown, child: Txt.quiet(name, size: 13)),
                    FittedBox(fit: BoxFit.scaleDown, child: Txt(value, size: 16.5, weight: 600, color: color)),
                  ]),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A section that opens on tap. It stays open when the page is drawn again.
class Fold extends StatefulWidget {
  const Fold(this.title, this.children, {super.key, this.right, this.pad = true, this.rightColor});
  final String title;
  final String? right;
  final Color? rightColor;
  final List<Widget> children;
  final bool pad;
  static final open = <String>{};
  @override
  State<Fold> createState() => _FoldState();
}

class _FoldState extends State<Fold> {
  @override
  Widget build(BuildContext context) {
    final open = Fold.open.contains(widget.title), l = context.look;
    return Panel(
      top: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => open ? Fold.open.remove(widget.title) : Fold.open.add(widget.title));
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 58),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [Expanded(child: Txt(widget.title, weight: 500)), if (widget.right != null) Txt(widget.right!, size: 14, color: widget.rightColor ?? l.quiet), const SizedBox(width: 10), AnimatedRotation(turns: open ? .25 : 0, duration: const Duration(milliseconds: 200), child: Sign(Ico.right, size: 16, color: l.quiet))]),
              ),
            ),
          ),
          Unfold(open: open, child: Padding(padding: widget.pad ? const EdgeInsets.fromLTRB(16, 2, 16, 16) : EdgeInsets.zero, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children))),
        ],
      ),
    );
  }
}

class Unfold extends StatelessWidget {
  const Unfold({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSize(duration: Duration(milliseconds: context.still ? 0 : 280), curve: soft, alignment: Alignment.topCenter, child: open ? child : const SizedBox(width: double.infinity)),
  );
}

/// A short remark. A longer one waits behind a short line.
class Note extends StatefulWidget {
  const Note(this.text, {super.key, this.line, this.inset = 0});
  final String text;
  final String? line;
  final double inset;
  @override
  State<Note> createState() => _NoteState();
}

class _NoteState extends State<Note> {
  bool open = false;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    if (widget.text.length < 75 && widget.line == null) return Padding(padding: EdgeInsets.fromLTRB(widget.inset, 10, widget.inset, 0), child: Txt.quiet(widget.text));
    return Padding(
      padding: EdgeInsets.fromLTRB(widget.inset, 10, widget.inset, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Press(
            onTap: () => setState(() => open = !open),
            scale: 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 32),
              alignment: Alignment.centerLeft,
              child: Text(say(widget.line ?? 'About these figures'), style: type(14, color: l.quiet).copyWith(decoration: TextDecoration.underline, decorationColor: l.quiet.withValues(alpha: .4))),
            ),
          ),
          Unfold(open: open, child: Txt.quiet(widget.text)),
        ],
      ),
    );
  }
}

class Nothing extends StatelessWidget {
  const Nothing(this.icon, this.title, this.text, {super.key});
  final Ico icon;
  final String title, text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
    child: Column(children: [Badge(icon, context.look.primary, size: 48), const SizedBox(height: 12), Txt(title, weight: 550, align: TextAlign.center), if (text.isNotEmpty) Txt.quiet(text, size: 16, align: TextAlign.center)]),
  );
}

// ---- Drawings ----

/// A drawing that grows once when it first shows.
class Grow extends StatelessWidget {
  const Grow({super.key, this.ms = 650, required this.builder});
  final int ms;
  final Widget Function(double t) builder;
  @override
  Widget build(BuildContext context) => context.still ? builder(1) : TweenAnimationBuilder(tween: Tween(begin: 0.0, end: 1.0), duration: Duration(milliseconds: ms), curve: soft, builder: (_, t, _) => builder(t));
}

/// Parts of a whole around a circle, each from 0 to 1. What is left of the circle stays quiet.
class Ring extends StatelessWidget {
  const Ring(this.parts, {super.key, required this.size, required this.width, this.child});
  final List<(Color, double)> parts;
  final double size, width;
  final Widget? child;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Grow(ms: 700, builder: (t) => CustomPaint(painter: _RingPainter(parts, width / 200 * size, context.look.lift, t), child: Center(child: child))),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.parts, this.width, this.rest, this.t);
  final List<(Color, double)> parts;
  final double width, t;
  final Color rest;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.width - width) / 2), p = Paint()..style = PaintingStyle.stroke..strokeWidth = width;
    canvas.drawOval(r, p..color = rest);
    final shown = parts.where((x) => x.$2 > .004).toList(), gap = shown.length > 1 ? .022 : 0.0;
    var at = 0.0;
    for (final (color, v) in shown) {
      canvas.drawArc(r, -pi / 2 + at * 2 * pi, max(.01, v * 2 * pi - gap) * t, false, p..color = color);
      at += v;
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.t != t || o.parts != parts || o.rest != rest;
}

class Mini extends StatelessWidget {
  const Mini(this.share, {super.key, this.color});
  final double share;
  final Color? color;
  @override
  Widget build(BuildContext context) => Ring([(color ?? context.look.primary, share.isNaN ? 0 : share.clamp(0, 1))], size: 42, width: 16);
}

/// A bar split into parts, with the largest named below.
class Strip extends StatelessWidget {
  const Strip(this.parts, {super.key, this.names = 5});
  final List<(String, Color, num)> parts;
  final int names;
  @override
  Widget build(BuildContext context) {
    final l = [for (final p in parts) if (p.$3 > 0) p], t = l.fold<num>(0, (a, p) => a + p.$3);
    if (l.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Grow(
          ms: 600,
          builder: (g) => ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 12,
              width: double.infinity,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: g,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, p) in l.indexed) ...[
                      if (i > 0) const SizedBox(width: 3),
                      Expanded(flex: max(8, (p.$3 / t * 1000).round()), child: DecoratedBox(decoration: BoxDecoration(color: p.$2, borderRadius: BorderRadius.circular(3)))),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 16, runSpacing: 6, children: [for (final p in l.take(names)) Legend(p.$1, p.$2, '${(p.$3 / t * 100).round()}%')]),
      ],
    );
  }
}

class Legend extends StatelessWidget {
  const Legend(this.name, this.color, this.value, {super.key});
  final String name, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [Dot(color), const SizedBox(width: 7), Flexible(child: Txt.quiet(name, lines: 1)), const SizedBox(width: 7), Txt(value, size: 14, weight: 550)]);
}

/// How much of a limit is used, with a mark for today.
class Meter extends StatelessWidget {
  const Meter(this.share, {super.key, this.color, this.mark, this.height = 10, this.top = 14});
  final double share, height, top;
  final double? mark;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final l = context.look, v = share.isNaN ? 0.0 : share.clamp(0.0, 1.0);
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (_, c) => Stack(
            clipBehavior: Clip.none,
            children: [
              DecoratedBox(decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(height)), child: const SizedBox.expand()),
              TweenAnimationBuilder(
                tween: Tween(begin: 0.0, end: v),
                duration: Duration(milliseconds: context.still ? 0 : 600),
                curve: soft,
                builder: (_, t, _) => Container(width: c.maxWidth * t, decoration: BoxDecoration(color: color ?? l.primary, borderRadius: BorderRadius.circular(height))),
              ),
              if (mark != null) Positioned(left: c.maxWidth * mark! - 1, top: -4, bottom: -4, child: Container(width: 2, decoration: BoxDecoration(color: l.text.withValues(alpha: .7), borderRadius: BorderRadius.circular(2)))),
            ],
          ),
        ),
      ),
    );
  }
}

/// A name, a value, and one or two thin bars below.
class BarLine extends StatelessWidget {
  const BarLine(this.name, this.value, this.bars, {super.key, this.onTap, this.valueColor, this.rich, this.lead});
  final String name, value;
  final List<(double, Color)> bars;
  final VoidCallback? onTap;
  final Color? valueColor;
  final Widget? rich, lead;
  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    scale: 1,
    child: Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [if (lead != null) ...[lead!, const SizedBox(width: 10)], Expanded(child: Txt(name, weight: 500, lines: 1)), const SizedBox(width: 12), rich ?? Txt(value, size: 14, weight: 450, color: valueColor ?? context.look.quiet)]),
          for (final (i, b) in bars.indexed) Meter(b.$1 <= 0 ? 0 : max(.02, b.$1), color: b.$2, height: 6, top: i == 0 ? 7 : 4),
        ],
      ),
    ),
  );
}

typedef Bar = ({String top, String bottom, String label, double share, bool on, VoidCallback? onTap});

/// Upright bars side by side, such as months.
class Bars extends StatelessWidget {
  const Bars(this.bars, {super.key, this.size = 10.5});
  final List<Bar> bars;
  final double size;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return SizedBox(
      height: 138,
      child: Grow(
        ms: 500,
        builder: (t) => Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, b) in bars.indexed) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: Press(
                  onTap: b.onTap,
                  label: b.label,
                  selected: b.on,
                  scale: 1,
                  child: SizedBox(
                    height: 138,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FittedBox(fit: BoxFit.scaleDown, child: Txt(b.top, size: size, height: 1.4, color: b.on ? l.text : l.quiet)),
                        const SizedBox(height: 4),
                        Container(height: b.share <= 0 ? 3 : max(4, b.share * 84 * t), decoration: BoxDecoration(color: b.share <= 0 ? l.lift : b.on ? l.primary : l.primary.withValues(alpha: .35), borderRadius: BorderRadius.circular(5))),
                        const SizedBox(height: 4),
                        FittedBox(fit: BoxFit.scaleDown, child: Txt(b.bottom, size: size + 1, height: 1.4, color: b.on ? l.text : l.quiet)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bars above and below a line.
class UpDown extends StatelessWidget {
  const UpDown(this.items, {super.key});
  final List<(String, int)> items;
  @override
  Widget build(BuildContext context) {
    final l = context.look, most = items.fold(1, (m, x) => max(m, x.$2.abs()));
    Widget bar(int v, Color c, bool up) => Container(
      height: 58,
      alignment: up ? Alignment.bottomCenter : Alignment.topCenter,
      decoration: up ? null : BoxDecoration(border: Border(top: BorderSide(color: l.lift))),
      child: v <= 0 ? null : Grow(ms: 500, builder: (t) => Container(height: max(2, v / most * 56 * t), decoration: BoxDecoration(color: c.withValues(alpha: .85), borderRadius: BorderRadius.circular(4)))),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(children: [for (final (i, x) in items.indexed) ...[if (i > 0) const SizedBox(width: 6), Expanded(child: Semantics(label: '${say(x.$1)} ${r0(x.$2)}', excludeSemantics: true, child: Column(children: [bar(x.$2, l.good, true), bar(-x.$2, l.bad, false), Txt.quiet(x.$1, size: 13)])))]]),
    );
  }
}

/// Lines over the same width: [solid] in full, [dashed] behind it.
class Curve2 extends StatelessWidget {
  const Curve2({super.key, required this.solid, this.dashed = const [], required this.count, this.fill = true, this.height = 130, required this.label});
  final List<double> solid, dashed;
  final int count;
  final bool fill;
  final double height;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    label: say(label),
    image: true,
    child: Grow(ms: 800, builder: (t) => CustomPaint(size: Size(double.infinity, height), painter: _CurvePainter(solid, dashed, count, fill, context.look, t))),
  );
}

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.solid, this.dashed, this.count, this.fill, this.look, this.t);
  final List<double> solid, dashed;
  final int count;
  final bool fill;
  final Look look;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final most = [1.0, ...solid, ...dashed].reduce(max) * 1.04;
    Offset at(List<double> l, int i) => Offset(count < 2 ? 0 : i / (count - 1) * size.width, size.height - max(0, l[i]) / most * size.height);
    Path line(List<double> l) => Path()..addPolygon([for (var i = 0; i < l.length; i++) at(l, i)], false);
    canvas.clipRect(Rect.fromLTWH(-3, -3, (size.width + 6) * t, size.height + 6));
    if (solid.isEmpty) return;
    if (fill) {
      final p = line(solid)..lineTo(at(solid, solid.length - 1).dx, size.height)..lineTo(0, size.height)..close();
      canvas.drawPath(p, Paint()..color = look.primary.withValues(alpha: .1));
    }
    final stroke = Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    stroke
      ..color = look.quiet.withValues(alpha: .8)
      ..strokeWidth = 1.7;
    for (final m in line(dashed).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 2), stroke);
      }
    }
    canvas.drawPath(line(solid), stroke..color = look.primary..strokeWidth = 2.3);
  }

  @override
  bool shouldRepaint(_CurvePainter o) => o.t != t || o.solid != solid || o.dashed != dashed || o.look != look;
}

// ---- Controls ----

class Toggle extends StatelessWidget {
  const Toggle(this.on, {super.key});
  final bool on;
  @override
  Widget build(BuildContext context) {
    final l = context.look, d = Duration(milliseconds: context.still ? 0 : 240);
    return AnimatedContainer(
      duration: d,
      curve: soft,
      width: 48,
      height: 28,
      padding: const EdgeInsets.all(4),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(color: on ? l.button : l.quiet.withValues(alpha: .24), borderRadius: BorderRadius.circular(20)),
      child: Container(width: 20, height: 20, decoration: BoxDecoration(color: on ? Colors.white : l.quiet, shape: BoxShape.circle)),
    );
  }
}

class SwitchLine extends StatelessWidget {
  const SwitchLine(this.text, this.on, this.set, {super.key});
  final String text;
  final bool on;
  final ValueChanged<bool> set;
  @override
  Widget build(BuildContext context) => Press(onTap: () => set(!on), toggled: on, label: text, firm: false, scale: 1, child: SizedBox(height: 52, child: Row(children: [Expanded(child: Txt(text)), Toggle(on)])));
}

/// The same with a line below it that says what it does.
class SwitchFact extends StatelessWidget {
  const SwitchFact(this.text, this.detail, this.on, this.set, {super.key});
  final String text, detail;
  final bool on;
  final ValueChanged<bool> set;
  @override
  Widget build(BuildContext context) => Press(
    onTap: () => set(!on),
    toggled: on,
    label: text,
    firm: false,
    scale: 1,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(text, weight: 500), if (detail.isNotEmpty) Txt.quiet(detail)])), const SizedBox(width: 12), Toggle(on)]),
    ),
  );
}

class Field extends StatelessWidget {
  const Field({super.key, this.label, required this.text, this.hint, this.number = false, this.big = false, this.focus = false, this.hidden = false, this.max, this.done, this.node, this.changed});
  final String? label, hint;
  final TextEditingController text;
  final bool number, big, focus;

  /// For a password: dots in place of what is typed.
  final bool hidden;
  final int? max;
  final VoidCallback? done;
  final FocusNode? node;
  final ValueChanged<String>? changed;
  @override
  Widget build(BuildContext context) {
    final l = context.look, edge = BorderRadius.circular(14);
    final f = TextField(
      controller: text,
      focusNode: node,
      autofocus: focus,
      obscureText: hidden,
      autocorrect: false,
      enableSuggestions: false,
      onChanged: changed,
      onSubmitted: done == null ? null : (_) => done!(),
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      inputFormatters: [if (max != null) LengthLimitingTextInputFormatter(max)],
      style: big ? type(30, weight: 600, color: l.text, height: 1.2) : type(16, color: l.text),
      decoration: InputDecoration(
        hintText: hint == null ? null : say(hint!),
        hintStyle: type(big ? 30 : 16, color: l.quiet, weight: big ? 600 : 400),
        filled: true,
        fillColor: l.lift,
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: big ? 14 : 13),
        isDense: true,
        semanticCounterText: '',
        border: OutlineInputBorder(borderRadius: edge, borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: edge, borderSide: BorderSide(color: l.primary.withValues(alpha: .6), width: 2)),
      ),
    );
    return label == null ? f : Padding(padding: const EdgeInsets.only(top: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt.quiet(label!), const SizedBox(height: 6), Semantics(label: say(label!), child: f)]));
  }
}

/// Reads rupees as people write them, such as "₹12,000". Null when it is not an amount.
double? amountOf(String s) {
  final t = s.replaceAll(RegExp(r'[₹,%\s]'), '');
  return RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t) ? double.parse(t) : null;
}

/// A field with its own Save button.
class SaveField extends StatefulWidget {
  const SaveField(this.label, this.value, this.save, {super.key, this.hint = '₹0', this.max, this.error, this.clear});
  final String label, hint;
  final num? value;
  final ValueChanged<double> save;
  final double? max;
  final String? error;

  /// What an empty field does, where that is allowed.
  final VoidCallback? clear;
  @override
  State<SaveField> createState() => _SaveFieldState();
}

class _SaveFieldState extends State<SaveField> {
  late final text = TextEditingController(text: widget.value == null ? '' : numberText(widget.value!));
  String wrong = '';
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void _save() {
    final v = amountOf(text.text);
    if (text.text.trim().isEmpty && widget.clear != null) {
      widget.clear!();
    } else if (v == null || widget.max != null && v > widget.max!) {
      setState(() => wrong = widget.error ?? 'Enter an amount in rupees, such as 12000.');
      return;
    } else {
      widget.save(v);
    }
    setState(() => wrong = '');
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: Field(label: widget.label, text: text, hint: widget.hint, number: true, done: _save)), const SizedBox(width: 8), Btn('Save', _save)]),
      if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Txt(wrong, size: 14, color: context.look.warn)),
    ],
  );
}

String numberText(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

/// A choice from a list, as a pill.
class Choose extends StatelessWidget {
  const Choose({super.key, required this.label, required this.value, required this.options, required this.set, this.start = ''});
  final String label, value, start;
  final List<(String, String)> options;
  final ValueChanged<String> set;
  @override
  Widget build(BuildContext context) {
    final l = context.look, now = options.where((o) => o.$1 == value).firstOrNull ?? options.first;
    return Semantics(
      label: '${say(label)}, ${say(now.$2)}',
      button: true,
      child: PopupMenuButton<String>(
        tooltip: '',
        color: l.lift,
        elevation: 6,
        constraints: const BoxConstraints(maxHeight: 420, minWidth: 180),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        initialValue: value,
        onSelected: set,
        itemBuilder: (_) => [for (final o in options) PopupMenuItem(value: o.$1, height: 46, child: Txt(o.$2, weight: o.$1 == value ? 600 : 400))],
        child: Container(
          height: 44,
          padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
          decoration: BoxDecoration(color: value != start ? l.primary.withValues(alpha: .24) : l.lift, borderRadius: BorderRadius.circular(22)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Txt(now.$2, size: 15, weight: 500, lines: 1)), const SizedBox(width: 6), RotatedBox(quarterTurns: 1, child: Sign(Ico.right, size: 16, color: l.quiet))]),
        ),
      ),
    );
  }
}

/// The same as [Choose], as a full-width field with a label.
class ChooseField extends StatelessWidget {
  const ChooseField({super.key, required this.label, required this.value, required this.options, required this.set, this.lead});
  final String label, value;
  final List<String> options;
  final ValueChanged<String> set;

  /// A picture before each option.
  final Widget Function(String)? lead;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt.quiet(label),
          const SizedBox(height: 6),
          PopupMenuButton<String>(
            tooltip: '',
            color: l.lift,
            constraints: const BoxConstraints(maxHeight: 420, minWidth: 200),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            initialValue: value,
            onSelected: set,
            itemBuilder: (_) => [for (final o in options) PopupMenuItem(value: o, height: 46, child: Row(children: [if (lead != null) ...[lead!(o), const SizedBox(width: 10)], Flexible(child: Txt(o, weight: o == value ? 600 : 400))]))],
            child: Container(
              height: 50,
              padding: const EdgeInsets.fromLTRB(14, 0, 12, 0),
              decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [if (lead != null && value.isNotEmpty) ...[lead!(value), const SizedBox(width: 9)], Expanded(child: Txt(value.isEmpty ? 'Choose' : value, lines: 1, color: value.isEmpty ? l.quiet : null)), RotatedBox(quarterTurns: 1, child: Sign(Ico.right, size: 16, color: l.quiet))]),
            ),
          ),
        ],
      ),
    );
  }
}
