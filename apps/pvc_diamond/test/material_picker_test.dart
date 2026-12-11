import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/catalogue_import.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/material_catalogue.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/stock_repository.dart';
import 'package:pvc_diamond/data/workshop_settings.dart';
import 'package:pvc_diamond/features/stock/stock_pages.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'catalogue_import_test.dart' show seedCatalogue, seededDb;
import 'finance_ui_test.dart' show app, enter, inside;
import 'orders_ui_test.dart' show k, tapK;
import 'production_persistence_test.dart' show source;
import 'windows_findings_ui_test.dart' show phone, settle;

const _p = Provenance(source: 'اختبار', evidence: EvidenceLevel.assumption);

/// TEST-ONLY catalogue: profile AT-02 (seed) + steel ST-1 on it + accessory
/// HW-1 (قطعة); the price list adds glass G-4 (m², imported) and a colour for
/// AT-02; conversions for AT-02 (bar 6.5 m) and G-4 (sheet 6 m²).
Future<AppDatabase> pickerDb() async {
  final db = await seededDb();
  final c = seedCatalogue();
  final s = c.systems.single.copyWith(
    steelRules: [
      SteelRule(
        id: 'st1',
        profileId: 'p2',
        steelCode: 'ST-1',
        steelName: 'حديد ضلفة',
        endDeduction: SourcedMm(10, _p),
      ),
    ],
    accessoryRules: [
      AccessoryRule(
        id: 'hw1',
        materialCode: 'HW-1',
        nameAr: 'مفصلة',
        unitAr: 'قطعة',
        openings: {OpeningMode.hingedRight},
        quantity: SourcedFormula(
          id: 'q1',
          expression: '2',
          resultUnit: FormulaUnit.count,
          provenance: _p,
        ),
      ),
    ],
  );
  await CatalogueRepository(db).save(
    WorkshopCatalogue(
      companies: c.companies,
      systems: [s],
      profiles: c.profiles,
    ),
  );
  final production = ProductionRepository(db);
  await production.putRecord(
    PriceList.recordKey,
    PriceList([
      PriceItem(
        kind: ImportKind.profiles,
        code: 'AT-02',
        name: 'ضلفة قديمة',
        systemId: 'at750',
        systemVersion: s.version,
        purchaseUnit: 'عمود',
        colour: 'أبيض',
        sourceFile: 'a.csv',
        importedOn: '2026-12-11',
      ),
      PriceItem(
        kind: ImportKind.materials,
        code: 'G-4',
        name: 'زجاج 4 مم',
        purchaseUnit: 'لوح',
        sourceFile: 'm.csv',
        importedOn: '2026-12-11',
      ),
    ]).toJson(),
  );
  await production.saveSettings(
    WorkshopSettings(
      conversions: {
        for (final (code, unit, usage, per) in [
          ('AT-02', 'عمود', UsageUnit.metre, '6.5'),
          ('G-4', 'لوح', UsageUnit.squareMetre, '6'),
        ])
          code: UnitConversion(
            materialCode: code,
            purchaseUnitAr: unit,
            usageUnit: usage,
            usagePerPurchase: Rational.parse(per),
            provenance: source,
          ),
      },
    ),
  );
  return db;
}

void main() {
  test('picker lists profiles, steel, accessories, imported materials '
      'with name, colour and unit', () async {
    final db = await pickerDb();
    final all = await materialChoices(db);
    String line(MaterialChoice m) =>
        '${m.code}|${m.nameAr}|${m.colour}|${m.unit?.name}|${m.source.name}';
    expect(all.map(line), [
      'AT-02|ضلفة قديمة||metre|profile',
      'AT-02|ضلفة قديمة|أبيض|metre|profile',
      'G-4|زجاج 4 مم||squareMetre|imported',
      'HW-1|مفصلة||piece|accessory',
      'ST-1|حديد ضلفة||metre|steel',
    ]);
    expect(isKnownMaterial(all, ' G-4 '), isTrue);
    expect(isKnownMaterial(all, 'X9'), isFalse);
    expect(searchMaterials(all, 'زجاج').single.code, 'G-4');
    expect(searchMaterials(all, 'at أبيض').single.colour, 'أبيض');
    expect(searchMaterials(all, 'حديد').single.code, 'ST-1');

    // A stock item adds its colour; its ledger unit wins.
    await StockRepository(
      db,
    ).stocktake(StockKey('HW-1', 'فضي'), UsageUnit.piece, 4);
    final after = await materialChoices(db);
    expect(after.where((m) => m.code == 'HW-1').map((m) => m.colour), [
      '',
      'فضي',
    ]);
    await db.close();
  });

  testWidgets('purchase line picked from the catalogue; unknown code warned '
      'before saving; stocktake and minimum of a new item at 390 wide', (
    t,
  ) async {
    phone(t);
    final db = (await t.runAsync(pickerDb))!;
    await t.pumpWidget(app(StockPage(db: db)));
    await settle(t);

    await tapK(t, 'new-purchase');
    await enter(t, 'purchase-supplier', 'شركة الماس');
    await enter(t, 'purchase-number', 'P-1');
    await tapK(t, 'line-0-material-pick');
    expect(k('pick-ST-1-'), findsOneWidget);
    await enter(t, 'material-search', 'أبيض');
    expect(k('pick-ST-1-'), findsNothing);
    expect(inside('pick-AT-02-أبيض', 'أبيض · م · قطاع'), findsOneWidget);
    await tapK(t, 'pick-AT-02-أبيض');
    expect(find.text('AT-02'), findsOneWidget);
    expect(find.text('أبيض'), findsOneWidget, reason: 'colour filled');
    expect(k('line-0-material-unknown'), findsNothing);
    await enter(t, 'line-0-count', '2');

    // A typo: warned under the field and again before saving.
    await tapK(t, 'add-line');
    await enter(t, 'line-1-material', 'G4');
    await enter(t, 'line-1-count', '1');
    expect(
      inside('line-1-material-unknown', 'مادة غير موجودة في الكتالوج'),
      findsOneWidget,
    );
    await tapK(t, 'save-purchase');
    expect(inside('unknown-materials', 'G4'), findsOneWidget);
    await tapK(t, 'unknown-back');
    expect(k('save-purchase'), findsOneWidget, reason: 'nothing saved');
    expect((await t.runAsync(() => StockRepository(db).invoices()))!, isEmpty);
    await enter(t, 'line-1-material', 'G-4');
    expect(k('line-1-material-unknown'), findsNothing);
    await tapK(t, 'save-purchase');
    expect(k('save-purchase'), findsNothing, reason: 'saved and closed');
    expect(inside('stock-AT-02-أبيض', '2 عمود = 13 م'), findsOneWidget);
    expect(inside('stock-G-4-', '1 لوح = 6 م²'), findsOneWidget);

    // Stocktake of an item that has no movement yet, picked.
    await tapK(t, 'stock-menu');
    await tapK(t, 'stocktake-new');
    await tapK(t, 'item-code-pick');
    await tapK(t, 'pick-HW-1-');
    await enter(t, 'item-value', '40');
    await tapK(t, 'save-picked-item');
    expect(inside('stock-HW-1-', '40 قطعة'), findsOneWidget);

    // Minimum for steel that has no movement: the unit comes from the pick.
    await tapK(t, 'stock-menu');
    await tapK(t, 'minimum-new');
    await enter(t, 'item-code', 'ST-1');
    await enter(t, 'item-value', '12');
    await tapK(t, 'save-picked-item');
    expect(inside('stock-ST-1-', 'الحد 12 م'), findsOneWidget);

    // A typed unknown code: warned, saved only when confirmed.
    await tapK(t, 'stock-menu');
    await tapK(t, 'minimum-new');
    await enter(t, 'item-code', 'ZZ');
    expect(k('item-code-unknown'), findsOneWidget);
    await pickUnit(t, 'قطعة');
    await enter(t, 'item-value', '3');
    await tapK(t, 'save-picked-item');
    await tapK(t, 'unknown-continue');
    expect(inside('stock-ZZ-', 'الحد 3 قطعة'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });
}

Future<void> pickUnit(WidgetTester t, String label) async {
  await t.tap(
    find.byWidgetPredicate((w) => w is DropdownButtonFormField<UsageUnit>),
  );
  await settle(t);
  await t.tap(find.text(label).last);
  await settle(t);
}
