import 'package:material_ui/material_ui.dart';

import 'book.dart';
import 'core/categories.dart' show bankFees, cardEmi, cash, homeCare, ownLook, taxes;
import 'icons.dart';

// The calm look: soft navy, one blue, flat surfaces and muted category colours. No gradients, glow or outlines.

Color _c(double h, double s, double l) => HSLColor.fromAHSL(1, h, s / 100, l / 100).toColor();

class Look extends ThemeExtension<Look> {
  const Look({required this.dark, required this.back, required this.panel, required this.lift, required this.text, required this.text2, required this.quiet, required this.primary, required this.button, required this.link, required this.violet, required this.good, required this.bad, required this.warn, required this.rule, required this.hues});
  final bool dark;
  final Color back, panel, lift, text, text2, quiet, primary, button, link, violet, good, bad, warn, rule;
  final Map<String, Color> hues;
  Color hue(String n) => hues[n]!;

  static final night = Look(
    dark: true, back: _c(220, 20, 9), panel: _c(220, 17, 13), lift: _c(220, 15, 18), text: _c(218, 18, 86), text2: _c(218, 12, 72), quiet: _c(218, 10, 62), primary: _c(215, 58, 67), button: _c(217, 44, 46), link: _c(215, 58, 70),
    violet: _c(256, 36, 71), good: _c(156, 32, 58), bad: _c(4, 56, 71), warn: _c(38, 48, 65), rule: _c(220, 13, 17),
    hues: {'grey': _c(220, 9, 55), 'mauve': _c(290, 24, 64), 'orange': _c(22, 42, 64), 'amber': _c(40, 42, 64), 'sand': _c(44, 26, 62), 'green': _c(140, 28, 60), 'teal': _c(172, 30, 56), 'cyan': _c(190, 34, 58), 'sky': _c(200, 40, 63), 'blue': _c(212, 46, 65), 'indigo': _c(234, 42, 71), 'pink': _c(322, 32, 68), 'rose': _c(350, 42, 70)},
  );
  static final day = Look(
    dark: false, back: _c(220, 22, 96.5), panel: _c(0, 0, 100), lift: _c(220, 18, 94), text: _c(220, 22, 20), text2: _c(220, 10, 38), quiet: _c(220, 9, 42), primary: _c(215, 52, 50), button: _c(217, 44, 46), link: _c(215, 56, 42),
    violet: _c(256, 32, 56), good: _c(156, 42, 32), bad: _c(4, 50, 48), warn: _c(34, 60, 36), rule: _c(220, 16, 94),
    hues: {'grey': _c(220, 8, 56), 'mauve': _c(290, 26, 46), 'orange': _c(22, 44, 46), 'amber': _c(40, 44, 46), 'sand': _c(42, 30, 46), 'green': _c(140, 32, 38), 'teal': _c(174, 38, 35), 'cyan': _c(192, 42, 38), 'sky': _c(202, 48, 42), 'blue': _c(212, 48, 46), 'indigo': _c(234, 40, 56), 'pink': _c(322, 34, 50), 'rose': _c(350, 44, 52)},
  );

  /// The icon and colour you chose for a category.
  (Ico, Color)? _own(String c) {
    final x = ownLook(c), i = Ico.values.asNameMap()[x?['icon']], h = hues[x?['hue']], was = _known(c);
    return i == null && h == null ? null : (i ?? was?.$1 ?? Ico.tag, h ?? was?.$2 ?? violet);
  }

  /// The icon and colour that a built-in category starts with.
  (Ico, Color)? _known(String c) => switch (c) {
    'Eating out and delivery' => (Ico.food, hue('orange')),
    'Shopping' => (Ico.bag, violet),
    'Groceries' => (Ico.cart, hue('green')),
    loose => (Ico.dots, hue('mauve')),
    'Rent' => (Ico.key, hue('cyan')),
    'Car loan EMI' => (Ico.car, hue('blue')),
    'Insurance' => (Ico.shield, hue('teal')),
    internet => (Ico.wifi, hue('indigo')),
    subscriptions => (Ico.laptop, violet),
    rentals => (Ico.bed, hue('sand')),
    'Fuel' => (Ico.fuel, hue('amber')),
    'Car' => (Ico.car, hue('orange')),
    'Cabs' => (Ico.cab, hue('cyan')),
    'Public transport' => (Ico.bus, hue('teal')),
    'Trips' => (Ico.plane, hue('sky')),
    'Entertainment' => (Ico.film, hue('rose')),
    // Budget lines of older files.
    'Internet, rentals, subscriptions' => (Ico.wifi, hue('indigo')),
    'Fuel and car' => (Ico.car, hue('amber')),
    'Travel and entertainment' => (Ico.plane, hue('sky')),
    'Health' => (Ico.heart, hue('rose')),
    'Household bills' => (Ico.bolt, hue('sand')),
    'Education' => (Ico.cap, hue('blue')),
    'Personal care' => (Ico.cut, hue('pink')),
    'Gifts and donations' => (Ico.gift, hue('green')),
    homeCare => (Ico.tool, hue('sand')),
    'Kids' => (Ico.pram, hue('pink')),
    'Pets' => (Ico.paw, hue('teal')),
    'Fitness' => (Ico.gym, hue('green')),
    cardEmi => (Ico.cal, hue('blue')),
    bankFees => (Ico.doc, hue('grey')),
    taxes => (Ico.work, hue('mauve')),
    cash => (Ico.wallet, hue('green')),
    'Wedding' => (Ico.star, hue('pink')),
    'House move' => (Ico.key, hue('sand')),
    'One-off purchase' => (Ico.star, primary),
    'One-off money back' => (Ico.star, good),
    noDetails => (Ico.wallet, hue('grey')),
    'To confirm' => (Ico.alert, warn),
    'Salary' => (Ico.wallet, good),
    'Interest' => (Ico.up, good),
    'Investment' => (Ico.up, hue('teal')),
    'Investment money back' => (Ico.down, hue('teal')),
    _ => null,
  };
  (Ico, Color)? sign(String c) => _own(c) ?? _known(c) ?? (c.endsWith('family') && (c.startsWith('Sent to') || c.startsWith('From')) ? (Ico.heart, hue('pink')) : null);
  Ico iconOf(String category) => sign(category)?.$1 ?? Ico.tag;
  Color of(String category) => sign(category)?.$2 ?? hue('grey');
  (Ico, Color) signFor(String c) => sign(c) ?? (Ico.wallet, quiet);
  (Ico, Color) signOf(Entry e) =>
      sign(e.category) ??
      (!e.out && e.group != Group.transfer
          ? (Ico.down, good)
          : !e.spending || e.group == Group.transfer
          ? (Ico.swap, quiet)
          : e.category.isNotEmpty
          ? (Ico.tag, violet)
          : (Ico.alert, warn));

  ThemeData get theme => ThemeData(
    brightness: dark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: back,
    colorScheme: ColorScheme.fromSeed(seedColor: primary, brightness: dark ? Brightness.dark : Brightness.light, primary: primary, surface: panel, onSurface: text, error: bad),
    fontFamily: 'Gantari',
    splashFactory: NoSplash.splashFactory,
    highlightColor: lift.withValues(alpha: .6),
    hoverColor: lift.withValues(alpha: .4),
    extensions: [this],
    textSelectionTheme: TextSelectionThemeData(cursorColor: primary, selectionColor: primary.withValues(alpha: .3), selectionHandleColor: primary),
  );

  @override
  Look copyWith() => this;
  @override
  Look lerp(Look? other, double t) => t < .5 || other == null ? this : other;
}

extension LookOf on BuildContext {
  Look get look => Theme.of(this).extension<Look>()!;

  /// True when the device asks for no movement.
  bool get still => MediaQuery.disableAnimationsOf(this);
}

/// Text in the app's font. The weight is set on the variable font as well.
TextStyle type(double size, {double weight = 400, Color? color, double height = 1.5, double spacing = 0}) => TextStyle(
  fontFamily: 'Gantari',
  fontFamilyFallback: const ['Rupee', 'Devanagari'],
  fontSize: size,
  fontWeight: weight >= 550 ? FontWeight.w600 : weight >= 500 ? FontWeight.w500 : FontWeight.w400,
  fontVariations: [FontVariation('wght', weight)],
  color: color,
  height: height,
  letterSpacing: spacing * size,
  fontFeatures: const [FontFeature.tabularFigures()],
);

const soft = Cubic(.2, .75, .25, 1);
