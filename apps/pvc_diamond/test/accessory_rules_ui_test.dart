import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/features/catalogue/material_rules_page.dart';
import 'package:pvc_engine/pvc_engine.dart';

const _p = Provenance(source: 'test', evidence: EvidenceLevel.assumption);

WorkshopCatalogue _catalogue({List<AccessoryRule> rules = const []}) =>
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
          accessoryRules: rules,
        ),
      ],
      profiles: [],
    );

Future<(AppDatabase, CatalogueRepository, SystemVersionKey)> _pump(
  WidgetTester t,
  WorkshopCatalogue c,
) async {
  t.view.physicalSize = const Size(900, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final db = AppDatabase(NativeDatabase.memory());
  final repo = CatalogueRepository(db);
  await repo.save(c);
  final key = c.systems.single.key;
  await t.pumpWidget(
    MaterialApp(
      home: MaterialRulesPage(repository: repo, initial: c, versionKey: key),
    ),
  );
  await t.pumpAndSettle();
  return (db, repo, key);
}

Future<void> _close(WidgetTester t, AppDatabase db) async {
  await t.pumpWidget(const SizedBox());
  await db.close();
}

void main() {
  testWidgets('a hinge rule with a weight condition and profile colour', (
    t,
  ) async {
    final (db, repo, key) = await _pump(t, _catalogue());
    await t.tap(find.text('إضافة أو تعديل إكسسوار'));
    await t.pumpAndSettle();
    Future<void> type(String label, String text) =>
        t.enterText(find.widgetWithText(TextFormField, label), text);
    await type('معرّف القاعدة', 'hinge.heavy');
    await type('كود المادة', 'HINGE-3');
    await type('الاسم', 'مفصلة');
    await type('اسم وحدة الاستعمال', 'قطعة');
    await type('تعبير الكمية — عدد صحيح', '3');
    await type('المصدر', 'كتالوج المفصلات ص.4');
    await t.tap(find.text('مفصلي يسار'));
    await t.tap(find.byKey(const ValueKey('add-condition')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('condition-variable-0')));
    await t.pumpAndSettle();
    await t.tap(find.text('وزن الضلفة مع زجاجها (كغ، مقرّب للأعلى)').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('condition-min-0')), '41');
    await t.ensureVisible(find.byKey(const ValueKey('follows-profile-colour')));
    await t.tap(find.byKey(const ValueKey('follows-profile-colour')));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await t.pumpAndSettle();

    final rule = (await repo.load())
        .system(key.systemId, key.version)!
        .accessoryRules
        .single;
    expect(rule.id, 'hinge.heavy');
    expect(rule.colour, AccessoryColour.followsProfile);
    expect(rule.conditions.single.variable, 'sashWeightKg');
    expect(rule.conditions.single.min, 41);
    expect(rule.conditions.single.max, isNull);
    expect(rule.quantity.provenance.source, 'كتالوج المفصلات ص.4');
    expect(find.textContaining('بلون القطاع'), findsWidgets);
    await _close(t, db);
  });

  testWidgets('editing a rule keeps its conditions', (t) async {
    final rule = AccessoryRule(
      id: 'esp.mid',
      materialCode: 'ESP-1400',
      nameAr: 'إسبانيوليت',
      unitAr: 'قطعة',
      openings: {OpeningMode.hingedLeft},
      conditions: [RangeCondition('sashHeight', min: 1001, max: 1600)],
      quantity: SourcedFormula(
        id: 'esp.mid',
        expression: '1',
        resultUnit: FormulaUnit.count,
        provenance: _p,
      ),
    );
    final (db, repo, key) = await _pump(t, _catalogue(rules: [rule]));
    await t.tap(find.byKey(const ValueKey('accessory-esp.mid')));
    await t.pumpAndSettle();
    final min = t.widget<TextFormField>(
      find.byKey(const ValueKey('condition-min-0')),
    );
    expect(min.controller!.text, '1001');
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await t.pumpAndSettle();
    final stored = (await repo.load())
        .system(key.systemId, key.version)!
        .accessoryRules
        .single;
    expect(stored.conditions.single.min, 1001);
    expect(stored.conditions.single.max, 1600);
    await _close(t, db);
  });

  testWidgets('glass weight is entered in kg per square metre', (t) async {
    final (db, repo, key) = await _pump(t, _catalogue());
    expect(find.textContaining('غير معروف'), findsWidgets);
    await t.tap(find.byTooltip('تعديل وزن الزجاج'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('title-input')), '20');
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await t.pumpAndSettle();
    expect(
      (await repo.load())
          .system(key.systemId, key.version)!
          .glassGramsPerSquareMetre,
      20000,
    );
    expect(find.textContaining('20.0 كغ/م²'), findsOneWidget);
    await _close(t, db);
  });
}
