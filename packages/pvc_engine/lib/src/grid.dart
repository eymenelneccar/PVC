import 'calculation.dart';
import 'formula.dart';
import 'formula_calculation.dart';
import 'models.dart';
import 'system_definition.dart';
import 'system_formulas.dart';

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
    this.formulaTrace,
  });

  final int measuredWidthMm;
  final int measuredHeightMm;
  final int windowQuantity;
  final SystemReference system;
  final List<GridCellResult> cells;
  final List<CutPiece> pieces;
  final List<GlassPane> glass;
  final Set<UncalculatedMaterial> notCalculated;

  /// Which targets used which authored formula, and every rounding; null
  /// when calculated without a [FormulaSet] (fixed numbers only).
  final FormulaTrace? formulaTrace;

  bool get isSystemApproved => system.approval == FormulaApproval.approved;

  /// False while any formula of the set is not catalogue or workshop
  /// verified, whatever the system's approval.
  bool get isProductionApproved =>
      isSystemApproved &&
      notCalculated.isEmpty &&
      (formulaTrace?.allFormulasVerified ?? true);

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
///
/// Without [formulas] every size comes from the system's fixed numbers and
/// the result has no [GridWindowCalculation.formulaTrace]. With [formulas]
/// (plan W1.4) each target the set covers is computed by its formula, with
/// the deductions of [system] as variables, rounded by the formula's own
/// policy; the other targets keep the fixed numbers. A formula that fails or
/// gives an impossible size throws [FormulaRejection].
GridWindowCalculation calculateGridWindow(
  GridWindowDesign design,
  SystemDefinition system, {
  FormulaSet? formulas,
}) {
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
  final rules = _Rules(system, formulas);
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
      rules.cut(finished, weldedEnds, role, axis),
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
    final length = rules.mullion(
      design.heightMm,
      f,
      f,
      'vertical mullion',
      'القاطع العمودي',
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
      final length = rules.mullion(
        column.widthMm,
        left,
        right,
        'column $ci transom',
        'القاطع الأفقي في العمود ${ci + 1}',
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
      final whereAr = 'العمود ${ci + 1}، الصف ${ri + 1}';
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

        final gw = rules.fixedGlass(
          column.widthMm,
          fixedDeduction(left),
          fixedDeduction(right),
          '$where fixed glass width',
          '$whereAr: عرض الزجاج الثابت',
        );
        final gh = rules.fixedGlass(
          row.heightMm,
          fixedDeduction(top),
          fixedDeduction(bottom),
          '$where fixed glass height',
          '$whereAr: ارتفاع الزجاج الثابت',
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
        final sw = rules.sash(
          column.widthMm,
          left,
          right,
          '$where sash width',
          '$whereAr: عرض الضلفة',
        );
        final sh = rules.sash(
          row.heightMm,
          top,
          bottom,
          '$where sash height',
          '$whereAr: ارتفاع الضلفة',
        );
        final sashAngle = system.sashCornerAngle.degrees;
        addPiece(PieceRole.sash, PieceAxis.horizontal, sw, sashAngle, 2);
        addPiece(PieceRole.sash, PieceAxis.vertical, sh, sashAngle, 2);
        final gw = rules.sashGlass(
          sw,
          '$where sash glass width',
          '$whereAr: عرض زجاج الضلفة',
        );
        final gh = rules.sashGlass(
          sh,
          '$where sash glass height',
          '$whereAr: ارتفاع زجاج الضلفة',
        );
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
    formulaTrace: rules.trace(),
  );
}

/// Computes each target either with the system's fixed numbers (exactly the
/// code used before formulas existed) or with the set's formula.
final class _Rules {
  _Rules(this.system, this.formulas);

  final SystemDefinition system;
  final FormulaSet? formulas;
  final _evaluations = <FormulaTarget, int>{};
  final _roundings = <FormulaRounding>[];
  final _roundingKeys = <String>{};

  SystemFormula? _formula(FormulaTarget target) {
    final set = formulas;
    if (set == null) return null;
    _evaluations.update(target, (v) => v + 1, ifAbsent: () => 1);
    return set[target];
  }

  int sash(
    int span,
    BoundaryKind start,
    BoundaryKind end,
    String location,
    String locationAr,
  ) {
    final f = _formula(FormulaTarget.sashSpan);
    if (f == null) {
      return sashFinishedSpan(system, spanMm: span, start: start, end: end);
    }
    final mm = _evaluate(
      f,
      {
        'span': span,
        'deductStart': system.sashDeduction(start),
        'deductEnd': system.sashDeduction(end),
      },
      location,
      locationAr,
    );
    return _atMost(f, mm, span, location, locationAr);
  }

  int mullion(
    int span,
    BoundaryKind start,
    BoundaryKind end,
    String location,
    String locationAr,
  ) {
    final f = _formula(FormulaTarget.mullionLength);
    if (f == null) {
      return mullionFinishedLength(
        system,
        spanMm: span,
        start: start,
        end: end,
      );
    }
    final mm = _evaluate(
      f,
      {
        'span': span,
        'deductStart': system.mullionDeduction(start),
        'deductEnd': system.mullionDeduction(end),
      },
      location,
      locationAr,
    );
    return _atMost(f, mm, span, location, locationAr);
  }

  int fixedGlass(
    int span,
    int deductStart,
    int deductEnd,
    String location,
    String locationAr,
  ) {
    final f = _formula(FormulaTarget.fixedGlass);
    if (f == null) return _positive(span - deductStart - deductEnd, location);
    final mm = _evaluate(
      f,
      {'span': span, 'deductStart': deductStart, 'deductEnd': deductEnd},
      location,
      locationAr,
    );
    return _atMost(f, mm, span, location, locationAr);
  }

  int sashGlass(int sash, String location, String locationAr) {
    final f = _formula(FormulaTarget.sashGlass);
    final g = system.sashGlassDeductionPerSide.mm;
    if (f == null) return _positive(sash - 2 * g, location);
    final mm = _evaluate(
      f,
      {'sash': sash, 'glassDeduction': g},
      location,
      locationAr,
    );
    return _atMost(f, mm, sash, location, locationAr);
  }

  int cut(int finished, int weldedEnds, PieceRole role, PieceAxis axis) {
    final f = _formula(FormulaTarget.cutLength);
    final weld = system.weldAllowancePerWeldedEnd.mm;
    if (f == null) return finished + weld * weldedEnds;
    final location = 'cut ${role.name} ${axis.name} $finished mm';
    final locationAr =
        'قص ${_roleAr(role)} ${axis == PieceAxis.horizontal ? 'أفقي' : 'عمودي'}'
        ' بطول $finished مم';
    final mm = _evaluate(
      f,
      {'finished': finished, 'weld': weld, 'weldedEnds': weldedEnds},
      location,
      locationAr,
    );
    if (mm < finished) {
      throw FormulaRejection(
        kind: FormulaRejectionKind.shorterThanFinished,
        target: f.target,
        formulaId: f.id,
        formulaVersion: f.formula.formulaVersion,
        location: location,
        locationAr: locationAr,
        resultMm: mm,
        limitMm: finished,
      );
    }
    return mm;
  }

  /// Evaluates with the formula's declared rounding; records roundings;
  /// refuses errors and non-positive results.
  int _evaluate(
    SystemFormula f,
    Map<String, Object> values,
    String location,
    String locationAr,
  ) {
    FormulaRejection reject(
      FormulaRejectionKind kind, {
      FormulaException? error,
      int? mm,
    }) => FormulaRejection(
      kind: kind,
      target: f.target,
      formulaId: f.id,
      formulaVersion: f.formula.formulaVersion,
      location: location,
      locationAr: locationAr,
      formulaError: error,
      resultMm: mm,
    );

    final MillimetreResult r;
    try {
      r = f.compiled.evaluateMillimetres(values, policy: f.formula.rounding);
    } on FormulaException catch (e) {
      throw reject(FormulaRejectionKind.formulaError, error: e);
    }
    if (r.mm <= 0) throw reject(FormulaRejectionKind.notPositive, mm: r.mm);
    if (r.rounded &&
        _roundingKeys.add('${f.target.name}|$location|${r.exactValue}')) {
      _roundings.add(
        FormulaRounding(
          target: f.target,
          formulaId: f.id,
          location: location,
          locationAr: locationAr,
          exactMm: r.exactValue,
          mm: r.mm,
          policy: f.formula.rounding,
        ),
      );
    }
    return r.mm;
  }

  int _atMost(
    SystemFormula f,
    int mm,
    int limit,
    String location,
    String locationAr,
  ) {
    if (mm > limit) {
      throw FormulaRejection(
        kind: FormulaRejectionKind.exceedsLimit,
        target: f.target,
        formulaId: f.id,
        formulaVersion: f.formula.formulaVersion,
        location: location,
        locationAr: locationAr,
        resultMm: mm,
        limitMm: limit,
      );
    }
    return mm;
  }

  FormulaTrace? trace() {
    final set = formulas;
    if (set == null) return null;
    return FormulaTrace(
      targets: [
        for (final t in calculationFormulaTargets)
          FormulaTargetTrace(
            target: t,
            formula: set[t]?.formula,
            evaluations: _evaluations[t] ?? 0,
          ),
      ],
      roundings: _roundings,
    );
  }
}

String _roleAr(PieceRole r) => switch (r) {
  PieceRole.frame => 'حلق',
  PieceRole.sash => 'ضلفة',
  PieceRole.mullion => 'قاطع',
};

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
