import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// All rules below are TEST-ONLY values, not catalogue or hardware data.
const _verified = Provenance(
  source: 'test catalogue p.3',
  evidence: EvidenceLevel.catalogueVerified,
);
const _assumed = Provenance(source: 'test', evidence: EvidenceLevel.assumption);

SystemDefinition _def({String version = '1'}) => SystemDefinition(
  reference: SystemReference(
    id: 'sys',
    companyName: 'Company A',
    systemName: 'System',
    version: version,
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

CatalogueProfile _profile(String id, String code, ProfileRole role) =>
    CatalogueProfile(
      id: id,
      systemId: 'sys',
      code: code,
      name: 'Test $code',
      role: role,
      stockLengthMm: 6500,
    );

SourcedFormula _count(
  String id,
  String expression, {
  String? reviewedBy = 'مراجع',
  Provenance provenance = _verified,
}) => SourcedFormula(
  id: id,
  expression: expression,
  resultUnit: FormulaUnit.count,
  provenance: provenance,
  reviewedBy: reviewedBy,
);

final _frameSteel = SteelRule(
  id: 'steel.frame',
  profileId: 'pF',
  steelCode: 'ST-TEST-1',
  steelName: 'حديد اختبار للحلق',
  endDeduction: SourcedMm(20, _verified),
);

final _sashSteel = SteelRule(
  id: 'steel.sash',
  profileId: 'pS',
  steelCode: 'ST-TEST-2',
  steelName: 'حديد اختبار للضلفة',
  endDeduction: SourcedMm(15, _verified),
  minPieceLengthMm: 1000,
);

final _keeps = AccessoryRule(
  id: 'acc.keeps',
  materialCode: 'KEEP-TEST',
  nameAr: 'بصمة (اختبار)',
  unitAr: 'قطعة',
  openings: {OpeningMode.hingedLeft, OpeningMode.hingedRight},
  quantity: _count('q.keeps', 'ceil(sashPerimeter / 500mm)'),
);

final _hingesShort = AccessoryRule(
  id: 'acc.hinges.short',
  materialCode: 'HINGE-TEST',
  nameAr: 'مفصلة (اختبار)',
  unitAr: 'قطعة',
  openings: {OpeningMode.hingedLeft, OpeningMode.hingedRight},
  conditions: [RangeCondition('sashHeight', max: 1200)],
  quantity: _count('q.h2', '2'),
);

final _hingesTall = AccessoryRule(
  id: 'acc.hinges.tall',
  materialCode: 'HINGE-TEST',
  nameAr: 'مفصلة (اختبار)',
  unitAr: 'قطعة',
  openings: {OpeningMode.hingedLeft, OpeningMode.hingedRight},
  conditions: [RangeCondition('sashHeight', min: 1201)],
  quantity: _count('q.h3', '3'),
);

WorkshopCatalogue _catalogue({
  List<SteelRule>? steel,
  List<AccessoryRule>? accessories,
  List<CatalogueProfile>? profiles,
}) => WorkshopCatalogue(
  companies: [CatalogueCompany(id: 'co', name: 'Company A')],
  systems: [
    CatalogueSystem(
      companyId: 'co',
      definition: _def(),
      steelRules: steel ?? [_frameSteel, _sashSteel],
      accessoryRules: accessories ?? [_keeps, _hingesShort, _hingesTall],
    ),
  ],
  profiles:
      profiles ??
      [
        _profile('pF', 'F-TEST', ProfileRole.frame),
        _profile('pS', 'S-TEST', ProfileRole.sash),
        _profile('pM', 'M-TEST', ProfileRole.mullion),
        _profile('pB', 'B-TEST', ProfileRole.bead),
      ],
);

const _key = SystemVersionKey('sys', '1');

/// 1500 x 1500, two hinged sashes split by a mullion, quantity 2.
GridWindowCalculation _twoSashes({
  OpeningMode right = OpeningMode.hingedRight,
}) => calculateGridWindow(
  GridWindowDesign(
    widthMm: 1500,
    heightMm: 1500,
    quantity: 2,
    system: _def().reference,
    columns: [
      GridColumn(
        widthMm: 750,
        rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedLeft)],
      ),
      GridColumn(widthMm: 750, rows: [GridRow(heightMm: 1500, opening: right)]),
    ],
  ),
  _def(),
);

void main() {
  group('materials for a two-sash window', () {
    final calc = _twoSashes();
    final m = _catalogue().materialsFor(_key, calc);

    test('profile totals per catalogue profile match the cut list', () {
      expect(m.unresolved, isEmpty);
      final byRole = {for (final l in m.profiles) l.role: l};
      expect(byRole.keys.toSet(), {
        PieceRole.frame,
        PieceRole.sash,
        PieceRole.mullion,
      });
      final totals = calc.profileCutLengthMmByRole;
      for (final l in m.profiles) {
        expect(l.totalCutLengthMm, totals[l.role]);
        expect(l.stockLengthMm, 6500);
      }
      expect(byRole[PieceRole.frame]!.code, 'F-TEST');
      expect(byRole[PieceRole.frame]!.pieces, 8); // 4 per window x 2
    });

    test('steel = finished length - deduction at both ends', () {
      final frame = m.steel.where((s) => s.ruleId == 'steel.frame').toList();
      // Two frame groups (horizontal and vertical), both 1500 finished.
      expect(frame.map((s) => (s.lengthMm, s.quantity)).toSet(), {(1460, 4)});
      expect(frame.length, 2);
      // Sash steel only on pieces >= 1000 mm: verticals 1432, not 703.
      final sash = m.steel.where((s) => s.ruleId == 'steel.sash').single;
      expect((sash.lengthMm, sash.quantity), (1432 - 30, 8));
      expect(sash.profileCode, 'S-TEST');
    });

    test('accessories follow formula + condition per sash', () {
      final byRule = {for (final a in m.accessories) a.ruleId: a};
      // Sash 703 x 1432: perimeter 4270 -> ceil(8.54) = 9 per sash,
      // 2 sashes, 2 windows.
      expect(byRule['acc.keeps']!.quantity, 36);
      // Sash height 1432 > 1200: 3 hinges per sash; the short rule is unused.
      expect(byRule['acc.hinges.tall']!.quantity, 12);
      expect(byRule.containsKey('acc.hinges.short'), isFalse);
    });

    test('the manufacturing calculation itself is unchanged', () {
      expect(
        jsonEncode(gridCalculationToJson(_twoSashes())),
        jsonEncode(gridCalculationToJson(calc)),
      );
    });
  });

  group('nothing is guessed', () {
    test('missing or ambiguous profiles are reported', () {
      final noMullion = _catalogue(
        steel: [],
        profiles: [
          _profile('pF', 'F-TEST', ProfileRole.frame),
          _profile('pS', 'S-TEST', ProfileRole.sash),
        ],
      ).materialsFor(_key, _twoSashes());
      expect(noMullion.unresolved.single, contains('القاطع'));
      expect(
        noMullion.profiles.map((p) => p.role),
        isNot(contains(PieceRole.mullion)),
      );

      final twoFrames = _catalogue(
        steel: [],
        profiles: [
          _profile('pF', 'F-TEST', ProfileRole.frame),
          _profile('pF2', 'F-OTHER', ProfileRole.frame),
          _profile('pS', 'S-TEST', ProfileRole.sash),
          _profile('pM', 'M-TEST', ProfileRole.mullion),
        ],
      ).materialsFor(_key, _twoSashes());
      expect(twoFrames.unresolved.single, contains('F-OTHER'));
    });

    test('non-whole quantities are refused, with no partial total', () {
      final raw = AccessoryRule(
        id: 'acc.raw',
        materialCode: 'RAW',
        nameAr: 'كمية غير مقرّبة',
        unitAr: 'قطعة',
        openings: {OpeningMode.hingedLeft, OpeningMode.hingedRight},
        quantity: _count('q.raw', 'sashPerimeter / 500mm'),
      );
      final m = _catalogue(accessories: [raw]).materialsFor(_key, _twoSashes());
      expect(m.accessories, isEmpty);
      expect(m.unresolved.first, contains('ceil'));
      expect(m.isComplete, isFalse);
    });

    test('sash variables are unavailable on fixed cells', () {
      final onFixed = AccessoryRule(
        id: 'acc.fixed',
        materialCode: 'FX',
        nameAr: 'إكسسوار ثابت',
        unitAr: 'قطعة',
        openings: {OpeningMode.fixed},
        quantity: _count('q.fx', 'ceil(sashWidth / 500mm)'),
      );
      final glassRule = AccessoryRule(
        id: 'acc.glass',
        materialCode: 'GL',
        nameAr: 'قطع تثبيت زجاج',
        unitAr: 'قطعة',
        openings: {OpeningMode.fixed},
        quantity: _count('q.gl', 'ceil(glassWidth / 500mm)'),
      );
      final m = _catalogue(
        accessories: [onFixed, glassRule],
      ).materialsFor(_key, _twoSashes(right: OpeningMode.fixed));
      expect(m.unresolved.single, contains('إكسسوار ثابت'));
      // Fixed glass 750-40-20 = 690 -> ceil(1.38) = 2 per window, 2 windows.
      expect(m.accessories.single.quantity, 4);
    });

    test('rule validation', () {
      expect(() => RangeCondition('price', max: 1), throwsArgumentError);
      expect(() => RangeCondition('sashHeight'), throwsArgumentError);
      expect(
        () => AccessoryRule(
          id: 'x',
          materialCode: 'X',
          nameAr: 'x',
          unitAr: 'x',
          openings: {OpeningMode.tilt},
          quantity: SourcedFormula(
            id: 'q',
            expression: 'sashWidth',
            resultUnit: FormulaUnit.mm,
            provenance: _verified,
          ),
        ),
        throwsArgumentError,
        reason: 'quantity must be a count',
      );
      expect(
        () => AccessoryRule(
          id: 'x',
          materialCode: 'X',
          nameAr: 'x',
          unitAr: 'x',
          openings: {OpeningMode.tilt},
          quantity: _count('q', 'ceil(span / 500mm)'),
        ),
        throwsArgumentError,
        reason: 'span is not an accessory variable',
      );
    });
  });

  group('catalogue storage', () {
    test('rules round-trip through JSON (current format)', () {
      final c = _catalogue();
      final text = jsonEncode(c.toJson());
      expect(text, contains('"version":$catalogueFormatVersion'));
      final back = WorkshopCatalogue.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(jsonEncode(back.toJson()), text);
      expect(back.system('sys', '1')!.accessoryRules.length, 3);
    });

    test('steel rules must point to a profile of the same version', () {
      expect(
        () => _catalogue(
          steel: [
            SteelRule(
              id: 's',
              profileId: 'nope',
              steelCode: 'X',
              steelName: 'x',
              endDeduction: SourcedMm(10, _verified),
            ),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('new versions remap steel to the copied profiles', () {
      final c = _catalogue().createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {'pF': 'pF2', 'pS': 'pS2', 'pM': 'pM2', 'pB': 'pB2'},
      );
      final v2 = c.system('sys', '2')!;
      expect(v2.steelRules.map((r) => r.profileId), ['pF2', 'pS2']);
      expect(v2.accessoryRules.length, 3);
      expect(c.system('sys', '1')!.steelRules.first.profileId, 'pF');
      final m = c.materialsFor(
        const SystemVersionKey('sys', '2'),
        calculateGridWindow(
          GridWindowDesign(
            widthMm: 1500,
            heightMm: 1500,
            quantity: 1,
            system: _def(version: '2').reference,
            columns: [
              GridColumn(
                widthMm: 1500,
                rows: [
                  GridRow(heightMm: 1500, opening: OpeningMode.hingedLeft),
                ],
              ),
            ],
          ),
          _def(version: '2'),
        ),
      );
      expect(m.steel.any((s) => s.ruleId == 'steel.frame'), isTrue);
    });

    test('put/remove rules; approved versions stay frozen', () {
      final c = _catalogue(steel: [], accessories: []);
      final added = c
          .putSteelRule(_key, _frameSteel)
          .putAccessoryRule(_key, _keeps);
      expect(added.system('sys', '1')!.steelRules.length, 1);
      final removed = added.removeMaterialRule(_key, 'acc.keeps');
      expect(removed.system('sys', '1')!.accessoryRules, isEmpty);
      expect(() => c.removeMaterialRule(_key, 'nope'), throwsArgumentError);
      expect(
        () => _catalogue(accessories: [_keeps, _keeps]),
        throwsArgumentError,
      );
    });

    test('unverified or unreviewed rules block approval', () {
      final weak = _catalogue(
        steel: [
          SteelRule(
            id: 'steel.guess',
            profileId: 'pF',
            steelCode: 'ST',
            steelName: 'حديد',
            endDeduction: SourcedMm(20, _assumed),
          ),
        ],
        accessories: [
          AccessoryRule(
            id: 'acc.noreview',
            materialCode: 'X',
            nameAr: 'قاعدة',
            unitAr: 'قطعة',
            openings: {OpeningMode.tilt},
            quantity: _count('q', '1', reviewedBy: null, provenance: _assumed),
          ),
        ],
      );
      final reasons = weak.approvalBlockers(_key);
      expect(reasons.any((r) => r.contains('خصم الحديد ST')), isTrue);
      expect(
        reasons.where((r) => r.contains('acc.noreview')).length,
        2,
        reason: 'unverified AND unreviewed',
      );
    });

    test('format 4 documents gain empty rule lists', () {
      final current =
          jsonDecode(
                jsonEncode(_catalogue(steel: [], accessories: []).toJson()),
              )
              as Map<String, Object?>;
      final four = {
        ...current,
        'version': 4,
        'systems': [
          for (final s in current['systems']! as List)
            {...(s as Map<String, Object?>)}
              ..remove('steelRules')
              ..remove('accessoryRules')
              ..remove('glassGramsPerSquareMetre')
              ..remove('consumableRules'),
        ],
        'profiles': [
          for (final p in current['profiles']! as List)
            {...(p as Map<String, Object?>)}..remove('weightGramsPerMetre'),
        ],
      };
      final c = WorkshopCatalogue.fromJson(four);
      expect(c.systems.single.steelRules, isEmpty);
      expect(jsonEncode(c.toJson()), jsonEncode(current));
    });
  });
}
