import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

const _p = Provenance(source: 'unit test', evidence: EvidenceLevel.assumption);

SystemDefinition _testSystem({int? fixedAtMullion = 20, int weld = 3}) =>
    SystemDefinition(
      reference: const SystemReference(
        id: 'grid-test',
        companyName: 'Test',
        systemName: 'Test',
        version: '1',
        approval: FormulaApproval.experimental,
      ),
      supportedOpenings: OpeningMode.values.toSet(),
      frameCornerAngle: SourcedAngle(45, _p),
      sashCornerAngle: SourcedAngle(45, _p),
      mullionEndAngle: SourcedAngle(90, _p),
      sashDeductionAtFrame: SourcedMm(34, _p),
      sashDeductionAtMullion: SourcedMm(13, _p),
      mullionDeductionAtFrame: SourcedMm(39, _p),
      mullionDeductionAtMullion: SourcedMm(18, _p),
      sashGlassDeductionPerSide: SourcedMm(65, _p),
      fixedGlassDeductionAtFrame: SourcedMm(40, _p),
      fixedGlassDeductionAtMullion: fixedAtMullion == null
          ? null
          : SourcedMm(fixedAtMullion, _p),
      weldAllowancePerWeldedEnd: SourcedMm(weld, _p),
    );

GridRow _r(int h, [OpeningMode o = OpeningMode.hingedRight]) =>
    GridRow(heightMm: h, opening: o);

GridColumn _c(int w, List<GridRow> rows) => GridColumn(widthMm: w, rows: rows);

GridWindowDesign _grid(
  SystemDefinition s,
  int w,
  int h,
  List<GridColumn> columns, {
  int quantity = 1,
}) => GridWindowDesign(
  widthMm: w,
  heightMm: h,
  quantity: quantity,
  system: s.reference,
  columns: columns,
);

List<CutPiece> _of(GridWindowCalculation c, PieceRole role, PieceAxis axis) =>
    c.pieces.where((p) => p.role == role && p.axis == axis).toList();

GridCellResult _cell(GridWindowCalculation c, int col, int row) =>
    c.cells.singleWhere((x) => x.column == col && x.row == row);

Matcher _rejected(RejectionReason reason) =>
    throwsA(isA<EngineRejection>().having((e) => e.reason, 'reason', reason));

void main() {
  final atlantik = experimentalAtlantik750;

  group('Atlantik 750 golden examples inside grids (PDF p.12)', () {
    test('two 750 sashes: mullion 1422, sash width 703', () {
      final c = calculateGridWindow(
        _grid(atlantik, 1500, 1500, [
          _c(750, [_r(1500, OpeningMode.hingedLeft)]),
          _c(750, [_r(1500)]),
        ]),
        atlantik,
      );
      final mullion = _of(c, PieceRole.mullion, PieceAxis.vertical).single;
      expect(mullion.finishedLengthMm, 1422);
      expect(mullion.cutLengthMm, 1422);
      expect((mullion.startAngleDegrees, mullion.endAngleDegrees), (90, 90));
      expect(mullion.quantityPerWindow, 1);
      expect(_cell(c, 0, 0).sashWidthMm, 703);
      expect(_cell(c, 1, 0).sashWidthMm, 703);
      expect(_cell(c, 0, 0).sashHeightMm, 1500 - 68);
      final sashH = _of(c, PieceRole.sash, PieceAxis.horizontal).single;
      expect((sashH.finishedLengthMm, sashH.quantityPerWindow), (703, 4));
    });

    test('transom 750 between frame and mullion: 693', () {
      final c = calculateGridWindow(
        _grid(atlantik, 1500, 1500, [
          _c(750, [_r(500, OpeningMode.tilt), _r(1000)]),
          _c(750, [_r(1500)]),
        ]),
        atlantik,
      );
      final transom = _of(c, PieceRole.mullion, PieceAxis.horizontal).single;
      expect(transom.finishedLengthMm, 693);
      expect(_cell(c, 0, 0).sashHeightMm, 500 - 34 - 13);
      expect(_cell(c, 0, 1).sashHeightMm, 1000 - 13 - 34);
    });

    test('1100 x 450 sash between mullions: 1074 x 403, glass 944 x 273', () {
      final c = calculateGridWindow(
        _grid(atlantik, 1700, 1450, [
          _c(300, [_r(1450, OpeningMode.hingedLeft)]),
          _c(1100, [_r(450, OpeningMode.tilt), _r(1000)]),
          _c(300, [_r(1450)]),
        ]),
        atlantik,
      );
      final top = _cell(c, 1, 0);
      expect((top.sashWidthMm, top.sashHeightMm), (1074, 403));
      expect((top.glassWidthMm, top.glassHeightMm), (944, 273));
      // Transom between two mullions: 1100 - 18 - 18 = 1064 (PDF example).
      final transom = _of(c, PieceRole.mullion, PieceAxis.horizontal).single;
      expect(transom.finishedLengthMm, 1064);
      final mullions = _of(c, PieceRole.mullion, PieceAxis.vertical).single;
      expect(
        (mullions.finishedLengthMm, mullions.quantityPerWindow),
        (1450 - 78, 2),
      );
      expect(_cell(c, 0, 0).sashWidthMm, 300 - 34 - 13);
    });

    test('fixed cell is rejected: no fixed-glass formula for Atlantik', () {
      expect(
        () => calculateGridWindow(
          _grid(atlantik, 1500, 1500, [
            _c(750, [_r(1500, OpeningMode.fixed)]),
            _c(750, [_r(1500)]),
          ]),
          atlantik,
        ),
        _rejected(RejectionReason.unsupportedOpening),
      );
    });
  });

  group('fixed cells (test-only formulas)', () {
    test('fixed glass uses frame and mullion deductions per side', () {
      final s = _testSystem(fixedAtMullion: 20);
      final c = calculateGridWindow(
        _grid(s, 1500, 1500, [
          _c(1000, [_r(1500, OpeningMode.fixed)]),
          _c(500, [_r(1500)]),
        ]),
        s,
      );
      final fixed = _cell(c, 0, 0);
      expect(fixed.sashWidthMm, isNull);
      expect((fixed.glassWidthMm, fixed.glassHeightMm), (1000 - 40 - 20, 1420));
    });

    test(
      'missing fixed-at-mullion formula rejects only cells that need it',
      () {
        final s = _testSystem(fixedAtMullion: null);
        expect(
          () => calculateGridWindow(
            _grid(s, 1500, 1500, [
              _c(1000, [_r(1500, OpeningMode.fixed)]),
              _c(500, [_r(1500)]),
            ]),
            s,
          ),
          _rejected(RejectionReason.unsupportedOpening),
        );
        final single = calculateGridWindow(
          _grid(s, 1000, 1000, [
            _c(1000, [_r(1000, OpeningMode.fixed)]),
          ]),
          s,
        );
        expect(single.glass.single.widthMm, 920);
      },
    );
  });

  group('invariants', () {
    final s = _testSystem(weld: 3);

    String summary(List<CutPiece> pieces, List<GlassPane> glass) {
      final lines = [
        for (final p in pieces)
          '${p.role.name}/${p.axis.name}/${p.finishedLengthMm}/'
              '${p.cutLengthMm}/${p.startAngleDegrees}/${p.endAngleDegrees}/'
              '${p.quantityPerWindow}/${p.totalQuantity}',
        for (final g in glass)
          '${g.location.name}/${g.widthMm}x${g.heightMm}/${g.totalQuantity}',
      ]..sort();
      return lines.join('\n');
    }

    for (final opening in OpeningMode.values) {
      test(
        '1 x 1 grid equals calculateRectangularWindow (${opening.name})',
        () {
          final design = WindowDesign(
            widthMm: 1234,
            heightMm: 987,
            quantity: 3,
            opening: opening,
            system: s.reference,
          );
          final rect = calculateRectangularWindow(design, s);
          final grid = calculateGridWindow(GridWindowDesign.single(design), s);
          expect(
            summary(grid.pieces, grid.glass),
            summary(rect.pieces, rect.glass),
          );
          expect(grid.totalGlassAreaMm2, rect.totalGlassAreaMm2);
        },
      );
    }

    test('identical pieces are grouped; totals match quantity', () {
      final c = calculateGridWindow(
        _grid(s, 2400, 1500, [
          _c(800, [_r(1500)]),
          _c(800, [_r(1500, OpeningMode.fixed)]),
          _c(800, [_r(1500, OpeningMode.hingedLeft)]),
        ], quantity: 5),
        s,
      );
      final sashV = _of(c, PieceRole.sash, PieceAxis.vertical).single;
      expect(sashV.quantityPerWindow, 4);
      expect(sashV.totalQuantity, 20);
      // Outer sashes: frame + mullion sides; middle cell is fixed.
      expect(
        _of(c, PieceRole.sash, PieceAxis.horizontal).single.finishedLengthMm,
        800 - 34 - 13,
      );
      expect(c.totalGlassPanes, 15);
      for (final p in c.pieces) {
        expect(p.totalQuantity, p.quantityPerWindow * 5);
        expect(
          p.cutLengthMm - p.finishedLengthMm,
          p.startAngleDegrees == 90 ? 0 : 6,
        );
      }
      final sum = c.profileCutLengthMmByRole.values.reduce((a, b) => a + b);
      expect(sum, c.pieces.fold(0, (t, p) => t + p.totalCutLengthMm));
    });

    test('output order is deterministic', () {
      String run() {
        final c = calculateGridWindow(
          _grid(s, 1800, 1400, [
            _c(600, [_r(400, OpeningMode.fixed), _r(1000)]),
            _c(1200, [_r(1400, OpeningMode.tilt)]),
          ]),
          s,
        );
        return [
          for (final p in c.pieces) '${p.role.name}${p.finishedLengthMm}',
          for (final g in c.glass) '${g.widthMm}x${g.heightMm}',
        ].join(',');
      }

      expect(run(), run());
      expect(run().split(',').first, startsWith('frame'));
    });
  });

  group('rejections', () {
    final s = _testSystem();

    test('splits must sum exactly to outer size', () {
      expect(
        () => _grid(s, 1500, 1500, [
          _c(700, [_r(1500)]),
          _c(750, [_r(1500)]),
        ]),
        throwsArgumentError,
      );
      expect(
        () => _grid(s, 1500, 1500, [
          _c(1500, [_r(700), _r(700)]),
        ]),
        throwsArgumentError,
      );
    });

    test('empty or non-positive splits are refused', () {
      expect(() => _grid(s, 1500, 1500, []), throwsArgumentError);
      expect(() => _c(1500, []), throwsArgumentError);
      expect(() => _c(0, [_r(10)]), throwsArgumentError);
      expect(() => _r(0), throwsArgumentError);
      expect(
        () => _grid(s, 1500, 1500, [
          _c(1500, [_r(1500)]),
        ], quantity: 0),
        throwsArgumentError,
      );
    });

    test('cell too small for its sash glass', () {
      expect(
        () => calculateGridWindow(
          _grid(s, 1500, 1500, [
            _c(150, [_r(1500)]),
            _c(1350, [_r(1500)]),
          ]),
          s,
        ),
        _rejected(RejectionReason.tooSmall),
      );
    });

    test('design for another system is rejected', () {
      expect(
        () => calculateGridWindow(
          _grid(atlantik, 1000, 1000, [
            _c(1000, [_r(1000)]),
          ]),
          s,
        ),
        _rejected(RejectionReason.systemMismatch),
      );
    });

    test('non-butt mullion ends are rejected as unsupported geometry', () {
      final angled = SystemDefinition(
        reference: s.reference,
        supportedOpenings: s.supportedOpenings,
        frameCornerAngle: s.frameCornerAngle,
        sashCornerAngle: s.sashCornerAngle,
        mullionEndAngle: SourcedAngle(45, _p),
        sashDeductionAtFrame: s.sashDeductionAtFrame,
        sashDeductionAtMullion: s.sashDeductionAtMullion,
        mullionDeductionAtFrame: s.mullionDeductionAtFrame,
        mullionDeductionAtMullion: s.mullionDeductionAtMullion,
        sashGlassDeductionPerSide: s.sashGlassDeductionPerSide,
        fixedGlassDeductionAtFrame: s.fixedGlassDeductionAtFrame,
        fixedGlassDeductionAtMullion: s.fixedGlassDeductionAtMullion,
        weldAllowancePerWeldedEnd: s.weldAllowancePerWeldedEnd,
      );
      expect(
        () => calculateGridWindow(
          _grid(angled, 1500, 1500, [
            _c(750, [_r(1500)]),
            _c(750, [_r(1500)]),
          ]),
          angled,
        ),
        _rejected(RejectionReason.unsupportedGeometry),
      );
    });
  });
}
