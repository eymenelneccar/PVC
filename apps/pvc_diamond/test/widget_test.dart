import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/main.dart';

void main() {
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
      const Offset(0, -650),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
