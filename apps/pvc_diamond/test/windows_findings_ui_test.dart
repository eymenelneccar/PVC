import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/stock_repository.dart';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/main.dart';
import 'package:pvc_diamond/features/designer/designer_page.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/data/workshop_settings.dart';
import 'package:pvc_diamond/features/catalogue/catalogue_page.dart';
import 'package:pvc_diamond/features/catalogue/profile_dialog.dart';
import 'package:pvc_diamond/features/catalogue/version_checks_page.dart';
import 'package:pvc_diamond/features/production/workshop_settings_page.dart';
import 'package:pvc_diamond/features/production/production_page.dart';
import 'package:pvc_diamond/widgets/decimal_amount.dart';
import 'package:pvc_diamond/features/library/saved_designs_page.dart';

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 150; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 80));
    if (!t.binding.hasScheduledFrame) return;
  }
  throw StateError('UI did not settle after allowing real SQLite/file work');
}

void phone(WidgetTester t) {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

SystemDefinition custom() {
  final j = systemDefinitionToJson(experimentalAtlantik750);
  final r = j['reference'] as Map;
  r['id'] = 'chosen';
  r['version'] = '7';
  r['companyName'] = 'Test company';
  r['systemName'] = 'Chosen system';
  return systemDefinitionFromJson(j);
}

WorkshopCatalogue catalogue({bool withFormula = false}) {
  final s = custom();
  return WorkshopCatalogue(
    companies: [CatalogueCompany(id: 'co', name: s.reference.companyName)],
    systems: [
      CatalogueSystem(
        companyId: 'co',
        definition: s,
        formulas: withFormula
            ? [
                SystemFormula(
                  target: FormulaTarget.sashSpan,
                  formula: SourcedFormula(
                    id: 'saved.formula',
                    expression: 'span-deductStart-deductEnd',
                    resultUnit: FormulaUnit.mm,
                    provenance: const Provenance(
                      source: 'Source note',
                      evidence: EvidenceLevel.assumption,
                    ),
                  ),
                ),
              ]
            : [],
      ),
    ],
    profiles: [],
  );
}

Future<void> title(WidgetTester t, String value) async {
  await t.enterText(find.byKey(const ValueKey('title-input')), value);
  await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
  await settle(t);
}

void main() {
  testWidgets(
    'restore explains all replaced data and automatic backup at 390',
    (t) async {
      phone(t);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = DesignRepository(db);
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_restore_ui'),
      ))!;
      final storage = AppStorage(repo, BackupService(repo, dir));
      await t.runAsync(storage.backups.create);
      await t.pumpWidget(MaterialApp(home: SavedDesignsPage(storage: storage)));
      await settle(t);
      await t.ensureVisible(find.text('استرجاع'));
      await t.tap(find.text('استرجاع'));
      await settle(t);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining(
            'الكتالوج وإعدادات الورشة ومخزون البواقي وخطط القص وتأشير القطع',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('نسخة احتياطية تلقائية من الوضع الحالي'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
      await t.runAsync(() => dir.delete(recursive: true));
    },
  );

  testWidgets('readable stock labels and durable cut confirmation at 390', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final production = ProductionRepository(db);
    final cats = CatalogueRepository(db);
    final def = custom();
    final c = WorkshopCatalogue(
      companies: catalogue().companies,
      systems: catalogue().systems,
      profiles: [
        CatalogueProfile(
          id: 'f',
          systemId: def.reference.id,
          systemVersion: def.reference.version,
          code: 'F',
          name: 'Frame',
          role: ProfileRole.frame,
        ),
        CatalogueProfile(
          id: 's',
          systemId: def.reference.id,
          systemVersion: def.reference.version,
          code: 'S',
          name: 'Sash',
          role: ProfileRole.sash,
        ),
      ],
    );
    final snapshot = DesignSnapshot.calculate(
      GridWindowDesign.single(
        WindowDesign(
          widthMm: 600,
          heightMm: 600,
          quantity: 1,
          opening: OpeningMode.hingedRight,
          system: def.reference,
        ),
      ),
      def,
    );
    final id = (await t.runAsync(() => repo.create('Order', snapshot)))!;
    const provenance = Provenance(
      source: 'Saw source',
      evidence: EvidenceLevel.assumption,
    );
    await t.runAsync(() async {
      await cats.save(c);
      final seedPlan = planCutting(
        requests: [
          CutRequest(
            materialCode: 'F-TEST',
            lengthMm: 5413,
            quantity: 1,
            label: 'Fixture',
            origin: 'seed',
          ),
        ],
        setup: CuttingSetup(
          barLengthMm: 6500,
          saw: SawSettings(
            id: 'seed-saw',
            nameAr: 'منشار اختبار',
            material: CutMaterial.pvcProfile,
            kerfMicrometres: 0,
            trimStartMm: 10,
            allowedAngles: {45, 90},
            minReusableOffcutMm: 100,
            provenance: provenance,
          ),
        ),
      );
      await production.confirm(await production.ensureJob('seed', [seedPlan]));
      await production.saveSettings(
        WorkshopSettings(
          saws: {
            CutMaterial.pvcProfile: SawSettings(
              trimStartMm: 10,
              id: 'saw',
              nameAr: 'منشار',
              material: CutMaterial.pvcProfile,
              kerfMicrometres: 3200,
              allowedAngles: {45, 90},
              defaultBarLengthMm: 6500,
              minReusableOffcutMm: 100,
              provenance: provenance,
            ),
          },
          conversions: {
            for (final code in ['F', 'S'])
              code: UnitConversion(
                materialCode: code,
                purchaseUnitAr: 'عمود',
                usageUnit: UsageUnit.metre,
                usagePerPurchase: Rational.parse('6.5'),
                provenance: provenance,
              ),
          },
        ),
      );
    });
    Future<void> open() async {
      await t.pumpWidget(
        MaterialApp(
          home: ProductionPage(
            catalogueRepository: cats,
            designRepository: repo,
            calculation: snapshot.result!,
            currentSavedId: id,
          ),
        ),
      );
      await settle(t);
      await t.tap(find.widgetWithText(Tab, 'قص'));
      await settle(t);
    }

    await open();
    expect(find.textContaining('ضبط المنشار'), findsWidgets);
    await t.tap(find.widgetWithText(Tab, 'زجاج'));
    await settle(t);
    expect(find.textContaining('نوع الزجاج غير محدد'), findsOneWidget);
    await t.tap(find.widgetWithText(Tab, 'قص'));
    await settle(t);
    expect(
      find.text('F-TEST · 1077 مم · ناتج قص مؤكد: خطة 1، عود 1'),
      findsOneWidget,
    );
    expect(find.textContaining('cut_1_0_1'), findsNothing);
    final mark = find.byKey(const ValueKey('cut-F-1-1'));
    await Scrollable.ensureVisible(t.element(mark), alignment: 0.5);
    await settle(t);
    await t.tap(mark);
    await settle(t);
    expect(t.widget<CheckboxListTile>(mark).value, isTrue);
    expect((await t.runAsync(production.inventory))!.length, 1);
    await t.pumpWidget(const SizedBox());
    await open();
    await Scrollable.ensureVisible(t.element(mark), alignment: 0.5);
    await settle(t);
    expect(t.widget<CheckboxListTile>(mark).value, isTrue);
    expect(find.text('بداية العود ←'), findsWidgets);
    final complete = find.byKey(const ValueKey('confirm-cut'));
    await Scrollable.ensureVisible(t.element(complete), alignment: 0.5);
    await settle(t);
    await t.tap(complete);
    await settle(t);
    expect((await t.runAsync(production.inventory))!.length, 1);
    await t.tap(find.text('إلغاء'));
    await settle(t);
    expect((await t.runAsync(production.inventory))!.length, 1);
    await t.tap(complete);
    await settle(t);
    await t.tap(find.text('تم القص فعلياً'));
    await settle(t);
    expect((await t.runAsync(production.inventory))!.length, 3);
    await t.pumpWidget(const SizedBox());
    await open();
    expect(find.byKey(const ValueKey('cut-confirmed')), findsOneWidget);
    expect((await t.runAsync(production.inventory))!.length, 3);
    // AGENT-012: the confirmation deducted the new bars from the ledger.
    final stock = StockRepository(db);
    final consumed = (await t.runAsync(stock.rows))!;
    expect(consumed, isNotEmpty);
    expect(
      consumed.every((r) => r.movement.kind == StockMovementKind.consumption),
      isTrue,
    );
    // Amendment: undo the confirmation with a reason → reversals.
    final undo = find.byKey(const ValueKey('unconfirm-cut'));
    await Scrollable.ensureVisible(t.element(undo), alignment: 0.5);
    await settle(t);
    await t.tap(undo);
    await settle(t);
    await t.enterText(find.byKey(const ValueKey('reason')), 'تعديل المقاس');
    await t.tap(find.byKey(const ValueKey('save-reason')));
    await settle(t);
    expect(find.byKey(const ValueKey('confirm-cut')), findsOneWidget);
    expect((await t.runAsync(production.inventory))!.length, 1);
    final ledger = (await t.runAsync(stock.ledger))!;
    // Only the seed job (plan 1, confirmed in setup) still holds bars.
    expect(
      ledger.movements.where((m) => m.kind == StockMovementKind.reversal),
      isNotEmpty,
    );
    expect(
      ledger.movements
          .where(
            (m) =>
                m.kind == StockMovementKind.consumption &&
                !ledger.isReversed(m.id),
          )
          .map((m) => m.reference)
          .toSet(),
      {'cut-job:1'},
    );
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });

  testWidgets(
    'catalogue choice survives New and app restart while historical open does not replace it',
    (t) async {
      t.view.physicalSize = const Size(1440, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = DesignRepository(db);
      final cats = CatalogueRepository(db);
      await t.runAsync(() => cats.save(catalogue()));
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_choice'),
      ))!;
      final storage = AppStorage(repo, BackupService(repo, dir));
      final old = DesignSnapshot.calculate(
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
      await t.runAsync(() => repo.create('Historical design', old));
      await t.pumpWidget(
        DiamondApp(
          storage: storage,
          home: DesignerPage(storage: storage),
        ),
      );
      await settle(t);
      await t.tap(find.byTooltip('الشركات والأنظمة'));
      await settle(t);
      await t.tap(find.text('Test company'));
      await settle(t);
      await t.ensureVisible(find.text('استخدام في التصميم'));
      await t.tap(find.text('استخدام في التصميم'));
      await settle(t);
      expect(
        (await t.runAsync(storage.production.preferredSystem))!.reference.id,
        'chosen',
      );
      await t.tap(find.byKey(const ValueKey('new-design')));
      await settle(t);
      expect(find.text('تجاهل التعديلات'), findsNothing);
      await t.tap(find.byKey(const ValueKey('save')));
      await settle(t);
      await title(t, 'After catalogue choice');
      await t.ensureVisible(find.byKey(const ValueKey('glass-spec')));
      await t.enterText(
        find.byKey(const ValueKey('glass-spec')),
        '4-16-4 شفاف',
      );
      await t.tap(find.byKey(const ValueKey('save')));
      await settle(t);
      var row = ((await t.runAsync(
        repo.list,
      ))!).firstWhere((r) => r.title == 'After catalogue choice');
      expect(
        ((await t.runAsync(() => repo.load(row.id)))!).$2.system.reference.id,
        'chosen',
      );
      expect(
        await t.runAsync(() => storage.production.glassSpec(row.id)),
        '4-16-4 شفاف',
      );
      await t.tap(find.byKey(const ValueKey('library')));
      await settle(t);
      await t.tap(find.text('Historical design'));
      await settle(t);
      await t.tap(find.byKey(const ValueKey('new-design')));
      await settle(t);
      await t.tap(find.byKey(const ValueKey('save')));
      await settle(t);
      await title(t, 'After historical design');
      row = ((await t.runAsync(
        repo.list,
      ))!).firstWhere((r) => r.title == 'After historical design');
      expect(
        ((await t.runAsync(() => repo.load(row.id)))!).$2.system.reference.id,
        'chosen',
      );
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        DiamondApp(
          storage: storage,
          home: DesignerPage(storage: storage),
        ),
      );
      await settle(t);
      await t.tap(find.byKey(const ValueKey('new-design')));
      await settle(t);
      await t.tap(find.byKey(const ValueKey('save')));
      await settle(t);
      await title(t, 'After restart');
      row = ((await t.runAsync(
        repo.list,
      ))!).firstWhere((r) => r.title == 'After restart');
      expect(
        ((await t.runAsync(
          () => repo.load(row.id),
        ))!).$2.system.reference.version,
        '7',
      );
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
      await t.runAsync(() => dir.delete(recursive: true));
    },
  );
  testWidgets(
    'company stays expanded across two consecutive profile saves on phone and displays saved formula',
    (t) async {
      phone(t);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = CatalogueRepository(db);
      await t.runAsync(() => repo.save(catalogue(withFormula: true)));
      await t.pumpWidget(MaterialApp(home: CataloguePage(repository: repo)));
      await settle(t);
      await t.tap(find.text('Test company'));
      await settle(t);
      for (final code in ['F1', 'F2']) {
        await Scrollable.ensureVisible(
          t.element(find.text('إضافة قطاع')),
          alignment: 0.5,
        );
        await settle(t);
        await t.tap(find.text('إضافة قطاع'));
        await settle(t);
        expect(find.textContaining('مطبخ أبو أحمد'), findsNothing);
        await title(t, code);
        await title(t, 'Profile $code');
        await t.tap(find.widgetWithText(SimpleDialogOption, 'حلق'));
        await settle(t);
        expect(find.text('$code · Profile $code'), findsOneWidget);
      }
      expect(((await t.runAsync(repo.load))!).profiles.length, 2);
      await t.ensureVisible(find.textContaining('saved.formula'));
      expect(find.text('Source note'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    },
  );
  testWidgets(
    'decimal amounts and purchase conversions avoid raw primary fractions at 390',
    (t) async {
      phone(t);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DecimalAmount(
              value: Rational(BigInt.from(3383), BigInt.from(625)),
              unit: 'م',
            ),
          ),
        ),
      );
      expect(find.text('5.41 م'), findsOneWidget);
      expect(find.textContaining('الدقيق: 3383/625'), findsOneWidget);
      final s = WorkshopSettings(
        conversions: {
          'F': UnitConversion(
            materialCode: 'F',
            purchaseUnitAr: 'عمود',
            usageUnit: UsageUnit.metre,
            usagePerPurchase: Rational(BigInt.from(13), BigInt.from(2)),
            provenance: const Provenance(
              source: 'Source',
              evidence: EvidenceLevel.assumption,
            ),
          ),
        },
      );
      await t.pumpWidget(MaterialApp(home: WorkshopSettingsPage(settings: s)));
      expect(find.text('1 عمود = 6.5 م'), findsOneWidget);
      expect(find.textContaining('13/2'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('blocked approval never asks for a reviewer on phone', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final c = catalogue();
    await t.pumpWidget(
      MaterialApp(
        home: VersionChecksPage(
          repository: CatalogueRepository(db),
          initial: c,
          versionKey: c.systems.single.key,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('approval-blockers')), findsOneWidget);
    final button = t.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'اعتماد الإصدار'),
    );
    expect(button.onPressed, isNull);
    expect(find.byKey(const ValueKey('title-input')), findsNothing);
    expect(find.textContaining('deductions'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });
  testWidgets('profile role translated and bar start labelled', (t) async {
    phone(t);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileDialog(
            profile: CatalogueProfile(
              id: 'p',
              systemId: 's',
              code: 'F',
              name: 'Frame profile',
              role: ProfileRole.frame,
            ),
          ),
        ),
      ),
    );
    expect(find.text('حلق'), findsOneWidget);
    expect(find.text('frame'), findsNothing);
  });
}
