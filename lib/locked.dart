import 'app.dart';
import 'icons.dart';
import 'look.dart';
import 'parts.dart';
import 'ui.dart';

/// Covers all of the app while it is locked. What is below stays as it was, but cannot be seen, tapped or read aloud.
class Locked extends StatelessWidget {
  const Locked({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final app = context.app, l = context.look;
    return Stack(
      children: [
        Positioned.fill(child: ExcludeSemantics(excluding: app.closed, child: ExcludeFocus(excluding: app.closed, child: child))),
        if (app.closed)
          Positioned.fill(
            child: Material(
              color: l.back,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        children: [
                          const Spacer(),
                          Badge(Ico.lock, l.primary, size: 96),
                          const SizedBox(height: 22),
                          const Heading('Sorted is locked', align: TextAlign.center),
                          const SizedBox(height: 8),
                          Txt('Use your fingerprint, face or screen lock.', color: l.quiet, align: TextAlign.center),
                          const Spacer(),
                          Btn('Unlock', app.enter, primary: true, wide: true),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
