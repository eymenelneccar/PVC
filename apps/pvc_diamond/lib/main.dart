import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'app/theme.dart';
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
  runApp(DiamondApp(storage: storage));
}

class DiamondApp extends StatelessWidget {
  const DiamondApp({this.storage, this.home, super.key});

  /// `null` = no durable storage (web preview, or it failed to open).
  final AppStorage? storage;

  /// Start screen; the home screen unless a test opens another one.
  final Widget? home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PVC DIAMOND',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: buildAppTheme(),
    home: home ?? HomePage(storage: storage),
  );
}
