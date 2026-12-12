import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// Every rule, conversion and price below is a TEST-ONLY value. None of it is
// catalogue, hardware or market data.
const _assumed = Provenance(
  source: 'قيمة اختبار فقط',
  evidence: EvidenceLevel.assumption,
);
const _verified = Provenance(
  source: 'test catalogue p.9',
  evidence: EvidenceLevel.catalogueVerified,
);

Rational _r(int n, [int d = 1]) => Rational(BigInt.from(n), BigInt.from(d));

SystemDefinition _def() => SystemDefinition(
  reference: const SystemReference(
    id: 'sys',
    companyName: 'Company A',
    systemName: 'System',
    version: '1',
    approval: FormulaApproval.experimental,
  ),
  supportedOpenings: OpeningMode.values.toSet(),
  frameCornerAngle: SourcedAngle(45, _verified),
  sashCornerAngle: SourcedAngle(45, _verified),
  mullionEndAngle: SourcedAngle(90, _verified),
  sashDeductionAtFrame: SourcedMm(34, _verified),
  sashDeductionAtMullion: SourcedMm(13, _verified),
  mullionDeductionAtFrame: SourcedMm(39, _verified),
  mullionDeductionAtMullion: SourcedMm(18, _verified),
  sashGlassDeductionPerSide: SourcedMm(65, _verified),
  fixedGlassDeductionAtFrame: SourcedMm(40, _verified),
  fixedGlassDeductionAtMullion: SourcedMm(20, _verified),
  weldAllowancePerWeldedEnd: SourcedMm(3, _verified),
);

SourcedFormula _f(
  String id,
  String expression,
  FormulaUnit unit, {
  Provenance provenance = _assumed,
  String? reviewedBy,
}) => SourcedFormula(
  id: id,
  expression: expression,
  resultUnit: unit,
  provenance: provenance,
  reviewedBy: reviewedBy,
);

/// Sash gasket: sash perimeter + 5% waste, metres.
final _gasket = ConsumableRule(
  id: 'con.gasket.sash',
  materialCode: 'GASKET-TEST',
  nameAr: 'كاوتش الضلفة (اختبار)',
  usageUnit: UsageUnit.metre,
  scope: ConsumableScope.cell,
  openings: {OpeningMode.hingedLeft, OpeningMode.hingedRight, OpeningMode.tilt},
  quantity: _f('q.gasket', 'sashPerimeter', FormulaUnit.mm),
  wastePercent: 5,
);

/// Fixing screws: one per 300 mm of frame perimeter, no waste.
final _screws = ConsumableRule(
  id: 'con.screws.fix',
  materialCode: 'SCREW-TEST',
  nameAr: 'براغي تثبيت (اختبار)',
  usageUnit: UsageUnit.piece,
  scope: ConsumableScope.window,
  quantity: _f('q.screws', 'ceil(framePerimeter / 300mm)', FormulaUnit.count),
  wastePercent: 0,
);

/// Frame silicone: frame perimeter + 10% waste, metres (tubes come from the
/// purchase conversion).
final _silicone = ConsumableRule(
  id: 'con.silicone',
  materialCode: 'SILICONE-TEST',
  nameAr: 'سيليكون (اختبار)',
  usageUnit: UsageUnit.metre,
  scope: ConsumableScope.window,
  quantity: _f('q.silicone', 'framePerimeter', FormulaUnit.mm),
  wastePercent: 10,
);

CatalogueProfile _profile(String id, String code, ProfileRole role) =>
    CatalogueProfile(
      id: id,
      systemId: 'sys',
      code: code,
      name: 'Test $code',
      role: role,
      stockLengthMm: 6500,
    );

WorkshopCatalogue _catalogue({
  List<ConsumableRule>? consumables,
  List<SteelRule> steel = const [],
}) => WorkshopCatalogue(
  companies: [CatalogueCompany(id: 'co', name: 'Company A')],
  systems: [
    CatalogueSystem(
      companyId: 'co',
      definition: _def(),
      steelRules: steel,
      consumableRules: consumables ?? [_gasket, _screws, _silicone],
    ),
  ],
  profiles: [
    _profile('pF', 'F-TEST', ProfileRole.frame),
    _profile('pS', 'S-TEST', ProfileRole.sash),
    _profile('pM', 'M-TEST', ProfileRole.mullion),
  ],
);

const _key = SystemVersionKey('sys', '1');

/// 1200 x 1500, one hinged sash.
GridWindowCalculation _window({int quantity = 1}) => calculateGridWindow(
  GridWindowDesign(
    widthMm: 1200,
    heightMm: 1500,
    quantity: quantity,
    system: _def().reference,
    columns: [
      GridColumn(
        widthMm: 1200,
        rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedLeft)],
      ),
    ],
  ),
  _def(),
);

/// 1500 x 1500, two hinged sashes and a mullion.
GridWindowCalculation _twoSashes() => calculateGridWindow(
  GridWindowDesign(
    widthMm: 1500,
    heightMm: 1500,
    quantity: 1,
    system: _def().reference,
    columns: [
      GridColumn(
        widthMm: 750,
        rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedLeft)],
      ),
      GridColumn(
        widthMm: 750,
        rows: [GridRow(heightMm: 1500, opening: OpeningMode.fixed)],
      ),
    ],
  ),
  _def(),
);

UnitConversion _conv(
  String code,
  String unitAr,
  UsageUnit unit,
  Rational per, {
  Money? price,
}) => UnitConversion(
  materialCode: code,
  purchaseUnitAr: unitAr,
  usageUnit: unit,
  usagePerPurchase: per,
  provenance: _assumed,
  pricePerPurchase: price,
);

final _conversions = {
  // 1 roll = 5 m, 1 box = 100 screws, 1 tube = 12 m of bead: test values.
  'GASKET-TEST': _conv(
    'GASKET-TEST',
    'لفة',
    UsageUnit.metre,
    _r(5),
    price: const Money(Currency.syp, 15000),
  ),
  'SCREW-TEST': _conv(
    'SCREW-TEST',
    'علبة',
    UsageUnit.piece,
    _r(100),
    price: const Money(Currency.syp, 25000),
  ),
  'SILICONE-TEST': _conv('SILICONE-TEST', 'عبوة', UsageUnit.metre, _r(12)),
};

void main() {
  group('1200 x 1500 window: gasket, screws, silicone', () {
    final calc = _window();
    final m = _catalogue().materialsFor(_key, calc);
    final byId = {for (final c in m.consumables) c.ruleId: c};

    test('three lines in their units, with source and formula', () {
      expect(m.unresolved, isEmpty);
      expect(byId.keys, ['con.gasket.sash', 'con.screws.fix', 'con.silicone']);
      final sash = calc.cells.single;
      expect((sash.sashWidthMm, sash.sashHeightMm), (1132, 1432));

      final gasket = byId['con.gasket.sash']!;
      expect(gasket.usageUnit, UsageUnit.metre);
      expect(gasket.netQuantity, _r(5128, 1000)); // 2 × (1132 + 1432) mm
      expect(gasket.quantity, _r(5128 * 105, 100000)); // + 5%: 5.3844 m
      expect(gasket.expression, 'sashPerimeter');
      expect(gasket.provenance.evidence, EvidenceLevel.assumption);
      expect(gasket.conditionsAr, contains('هالك 5%'));

      final screws = byId['con.screws.fix']!;
      expect(screws.usageUnit, UsageUnit.piece);
      expect(screws.quantity, _r(18)); // ceil(5400 / 300)
      expect(screws.conditionsAr, contains('لكل شباك'));

      final silicone = byId['con.silicone']!;
      expect(silicone.netQuantity, _r(54, 10)); // 5.4 m
      expect(silicone.quantity, _r(594, 100)); // 5.94 m, not rounded
    });

    test('purchase rounds up only at the purchase step', () {
      final list = purchaseList(calc, m, conversions: _conversions);
      // Only the profiles (no bar conversion in this test) stay unresolved.
      expect(list.unresolved, [
        'لا يوجد تحويل شراء للمادة F-TEST.',
        'لا يوجد تحويل شراء للمادة S-TEST.',
      ]);
      final byCode = {for (final l in list.lines) l.materialCode: l};
      expect(byCode['GASKET-TEST']!.kind, PurchaseKind.consumable);
      expect(byCode['GASKET-TEST']!.usage, _r(53844, 10000));
      expect(byCode['GASKET-TEST']!.purchaseCount, 2); // 5.3844 / 5 → 2
      expect(byCode['SCREW-TEST']!.purchaseCount, 1); // 18 / 100 → 1
      expect(byCode['SILICONE-TEST']!.purchaseCount, 1); // 5.94 / 12 → 1
      expect(byCode['SILICONE-TEST']!.purchaseUnitAr, 'عبوة');
    });

    test('cost total leaves out unpriced materials and names them', () {
      final list = purchaseList(calc, m, conversions: _conversions);
      final cost = purchaseCost(list);
      expect(cost.totals, {
        Currency.syp: const Money(Currency.syp, 2 * 15000 + 25000),
      });
      expect(cost.unpriced.map((l) => l.nameAr), ['سيليكون (اختبار)']);
      expect(cost.unpriced.single.cost, isNull);
      expect(cost.isComplete, isFalse);
      expect(cost.isLowerBound, isFalse);
    });

    test('quantity scales with the window count before waste', () {
      final two = _catalogue().materialsFor(_key, _window(quantity: 2));
      final g = two.consumables.firstWhere((c) => c.ruleId == _gasket.id);
      expect(g.netQuantity, _r(2 * 5128, 1000));
    });
  });

  group('consumable rules', () {
    test('validation', () {
      expect(
        () => ConsumableRule(
          id: 'x',
          materialCode: 'X',
          nameAr: 'س',
          usageUnit: UsageUnit.metre,
          scope: ConsumableScope.window,
          quantity: _f('q', '2', FormulaUnit.count),
          wastePercent: 0,
        ),
        throwsArgumentError,
        reason: 'a metre rule needs a length formula',
      );
      expect(
        () => ConsumableRule(
          id: 'x',
          materialCode: 'X',
          nameAr: 'س',
          usageUnit: UsageUnit.piece,
          scope: ConsumableScope.window,
          quantity: _f('q', '2', FormulaUnit.count),
          wastePercent: 101,
        ),
        throwsArgumentError,
      );
      expect(
        () => ConsumableRule(
          id: 'x',
          materialCode: 'X',
          nameAr: 'س',
          usageUnit: UsageUnit.metre,
          scope: ConsumableScope.window,
          quantity: _f('q', 'sashPerimeter', FormulaUnit.mm),
          wastePercent: 0,
        ),
        throwsArgumentError,
        reason: 'a window rule cannot use a cell variable',
      );
      expect(
        () => ConsumableRule(
          id: 'x',
          materialCode: 'X',
          nameAr: 'س',
          usageUnit: UsageUnit.metre,
          scope: ConsumableScope.cell,
          quantity: _f('q', 'sashPerimeter', FormulaUnit.mm),
          wastePercent: 0,
        ),
        throwsArgumentError,
        reason: 'a cell rule needs openings',
      );
      expect(
        () => ConsumableRule(
          id: 'x',
          materialCode: 'X',
          nameAr: 'س',
          usageUnit: UsageUnit.squareMetre,
          scope: ConsumableScope.window,
          quantity: _f('q', '2', FormulaUnit.count),
          wastePercent: 0,
        ),
        throwsArgumentError,
      );
    });

    test('litres from a perimeter keep their fraction', () {
      final rule = ConsumableRule(
        id: 'con.litres',
        materialCode: 'FOAM-TEST',
        nameAr: 'فوم (اختبار)',
        usageUnit: UsageUnit.litre,
        scope: ConsumableScope.window,
        quantity: _f(
          'q.l',
          'framePerimeter / 1000mm * 0.03',
          FormulaUnit.count,
        ),
        wastePercent: 0,
      );
      final m = _catalogue(consumables: [rule]).materialsFor(_key, _window());
      expect(m.consumables.single.quantity, _r(162, 1000)); // 5.4 × 0.03
    });

    test('bead gasket from each glass pane, fixed and sash cells alike', () {
      final rule = ConsumableRule(
        id: 'con.bead',
        materialCode: 'BEAD-GASKET-TEST',
        nameAr: 'كاوتش كبس الزجاج (اختبار)',
        usageUnit: UsageUnit.metre,
        scope: ConsumableScope.cell,
        openings: OpeningMode.values.toSet(),
        quantity: _f('q.b', 'glassPerimeter', FormulaUnit.mm),
        wastePercent: 0,
      );
      final calc = _twoSashes();
      final m = _catalogue(consumables: [rule]).materialsFor(_key, calc);
      final expected = calc.cells.fold<int>(
        0,
        (s, c) => s + 2 * (c.glassWidthMm + c.glassHeightMm),
      );
      expect(m.consumables.single.quantity, _r(expected, 1000));
    });

    test('screws per steel piece and steel for frame, sash and mullion', () {
      final steel = [
        for (final (id, profile) in [
          ('s.f', 'pF'),
          ('s.s', 'pS'),
          ('s.m', 'pM'),
        ])
          SteelRule(
            id: id,
            profileId: profile,
            steelCode: 'ST-$id',
            steelName: 'حديد $id',
            endDeduction: SourcedMm(20, _assumed),
          ),
      ];
      final rule = ConsumableRule(
        id: 'con.steel.screws',
        materialCode: 'STEEL-SCREW-TEST',
        nameAr: 'براغي الحديد (اختبار)',
        usageUnit: UsageUnit.piece,
        scope: ConsumableScope.window,
        quantity: _f('q.ss', 'steelPieces * 4', FormulaUnit.count),
        wastePercent: 0,
      );
      final calc = _twoSashes();
      final m = _catalogue(
        consumables: [rule],
        steel: steel,
      ).materialsFor(_key, calc);
      expect(m.unresolved, isEmpty);
      expect(m.steel.map((s) => s.role).toSet(), {
        PieceRole.frame,
        PieceRole.sash,
        PieceRole.mullion,
      });
      for (final s in m.steel) {
        expect(s.axis, isNotNull);
      }
      final pieces = calc.pieces.fold<int>(
        0,
        (s, p) => s + p.quantityPerWindow,
      );
      expect(m.consumables.single.quantity, _r(pieces * 4));
    });

    test('conditions filter cells; a missing variable is unresolved', () {
      final tall = ConsumableRule(
        id: 'con.tall',
        materialCode: 'T',
        nameAr: 'مادة للضلف الطويلة',
        usageUnit: UsageUnit.piece,
        scope: ConsumableScope.cell,
        openings: OpeningMode.values.toSet(),
        conditions: [RangeCondition('sashHeight', min: 2000)],
        quantity: _f('q.t', '1', FormulaUnit.count),
        wastePercent: 0,
      );
      final m = _catalogue(
        consumables: [tall],
      ).materialsFor(_key, _twoSashes());
      // The fixed cell has no sash height: reported, and no partial total.
      expect(m.consumables, isEmpty);
      expect(m.unresolved.single, contains('مادة للضلف الطويلة'));
    });

    test('colour that follows the profile needs a profile colour', () {
      final rule = ConsumableRule(
        id: 'con.col',
        materialCode: 'COL',
        nameAr: 'كاوتش ملوّن',
        usageUnit: UsageUnit.metre,
        scope: ConsumableScope.window,
        quantity: _f('q.c', 'framePerimeter', FormulaUnit.mm),
        wastePercent: 0,
        colour: AccessoryColour.followsProfile,
      );
      final c = _catalogue(consumables: [rule]);
      final none = c.materialsFor(_key, _window());
      expect(none.consumables, isEmpty);
      expect(none.unresolved.single, contains('لون القطاع غير محدد'));
      final brown = c.materialsFor(_key, _window(), profileColour: 'بني');
      expect(brown.consumables.single.colour, 'بني');
    });

    test('JSON round trip is exact and strict', () {
      for (final r in [_gasket, _screws, _silicone]) {
        final json = jsonDecode(jsonEncode(r.toJson())) as Map<String, Object?>;
        expect(
          jsonEncode(ConsumableRule.fromJson(json).toJson()),
          jsonEncode(json),
        );
        expect(
          () => ConsumableRule.fromJson({...json, 'extra': 1}),
          throwsFormatException,
        );
        expect(
          () => ConsumableRule.fromJson({...json}..remove('wastePercent')),
          throwsFormatException,
        );
      }
    });

    test('existing accessory rules can use the new window variables', () {
      final rule = AccessoryRule(
        id: 'acc.fix',
        materialCode: 'FIX',
        nameAr: 'قطعة تثبيت',
        unitAr: 'قطعة',
        openings: {OpeningMode.hingedLeft},
        quantity: _f('q.a', 'ceil(framePerimeter / 1000mm)', FormulaUnit.count),
      );
      final m = calculateMaterials(
        _window(),
        profiles: const [],
        accessoryRules: [rule],
      );
      expect(m.accessories.single.quantity, 6); // ceil(5.4)
    });
  });

  group('purchase and cost', () {
    final calc = _window();
    final m = _catalogue().materialsFor(_key, calc);

    test('no conversion or a wrong unit is unresolved and not costed', () {
      final list = purchaseList(
        calc,
        m,
        conversions: {
          'GASKET-TEST': _conv('GASKET-TEST', 'علبة', UsageUnit.piece, _r(1)),
        },
      );
      expect(list.lines, isEmpty);
      // Two profiles, the gasket (wrong unit), screws and silicone.
      expect(list.unresolved, hasLength(5));
      expect(list.unresolved, contains(contains('GASKET-TEST')));
      final cost = purchaseCost(list);
      expect(cost.totals, isEmpty);
      expect(cost.notCosted, hasLength(5));
    });

    test('currencies are totalled apart, never converted', () {
      final list = purchaseList(
        calc,
        m,
        conversions: {
          ..._conversions,
          'SILICONE-TEST': _conv(
            'SILICONE-TEST',
            'عبوة',
            UsageUnit.metre,
            _r(12),
            price: const Money(Currency.usd, 350),
          ),
        },
      );
      final cost = purchaseCost(list);
      expect(cost.totals, {
        Currency.syp: const Money(Currency.syp, 55000),
        Currency.usd: const Money(Currency.usd, 350),
      });
      expect(cost.unpriced, isEmpty);
    });

    test('a price of zero is a price; no price is not zero', () {
      final list = purchaseList(
        calc,
        m,
        conversions: {
          for (final e in _conversions.entries)
            e.key: e.value.withPrice(const Money(Currency.syp, 0)),
        },
      );
      final cost = purchaseCost(list);
      expect(cost.unpriced, isEmpty);
      expect(cost.totals[Currency.syp], const Money(Currency.syp, 0));
      expect(
        () => _conversions['SCREW-TEST']!.withPrice(
          const Money(Currency.syp, -1),
        ),
        throwsArgumentError,
      );
    });

    test('conversion JSON: old files read with no price, unchanged', () {
      final old = _conv('X', 'علبة', UsageUnit.piece, _r(100)).toJson();
      expect(old.containsKey('pricePerPurchase'), isFalse);
      final back = UnitConversion.fromJson(old);
      expect(back.pricePerPurchase, isNull);
      expect(jsonEncode(back.toJson()), jsonEncode(old));

      final priced = _conversions['GASKET-TEST']!.toJson();
      final again = UnitConversion.fromJson(
        jsonDecode(jsonEncode(priced)) as Map<String, Object?>,
      );
      expect(again.pricePerPurchase, const Money(Currency.syp, 15000));
      expect(jsonEncode(again.toJson()), jsonEncode(priced));
      expect(
        () => UnitConversion.fromJson({...priced, 'other': 1}),
        throwsFormatException,
      );
      expect(
        () => UnitConversion.fromJson({
          ...priced,
          'pricePerPurchase': {'currency': 'eur', 'minor': 1},
        }),
        throwsFormatException,
      );
    });
  });

  group('catalogue format 7', () {
    test('rules round-trip with nothing changed', () {
      final c = _catalogue();
      final text = jsonEncode(c.toJson());
      expect(text, contains('"version":7'));
      final back = WorkshopCatalogue.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(jsonEncode(back.toJson()), text);
      expect(back.systems.single.consumableRules, hasLength(3));
    });

    test('format 6 gains empty consumable rules and nothing else', () {
      final current =
          jsonDecode(jsonEncode(_catalogue(consumables: []).toJson()))
              as Map<String, Object?>;
      final six = {
        ...current,
        'version': 6,
        'systems': [
          for (final s in current['systems']! as List)
            {...(s as Map<String, Object?>)}..remove('consumableRules'),
        ],
      };
      final migrated = migrateCatalogueJson(six);
      expect(migrated, equals(current));
      final c = WorkshopCatalogue.fromJson(six);
      expect(c.systems.single.consumableRules, isEmpty);
      expect(jsonEncode(c.toJson()), jsonEncode(current));
    });

    test(
      'strict: format 6 with consumable rules, or 7 without, is refused',
      () {
        final current =
            jsonDecode(jsonEncode(_catalogue().toJson()))
                as Map<String, Object?>;
        expect(
          () => WorkshopCatalogue.fromJson({...current, 'version': 6}),
          throwsFormatException,
        );
        final missing = {
          ...current,
          'systems': [
            for (final s in current['systems']! as List)
              {...(s as Map<String, Object?>)}..remove('consumableRules'),
          ],
        };
        expect(
          () => WorkshopCatalogue.fromJson(missing),
          throwsFormatException,
        );
        expect(
          () => WorkshopCatalogue.fromJson({...current, 'version': 8}),
          throwsFormatException,
        );
      },
    );

    test('put, remove, copy to a new version, and approval blockers', () {
      var c = _catalogue(consumables: []);
      c = c.putConsumableRule(_key, _gasket);
      c = c.putConsumableRule(_key, _screws);
      expect(c.system('sys', '1')!.consumableRules, hasLength(2));
      c = c.removeMaterialRule(_key, _screws.id);
      expect(c.system('sys', '1')!.consumableRules.single.id, _gasket.id);

      final blockers = c.approvalBlockers(_key);
      expect(blockers, contains(contains('كاوتش الضلفة (اختبار)')));

      final v2 = c.createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {'pF': 'pF2', 'pS': 'pS2', 'pM': 'pM2'},
      );
      expect(
        jsonEncode(v2.system('sys', '2')!.consumableRules.single.toJson()),
        jsonEncode(_gasket.toJson()),
      );
    });

    test('rule IDs are unique across steel, accessory and consumable', () {
      expect(
        () => CatalogueSystem(
          companyId: 'co',
          definition: _def(),
          steelRules: [
            SteelRule(
              id: _gasket.id,
              profileId: 'pF',
              steelCode: 'S',
              steelName: 'س',
              endDeduction: SourcedMm(10, _assumed),
            ),
          ],
          consumableRules: [_gasket],
        ),
        throwsArgumentError,
      );
    });
  });
}
