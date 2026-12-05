import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/main.dart';

Future<void> _pumpApp(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const DiamondApp());
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_key(key), text);
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final f = find.text(text).first;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _chooseOpening(WidgetTester tester, String label) async {
  final f = find.descendant(of: _key('opening'), matching: find.text(label));
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

const _desktop = Size(1440, 1100);

void main() {
  testWidgets('Arabic RTL shell with default single-sash calculation', (
    tester,
  ) async {
    await _pumpApp(tester, _desktop);
    expect(find.text('مساحة التصميم'), findsOneWidget);
    final dir = Directionality.of(tester.element(find.text('مساحة التصميم')));
    expect(dir, TextDirection.rtl);
    // 1200 x 1500: sash 1132 x 1432, glass 1002 x 1302 (experimental).
    expect(_key('cut-sash-horizontal-1132'), findsOneWidget);
    expect(_key('cut-sash-vertical-1432'), findsOneWidget);
    expect(find.text('1002 × 1302'), findsOneWidget);
    expect(find.text('تجريبي · غير معتمد للتصنيع'), findsOneWidget);
  });

  testWidgets('results recalculate live as dimensions change', (tester) async {
    await _pumpApp(tester, _desktop);
    await _type(tester, 'width', '600');
    await _type(tester, 'height', '600');
    await _type(tester, 'quantity', '3');
    expect(find.text('402 × 402'), findsOneWidget);
    expect(_key('cut-sash-horizontal-532'), findsOneWidget);
    expect(find.text('× 3'), findsNothing); // desktop shows the table form
  });

  testWidgets('two-sash preset shows mullion 1422 and 703 sashes', (
    tester,
  ) async {
    await _pumpApp(tester, _desktop);
    await _type(tester, 'height', '1500');
    await _type(tester, 'width', '1500');
    await _tapText(tester, 'ضلفتان');
    expect(_key('cut-mullion-vertical-1422'), findsOneWidget);
    expect(_key('cut-sash-horizontal-703'), findsOneWidget);
    expect(find.text('573 × 1302'), findsOneWidget);
    expect(_key('col-width-1'), findsOneWidget);
    expect(
      tester.widget<Text>(_key('col-width-1')).data,
      '750',
      reason: 'last column width is the automatic remainder',
    );
  });

  testWidgets('tapping the drawing selects a cell; split adds a transom', (
    tester,
  ) async {
    await _pumpApp(tester, _desktop);
    await _type(tester, 'width', '1500');
    await _tapText(tester, 'ضلفتان');
    final drawing = tester.getRect(_key('window-drawing'));
    // Left half of the drawing is column 1 (index 0).
    await tester.tapAt(Offset(drawing.center.dx - 60, drawing.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('عمود 1 · خانة 1 من 1'), findsOneWidget);
    await _tapText(tester, 'تقسيم أفقي');
    expect(find.text('عمود 1 · خانة 2 من 2'), findsOneWidget);
    // Transom between frame and mullion in a 750 column: 750 - 39 - 18.
    expect(_key('cut-mullion-horizontal-693'), findsOneWidget);
  });

  testWidgets('fixed cell is refused for Atlantik with an Arabic notice', (
    tester,
  ) async {
    await _pumpApp(tester, _desktop);
    await _chooseOpening(tester, 'ثابت');
    expect(_key('calculation-error'), findsOneWidget);
    expect(find.textContaining('خصم الزجاج الثابت'), findsOneWidget);
    expect(find.text('قائمة القص'), findsNothing);
    await _chooseOpening(tester, 'قلّاب');
    expect(_key('calculation-error'), findsNothing);
  });

  testWidgets('invalid input hides results; too small is rejected', (
    tester,
  ) async {
    await _pumpApp(tester, _desktop);
    await _type(tester, 'width', '');
    expect(_key('input-error'), findsOneWidget);
    expect(find.text('آخر رسم صالح'), findsOneWidget);
    expect(find.text('قائمة القص'), findsNothing);
    await _type(tester, 'width', '190');
    expect(_key('calculation-error'), findsOneWidget);
    await _tapText(tester, 'إعادة الضبط');
    expect(find.text('1002 × 1302'), findsOneWidget);
  });

  testWidgets('phone layout has no overflow and uses the list form', (
    tester,
  ) async {
    await _pumpApp(tester, const Size(390, 844));
    await _tapText(tester, 'ثلاث ضلف');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -2400),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('× '), findsWidgets);
  });
}
