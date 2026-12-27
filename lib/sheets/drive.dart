import 'package:flutter/foundation.dart';

import '../app.dart';
import '../book.dart';
import '../core/json.dart';
import '../icons.dart';
import '../look.dart';
import '../parts.dart';
import '../ui.dart';
import 'sheet.dart';

// How to keep finance.json in Google Drive, step by step for each kind of device.

const driveName = 'Google Drive';

/// The file is in the app only, or in a place that no other device sees.
bool notInCloud(Book b) => b.hist != null && (str(b.s, 'cloud').isEmpty || str(b.s, 'cloudWhere') == 'this phone');

void openDrive(BuildContext context) => openSheet(context, (c) {
  final app = c.app, d = app.device, b = app.book, l = c.look, where = str(b.s, 'cloudWhere'), linked = str(b.s, 'cloud').isNotEmpty, error = str(b.s, 'syncError'), working = linked && (yes(b.s, 'pending') || whole(b.s, 'synced') == 0);
  final other = Fold('Use it on another device too', [
    const _Way('Android phone', 'Install Sorted there, tap “I have a finance.json” and choose the same file in Google Drive.'),
    const _Way('Windows or Mac', 'Install Google Drive for desktop from google.com/drive/download and sign in. Then open finance.json from the Google Drive folder in Sorted.'),
    const _Way('Linux, iPhone or browser', 'Download finance.json from Drive and open it in Sorted. These do not sync by themselves.'),
    const Txt.quiet('When two devices change the file, both changes are kept.'),
  ]);
  const privacy = Note('Only finance.json: your payments, limits and plans, as plain text. Sorted never signs in to Google. The Drive app does the uploading. Keep the file private and do not share it.', line: 'What goes to Google Drive', inset: 4);
  Future<void> make() async {
    if (d.history == null) await d.startFresh();
    await d.chooseFile(make: true);
  }

  if (!d.linksFile) {
    return [
      const SheetTop('Use Google Drive by hand', above: 'This version cannot sync by itself'),
      const SizedBox(height: 10),
      const _Way('After you change something here', 'Save a copy and put it in Google Drive in place of the old finance.json.'),
      const _Way('After you change something elsewhere', 'Download finance.json from Google Drive and open it here. Your changes here are kept.'),
      privacy,
      Two(Btn('Open a file', d.chooseFile, wide: true), Btn('Save a copy', b.hist == null ? null : d.saveCopy, primary: true, wide: true)),
    ];
  }
  if (linked && error.isEmpty && where != 'this phone') {
    return [
      SheetTop(working ? 'Saving to $where' : 'Your file is in $where', above: 'Your data file', lead: Badge(working ? Ico.swap : Ico.ok, working ? l.primary : l.good)),
      const SizedBox(height: 10),
      Txt(working ? 'This takes a moment. You can close this.' : 'Sorted keeps it up to date from now on. You have nothing more to do.', size: 15),
      other,
      privacy,
      Two(Btn('Change file', d.chooseFile, wide: true), Btn('Done', () => Navigator.pop(c), primary: true, wide: true)),
    ];
  }
  final phone = d.captures, linux = !phone && defaultTargetPlatform == TargetPlatform.linux;
  final steps = phone
      ? const [
          ('Have the Google Drive app', 'Most Android phones do. Open it once and check that you are signed in.'),
          ('Tap “Choose the place” below', 'Your phone’s file screen opens. Tap the menu (three lines) at the top left and choose Google Drive.'),
          ('Open My Drive and tap Save', 'Sorted makes finance.json there and keeps it up to date.'),
        ]
      : linux
      ? const [
          ('Have a folder that syncs', 'Google has no Drive app for Linux. A folder that another tool keeps in sync with Drive works.'),
          ('Tap “Choose the place” below', 'Go to that folder and save finance.json in it.'),
        ]
      : const [
          ('Install Google Drive for desktop', 'Get it from google.com/drive/download and sign in. It adds a Google Drive folder to this computer.'),
          ('Tap “Choose the place” below', 'Open Google Drive, then My Drive.'),
          ('Save finance.json there', 'Sorted keeps it up to date, and Drive uploads it.'),
        ];
  return [
    const SheetTop('Keep your file in Google Drive', above: 'A backup, and the same data on all devices'),
    const SizedBox(height: 12),
    if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Txt(error, size: 15, color: l.warn))
    else if (linked) Padding(padding: const EdgeInsets.only(bottom: 10), child: Txt('The file is on this phone only. Save it to Google Drive instead, and it is safe when you lose the phone.', size: 15, color: l.warn)),
    for (final (i, (title, text)) in steps.indexed)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Badge(null, l.primary, letter: '${i + 1}', size: 34), const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title, weight: 550), Txt.quiet(text)]))],
        ),
      ),
    if (phone) const Note('Install the Google Drive app or open it and sign in, then try again. OneDrive works too, where it shows in the menu.', line: 'Google Drive is not in the menu', inset: 4),
    other,
    privacy,
    const SizedBox(height: 14),
    Btn('Choose the place', make, primary: true, wide: true),
    const SizedBox(height: 10),
    Btn('My finance.json is already there', d.chooseFile, wide: true),
  ];
});

class _Way extends StatelessWidget {
  const _Way(this.title, this.text);
  final String title, text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(title, weight: 550), Txt.quiet(text)]));
}
