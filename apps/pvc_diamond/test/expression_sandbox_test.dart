import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/features/catalogue/expression_sandbox.dart';

void main() {
  testWidgets('live evaluation rejects unit mismatch and clears stale result', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: ExpressionSandbox()));
    expect(find.textContaining('532'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('expression')),
      'span - 34',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('expression-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('expression-result')), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('expression')),
      'round(1.5mm)',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('expression-error')), findsNothing);
    expect(find.textContaining('2 '), findsWidgets);
  });
  testWidgets('bad variable input is reported without stale output', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: ExpressionSandbox()));
    await tester.enterText(find.byKey(const ValueKey('value-span')), 'abc');
    await tester.pump();
    expect(find.byKey(const ValueKey('input-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('expression-result')), findsNothing);
  });
}
