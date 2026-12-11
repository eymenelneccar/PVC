import 'dart:math' as math;

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

ShapedFrameDesign _design(
  int w,
  int h,
  FrameShape shape, {
  MillimetrePolicy rounding = MillimetrePolicy.roundHalfAwayFromZero,
  OpeningMode opening = OpeningMode.fixed,
  int quantity = 1,
  ShapedFrameSystemDefinition? system,
}) => ShapedFrameDesign(
  widthMm: w,
  heightMm: h,
  shape: shape,
  quantity: quantity,
  opening: opening,
  lengthRounding: rounding,
  system: (system ?? experimentalShapedFrame).reference,
);

ShapedFrameCalculation _calc(
  int w,
  int h,
  FrameShape shape, {
  MillimetrePolicy rounding = MillimetrePolicy.roundHalfAwayFromZero,
  int quantity = 1,
  ShapedFrameSystemDefinition? system,
}) => calculateShapedFrame(
  _design(w, h, shape, rounding: rounding, quantity: quantity, system: system),
  system ?? experimentalShapedFrame,
);

CornerCut _cut(int w, int h) => CornerCut(horizontalMm: w, verticalMm: h);

/// The reference octagon corner: h = 400, w = 350.
final _octagon = OctagonShape(_cut(350, 400));

/// The reference gable: rise h = 250, half width w = 600.
final _gable = GableShape(sideHeightMm: 1250, apexFromLeftMm: 600);

/// (length, start tenths, end tenths, quantity, hand) per piece group.
List<(int, int, int, int, ShapedPieceHand)> _summary(
  ShapedFrameCalculation c,
) => [
  for (final p in c.pieces)
    (
      p.cutLengthMm,
      p.startAngle.tenths,
      p.endAngle.tenths,
      p.quantityPerFrame,
      p.hand,
    ),
];

/// Every number of a calculation, as text (for determinism checks).
String _dump(ShapedFrameCalculation c) => [
  c.outline.join(' '),
  for (final a in c.interiorAngles) a.exactDegrees,
  for (final s in c.sides)
    '${s.index} ${s.position} ${s.outerEdgeLength.squaredMm2} '
        '${s.outerEdgeLength.mm} ${s.startCut.exactDegrees} '
        '${s.endCut.exactDegrees} ${s.slope?.exactDegrees}',
  for (final p in c.pieces)
    '${p.cutLengthMm} ${p.startAngle.tenths} ${p.endAngle.tenths} '
        '${p.positions} ${p.quantityPerFrame} ${p.totalQuantity}',
  c.outerAreaTwiceMm2,
].join('\n');

Matcher _rejects(RejectionReason reason, [String? containing]) => throwsA(
  isA<EngineRejection>()
      .having((e) => e.reason, 'reason', reason)
      .having((e) => e.message, 'message', contains(containing ?? '')),
);

void main() {
  group('reference examples (§6.5, experimental)', () {
    test('octagon h = 400, w = 350: θ 48.8°, cuts 69.4° and 65.6°, 531.5', () {
      final c = _calc(1200, 1500, _octagon);
      final slanted = c.sides.where((s) => s.slope != null).toList();
      expect(slanted, hasLength(4));
      for (final s in slanted) {
        expect(s.slope!.tenths, 488);
        expect(s.outerEdgeLength.squaredMm2, 400 * 400 + 350 * 350);
        expect(s.outerEdgeLength.exactMm, closeTo(531.5, 0.05));
        expect(s.outerEdgeLength.isRounded, isTrue);
        expect(s.outerEdgeLength.mm, 532);
        final cuts = {s.startCut.tenths, s.endCut.tenths};
        expect(cuts, {694, 656});
      }
      // Vertical/slanted = (90 + θ) ÷ 2, horizontal/slanted = (180 − θ) ÷ 2.
      final theta = math.atan(400 / 350) * 180 / math.pi;
      final vertical = c.sides.firstWhere(
        (s) => s.position == ShapedSidePosition.left,
      );
      expect(vertical.startCut.exactDegrees, closeTo((90 + theta) / 2, 1e-9));
      final bottom = c.sides.firstWhere(
        (s) => s.position == ShapedSidePosition.bottom,
      );
      expect(bottom.startCut.exactDegrees, closeTo((180 - theta) / 2, 1e-9));
      expect(_summary(c), [
        (700, 694, 694, 2, ShapedPieceHand.symmetric),
        (532, 656, 694, 2, ShapedPieceHand.sharperEndLeft),
        (532, 694, 656, 2, ShapedPieceHand.sharperEndRight),
        (500, 656, 656, 2, ShapedPieceHand.symmetric),
      ]);
    });

    test('gable h = 250, w = 600: θ 22.6°, cuts 56.3° and apex 67.4°, 650', () {
      final c = _calc(1200, 1500, _gable, rounding: MillimetrePolicy.exact);
      final slanted = c.sides.where((s) => s.slope != null).toList();
      expect(slanted, hasLength(2));
      for (final s in slanted) {
        expect(s.slope!.tenths, 226);
        expect(s.outerEdgeLength.squaredMm2, 650 * 650);
        expect(s.outerEdgeLength.isRounded, isFalse);
        expect(s.outerEdgeLength.mm, 650);
      }
      final theta = math.atan(250 / 600) * 180 / math.pi;
      final apex = c.sides.firstWhere(
        (s) => s.position == ShapedSidePosition.upperRight,
      );
      expect(apex.startCut.exactDegrees, closeTo((90 + theta) / 2, 1e-9));
      expect(apex.endCut.exactDegrees, closeTo((180 - 2 * theta) / 2, 1e-9));
      expect(_summary(c), [
        (1250, 450, 563, 1, ShapedPieceHand.sharperEndLeft),
        (1250, 563, 450, 1, ShapedPieceHand.sharperEndRight),
        (1200, 450, 450, 1, ShapedPieceHand.symmetric),
        (650, 563, 674, 1, ShapedPieceHand.sharperEndLeft),
        (650, 674, 563, 1, ShapedPieceHand.sharperEndRight),
      ]);
      expect(c.hasRoundedLengths, isFalse);
    });

    test('a centred apex (no position given) equals apex at half width', () {
      final centred = _calc(1200, 1500, GableShape(sideHeightMm: 1250));
      expect(_dump(centred), _dump(_calc(1200, 1500, _gable)));
    });
  });

  group('symmetry and hand', () {
    test('a symmetric octagon gives equal pairs', () {
      final c = _calc(1000, 1400, OctagonShape(_cut(200, 300)));
      expect(c.pieces, hasLength(4));
      for (final p in c.pieces) {
        expect(p.quantityPerFrame, 2, reason: p.positionsLabelAr);
      }
      // The two slanted groups are mirror twins of the same length.
      final slanted = c.pieces
          .where(
            (p) => !p.positions.any(
              (x) =>
                  x == ShapedSidePosition.top ||
                  x == ShapedSidePosition.bottom ||
                  x == ShapedSidePosition.left ||
                  x == ShapedSidePosition.right,
            ),
          )
          .toList();
      expect(slanted, hasLength(2));
      expect(slanted[0].cutLengthMm, slanted[1].cutLengthMm);
      expect(
        (slanted[0].startAngle.tenths, slanted[0].endAngle.tenths),
        (slanted[1].endAngle.tenths, slanted[1].startAngle.tenths),
      );
      // 45° corner cuts: every cut is 67.5°, so all slanted pieces are one.
      final d = _calc(1000, 1000, OctagonShape(_cut(300, 300)));
      expect(
        d.pieces.map((p) => (p.startAngle.tenths, p.endAngle.tenths)).toSet(),
        {(675, 675)},
      );
      expect(d.pieces.map((p) => p.quantityPerFrame), [4, 4]);
    });

    test('one corner cut on the right and on the left are mirror images', () {
      final right = _calc(
        1000,
        1400,
        CutCornersShape(topRight: _cut(300, 200)),
      );
      final left = _calc(1000, 1400, CutCornersShape(topLeft: _cut(300, 200)));
      expect(right.pieces, hasLength(left.pieces.length));
      ShapedPieceHand mirror(ShapedPieceHand h) => switch (h) {
        ShapedPieceHand.symmetric => ShapedPieceHand.symmetric,
        ShapedPieceHand.sharperEndLeft => ShapedPieceHand.sharperEndRight,
        ShapedPieceHand.sharperEndRight => ShapedPieceHand.sharperEndLeft,
      };
      final mirrored = {
        for (final p in right.pieces)
          (
            p.cutLengthMm,
            p.endAngle.tenths,
            p.startAngle.tenths,
            mirror(p.hand),
          ),
      };
      expect({
        for (final p in left.pieces)
          (p.cutLengthMm, p.startAngle.tenths, p.endAngle.tenths, p.hand),
      }, mirrored);
      // Not the same pieces: at least one is asymmetric.
      expect(
        right.pieces.any((p) => p.hand != ShapedPieceHand.symmetric),
        isTrue,
      );
      expect(
        right.pieces.expand((p) => p.positions),
        contains(ShapedSidePosition.upperRight),
      );
      expect(
        left.pieces.expand((p) => p.positions),
        contains(ShapedSidePosition.upperLeft),
      );
      expect(
        shapedSidePositionLabelAr(ShapedSidePosition.upperLeft),
        'حلق علوي مائل يسار',
      );
    });
  });

  group('geometry', () {
    final shapes = <String, (int, int, FrameShape)>{
      'octagon': (1200, 1500, _octagon),
      'gable': (1200, 1500, _gable),
      'offset gable': (
        1300,
        1500,
        GableShape(sideHeightMm: 1000, apexFromLeftMm: 400),
      ),
      'one corner': (1000, 1400, CutCornersShape(topRight: _cut(300, 200))),
      'two corners': (
        1000,
        1400,
        CutCornersShape(topLeft: _cut(100, 250), topRight: _cut(300, 200)),
      ),
      'trapezoid': (
        1500,
        900,
        TrapezoidShape(topLeftInsetMm: 200, topRightInsetMm: 450),
      ),
      'right trapezoid': (
        1500,
        900,
        TrapezoidShape(topLeftInsetMm: 0, topRightInsetMm: 450),
      ),
      'triangle': (1200, 800, TriangleShape(apexFromLeftMm: 500)),
      'right triangle': (1200, 800, TriangleShape(apexFromLeftMm: 0)),
    };

    test('interior angles add up to (n − 2) × 180°', () {
      for (final MapEntry(key: name, value: (w, h, shape)) in shapes.entries) {
        final c = _calc(w, h, shape);
        final n = c.outline.length;
        final sum = c.interiorAngles.fold<double>(
          0,
          (s, a) => s + a.exactDegrees,
        );
        expect(sum, closeTo((n - 2) * 180, 1e-9), reason: name);
        // Every cut is half the interior angle at its corner.
        for (final s in c.sides) {
          expect(
            s.startCut.exactDegrees,
            closeTo(c.interiorAngles[s.index].exactDegrees / 2, 1e-12),
            reason: name,
          );
        }
        // The pieces cover every side exactly once.
        expect(
          c.pieces.fold(0, (t, p) => t + p.quantityPerFrame),
          n,
          reason: name,
        );
      }
    });

    test('a rectangle corner is a 45° mitre and a right angle is exact', () {
      final c = _calc(1200, 800, TriangleShape(apexFromLeftMm: 0));
      expect(c.interiorAngles.first.tenths, 900);
      expect(c.interiorAngles.first.isRounded, isFalse);
      expect(c.sides.first.startCut.label, '45.0°');
      expect(c.sides.first.startCut.isRounded, isFalse);
    });

    test('outline is counter-clockwise from the bottom left, y up', () {
      final c = _calc(1200, 1500, _gable);
      expect(c.outline, const [
        OutlinePoint(0, 0),
        OutlinePoint(1200, 0),
        OutlinePoint(1200, 1250),
        OutlinePoint(600, 1500),
        OutlinePoint(0, 1250),
      ]);
      expect(c.outerAreaMm2, 1200 * 1250 + 1200 * 250 / 2);
      expect(c.outerPerimeterMm, closeTo(1200 + 2 * 1250 + 2 * 650, 1e-9));
    });

    test('positions name every side of a trapezoid', () {
      final c = _calc(
        1500,
        900,
        TrapezoidShape(topLeftInsetMm: 200, topRightInsetMm: 450),
      );
      expect(c.sides.map((s) => s.position), [
        ShapedSidePosition.bottom,
        ShapedSidePosition.upperRight,
        ShapedSidePosition.top,
        ShapedSidePosition.upperLeft,
      ]);
      expect(c.sides[2].outerEdgeLength.mm, 1500 - 650);
    });

    test('quantity multiplies totals only', () {
      final one = _calc(1200, 1500, _octagon);
      final five = _calc(1200, 1500, _octagon, quantity: 5);
      for (final (a, b) in [
        for (var i = 0; i < one.pieces.length; i++)
          (one.pieces[i], five.pieces[i]),
      ]) {
        expect(b.quantityPerFrame, a.quantityPerFrame);
        expect(b.totalQuantity, a.quantityPerFrame * 5);
        expect(b.totalCutLengthMm, a.cutLengthMm * a.quantityPerFrame * 5);
      }
    });

    test('the same input always gives the same output', () {
      for (final (w, h, shape) in shapes.values) {
        expect(_dump(_calc(w, h, shape)), _dump(_calc(w, h, shape)));
      }
    });
  });

  group('declared rounding (no silent rounding)', () {
    test('the exact value is kept beside the rounded one', () {
      for (final (policy, mm) in [
        (MillimetrePolicy.roundHalfAwayFromZero, 532),
        (MillimetrePolicy.ceil, 532),
        (MillimetrePolicy.floor, 531),
      ]) {
        final c = _calc(1200, 1500, _octagon, rounding: policy);
        final slanted = c.pieces.where((p) => p.isLengthRounded).toList();
        expect(slanted, hasLength(2));
        for (final p in slanted) {
          expect(p.cutLengthMm, mm, reason: policy.name);
          expect(p.outerEdgeLength.squaredMm2, 282500);
          expect(p.outerEdgeLength.policy, policy);
          expect(p.outerEdgeLength.exactLabel, '531.51');
        }
        expect(c.hasRoundedLengths, isTrue);
        // Whole lengths are not marked rounded.
        expect(
          c.pieces.where((p) => !p.isLengthRounded).map((p) => p.cutLengthMm),
          [700, 500],
        );
      }
    });

    test('round half away from zero is decided exactly', () {
      // √(1² + 1²) = 1.414 → 1; √(1² + 2²) = 2.236 → 2; √(2² + 3²) = 3.606 → 4.
      for (final (dx, dy, mm) in [(1, 1, 1), (1, 2, 2), (2, 3, 4), (3, 4, 5)]) {
        expect(
          ShapedLength.ofSegment(
            dx,
            dy,
            MillimetrePolicy.roundHalfAwayFromZero,
          )!.mm,
          mm,
        );
      }
      expect(ShapedLength.ofSegment(3, 4, MillimetrePolicy.exact)!.mm, 5);
      expect(ShapedLength.ofSegment(1, 1, MillimetrePolicy.exact), isNull);
    });

    test('policy exact refuses a length that is not whole', () {
      expect(
        () => _calc(1200, 1500, _octagon, rounding: MillimetrePolicy.exact),
        _rejects(RejectionReason.unsupportedGeometry, 'ليس عدداً صحيحاً'),
      );
    });

    test('angles keep their exact value', () {
      final a = TenthDegreeAngle.fromDegrees(69.40703);
      expect(a.tenths, 694);
      expect(a.degrees, 69.4);
      expect(a.isRounded, isTrue);
      expect(a.label, '69.4°');
      expect(TenthDegreeAngle.fromDegrees(67.5).tenths, 675);
      expect(TenthDegreeAngle.fromDegrees(45).isRounded, isFalse);
      expect(() => TenthDegreeAngle.fromDegrees(0), throwsArgumentError);
      expect(() => TenthDegreeAngle.fromDegrees(180), throwsArgumentError);
      expect(
        () => TenthDegreeAngle.fromDegrees(double.nan),
        throwsArgumentError,
      );
    });
  });

  group('invalid input is refused', () {
    test('sizes and cuts that are not positive', () {
      expect(() => _design(0, 1000, _octagon), throwsArgumentError);
      expect(() => _design(1000, -5, _octagon), throwsArgumentError);
      expect(() => _design(10001, 1000, _octagon), throwsArgumentError);
      expect(
        () => _design(1000, 1000, _octagon, quantity: 0),
        throwsArgumentError,
      );
      expect(() => _cut(0, 100), throwsArgumentError);
      expect(() => _cut(100, -1), throwsArgumentError);
      expect(() => CutCornersShape(), throwsArgumentError);
      expect(() => GableShape(sideHeightMm: 0), throwsArgumentError);
      expect(
        () => TrapezoidShape(topLeftInsetMm: 0, topRightInsetMm: 0),
        throwsArgumentError,
      );
      expect(
        () => TrapezoidShape(topLeftInsetMm: -1, topRightInsetMm: 10),
        throwsArgumentError,
      );
      expect(() => TriangleShape(apexFromLeftMm: -1), throwsArgumentError);
    });

    test('cuts that leave no positive side between them', () {
      // 2 × 350 = 700 ≥ 700 wide: the top and bottom sides would vanish.
      expect(
        () => _calc(700, 1500, _octagon),
        _rejects(RejectionReason.tooSmall, 'العلويين'),
      );
      expect(
        () => _calc(1200, 800, _octagon),
        _rejects(RejectionReason.tooSmall, 'الأيسرين'),
      );
      expect(
        () => _calc(
          1000,
          1000,
          CutCornersShape(topLeft: _cut(600, 100), topRight: _cut(500, 100)),
        ),
        _rejects(RejectionReason.tooSmall),
      );
      expect(
        () => _calc(
          1000,
          1000,
          TrapezoidShape(topLeftInsetMm: 500, topRightInsetMm: 500),
        ),
        _rejects(RejectionReason.tooSmall),
      );
      expect(
        () => _calc(1000, 1000, TriangleShape(apexFromLeftMm: 1001)),
        _rejects(RejectionReason.tooSmall),
      );
      expect(
        () => _calc(1000, 1000, GableShape(sideHeightMm: 1000)),
        _rejects(RejectionReason.tooSmall),
      );
      expect(
        () => _calc(
          1000,
          1200,
          GableShape(sideHeightMm: 900, apexFromLeftMm: 1000),
        ),
        _rejects(RejectionReason.tooSmall),
      );
    });

    test('a centred apex on an odd width is not guessed', () {
      expect(
        () => _calc(1201, 1500, GableShape(sideHeightMm: 1250)),
        _rejects(RejectionReason.unsupportedGeometry, 'فردي'),
      );
    });

    test('a side shorter than the system minimum', () {
      final strict = ShapedFrameSystemDefinition(
        reference: experimentalShapedFrame.reference,
        geometry: experimentalShapedFrame.geometry,
        cornerJoin: experimentalShapedFrame.cornerJoin,
        lengthReference: experimentalShapedFrame.lengthReference,
        angleRounding: experimentalShapedFrame.angleRounding,
        minimumSideLength: SourcedMm(
          200,
          const Provenance(source: 'test', evidence: EvidenceLevel.assumption),
        ),
      );
      expect(
        () => _calc(1000, 1000, OctagonShape(_cut(450, 100)), system: strict),
        _rejects(RejectionReason.tooSmall, 'أقصر من الحد الأدنى'),
      );
    });

    test('sashes inside special shapes are refused in Arabic', () {
      for (final opening in [
        OpeningMode.hingedLeft,
        OpeningMode.hingedRight,
        OpeningMode.tilt,
      ]) {
        expect(
          () => calculateShapedFrame(
            _design(1200, 1500, _octagon, opening: opening),
            experimentalShapedFrame,
          ),
          _rejects(RejectionReason.unsupportedGeometry, 'الضلفات'),
        );
      }
    });

    test('another system', () {
      final other = ShapedFrameDesign(
        widthMm: 1200,
        heightMm: 1500,
        shape: _octagon,
        quantity: 1,
        opening: OpeningMode.fixed,
        lengthRounding: MillimetrePolicy.roundHalfAwayFromZero,
        system: experimentalAtlantik750.reference,
      );
      expect(
        () => calculateShapedFrame(other, experimentalShapedFrame),
        _rejects(RejectionReason.systemMismatch),
      );
    });

    test('an approved system with unverified values', () {
      expect(
        () => ShapedFrameSystemDefinition(
          reference: const SystemReference(
            id: 'x',
            companyName: 'x',
            systemName: 'x',
            version: '1',
            approval: FormulaApproval.approved,
          ),
          geometry: experimentalShapedFrame.geometry,
          cornerJoin: experimentalShapedFrame.cornerJoin,
          lengthReference: experimentalShapedFrame.lengthReference,
          angleRounding: experimentalShapedFrame.angleRounding,
          minimumSideLength: experimentalShapedFrame.minimumSideLength,
        ),
        throwsArgumentError,
      );
    });
  });

  group('system and result flags', () {
    test('experimental: nothing is production-ready', () {
      final c = _calc(1200, 1500, _octagon);
      expect(c.isSystemApproved, isFalse);
      expect(c.isProductionApproved, isFalse);
      expect(c.notCalculated, contains(ShapedNotCalculated.weldAllowance));
      expect(c.notCalculated, contains(ShapedNotCalculated.sashes));
      final evidence = experimentalShapedFrame.formulaProvenance;
      expect(evidence['geometry']!.evidence, EvidenceLevel.referenceDocument);
      expect(evidence['lengthReference']!.evidence, EvidenceLevel.assumption);
      expect(
        experimentalShapedFrame.formulaProvenance.keys
            .map(shapedFormulaLabelAr)
            .every((l) => l.isNotEmpty),
        isTrue,
      );
    });

    test('a weld allowance, when a system has one, is added per end', () {
      final welded = ShapedFrameSystemDefinition(
        reference: experimentalShapedFrame.reference,
        geometry: experimentalShapedFrame.geometry,
        cornerJoin: experimentalShapedFrame.cornerJoin,
        lengthReference: experimentalShapedFrame.lengthReference,
        angleRounding: experimentalShapedFrame.angleRounding,
        minimumSideLength: experimentalShapedFrame.minimumSideLength,
        weldAllowancePerWeldedEnd: SourcedMm(
          3,
          const Provenance(source: 'test', evidence: EvidenceLevel.assumption),
        ),
      );
      final c = _calc(1200, 1500, _octagon, system: welded);
      expect(c.pieces.map((p) => p.cutLengthMm), [706, 538, 538, 506]);
      expect(c.pieces.map((p) => p.outerEdgeLength.mm), [700, 532, 532, 500]);
      expect(
        c.notCalculated,
        isNot(contains(ShapedNotCalculated.weldAllowance)),
      );
    });
  });

  group('cut order by angle (#65)', () {
    test('one saw setting per ordered pair, mirror twins side by side', () {
      final steps = shapedFrameCutOrder(_calc(1200, 1500, _octagon));
      expect(
        [for (final s in steps) (s.startAngle.tenths, s.endAngle.tenths)],
        [(656, 656), (656, 694), (694, 656), (694, 694)],
      );
      expect(steps.map((s) => s.totalQuantity), [2, 2, 2, 2]);
    });

    test('pieces sharing a setting are cut together, longest first', () {
      final c = _calc(1600, 1000, OctagonShape(_cut(300, 300)));
      final steps = shapedFrameCutOrder(c);
      expect(steps, hasLength(1));
      expect(steps.single.pieces.map((p) => p.cutLengthMm), [1000, 424, 400]);
      expect(steps.single.totalQuantity, 8);
    });
  });

  group('shaped glass template (#69, #79)', () {
    const assumed = Provenance(
      source: 'test',
      evidence: EvidenceLevel.assumption,
    );

    test('no deduction given: not calculated, nothing invented', () {
      final g = shapedGlassTemplate(
        _calc(1200, 1500, _octagon),
        deductionPerSide: null,
      );
      expect(g.isCalculated, isFalse);
      expect(g.notCalculatedReasonAr, startsWith('غير محسوب'));
      expect(g.outline, isEmpty);
      expect(g.areaMm2, isNull);
      expect(g.boundingAreaMm2, isNull);
    });

    test('inset polygon: real area, perimeter and bounding rectangle', () {
      for (final (w, h, shape) in [
        (1200, 1500, _octagon as FrameShape),
        (1200, 1500, _gable),
        (1200, 800, TriangleShape(apexFromLeftMm: 500)),
      ]) {
        final c = _calc(w, h, shape);
        const d = 40;
        final g = shapedGlassTemplate(
          c,
          deductionPerSide: SourcedMm(d, assumed),
        );
        // Offset of a convex polygon: A − d·P + d²·Σcot(α/2),
        // P − 2d·Σcot(α/2), with α the interior angles.
        final k = c.interiorAngles.fold<double>(
          0,
          (s, a) => s + 1 / math.tan(a.exactDegrees * math.pi / 360),
        );
        final p = c.outerPerimeterMm;
        expect(g.areaMm2, closeTo(c.outerAreaMm2 - d * p + d * d * k, 1e-6));
        expect(g.perimeterMm, closeTo(p - 2 * d * k, 1e-6));
        expect(g.outline, hasLength(c.outline.length));
        expect(g.deduction!.provenance.evidence, EvidenceLevel.assumption);
      }
      final gable = shapedGlassTemplate(
        _calc(1200, 1500, _gable),
        deductionPerSide: SourcedMm(40, assumed),
      );
      expect(gable.boundingWidthMm, closeTo(1120, 1e-9));
      expect(gable.boundingWidthCeilMm, 1120);
      // Apex drops by d ÷ cos θ = 40 × 650 ÷ 600; the bottom rises by 40.
      expect(gable.boundingHeightMm, closeTo(1500 - 40 - 40 * 650 / 600, 1e-9));
      expect(gable.boundingHeightCeilMm, 1417);
      expect(gable.boundingAreaMm2, 1120 * 1417);
    });

    test('a deduction too large for the shape is refused', () {
      expect(
        () => shapedGlassTemplate(
          _calc(1200, 800, TriangleShape(apexFromLeftMm: 500)),
          deductionPerSide: SourcedMm(400, assumed),
        ),
        _rejects(RejectionReason.tooSmall, 'خصم الزجاج'),
      );
    });
  });
}
