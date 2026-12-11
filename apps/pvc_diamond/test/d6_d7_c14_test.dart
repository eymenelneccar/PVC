import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/main.dart';
import 'package:pvc_diamond/features/designer/designer_page.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/workshop_settings.dart';
import 'package:pvc_diamond/documents/glass_order_pdf.dart';
import 'pdf_text.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/features/designer/design_state.dart';
import 'package:pvc_diamond/features/designer/window_painter.dart';
import 'package:pvc_diamond/features/production/glass_order_panel.dart';
import 'package:pvc_diamond/features/production/production_page.dart';
import 'package:pvc_diamond/features/production/workshop_settings_page.dart';
import 'windows_findings_ui_test.dart' show settle, phone, custom, catalogue;

Finder key(String value) => find.byKey(ValueKey(value));
Future<void> shortcut(WidgetTester t, LogicalKeyboardKey key) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(key);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await t.pumpAndSettle();
}

Future<void> tapText(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text).first);
  await t.pumpAndSettle();
  await t.tap(find.text(text).first);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => lengthUnit.value = LengthUnit.mm);
  testWidgets('glass grouping area minimum and unspecified warning fit 390', (
    t,
  ) async {
    phone(t);
    final order = glassOrder([
      GlassRequest(
        widthMm: 500,
        heightMm: 600,
        quantity: 2,
        spec: 'شفاف',
        origin: 'طلبية أ',
      ),
      GlassRequest(
        widthMm: 500,
        heightMm: 600,
        quantity: 1,
        spec: 'شفاف',
        origin: 'طلبية ب',
      ),
      GlassRequest(widthMm: 400, heightMm: 300, quantity: 1),
    ], minimumChargeableAreaMm2: 500000);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlassOrderPanel(order: order, minimumSource: 'المصنع'),
        ),
      ),
    );
    expect(find.text('${glassSize(500, 600)} مم · 3 لوح'), findsOneWidget);
    expect(glassSize(1002, 1302), '\u20661002 × 1302\u2069');
    expect(find.textContaining('مقربة إلى 3 منازل عشرية'), findsOneWidget);
    expect(
      find.textContaining('فعلي: 0.900 م² · محتسب: 1.500 م²'),
      findsOneWidget,
    );
    expect(find.textContaining('نوع الزجاج غير محدد'), findsOneWidget);
    expect(t.widget<FilledButton>(key('glass-pdf')).onPressed, isNull);
    expect(t.takeException(), isNull);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlassOrderPanel(
            order: glassOrder([
              GlassRequest(
                widthMm: 500,
                heightMm: 600,
                quantity: 1,
                spec: 'شفاف',
              ),
            ]),
          ),
        ),
      ),
    );
    expect(t.widget<FilledButton>(key('glass-pdf')).onPressed, isNotNull);
  });
  testWidgets('supplier minimum saved with source and removable at 390', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = ProductionRepository(db);
    await t.pumpWidget(
      MaterialApp(
        home: WorkshopSettingsPage(
          settings: WorkshopSettings(),
          repository: repo,
        ),
      ),
    );
    await tapText(t, 'الحد الأدنى لمساحة لوح الزجاج');
    await t.enterText(key('glass-minimum-area'), '٠٫٥');
    await tapText(t, 'حفظ');
    expect(find.text('أدخل مساحة موجبة حتى 100 م² مع مصدرها.'), findsOneWidget);
    await t.enterText(key('glass-minimum-source'), 'شروط المصنع');
    await tapText(t, 'حفظ');
    await settle(t);
    expect((await t.runAsync(repo.settings))!.minimumGlassAreaMm2, 500000);
    expect(find.text('0.500 م² · شروط المصنع'), findsOneWidget);
    await tapText(t, 'الحد الأدنى لمساحة لوح الزجاج');
    await t.enterText(key('glass-minimum-area'), '');
    await tapText(t, 'حفظ');
    await settle(t);
    expect((await t.runAsync(repo.settings))!.minimumGlassAreaMm2, isNull);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });
  testWidgets(
    'glass tab uses saved types for multiple selected designs at 390',
    (t) async {
      phone(t);
      final db = AppDatabase(NativeDatabase.memory());
      final designs = DesignRepository(db);
      final cats = CatalogueRepository(db);
      final repo = ProductionRepository(db);
      final system = custom();
      final snapshot = DesignSnapshot.calculate(
        GridWindowDesign.single(
          WindowDesign(
            widthMm: 1200,
            heightMm: 1500,
            quantity: 1,
            opening: OpeningMode.hingedRight,
            system: system.reference,
          ),
        ),
        system,
      );
      late int current;
      await t.runAsync(() async {
        await cats.save(catalogue());
        current = await designs.create('طلبية أ', snapshot);
        final second = await designs.create('طلبية ب', snapshot);
        await repo.saveGlassSpec(current, 'شفاف');
        await repo.saveGlassSpec(second, 'ملون');
        await repo.putRecord('selection:$current', {
          'ids': [second],
        });
      });
      await t.pumpWidget(
        MaterialApp(
          home: ProductionPage(
            catalogueRepository: cats,
            designRepository: designs,
            calculation: snapshot.result!,
            currentSavedId: current,
            currentTitle: 'طلبية أ',
          ),
        ),
      );
      await settle(t);
      await t.tap(find.widgetWithText(Tab, 'زجاج'));
      await settle(t);
      final panel = t.widget<GlassOrderPanel>(find.byType(GlassOrderPanel));
      expect(panel.order.groups.map((g) => g.spec).toSet(), {'شفاف', 'ملون'});
      expect(panel.order.panes, 2);
      expect(
        panel.order.groups.first.lines.single.origins,
        contains('طلبية أ'),
      );
      expect(panel.order.hasUnspecified, isFalse);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    },
  );

  testWidgets('angles visible in phone bar diagram without guessing unknowns', (
    t,
  ) async {
    phone(t);
    const bar = BarPlan(
      index: 1,
      source: BarSource.newBar,
      offcutId: null,
      lengthMm: 1000,
      trimMm: 10,
      cuts: [
        CutPlacement(
          number: 1,
          label: 'قطعة',
          origin: 'طلبية',
          lengthMm: 800,
          startMicrometres: 0,
          startAngleDegrees: 45,
          endAngleDegrees: 90,
        ),
      ],
      remainderMicrometres: 190000,
      remainderKind: RemainderKind.waste,
      highWaste: true,
    );
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BarDiagram(bar: bar)),
      ),
    );
    expect(find.text('1\n45° / 90°'), findsOneWidget);
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BarDiagram(bar: bar, showAngles: false)),
      ),
    );
    expect(find.text('1'), findsOneWidget);
    expect(find.textContaining('غير محدد'), findsNothing);
    expect(t.takeException(), isNull);
    expect(
      cutAngles(
        const CutPlacement(
          number: 2,
          label: '',
          origin: '',
          lengthMm: 100,
          startMicrometres: 0,
        ),
      ),
      'غير محدد / غير محدد',
    );
    expect(t.takeException(), isNull);
  });
  for (final width in [390.0, 1440.0]) {
    testWidgets('drawing undo redo arrows and Tab at width $width', (t) async {
      t.view.physicalSize = Size(width, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(const DiamondApp(home: DesignerPage()));
      await t.pumpAndSettle();
      await tapText(t, 'ضلفتان');
      await t.ensureVisible(key('window-drawing'));
      await t.pumpAndSettle();
      WindowPainter painter() => t
          .widgetList<CustomPaint>(
            find.descendant(
              of: key('window-drawing'),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((w) => w.painter)
          .whereType<WindowPainter>()
          .single;
      final before = painter().layout.columnWidths.first;
      final rect = t.getRect(key('window-drawing'));
      final geom = WindowGeometry(
        painter().layout,
        rect.size,
        selectedColumn: 0,
      );
      final boundary = geom.boundaries.firstWhere((b) => b.vertical);
      await t.tapAt(rect.topLeft + boundary.line.center);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(painter().layout.columnWidths.first, before + 10);
      await shortcut(t, LogicalKeyboardKey.keyZ);
      expect(painter().layout.columnWidths.first, before);
      await shortcut(t, LogicalKeyboardKey.keyY);
      expect(painter().layout.columnWidths.first, before + 10);
      await t.ensureVisible(key('width'));
      await t.pumpAndSettle();
      await t.tap(key('width'));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      final heightEditor = t.widget<EditableText>(
        find.descendant(of: key('height'), matching: find.byType(EditableText)),
      );
      expect(heightEditor.focusNode.hasFocus, isTrue);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pumpAndSettle();
      expect(painter().layout.columnWidths.first, before + 10);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets(
    'undo and redo keep the saved status and arrows stay in bounds at 390',
    (t) async {
      phone(t);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = DesignRepository(db);
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_undo_status'),
      ))!;
      final storage = AppStorage(repo, BackupService(repo, dir));
      addTearDown(() async {
        await t.runAsync(() async {
          await db.close();
          await dir.delete(recursive: true);
        });
      });
      String status() => t.widget<Text>(key('save-status')).data!;
      await t.pumpWidget(
        DiamondApp(
          storage: storage,
          home: DesignerPage(storage: storage),
        ),
      );
      await settle(t);
      await tapText(t, 'ضلفتان');
      await t.tap(key('save'));
      await settle(t);
      await t.enterText(key('title-input'), 'تراجع وحالة');
      await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
      await settle(t);
      expect(status(), 'محفوظ');
      await t.ensureVisible(key('window-drawing'));
      await t.pumpAndSettle();
      WindowPainter painter() => t
          .widgetList<CustomPaint>(
            find.descendant(
              of: key('window-drawing'),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((w) => w.painter)
          .whereType<WindowPainter>()
          .single;
      final rect = t.getRect(key('window-drawing'));
      final geom = WindowGeometry(
        painter().layout,
        rect.size,
        selectedColumn: 0,
      );
      final boundary = geom.boundaries.firstWhere((b) => b.vertical);
      await t.tapAt(rect.topLeft + boundary.line.center);
      await t.pumpAndSettle();
      final before = painter().layout.columnWidths.first;
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(painter().layout.columnWidths.first, before + 10);
      expect(status(), 'تعديلات غير محفوظة');
      await shortcut(t, LogicalKeyboardKey.keyZ);
      expect(painter().layout.columnWidths.first, before);
      expect(status(), 'محفوظ');
      await shortcut(t, LogicalKeyboardKey.keyY);
      expect(painter().layout.columnWidths.first, before + 10);
      expect(status(), 'تعديلات غير محفوظة');
      await shortcut(t, LogicalKeyboardKey.keyZ);
      expect(status(), 'محفوظ');
      // A shortcut while typing must leave the drawing alone.
      await t.ensureVisible(key('width'));
      await t.pumpAndSettle();
      await t.tap(key('width'));
      await shortcut(t, LogicalKeyboardKey.keyZ);
      expect(painter().layout.columnWidths.first, before);
      expect(status(), 'محفوظ');
      // Arrows move only the selected divider and stop at the minimum span.
      await t.ensureVisible(key('window-drawing'));
      await t.pumpAndSettle();
      final rect2 = t.getRect(key('window-drawing'));
      final geom2 = WindowGeometry(
        painter().layout,
        rect2.size,
        selectedColumn: 0,
      );
      await t.tapAt(
        rect2.topLeft +
            geom2.boundaries.firstWhere((b) => b.vertical).line.center,
      );
      await t.pumpAndSettle();
      for (var i = 0; i < 60; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await t.pump();
      }
      expect(painter().layout.columnWidths.first, 200);
      expect(painter().layout.columnWidths.fold(0, (s, w) => s + w), 1200);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  test(
    'unstarted angleless plan rebuilds; started or confirmed stays',
    () async {
      CuttingPlan plan({int? start, int? end}) => CuttingPlan(
        materialCode: 'F',
        colour: '',
        barLengthMm: 6500,
        bars: [
          BarPlan(
            index: 1,
            source: BarSource.newBar,
            offcutId: null,
            lengthMm: 6500,
            trimMm: 0,
            cuts: [
              CutPlacement(
                number: 1,
                label: 'Legacy',
                origin: 'legacy',
                lengthMm: 300,
                startMicrometres: 0,
                startAngleDegrees: start,
                endAngleDegrees: end,
              ),
            ],
            remainderMicrometres: 6200000,
            remainderKind: RemainderKind.waste,
            highWaste: false,
          ),
        ],
        unplaced: const [],
        lowerBoundNewBars: 1,
      );
      final db = AppDatabase(NativeDatabase.memory());
      final r = ProductionRepository(db);
      final legacy = await r.ensureJob('legacy', [plan()]);
      expect(planPredatesAngles(legacy), isTrue);
      final rebuilt = await r.rebuildUnstartedAnglelessJob(legacy, [
        plan(start: 45, end: 90),
      ]);
      expect(
        rebuilt.plans.single.bars.single.cuts.single.startAngleDegrees,
        45,
      );
      expect(rebuilt.plans.single.bars.single.cuts.single.endAngleDegrees, 90);
      expect(rebuilt.plans.single.angleSettings, 1);
      expect(planPredatesAngles(rebuilt), isFalse);

      var started = await r.ensureJob('started', [plan()]);
      started = await r.mark(
        started,
        cutMark(
          started.plans.single,
          started.plans.single.bars.single,
          started.plans.single.bars.single.cuts.single,
        ),
        true,
      );
      final kept = await r.rebuildUnstartedAnglelessJob(started, [
        plan(start: 45, end: 90),
      ]);
      expect(kept.checked.length, 1);
      expect(
        kept.plans.single.bars.single.cuts.single.startAngleDegrees,
        isNull,
      );

      final done = await r.confirm(await r.ensureJob('confirmed', [plan()]));
      final locked = await r.rebuildUnstartedAnglelessJob(done, [
        plan(start: 45, end: 90),
      ]);
      expect(locked.confirmed, isTrue);
      expect(
        locked.plans.single.bars.single.cuts.single.startAngleDegrees,
        isNull,
      );
      await db.close();
    },
  );
  test('square millimetres display exact half-up m2 rounding', () {
    expect(glassArea(300500), '0.301');
    expect(glassArea(999500), '1.000');
  });
  test(
    'glass PDF embeds Arabic fonts and preserves grouped quantities',
    () async {
      final order = glassOrder([
        GlassRequest(
          widthMm: 1002,
          heightMm: 1302,
          quantity: 2,
          spec: '4-16-4 شفاف',
          origin: 'طلبية أ',
        ),
        GlassRequest(
          widthMm: 273,
          heightMm: 944,
          quantity: 3,
          spec: 'ملون',
          origin: 'طلبية ب',
        ),
      ], minimumChargeableAreaMm2: 500000);
      final fonts = await PdfFonts.load();
      final bytes = await buildGlassOrderPdf(
        order,
        fonts,
        minimumSource: 'قائمة شروط المصنع',
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(String.fromCharCodes(bytes), contains('/FontFile2'));
      expect(bytes.length, greaterThan(1000));
      final text = squash(normalizeArabicForms(pdfText(bytes)));
      // Size width first, never the RTL-flipped height × width.
      expect(text, contains('1002×1302'));
      expect(text, isNot(contains('1302×1002')));
      expect(text, contains('273×944'));
      // Types, per-type totals and the order total.
      expect(text, contains('4-16-4'));
      expect(text, contains('شفاف'));
      expect(text, contains('ملون'));
      expect(text, contains('إجمالي'));
      expect(text, contains('2.609'));
      expect(text, contains('1.500'));
      expect(text, contains('0.773'));
      expect(text, contains('3.382'));
      expect(text, contains('4.109'));
      expect(text, contains('5لوح'));
      expect(text, contains('الإجمالي'));
      // Arabic is joined (no broken or substituted letters) and readable.
      expect(text, contains('المقاسات'));
      expect(text, contains('العرض'));
      expect(text, contains('الارتفاع'));
      expect(text, contains('قائمة'));
      expect(text, contains('شروط'));
      expect(text, contains('المصنع'));
      expect(text, contains('طلبية'));
      expect(text, isNot(contains('\uFFFD')));
      expect(text, isNot(contains('غيرمحدد')));
      final dir = Directory('build/test-output')..createSync(recursive: true);
      File('${dir.path}/glass_order.pdf').writeAsBytesSync(bytes);
      await expectLater(
        buildGlassOrderPdf(
          glassOrder([GlassRequest(widthMm: 100, heightMm: 100, quantity: 1)]),
          fonts,
        ),
        throwsStateError,
      );
    },
  );
}
