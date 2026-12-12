// W1.7: consumable rules (gasket, screws, silicone), their lines in the
// materials and purchase tabs, and material cost from purchase prices.
// Every rule, code and price here is a test value only, never catalogue data.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/catalogue_import.dart' show keepPurchasePrice;
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/pricing_models.dart' show moneyText;
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/workshop_settings.dart';
import 'package:pvc_diamond/features/catalogue/material_rules_page.dart';
import 'package:pvc_diamond/features/production/production_page.dart';
import 'package:pvc_diamond/features/production/workshop_settings_page.dart';
import 'package:pvc_engine/pvc_engine.dart';

const _p = Provenance(
  source: 'قيمة اختبار فقط',
  evidence: EvidenceLevel.assumption,
);

ConsumableRule _gasket() => ConsumableRule(
  id: 'gasket.test',
  materialCode: 'GASKET-TEST',
  nameAr: 'كاوتش (اختبار)',
  usageUnit: UsageUnit.metre,
  scope: ConsumableScope.cell,
  openings: {OpeningMode.hingedLeft, OpeningMode.hingedRight},
  wastePercent: 5,
  quantity: SourcedFormula(
    id: 'gasket.test',
    expression: 'sashPerimeter',
    resultUnit: FormulaUnit.mm,
    provenance: _p,
  ),
);

ConsumableRule _screws() => ConsumableRule(
  id: 'screws.test',
  materialCode: 'SCREW-TEST',
  nameAr: 'براغي (اختبار)',
  usageUnit: UsageUnit.piece,
  scope: ConsumableScope.window,
  wastePercent: 0,
  quantity: SourcedFormula(
    id: 'screws.test',
    expression: 'ceil(framePerimeter / 300mm)',
    resultUnit: FormulaUnit.count,
    provenance: _p,
  ),
);

ConsumableRule _silicone() => ConsumableRule(
  id: 'silicone.test',
  materialCode: 'SILICONE-TEST',
  nameAr: 'سيليكون (اختبار)',
  usageUnit: UsageUnit.metre,
  scope: ConsumableScope.window,
  wastePercent: 10,
  quantity: SourcedFormula(
    id: 'silicone.test',
    expression: 'framePerimeter',
    resultUnit: FormulaUnit.mm,
    provenance: _p,
  ),
);

WorkshopCatalogue _catalogue({List<ConsumableRule> rules = const []}) =>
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
          consumableRules: rules,
        ),
      ],
      profiles: [],
    );

UnitConversion _conversion(
  String code,
  String unitAr,
  UsageUnit usage,
  int per, [
  Money? price,
]) => UnitConversion(
  materialCode: code,
  purchaseUnitAr: unitAr,
  usageUnit: usage,
  usagePerPurchase: Rational.fromInt(per),
  provenance: _p,
  pricePerPurchase: price,
);

WorkshopSettings _settings() => WorkshopSettings(
  conversions: {
    'GASKET-TEST': _conversion(
      'GASKET-TEST',
      'لفة',
      UsageUnit.metre,
      5,
      Money(Currency.syp, 15000),
    ),
    'SCREW-TEST': _conversion(
      'SCREW-TEST',
      'علبة',
      UsageUnit.piece,
      100,
      Money(Currency.syp, 25000),
    ),
    // Deliberately no price: it must be named under «بلا سعر».
    'SILICONE-TEST': _conversion('SILICONE-TEST', 'عبوة', UsageUnit.metre, 12),
  },
);

/// Narrow phone, Arabic right to left on every route (dialogs included).
void _narrow(WidgetTester t) {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

Widget _app(Widget home) => MaterialApp(
  builder: (context, child) =>
      Directionality(textDirection: TextDirection.rtl, child: child!),
  home: home,
);

Future<void> _wait(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await t.pumpAndSettle();
}

Future<void> _close(WidgetTester t, AppDatabase db) async {
  await t.pumpWidget(const SizedBox());
  await db.close();
}

GridWindowCalculation _window() => calculateGridWindow(
  GridWindowDesign.single(
    WindowDesign(
      widthMm: 1200,
      heightMm: 1500,
      quantity: 1,
      opening: OpeningMode.hingedLeft,
      system: experimentalAtlantik750.reference,
    ),
  ),
  experimentalAtlantik750,
);

void main() {
  testWidgets('a silicone rule is added at 360 px, right to left', (t) async {
    _narrow(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = CatalogueRepository(db);
    final c = _catalogue();
    await t.runAsync(() => repo.save(c));
    final key = c.systems.single.key;
    await t.pumpWidget(
      _app(MaterialRulesPage(repository: repo, initial: c, versionKey: key)),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    await t.tap(find.byKey(const ValueKey('add-consumable')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: 'dialog fits 360 px');
    expect(
      Directionality.of(t.element(find.byKey(const ValueKey('consumable-id')))),
      TextDirection.rtl,
    );
    Future<void> type(String key, String text) =>
        t.enterText(find.byKey(ValueKey('consumable-$key')), text);
    await type('id', 'silicone.test');
    await type('code', 'SILICONE-TEST');
    await type('name', 'سيليكون (اختبار)');
    await type('expression', 'framePerimeter');
    await type('waste', '10');
    await type('source', 'قيمة اختبار فقط');
    await t.ensureVisible(find.byKey(const ValueKey('consumable-save')));
    await t.tap(find.byKey(const ValueKey('consumable-save')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    final rule = (await t.runAsync(
      repo.load,
    ))!.system(key.systemId, key.version)!.consumableRules.single;
    expect(rule.usageUnit, UsageUnit.metre);
    expect(rule.scope, ConsumableScope.window);
    expect(rule.wastePercent, 10);
    expect(rule.quantity.resultUnit, FormulaUnit.mm);
    expect(rule.quantity.provenance.evidence, EvidenceLevel.assumption);
    expect(find.byKey(const ValueKey('consumable-silicone.test')), findsOne);
    expect(find.textContaining('بوحدة م'), findsOneWidget);
    expect(find.textContaining('افتراض'), findsWidgets);
    await _close(t, db);
  });

  testWidgets('a cell rule needs an opening; editing keeps the rule', (
    t,
  ) async {
    _narrow(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = CatalogueRepository(db);
    final c = _catalogue(rules: [_gasket()]);
    await t.runAsync(() => repo.save(c));
    final key = c.systems.single.key;
    await t.pumpWidget(
      _app(MaterialRulesPage(repository: repo, initial: c, versionKey: key)),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('هالك 5%'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('consumable-gasket.test')));
    await t.pumpAndSettle();
    final waste = t.widget<TextFormField>(
      find.byKey(const ValueKey('consumable-waste')),
    );
    expect(waste.controller!.text, '5');
    await type(t, 'waste', '7');
    await t.ensureVisible(find.byKey(const ValueKey('consumable-save')));
    await t.tap(find.byKey(const ValueKey('consumable-save')));
    await t.pumpAndSettle();
    final stored = (await t.runAsync(
      repo.load,
    ))!.system(key.systemId, key.version)!.consumableRules.single;
    expect(stored.wastePercent, 7);
    expect(stored.openings, {OpeningMode.hingedLeft, OpeningMode.hingedRight});
    expect(stored.quantity.expression, 'sashPerimeter');

    // A new cell rule with no opening is refused with a message.
    await t.tap(find.byKey(const ValueKey('add-consumable')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('consumable-scope')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('consumable-scope')));
    await t.pumpAndSettle();
    await t.tap(find.text('لكل خانة').last);
    await t.pumpAndSettle();
    await type(t, 'id', 'bead.test');
    await type(t, 'code', 'BEAD-TEST');
    await type(t, 'name', 'كاوتش خرزة (اختبار)');
    await type(t, 'expression', 'glassPerimeter');
    await type(t, 'source', 'قيمة اختبار فقط');
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('consumable-save')));
    await t.tap(find.byKey(const ValueKey('consumable-save')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('consumable-error')), findsOneWidget);
    expect(find.textContaining('اختر نوع فتح'), findsOneWidget);
    expect(t.takeException(), isNull);
    await _close(t, db);
  });

  testWidgets('1200×1500: three lines, rounded purchase, cost without the '
      'unpriced silicone, at 360 px', (t) async {
    _narrow(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = CatalogueRepository(db);
    final c = _catalogue(rules: [_gasket(), _screws(), _silicone()]);
    await t.runAsync(() => repo.save(c));
    final calc = _window();
    final settings = _settings();

    // What the engine says, so the screen is checked against it.
    final materials = c.materialsFor(c.systems.single.key, calc);
    final purchase = purchaseList(
      calc,
      materials,
      conversions: settings.conversions,
      saws: settings.saws,
    );
    final cost = purchaseCost(purchase);
    expect(materials.consumables.map((l) => l.materialCode), [
      'GASKET-TEST',
      'SCREW-TEST',
      'SILICONE-TEST',
    ]);
    final gasket = purchase.lines.singleWhere(
      (l) => l.materialCode == 'GASKET-TEST',
    );
    final silicone = purchase.lines.singleWhere(
      (l) => l.materialCode == 'SILICONE-TEST',
    );
    // Rounded up only in the purchase list, to the fewest whole rolls.
    Rational rolls(int n) => Rational.fromInt(n * 5);
    expect(rolls(gasket.purchaseCount).compareTo(gasket.usage) >= 0, isTrue);
    expect(rolls(gasket.purchaseCount - 1).compareTo(gasket.usage) < 0, isTrue);
    expect(silicone.cost, isNull);
    expect(cost.unpriced.map((l) => l.materialCode), contains('SILICONE-TEST'));
    expect(
      cost.totals[Currency.syp],
      Money(Currency.syp, gasket.purchaseCount * 15000 + 25000),
    );

    await t.pumpWidget(
      _app(
        ProductionPage(
          catalogueRepository: repo,
          designRepository: DesignRepository(db),
          calculation: calc,
          initialSettings: settings,
        ),
      ),
    );
    await _wait(t);
    expect(t.takeException(), isNull);

    // Materials tab: each consumable with its unit and source.
    for (final id in ['gasket.test', 'screws.test', 'silicone.test']) {
      final line = find.byKey(ValueKey('consumable-line-$id'));
      await t.ensureVisible(line);
      expect(line, findsOneWidget, reason: id);
      expect(
        find.descendant(
          of: line,
          matching: find.textContaining('المصدر: قيمة اختبار فقط'),
        ),
        findsOneWidget,
        reason: id,
      );
    }
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('consumable-line-screws.test')),
        matching: find.textContaining('قطعة'),
      ),
      findsWidgets,
    );

    // Purchase tab: whole purchase units, then the cost.
    await t.tap(find.widgetWithText(Tab, 'شراء'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(
      find.text('GASKET-TEST · ${gasket.purchaseCount} لفة'),
      findsOneWidget,
    );
    expect(find.text('SCREW-TEST · 1 علبة'), findsOneWidget);
    expect(find.text('SILICONE-TEST · 1 عبوة'), findsOneWidget);
    final total = find.byKey(const ValueKey('cost-total-syp'));
    await t.ensureVisible(total);
    expect(
      t.widget<Text>(total).data,
      'المجموع: ${moneyText(cost.totals[Currency.syp]!)}',
    );
    expect(find.byKey(const ValueKey('cost-unpriced')), findsOneWidget);
    expect(find.text('سيليكون (اختبار) (SILICONE-TEST)'), findsOneWidget);
    expect(t.takeException(), isNull);
    await _close(t, db);
  });

  testWidgets('a purchase price is entered, edited and may stay empty', (
    t,
  ) async {
    _narrow(t);
    Object? result;
    await t.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () async => result = await showDialog<Object>(
                    context: context,
                    builder: (_) => const SettingsDialog(saw: false),
                  ),
                  child: const Text('new'),
                ),
                TextButton(
                  onPressed: () async => result = await showDialog<Object>(
                    context: context,
                    builder: (_) => SettingsDialog(
                      saw: false,
                      initial: _settings().conversions['GASKET-TEST'],
                    ),
                  ),
                  child: const Text('edit'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    Future<void> field(String label, String text) =>
        t.enterText(find.widgetWithText(TextFormField, label), text);

    await t.tap(find.text('new'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await field('كود المادة', 'TUBE-TEST');
    await field('اسم وحدة الشراء', 'عبوة');
    await field('الاستهلاك لكل وحدة شراء (عدد عشري)', '12');
    await field('المصدر', 'قيمة اختبار فقط');
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await t.pumpAndSettle();
    expect((result! as UnitConversion).pricePerPurchase, isNull);

    await t.tap(find.text('new'));
    await t.pumpAndSettle();
    await field('كود المادة', 'BOX-TEST');
    await field('اسم وحدة الشراء', 'علبة');
    await field('الاستهلاك لكل وحدة شراء (عدد عشري)', '100');
    await t.enterText(find.byKey(const ValueKey('conversion-price')), '25000');
    await field('المصدر', 'قيمة اختبار فقط');
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await t.pumpAndSettle();
    expect(
      (result! as UnitConversion).pricePerPurchase,
      Money(Currency.syp, 25000),
    );

    await t.tap(find.text('edit'));
    await t.pumpAndSettle();
    final price = t.widget<TextFormField>(
      find.byKey(const ValueKey('conversion-price')),
    );
    expect(price.controller!.text, '15000');
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await t.pumpAndSettle();
    final edited = result! as UnitConversion;
    expect(edited.pricePerPurchase, Money(Currency.syp, 15000));
    expect(edited.usagePerPurchase, Rational.fromInt(5));
    expect(edited.purchaseUnitAr, 'لفة');
    expect(t.takeException(), isNull);
  });

  test('an import keeps a price only for the same purchase unit', () {
    final old = _conversion(
      'G',
      'لفة',
      UsageUnit.metre,
      5,
      Money(Currency.syp, 15000),
    );
    expect(
      keepPurchasePrice(
        old,
        _conversion('G', 'لفة', UsageUnit.metre, 5),
      ).pricePerPurchase,
      Money(Currency.syp, 15000),
    );
    expect(
      keepPurchasePrice(
        old,
        _conversion('G', 'لفة', UsageUnit.metre, 10),
      ).pricePerPurchase,
      isNull,
      reason: 'a 10 m roll is not priced like a 5 m roll',
    );
    expect(
      keepPurchasePrice(
        null,
        _conversion('G', 'لفة', UsageUnit.metre, 5),
      ).pricePerPurchase,
      isNull,
    );
  });
}

Future<void> type(WidgetTester t, String key, String text) =>
    t.enterText(find.byKey(ValueKey('consumable-$key')), text);
