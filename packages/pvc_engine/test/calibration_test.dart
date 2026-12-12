import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// A TEST-ONLY window: frame 1200 × 1500, weld 3 per end, sash 34 per side at
// the frame, glass 65 per side, mullion 39 at the frame.
const _input = WindowCalibrationInput(
  frameWidthMm: 1200,
  frameHeightMm: 1500,
  frameCutWidthMm: 1206,
  sashCutWidthMm: 1138, // 1200 − 68 = 1132 finished, + 6 weld
  sashCutHeightMm: 1438, // 1500 − 68 = 1432 finished, + 6 weld
  glassWidthMm: 1002, // 1132 − 130
  glassHeightMm: 1302, // 1432 − 130
  mullionFrameHeightMm: 1500,
  mullionCutMm: 1422, // 1500 − 78
);

WorkshopCatalogue _catalogue() => WorkshopCatalogue(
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
      examples: atlantik750ReferenceExamples,
    ),
  ],
  profiles: [],
);

void main() {
  test('works the deductions back from one cut window', () {
    final c = calibrateFromWindow(_input);
    expect(c.weldPerEndMm, 3);
    expect(c.sashFinishedWidthMm, 1132);
    expect(c.valueOf('weldAllowancePerWeldedEnd'), 3);
    expect(c.valueOf('sashDeductionAtFrame'), 34);
    expect(c.valueOf('sashGlassDeductionPerSide'), 65);
    expect(c.valueOf('mullionDeductionAtFrame'), 39);
    expect(c.warningsAr, isEmpty);
    expect(c.steps.first.workingAr, '(1206 − 1200) ÷ 2 = 3');
  });

  test('the weld can be given directly instead of the frame cut', () {
    final c = calibrateFromWindow(
      const WindowCalibrationInput(
        frameWidthMm: 1200,
        frameHeightMm: 1500,
        weldPerEndMm: 3,
        sashCutWidthMm: 1138,
        sashCutHeightMm: 1438,
        glassWidthMm: 1002,
        glassHeightMm: 1302,
      ),
    );
    expect(c.valueOf('sashDeductionAtFrame'), 34);
    expect(c.valueOf('mullionDeductionAtFrame'), isNull);
  });

  test('an odd difference is refused, never rounded', () {
    expect(
      () => calibrateFromWindow(
        const WindowCalibrationInput(
          frameWidthMm: 1200,
          frameHeightMm: 1500,
          frameCutWidthMm: 1205,
          sashCutWidthMm: 1138,
          sashCutHeightMm: 1438,
          glassWidthMm: 1002,
          glassHeightMm: 1302,
        ),
      ),
      throwsA(
        isA<CalibrationException>().having(
          (e) => e.messageAr,
          'message',
          contains('لا ينقسم'),
        ),
      ),
    );
  });

  test('a swapped measurement (negative) is refused', () {
    expect(
      () => calibrateFromWindow(
        const WindowCalibrationInput(
          frameWidthMm: 1200,
          frameHeightMm: 1500,
          weldPerEndMm: 3,
          sashCutWidthMm: 1138,
          sashCutHeightMm: 1438,
          glassWidthMm: 1302,
          glassHeightMm: 1002,
        ),
      ),
      throwsA(isA<CalibrationException>()),
    );
  });

  test('no weld at all is refused with what to enter', () {
    expect(
      () => calibrateFromWindow(
        const WindowCalibrationInput(
          frameWidthMm: 1200,
          frameHeightMm: 1500,
          sashCutWidthMm: 1138,
          sashCutHeightMm: 1438,
          glassWidthMm: 1002,
          glassHeightMm: 1302,
        ),
      ),
      throwsA(
        isA<CalibrationException>().having(
          (e) => e.messageAr,
          'message',
          contains('سماحية اللحام'),
        ),
      ),
    );
  });

  test('width and height that disagree give a warning, width wins', () {
    final c = calibrateFromWindow(
      const WindowCalibrationInput(
        frameWidthMm: 1200,
        frameHeightMm: 1500,
        weldPerEndMm: 3,
        sashCutWidthMm: 1138,
        sashCutHeightMm: 1440,
        glassWidthMm: 1002,
        glassHeightMm: 1304,
      ),
    );
    expect(c.valueOf('sashDeductionAtFrame'), 34);
    expect(c.warningsAr.single, contains('الارتفاع'));
  });

  group('applyCalibration', () {
    final base = _catalogue();
    final key = base.systems.single.key;
    final next = base.applyCalibration(
      key,
      calibrateFromWindow(_input),
      newVersion: 'ورشة-1',
      source: 'شباك أبو محمد، الورشة، 2026-12-12',
      profileIds: const {},
    );
    final v = next.system(key.systemId, 'ورشة-1')!;

    test('a new experimental version with workshop evidence', () {
      expect(v.definition.reference.approval, FormulaApproval.experimental);
      expect(v.definition.sashDeductionAtFrame.mm, 34);
      expect(v.definition.weldAllowancePerWeldedEnd.mm, 3);
      expect(v.definition.mullionDeductionAtFrame.mm, 39);
      expect(
        v.definition.sashDeductionAtFrame.provenance.evidence,
        EvidenceLevel.workshopVerified,
      );
      // Not measured: kept from the base version.
      expect(
        v.definition.sashDeductionAtMullion.mm,
        experimentalAtlantik750.sashDeductionAtMullion.mm,
      );
    });

    test('its examples are the measured window, and they all pass', () {
      expect(v.examples.map((e) => e.id), contains('cal.sash.width'));
      expect(v.examples.any((e) => e.id.startsWith('atl')), isFalse);
      final checks = v.verify();
      expect(checks, isNotEmpty);
      expect(checks.where((c) => !c.passed), isEmpty);
    });

    test('the calculation reproduces the cut pieces', () {
      final calc = calculateGridWindow(
        GridWindowDesign(
          widthMm: 1200,
          heightMm: 1500,
          quantity: 1,
          system: v.definition.reference,
          columns: [
            GridColumn(
              widthMm: 1200,
              rows: [GridRow(heightMm: 1500, opening: OpeningMode.tilt)],
            ),
          ],
        ),
        v.definition,
      );
      final sash = calc.pieces.where((p) => p.role == PieceRole.sash);
      expect(sash.map((p) => p.cutLengthMm).toSet(), {1138, 1438});
      final frame = calc.pieces.where((p) => p.role == PieceRole.frame);
      expect(frame.map((p) => p.cutLengthMm).toSet(), {1206, 1506});
      final cell = calc.cells.single;
      expect((cell.glassWidthMm, cell.glassHeightMm), (1002, 1302));
    });

    test('the base version is untouched', () {
      expect(
        next.system(key.systemId, key.version)!.examples.length,
        atlantik750ReferenceExamples.length,
      );
    });
  });
}
