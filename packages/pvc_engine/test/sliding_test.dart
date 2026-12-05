import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

const _t = Provenance(source: 'test', evidence: EvidenceLevel.assumption);

SlidingWindowDesign _design(
  int w,
  int h, {
  int sashes = 2,
  int quantity = 1,
  SlidingSystemDefinition? system,
}) => SlidingWindowDesign(
  widthMm: w,
  heightMm: h,
  sashCount: sashes,
  quantity: quantity,
  system: (system ?? experimentalPergeSliding).reference,
);

/// TEST-ONLY sliding system: 2 and 3 sashes, glass known, floor rounding.
SlidingSystemDefinition _testSystem() => SlidingSystemDefinition(
  reference: const SystemReference(
    id: 'slide-test',
    companyName: 'Test',
    systemName: 'Slide',
    version: '1',
    approval: FormulaApproval.experimental,
  ),
  widthRules: [
    SlidingWidthRule(2, SourcedMm(12, _t)),
    SlidingWidthRule(3, SourcedMm(30, _t)),
  ],
  sashHeightDeduction: SourcedMm(94, _t),
  frameCornerAngle: SourcedAngle(45, _t),
  sashCornerAngle: SourcedAngle(45, _t),
  weldAllowancePerWeldedEnd: SourcedMm(3, _t),
  widthRounding: (MillimetrePolicy.floor, _t),
  sashGlassWidthDeduction: SourcedMm(50, _t),
  sashGlassHeightDeduction: SourcedMm(55, _t),
);

Matcher _rejected(RejectionReason r) =>
    throwsA(isA<EngineRejection>().having((e) => e.reason, 'reason', r));

void main() {
  group('Perge sliding from the reference PDF (§6.3, experimental)', () {
    test('sash height = H - 94, width = (W - 12) / 2', () {
      final c = calculateSlidingWindow(
        _design(1500, 1200, quantity: 3),
        experimentalPergeSliding,
      );
      expect((c.sashWidthMm, c.sashHeightMm), (744, 1106));
      expect(c.widthRounded, isFalse);
      final sashH = c.pieces.singleWhere(
        (p) => p.role == PieceRole.sash && p.axis == PieceAxis.horizontal,
      );
      expect((sashH.finishedLengthMm, sashH.quantityPerWindow), (744, 4));
      expect(sashH.totalQuantity, 12);
      expect(sashH.cutLengthMm, 744, reason: 'weld 0 is a placeholder');
    });

    test('glass and the rest are not calculated (no source)', () {
      final c = calculateSlidingWindow(
        _design(1500, 1200),
        experimentalPergeSliding,
      );
      expect(c.glass, isEmpty);
      expect(c.notCalculated, contains(SlidingNotCalculated.glass));
      expect(c.isProductionApproved, isFalse);
    });

    test('odd widths are refused: the rounding rule is not in the source', () {
      expect(
        () => calculateSlidingWindow(
          _design(1501, 1200),
          experimentalPergeSliding,
        ),
        _rejected(RejectionReason.unsupportedGeometry),
      );
    });

    test('three sashes are not declared for Perge', () {
      expect(
        () => calculateSlidingWindow(
          _design(1800, 1200, sashes: 3),
          experimentalPergeSliding,
        ),
        _rejected(RejectionReason.unsupportedOpening),
      );
    });

    test('provenance: PDF values vs assumptions', () {
      final p = experimentalPergeSliding.formulaProvenance;
      expect(p['widthDeduction2']!.evidence, EvidenceLevel.referenceDocument);
      expect(
        p['sashHeightDeduction']!.evidence,
        EvidenceLevel.referenceDocument,
      );
      expect(p['widthRounding']!.evidence, EvidenceLevel.assumption);
      expect(
        p['weldAllowancePerWeldedEnd']!.evidence,
        EvidenceLevel.assumption,
      );
    });
  });

  group('generic sliding rules (test-only system)', () {
    final s = _testSystem();

    test('declared rounding is applied and reported', () {
      final c = calculateSlidingWindow(_design(1501, 1200, system: s), s);
      expect(c.sashWidthMm, 744); // floor(1489 / 2)
      expect(c.widthRounded, isTrue);
    });

    test('three sashes with their own deduction, glass per sash', () {
      final c = calculateSlidingWindow(
        _design(1800, 1200, sashes: 3, quantity: 2, system: s),
        s,
      );
      expect(c.sashWidthMm, 590); // (1800 - 30) / 3
      expect(c.widthRounded, isFalse);
      final pane = c.glass.single;
      expect((pane.widthMm, pane.heightMm), (590 - 100, 1106 - 110));
      expect((pane.quantityPerWindow, pane.totalQuantity), (3, 6));
      expect(c.notCalculated, isNot(contains(SlidingNotCalculated.glass)));
      final frame = c.pieces.singleWhere(
        (p) => p.role == PieceRole.frame && p.axis == PieceAxis.horizontal,
      );
      expect(frame.cutLengthMm, 1806); // weld 3 at both ends
    });

    test('rejections: other system, too small', () {
      expect(
        () => calculateSlidingWindow(_design(1500, 1200), s),
        _rejected(RejectionReason.systemMismatch),
      );
      expect(
        () => calculateSlidingWindow(_design(1500, 90, system: s), s),
        _rejected(RejectionReason.tooSmall),
      );
      expect(
        () => calculateSlidingWindow(_design(1500, 200, system: s), s),
        _rejected(RejectionReason.tooSmall),
        reason: 'glass height 106 - 110 < 0',
      );
    });

    test('system validation', () {
      SystemReference ref(FormulaApproval a) => SystemReference(
        id: 'x',
        companyName: 'x',
        systemName: 'x',
        version: '1',
        approval: a,
      );
      SlidingSystemDefinition make({
        List<SlidingWidthRule>? rules,
        SourcedMm? glassW,
        SourcedMm? glassH,
        FormulaApproval approval = FormulaApproval.experimental,
      }) => SlidingSystemDefinition(
        reference: ref(approval),
        widthRules: rules ?? [SlidingWidthRule(2, SourcedMm(12, _t))],
        sashHeightDeduction: SourcedMm(94, _t),
        frameCornerAngle: SourcedAngle(45, _t),
        sashCornerAngle: SourcedAngle(45, _t),
        weldAllowancePerWeldedEnd: SourcedMm(0, _t),
        widthRounding: (MillimetrePolicy.exact, _t),
        sashGlassWidthDeduction: glassW,
        sashGlassHeightDeduction: glassH,
      );
      expect(() => make(rules: []), throwsArgumentError);
      expect(
        () => make(
          rules: [
            SlidingWidthRule(2, SourcedMm(12, _t)),
            SlidingWidthRule(2, SourcedMm(10, _t)),
          ],
        ),
        throwsArgumentError,
      );
      expect(() => make(glassW: SourcedMm(50, _t)), throwsArgumentError);
      expect(
        () => make(approval: FormulaApproval.approved),
        throwsArgumentError,
      );
      expect(() => SlidingWidthRule(1, SourcedMm(0, _t)), throwsArgumentError);
    });
  });
}
