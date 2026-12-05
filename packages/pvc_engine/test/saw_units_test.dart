import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// TEST-ONLY values: not real blade, bar or package sizes.
const _p = Provenance(source: 'test', evidence: EvidenceLevel.assumption);

SawSettings _pvcSaw({Set<int> angles = const {45, 90}}) => SawSettings(
  id: 'saw.pvc',
  nameAr: 'منشار اختبار',
  material: CutMaterial.pvcProfile,
  kerfMicrometres: 3200,
  trimStartMm: 10,
  defaultBarLengthMm: 6500,
  minReusableOffcutMm: 300,
  allowedAngles: angles,
  provenance: _p,
);

SawSettings _steelSaw() => SawSettings(
  id: 'saw.steel',
  nameAr: 'منشار حديد اختبار',
  material: CutMaterial.steel,
  kerfMicrometres: 2000,
  allowedAngles: {90},
  provenance: _p,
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
  supportedOpenings: {OpeningMode.hingedLeft, OpeningMode.hingedRight},
  frameCornerAngle: SourcedAngle(45, _p),
  sashCornerAngle: SourcedAngle(45, _p),
  mullionEndAngle: SourcedAngle(90, _p),
  sashDeductionAtFrame: SourcedMm(34, _p),
  sashDeductionAtMullion: SourcedMm(13, _p),
  mullionDeductionAtFrame: SourcedMm(39, _p),
  mullionDeductionAtMullion: SourcedMm(18, _p),
  sashGlassDeductionPerSide: SourcedMm(65, _p),
  fixedGlassDeductionAtFrame: null,
  weldAllowancePerWeldedEnd: SourcedMm(3, _p),
);

GridWindowCalculation _calc() => calculateGridWindow(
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
      GridColumn(
        widthMm: 750,
        rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedRight)],
      ),
    ],
  ),
  _def(),
);

void main() {
  group('saw settings (#15)', () {
    test('validation and strict JSON', () {
      final saw = _pvcSaw();
      final text = jsonEncode(saw.toJson());
      expect(
        jsonEncode(
          SawSettings.fromJson(
            jsonDecode(text) as Map<String, Object?>,
          ).toJson(),
        ),
        text,
      );
      final j = jsonDecode(text) as Map<String, Object?>;
      expect(
        () => SawSettings.fromJson({...j, 'weldMm': 3}),
        throwsFormatException,
        reason: 'weld lives in the system version, not the saw',
      );
      expect(
        () => SawSettings.fromJson({
          ...j,
          'allowedAngles': [0, 45],
        }),
        throwsFormatException,
      );
      expect(
        () => SawSettings.fromJson({...j, 'defaultBarLengthMm': 5}),
        throwsFormatException,
        reason: 'bar shorter than the start trim',
      );
    });

    test('pieces with angles the saw cannot cut are reported', () {
      final squareOnly = _pvcSaw(angles: {90});
      final problems = squareOnly.anglesProblems(_calc());
      expect(problems, isNotEmpty);
      expect(problems.every((p) => p.contains('45°')), isTrue);
      expect(_pvcSaw().anglesProblems(_calc()), isEmpty);
    });

    test('bar lower bound counts kerf and start trim', () {
      final saw = _pvcSaw();
      // 4 x (1506 mm + 3.2 mm kerf) = 6036.8 mm <= 6490 mm usable.
      final one = saw.barsLowerBound([1506, 1506, 1506, 1506], 6500);
      expect(one.bars, 1);
      expect(one.totalWithKerfMicrometres, 6036800);
      expect(one.usablePerBarMm, 6490);
      // One more piece no longer fits in a single bar.
      expect(saw.barsLowerBound([1506, 1506, 1506, 1506, 500], 6500).bars, 2);
      // Kerf alone can tip the balance: 6487 + 3.2 > 6490.
      expect(saw.barsLowerBound([6487], 6500).tooLongMm, [6487]);
      expect(saw.barsLowerBound([6486], 6500).tooLongMm, isEmpty);
    });
  });

  group('purchase units (#11)', () {
    final box = UnitConversion(
      materialCode: 'KEEP-TEST',
      purchaseUnitAr: 'علبة',
      usageUnit: UsageUnit.piece,
      usagePerPurchase: _r(100),
      provenance: _p,
    );
    final bar = UnitConversion(
      materialCode: 'F-TEST',
      purchaseUnitAr: 'عمود',
      usageUnit: UsageUnit.metre,
      usagePerPurchase: _r(13, 2), // 6.5 m
      provenance: _p,
    );

    test('purchases round up and report the leftover', () {
      final a = box.purchaseFor(_r(36));
      expect((a.count, a.leftover, a.roundedUp), (1, _r(64), true));
      final b = box.purchaseFor(_r(200));
      expect((b.count, b.leftover, b.roundedUp), (2, _r(0), false));
      final c = bar.purchaseFor(_r(14));
      expect((c.count, c.leftover), (3, _r(11, 2)));
    });

    test('strict JSON with exact ratios', () {
      final text = jsonEncode(bar.toJson());
      final back = UnitConversion.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(back.usagePerPurchase, _r(13, 2));
      expect(jsonEncode(back.toJson()), text);
      final j = jsonDecode(text) as Map<String, Object?>;
      expect(
        () => UnitConversion.fromJson({
          ...j,
          'usagePerPurchase': {'numerator': '0', 'denominator': '1'},
        }),
        throwsFormatException,
      );
      expect(
        () => UnitConversion.fromJson({...j, 'usageUnit': 'bag'}),
        throwsFormatException,
      );
    });
  });

  group('purchase list from materials', () {
    final calc = _calc();
    final materials = calculateMaterials(
      calc,
      profiles: const [
        MaterialProfile(
          id: 'pF',
          code: 'F-TEST',
          name: 'حلق اختبار',
          role: PieceRole.frame,
          stockLengthMm: 6500,
        ),
        MaterialProfile(
          id: 'pS',
          code: 'S-TEST',
          name: 'ضلفة اختبار',
          role: PieceRole.sash,
          stockLengthMm: 6500,
        ),
        MaterialProfile(
          id: 'pM',
          code: 'M-TEST',
          name: 'قاطع اختبار',
          role: PieceRole.mullion,
          stockLengthMm: 6500,
        ),
      ],
      steelRules: [
        SteelRule(
          id: 'steel.frame',
          profileId: 'pF',
          steelCode: 'ST-TEST',
          steelName: 'حديد اختبار',
          endDeduction: SourcedMm(20, _p),
        ),
      ],
      accessoryRules: [
        AccessoryRule(
          id: 'acc.keeps',
          materialCode: 'KEEP-TEST',
          nameAr: 'بصمة اختبار',
          unitAr: 'قطعة',
          openings: {OpeningMode.hingedLeft, OpeningMode.hingedRight},
          quantity: SourcedFormula(
            id: 'q',
            expression: 'ceil(sashPerimeter / 500mm)',
            resultUnit: FormulaUnit.count,
            provenance: _p,
          ),
        ),
      ],
    );

    UnitConversion bars(String code, int numerator, int denominator) =>
        UnitConversion(
          materialCode: code,
          purchaseUnitAr: 'عمود',
          usageUnit: UsageUnit.metre,
          usagePerPurchase: _r(numerator, denominator),
          provenance: _p,
        );

    test('bars (lower bound), steel bars and boxes', () {
      final list = purchaseList(
        calc,
        materials,
        conversions: {
          'F-TEST': bars('F-TEST', 13, 2),
          'S-TEST': bars('S-TEST', 13, 2),
          'M-TEST': bars('M-TEST', 13, 2),
          'ST-TEST': bars('ST-TEST', 6, 1),
          'KEEP-TEST': UnitConversion(
            materialCode: 'KEEP-TEST',
            purchaseUnitAr: 'علبة',
            usageUnit: UsageUnit.piece,
            usagePerPurchase: _r(100),
            provenance: _p,
          ),
        },
        saws: {
          CutMaterial.pvcProfile: _pvcSaw(),
          CutMaterial.steel: _steelSaw(),
        },
      );
      expect(list.unresolved, isEmpty);
      final byCode = {for (final l in list.lines) l.materialCode: l};
      // Frame: 8 pieces of 1506 mm (+kerf) = 12.0736 m -> at least 2 bars.
      final frame = byCode['F-TEST']!;
      expect(frame.purchaseCount, 2);
      expect(frame.isLowerBound, isTrue);
      expect(frame.usage, _r(120736, 10000));
      // Steel: 8 pieces of 1460 mm, steel kerf 2 mm, 6 m bars, no trim.
      final steel = byCode['ST-TEST']!;
      expect(steel.kind, PurchaseKind.steel);
      expect(steel.purchaseCount, 2);
      // Keeps: 36 pieces -> one box of 100.
      final keeps = byCode['KEEP-TEST']!;
      expect((keeps.usage, keeps.purchaseCount), (_r(36), 1));
      expect(keeps.isLowerBound, isFalse);
    });

    test('missing conversions or saws are listed, not guessed', () {
      final list = purchaseList(
        calc,
        materials,
        conversions: {'F-TEST': bars('F-TEST', 13, 2)},
      );
      expect(list.lines, isEmpty, reason: 'no saw settings at all');
      expect(list.unresolved.length, 5);
      expect(
        list.unresolved.where((u) => u.contains('لا يوجد تحويل')).length,
        4,
      );
    });

    test('a bar length that is not a whole millimetre is refused', () {
      final list = purchaseList(
        calc,
        materials,
        conversions: {'F-TEST': bars('F-TEST', 65001, 10000)},
        saws: {CutMaterial.pvcProfile: _pvcSaw()},
      );
      expect(
        list.unresolved.any((u) => u.contains('ليس مليمتراً كاملاً')),
        isTrue,
      );
    });
  });
}
