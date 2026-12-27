import '../app.dart';
import '../parts.dart';
import '../say.dart';
import '../ui.dart';

class ChooseLanguage extends StatelessWidget {
  const ChooseLanguage({super.key});
  @override
  Widget build(BuildContext context) => Choose(label: 'Language', value: language, start: language, options: [for (final e in languages.entries) (e.key, e.value.$1)], set: context.act.setLanguage);
}
