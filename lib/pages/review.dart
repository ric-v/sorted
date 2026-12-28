import 'dart:math';

import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../sheets/others.dart';
import '../sheets/payment.dart';
import '../sheets/transfers.dart';
import '../ui.dart';
import '../words.dart';

/// One payment at a time. The list is one tap away.
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key});
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> with SingleTickerProviderStateMixin {
  bool asList = false, busy = false;
  final skipped = <String>{};
  int tagged = 0;

  /// How far the card is pushed aside, in pixels.
  late final push = AnimationController.unbounded(vsync: this);
  @override
  void dispose() {
    push.dispose();
    super.dispose();
  }

  /// The card leaves, [then] runs, and the next one comes up.
  Future<void> _leave(int way, Future<void> Function() then) async {
    if (busy) return;
    busy = true;
    final wide = MediaQuery.sizeOf(context).width;
    if (!context.still) await push.animateTo(way * wide, duration: const Duration(milliseconds: 240), curve: Curves.easeIn);
    try {
      await then();
    } finally {
      busy = false;
      push.value = 0;
      if (mounted) setState(() {});
    }
  }

  void _skip(Entry e) => _leave(-1, () async => skipped.add(e.id));
  void _put(Entry e, String c) {
    final app = context.act;
    _leave(1, () async {
      tagged++;
      await app.tag(e, c);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, es = b.toReview, done = b.all.where((e) => e.day == b.today && e.counts && !b.needsLook(e)).toList(), auto = map(b.s, 'auto');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [const Expanded(child: Heading('Review')), if (es.isNotEmpty) Link(asList ? 'One at a time' : 'Show as list', () => setState(() => asList = !asList))]),
        if (auto != null)
          Panel(
            child: Row(
              children: [
                Expanded(child: Line(lead: Badge(Ico.ok, l.good), title: '${b.autoTagged.length} more tagged ${categoryName(str(auto, 'cat'))}', detail: 'Like ${str(auto, 'payee').isEmpty ? 'the last one' : auto['payee']}', arrow: false, wrap: true, onTap: () => openTagged(context))),
                Btn('Undo', app.undoTagged, small: true),
                const SizedBox(width: 4),
                Key2(Ico.x, 'Keep them and close', app.device.keepSimilar),
                const SizedBox(width: 8),
              ],
            ),
          ),
        if (b.ownPairs.isNotEmpty) const OwnPairs(),
        if (es.isEmpty && b.ownPairs.isEmpty)
          Panel(child: Nothing(Ico.ok, 'All sorted', done.isNotEmpty ? 'Every payment has a category.' : 'New payments that need a category show here.'))
        else if (es.isEmpty)
          const SizedBox()
        else if (asList)
          ..._list(b, es)
        else
          _one(b, l, es),
        Link('Add a missing payment', () => openPayment(context, null), middle: true),
        if (done.isNotEmpty) Fold('Sorted today', [for (final e in done) PaymentLine(e)], right: r0(total(done)), pad: false),
      ],
    );
  }

  List<Widget> _list(Book b, List<Entry> es) {
    final by = <String, List<Entry>>{};
    for (final e in es) {
      (by[e.day] ??= []).add(e);
    }
    return [
      for (final MapEntry(key: d, value: v) in by.entries)
        Panel(
          title: dayName(b, d),
          right: Txt.quiet('${v.length} to sort'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final e in v) ...[
                PaymentLine(e),
                if (e.status != 'unsure' && e.spending)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 0, 12),
                    child: Pills(top: 0, scroll: true, [
                      for (final c in [if (e.category == loose) loose, for (final c in b.categories) if (e.category != loose || c != loose) c]) Pill(c == loose && e.category == loose ? 'Keep as day-to-day' : categoryName(c), () => context.act.tag(e, c), icon: context.look.sign(c)?.$1),
                    ]),
                  ),
              ],
            ],
          ),
        ),
    ];
  }

  Widget _one(Book b, Look l, List<Entry> es) {
    var e = es.where((x) => !skipped.contains(x.id)).firstOrNull;
    if (e == null) {
      skipped.clear();
      e = es.first;
    }
    final x = e, pick = x.status != 'unsure' && x.spending && (x.category.isEmpty || b.isLoose(x)), rest = es.where((y) => y != x && !skipped.contains(y.id)).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(label: '${es.length} left to sort', child: Meter(tagged / (tagged + es.length), height: 6)),
        const SizedBox(height: 8),
        Txt.quiet('${es.length} left'),
        GestureDetector(
          onHorizontalDragUpdate: (d) {
            if (!busy) push.value += push.value + d.delta.dx > 0 ? d.delta.dx * .15 : d.delta.dx;
          },
          onHorizontalDragEnd: (d) {
            if (busy) return;
            if (push.value < -90 || push.value < -30 && (d.primaryVelocity ?? 0) < -700) {
              _skip(x);
            } else {
              push.animateTo(0, duration: const Duration(milliseconds: 220), curve: soft);
            }
          },
          child: AnimatedBuilder(
            animation: push,
            builder: (_, card) {
              final far = min(1.0, push.value.abs() / 300);
              return Stack(
                children: [
                  if (rest != null && push.value != 0) Positioned.fill(child: Transform.scale(scale: .95 + .05 * far, child: Opacity(opacity: far * .6, child: const Panel(child: SizedBox.expand())))),
                  Transform.translate(offset: Offset(push.value, 0), child: Transform.rotate(angle: push.value / 40 * pi / 180 * .6, child: Opacity(opacity: 1 - far * .5, child: card))),
                ],
              );
            },
            child: _Card(x, key: ValueKey(x.id), pick: pick ? (c) => _put(x, c) : null, options: b.categories.where((c) => c != loose).toList()),
          ),
        ),
        if (pick)
          Two(Btn(x.category == loose ? 'Keep day-to-day' : 'Day-to-day', () => _put(x, loose), wide: true), Btn('Skip', () => _skip(x), wide: true), top: 12)
        else
          Two(
            top: 12,
            x.status == 'unsure' ? Btn('Not a payment', () => _leave(-1, () => context.act.device.edit(x.id, {'status': 'ignored'})), wide: true) : Btn('Skip', () => _skip(x), wide: true),
            Btn('Fill in', () => openPayment(context, x), primary: true, wide: true),
          ),
        if (pick) Link('More details', () => openPayment(context, x), middle: true),
      ],
    );
  }
}

class _Card extends StatefulWidget {
  const _Card(this.e, {super.key, required this.pick, required this.options});
  final Entry e;
  final ValueChanged<String>? pick;
  final List<String> options;
  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  bool alert = false;
  @override
  Widget build(BuildContext context) {
    final e = widget.e, b = context.app.book;
    return Panel(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
        child: Column(
          children: [
            Txt('${dayName(b, e.day)}${e.account.isEmpty ? '' : ' · ${e.account}'}', color: context.look.quiet, align: TextAlign.center),
            FittedBox(fit: BoxFit.scaleDown, child: Txt(rs(e.paise), size: 42, weight: 600, height: 1.3, spacing: -.02)),
            Txt(e.payee.isNotEmpty ? plainName(e.payee) : e.out ? 'Unknown payee' : 'Money received', size: 19, weight: 550, height: 1.35, align: TextAlign.center),
            if (e.text.isNotEmpty) ...[
              Link(alert ? 'Hide the alert' : 'See the alert', () => setState(() => alert = !alert), middle: true),
              Unfold(open: alert, child: Txt.quiet(e.text, align: TextAlign.center)),
            ],
            const SizedBox(height: 14),
            widget.pick != null ? CategoryPicker(options: widget.options, value: '', pick: widget.pick!) : Txt(e.missing, color: context.look.quiet, align: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
