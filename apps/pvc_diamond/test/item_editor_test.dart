import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_preview.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/quote_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/features/designer/designer_page.dart';
import 'package:pvc_diamond/features/designer/elevation_scene.dart';
import 'package:pvc_diamond/features/designer/window_painter.dart';
import 'package:pvc_diamond/main.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'orders_test.dart' show pricing;
import 'windows_findings_ui_test.dart' show settle;

Finder key(String k) => find.byKey(ValueKey(k));

const _p = Provenance(source: 'test', evidence: EvidenceLevel.assumption);

Future<(AppDatabase, AppStorage)> _setup(
  WidgetTester t, {
  required bool priced,
}) async {
  t.view.physicalSize = const Size(1280, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final dir = (await t.runAsync(
    () => Directory.systemTemp.createTemp('pvc_item_editor'),
  ))!;
  final db = AppDatabase(NativeDatabase.memory());
  final repo = DesignRepository(db);
  final storage = AppStorage(repo, BackupService(repo, dir));
  await t.runAsync(() async {
    await CatalogueRepository(db).save(
      WorkshopCatalogue(
        companies: [
          CatalogueCompany(
            id: 'co',
            name: experimentalAtlantik750.reference.companyName,
          ),
        ],
        systems: [
          CatalogueSystem(
            companyId: 'co',
            definition: experimentalAtlantik750,
            accessoryRules: [
              AccessoryRule(
                id: 'handle',
                materialCode: 'H-1',
                nameAr: 'مقبض اختبار',
                unitAr: 'قطعة',
                openings: {
                  OpeningMode.hingedLeft,
                  OpeningMode.hingedRight,
                  OpeningMode.tilt,
                },
                colour: AccessoryColour.followsProfile,
                quantity: SourcedFormula(
                  id: 'q.handle',
                  expression: '1',
                  resultUnit: FormulaUnit.count,
                  provenance: _p,
                ),
              ),
            ],
          ),
        ],
        profiles: [],
      ),
    );
    if (priced) {
      await QuoteRepository(db).saveSettings({
        ...pricing()
          ..remove('customer')
          ..remove('number'),
      });
    }
  });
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
  return (db, storage);
}

Future<void> _pickColour(WidgetTester t, String field, String label) async {
  await t.ensureVisible(key(field));
  await t.pumpAndSettle();
  await t.tap(key(field));
  await t.pumpAndSettle();
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('live price, panels in order, colour drawn and saved', (t) async {
    final (db, _) = await _setup(t, priced: true);
    expect(
      t.widget<Text>(key('item-price-text')).data,
      startsWith('السعر التقديري:'),
    );
    final before = t.widget<Text>(key('item-price-text')).data;

    // Size → system & colour → glass: in this order on the page.
    final y = [
      for (final k in ['quick-grid', 'panel-system', 'glass-spec'])
        t.getTopLeft(key(k)).dy,
    ];
    expect(y[1], lessThan(y[2]));

    // The accessory that follows the profile colour needs a colour first.
    expect(
      find.descendant(
        of: key('panel-accessories'),
        matching: find.textContaining('لون القطاع غير محدد'),
      ),
      findsOneWidget,
    );
    await _pickColour(t, 'colour-inside', 'بني');
    expect(
      find.descendant(
        of: key('panel-accessories'),
        matching: find.text('• مقبض اختبار (بني): 1 قطعة'),
      ),
      findsOneWidget,
    );

    await _pickColour(t, 'colour-outside', 'جوز');
    final painter = t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<WindowPainter>()
        .first;
    expect(identical(painter.palette, ScenePalette.standard), isFalse);

    // A bigger window costs more.
    await t.ensureVisible(key('width'));
    await t.enterText(key('width'), '2400');
    await t.pumpAndSettle();
    expect(t.widget<Text>(key('item-price-text')).data, isNot(before));

    // Save: the colours are stored with the design.
    await t.tap(key('save'));
    await settle(t);
    await t.enterText(key('title-input'), 'شباك ملوّن');
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await settle(t);
    final id = (await t.runAsync(() => DesignRepository(db).list()))!.single.id;
    final saved = (await t.runAsync(
      () => DesignPreviewRepository(db).saved(id),
    ))!;
    expect(saved.inside, ProfileColour.brown);
    expect(saved.outside, ProfileColour.walnut);
    expect(t.widget<Text>(key('save-status')).data, 'محفوظ');
  });

  testWidgets('without pricing settings the bar says why', (t) async {
    await _setup(t, priced: false);
    expect(
      t.widget<Text>(key('item-price-text')).data,
      isNot(startsWith('السعر التقديري:')),
    );
  });
}
