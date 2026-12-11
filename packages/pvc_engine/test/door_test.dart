import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// TEST-ONLY door system: every value below is invented for the tests and is
// NOT a catalogue or workshop value.
const _t = Provenance(source: 'test', evidence: EvidenceLevel.assumption);
const _v = Provenance(
  source: 'test catalogue',
  evidence: EvidenceLevel.catalogueVerified,
);

const _ref = SystemReference(
  id: 'door-test',
  companyName: 'Test',
  systemName: 'Door',
  version: '1',
  approval: FormulaApproval.experimental,
);

DoorSystemDefinition _system({
  SystemReference ref = _ref,
  Provenance p = _t,
  bool fills = true,
  bool transom = true,
  MillimetrePolicy rounding = MillimetrePolicy.floor,
  List<DoorBottomRule>? bottoms,
}) => DoorSystemDefinition(
  reference: ref,
  leafRules: [
    DoorLeafRule(1, SourcedMm(70, p)),
    DoorLeafRule(2, SourcedMm(81, p)),
  ],
  bottomRules:
      bottoms ??
      [
        DoorBottomRule(
          bottom: DoorBottom.frame,
          leafBottomDeduction: SourcedMm(35, p),
          frameVerticalDeduction: SourcedMm(0, p),
          bottomJointAngle: SourcedAngle(45, p),
        ),
        DoorBottomRule(
          bottom: DoorBottom.threshold,
          leafBottomDeduction: SourcedMm(20, p),
          frameVerticalDeduction: SourcedMm(25, p),
          bottomJointAngle: SourcedAngle(90, p),
          thresholdEndDeduction: SourcedMm(58, p),
        ),
        DoorBottomRule(
          bottom: DoorBottom.none,
          leafBottomDeduction: SourcedMm(10, p),
          frameVerticalDeduction: SourcedMm(0, p),
          bottomJointAngle: SourcedAngle(90, p),
        ),
      ],
  leafTopDeduction: SourcedMm(35, p),
  frameCornerAngle: SourcedAngle(45, p),
  leafCornerAngle: SourcedAngle(45, p),
  weldAllowancePerWeldedEnd: SourcedMm(3, p),
  widthRounding: (rounding, p),
  leafTransomEndDeduction: transom ? SourcedMm(48, p) : null,
  fillEdgeDeduction: fills ? SourcedMm(110, p) : null,
  fillTransomDeduction: fills ? SourcedMm(40, p) : null,
);

DoorDesign _door(
  int w,
  int h, {
  int leaves = 1,
  DoorBottom bottom = DoorBottom.frame,
  int quantity = 1,
  int? transom,
  DoorFill upper = DoorFill.glass,
  DoorFill? lower,
  SystemReference ref = _ref,
}) => DoorDesign(
  widthMm: w,
  heightMm: h,
  leafCount: leaves,
  bottom: bottom,
  use: DoorUse.balcony,
  hinge: DoorHinge.left,
  quantity: quantity,
  system: ref,
  upperFill: upper,
  transomFromLeafBottomMm: transom,
  lowerFill: lower,
);

CutPiece _p(DoorCalculation c, PieceRole role, PieceAxis axis) =>
    c.pieces.singleWhere((p) => p.role == role && p.axis == axis);

Matcher _rejected(RejectionReason r) =>
    throwsA(isA<EngineRejection>().having((e) => e.reason, 'reason', r));

void main() {
  test('single leaf, welded bottom frame: four 45° frame sides', () {
    final c = calculateDoor(_door(900, 2200, quantity: 2), _system());
    expect((c.leafWidthMm, c.leafHeightMm), (830, 2130));
    final fh = _p(c, PieceRole.frame, PieceAxis.horizontal);
    expect(
      (fh.finishedLengthMm, fh.cutLengthMm, fh.quantityPerWindow),
      (900, 906, 2),
    );
    expect(fh.totalQuantity, 4);
    final fv = _p(c, PieceRole.frame, PieceAxis.vertical);
    expect(
      (fv.finishedLengthMm, fv.endAngleDegrees, fv.cutLengthMm),
      (2200, 45, 2206),
    );
    final lv = _p(c, PieceRole.sash, PieceAxis.vertical);
    expect((lv.finishedLengthMm, lv.quantityPerWindow), (2130, 2));
    expect(c.thresholdPieces, isEmpty);
    expect(c.glass.single.widthMm, 830 - 220);
    expect(c.glass.single.heightMm, 2130 - 220);
    expect(c.panels, isEmpty);
  });

  test(
    'threshold bottom: top frame only, butt-jointed verticals, threshold apart',
    () {
      final c = calculateDoor(
        _door(900, 2200, bottom: DoorBottom.threshold),
        _system(),
      );
      expect(c.leafHeightMm, 2200 - 35 - 20);
      final fh = _p(c, PieceRole.frame, PieceAxis.horizontal);
      expect(fh.quantityPerWindow, 1, reason: 'no bottom frame profile');
      final fv = _p(c, PieceRole.frame, PieceAxis.vertical);
      expect(
        (fv.finishedLengthMm, fv.startAngleDegrees, fv.endAngleDegrees),
        (2175, 45, 90),
      );
      expect(fv.cutLengthMm, 2178, reason: 'weld only on the mitred end');
      final th = c.thresholdPieces.single;
      expect(
        (th.finishedLengthMm, th.cutLengthMm, th.startAngleDegrees),
        (900 - 116, 900 - 116, 90),
      );
    },
  );

  test('no bottom (eşiksiz): three-sided frame', () {
    final c = calculateDoor(
      _door(900, 2200, bottom: DoorBottom.none),
      _system(),
    );
    expect(_p(c, PieceRole.frame, PieceAxis.horizontal).quantityPerWindow, 1);
    expect(c.thresholdPieces, isEmpty);
    expect(c.leafHeightMm, 2200 - 35 - 10);
  });

  test('double leaf: leaf width = (W - 81) / 2 with the declared rounding', () {
    final c = calculateDoor(_door(1600, 2200, leaves: 2), _system());
    expect(c.leafWidthMm, 759, reason: '(1600 - 81) / 2 = 759.5, floored');
    expect(c.widthRounded, isTrue);
    expect(_p(c, PieceRole.sash, PieceAxis.horizontal).quantityPerWindow, 4);
    expect(c.glass.single.quantityPerWindow, 2);
  });

  test('unknown rounding refuses a half-millimetre leaf width', () {
    expect(
      () => calculateDoor(
        _door(1600, 2200, leaves: 2),
        _system(rounding: MillimetrePolicy.exact),
      ),
      _rejected(RejectionReason.unsupportedGeometry),
    );
  });

  test('glass over a panel: transom and two sections', () {
    final c = calculateDoor(
      _door(900, 2200, transom: 1000, lower: DoorFill.panel),
      _system(),
    );
    final tr = _p(c, PieceRole.mullion, PieceAxis.horizontal);
    expect(
      (tr.finishedLengthMm, tr.startAngleDegrees, tr.cutLengthMm),
      (830 - 96, 90, 830 - 96),
    );
    final panel = c.panels.single;
    expect((panel.widthMm, panel.heightMm), (610, 1000 - 110 - 40));
    final glass = c.glass.single;
    expect((glass.widthMm, glass.heightMm), (610, 2130 - 1000 - 110 - 40));
  });

  test('a transom the system does not declare is refused', () {
    expect(
      () => calculateDoor(
        _door(900, 2200, transom: 1000, lower: DoorFill.panel),
        _system(transom: false),
      ),
      _rejected(RejectionReason.unsupportedOpening),
    );
  });

  test('a transom outside the leaf is refused', () {
    expect(
      () => calculateDoor(
        _door(900, 2200, transom: 2200, lower: DoorFill.panel),
        _system(),
      ),
      _rejected(RejectionReason.tooSmall),
    );
  });

  test('fills without sourced deductions are listed, not guessed', () {
    final c = calculateDoor(_door(900, 2200), _system(fills: false));
    expect(c.glass, isEmpty);
    expect(c.notCalculated, contains(DoorNotCalculated.fills));
    expect(c.isProductionApproved, isFalse);
  });

  test('undeclared bottom, system mismatch and too small are refused', () {
    final onlyFrame = _system(
      bottoms: [
        DoorBottomRule(
          bottom: DoorBottom.frame,
          leafBottomDeduction: SourcedMm(35, _t),
          frameVerticalDeduction: SourcedMm(0, _t),
          bottomJointAngle: SourcedAngle(45, _t),
        ),
      ],
    );
    expect(
      () => calculateDoor(
        _door(900, 2200, bottom: DoorBottom.threshold),
        onlyFrame,
      ),
      _rejected(RejectionReason.unsupportedOpening),
    );
    const other = SystemReference(
      id: 'other',
      companyName: 'X',
      systemName: 'Y',
      version: '1',
      approval: FormulaApproval.experimental,
    );
    expect(
      () => calculateDoor(_door(900, 2200, ref: other), _system()),
      _rejected(RejectionReason.systemMismatch),
    );
    expect(
      () => calculateDoor(_door(60, 2200), _system()),
      _rejected(RejectionReason.tooSmall),
    );
  });

  test('definition rules: bad joints, duplicates, unverified approval', () {
    expect(
      () => DoorBottomRule(
        bottom: DoorBottom.frame,
        leafBottomDeduction: SourcedMm(35, _t),
        frameVerticalDeduction: SourcedMm(0, _t),
        bottomJointAngle: SourcedAngle(90, _t),
      ),
      throwsArgumentError,
    );
    expect(
      () => DoorBottomRule(
        bottom: DoorBottom.none,
        leafBottomDeduction: SourcedMm(10, _t),
        frameVerticalDeduction: SourcedMm(0, _t),
        bottomJointAngle: SourcedAngle(90, _t),
        thresholdEndDeduction: SourcedMm(5, _t),
      ),
      throwsArgumentError,
    );
    const approved = SystemReference(
      id: 'door-ok',
      companyName: 'Test',
      systemName: 'Door',
      version: '1',
      approval: FormulaApproval.approved,
    );
    expect(() => _system(ref: approved), throwsArgumentError);
    final ok = _system(ref: approved, p: _v);
    final c = calculateDoor(_door(900, 2200, ref: approved), ok);
    expect(
      c.isProductionApproved,
      isFalse,
      reason: 'steel/hardware still missing',
    );
    expect(c.notCalculated, isNot(contains(DoorNotCalculated.fills)));
  });

  test('design validation', () {
    expect(() => _door(900, 2200, transom: 1000), throwsArgumentError);
    expect(() => _door(0, 2200), throwsArgumentError);
    expect(() => _door(900, 2200, quantity: 0), throwsArgumentError);
  });
}
