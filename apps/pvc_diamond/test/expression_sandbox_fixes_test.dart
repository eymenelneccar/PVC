import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/app/theme.dart';
import 'package:pvc_diamond/features/catalogue/expression_sandbox.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(theme: buildAppTheme(), home: const ExpressionSandbox()),
  );
  await tester.pumpAndSettle();
}

String _result(WidgetTester tester) =>
    tester.widget<SelectableText>(_key('expression-result')).data!;

void main() {
  testWidgets('negative trial values calculate instead of freezing', (
    tester,
  ) async {
    await _pump(tester);
    await tester.enterText(_key('value-span'), '-');
    await tester.pump();
    expect(_key('input-error'), findsOneWidget);
    await tester.enterText(_key('value-span'), '-5');
    await tester.pump();
    expect(_key('input-error'), findsNothing, reason: 'no stale message');
    expect(_result(tester), '-73 مم'); // -5 - 34 - 34
  });

  testWidgets('Arabic digits are accepted in trial values', (tester) async {
    await _pump(tester);
    await tester.enterText(_key('value-span'), '٦٠٠');
    await tester.pump();
    expect(_result(tester), '532 مم');
  });

  testWidgets('result sits under the expression, above the values', (
    tester,
  ) async {
    await _pump(tester);
    final outcome = tester.getRect(_key('outcome'));
    expect(outcome.top, greaterThan(tester.getRect(_key('expression')).bottom));
    expect(outcome.bottom, lessThan(tester.getRect(_key('value-span')).top));
    expect(outcome.bottom, lessThan(800), reason: 'visible without scrolling');
  });

  testWidgets('fractions show a decimal with the exact value beside it', (
    tester,
  ) async {
    await _pump(tester);
    await tester.enterText(_key('expression'), '(span + 1mm) / 3');
    await tester.pump();
    // 601/3 is not a whole millimetre under the default exact policy.
    expect(_key('expression-error'), findsOneWidget);
    await tester.tap(find.text('دقيق — رفض الكسور'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('للأسفل').last);
    await tester.pumpAndSettle();
    expect(_result(tester), '200 مم');
    expect(find.textContaining('≈ 200.333 مم (601/3)'), findsOneWidget);
    expect(find.textContaining('تم التقريب'), findsOneWidget);
  });
}
