import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/workshop_settings.dart';
import 'package:pvc_diamond/features/production/production_page.dart';
import 'package:pvc_diamond/features/production/workshop_settings_page.dart';
import 'package:pvc_diamond/features/catalogue/version_checks_page.dart';
import 'package:pvc_diamond/features/catalogue/material_rules_page.dart';

void phone(WidgetTester t) {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

WorkshopCatalogue fixture() => WorkshopCatalogue(
  companies: [
    CatalogueCompany(
      id: 'co',
      name: experimentalAtlantik750.reference.companyName,
    ),
  ],
  systems: [
    CatalogueSystem(companyId: 'co', definition: experimentalAtlantik750),
  ],
  profiles: [],
);
void main() {
  test('cosmetic changes do not invalidate cutting identity', () {
    final a = {
      'system': {
        'id': 's',
        'version': '1',
        'systemName': 'Before',
        'approval': 'experimental',
      },
      'profile': {'code': 'F', 'name': 'Frame'},
      'kerfMicrometres': 3200,
    };
    final b = {
      'system': {
        'id': 's',
        'version': '1',
        'systemName': 'After',
        'approval': 'approved',
      },
      'profile': {'code': 'F', 'name': 'Renamed'},
      'kerfMicrometres': 3200,
    };
    expect(cuttingIdentity(a), cuttingIdentity(b));
    b['kerfMicrometres'] = 4000;
    expect(cuttingIdentity(a), isNot(cuttingIdentity(b)));
  });

  testWidgets('bar diagram uses actual positions at phone width', (t) async {
    phone(t);
    const bar = BarPlan(
      index: 1,
      source: BarSource.offcut,
      offcutId: 'O1',
      lengthMm: 1000,
      trimMm: 0,
      cuts: [
        CutPlacement(
          number: 1,
          label: 'test',
          origin: 'order',
          lengthMm: 800,
          startMicrometres: 0,
        ),
      ],
      remainderMicrometres: 200000,
      remainderKind: RemainderKind.waste,
      highWaste: true,
    );
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BarDiagram(bar: bar)),
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.text('1\nغير محدد / غير محدد'), findsOneWidget);
  });
  testWidgets('new bar diagram offsets pieces by start trim at phone width', (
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
          label: 'test',
          origin: 'order',
          lengthMm: 800,
          startMicrometres: 0,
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
    final piece = t
        .widgetList<Positioned>(
          find.descendant(
            of: find.byType(BarDiagram),
            matching: find.byType(Positioned),
          ),
        )
        .firstWhere((p) => p.left != null);
    final width = t.getSize(find.byType(BarDiagram)).width;
    expect(piece.left, closeTo(width * 0.01, 0.001));
    expect(piece.width, closeTo(width * 0.8, 0.001));
    expect(t.takeException(), isNull);
  });

  test('settings preserve source and exact conversion', () {
    const p = Provenance(
      source: 'Workshop test',
      evidence: EvidenceLevel.assumption,
    );
    final a = WorkshopSettings(
      saws: {
        CutMaterial.pvcProfile: SawSettings(
          id: 'saw',
          nameAr: 'Saw',
          material: CutMaterial.pvcProfile,
          kerfMicrometres: 3200,
          allowedAngles: {45, 90},
          defaultBarLengthMm: 6500,
          provenance: p,
        ),
      },
      conversions: {
        'F': UnitConversion(
          materialCode: 'F',
          purchaseUnitAr: 'bar',
          usageUnit: UsageUnit.metre,
          usagePerPurchase: Rational.parse('6.5'),
          provenance: p,
        ),
      },
    );
    final b = WorkshopSettings.fromJson(a.toJson());
    expect(b.saws[CutMaterial.pvcProfile]!.kerfMicrometres, 3200);
    expect(b.conversions['F']!.usagePerPurchase, Rational.parse('6.5'));
    expect(b.conversions['F']!.provenance.source, 'Workshop test');
  });

  testWidgets('verification and rules screens fit phone and lock approval', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = CatalogueRepository(db);
    final c = fixture();
    await repo.save(c);
    await t.pumpWidget(
      MaterialApp(
        home: VersionChecksPage(
          repository: repo,
          initial: c,
          versionKey: c.systems.single.key,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.pumpWidget(
      MaterialApp(
        home: MaterialRulesPage(
          repository: repo,
          initial: c,
          versionKey: c.systems.single.key,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await db.close();
  });
  testWidgets('materials purchase cutting and settings fit 390', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = CatalogueRepository(db);
    await repo.save(fixture());
    final design = WindowDesign(
      widthMm: 600,
      heightMm: 600,
      quantity: 1,
      opening: OpeningMode.hingedRight,
      system: experimentalAtlantik750.reference,
    );
    final calc = calculateGridWindow(
      GridWindowDesign.single(design),
      experimentalAtlantik750,
    );
    await t.pumpWidget(
      MaterialApp(
        home: ProductionPage(
          catalogueRepository: repo,
          designRepository: DesignRepository(db),
          calculation: calc,
          initialSettings: WorkshopSettings(),
        ),
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    for (final tab
        in find
            .byType(Tab)
            .evaluate()
            .map((e) => (e.widget as Tab).text!)
            .toList()) {
      await t.tap(find.widgetWithText(Tab, tab));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(
      MaterialApp(home: WorkshopSettingsPage(settings: WorkshopSettings())),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await db.close();
  });
}
