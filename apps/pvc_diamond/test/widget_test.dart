import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/features/designer/design_state.dart';
import 'package:pvc_diamond/features/designer/window_painter.dart';
import 'package:pvc_diamond/main.dart';
import 'package:pvc_engine/pvc_engine.dart';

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
    expect(find.text('1002 × 1302'), findsWidgets);
    expect(find.text('تجريبي · غير معتمد للتصنيع'), findsOneWidget);
  });

  testWidgets('results recalculate live as dimensions change', (tester) async {
    await _pumpApp(tester, _desktop);
    await _type(tester, 'width', '600');
    await _type(tester, 'height', '600');
    await _type(tester, 'quantity', '3');
    expect(find.text('402 × 402'), findsWidgets);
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
    expect(find.text('573 × 1302'), findsWidgets);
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
    expect(find.text('1002 × 1302'), findsWidgets);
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

  group('drawing interactions (PDWin-inspired, our design)', () {
    Future<void> twoSashes(WidgetTester tester) async {
      await _pumpApp(tester, _desktop);
      await _type(tester, 'height', '1500');
      await _type(tester, 'width', '1500');
      await _tapText(tester, 'ضلفتان');
    }

    String colWidth(WidgetTester tester) => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith('col-width-0-'),
            ),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;

    test('boundary moves snap to 10 mm, the magnet and minimum span', () {
      final spans = [
        EditableColumn(750, [EditableRow(1500, OpeningMode.hingedLeft)]),
        EditableColumn(750, [EditableRow(1500, OpeningMode.hingedRight)]),
      ];
      expect(moveBoundary(spans, 0, 1034, 1500), isTrue);
      expect(spans[0].width.text, '1030');
      expect(spans[0].entered, isTrue);
      moveBoundary(spans, 0, 762, 1500);
      expect(spans[0].width.text, '750', reason: 'magnet to equal split');
      moveBoundary(spans, 0, 50, 1500);
      expect(spans[0].width.text, '$minSpanMm');
      spans[0].locked = true;
      expect(moveBoundary(spans, 0, 900, 1500), isFalse);
    });

    testWidgets('dragging the mullion resizes columns and recalculates', (
      tester,
    ) async {
      await twoSashes(tester);
      final drawing = tester.getRect(_key('window-drawing'));
      await tester.dragFrom(drawing.center, const Offset(60, 0));
      await tester.pumpAndSettle();
      final w = int.parse(colWidth(tester));
      expect(w, greaterThan(750));
      expect(w % 10, 0);
      // Sash of column 1 between frame and mullion: w - 34 - 13.
      expect(_key('cut-sash-horizontal-${w - 47}'), findsOneWidget);
    });

    testWidgets('locked column blocks the drag with a message', (tester) async {
      await twoSashes(tester);
      await tester.tap(_key('col-lock-0'));
      await tester.pumpAndSettle();
      final drawing = tester.getRect(_key('window-drawing'));
      await tester.dragFrom(drawing.center, const Offset(60, 0));
      await tester.pumpAndSettle();
      expect(colWidth(tester), '750');
      expect(find.textContaining('مقفل'), findsWidgets);
    });

    testWidgets('tapping a dimension edits it and can lock it', (tester) async {
      await twoSashes(tester);
      final rect = tester.getRect(_key('window-drawing'));
      final columns = [
        EditableColumn(750, [EditableRow(1500, OpeningMode.hingedLeft)]),
        EditableColumn(750, [EditableRow(1500, OpeningMode.hingedRight)]),
      ];
      final layout = resolveLayout(
        width: '1500',
        height: '1500',
        quantity: '1',
        columns: columns,
      );
      final label = WindowGeometry(layout, rect.size)
          .labels((_, _, _) => false)
          .firstWhere((l) => l.kind == DimKind.column && l.index == 0);
      await tester.tapAt(rect.topLeft + label.rect.center);
      await tester.pumpAndSettle();
      expect(find.text('عرض العمود 1'), findsOneWidget);
      await tester.enterText(_key('dimension-input'), '900');
      await tester.tap(_key('dimension-lock'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(colWidth(tester), '900');
      expect(tester.widget<Text>(_key('col-width-1')).data, '600');
      final lock = tester.widget<IconButton>(_key('col-lock-0'));
      expect(lock.isSelected, isTrue);
    });

    testWidgets('selected cell shows engine sash and glass sizes', (
      tester,
    ) async {
      await _pumpApp(tester, _desktop);
      expect(tester.widget<Text>(_key('cell-sash')).data, '1132 × 1432');
      expect(tester.widget<Text>(_key('cell-glass')).data, '1002 × 1302');
    });
  });
}
