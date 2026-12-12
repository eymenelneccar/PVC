import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/features/catalogue/calibration_wizard_page.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'orders_ui_test.dart' show k, tapK;

Future<(AppDatabase, CatalogueRepository, SystemVersionKey)> _pump(
  WidgetTester t, {
  Size size = const Size(390, 900),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final db = AppDatabase(NativeDatabase.memory());
  final repo = CatalogueRepository(db);
  final s = CatalogueSystem(
    companyId: 'co',
    definition: experimentalAtlantik750,
  );
  await repo.save(
    WorkshopCatalogue(
      companies: [
        CatalogueCompany(id: 'co', name: s.definition.reference.companyName),
      ],
      systems: [s],
      profiles: [],
    ),
  );
  await t.pumpWidget(
    MaterialApp(
      home: CalibrationWizardPage(repository: repo, versionKey: s.key),
    ),
  );
  await t.pumpAndSettle();
  return (db, repo, s.key);
}

Future<void> _type(WidgetTester t, String key, String text) async {
  await t.ensureVisible(k('cal-$key'));
  await t.enterText(k('cal-$key'), text);
}

Future<void> _next(WidgetTester t) async {
  await tapK(t, 'cal-next');
  await t.pumpAndSettle();
}

void main() {
  testWidgets('one cut window → a new version with workshop deductions', (
    t,
  ) async {
    final (db, repo, key) = await _pump(t);
    expect(find.textContaining('الخطوة 1 من 6'), findsOneWidget);
    await _next(t);

    // Frame: Arabic-Indic digits are accepted.
    await _type(t, 'frameW', '١٢٠٠');
    await _type(t, 'frameH', '1500');
    await _type(t, 'frameCut', '1206');
    await _next(t);
    await _type(t, 'sashW', '1138');
    await _type(t, 'sashH', '1438');
    await _next(t);
    await _type(t, 'glassW', '1002');
    await _type(t, 'glassH', '1302');
    await _next(t);
    await tapK(t, 'cal-has-mullion');
    await t.pumpAndSettle();
    await _type(t, 'mullionH', '1500');
    await _type(t, 'mullionCut', '1422');
    await _next(t);

    expect(find.text('سماحية اللحام لكل طرف: 3 مم'), findsOneWidget);
    expect(find.text('خصم الضلفة عند الحلق (كل جهة): 34 مم'), findsOneWidget);
    expect(find.text('خصم زجاج الضلفة (كل جهة): 65 مم'), findsOneWidget);
    expect(find.text('خصم القاطع عند الحلق (كل طرف): 39 مم'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.enterText(k('cal-version'), 'ورشة-1');
    await tapK(t, 'cal-save');
    await t.pumpAndSettle();

    final v = (await repo.load()).system(key.systemId, 'ورشة-1')!;
    expect(v.definition.sashDeductionAtFrame.mm, 34);
    expect(
      v.definition.weldAllowancePerWeldedEnd.provenance.evidence,
      EvidenceLevel.workshopVerified,
    );
    expect(v.verify().every((c) => c.passed), isTrue);
    await t.pumpWidget(const SizedBox());
    await db.close();
  });

  testWidgets('a missing field and an odd difference say what to fix', (
    t,
  ) async {
    final (db, _, _) = await _pump(t);
    await _next(t);
    await _next(t);
    expect(k('cal-error'), findsOneWidget);
    await _type(t, 'frameW', '1200');
    await _type(t, 'frameH', '1500');
    await _type(t, 'frameCut', '1205');
    await _next(t);
    await _type(t, 'sashW', '1138');
    await _type(t, 'sashH', '1438');
    await _next(t);
    await _type(t, 'glassW', '1002');
    await _type(t, 'glassH', '1302');
    await _next(t);
    await _next(t);
    expect(t.widget<Text>(k('cal-error')).data, contains('لا ينقسم'));
    expect(k('cal-save'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await db.close();
  });
}
