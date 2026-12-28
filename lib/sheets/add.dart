import '../ui.dart';

import '../app.dart';
import '../core/renewals.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import 'paper.dart';
import 'payment.dart';
import 'renewal.dart';
import 'sheet.dart';

/// What the plus button offers. With [renewal], only the ways to add its document.
void openAdd(BuildContext context, {String renewal = ''}) {
  final app = context.act, money = app.shows(Part.money), documents = app.shows(Part.documents), renewals = app.shows(Part.renewals);
  if (money && !documents && !renewals) {
    openPayment(context, null);
    return;
  }
  openSheet(context, (c) {
    final l = c.look, camera = documents && app.device.hasCamera;

    /// Closes this sheet and opens the next one.
    VoidCallback then(void Function(BuildContext) open) => () {
      final nav = Navigator.of(c), host = nav.context;
      nav.pop();
      open(host);
    };
    return [
      SheetTop(renewal.isEmpty ? 'What do you want to add?' : 'Add its document'),
      const SizedBox(height: 16),
      if (camera)
        Press(
          onTap: then((h) => addPaper(h, camera: true, renewal: renewal)),
          firm: true,
          radius: 20,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            decoration: BoxDecoration(color: l.button, borderRadius: BorderRadius.circular(20)),
            child: const Row(
              children: [
                Sign(Ico.cam, size: 28, color: Colors.white),
                SizedBox(width: 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt('Photograph a document', size: 17, weight: 600, color: Colors.white), Txt('Sorted reads the dates and sets the reminder', size: 14, color: Color(0xE6FFFFFF))])),
              ],
            ),
          ),
        ),
      Panel(
        top: camera ? 12 : 0,
        child: Column(
          children: [
            if (documents) Line(lead: Badge(Ico.doc, l.hue('teal')), title: 'Choose a file', detail: 'A PDF or a picture', onTap: then((h) => addPaper(h, renewal: renewal))),
            if (renewal.isEmpty && renewals) Line(lead: Badge(Ico.cal, l.hue('cyan')), title: 'Type a renewal date', detail: 'Insurance, warranty, passport', onTap: then((h) => openNewRenewal(h))),
            if (renewal.isEmpty && money) Line(lead: Badge(Ico.wallet, l.hue('green')), title: 'An expense', detail: 'Something you paid in cash', onTap: then((h) => openPayment(h, null))),
          ],
        ),
      ),
    ];
  });
}
