import 'dart:async';

import 'package:flutter/services.dart';

import 'app.dart';
import 'book.dart';
import 'core/json.dart';
import 'core/renewals.dart';
import 'guide.dart';
import 'hello.dart';
import 'icons.dart';
import 'look.dart';
import 'locked.dart';
import 'pages/documents.dart';
import 'pages/find.dart';
import 'pages/money.dart';
import 'pages/home.dart';
import 'pages/payments.dart';
import 'pages/plan.dart';
import 'pages/car.dart';
import 'pages/renewals.dart';
import 'pages/review.dart';
import 'pages/setup.dart';
import 'pages/today.dart';
import 'parts.dart';
import 'sheets/add.dart';
import 'sheets/car.dart';
import 'sheets/missing.dart';
import 'sheets/offered.dart';
import 'sheets/ours.dart' show openSettle;
import 'sheets/others.dart';
import 'sheets/paper.dart';
import 'sheets/pay.dart';
import 'sheets/payment.dart';
import 'sheets/quick.dart';
import 'sheets/renewal.dart';
import 'say.dart';
import 'ui.dart';

class SortedApp extends StatelessWidget {
  const SortedApp(this.app, {super.key, this.hello = true});
  final App app;

  /// Whether the opening screen shows.
  final bool hello;
  @override
  Widget build(BuildContext context) => Sorted(
    app: app,
    child: Builder(
      builder: (context) {
        // Looked at here so that the app turns when the phone does.
        MediaQuery.maybePlatformBrightnessOf(context);
        final look = context.app.dark ? Look.night : Look.day;
        return MaterialApp(
          title: 'Sorted',
          debugShowCheckedModeBanner: false,
          theme: look.theme,
          themeAnimationDuration: const Duration(milliseconds: 300),
          // Above the sheets as well, which are pages of their own.
          builder: (context, child) => Locked(child: child!),
          home: AnnotatedRegion(
            value: (look.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: look.panel, systemNavigationBarIconBrightness: look.dark ? Brightness.light : Brightness.dark, systemNavigationBarContrastEnforced: false),
            // A new language builds everything anew.
            child: Shell(key: ValueKey(language), hello: hello),
          ),
        );
      },
    ),
  );
}

/// The bar: the parts that are switched on, around the button that adds something, which is null here.
List<(Tab, Ico, String)?> _tabs(App app) => [
  (Tab.today, Ico.sun, 'Today'),
  if (app.shows(Part.money)) (Tab.home, Ico.wallet, 'Money'),
  null,
  if (app.shows(Part.renewals)) (Tab.renewals, Ico.cal, 'Renewals') else if (app.shows(Part.vehicle)) (Tab.car, Ico.car, 'Vehicle'),
  if (app.shows(Part.documents)) (Tab.documents, Ico.doc, 'Documents'),
];
const _moneyPages = [(Tab.home, 'Overview'), (Tab.payments, 'Payments'), (Tab.plan, 'Plan'), (Tab.review, 'Review')];
bool _isOn(App app, Tab t) => t == app.tab || t == Tab.home && moneyTabs.contains(app.tab) || t == Tab.renewals && app.tab == Tab.car;
void _open(App app, Tab t) => switch (t) {
  Tab.payments => app.openList(const Filter()),
  Tab.plan => app.goPlan(Plan.overview),
  _ => app.go(t),
};

/// The frame around the pages: search on top, the bar below or, on a wide window, at the side.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.hello});
  final bool hello;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  final words = TextEditingController(), box = FocusNode();
  late bool hello = widget.hello;
  late final app = context.act;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    app.ask.addListener(_asked);
    app.addListener(_emptied);
    box.addListener(() {
      if (box.hasFocus && app.tab != Tab.find) app.go(Tab.find);
    });
    if (!hello) app.open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    app.ask.removeListener(_asked);
    app.removeListener(_emptied);
    words.dispose();
    box.dispose();
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (app.skin == Skin.phone) app.skinned();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) app.left();
    if (s == AppLifecycleState.hidden || s == AppLifecycleState.inactive) app.coming();
    if (s == AppLifecycleState.resumed) app.resumed();
  }

  /// Leaving the search clears its box.
  void _emptied() {
    if (app.tab == Tab.find || words.text.isEmpty && !box.hasFocus) return;
    words.clear();
    box.unfocus();
  }

  void _asked() {
    final id = app.ask.value;
    if (id.isEmpty) return;
    app.ask.value = '';
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (id.startsWith(renewPref)) {
        if (app.book.renewal(id.substring(renewPref.length)) case final r?) openRenewal(context, r.id);
        return;
      }
      if (id == 'settle' || id == 'askhome') return openSettle(context, ask: id == 'askhome');
      if (id.startsWith('fill:')) return openFillOf(context, id.substring(5));
      final e = app.book.all.where((e) => e.id == id || e.alert?.id == id).firstOrNull;
      if (id == 'quick') return unawaited(openQuick(context));
      if (id == 'offered') return unawaited(openOffered(context));
      if (id == 'gaps') return openGaps(context);
      if (id == 'pay') return openPay(context);
      if (id == 'photo') return app.shows(Part.documents) ? unawaited(addPaper(context, camera: true)) : openAdd(context);
      if (e != null || id == 'add') openPayment(context, e);
    });
  }

  void _set(String s) {
    words.value = TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
    app.search(s);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.app, wide = MediaQuery.sizeOf(context).width >= 760, keys = MediaQuery.viewInsetsOf(context).bottom > 0;
    final frame = Scaffold(
      resizeToAvoidBottomInset: true,
      body: Row(
        children: [
          if (wide && a.opened) const _Side(),
          Expanded(
            child: Stack(
              children: [
                if (a.opened)
                  Column(
                    children: [
                      _Top(words, box, _set),
                      if (a.sample) const _SampleBar(),
                      if (moneyTabs.contains(a.tab)) const _MoneyBar(),
                      Expanded(child: _Page(wide: wide, set: _set)),
                    ],
                  ),
                Positioned(left: 14, right: 14, bottom: wide ? 20 : 12, child: const _Toast()),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide || keys || !a.opened ? null : const _Bar(),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): box.requestFocus,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): box.requestFocus,
        const SingleActivator(LogicalKeyboardKey.escape): a.back,
      },
      child: PopScope(
        canPop: a.tab == Tab.today && !(a.guide != null && !a.sample),
        onPopInvokedWithResult: (gone, _) {
          if (!gone && (a.guide == null || a.sample)) a.back();
        },
        child: Stack(
          children: [
            Focus(autofocus: true, child: a.opened && a.guide != null && !a.sample ? const Guide() : frame),
            if (hello)
              Positioned.fill(
                child: Hello(
                  load: () async {
                    await app.open();
                    await WidgetsBinding.instance.endOfFrame;
                    return app.guide == null && app.tab == Tab.today && app.ask.value.isEmpty;
                  },
                  done: () => setState(() => hello = false),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Says that nothing here is real, with the way out.
class _SampleBar extends StatelessWidget {
  const _SampleBar();
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return Center(
      heightFactor: 1,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 688),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        padding: const EdgeInsets.only(left: 14, right: 12),
        decoration: BoxDecoration(color: l.primary.withValues(alpha: .13), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [const Expanded(child: Txt('Sample data', size: 15, weight: 500)), Link('Use my own', context.act.leaveSample)]),
      ),
    );
  }
}

class _Top extends StatelessWidget {
  const _Top(this.words, this.box, this.set);
  final TextEditingController words;
  final FocusNode box;
  final ValueChanged<String> set;
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, find = app.tab == Tab.find, due = app.device.captures && !app.book.reads || app.book.s['syncError'] is String && app.book.s['syncError'] != '' || str(map(app.book.s, 'backup'), 'error').isNotEmpty;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 10, 10, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: words,
                  focusNode: box,
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  onChanged: app.search,
                  style: type(16, color: l.text, height: 1.3),
                  decoration: InputDecoration(
                    hintText: say('Search anything'),
                    hintStyle: type(16, color: l.quiet, height: 1.3),
                    filled: true,
                    fillColor: l.panel,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    prefixIcon: Padding(padding: const EdgeInsets.only(left: 16, right: 10), child: Center(widthFactor: 1, heightFactor: 1, child: Sign(Ico.search, color: l.quiet))),
                    prefixIconConstraints: const BoxConstraints(minHeight: 46),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Key2(find ? Ico.x : Ico.gear, find ? 'Close search' : 'Setup', () => find ? app.back() : app.go(Tab.setup), dot: due && !find, on: app.tab == Tab.setup),
            ],
          ),
        ),
      ),
    );
  }
}

/// The pages of Money, as buttons at the top of each of them.
class _MoneyBar extends StatelessWidget {
  const _MoneyBar();
  @override
  Widget build(BuildContext context) {
    final app = context.app, waiting = app.book.toReview.length + app.book.ownPairs.length;
    return Center(
      heightFactor: 1,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 720),
        height: 52,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          children: [
            for (final (t, name) in _moneyPages)
              Padding(
                padding: const EdgeInsets.only(right: 7),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Pill(name, () => _open(app, t), on: t == app.tab || t == Tab.home && app.tab == Tab.money),
                    if (t == Tab.review && waiting > 0) Positioned(right: 5, top: 4, child: Semantics(label: say('$waiting to sort'), child: Dot(context.look.violet))),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The open page. Each has its own place in the scroll, and moves in when it is opened.
class _Page extends StatefulWidget {
  const _Page({required this.wide, required this.set});
  final bool wide;
  final ValueChanged<String> set;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  var scroll = ScrollController();
  int visit = 0;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (app.visit != visit) {
      visit = app.visit;
      final old = scroll;
      scroll = ScrollController();
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    return LayoutBuilder(
      builder: (context, c) {
        final side = c.maxWidth > 720 ? (c.maxWidth - 688) / 2 : 16.0, pad = EdgeInsets.fromLTRB(side, 8, side, widget.wide ? 40 : 28);
        return Enter(
          key: ValueKey(visit),
          dx: app.move * 22,
          dy: app.move == 0 ? 10 : 0,
          child: app.tab == Tab.payments
              ? PaymentsPage(scroll: scroll, pad: pad)
              : SingleChildScrollView(
                  controller: scroll,
                  padding: pad,
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: switch (app.tab) {
                      Tab.today => todayPage(context),
                      Tab.renewals => renewalsPage(context),
                      Tab.car => carPage(context),
                      Tab.documents => documentsPage(context),
                      Tab.home => homePage(context),
                      Tab.money => moneyPage(context),
                      Tab.find => [FindPage(set: widget.set)],
                      Tab.plan => planPage(context),
                      Tab.review => const [ReviewPage()],
                      Tab.setup => setupPage(context),
                      Tab.payments => const [],
                    },
                  ),
                ),
        );
      },
    );
  }
}

Widget _add(BuildContext context) => Press(
  onTap: () => openAdd(context),
  label: 'Add something',
  scale: .9,
  radius: 18,
  child: Container(width: 52, height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: context.look.button, borderRadius: BorderRadius.circular(18)), child: const Sign(Ico.plus, color: Colors.white)),
);

class _Bar extends StatelessWidget {
  const _Bar();
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, tabs = _tabs(app), at = tabs.indexWhere((t) => t != null && _isOn(app, t.$1)), ms = context.still ? 0 : 360;
    return Container(
      padding: EdgeInsets.fromLTRB(10, 8, 10, 8 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(color: l.panel, borderRadius: const BorderRadius.vertical(top: Radius.circular(22)), border: Border(top: BorderSide(color: l.rule))),
      child: SizedBox(
        height: 54,
        child: Stack(
          children: [
            AnimatedOpacity(
              opacity: at < 0 ? 0 : 1,
              duration: Duration(milliseconds: ms ~/ 2),
              child: AnimatedAlign(
                alignment: Alignment(at < 0 ? -1 : -1 + at * 2 / (tabs.length - 1), -1),
                duration: Duration(milliseconds: ms),
                curve: soft,
                child: FractionallySizedBox(widthFactor: 1 / tabs.length, child: Center(heightFactor: 1, child: Container(width: 54, height: 30, decoration: BoxDecoration(color: l.primary.withValues(alpha: .15), borderRadius: BorderRadius.circular(15))))),
              ),
            ),
            Row(
              children: [
                for (final (i, t) in tabs.indexed)
                  Expanded(
                    child: t == null
                        ? Center(child: _add(context))
                        : Press(
                            onTap: () => _open(app, t.$1),
                            selected: i == at,
                            label: t.$3,
                            firm: false,
                            child: SizedBox.expand(
                              child: Column(children: [SizedBox(height: 30, child: Center(child: Sign(t.$2, size: 22, color: i == at ? l.primary : l.quiet))), const SizedBox(height: 3), FittedBox(fit: BoxFit.scaleDown, child: Txt(t.$3, size: 12.5, height: 1.2, weight: 500, color: i == at ? l.primary : l.quiet))]),
                            ),
                          ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The same on a wide window, at the left.
class _Side extends StatelessWidget {
  const _Side();
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look;
    return Container(
      width: 92,
      color: l.panel,
      padding: EdgeInsets.fromLTRB(7, MediaQuery.paddingOf(context).top + 14, 7, 14),
      child: Column(
        children: [
          _add(context),
          const SizedBox(height: 14),
          for (final t in _tabs(app))
            if (t != null)
              Press(
                onTap: () => _open(app, t.$1),
                selected: _isOn(app, t.$1),
                label: t.$3,
                firm: false,
                child: Container(
                  width: double.infinity,
                  height: 64,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(color: _isOn(app, t.$1) ? l.primary.withValues(alpha: .13) : null, borderRadius: BorderRadius.circular(16)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Sign(t.$2, size: 22, color: _isOn(app, t.$1) ? l.primary : l.quiet), const SizedBox(height: 5), FittedBox(fit: BoxFit.scaleDown, child: Txt(t.$3, size: 13, height: 1.2, weight: 500, color: _isOn(app, t.$1) ? l.primary : l.quiet))]),
                ),
              ),
        ],
      ),
    );
  }
}

/// Says what was just done or tagged along, with a way back.
class _Toast extends StatelessWidget {
  const _Toast();
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, t = app.tagged, d = app.done;
    return AnimatedSwitcher(
      duration: Duration(milliseconds: context.still ? 0 : 260),
      switchInCurve: soft,
      child: t == null && d == null
          ? const SizedBox(width: double.infinity)
          : Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 560),
                padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 6))]),
                child: Semantics(
                  liveRegion: true,
                  child: d != null ? Row(children: [Expanded(child: Txt(d.text, size: 15, height: 1.35)), if (d.undo != null) Link('Undo', app.undoDone), Key2(Ico.x, 'Close', app.hideToast)]) : Row(children: [Expanded(child: Txt('${t!.count} more like ${t.like.isEmpty ? 'this' : t.like} tagged ${categoryName(t.category)}', size: 15, height: 1.35)), Link('See', () => openTagged(context)), const SizedBox(width: 12), Link('Undo', app.undoTagged), const SizedBox(width: 6)]),
                ),
              ),
            ),
    );
  }
}
