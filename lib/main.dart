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
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in const [('Gantari', 'Gantari-OFL.txt'), ('Inter', 'Inter-OFL.txt')]) {
      yield LicenseEntryWithLineBreaks([font], await rootBundle.loadString('licenses/$file'));
    }
  });
  final Device device = !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? AndroidDevice() : LocalDevice();
  runApp(SortedApp(App(device)));
}
