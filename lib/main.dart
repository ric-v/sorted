import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'device/android_device.dart';
import 'device/device.dart';
import 'device/local_device.dart';
import 'shell.dart';
import 'ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in const [('Gantari', 'Gantari-OFL.txt'), ('Inter', 'Inter-OFL.txt'), ('Noto Sans Devanagari', 'NotoSansDevanagari-OFL.txt'), ('Bank pictures', 'indian-banks-MIT.txt')]) {
      yield LicenseEntryWithLineBreaks([font], await rootBundle.loadString('licenses/$file'));
    }
  });
  late final Device device;
  var running = false;
  void show() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (!running) runApp(SortedApp(App(device)));
    running = true;
  }

  // Android also starts the app without a window, to take in an alert. It says when there is one.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    device = AndroidDevice(show: show);
  } else {
    device = LocalDevice();
    show();
  }
}
