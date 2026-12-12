import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// W1.6. All rules and weights are TEST-ONLY values, not hardware data.
const _src = Provenance(
  source: 'دليل اختبار الإكسسوار ص.7',
  evidence: EvidenceLevel.catalogueVerified,
);

AccessoryRule _rule(
  String id,
  String expression, {
  String code = 'ACC',
  String name = 'إكسسوار',
  List<RangeCondition> conditions = const [],
  AccessoryColour colour = AccessoryColour.fixed,
}) => AccessoryRule(
  id: id,
  materialCode: code,
  nameAr: name,
  unitAr: 'قطعة',
  openings: {OpeningMode.hingedLeft, OpeningMode.hingedRight},
  conditions: conditions,
  colour: colour,
  quantity: SourcedFormula(
    id: 'q.$id',
    expression: expression,
    resultUnit: FormulaUnit.count,
    provenance: _src,
  ),
);

/// 1000 x 1500 single hinged sash on the reference sample system.
GridWindowCalculation _calc({int width = 1000, int height = 1500}) =>
    calculateGridWindow(
      GridWindowDesign(
        widthMm: width,
        heightMm: height,
        quantity: 2,
        system: experimentalAtlantik750.reference,
        columns: [
          GridColumn(
            widthMm: width,
            rows: [GridRow(heightMm: height, opening: OpeningMode.hingedLeft)],
          ),
        ],
      ),
      experimentalAtlantik750,
    );

const _frame = MaterialProfile(
  id: 'pF',
  code: 'F-1',
  name: 'Frame',
  role: PieceRole.frame,
  stockLengthMm: 6500,
);

MaterialProfile _sash({int? weight}) => MaterialProfile(
  id: 'pS',
  code: 'S-1',
  name: 'Sash',
  role: PieceRole.sash,
  stockLengthMm: 6500,
  weightGramsPerMetre: weight,
);

/// Expected kg, computed independently of the engine: profile g/m x
/// perimeter + glass g/m2 x area, rounded up.
int _expectedKg(GridWindowCalculation c, int gPerM, int gPerM2) {
  final cell = c.cells.single;
  final grams =
      2 * (cell.sashWidthMm! + cell.sashHeightMm!) / 1000 * gPerM +
      cell.glassWidthMm * cell.glassHeightMm / 1e6 * gPerM2;
  return (grams / 1000).ceil();
}

void main() {
  test('a keep every 50 cm of sash height, with its source', () {
    final c = _calc();
    final m = calculateMaterials(
      c,
      profiles: [_frame, _sash()],
      accessoryRules: [
        _rule('keeps', 'ceil(sashHeight / 500mm)', name: 'بصمة'),
      ],
    );
    final h = c.cells.single.sashHeightMm!;
    final line = m.accessories.single;
    expect(line.quantity, ((h + 499) ~/ 500) * 2); // two windows
    expect(line.provenance.source, 'دليل اختبار الإكسسوار ص.7');
    expect(line.expression, 'ceil(sashHeight / 500mm)');
    expect(line.conditionsAr, contains('مفصلي يسار'));
    expect(line.colour, isNull);
  });

  group('hinges by sash weight', () {
    final rules = [
      _rule(
        'h.light',
        '2',
        code: 'HINGE',
        conditions: [RangeCondition('sashWeightKg', max: 40)],
      ),
      _rule(
        'h.heavy',
        '3',
        code: 'HINGE',
        conditions: [RangeCondition('sashWeightKg', min: 41)],
      ),
    ];

    test('the weight picks exactly one tier', () {
      final c = _calc();
      final kg = _expectedKg(c, 1200, 20000);
      final m = calculateMaterials(
        c,
        profiles: [_frame, _sash(weight: 1200)],
        accessoryRules: rules,
        glassGramsPerSquareMetre: 20000,
      );
      expect(m.unresolved, isEmpty);
      final line = m.accessories.single;
      expect(line.ruleId, kg <= 40 ? 'h.light' : 'h.heavy');
      expect(line.conditionsAr, contains('وزن الضلفة'));
    });

    test('heavier glass moves the sash to the heavy tier', () {
      final c = _calc(width: 1400, height: 2200);
      expect(_expectedKg(c, 1200, 40000), greaterThan(40));
      final m = calculateMaterials(
        c,
        profiles: [_frame, _sash(weight: 1200)],
        accessoryRules: rules,
        glassGramsPerSquareMetre: 40000,
      );
      expect(m.accessories.single.ruleId, 'h.heavy');
      expect(m.accessories.single.quantity, 6);
    });

    test('unknown glass weight: unresolved with the reason, no line', () {
      final m = calculateMaterials(
        _calc(),
        profiles: [_frame, _sash(weight: 1200)],
        accessoryRules: rules,
      );
      expect(m.accessories, isEmpty);
      expect(m.unresolved.first, contains('وزن الزجاج'));
    });

    test('unknown profile weight names the profile', () {
      final m = calculateMaterials(
        _calc(),
        profiles: [_frame, _sash()],
        accessoryRules: rules,
        glassGramsPerSquareMetre: 20000,
      );
      expect(m.accessories, isEmpty);
      expect(m.unresolved.first, contains('S-1'));
    });

    test('a quantity formula that uses the weight is also checked', () {
      final m = calculateMaterials(
        _calc(),
        profiles: [_frame, _sash()],
        accessoryRules: [_rule('w', 'ceil(sashWeightKg / 20)')],
      );
      expect(m.accessories, isEmpty);
      expect(m.unresolved.single, contains('وزن الضلفة غير معروف'));
    });
  });

  test('espagnolette by sash height: one tier applies', () {
    final c = _calc();
    final h = c.cells.single.sashHeightMm!;
    final m = calculateMaterials(
      c,
      profiles: [_frame, _sash()],
      accessoryRules: [
        _rule(
          'esp.short',
          '1',
          code: 'ESP-800',
          conditions: [RangeCondition('sashHeight', max: 1000)],
        ),
        _rule(
          'esp.mid',
          '1',
          code: 'ESP-1400',
          conditions: [RangeCondition('sashHeight', min: 1001, max: 1600)],
        ),
        _rule(
          'esp.tall',
          '1',
          code: 'ESP-2000',
          conditions: [RangeCondition('sashHeight', min: 1601)],
        ),
      ],
    );
    expect(h, inInclusiveRange(1001, 1600));
    expect(m.accessories.map((a) => a.materialCode), ['ESP-1400']);
  });

  group('accessory colour follows the profile colour', () {
    final handle = _rule(
      'handle',
      '1',
      code: 'HANDLE',
      name: 'مقبض',
      colour: AccessoryColour.followsProfile,
    );

    test('takes the window colour', () {
      final m = calculateMaterials(
        _calc(),
        profiles: [_frame, _sash()],
        accessoryRules: [handle],
        profileColour: 'بني',
      );
      expect(m.accessories.single.colour, 'بني');
    });

    test('without a colour it is unresolved', () {
      final m = calculateMaterials(
        _calc(),
        profiles: [_frame, _sash()],
        accessoryRules: [handle],
      );
      expect(m.accessories, isEmpty);
      expect(m.unresolved.single, contains('لون القطاع غير محدد'));
    });

    test('purchase list keeps colours apart', () {
      final c = _calc();
      MaterialsCalculation of(String colour) => calculateMaterials(
        c,
        profiles: [_frame, _sash()],
        accessoryRules: [handle],
        profileColour: colour,
      );
      final brown = of('بني').accessories.single;
      final white = of('أبيض').accessories.single;
      final both = MaterialsCalculation(
        profiles: const [],
        steel: const [],
        accessories: [brown, white],
        unresolved: const [],
      );
      final list = purchaseList(
        c,
        both,
        conversions: {
          'HANDLE': UnitConversion(
            materialCode: 'HANDLE',
            usageUnit: UsageUnit.piece,
            purchaseUnitAr: 'قطعة',
            usagePerPurchase: Rational.fromInt(1),
            provenance: _src,
          ),
        },
      );
      expect(list.lines.map((l) => l.nameAr), ['مقبض (بني)', 'مقبض (أبيض)']);
    });
  });

  group('catalogue format 6', () {
    test('profile weight, glass weight and colour rule round-trip', () {
      final c = WorkshopCatalogue(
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
            glassGramsPerSquareMetre: 20000,
            accessoryRules: [
              _rule('handle', '1', colour: AccessoryColour.followsProfile),
            ],
          ),
        ],
        profiles: [
          CatalogueProfile(
            id: 'pS',
            systemId: experimentalAtlantik750.reference.id,
            code: 'S-1',
            name: 'Sash',
            role: ProfileRole.sash,
            weightGramsPerMetre: 1200,
          ),
        ],
      );
      final text = jsonEncode(c.toJson());
      final back = WorkshopCatalogue.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(jsonEncode(back.toJson()), text);
      expect(back.systems.single.glassGramsPerSquareMetre, 20000);
      expect(back.profiles.single.weightGramsPerMetre, 1200);
      expect(
        back.systems.single.accessoryRules.single.colour,
        AccessoryColour.followsProfile,
      );
    });

    test('format 5 migrates with nothing guessed', () {
      final five = {
        'format': 'pvc-diamond-catalogue',
        'version': 5,
        'companies': [
          {'id': 'co', 'name': 'Company A', 'country': null, 'notes': null},
        ],
        'systems': [
          {
            'companyId': 'co',
            'derivedFrom': null,
            'definition': systemDefinitionToJson(
              systemDefinitionFromJson({
                ...systemDefinitionToJson(experimentalAtlantik750),
                'reference': {
                  ...(systemDefinitionToJson(
                        experimentalAtlantik750,
                      )['reference']!
                      as Map<String, Object?>),
                  'companyName': 'Company A',
                },
              }),
            ),
            'formulas': <Object?>[],
            'examples': <Object?>[],
            'steelRules': <Object?>[],
            'accessoryRules': [
              {..._rule('k', '2').toJson()}..remove('colour'),
            ],
            'approvedBy': null,
          },
        ],
        'profiles': [
          {
            'id': 'p1',
            'systemId': experimentalAtlantik750.reference.id,
            'systemVersion': experimentalAtlantik750.reference.version,
            'code': 'F-1',
            'name': 'Frame',
            'role': 'frame',
            'wallThicknessMicrometres': null,
            'stockLengthMm': 6500,
            'imageAssetId': null,
          },
        ],
      };
      final c = WorkshopCatalogue.fromJson(
        jsonDecode(jsonEncode(five)) as Map<String, Object?>,
      );
      expect(c.toJson()['version'], catalogueFormatVersion);
      expect(c.systems.single.glassGramsPerSquareMetre, isNull);
      expect(c.profiles.single.weightGramsPerMetre, isNull);
      expect(
        c.systems.single.accessoryRules.single.colour,
        AccessoryColour.fixed,
      );
    });

    test('setGlassWeight edits an experimental version and can clear', () {
      final c = WorkshopCatalogue(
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
      final key = c.systems.single.key;
      final set = c.setGlassWeight(key, 25000);
      expect(set.systems.single.glassGramsPerSquareMetre, 25000);
      expect(
        set.setGlassWeight(key, null).systems.single.glassGramsPerSquareMetre,
        isNull,
      );
    });
  });
}
