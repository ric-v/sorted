import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../ui.dart';

import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../core/ledger.dart' show newId;
import '../core/papers.dart';
import '../core/renewals.dart';
import '../core/tables.dart' show StatementProblem, isPdf;
import '../device/cover.dart';
import '../device/device.dart';
import '../device/ocr.dart' show readLetters;
import '../icons.dart';
import '../look.dart';
import '../pages/life_look.dart';
import '../parts.dart';
import '../words.dart';
import 'payment.dart' show DayField, openPayment;
import 'renewal.dart';
import 'sheet.dart';

// Documents: adding one from a photo or a file, looking at it, and sharing it.

/// Gets a photo or a file, and opens what was found on it.
Future<void> addPaper(BuildContext context, {bool camera = false, String renewal = ''}) async {
  final d = context.act.device;
  try {
    final p = camera ? await d.photograph() : await d.pickPaper();
    if (p != null && context.mounted) openSheet(context, (_) => [_Found(p, camera: camera, renewal: renewal)]);
  } on FormatException {
    if (context.mounted) context.act.tell(camera ? 'The photo could not be taken. Try again, or choose a file.' : 'That is not a picture or a PDF that Sorted can open.');
  }
}

/// Opens what is found in a file that is here already.
Future<void> openFoundPaper(BuildContext context, Picked p) => openSheet(context, (_) => [_Found(p, camera: false, renewal: '')]);

class _Found extends StatefulWidget {
  const _Found(this.first, {required this.camera, required this.renewal});
  final Picked first;
  final bool camera;

  /// The renewal it is for, if it was opened from one.
  final String renewal;
  @override
  State<_Found> createState() => _FoundState();
}

class _FoundState extends State<_Found> {
  late final pages = [widget.first];
  final lines = <String>[], name = TextEditingController(), number = TextEditingController(), price = TextEditingController(), password = TextEditingController();
  bool reading = true, asks = false, change = false, sure = true, saving = false, joins = true;
  String wrong = '', due = '', from = '', by = '', why = '', pass = '';
  List<String> others = const [];
  List<int> remind = usualReminders;
  LifeKind kind = lifeKinds.last;

  @override
  void initState() {
    super.initState();
    _read(widget.first);
  }

  @override
  void dispose() {
    for (final t in [name, number, price, password]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _read(Picked p) async {
    setState(() => reading = true);
    final app = context.act;
    try {
      lines.addAll(await app.device.linesOfPaper(p.bytes, pass));
      asks = false;
      wrong = '';
    } on StatementProblem catch (e) {
      asks = e.locked;
      wrong = e.text;
    } catch (_) {
      // It can still be kept, with the dates typed in.
    }
    if (!mounted) return;
    final f = readPaper(lines, app.book.today), r = app.book.renewal(widget.renewal);
    setState(() {
      reading = false;
      if (asks) return;
      kind = f.kind.id == 'other' && r != null ? r.kind : f.kind;
      due = f.due;
      from = f.from;
      by = f.by;
      why = f.why;
      sure = f.sure;
      others = f.others;
      number.text = f.number;
      price.text = f.paise > 0 ? numberText(f.paise / 100) : '';
      name.text = r != null ? r.name : '';
      change = f.isEmpty && due.isEmpty;
    });
  }

  Future<void> _more() async {
    final d = context.act.device;
    try {
      final p = widget.camera ? await d.photograph() : await d.pickPaper();
      if (p == null || !mounted) return;
      pages.add(p);
      await _read(p);
    } on FormatException {
      if (mounted) setState(() => wrong = 'That page could not be added. Try again.');
    }
  }

  /// What the reminder is called: the warranty of a thing, or the policy itself.
  String get _title => name.text.trim().isNotEmpty ? name.text.trim() : kind.paperName;

  /// The payment it belongs to: the same amount within five days.
  Entry? _payment(Book b) {
    final paise = ((amountOf(price.text) ?? 0) * 100).round();
    if (paise <= 0 || from.isEmpty) return null;
    return b.all.where((e) => e.out && e.paise == paise && e.isOk && daysBetween(e.day, from).abs() <= 5).firstOrNull;
  }

  /// A reminder that is there already for the same thing, which this one goes on with.
  Renewal? _earlier(Book b) {
    if (widget.renewal.isNotEmpty) return b.renewal(widget.renewal);
    if (const {'other', 'warranty', 'plan', 'service', 'visa'}.contains(kind.id)) return null;
    final same = [for (final r in b.renewals) if (r.kind.id == kind.id) r];
    return same.length == 1 ? same.first : null;
  }

  bool _reminds(App app) => app.shows(Part.renewals) && due.isNotEmpty && due.compareTo(app.book.today) >= 0;

  Future<void> _save() async {
    if (saving) return;
    final app = context.act, b = app.book, nav = Navigator.of(context), paid = amountOf(price.text), id = newId();
    if (price.text.trim().isNotEmpty && paid == null) return setState(() => wrong = 'Enter an amount in rupees, such as 12000.');
    setState(() => saving = true);
    final reminds = _reminds(app), had = joins || widget.renewal.isNotEmpty ? _earlier(b) : null, rid = had?.id ?? newId(), title = _title;
    final old = had == null ? null : {...had.x};
    final paper = <String, dynamic>{
      'kind': kind.id, 'name': title, 'at': whole(b.s, 'now'), 'due': due, 'from': from, 'by': by, 'number': number.text.trim(), 'pass': pass, if (paid != null) 'price': plain(paid), 'pay': _payment(b)?.id ?? '', 'renewal': reminds || had != null ? rid : '',
    }..removeWhere((_, v) => v == '');
    if (!await app.device.keepPaper(id, paper, pages)) {
      if (mounted) {
        setState(() {
          saving = false;
          wrong = 'It could not be saved. Check that the phone has space left.';
        });
      }
      return;
    }
    if (reminds || had != null) {
      final what = had?.name ?? (kind.id == 'warranty' ? name.text.trim().isEmpty || title.toLowerCase().contains('warranty') ? 'Warranty' : '$title warranty' : title);
      await app.device.pref('$renewPref$rid', {
        ...?old, 'kind': had?.kind.id ?? kind.id, 'name': name.text.trim().toLowerCase().contains('warranty') ? title : what, 'paper': id, 'remind': remind,
        if (reminds) 'due': due,
        if (from.isNotEmpty) 'from': from,
        // The price of a thing is not what its warranty costs every year.
        if (paid != null && paid > 0 && kind.id != 'warranty') 'cost': plain(paid),
      });
    }
    app.tell(reminds ? '$title saved, with a reminder' : '$title saved', () async {
      await app.device.dropPaper(id);
      if (reminds || had != null) await app.device.pref('$renewPref$rid', old);
    });
    nav.pop();
    if (!moneyTabs.contains(app.tab) && app.tab != Tab.today) app.go(Tab.documents);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, above = widget.camera ? 'Found on your photo' : 'Found in your file';
    if (reading) {
      return Column(
        children: [
          SheetTop('One moment', above: widget.camera ? 'Reading your photo' : 'Reading your file'),
          const SizedBox(height: 24),
          SizedBox(height: 220, child: _Page(pages.last.bytes, pass: pass)),
          const SizedBox(height: 20),
          const Txt.quiet('This happens on your device.'),
        ],
      );
    }
    if (asks) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTop('This file has a password', above: 'Your file'),
          const SizedBox(height: 8),
          const Txt.quiet('The mail or page you got it from says what it is, often your date of birth or part of your name. It stays on this device.'),
          Field(label: 'Password', text: password, focus: true, max: 60, done: _open),
          if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
          const SizedBox(height: 16),
          Btn('Open', _open, primary: true, wide: true),
        ],
      );
    }
    final pay = _payment(b), had = _earlier(b), reminds = _reminds(app), ended = due.isNotEmpty && due.compareTo(b.today) < 0;
    final (icon, color) = lifeLook(kind, l);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(change && kind.id == 'other' ? 'Add a document' : _title, above: change && due.isEmpty && kind.ends ? 'Please fill in what is missing' : above, lead: Badge(icon, color)),
        const SizedBox(height: 4),
        if (change) ...[
          ChooseField(label: 'What it is', value: kind.id == 'other' ? 'Something else' : kind.name, options: [for (final k in lifeKinds) k.name], set: (v) => setState(() => kind = lifeKinds.firstWhere((k) => k.name == v))),
          Field(label: 'Name', text: name, hint: kind.id == 'warranty' ? 'Washing machine' : kind.paperName, max: 60),
          if (kind.ends)
            DayField(label: 'Ends on (you can leave it empty)', value: due, first: 2000, set: (d) => setState(() {
              due = d;
              sure = true;
            })),
          if (kind.id == 'warranty' || from.isNotEmpty) DayField(label: kind.id == 'warranty' ? 'Bought on' : 'From', value: from, first: 1990, last: addDays(b.today, 730), set: (d) => setState(() => from = d)),
          if (!kind.isId) Field(label: 'Price (you can leave it empty)', text: price, hint: '₹0', number: true, max: 12, changed: (_) => setState(() {})),
          Field(label: 'Number (you can leave it empty)', text: number, max: 40),
        ] else
          Panel(
            top: 12,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Facts([
                    if (by.isNotEmpty) Fact('From', by),
                    if (from.isNotEmpty) Fact(kind.id == 'warranty' ? 'Bought on' : 'Starts', dayMonthYear(from)),
                    if (price.text.isNotEmpty) Fact('Price', r0((amountOf(price.text) ?? 0) * 100)),
                    if (number.text.isNotEmpty) Fact('Number', kind.isId ? hiddenNumber(number.text) : number.text),
                    if (due.isNotEmpty) Fact(kind.id == 'warranty' ? 'Warranty ends' : ended ? 'Ended' : 'Ends', dayMonthYear(due)),
                    if (due.isEmpty && kind.ends) const Fact('Ends', 'Not found'),
                  ]),
                  if (!sure && due.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Txt(why.isEmpty ? 'Please check the end date' : 'Worked out from “$why”, please check', size: 14, color: l.warn)),
                ],
              ),
            ),
          ),
        // A bill does not say in plain words which of its lines is the thing with the warranty.
        if (!change && kind.id == 'warranty') Field(label: 'What did you buy?', text: name, hint: 'Washing machine', max: 60),
        if (!sure && others.isNotEmpty) ...[
          const Padding(padding: EdgeInsets.only(top: 12), child: Txt.quiet('Other dates on the page')),
          Pills(top: 8, [
            for (final d in others)
              Pill(dayMonYear(d), () => setState(() {
                due = d;
                why = '';
                others = [];
                sure = true;
              })),
          ]),
        ],
        if (!change) Link('Change something', () => setState(() => change = true)),
        if (pay != null) Panel(top: 8, child: Line(lead: Badge(Ico.ok, l.good), title: 'Matches a payment', detail: '${r0(pay.paise)} on ${dayMonth(pay.day)}${pay.account.isEmpty ? '' : ', ${pay.account}'}', arrow: false)),
        if (had != null && widget.renewal.isEmpty)
          Panel(
            top: 8,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SwitchLine('This is the new one for ${had.name}', joins, (v) => setState(() => joins = v)),
            ),
          ),
        if (reminds) ReminderPills(remind, (x) => setState(() => remind = x)),
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Txt(wrong, size: 14, color: l.warn)),
        Two(
          Btn(kind.isId && pages.length == 1 ? 'Add the other side' : 'Add a page', saving ? null : _more, wide: true),
          Btn(saving ? 'One moment' : reminds && had == null ? 'Save both' : 'Save', saving ? null : _save, primary: true, wide: true),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Txt.quiet('${reminds ? had == null ? 'Adds the document and its reminder.' : 'Adds the document and moves the reminder.' : 'Adds the document.'}${kind.isId && app.device.locks ? ' IDs stay locked.' : ''}', align: TextAlign.center),
        ),
      ],
    );
  }

  void _open() {
    pass = password.text;
    _read(pages.last);
  }
}

// ---- Looking at one ----

void openPaper(BuildContext context, String id) => openSheet(context, (_) => [_Paper(id)]);

class _Paper extends StatefulWidget {
  const _Paper(this.id);
  final String id;
  @override
  State<_Paper> createState() => _PaperState();
}

class _PaperState extends State<_Paper> {
  bool removing = false, busy = false;
  String wrong = '';

  /// The pages with the number covered, to look at before they go out.
  List<Uint8List>? covered;
  final password = TextEditingController();
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final r = await context.act.unlock();
    if (mounted) setState(() => wrong = r == Unlocked.refused ? 'It is still locked. Try again.' : r == Unlocked.noLock ? 'Your phone has no screen lock, so anyone who holds it can see this. You can set one in Android’s settings.' : '');
  }

  Future<void> _share(Paper p, bool hide) async {
    final d = context.act.device, safe = p.name.replaceAll(RegExp(r'[^\w ()-]'), '').trim(), name = safe.isEmpty ? 'document' : safe;
    setState(() {
      busy = true;
      wrong = '';
    });
    try {
      final out = <Picked>[];
      if (covered != null) {
        for (final (i, b) in covered!.indexed) {
          out.add((name: '$name${covered!.length > 1 ? ' ${i + 1}' : ''}.png', bytes: b));
        }
      } else {
        final hidden = <Uint8List>[];
        var found = false;
        for (final (i, x) in p.pages.indexed) {
          final b = await d.paperPage(x);
          if (b == null) continue;
          if (hide) {
            final c = await coverNumber(b, p.number, pdf: isPdf(b), password: str(p.x, 'pass'));
            // A side without the number, such as the back, goes along as it is.
            if (c.found) found = true;
            hidden.addAll(c.pages);
          } else {
            out.add((name: '$name${p.pages.length > 1 ? ' ${i + 1}' : ''}.${x.split('.').last}', bytes: b));
          }
        }
        if (hide) {
          setState(() {
            if (found) {
              covered = hidden;
            } else {
              wrong = 'The number could not be found on the page, so it cannot be hidden. Take a sharper photo, or switch hiding off to share it as it is.';
            }
          });
          return;
        }
      }
      if (out.isEmpty) {
        setState(() => wrong = 'The file is not on this device any more.');
      } else if (!await d.share(out) && mounted) {
        setState(() => wrong = 'Sharing does not work on this device.');
      }
      covered = null;
    } catch (_) {
      wrong = 'That did not work. Try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, p = b.paper(widget.id);
    if (p == null) return const SheetTop('This is gone');
    final (icon, color) = lifeLook(p.kind, l);
    final said = wrong.isEmpty ? const SizedBox() : Padding(padding: const EdgeInsets.only(top: 10), child: Txt(wrong, size: 14, color: l.warn));
    if (p.kind.isId && app.device.locks && !app.unlocked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTop(p.name, above: 'Locked', lead: Badge(Ico.lock, color)),
          Padding(padding: const EdgeInsets.symmetric(vertical: 34), child: Column(children: [Sign(Ico.lock, size: 34, color: l.quiet), const SizedBox(height: 12), const Txt.quiet('Your IDs stay locked, even while Sorted is open.', size: 15, align: TextAlign.center)])),
          said,
          Btn('Unlock', _unlock, primary: true, wide: true),
        ],
      );
    }
    if (covered != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTop('This is what they get', above: p.name),
          const SizedBox(height: 14),
          for (final c in covered!) Padding(padding: const EdgeInsets.only(bottom: 10), child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(c, fit: BoxFit.contain, semanticLabel: 'The page with the number covered'))),
          const Txt.quiet('Look whether the number stands anywhere else. A QR code can hold your details too.'),
          said,
          Two(Btn('Back', () => setState(() => covered = null), wide: true), Btn(busy ? 'One moment' : 'Share', busy ? null : () => _share(p, true), primary: true, wide: true)),
        ],
      );
    }
    final r = app.shows(Part.renewals) ? b.renewal(str(p.x, 'renewal')) : null, canHide = p.kind.isId && p.number.isNotEmpty && readLetters != null, hide = canHide && p.x['hide'] != false, pay = str(p.x, 'pay').isEmpty ? null : b.all.where((e) => e.id == p.x['pay'] || e.alert?.id == p.x['pay']).firstOrNull;
    final locked = p.pages.any((x) => x.endsWith('.pdf')) && yes(p.x, 'needsPass');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTop(p.name, above: p.kind.group, lead: Badge(icon, color)),
        const SizedBox(height: 14),
        Press(
          onTap: p.pages.isEmpty ? null : () => _look(context, p),
          label: 'Look at the pages',
          scale: .98,
          child: Container(
            height: 250,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(18)),
            child: Center(child: p.pages.isEmpty ? SizedBox(height: p.kind.isId ? 130 : 180, child: PaperDrawing(color, card: p.kind.isId)) : PaperPicture(p, 0, wide: 900)),
          ),
        ),
        if (p.pages.length > 1) Padding(padding: const EdgeInsets.only(top: 6), child: Txt.quiet(many(p.pages.length, 'page'), align: TextAlign.center)),
        const SizedBox(height: 6),
        Facts([
          if (str(p.x, 'by').isNotEmpty) Fact('From', str(p.x, 'by')),
          if (str(p.x, 'from').isNotEmpty) Fact(p.kind.id == 'warranty' ? 'Bought' : 'Starts', dayMonthYear(str(p.x, 'from'))),
          if (p.due.isNotEmpty) Fact(p.due.compareTo(b.today) < 0 ? 'Ended' : 'Ends', dayMonthYear(p.due)),
          if (real(p.x, 'price') > 0) Fact('Price', r0(real(p.x, 'price') * 100)),
          if (p.number.isNotEmpty) Fact('Number', p.number),
        ]),
        if (locked)
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Field(label: 'Password of the file', text: password, max: 60)),
            const SizedBox(width: 8),
            Btn('Open', () => app.device.keepPaper(p.id, {...p.x, 'pass': password.text}..remove('needsPass'))),
          ]),
        if (pay != null) Panel(top: 10, child: Line(lead: Badge(Ico.ok, l.good), title: 'See the payment', detail: '${r0(pay.paise)} on ${dayMonth(pay.day)}', onTap: () => openPayment(context, pay))),
        if (canHide)
          Press(
            onTap: () => app.device.keepPaper(p.id, {...p.x, 'hide': !hide}),
            toggled: hide,
            label: 'Hide the number when sharing',
            firm: false,
            scale: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(children: [const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt('Hide the number when sharing', weight: 550), Txt.quiet('Only the last four show')])), Toggle(hide)]),
            ),
          ),
        said,
        Two(
          r != null
              ? Btn('See the renewal', () => openRenewal(context, r.id), wide: true)
              : Btn(removing ? 'Yes, delete it' : 'Delete', () => _delete(p), wide: true),
          Btn(busy ? 'One moment' : 'Share', busy || p.pages.isEmpty ? null : () => _share(p, hide), primary: true, wide: true),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Link('Change the details', () => openSheet(context, (_) => [_Details(p)]), middle: true),
            if (r != null) Link(removing ? 'Yes, delete it' : 'Delete', () => _delete(p), middle: true),
          ],
        ),
        if (removing) const Txt.quiet('The picture is deleted from this device for good.', align: TextAlign.center),
      ],
    );
  }

  Future<void> _delete(Paper p) async {
    if (!removing) return setState(() => removing = true);
    final app = context.act, nav = Navigator.of(context), r = app.book.renewal(str(p.x, 'renewal'));
    await app.device.dropPaper(p.id);
    if (r != null && r.paper == p.id) await app.device.pref('$renewPref${r.id}', {...r.x}..remove('paper'));
    app.tell('${p.name} deleted');
    nav.pop();
  }
}

/// Changing what is known about a document.
class _Details extends StatefulWidget {
  const _Details(this.p);
  final Paper p;
  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  late LifeKind kind = widget.p.kind;
  late String due = widget.p.due;
  late final name = TextEditingController(text: widget.p.name), number = TextEditingController(text: widget.p.number);
  @override
  void dispose() {
    name.dispose();
    number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetTop(widget.p.name, above: 'Change the details'),
      ChooseField(label: 'What it is', value: kind.name, options: [for (final k in lifeKinds) k.name], set: (v) => setState(() => kind = lifeKinds.firstWhere((k) => k.name == v))),
      Field(label: 'Name', text: name, hint: kind.paperName, max: 60),
      if (kind.ends) DayField(label: 'Ends on (you can leave it empty)', value: due, first: 2000, set: (d) => setState(() => due = d)),
      Field(label: 'Number (you can leave it empty)', text: number, max: 40),
      const Note('This changes the document only. The reminder has its own date, under Renewals.'),
      const SizedBox(height: 16),
      Btn('Save', () async {
        final nav = Navigator.of(context), n = name.text.trim();
        await context.act.device.keepPaper(widget.p.id, {...widget.p.x, 'kind': kind.id, 'name': n.isEmpty ? kind.paperName : n, 'due': kind.ends ? due : '', 'number': number.text.trim()});
        nav.pop();
      }, primary: true, wide: true),
    ],
  );
}

// ---- Pictures of pages ----

/// A drawn page, for documents without a picture.
class PaperDrawing extends StatelessWidget {
  const PaperDrawing(this.color, {super.key, this.card = false});
  final Color color;
  final bool card;
  @override
  Widget build(BuildContext context) {
    final l = context.look, ink = l.quiet.withValues(alpha: .6);
    Widget line(double w, [Color? c, double h = 3]) => Container(width: w, height: h, margin: const EdgeInsets.only(bottom: 6), decoration: BoxDecoration(color: c ?? ink, borderRadius: BorderRadius.circular(2)));
    return FittedBox(
      child: Container(
        width: card ? 98 : 62,
        height: card ? 62 : 82,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: l.dark ? l.lift : l.panel, borderRadius: BorderRadius.circular(5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [line(card ? 40 : 27, color, 8), if (card) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Container(width: 24, height: 26, decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 8), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [line(44), line(32), line(36)])]) else ...[line(46), line(36), line(46), line(26)]]),
      ),
    );
  }
}

/// A page of a saved document. Pictures are kept for as long as the app is open, at the size they show.
class PaperPicture extends StatefulWidget {
  const PaperPicture(this.p, this.page, {super.key, this.wide = 360, this.fit = BoxFit.contain, this.part = 0});
  final Paper p;

  /// Which file, and which page of it when it is a PDF.
  final int page, part;
  final int wide;
  final BoxFit fit;
  static final _kept = <String, Future<ui.Image?>>{};
  @override
  State<PaperPicture> createState() => _PaperPictureState();
}

class _PaperPictureState extends State<PaperPicture> {
  late Future<ui.Image?> image = _load();
  String get _key => '${widget.p.pages[widget.page]} ${widget.part} ${widget.wide} ${str(widget.p.x, 'pass')}';
  @override
  void didUpdateWidget(PaperPicture o) {
    super.didUpdateWidget(o);
    if (o.p.id != widget.p.id || o.page != widget.page || o.part != widget.part || str(o.p.x, 'pass') != str(widget.p.x, 'pass')) image = _load();
  }

  Future<ui.Image?> _load() {
    final d = context.act.device, k = PaperPicture._kept;
    if (k.length > 40) k.remove(k.keys.first);
    return k[_key] ??= () async {
      final b = await d.paperPage(widget.p.pages[widget.page]);
      if (b == null) return null;
      try {
        return await pictureOf(b, pdf: isPdf(b), password: str(widget.p.x, 'pass'), page: widget.part, wide: widget.wide);
      } catch (_) {
        return null;
      }
    }();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: image,
    builder: (c, f) => f.data != null
        ? ClipRRect(borderRadius: BorderRadius.circular(6), child: RawImage(image: f.data, fit: widget.fit))
        : f.connectionState != ConnectionState.done
        ? const SizedBox()
        : widget.part > 0
        ? const SizedBox()
        : PaperDrawing(lifeLook(widget.p.kind, c.look).$2, card: widget.p.kind.isId),
  );
}

/// A page that is not saved yet.
class _Page extends StatefulWidget {
  const _Page(this.bytes, {this.pass = ''});
  final Uint8List bytes;
  final String pass;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  late final image = pictureOf(widget.bytes, pdf: isPdf(widget.bytes), password: widget.pass, wide: 600).then<ui.Image?>((i) => i, onError: (_) => null);
  @override
  Widget build(BuildContext context) => FutureBuilder(future: image, builder: (c, f) => f.data == null ? PaperDrawing(c.look.primary) : ClipRRect(borderRadius: BorderRadius.circular(8), child: RawImage(image: f.data, fit: BoxFit.contain)));
}

/// All pages on the whole screen, to read and to zoom.
void _look(BuildContext context, Paper p) => showPapers(context, [p], p.name);

/// Several documents, one after the other, to show to someone. IDs ask for the lock first.
Future<void> showPapers(BuildContext context, List<Paper> all, String title) async {
  final app = context.act, look = context.look, nav = Navigator.of(context, rootNavigator: true);
  if (all.any((p) => p.kind.isId) && app.device.locks && !app.unlocked && await app.unlock() == Unlocked.refused) return;
  nav.push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (c) => Sorted(
        app: app,
        child: Scaffold(
          backgroundColor: look.back,
          body: SafeArea(
            child: Column(
              children: [
                Padding(padding: const EdgeInsets.fromLTRB(16, 8, 8, 8), child: Row(children: [Expanded(child: Txt(title, size: 19, weight: 600, lines: 1)), Key2(Ico.x, 'Close', () => Navigator.pop(c))])),
                Expanded(child: _Pages(all)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Pages extends StatefulWidget {
  const _Pages(this.all);
  final List<Paper> all;
  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  int parts = 3;
  @override
  Widget build(BuildContext context) {
    final all = widget.all, wide = min(2000, (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context) * 1.5).round()), pdf = all.any((p) => p.pages.any((x) => x.endsWith('.pdf')));
    return InteractiveViewer(
      maxScale: 6,
      constrained: true,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 24),
        children: [
          for (final p in all) ...[
            if (all.length > 1) Padding(padding: const EdgeInsets.fromLTRB(6, 10, 6, 8), child: Txt(p.name, weight: 550)),
            if (p.pages.isEmpty) SizedBox(height: 200, child: PaperDrawing(lifeLook(p.kind, context.look).$2, card: p.kind.isId)),
            for (final (i, x) in p.pages.indexed)
              for (var part = 0; part < (x.endsWith('.pdf') ? parts : 1); part++) Padding(padding: const EdgeInsets.only(bottom: 10), child: PaperPicture(p, i, part: part, wide: wide, fit: BoxFit.fitWidth)),
          ],
          if (pdf && parts < 40) Link('More pages', () => setState(() => parts += 5), middle: true),
        ],
      ),
    );
  }
}
