import 'package:flutter/services.dart';

import 'app.dart';
import 'book.dart';
import 'guide.dart';
import 'hello.dart';
import 'icons.dart';
import 'look.dart';
import 'pages/find.dart';
import 'pages/money.dart';
import 'pages/home.dart';
import 'pages/payments.dart';
import 'pages/plan.dart';
import 'pages/review.dart';
import 'pages/setup.dart';
import 'parts.dart';
import 'sheets/others.dart';
import 'sheets/payment.dart';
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
        final look = context.app.dark ? Look.night : Look.day;
        return MaterialApp(
          title: 'Sorted',
          debugShowCheckedModeBanner: false,
          theme: look.theme,
          themeAnimationDuration: const Duration(milliseconds: 300),
          home: AnnotatedRegion(
            value: (look.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: look.panel, systemNavigationBarContrastEnforced: false),
            // A new language builds everything anew.
            child: Shell(key: ValueKey(language), hello: hello),
          ),
        );
      },
    ),
  );
}

const _tabs = [(Tab.home, Ico.home, 'Home'), (Tab.payments, Ico.list, 'Payments'), null, (Tab.plan, Ico.target, 'Plan'), (Tab.review, Ico.tag, 'Review')];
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
  void didChangeAppLifecycleState(AppLifecycleState s) {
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final e = app.book.all.where((e) => e.id == id || e.alert?.id == id).firstOrNull;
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
        canPop: a.tab == Tab.home && !(a.guide != null && !a.sample),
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
                    return app.guide == null && app.tab == Tab.home && app.ask.value.isEmpty;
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
    final app = context.app, l = context.look, find = app.tab == Tab.find, due = app.device.captures && !app.book.reads || app.book.s['syncError'] is String && app.book.s['syncError'] != '';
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
  onTap: () => openPayment(context, null),
  label: 'Add an expense',
  scale: .9,
  radius: 18,
  child: Container(width: 52, height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: context.look.button, borderRadius: BorderRadius.circular(18)), child: const Sign(Ico.plus, color: Colors.white)),
);

/// The icon of a tab, with a count of what waits there.
class _TabIcon extends StatelessWidget {
  const _TabIcon(this.icon, this.on, this.waiting);
  final Ico icon;
  final bool on;
  final int waiting;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Sign(icon, size: 22, color: on ? l.primary : l.quiet),
        if (waiting > 0) Positioned(right: -5, top: -3, child: Semantics(label: say('$waiting to sort'), child: Container(width: 9, height: 9, decoration: BoxDecoration(color: l.violet, shape: BoxShape.circle, border: Border.all(color: l.panel, width: 1.5))))),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar();
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, at = _tabs.indexWhere((t) => t?.$1 == app.tab), ms = context.still ? 0 : 360, waiting = app.book.toReview.length;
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
                alignment: Alignment(at < 0 ? -1 : -1 + at / 2, -1),
                duration: Duration(milliseconds: ms),
                curve: soft,
                child: FractionallySizedBox(widthFactor: .2, child: Center(heightFactor: 1, child: Container(width: 54, height: 30, decoration: BoxDecoration(color: l.primary.withValues(alpha: .15), borderRadius: BorderRadius.circular(15))))),
              ),
            ),
            Row(
              children: [
                for (final t in _tabs)
                  Expanded(
                    child: t == null
                        ? Center(child: _add(context))
                        : Press(
                            onTap: () => _open(app, t.$1),
                            selected: t.$1 == app.tab,
                            label: t.$3,
                            firm: false,
                            child: SizedBox.expand(
                              child: Column(children: [SizedBox(height: 30, child: Center(child: _TabIcon(t.$2, t.$1 == app.tab, t.$1 == Tab.review ? waiting : 0))), const SizedBox(height: 3), Txt(t.$3, size: 12.5, height: 1.2, weight: 500, color: t.$1 == app.tab ? l.primary : l.quiet)]),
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

/// The same five on a wide window, at the left.
class _Side extends StatelessWidget {
  const _Side();
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, waiting = app.book.toReview.length;
    return Container(
      width: 92,
      color: l.panel,
      padding: EdgeInsets.fromLTRB(10, MediaQuery.paddingOf(context).top + 14, 10, 14),
      child: Column(
        children: [
          _add(context),
          const SizedBox(height: 14),
          for (final t in _tabs)
            if (t != null)
              Press(
                onTap: () => _open(app, t.$1),
                selected: t.$1 == app.tab,
                label: t.$3,
                firm: false,
                child: Container(
                  width: double.infinity,
                  height: 64,
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(color: t.$1 == app.tab ? l.primary.withValues(alpha: .13) : null, borderRadius: BorderRadius.circular(16)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [_TabIcon(t.$2, t.$1 == app.tab, t.$1 == Tab.review ? waiting : 0), const SizedBox(height: 5), Txt(t.$3, size: 13, height: 1.2, weight: 500, color: t.$1 == app.tab ? l.primary : l.quiet)]),
                ),
              ),
        ],
      ),
    );
  }
}

/// Says what was just tagged along, with a way back.
class _Toast extends StatelessWidget {
  const _Toast();
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look, t = app.tagged;
    return AnimatedSwitcher(
      duration: Duration(milliseconds: context.still ? 0 : 260),
      switchInCurve: soft,
      child: t == null
          ? const SizedBox(width: double.infinity)
          : Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 560),
                padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                decoration: BoxDecoration(color: l.lift, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 6))]),
                child: Semantics(
                  liveRegion: true,
                  child: Row(children: [Expanded(child: Txt('${t.count} more like ${t.like.isEmpty ? 'this' : t.like} tagged ${categoryName(t.category)}', size: 15, height: 1.35)), Link('See', () => openTagged(context)), const SizedBox(width: 12), Link('Undo', app.undoTagged), const SizedBox(width: 6)]),
                ),
              ),
            ),
    );
  }
}
