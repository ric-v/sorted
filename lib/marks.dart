import 'core/banks.dart';
import 'look.dart';
import 'icons.dart';
import 'parts.dart';
import 'book.dart' show isCard;
import 'ui.dart';

/// The banks that have a picture under assets/banks. The marks belong to the banks. Others show their first letters.
const _pictures = {
  'AU Bank', 'Amex card', 'Axis Bank', 'Bandhan Bank', 'Bank of Baroda', 'Bank of India', 'Bank of Maharashtra', 'CSB Bank', 'Canara Bank', 'Central Bank', 'Citibank', 'City Union Bank', 'Cosmos Bank', 'DBS Bank', 'DCB Bank', 'Deutsche Bank',
  'Dhanlaxmi Bank', 'ESAF Bank', 'Fino Bank', 'HDFC Bank', 'HSBC', 'ICICI Bank', 'IDBI Bank', 'IDFC Bank', 'India Post Payments Bank', 'Indian Bank', 'Indian Overseas Bank', 'IndusInd Bank', 'J&K Bank', 'Jio Payments Bank', 'Karnataka Bank',
  'Kotak', 'Maharashtra Gramin Bank', 'Nainital Bank', 'PNB', 'Paytm Payments Bank', 'Punjab & Sind Bank', 'RBL Bank', 'SBI', 'Standard Chartered', 'Tamilnad Mercantile Bank', 'Telangana Grameena Bank', 'UCO Bank', 'Ujjivan Bank', 'Union Bank', 'Yes Bank',
};

/// The picture of a bank, or empty.
String pictureOf(String bank) => _pictures.contains(bank) ? 'assets/banks/${bank.toLowerCase().replaceAll('&', 'and').replaceAll(RegExp('[^a-z]'), '')}.png' : '';
Iterable<String> get bankPictures => _pictures.map(pictureOf);

/// Up to two letters that stand for a bank without a picture.
String initials(String account) {
  final words = [for (final w in account.split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))) if (w.isNotEmpty && !RegExp(r'^(?:bank|card|credit|account|of|and|the|\d+)$', caseSensitive: false).hasMatch(w)) w];
  if (words.isEmpty) return account.isEmpty ? '?' : account[0].toUpperCase();
  return words.length == 1 ? words[0][0].toUpperCase() : (words[0][0] + words[1][0]).toUpperCase();
}

const _hues = ['blue', 'teal', 'orange', 'mauve', 'green', 'rose', 'cyan', 'amber', 'indigo', 'sky', 'pink', 'sand'];

/// The colour an account keeps in charts.
Color accountColor(Look l, String account) => l.hue(_hues[(bankOfAccount(account)?.name ?? account).codeUnits.fold(7, (a, c) => (a * 31 + c) & 0xffff) % _hues.length]);

/// The sign of an account: the bank's own, or its first letters. Cards have a small card in the corner.
class BankMark extends StatelessWidget {
  const BankMark(this.account, {super.key, this.size = 42});
  final String account;
  final double size;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    if (account == 'Cash') return Badge(Ico.wallet, l.good, size: size);
    final picture = pictureOf(bankOfAccount(account)?.name ?? ''), card = isCard(account) && size >= 28, color = accountColor(l, account), round = BorderRadius.circular(size * .28);
    final tile = picture.isEmpty
        ? Container(width: size, height: size, alignment: Alignment.center, decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: round), child: ExcludeSemantics(child: Text(initials(account), textScaler: TextScaler.noScaling, style: type(size * .38, weight: 600, color: color, height: 1.1))))
        : Container(
            width: size,
            height: size,
            padding: EdgeInsets.all(size * .14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: round, border: l.dark ? null : Border.all(color: l.rule)),
            child: Image.asset(picture, filterQuality: FilterQuality.medium, excludeFromSemantics: true, gaplessPlayback: true),
          );
    if (!card) return tile;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          tile,
          Positioned(right: -size * .1, bottom: -size * .06, child: CustomPaint(size: Size(size * .46, size * .34), painter: _CardSign(l.violet, InSheet.of(context) ? l.lift : l.panel))),
        ],
      ),
    );
  }
}

class _CardSign extends CustomPainter {
  const _CardSign(this.color, this.edge);
  final Color color, edge;
  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height * .24));
    canvas
      ..drawRRect(r.inflate(s.height * .13), Paint()..color = edge)
      ..drawRRect(r, Paint()..color = color)
      ..drawRect(Rect.fromLTWH(0, s.height * .25, s.width, s.height * .2), Paint()..color = edge);
  }

  @override
  bool shouldRepaint(_CardSign old) => old.color != color || old.edge != edge;
}
