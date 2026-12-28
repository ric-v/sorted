import '../app.dart';
import '../book.dart';
import '../core/categories.dart' show groupOf, isFamily, lookId, ownLook, startCategories;
import '../core/json.dart';
import '../device/device.dart' show newCategoryLimit;
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import '../words.dart';
import 'sheet.dart';

// Your categories: new ones, and the name, icon, colour and place of each.

/// A category as a picture button.
class CategoryTile {
  const CategoryTile(this.icon, this.color, this.text, this.tap, {this.on = false});
  CategoryTile.of(Look l, String c, this.tap, {this.on = false}) : icon = l.sign(c)?.$1 ?? Ico.tag, color = l.sign(c)?.$2 ?? l.violet, text = shortName(c);
  final Ico icon;
  final Color color;
  final String text;
  final VoidCallback tap;
  final bool on;
}

/// Picture buttons, four in a row.
class CategoryTiles extends StatelessWidget {
  const CategoryTiles(this.tiles, {super.key});
  final List<CategoryTile> tiles;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return LayoutBuilder(
      builder: (_, c) {
        // The longest single word, "Subscriptions", has to fit on one line.
        final w = (c.maxWidth / 4).floorToDouble(), size = (w / 6.6).clamp(9.5, 13).toDouble();
        return Wrap(
          runSpacing: 14,
          children: [
            for (final x in tiles)
              SizedBox(
                width: w,
                height: 90,
                child: Press(
                  onTap: x.tap,
                  firm: false,
                  selected: x.on,
                  label: x.text,
                  scale: .92,
                  child: Column(children: [Badge(x.icon, x.color, size: 50, filled: x.on), const SizedBox(height: 7), Txt(x.text, size: size, height: 1.25, spacing: -.015, weight: x.on ? 550 : 400, color: x.on ? l.text : l.quiet, align: TextAlign.center, lines: 2)]),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// All your categories, each one a tap away from being changed. Hidden ones are below.
class OwnCategories extends StatelessWidget {
  const OwnCategories({super.key});
  @override
  Widget build(BuildContext context) {
    final b = context.app.book, l = context.look, off = [for (final c in b.allCategories) if (!b.categories.contains(c)) c];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryTiles([CategoryTile(Ico.plus, l.primary, 'New', () => openCategory(context)), for (final c in b.categories) CategoryTile.of(l, c, () => openCategory(context, c))]),
          if (off.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Txt.quiet('Hidden'),
            const SizedBox(height: 10),
            Opacity(opacity: .6, child: CategoryTiles([for (final c in off) CategoryTile.of(l, c, () => openCategory(context, c))])),
          ],
        ],
      ),
    );
  }
}

void openOwnCategories(BuildContext context) => openSheet(context, (_) => const [SheetTop('Your categories', above: 'Tap one to change it'), OwnCategories()]);

/// Makes a category, or changes [category]. Gives back the key of a new one.
Future<String?> openCategory(BuildContext context, [String? category]) async {
  String? made;
  await openSheet(context, (_) => [_Edit(category, (c) => made = c)]);
  return made;
}

const _icons = [
  Ico.tag, Ico.food, Ico.cup, Ico.cake, Ico.cart, Ico.bag, Ico.shirt, Ico.gift, Ico.key, Ico.bed, Ico.bolt, Ico.drop, Ico.wifi, Ico.phone, Ico.laptop, Ico.tool, Ico.car, Ico.cab, Ico.bike, Ico.bus, Ico.fuel, Ico.plane, Ico.globe, Ico.film, Ico.music, Ico.game, Ico.prize, //
  Ico.heart, Ico.pill, Ico.gym, Ico.cut, Ico.pram, Ico.paw, Ico.leaf, Ico.split, Ico.book, Ico.cap, Ico.work, Ico.lamp, Ico.star, Ico.sun, Ico.cam, Ico.bell, Ico.wallet, Ico.shield,
];
const _iconNames = {
  Ico.tag: 'Label', Ico.food: 'Food', Ico.cup: 'Coffee', Ico.cake: 'Cake', Ico.cart: 'Cart', Ico.bag: 'Shopping bag', Ico.shirt: 'Clothes', Ico.gift: 'Gift', Ico.key: 'House', Ico.bed: 'Bed', Ico.bolt: 'Electricity', Ico.drop: 'Water', Ico.wifi: 'Internet', Ico.phone: 'Phone', Ico.laptop: 'Computer', Ico.tool: 'Repairs', Ico.car: 'Car', Ico.cab: 'Taxi', Ico.bike: 'Bicycle', Ico.bus: 'Bus', Ico.fuel: 'Fuel', Ico.plane: 'Travel', Ico.globe: 'World', Ico.film: 'Film', Ico.music: 'Music', Ico.game: 'Games', Ico.prize: 'Trophy', //
  Ico.heart: 'Heart', Ico.pill: 'Medicine', Ico.gym: 'Gym', Ico.cut: 'Scissors', Ico.pram: 'Baby', Ico.paw: 'Pet', Ico.leaf: 'Plant', Ico.split: 'People', Ico.book: 'Book', Ico.cap: 'Education', Ico.work: 'Work', Ico.lamp: 'Lamp', Ico.star: 'Star', Ico.sun: 'Sun', Ico.cam: 'Camera', Ico.bell: 'Bell', Ico.wallet: 'Wallet', Ico.shield: 'Shield',
};

/// Names that a category of yours cannot have, because the app uses them for something else.
final _taken = {for (final c in [...startCategories, 'Money in', 'Card bill']) if (groupOf(c) != 'everyday' && !builtIn.contains(c)) ...{c.toLowerCase(), plainName(c).toLowerCase()}};

class _Edit extends StatefulWidget {
  const _Edit(this.category, this.made);
  final String? category;
  final ValueChanged<String> made;
  @override
  State<_Edit> createState() => _EditState();
}

class _EditState extends State<_Edit> {
  late final c = widget.category;
  late final text = TextEditingController(text: c == null ? '' : categoryName(c!));
  Ico? icon;
  String? hue;
  late bool oneOff = c != null && groupOf(c!) == 'one_off';
  bool moving = false, busy = false;
  String wrong = '';
  bool get mine => c == null || !builtIn.contains(c) && !isFamily(c!);

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  /// A colour that few other categories have, for a new one.
  String _free(Look l, Book b) {
    final n = {for (final h in l.hues.keys) if (h != 'grey') h: 0};
    for (final c in b.categories) {
      final h = l.hues.entries.where((x) => x.value == l.sign(c)?.$2).firstOrNull?.key;
      if (n.containsKey(h)) n[h!] = n[h]! + 1;
    }
    return sorted(n.entries, (a, b) => a.value - b.value).first.key;
  }

  Future<void> _save(Book b, Look l) async {
    final d = context.act.device, nav = Navigator.of(context), name = text.text.trim().replaceAll(RegExp(r'\s+'), ' '), low = name.toLowerCase();
    if (name.length < 2) return setState(() => wrong = 'Enter a name.');
    final same = b.allCategories.where((x) => x != c && {categoryName(x).toLowerCase(), shortName(x).toLowerCase()}.contains(low)).firstOrNull;
    if (same != null) return setState(() => wrong = b.hidden.contains(same) ? 'You have “${categoryName(same)}” already. It is hidden: tap it in Your categories to show it again.' : 'You have “${categoryName(same)}” already.');
    if (_taken.contains(low) || RegExp(r'^(sent to|from) (.+ )?family$').hasMatch(low)) return setState(() => wrong = 'The app uses this name for something else. Choose another one.');
    if (busy) return;
    busy = true;
    var key = c ?? name;
    if (c == null) {
      // A name that another category had before it was renamed stays with that one.
      final used = {for (final x in b.allCategories) x.toLowerCase()};
      for (var i = 2; used.contains(key.toLowerCase()); i++) {
        key = '$name $i';
      }
    }
    final ok =
        (c != null || await d.category(key)) &&
        await d.pref(lookId(key), {
          'name': name == plainName(key) ? '' : name,
          'icon': ?(icon?.name ?? (c == null ? Ico.tag.name : ownLook(key)?['icon'])),
          'hue': ?(hue ?? ownLook(c ?? '')?['hue']),
          if (mine) 'oneOff': oneOff,
        });
    busy = false;
    if (!ok) {
      if (mounted) setState(() => wrong = 'It could not be saved.');
      return;
    }
    if (c == null) widget.made(key);
    nav.pop();
  }

  Future<void> _remove(Book b, String? to) async {
    final d = context.act.device, nav = Navigator.of(context), rows = {for (final e in b.all) if (e.category == c) e.id: e.toEdit()};
    if (rows.isNotEmpty && to == null) return setState(() => moving = true);
    if (busy) return;
    busy = true;
    final ok = (to == null || await d.moveCategory(c!, to, rows)) && await d.pref(lookId(c!), {...?ownLook(c!), 'gone': true});
    busy = false;
    if (ok) {
      nav.pop();
    } else if (mounted) {
      setState(() => wrong = 'It could not be saved.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app, b = app.book, l = context.look, d = app.device;
    if (moving) {
      final n = b.all.where((e) => e.category == c).length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SheetTop('Where should ${many(n, 'payment')} go?', above: 'Remove “${categoryName(c!)}”'),
          const SizedBox(height: 10),
          const Txt.quiet('Pick their new category. This cannot be undone in one step.'),
          const SizedBox(height: 16),
          CategoryTiles([for (final x in b.categories) if (x != c) CategoryTile.of(l, x, () => _remove(b, x))]),
          if (wrong.isNotEmpty) Txt(wrong, color: l.warn),
          const SizedBox(height: 14),
          Btn('Back', () => setState(() => moving = false), wide: true),
        ],
      );
    }
    if (c == null) hue ??= _free(l, b);
    final now = c == null ? null : l.sign(c!), pic = icon ?? now?.$1 ?? Ico.tag, color = l.hues[hue] ?? now?.$2 ?? l.violet, hidden = b.hidden.contains(c);
    Widget cell(bool on, String label, VoidCallback tap, Widget child) => Press(
      onTap: tap,
      firm: false,
      selected: on,
      label: label,
      scale: .9,
      child: AnimatedContainer(duration: const Duration(milliseconds: 160), width: 46, height: 46, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? color.withValues(alpha: .22) : color.withValues(alpha: 0)), child: child),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetTop(c == null ? 'New category' : categoryName(c!), above: c == null ? 'Your own' : 'Edit category', lead: Badge(pic, color)),
        const SizedBox(height: 14),
        Field(label: 'Name', text: text, hint: 'Such as Hobbies', max: newCategoryLimit, focus: c == null, changed: (_) => wrong.isEmpty ? null : setState(() => wrong = ''), done: () => _save(b, l)),
        const SizedBox(height: 14),
        const Txt.quiet('Icon'),
        const SizedBox(height: 4),
        Wrap(spacing: 4, runSpacing: 4, children: [for (final i in _icons) cell(i == pic, _iconNames[i]!, () => setState(() => icon = i), Sign(i, color: i == pic ? color : l.text2))]),
        const SizedBox(height: 12),
        const Txt.quiet('Colour'),
        const SizedBox(height: 4),
        Wrap(spacing: 4, runSpacing: 4, children: [for (final MapEntry(key: n, value: v) in l.hues.entries) cell(v == color, n[0].toUpperCase() + n.substring(1), () => setState(() => hue = n), Container(width: 26, height: 26, decoration: BoxDecoration(shape: BoxShape.circle, color: v)))]),
        if (mine) ...[
          const SizedBox(height: 8),
          SwitchLine('One-off costs', oneOff, (v) => setState(() => oneOff = v)),
          const Note('Switch it on for something that does not come back each month, such as a wedding or a big repair. It then stays out of your monthly spending and has its own total.', line: 'What one-off means', inset: 4),
        ],
        if (wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Txt(wrong, color: l.warn)),
        const SizedBox(height: 16),
        Btn(c == null ? 'Add' : 'Save', () => _save(b, l), primary: true, wide: true),
        if (c != null && c != loose) ...[
          const SizedBox(height: 10),
          Two(
            Btn(hidden ? 'Show again' : 'Hide', () {
              d.pref('hiddenCats', hidden ? ([...b.hidden]..remove(c)) : [...b.hidden, c]);
              Navigator.pop(context);
            }, wide: true),
            mine ? Btn('Remove', () => _remove(b, null), wide: true) : Btn('Original look', ownLook(c!) == null ? null : () {
              d.pref(lookId(c!), null);
              Navigator.pop(context);
            }, wide: true),
          ),
          const Note('Hidden categories are not offered any more. Payments that have one keep it.', line: 'What hiding does', inset: 4),
        ],
      ],
    );
  }
}
