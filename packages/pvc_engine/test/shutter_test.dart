import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

ShutterDesign _design(
  int w,
  int h, {
  ShutterKind kind = ShutterKind.integrated,
  ShutterOperationSide side = ShutterOperationSide.right,
  int quantity = 1,
  ShutterSystemDefinition? system,
}) => ShutterDesign(
  widthMm: w,
  heightMm: h,
  quantity: quantity,
  kind: kind,
  operationSide: side,
  system: (system ?? experimentalShutter195).reference,
);

ShutterCalculation _calc(
  int w,
  int h, {
  ShutterKind kind = ShutterKind.integrated,
  int quantity = 1,
}) => calculateShutter(
  _design(w, h, kind: kind, quantity: quantity),
  experimentalShutter195,
);

/// Part → (length, per shutter, total).
Map<ShutterPart, (int, int, int)> _parts(ShutterCalculation c) => {
  for (final p in c.pieces)
    p.part: (p.lengthMm, p.quantityPerShutter, p.totalQuantity),
};

Matcher _rejected(RejectionReason r, String containing) => throwsA(
  isA<EngineRejection>()
      .having((e) => e.reason, 'reason', r)
      .having((e) => e.message, 'message', contains(containing)),
);

const _t = Provenance(source: 'test', evidence: EvidenceLevel.assumption);

/// TEST-ONLY shutter system: integrated only; values copied from the
/// fixture but with test provenance.
ShutterSystemDefinition _integratedOnly({
  FormulaApproval approval = FormulaApproval.experimental,
  Provenance p = _t,
}) => ShutterSystemDefinition(
  reference: SystemReference(
    id: 'shutter-test',
    companyName: 'Test',
    systemName: 'Shutter',
    version: '1',
    approval: approval,
  ),
  supportedKinds: const {ShutterKind.integrated},
  supportedKindsProvenance: p,
  boxHeight: SourcedMm(195, p),
  slatWidthDeduction: SourcedMm(70, p),
  slatPitch: SourcedMm(37, p),
  extraSlats: SourcedCount(1, p),
  boxProfileDeduction: SourcedMm(20, p),
  axleRule: p,
  bottomSlatRule: p,
  cutAngle: SourcedAngle(90, p),
  minimumSlatLength: SourcedMm(1, p),
  minimumRailLength: SourcedMm(1, p),
);

void main() {
  group('experimentalShutter195 fixture', () {
    test('is experimental, versioned and sourced number by number', () {
      final s = experimentalShutter195;
      expect(s.reference.id, 'shutter-195-experimental');
      expect(s.reference.version, '0.1.0-pdf');
      expect(s.reference.approval, FormulaApproval.experimental);
      expect(
        (
          s.slatWidthDeduction.mm,
          s.slatPitch.mm,
          s.boxHeight.mm,
          s.boxProfileDeduction.mm,
          s.extraSlats.count,
        ),
        (70, 37, 195, 20, 1),
      );
      for (final key in [
        'slatWidthDeduction',
        'slatPitch',
        'boxHeight',
        'boxProfileDeduction',
        'extraSlats',
        'axleRule',
        'bottomSlatRule',
      ]) {
        final p = s.formulaProvenance[key]!;
        expect(p.evidence, EvidenceLevel.referenceDocument, reason: key);
        expect(p.source, contains('6.4'), reason: key);
        expect(p.isVerified, isFalse, reason: key);
        expect(shutterFormulaLabelAr(key), isNot(key), reason: key);
      }
      for (final key in [
        'cutAngle',
        'supportedKinds',
        'minimumSlatLength',
        'minimumRailLength',
      ]) {
        expect(
          s.formulaProvenance[key]!.evidence,
          EvidenceLevel.assumption,
          reason: key,
        );
      }
      expect((s.minimumWidthMm, s.minimumHeightMm), (71, 196));
    });

    test('an approved system cannot hold unverified values', () {
      expect(
        () => _integratedOnly(approval: FormulaApproval.approved),
        throwsArgumentError,
      );
      const verified = Provenance(
        source: 'test catalogue',
        evidence: EvidenceLevel.catalogueVerified,
      );
      expect(
        _integratedOnly(
          approval: FormulaApproval.approved,
          p: verified,
        ).reference.approval,
        FormulaApproval.approved,
      );
    });
  });

  group('calculateShutter (hand-computed examples)', () {
    test('integrated 1270 × 1305: rail an exact multiple of 37', () {
      final c = _calc(1270, 1305, quantity: 3);
      // rail 1305 − 195 = 1110 = 30 × 37 → 30 + 1 = 31 slats.
      expect(
        (c.slatLengthMm, c.railLengthMm, c.boxProfileLengthMm, c.slatCount),
        (1200, 1110, 1250, 31),
      );
      expect(c.windowHeightBelowMm, 1110);
      expect(_parts(c), {
        ShutterPart.guideRail: (1110, 2, 6),
        ShutterPart.boxProfile: (1250, 1, 3),
        ShutterPart.axle: (1200, 1, 3),
        ShutterPart.slat: (1200, 31, 93),
        ShutterPart.bottomSlat: (1200, 1, 3),
      });
      for (final p in c.pieces) {
        expect((p.startAngleDegrees, p.endAngleDegrees), (90, 90));
      }
      expect(c.pieces.first.totalLengthMm, 1110 * 6);
    });

    test('external 1000 × 1400: rail not a multiple of 37, rounded up', () {
      final c = _calc(1000, 1400, kind: ShutterKind.external);
      // rail 1205; 37 × 32 = 1184 < 1205 ≤ 1221 = 37 × 33 → 33 + 1 = 34.
      expect((c.railLengthMm, c.slatCount), (1205, 34));
      expect(_parts(c)[ShutterPart.slat], (930, 34, 34));
      expect(_parts(c)[ShutterPart.boxProfile], (980, 1, 1));
      expect(c.windowHeightBelowMm, isNull, reason: 'external');
    });

    test('slat count rounds up only when the division is not exact', () {
      int count(int railMm) => _calc(1000, 195 + railMm).slatCount;
      expect(count(1), 2); // ⌈1/37⌉ = 1
      expect(count(36), 2);
      expect(count(37), 2); // exact: 1 + 1
      expect(count(38), 3); // ⌈38/37⌉ = 2
      expect(count(74), 3); // exact: 2 + 1
      expect(count(75), 4);
      expect(count(1110), 31); // exact: 30 + 1
      expect(count(1111), 32);
    });

    test('motor, strap and end caps are listed as not calculated', () {
      final c = _calc(1270, 1305);
      expect(c.notCalculated, {
        ShutterNotCalculated.motor,
        ShutterNotCalculated.strap,
        ShutterNotCalculated.endCaps,
      });
      expect(c.notCalculated.map(shutterNotCalculatedLabelAr).toSet(), {
        'موتور',
        'شريط',
        'أغطية',
      });
      expect(c.isProductionApproved, isFalse);
    });

    test('deterministic, and the operation side does not change cuts', () {
      String dump(ShutterCalculation c) => [
        for (final p in c.pieces)
          '${p.part.name}/${p.lengthMm}/${p.startAngleDegrees}/'
              '${p.endAngleDegrees}/${p.quantityPerShutter}/${p.totalQuantity}',
        '${c.slatCount}/${c.windowHeightBelowMm}',
      ].join('|');
      final a = dump(_calc(1333, 1777, quantity: 2));
      final b = dump(_calc(1333, 1777, quantity: 2));
      final c = dump(
        calculateShutter(
          _design(1333, 1777, quantity: 2, side: ShutterOperationSide.left),
          experimentalShutter195,
        ),
      );
      expect(b, a);
      expect(c, a);
    });

    test('labels are Arabic', () {
      expect(shutterPartLabelAr(ShutterPart.guideRail), 'سكة جانبية');
      expect(shutterPartLabelAr(ShutterPart.bottomSlat), 'شفرة أخيرة');
      expect(shutterKindLabelAr(ShutterKind.integrated), 'مدمج');
      expect(shutterKindLabelAr(ShutterKind.external), 'خارجي');
    });
  });

  group('calculateShutter refuses', () {
    test('a width not larger than 70 (Arabic message)', () {
      expect(
        () => _calc(70, 1305),
        _rejected(RejectionReason.tooSmall, 'عرض الأباجور 70 مم أصغر'),
      );
      expect(
        () => _calc(70, 1305),
        _rejected(RejectionReason.tooSmall, 'الحد الأدنى 71 مم'),
      );
      expect(_calc(71, 1305).slatLengthMm, 1);
    });

    test('a height not larger than 195 (Arabic message)', () {
      expect(
        () => _calc(1000, 195),
        _rejected(RejectionReason.tooSmall, 'ارتفاع الأباجور 195 مم أصغر'),
      );
      expect(
        () => _calc(1000, 100),
        _rejected(RejectionReason.tooSmall, 'الحد الأدنى 196 مم'),
      );
      expect(_calc(1000, 196).railLengthMm, 1);
    });

    test('a design for another system', () {
      expect(
        () => calculateShutter(
          _design(1000, 1400, system: _integratedOnly()),
          experimentalShutter195,
        ),
        _rejected(RejectionReason.systemMismatch, 'shutter-test@1'),
      );
    });

    test('a kind the system does not declare', () {
      final s = _integratedOnly();
      expect(
        () => calculateShutter(
          _design(1000, 1400, kind: ShutterKind.external, system: s),
          s,
        ),
        _rejected(RejectionReason.unsupportedOpening, 'الخارجي'),
      );
    });

    test('impossible design input', () {
      expect(() => _design(0, 1000), throwsArgumentError);
      expect(() => _design(1000, -1), throwsArgumentError);
      expect(() => _design(10001, 1000), throwsArgumentError);
      expect(() => _design(1000, 1000, quantity: 0), throwsArgumentError);
    });
  });

  group('calculateWindowWithShutter', () {
    List<GridColumn> twoSashes(int height) => [
      GridColumn(
        widthMm: 635,
        rows: [GridRow(heightMm: height, opening: OpeningMode.hingedLeft)],
      ),
      GridColumn(
        widthMm: 635,
        rows: [GridRow(heightMm: height, opening: OpeningMode.hingedRight)],
      ),
    ];

    test('the window is calculated at H − 195 by calculateGridWindow', () {
      final r = calculateWindowWithShutter(
        shutter: _design(1270, 1305, quantity: 2),
        shutterSystem: experimentalShutter195,
        windowColumns: twoSashes(1110),
        windowSystem: experimentalAtlantik750,
      );
      expect(r.shutter.windowHeightBelowMm, 1110);
      expect(r.shutter.slatCount, 31);
      final direct = calculateGridWindow(
        GridWindowDesign(
          widthMm: 1270,
          heightMm: 1110,
          quantity: 2,
          system: experimentalAtlantik750.reference,
          columns: twoSashes(1110),
        ),
        experimentalAtlantik750,
      );
      String dump(GridWindowCalculation c) => [
        for (final p in c.pieces)
          '${p.role.name}/${p.axis.name}/${p.cutLengthMm}/'
              '${p.quantityPerWindow}/${p.totalQuantity}',
        for (final g in c.glass)
          '${g.widthMm}x${g.heightMm}/${g.totalQuantity}',
      ].join('|');
      expect(dump(r.window), dump(direct));
      expect(
        r.window.pieces
            .where((p) => p.role == PieceRole.frame)
            .map((p) => p.cutLengthMm)
            .toSet(),
        {1270, 1110},
      );
    });

    test('refuses an external shutter', () {
      expect(
        () => calculateWindowWithShutter(
          shutter: _design(1270, 1305, kind: ShutterKind.external),
          shutterSystem: experimentalShutter195,
          windowColumns: twoSashes(1110),
          windowSystem: experimentalAtlantik750,
        ),
        _rejected(RejectionReason.unsupportedOpening, 'المدمج فقط'),
      );
    });

    test('refuses rows written for the total height (nothing scaled)', () {
      expect(
        () => calculateWindowWithShutter(
          shutter: _design(1270, 1305),
          shutterSystem: experimentalShutter195,
          windowColumns: twoSashes(1305),
          windowSystem: experimentalAtlantik750,
        ),
        _rejected(
          RejectionReason.unsupportedGeometry,
          'الارتفاع المتبقي تحت الأباجور 1110 مم',
        ),
      );
    });

    test('refuses columns that do not fill the width', () {
      expect(
        () => calculateWindowWithShutter(
          shutter: _design(1300, 1305),
          shutterSystem: experimentalShutter195,
          windowColumns: twoSashes(1110),
          windowSystem: experimentalAtlantik750,
        ),
        _rejected(RejectionReason.unsupportedGeometry, '1270 مم لا يساوي'),
      );
      expect(
        () => calculateWindowWithShutter(
          shutter: _design(1300, 1305),
          shutterSystem: experimentalShutter195,
          windowColumns: const [],
          windowSystem: experimentalAtlantik750,
        ),
        _rejected(RejectionReason.unsupportedGeometry, 'عموداً واحداً'),
      );
    });

    test('passes on a shutter that is too small', () {
      expect(
        () => calculateWindowWithShutter(
          shutter: _design(1270, 195),
          shutterSystem: experimentalShutter195,
          windowColumns: twoSashes(1),
          windowSystem: experimentalAtlantik750,
        ),
        _rejected(RejectionReason.tooSmall, 'ارتفاع الأباجور'),
      );
    });
  });
}
