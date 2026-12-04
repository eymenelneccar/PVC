import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'features/designer/designer_page.dart';

void main() => runApp(const DiamondApp());

class DiamondApp extends StatelessWidget {
  const DiamondApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PVC DIAMOND',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff165e69),
        primary: const Color(0xff165e69),
        surface: const Color(0xfffcfbf8),
      ),
      scaffoldBackgroundColor: const Color(0xfff2f1ed),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
    ),
    home: const DesignerPage(),
  );
}
