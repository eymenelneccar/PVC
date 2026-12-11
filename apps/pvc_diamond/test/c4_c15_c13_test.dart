import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/data/template_repository.dart';
import 'package:pvc_diamond/data/workshop_settings.dart';
import 'package:pvc_diamond/features/designer/design_state.dart';
import 'package:pvc_diamond/features/designer/templates_page.dart';
import 'package:pvc_diamond/features/designer/window_painter.dart';
import 'package:pvc_diamond/main.dart';
import 'package:pvc_diamond/features/designer/designer_page.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'windows_findings_ui_test.dart' show catalogue, phone, settle;

Finder key(String value) => find.byKey(ValueKey(value));

/// Focuses the drawing so Ctrl+Z reaches the editor's key handler, without
/// tapping a label that would open the dimension dialog.
Future<void> focusDrawing(WidgetTester t) async {
  final focus = t.widget<Focus>(
    find
        .ancestor(of: key('window-drawing'), matching: find.byType(Focus))
        .first,
  );
  focus.focusNode!.requestFocus();
  await t.pumpAndSettle();
}

Future<void> shortcut(WidgetTester t, LogicalKeyboardKey k) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(k);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await t.pumpAndSettle();
}

/// Uneven columns with two rows in the first one, a fixed pane and a tilt.
GridWindowDesign mixedDesign() => GridWindowDesign(
  widthMm: 1200,
  heightMm: 1500,
  quantity: 1,
  system: experimentalAtlantik750.reference,
  columns: [
    GridColumn(
      widthMm: 400,
      rows: [
        GridRow(heightMm: 900, opening: OpeningMode.hingedLeft),
        GridRow(heightMm: 600, opening: OpeningMode.tilt),
      ],
    ),
    GridColumn(
      widthMm: 500,
      rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedRight)],
    ),
    GridColumn(
      widthMm: 300,
      rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedRight)],
    ),
  ],
);

ResolvedLayout resolved(GridWindowDesign d) => ResolvedLayout(
  widthMm: d.widthMm,
  heightMm: d.heightMm,
  quantity: d.quantity,
  columnWidths: [for (final c in d.columns) c.widthMm],
  rowHeights: [
    for (final c in d.columns) [for (final r in c.rows) r.heightMm],
  ],
  openings: [
    for (final c in d.columns) [for (final r in c.rows) r.opening],
  ],
);

DesignTemplate templateOf([String name = 'قالب']) =>
    DesignTemplate.fromDesign(name, mixedDesign());

DesignSnapshot snapshot() => DesignSnapshot.calculate(
  GridWindowDesign.single(
    WindowDesign(
      widthMm: 600,
      heightMm: 600,
      quantity: 1,
      opening: OpeningMode.hingedRight,
      system: experimentalAtlantik750.reference,
    ),
  ),
  experimentalAtlantik750,
);

/// The default system but without tilt panes, so the initial design is valid.
SystemDefinition noTiltSystem() {
  final j = systemDefinitionToJson(experimentalAtlantik750);
  final r = j['reference'] as Map;
  r['id'] = 'no-tilt';
  r['version'] = '1';
  r['systemName'] = 'No tilt';
  j['supportedOpenings'] = ['hingedRight', 'hingedLeft'];
  return systemDefinitionFromJson(j);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => lengthUnit.value = LengthUnit.mm);

  test('equal split puts the mm remainder on the last part', () {
    expect(equalSplit(1200, 3), [400, 400, 400]);
    expect(equalSplit(1001, 3), [333, 333, 335]);
    expect(equalSplit(1001, 3)!.reduce((a, b) => a + b), 1001);
    expect(equalSplit(399, 2), isNull);
    expect(equalSplit(1200, 0), isNull);
  });

  test('mirror swaps hands, keeps fixed/tilt, and twice restores the JSON', () {
    final system = experimentalAtlantik750.reference;
    final original = mixedDesign();
    final once = mirrorLayout(resolved(original));
    expect(once.columnWidths, [300, 500, 400]);
    expect(once.openings, [
      [OpeningMode.hingedLeft],
      [OpeningMode.hingedLeft],
      [OpeningMode.hingedRight, OpeningMode.tilt],
    ]);
    expect(mirrorOpening(OpeningMode.fixed), OpeningMode.fixed);
    expect(mirrorOpening(OpeningMode.tilt), OpeningMode.tilt);
    final twice = mirrorLayout(once);
    expect(
      jsonEncode(gridDesignToJson(twice.toDesign(system))),
      jsonEncode(gridDesignToJson(original)),
    );
  });

  test('mirror leaves cut lengths and glass unchanged', () {
    final before = calculateGridWindow(mixedDesign(), experimentalAtlantik750);
    final after = calculateGridWindow(
      mirrorLayout(
        resolved(mixedDesign()),
      ).toDesign(experimentalAtlantik750.reference),
      experimentalAtlantik750,
    );
    expect(
      jsonEncode(gridCalculationToJson(after)['glass']),
      jsonEncode(gridCalculationToJson(before)['glass']),
    );
    expect(
      jsonEncode(gridCalculationToJson(after)['pieces']),
      jsonEncode(gridCalculationToJson(before)['pieces']),
    );
  });

  test('template keeps only the split and re-splits at a new size', () {
    final t = templateOf('ثلاثة');
    final restored = DesignTemplate.fromJson(
      jsonDecode(jsonEncode(t.toJson())),
    );
    expect(restored.name, 'ثلاثة');
    expect(restored.columnCount, 3);
    expect(restored.maxRows, 2);
    expect(restored.openings, {
      OpeningMode.hingedLeft,
      OpeningMode.tilt,
      OpeningMode.hingedRight,
    });

    for (final (w, h) in [(1000, 1200), (1001, 1201), (2400, 3000)]) {
      final (layout, error) = t.layoutAt(widthMm: w, heightMm: h, quantity: 2);
      expect(error, isNull);
      expect(layout!.columnWidths.reduce((a, b) => a + b), w);
      for (final col in layout.rowHeights) {
        expect(col.reduce((a, b) => a + b), h);
      }
      expect(layout.quantity, 2);
    }
    final (layout, _) = t.layoutAt(widthMm: 1000, heightMm: 1200, quantity: 1);
    expect(layout!.columnWidths, [333, 417, 250]);
    expect(layout.rowHeights, [
      [720, 480],
      [1200],
      [1200],
    ]);
    expect(layout.openings.first, [OpeningMode.hingedLeft, OpeningMode.tilt]);
  });

  test('template rejects a size below the minimum span', () {
    final (layout, error) = templateOf().layoutAt(
      widthMm: 600,
      heightMm: 1200,
      quantity: 1,
    );
    expect(layout, isNull);
    expect(error, contains('أقل عرض للعمود'));
    final (lowHeight, heightError) = templateOf().layoutAt(
      widthMm: 1200,
      heightMm: 400,
      quantity: 1,
    );
    expect(lowHeight, isNull);
    expect(heightError, contains('أقل ارتفاع للخانة'));
  });

  test(
    'schema 3 to 4 adds templates and keeps designs, catalogue and stock',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_templates_mig');
      final file = File('${dir.path}/db.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      final designId = await DesignRepository(db).create('kept', snapshot());
      await CatalogueRepository(db).save(catalogue());
      final production = ProductionRepository(db);
      await production.saveSettings(WorkshopSettings());
      await production.addOffcut(
        StockOffcut(id: 'offcut-1', materialCode: 'F', lengthMm: 1000),
        'test',
      );
      final before = jsonEncode(await production.exportState());
      await db.customStatement('DROP TABLE layout_templates');
      await db.customStatement('DROP TABLE IF EXISTS saved_quotes');
      await db.customStatement('PRAGMA user_version=3');
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      expect((await DesignRepository(db).load(designId)).$1, 'kept');
      expect((await CatalogueRepository(db).load()).systems.length, 1);
      expect(jsonEncode(await ProductionRepository(db).exportState()), before);
      final templates = TemplateRepository(db);
      final id = await templates.create(templateOf('مُرحّل'));
      final stored = (await templates.list()).single;
      expect(stored.id, id);
      expect(stored.template.name, 'مُرحّل');
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test('backup v4 stores templates and v3 files still restore', () async {
    final dir = await Directory.systemTemp.createTemp('pvc_templates_bak');
    final db = AppDatabase(NativeDatabase(File('${dir.path}/db.sqlite')));
    final designs = DesignRepository(db);
    await designs.create('design', snapshot());
    final templates = TemplateRepository(db);
    final id = await templates.create(templateOf('أ'));
    final backups = BackupService(designs, dir);

    final f = await backups.create();
    final doc =
        jsonDecode(await File(f.path).readAsString()) as Map<String, Object?>;
    expect(doc['version'], backupFormatVersion);
    expect((doc['templates'] as List).length, 1);

    await templates.delete(id);
    await backups.restore(f.path);
    expect((await templates.list()).single.template.name, 'أ');
    expect((await designs.list()).length, 1);

    // A version 3 file (no templates) still restores and leaves them alone.
    doc['version'] = 3;
    doc.remove('templates');
    final v3 = File('${dir.path}/v3.json');
    await v3.writeAsString(jsonEncode(doc));
    await templates.rename((await templates.list()).single.id, 'ب');
    await backups.restore(v3.path);
    expect((await templates.list()).single.template.name, 'ب');
    expect((await designs.list()).length, 1);
    await db.close();
    await dir.delete(recursive: true);
  });

  testWidgets('quick grid and mirror at 390 keep one undo step and status', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_c4_c15'),
    ))!;
    final storage = AppStorage(repo, BackupService(repo, dir));
    addTearDown(() async {
      await t.runAsync(() async {
        await db.close();
        await dir.delete(recursive: true);
      });
    });
    String status() => t.widget<Text>(key('save-status')).data!;
    ResolvedLayout layout() => t
        .widgetList<CustomPaint>(
          find.descendant(
            of: key('window-drawing'),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((w) => w.painter)
        .whereType<WindowPainter>()
        .single
        .layout;

    await t.pumpWidget(
      DiamondApp(
        storage: storage,
        home: DesignerPage(storage: storage),
      ),
    );
    await settle(t);
    await t.tap(key('save'));
    await settle(t);
    await t.enterText(key('title-input'), 'شبكة سريعة');
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await settle(t);
    expect(status(), 'محفوظ');

    await t.ensureVisible(key('quick-columns'));
    await t.pumpAndSettle();
    await t.enterText(key('quick-columns'), '3');
    await t.enterText(key('quick-rows'), '2');
    await t.pumpAndSettle();
    await t.ensureVisible(key('quick-grid'));
    await t.pumpAndSettle();
    await t.tap(key('quick-grid'));
    await t.pumpAndSettle();
    expect(layout().columnWidths, [400, 400, 400]);
    expect(layout().rowHeights.first, [750, 750]);
    expect(layout().openings.first.first, OpeningMode.hingedRight);
    expect(status(), 'تعديلات غير محفوظة');

    await focusDrawing(t);
    await shortcut(t, LogicalKeyboardKey.keyZ);
    expect(layout().columnWidths.length, 1);
    expect(status(), 'محفوظ');

    await t.ensureVisible(key('quick-columns'));
    await t.pumpAndSettle();
    await t.enterText(key('quick-columns'), '3');
    await t.enterText(key('quick-rows'), '2');
    await t.pumpAndSettle();
    await t.ensureVisible(key('quick-grid'));
    await t.pumpAndSettle();
    await t.tap(key('quick-grid'));
    await t.pumpAndSettle();
    await t.tap(key('save'));
    await settle(t);
    expect(status(), 'محفوظ');

    await t.ensureVisible(key('mirror'));
    await t.pumpAndSettle();
    await t.tap(key('mirror'));
    await t.pumpAndSettle();
    expect(layout().openings.first.first, OpeningMode.hingedLeft);
    expect(status(), 'تعديلات غير محفوظة');
    await t.tap(key('mirror'));
    await t.pumpAndSettle();
    expect(layout().openings.first.first, OpeningMode.hingedRight);
    expect(status(), 'محفوظ');

    await t.tap(key('mirror'));
    await t.pumpAndSettle();
    expect(status(), 'تعديلات غير محفوظة');
    await focusDrawing(t);
    await shortcut(t, LogicalKeyboardKey.keyZ);
    expect(layout().openings.first.first, OpeningMode.hingedRight);
    expect(status(), 'محفوظ');
    expect(t.takeException(), isNull);
  });

  testWidgets('save template asks for a name and lists it at 390', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_c13_save'),
    ))!;
    final storage = AppStorage(repo, BackupService(repo, dir));
    addTearDown(() async {
      await t.runAsync(() async {
        await db.close();
        await dir.delete(recursive: true);
      });
    });
    await t.pumpWidget(
      DiamondApp(
        storage: storage,
        home: DesignerPage(storage: storage),
      ),
    );
    await settle(t);
    await t.ensureVisible(key('save-template'));
    await t.pumpAndSettle();
    await t.tap(key('save-template'));
    await settle(t);
    await t.enterText(key('title-input'), 'قالب الورشة');
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await settle(t);
    final stored = await t.runAsync(() => TemplateRepository(db).list());
    expect(stored!.single.template.name, 'قالب الورشة');
    expect(stored.single.template.columnCount, 1);

    await t.tap(key('templates'));
    await settle(t);
    expect(find.text('قالب الورشة'), findsOneWidget);
    expect(find.textContaining('\u20661\u2069 أعمدة'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('templates page applies at a new size at 390', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = TemplateRepository(db);
    await t.runAsync(() => repo.create(templateOf('ثلاثة')));
    TemplateApplication? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await Navigator.push<TemplateApplication>(
                    c,
                    MaterialPageRoute(
                      builder: (_) => TemplatesPage(
                        repository: repo,
                        systemName: 'نظام',
                        supportedOpenings: const {
                          OpeningMode.hingedLeft,
                          OpeningMode.hingedRight,
                          OpeningMode.tilt,
                          OpeningMode.fixed,
                        },
                      ),
                    ),
                  );
                },
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('فتح'));
    await settle(t);
    expect(find.text('ثلاثة'), findsOneWidget);
    expect(find.textContaining('غير مدعوم'), findsNothing);
    await t.tap(key('template-apply-1'));
    await settle(t);
    expect(key('template-width'), findsOneWidget);
    await t.enterText(key('template-width'), '1000');
    await t.enterText(key('template-height'), '1200');
    await t.tap(key('template-apply-confirm'));
    await settle(t);
    expect(result, isNotNull);
    expect(result!.widthMm, 1000);
    expect(result!.heightMm, 1200);
    expect(result!.template.name, 'ثلاثة');
    expect(t.takeException(), isNull);
    await db.close();
  });

  testWidgets(
    'a template with an unsupported opening is refused, not swapped',
    (t) async {
      phone(t);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = DesignRepository(db);
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_c13_refuse'),
      ))!;
      final storage = AppStorage(repo, BackupService(repo, dir));
      addTearDown(() async {
        await t.runAsync(() async {
          await db.close();
          await dir.delete(recursive: true);
        });
      });
      await t.runAsync(() async {
        await ProductionRepository(db).chooseSystem(noTiltSystem());
        await TemplateRepository(db).create(templateOf('مفصلي'));
      });
      await t.pumpWidget(
        DiamondApp(
          storage: storage,
          home: DesignerPage(storage: storage),
        ),
      );
      await settle(t);
      ResolvedLayout layout() => t
          .widgetList<CustomPaint>(
            find.descendant(
              of: key('window-drawing'),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((w) => w.painter)
          .whereType<WindowPainter>()
          .single
          .layout;
      expect(layout().columnWidths.length, 1);

      await t.tap(key('templates'));
      await settle(t);
      expect(find.textContaining('غير مدعوم في'), findsOneWidget);
      await t.tap(key('template-apply-1'));
      await settle(t);
      await t.tap(key('template-apply-confirm'));
      await settle(t);
      expect(find.textContaining('غير مدعوم في النظام الحالي'), findsOneWidget);
      expect(find.textContaining('قلّاب'), findsWidgets);
      expect(find.textContaining('لم يُطبَّق'), findsOneWidget);
      expect(layout().columnWidths.length, 1);
      expect(t.takeException(), isNull);
    },
  );
}
