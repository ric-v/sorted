import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../sheets/add.dart';
import '../sheets/paper.dart';
import '../words.dart';
import 'life_look.dart';
import 'renewals.dart' show GroupPills, PageTop;

/// Bills, policies and IDs, as pictures in two columns.
List<Widget> documentsPage(BuildContext context) => const [_Documents()];

class _Documents extends StatefulWidget {
  const _Documents();
  @override
  State<_Documents> createState() => _DocumentsState();
}

class _DocumentsState extends State<_Documents> {
  String group = '';
  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, all = b.papers, on = all.any((p) => p.kind.group == group) ? group : '', shown = [for (final p in all) if (on.isEmpty || p.kind.group == on) p], copy = map(b.s, 'paperCopy'), ids = all.any((p) => p.kind.isId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTop('Documents', yes(copy, 'on') ? 'On this device, with a copy in ${copyPlace(copy)}' : 'Kept on this device only'),
        if (all.isEmpty) ...[
          const Panel(child: Nothing(Ico.doc, 'Nothing here yet', 'Photograph a bill, a policy or an ID. You find it here when you need it.')),
          const SizedBox(height: 16),
          Btn('Add a document', () => openAdd(context), primary: true, wide: true),
        ] else ...[
          GroupPills({for (final p in all) p.kind.group}, on, (g) => setState(() => group = g)),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (_, c) {
              final n = c.maxWidth > 560 ? 3 : 2, w = ((c.maxWidth - 12 * (n - 1)) / n).floorToDouble();
              return Wrap(spacing: 12, runSpacing: 12, children: [for (final p in shown) SizedBox(width: w, child: _Card(p))]);
            },
          ),
          if (ids && app.device.locks) Padding(padding: const EdgeInsets.only(top: 8), child: Link(app.unlocked ? 'Lock the IDs' : 'Unlock the IDs', () => app.unlocked ? app.lock() : app.unlock(), middle: true)),
        ],
        if (app.device.copiesPapers) _Copy(copy),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card(this.p);
  final Paper p;
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, color = lifeLook(p.kind, l).$2, locked = p.kind.isId && app.device.locks && !app.unlocked;
    final detail = locked ? 'Locked' : p.due.isEmpty ? str(p.x, 'by', p.kind.group) : '${p.due.compareTo(app.book.today) < 0 ? 'Ended' : 'Until'} ${dayMonYear(p.due)}';
    return Press(
      onTap: () => openPaper(context, p.id),
      label: '${p.name}, $detail',
      radius: 20,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: l.panel, borderRadius: BorderRadius.circular(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 112,
              padding: const EdgeInsets.all(14),
              color: color.withValues(alpha: .12),
              child: Center(child: locked ? Sign(Ico.lock, size: 26, color: color) : p.pages.isEmpty ? PaperDrawing(color, card: p.kind.isId) : PaperPicture(p, 0)),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(14, 11, 14, 13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(p.name, weight: 550, height: 1.35, lines: 1), Txt.quiet(detail, lines: 1)])),
          ],
        ),
      ),
    );
  }
}

/// Where the copy is, in words.
String copyPlace(Json? copy) => str(copy, 'where') == 'this phone' ? 'a folder on this phone' : str(copy, 'where');

/// The copy in your own Google Drive, off until you ask for it.
class _Copy extends StatelessWidget {
  const _Copy(this.copy);
  final Json? copy;
  @override
  Widget build(BuildContext context) {
    final app = context.app, d = app.device, l = context.look, on = yes(copy, 'on'), error = str(copy, 'error'), at = whole(copy, 'at'), where = copyPlace(copy);
    return Fold('A copy in your Google Drive', right: !on ? 'Off' : error.isNotEmpty ? 'Please check' : 'On', rightColor: error.isNotEmpty ? l.warn : null, [
      Txt.quiet(
        !on
            ? 'If you lose the phone, your documents are gone with it. Sorted can keep a copy of them in one file in your own Drive, and update it after each change.'
            : yes(copy, 'waiting')
            ? 'The copy in $where is saved when you are online.'
            : 'Saved in $where${at > 0 ? ' on ${dayMonth(dayAt(at))} at ${clockAt(at)}' : ''}.',
      ),
      if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(error, size: 14, color: l.warn)),
      if (on && str(copy, 'where') == 'this phone') Padding(padding: const EdgeInsets.only(top: 8), child: Txt('That is on this phone too, so it is lost with it. Google Drive is safer.', size: 14, color: l.warn)),
      if (!on) const Padding(padding: EdgeInsets.only(top: 8), child: Txt.quiet('It has your IDs in it, without a lock. Anyone who can open your Drive can open it.')),
      Pills([
        if (!on) Btn('Choose the place', () => d.copyPapers(true), primary: true) else ...[if (error.isNotEmpty) Btn('Choose the place again', () => d.copyPapers(true), primary: true), Btn('Turn off', () => d.copyPapers(false))],
        Btn('Bring back from a copy', d.bringPapers),
      ]),
      if (copy?['brought'] is int) Padding(padding: const EdgeInsets.only(top: 8), child: Txt.quiet(whole(copy, 'brought') == 0 ? 'Everything in that copy is here already.' : '${many(whole(copy, 'brought'), 'document')} brought back.')),
      if (on) const Note('Turning it off keeps the file that is in your Drive. Delete it there if you do not want it any more.', line: 'What happens to the file'),
    ]);
  }
}
