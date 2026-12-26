import '../ui.dart';

import '../app.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';

/// Opens a sheet from the bottom, or a dialog on a wide screen. Its content is drawn again when the data changes.
Future<void> openSheet(BuildContext context, List<Widget> Function(BuildContext) build) {
  final app = context.act, look = context.look, wide = MediaQuery.sizeOf(context).width >= 760;
  Widget body(BuildContext c, [ScrollController? scroll]) => Sorted(
    app: app,
    child: InSheet(
      child: Builder(
        builder: (c) {
          c.app;
          return ListView(controller: scroll, shrinkWrap: true, padding: EdgeInsets.fromLTRB(16, wide ? 18 : 0, 16, 20 + MediaQuery.paddingOf(c).bottom), children: build(c));
        },
      ),
    ),
  );
  if (wide) {
    return showDialog(
      context: context,
      barrierColor: const Color(0x8C080B12),
      builder: (c) => Dialog(
        backgroundColor: look.panel,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: body(c)),
      ),
    );
  }
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: look.panel,
    barrierColor: const Color(0x8C080B12),
    elevation: 0,
    constraints: const BoxConstraints(maxWidth: 640),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    clipBehavior: Clip.antiAlias,
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [Container(width: 36, height: 4, margin: const EdgeInsets.fromLTRB(0, 9, 0, 14), decoration: BoxDecoration(color: look.lift, borderRadius: BorderRadius.circular(4))), Flexible(child: body(c))],
      ),
    ),
  );
}

class SheetTop extends StatelessWidget {
  const SheetTop(this.title, {super.key, this.above = '', this.lead, this.extra = const [], this.color});
  final String title, above;
  final Widget? lead;
  final List<Widget> extra;
  final Color? color;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (lead != null) ...[lead!, const SizedBox(width: 13)],
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [if (above.isNotEmpty) Txt.quiet(above, weight: 500), Semantics(header: true, child: Txt(title, size: 23, weight: 600, height: 1.25, spacing: -.01, color: color))])),
      const SizedBox(width: 13),
      ...extra,
      Key2(Ico.x, 'Close', () => Navigator.pop(context), plain: false),
    ],
  );
}
