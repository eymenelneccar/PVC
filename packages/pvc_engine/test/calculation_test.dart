import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

const _testOnly = Provenance(
  source: 'unit test',
  evidence: EvidenceLevel.assumption,
);
const _verified = Provenance(
  source: 'unit test',
  evidence: EvidenceLevel.workshopVerified,
);

SystemDefinition _testSystem({
  FormulaApproval approval = FormulaApproval.experimental,
  Provenance provenance = _testOnly,
  int weld = 3,
  Set<OpeningMode>? openings,
  int? fixedGlass = 40,
  int frameAngle = 45,
  int sashAngle = 45,
}) => SystemDefinition(
  reference: SystemReference(
    id: 'test-system',
    companyName: 'Test',
    systemName: 'Test',
    version: '1',
    approval: approval,
  ),
  supportedOpenings: openings ?? OpeningMode.values.toSet(),
  frameCornerAngle: SourcedAngle(frameAngle, provenance),
  sashCornerAngle: SourcedAngle(sashAngle, provenance),
  mullionEndAngle: SourcedAngle(90, provenance),
  sashDeductionAtFrame: SourcedMm(34, provenance),
  sashDeductionAtMullion: SourcedMm(13, provenance),
  mullionDeductionAtFrame: SourcedMm(39, provenance),
  mullionDeductionAtMullion: SourcedMm(18, provenance),
  sashGlassDeductionPerSide: SourcedMm(65, provenance),
  fixedGlassDeductionAtFrame: fixedGlass == null
      ? null
      : SourcedMm(fixedGlass, provenance),
  weldAllowancePerWeldedEnd: SourcedMm(weld, provenance),
);

WindowDesign _design(
  SystemDefinition system,
  int w,
  int h, {
  int quantity = 1,
  OpeningMode opening = OpeningMode.hingedRight,
}) => WindowDesign(
  widthMm: w,
  heightMm: h,
  quantity: quantity,
  opening: opening,
  system: system.reference,
);

CutPiece _piece(WindowCalculation c, PieceRole role, PieceAxis axis) =>
    c.pieces.singleWhere((p) => p.role == role && p.axis == axis);

void main() {
  final atlantik = experimentalAtlantik750;
  const f = BoundaryKind.frame;
  const m = BoundaryKind.mullion;

  group('Atlantik 750 golden examples (reference PDF p.12, experimental)', () {
    int sash(int span, BoundaryKind a, BoundaryKind b) =>
        sashFinishedSpan(atlantik, spanMm: span, start: a, end: b);
    int mullion(int span, BoundaryKind a, BoundaryKind b) =>
        mullionFinishedLength(atlantik, spanMm: span, start: a, end: b);

    test('sash between two frames: 600 - 34 - 34 = 532', () {
      expect(sash(600, f, f), 532);
    });
    test('sash between frame and mullion: 750 - 34 - 13 = 703', () {
      expect(sash(750, f, m), 703);
      expect(sash(750, m, f), 703);
    });
    test('mullion between two frames: 1500 - 39 - 39 = 1422', () {
      expect(mullion(1500, f, f), 1422);
    });
    test('mullion between frame and mullion: 750 - 39 - 18 = 693', () {
      expect(mullion(750, f, m), 693);
    });
    test('sash 1100 x 450 -> 1074 x 403, its glass 944 x 273', () {
      final sw = sash(1100, m, m);
      final sh = sash(450, f, m);
      expect((sw, sh), (1074, 403));
      final g = atlantik.sashGlassDeductionPerSide.mm;
      expect((sw - 2 * g, sh - 2 * g), (944, 273));
    });
    test('sash between two mullions: 600 - 13 - 13 = 574', () {
      expect(sash(600, m, m), 574);
    });
    test('mullion between two mullions: 1100 - 18 - 18 = 1064', () {
      expect(mullion(1100, m, m), 1064);
    });
    test('sash 1000 x 500 -> 953 x 474', () {
      expect((sash(1000, f, m), sash(500, m, m)), (953, 474));
    });
  });

  group('Atlantik 750 single-sash window', () {
    test('600 x 600 tilt: measured vs cut dimensions', () {
      final c = calculateRectangularWindow(
        _design(atlantik, 600, 600, opening: OpeningMode.tilt, quantity: 2),
        atlantik,
      );
      expect((c.measuredWidthMm, c.measuredHeightMm), (600, 600));
      final frameTop = _piece(c, PieceRole.frame, PieceAxis.horizontal);
      expect(frameTop.cutLengthMm, 600);
      expect((frameTop.startAngleDegrees, frameTop.endAngleDegrees), (45, 45));
      expect(frameTop.quantityPerWindow, 2);
      expect(frameTop.totalQuantity, 4);
      final sashSide = _piece(c, PieceRole.sash, PieceAxis.vertical);
      expect(sashSide.cutLengthMm, 532);
      expect(c.glass.single.widthMm, 532 - 130);
      expect(c.glass.single.location, GlassLocation.sash);
      expect(c.glass.single.totalQuantity, 2);
      expect(c.isProductionApproved, isFalse);
      expect(
        c.notCalculated,
        contains(UncalculatedMaterial.steelReinforcement),
      );
    });

    test('fixed opening is rejected: PDF has no fixed-glass formula', () {
      expect(atlantik.fixedGlassDeductionAtFrame, isNull);
      expect(
        () => calculateRectangularWindow(
          _design(atlantik, 600, 600, opening: OpeningMode.fixed),
          atlantik,
        ),
        throwsA(
          isA<EngineRejection>().having(
            (e) => e.reason,
            'reason',
            RejectionReason.unsupportedOpening,
          ),
        ),
      );
    });

    test('fixture is experimental and records unverified provenance', () {
      expect(atlantik.reference.approval, FormulaApproval.experimental);
      expect(
        atlantik.formulaProvenance.values.every((p) => !p.isVerified),
        isTrue,
      );
      expect(
        atlantik.sashCornerAngle.provenance.evidence,
        EvidenceLevel.assumption,
      );
      expect(
        atlantik.weldAllowancePerWeldedEnd.provenance.evidence,
        EvidenceLevel.assumption,
      );
    });
  });

  group('weld allowance semantics', () {
    test('added once per mitred end to finished length', () {
      final s = _testSystem(weld: 3);
      final c = calculateRectangularWindow(_design(s, 1200, 1400), s);
      final frame = _piece(c, PieceRole.frame, PieceAxis.horizontal);
      expect(frame.finishedLengthMm, 1200);
      expect(frame.cutLengthMm, 1206);
      final sash = _piece(c, PieceRole.sash, PieceAxis.vertical);
      expect(sash.finishedLengthMm, 1400 - 68);
      expect(sash.cutLengthMm, 1400 - 68 + 6);
      // Glass derives from FINISHED sash size, not saw cut length.
      expect(c.glass.single.heightMm, 1400 - 68 - 130);
    });
  });

  group('fixed window (test-only formula)', () {
    test('frame only, glass deducted from measured size', () {
      final s = _testSystem(weld: 0, fixedGlass: 40);
      final c = calculateRectangularWindow(
        _design(s, 1000, 800, opening: OpeningMode.fixed, quantity: 3),
        s,
      );
      expect(c.pieces.map((p) => p.role).toSet(), {PieceRole.frame});
      final pane = c.glass.single;
      expect((pane.widthMm, pane.heightMm), (920, 720));
      expect(pane.location, GlassLocation.fixed);
      expect(c.totalGlassAreaMm2, 920 * 720 * 3);
      expect(c.profileCutLengthMmByRole, {PieceRole.frame: (2000 + 1600) * 3});
    });
  });

  group('invariants', () {
    final s = _testSystem(weld: 2);
    for (final (w, h) in [(400, 400), (600, 1500), (1999, 731), (3000, 2400)]) {
      test('$w x $h hinged: glass < sash < frame, totals consistent', () {
        final c = calculateRectangularWindow(_design(s, w, h, quantity: 4), s);
        final frameW = _piece(c, PieceRole.frame, PieceAxis.horizontal);
        final sashW = _piece(c, PieceRole.sash, PieceAxis.horizontal);
        final pane = c.glass.single;
        expect(pane.widthMm, lessThan(sashW.finishedLengthMm));
        expect(sashW.finishedLengthMm, lessThan(frameW.finishedLengthMm));
        for (final p in c.pieces) {
          expect(p.cutLengthMm, greaterThanOrEqualTo(p.finishedLengthMm));
          expect(p.totalQuantity, p.quantityPerWindow * 4);
        }
        expect(c.totalGlassPanes, 4);
        final sum = c.profileCutLengthMmByRole.values.reduce((a, b) => a + b);
        expect(sum, c.pieces.fold(0, (t, p) => t + p.totalCutLengthMm));
      });
    }

    test('deterministic: identical input yields identical output', () {
      String snapshot() {
        final c = calculateRectangularWindow(_design(s, 1234, 987), s);
        return [
          for (final p in c.pieces)
            '${p.role.name}/${p.axis.name}/${p.finishedLengthMm}/'
                '${p.cutLengthMm}/${p.startAngleDegrees}/${p.totalQuantity}',
          for (final g in c.glass) '${g.widthMm}x${g.heightMm}',
        ].join(';');
      }

      expect(snapshot(), snapshot());
    });
  });

  group('rejections', () {
    Matcher rejected(RejectionReason reason) => throwsA(
      isA<EngineRejection>().having((e) => e.reason, 'reason', reason),
    );

    for (final angle in [30, 60, 90]) {
      test('unsupported frame or sash corner $angle is rejected', () {
        for (final s in [
          _testSystem(frameAngle: angle),
          _testSystem(sashAngle: angle),
        ]) {
          expect(
            () => calculateRectangularWindow(_design(s, 800, 800), s),
            rejected(RejectionReason.unsupportedGeometry),
          );
        }
      });
    }

    test('fixed frame does not require an unused sash angle', () {
      final s = _testSystem(sashAngle: 90);
      expect(
        calculateRectangularWindow(
          _design(s, 800, 800, opening: OpeningMode.fixed),
          s,
        ).pieces.every((piece) => piece.role == PieceRole.frame),
        isTrue,
      );
    });

    test('too small for sash glass', () {
      final s = _testSystem();
      // 190 - 68 = 122 sash; 122 - 130 < 0 glass.
      expect(
        () => calculateRectangularWindow(_design(s, 190, 600), s),
        rejected(RejectionReason.tooSmall),
      );
      expect(
        () => sashFinishedSpan(s, spanMm: 68, start: f, end: f),
        rejected(RejectionReason.tooSmall),
      );
      expect(
        () => mullionFinishedLength(s, spanMm: 78, start: f, end: f),
        rejected(RejectionReason.tooSmall),
      );
    });

    test('too small for fixed glass', () {
      final s = _testSystem(fixedGlass: 40);
      expect(
        () => calculateRectangularWindow(
          _design(s, 80, 600, opening: OpeningMode.fixed),
          s,
        ),
        rejected(RejectionReason.tooSmall),
      );
    });

    test('design built for another system/version is rejected', () {
      final s = _testSystem();
      expect(
        () => calculateRectangularWindow(_design(atlantik, 600, 600), s),
        rejected(RejectionReason.systemMismatch),
      );
    });

    test('opening not in the system set is rejected', () {
      final s = _testSystem(openings: {OpeningMode.fixed});
      expect(
        () => calculateRectangularWindow(_design(s, 600, 600), s),
        rejected(RejectionReason.unsupportedOpening),
      );
    });
  });

  group('system definition validation', () {
    test('approved system with unverified formulas is refused', () {
      expect(
        () => _testSystem(approval: FormulaApproval.approved),
        throwsArgumentError,
      );
      final ok = _testSystem(
        approval: FormulaApproval.approved,
        provenance: _verified,
      );
      final c = calculateRectangularWindow(_design(ok, 800, 800), ok);
      expect(c.isSystemApproved, isTrue);
      expect(c.notCalculated, isNotEmpty);
      expect(c.isProductionApproved, isFalse);
    });

    test('fixed opening without fixed-glass formula is refused', () {
      expect(() => _testSystem(fixedGlass: null), throwsArgumentError);
    });

    test('negative deductions and invalid angles are refused', () {
      expect(() => SourcedMm(-1, _testOnly), throwsArgumentError);
      expect(() => SourcedAngle(0, _testOnly), throwsArgumentError);
      expect(() => SourcedAngle(91, _testOnly), throwsArgumentError);
    });

    test('empty opening set is refused', () {
      expect(() => _testSystem(openings: {}), throwsArgumentError);
    });
  });
}
