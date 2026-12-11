import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'app/theme.dart';
import 'data/auto_backup.dart';
import 'data/storage.dart';
import 'features/home/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppStorage? storage;
  try {
    storage = await openDeviceStorage();
  } on Object catch (error) {
    // Never pretend to save: the designer shows that storage is unavailable.
    debugPrint('Storage unavailable: $error');
  }
  final autoBackup = storage == null ? null : startAutoBackup(storage);
  runApp(DiamondApp(storage: storage, autoBackup: autoBackup));
}

/// Runs the daily automatic backup once the first frame is on screen, so
/// opening the app never waits for it.
Future<AutoBackupResult> startAutoBackup(AppStorage storage) async {
  await Future<void>.delayed(Duration.zero);
  await WidgetsBinding.instance.endOfFrame;
  return storage.autoBackup.runIfDue();
}

class DiamondApp extends StatelessWidget {
  const DiamondApp({this.storage, this.home, this.autoBackup, super.key});

  /// `null` = no durable storage (web preview, or it failed to open).
  final AppStorage? storage;

  /// Start screen; the home screen unless a test opens another one.
  final Widget? home;

  /// The automatic backup started in [main]; the home screen shows its
  /// failure once.
  final Future<AutoBackupResult>? autoBackup;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PVC DIAMOND',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: buildAppTheme(),
    home: home ?? HomePage(storage: storage, autoBackup: autoBackup),
  );
}
