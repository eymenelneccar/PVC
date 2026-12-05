import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'app/theme.dart';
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
    theme: buildAppTheme(),
    home: const DesignerPage(),
  );
}
