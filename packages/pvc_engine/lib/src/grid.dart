import 'calculation.dart';
import 'models.dart';
import 'system_definition.dart';

/// One cell in a column, top to bottom. [heightMm] is measured between frame
/// outer edges and/or transom centre lines.
final class GridRow {
  GridRow({required this.heightMm, required this.opening}) {
    if (heightMm <= 0) {
      throw ArgumentError.value(heightMm, 'heightMm', 'Must be positive.');
    }
  }

  final int heightMm;
  final OpeningMode opening;
}

/// One column, left to right in the drawing. [widthMm] is measured between
/// frame outer edges and/or mullion centre lines.
final class GridColumn {
  GridColumn({required this.widthMm, required List<GridRow> rows})
    : rows = List.unmodifiable(rows) {
    if (widthMm <= 0) {
      throw ArgumentError.value(widthMm, 'widthMm', 'Must be positive.');
    }
    if (rows.isEmpty) {
      throw ArgumentError('A column needs at least one row.');
    }
  }

  final int widthMm;
  final List<GridRow> rows;
}

/// A rectangular window split into columns by full-height mullions; each
/// column may be split into rows by transoms running between its sides.
///
/// Column widths must sum to [widthMm] and each column's row heights to
/// [heightMm]. Nothing is scaled or rounded to make the sums fit.
final class GridWindowDesign {
  GridWindowDesign({
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
    required this.system,
    required List<GridColumn> columns,
  }) : columns = List.unmodifiable(columns) {
    if (widthMm <= 0 || heightMm <= 0) {
      throw ArgumentError('Window dimensions must be positive millimetres.');
    }
    if (quantity <= 0) {
      throw ArgumentError.value(quantity, 'quantity', 'Must be positive.');
    }
    if (columns.isEmpty) {
      throw ArgumentError('A grid needs at least one column.');
    }
    final widthSum = columns.fold(0, (s, c) => s + c.widthMm);
    if (widthSum != widthMm) {
      throw ArgumentError(
        'Column widths sum to $widthSum mm, outer width is $widthMm mm.',
      );
    }
    for (final (i, column) in columns.indexed) {
      final heightSum = column.rows.fold(0, (s, r) => s + r.heightMm);
      if (heightSum != heightMm) {
        throw ArgumentError(
          'Column $i row heights sum to $heightSum mm, outer height is '
          '$heightMm mm.',
        );
      }
    }
  }

  /// The single-cell grid equivalent to a simple [WindowDesign].
  factory GridWindowDesign.single(WindowDesign design) => GridWindowDesign(
    widthMm: design.widthMm,
    heightMm: design.heightMm,
    quantity: design.quantity,
    system: design.system,
    columns: [
      GridColumn(
        widthMm: design.widthMm,
        rows: [GridRow(heightMm: design.heightMm, opening: design.opening)],
      ),
    ],
  );

  final int widthMm;
  final int heightMm;
  final int quantity;
  final SystemReference system;
  final List<GridColumn> columns;
}

/// Calculated dimensions of one cell, for drawing and checking.
final class GridCellResult {
  const GridCellResult({
    required this.column,
    required this.row,
    required this.opening,
    required this.spanWidthMm,
    required this.spanHeightMm,
    required this.sashWidthMm,
    required this.sashHeightMm,
    required this.glassWidthMm,
    required this.glassHeightMm,
  });

  final int column;
  final int row;
  final OpeningMode opening;

  /// Measured span (to frame outer edge / mullion centre line).
  final int spanWidthMm;
  final int spanHeightMm;

  /// Finished sash size; `null` for fixed cells.
  final int? sashWidthMm;
  final int? sashHeightMm;
  final int glassWidthMm;
  final int glassHeightMm;
}

/// Result of a grid calculation. Pieces and glass are grouped and ordered
/// deterministically (role, axis, then longest first).
final class GridWindowCalculation {
  const GridWindowCalculation({
    required this.measuredWidthMm,
    required this.measuredHeightMm,
    required this.windowQuantity,
    required this.system,
    required this.cells,
    required this.pieces,
    required this.glass,
    required this.notCalculated,
  });

  final int measuredWidthMm;
  final int measuredHeightMm;
  final int windowQuantity;
  final SystemReference system;
  final List<GridCellResult> cells;
  final List<CutPiece> pieces;
  final List<GlassPane> glass;
  final Set<UncalculatedMaterial> notCalculated;

  bool get isSystemApproved => system.approval == FormulaApproval.approved;
  bool get isProductionApproved => isSystemApproved && notCalculated.isEmpty;

  Map<PieceRole, int> get profileCutLengthMmByRole {
    final totals = <PieceRole, int>{};
    for (final p in pieces) {
      totals.update(
        p.role,
        (v) => v + p.totalCutLengthMm,
        ifAbsent: () => p.totalCutLengthMm,
      );
    }
    return Map.unmodifiable(totals);
  }

  int get totalGlassAreaMm2 => glass.fold(0, (s, g) => s + g.totalAreaMm2);
  int get totalGlassPanes => glass.fold(0, (s, g) => s + g.totalQuantity);
}

/// Calculates a [GridWindowDesign].
///
/// Frame and sash corners must be 45-degree mitres; mullions and transoms must
/// be 90-degree butt cuts. Throws [EngineRejection] otherwise, or when a cell's
/// opening or a needed fixed-glass formula is not supported.
GridWindowCalculation calculateGridWindow(
  GridWindowDesign design,
  SystemDefinition system,
) {
  final ref = system.reference;
  if (design.system.id != ref.id ||
      design.system.version != ref.version ||
      design.system.approval != ref.approval) {
    throw EngineRejection(
      RejectionReason.systemMismatch,
      'Design uses ${design.system.id}@${design.system.version} '
      '(${design.system.approval.name}) but system ${ref.id}@${ref.version} '
      '(${ref.approval.name}) was supplied.',
    );
  }

  final cols = design.columns;
  final hasSash = cols.any(
    (c) => c.rows.any((r) => r.opening != OpeningMode.fixed),
  );
  final hasMullions = cols.length > 1 || cols.any((c) => c.rows.length > 1);
  for (final (ci, column) in cols.indexed) {
    for (final (ri, row) in column.rows.indexed) {
      if (!system.supportedOpenings.contains(row.opening)) {
        throw EngineRejection(
          RejectionReason.unsupportedOpening,
          'Cell ($ci, $ri): ${row.opening.name} is not supported by '
          '${ref.id}@${ref.version}.',
        );
      }
    }
  }
  if (system.frameCornerAngle.degrees != 45 ||
      (hasSash && system.sashCornerAngle.degrees != 45) ||
      (hasMullions && system.mullionEndAngle.degrees != 90)) {
    throw const EngineRejection(
      RejectionReason.unsupportedGeometry,
      'Grid calculation needs 45-degree frame/sash mitres and 90-degree '
      'mullion butt cuts.',
    );
  }

  final n = design.quantity;
  final weld = system.weldAllowancePerWeldedEnd.mm;
  final pieceCounts = <_PieceKey, int>{};
  final glassCounts = <_GlassKey, int>{};
  final cells = <GridCellResult>[];

  void addPiece(
    PieceRole role,
    PieceAxis axis,
    int finished,
    int angle,
    int k,
  ) {
    final weldedEnds = angle == 90 ? 0 : 2;
    final key = _PieceKey(
      role,
      axis,
      finished,
      finished + weld * weldedEnds,
      angle,
    );
    pieceCounts.update(key, (v) => v + k, ifAbsent: () => k);
  }

  void addGlass(GlassLocation location, int w, int h) {
    final key = _GlassKey(location, w, h);
    glassCounts.update(key, (v) => v + 1, ifAbsent: () => 1);
  }

  const f = BoundaryKind.frame;
  const m = BoundaryKind.mullion;
  final frameAngle = system.frameCornerAngle.degrees;
  addPiece(
    PieceRole.frame,
    PieceAxis.horizontal,
    design.widthMm,
    frameAngle,
    2,
  );
  addPiece(PieceRole.frame, PieceAxis.vertical, design.heightMm, frameAngle, 2);

  final mullionAngle = system.mullionEndAngle.degrees;
  if (cols.length > 1) {
    final length = mullionFinishedLength(
      system,
      spanMm: design.heightMm,
      start: f,
      end: f,
    );
    addPiece(
      PieceRole.mullion,
      PieceAxis.vertical,
      length,
      mullionAngle,
      cols.length - 1,
    );
  }

  for (final (ci, column) in cols.indexed) {
    final left = ci == 0 ? f : m;
    final right = ci == cols.length - 1 ? f : m;
    final rows = column.rows;
    if (rows.length > 1) {
      final length = mullionFinishedLength(
        system,
        spanMm: column.widthMm,
        start: left,
        end: right,
      );
      addPiece(
        PieceRole.mullion,
        PieceAxis.horizontal,
        length,
        mullionAngle,
        rows.length - 1,
      );
    }
    for (final (ri, row) in rows.indexed) {
      final top = ri == 0 ? f : m;
      final bottom = ri == rows.length - 1 ? f : m;
      final where = 'cell ($ci, $ri)';
      if (row.opening == OpeningMode.fixed) {
        int fixedDeduction(BoundaryKind b) {
          final d = b == f
              ? system.fixedGlassDeductionAtFrame
              : system.fixedGlassDeductionAtMullion;
          if (d == null) {
            throw EngineRejection(
              RejectionReason.unsupportedOpening,
              '$where: no fixed-glass deduction at ${b.name} for '
              '${ref.id}@${ref.version}.',
            );
          }
          return d.mm;
        }

        final gw = _positive(
          column.widthMm - fixedDeduction(left) - fixedDeduction(right),
          '$where fixed glass width',
        );
        final gh = _positive(
          row.heightMm - fixedDeduction(top) - fixedDeduction(bottom),
          '$where fixed glass height',
        );
        addGlass(GlassLocation.fixed, gw, gh);
        cells.add(
          GridCellResult(
            column: ci,
            row: ri,
            opening: row.opening,
            spanWidthMm: column.widthMm,
            spanHeightMm: row.heightMm,
            sashWidthMm: null,
            sashHeightMm: null,
            glassWidthMm: gw,
            glassHeightMm: gh,
          ),
        );
      } else {
        final sw = sashFinishedSpan(
          system,
          spanMm: column.widthMm,
          start: left,
          end: right,
        );
        final sh = sashFinishedSpan(
          system,
          spanMm: row.heightMm,
          start: top,
          end: bottom,
        );
        final sashAngle = system.sashCornerAngle.degrees;
        addPiece(PieceRole.sash, PieceAxis.horizontal, sw, sashAngle, 2);
        addPiece(PieceRole.sash, PieceAxis.vertical, sh, sashAngle, 2);
        final g = system.sashGlassDeductionPerSide.mm;
        final gw = _positive(sw - 2 * g, '$where sash glass width');
        final gh = _positive(sh - 2 * g, '$where sash glass height');
        addGlass(GlassLocation.sash, gw, gh);
        cells.add(
          GridCellResult(
            column: ci,
            row: ri,
            opening: row.opening,
            spanWidthMm: column.widthMm,
            spanHeightMm: row.heightMm,
            sashWidthMm: sw,
            sashHeightMm: sh,
            glassWidthMm: gw,
            glassHeightMm: gh,
          ),
        );
      }
    }
  }

  final pieceKeys = pieceCounts.keys.toList()
    ..sort((a, b) {
      final byRole = a.role.index.compareTo(b.role.index);
      if (byRole != 0) return byRole;
      final byAxis = a.axis.index.compareTo(b.axis.index);
      if (byAxis != 0) return byAxis;
      return b.finished.compareTo(a.finished);
    });
  final glassKeys = glassCounts.keys.toList()
    ..sort((a, b) {
      final byLocation = a.location.index.compareTo(b.location.index);
      if (byLocation != 0) return byLocation;
      final byWidth = b.width.compareTo(a.width);
      if (byWidth != 0) return byWidth;
      return b.height.compareTo(a.height);
    });

  return GridWindowCalculation(
    measuredWidthMm: design.widthMm,
    measuredHeightMm: design.heightMm,
    windowQuantity: n,
    system: ref,
    cells: List.unmodifiable(cells),
    pieces: List.unmodifiable([
      for (final k in pieceKeys)
        CutPiece(
          role: k.role,
          axis: k.axis,
          finishedLengthMm: k.finished,
          cutLengthMm: k.cut,
          startAngleDegrees: k.angle,
          endAngleDegrees: k.angle,
          quantityPerWindow: pieceCounts[k]!,
          totalQuantity: pieceCounts[k]! * n,
        ),
    ]),
    glass: List.unmodifiable([
      for (final k in glassKeys)
        GlassPane(
          location: k.location,
          widthMm: k.width,
          heightMm: k.height,
          quantityPerWindow: glassCounts[k]!,
          totalQuantity: glassCounts[k]! * n,
        ),
    ]),
    notCalculated: Set.unmodifiable(UncalculatedMaterial.values.toSet()),
  );
}

int _positive(int value, String what) {
  if (value <= 0) {
    throw EngineRejection(
      RejectionReason.tooSmall,
      '$what is $value mm after deductions.',
    );
  }
  return value;
}

final class _PieceKey {
  const _PieceKey(this.role, this.axis, this.finished, this.cut, this.angle);
  final PieceRole role;
  final PieceAxis axis;
  final int finished;
  final int cut;
  final int angle;

  @override
  bool operator ==(Object other) =>
      other is _PieceKey &&
      other.role == role &&
      other.axis == axis &&
      other.finished == finished &&
      other.cut == cut &&
      other.angle == angle;

  @override
  int get hashCode => Object.hash(role, axis, finished, cut, angle);
}

final class _GlassKey {
  const _GlassKey(this.location, this.width, this.height);
  final GlassLocation location;
  final int width;
  final int height;

  @override
  bool operator ==(Object other) =>
      other is _GlassKey &&
      other.location == location &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(location, width, height);
}
