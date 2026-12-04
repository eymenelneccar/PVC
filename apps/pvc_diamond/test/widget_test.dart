import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/main.dart';
import 'package:pvc_diamond/features/designer/calculation_panel.dart';
import 'package:pvc_engine/pvc_engine.dart';

void main() {
  testWidgets('engine output updates quantities and hides stale calculations', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const DiamondApp());
    await tester.pumpAndSettle();
    expect(find.text('1002 × 1302 mm'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('width')), '600');
    await tester.pump();
    expect(find.byKey(const ValueKey('glass-size')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('height')), '600');
    await tester.enterText(find.byKey(const ValueKey('quantity')), '3');
    await tester.tap(find.text('تحديث المعاينة'));
    await tester.pumpAndSettle();
    expect(find.text('402 × 402 mm'), findsOneWidget);
    expect(find.text('لكل شباك: 2 · الإجمالي: 6'), findsNWidgets(4));
    await tester.enterText(find.byKey(const ValueKey('width')), '190');
    await tester.tap(find.text('تحديث المعاينة'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calculation-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('glass-size')), findsNothing);
    await tester.tap(find.text('إعادة المقاسات الافتراضية'));
    await tester.pumpAndSettle();
    expect(find.text('1002 × 1302 mm'), findsOneWidget);
  });

  testWidgets('unsupported fixed window shows Arabic rejection, no pieces', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CalculationPanel(
            design: WindowDesign(
              widthMm: 600,
              heightMm: 600,
              quantity: 1,
              opening: OpeningMode.fixed,
              system: experimentalAtlantik750.reference,
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('calculation-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('cut-frame-horizontal')), findsNothing);
  });
  testWidgets('Arabic designer validates and updates dimensions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const DiamondApp());
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.text('مساحة التصميم'))),
      TextDirection.rtl,
    );
    await tester.enterText(find.byKey(const ValueKey('width')), '2000');
    await tester.tap(find.text('تحديث المعاينة'));
    await tester.pumpAndSettle();
    expect(find.text('2000 × 1500 mm'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('width')), '0');
    await tester.tap(find.text('تحديث المعاينة'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل رقماً من 1 إلى 10000'), findsOneWidget);
    expect(find.text('2000 × 1500 mm'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('mobile layout has no overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const DiamondApp());
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -1600),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
