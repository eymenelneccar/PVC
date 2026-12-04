import 'models.dart';
import 'system_definition.dart';

/// Why the engine refused to produce manufacturing output.
enum RejectionReason {
  /// The design references a different system id/version than supplied.
  systemMismatch,

  /// The opening mode is not supported by this system's formula set.
  unsupportedOpening,

  /// Corner join geometry is not implemented by the rectangular calculator.
  unsupportedGeometry,

  /// Deductions leave no positive piece or glass dimension.
  tooSmall,
}

/// Thrown instead of silently producing unsupported manufacturing dimensions.
final class EngineRejection implements Exception {
  const EngineRejection(this.reason, this.message);

  final RejectionReason reason;
  final String message;

  @override
  String toString() => 'EngineRejection(${reason.name}): $message';
}

enum PieceRole { frame, sash, mullion }

/// Orientation of a piece in the finished window.
enum PieceAxis { horizontal, vertical }

/// One group of identical profile pieces.
///
/// [finishedLengthMm] is the length after welding/assembly.
/// [cutLengthMm] is what the saw cuts: finished + weld allowance per mitred end.
final class CutPiece {
  const CutPiece({
    required this.role,
    required this.axis,
    required this.finishedLengthMm,
    required this.cutLengthMm,
    required this.startAngleDegrees,
    required this.endAngleDegrees,
    required this.quantityPerWindow,
    required this.totalQuantity,
  });

  final PieceRole role;
  final PieceAxis axis;
  final int finishedLengthMm;
  final int cutLengthMm;
  final int startAngleDegrees;
  final int endAngleDegrees;
  final int quantityPerWindow;
  final int totalQuantity;

  int get totalCutLengthMm => cutLengthMm * totalQuantity;
}

enum GlassLocation { fixed, sash }

/// One group of identical glass panes (finished pane size, not the opening).
final class GlassPane {
  const GlassPane({
    required this.location,
    required this.widthMm,
    required this.heightMm,
    required this.quantityPerWindow,
    required this.totalQuantity,
  });

  final GlassLocation location;
  final int widthMm;
  final int heightMm;
  final int quantityPerWindow;
  final int totalQuantity;

  /// Exact area in square millimetres (integer, no rounding).
  int get areaMm2PerPane => widthMm * heightMm;
  int get totalAreaMm2 => areaMm2PerPane * totalQuantity;
}

/// Material that the engine intentionally does not calculate yet.
enum UncalculatedMaterial {
  steelReinforcement,
  glazingBead,
  gasket,
  hardware,
  drainageAndAccessories,
}

/// Result of a rectangular-window calculation.
///
/// Measured dimensions are the customer's outer frame size. Cut dimensions
/// live in [pieces]. Never present this as production-ready unless
/// [isProductionApproved] is true.
final class WindowCalculation {
  const WindowCalculation({
    required this.measuredWidthMm,
    required this.measuredHeightMm,
    required this.windowQuantity,
    required this.opening,
    required this.system,
    required this.pieces,
    required this.glass,
    required this.notCalculated,
  });

  final int measuredWidthMm;
  final int measuredHeightMm;
  final int windowQuantity;
  final OpeningMode opening;
  final SystemReference system;
  final List<CutPiece> pieces;
  final List<GlassPane> glass;
  final Set<UncalculatedMaterial> notCalculated;

  /// Approval of the formula system does not make a partial BOM complete.
  bool get isSystemApproved => system.approval == FormulaApproval.approved;

  bool get isProductionApproved => isSystemApproved && notCalculated.isEmpty;

  /// Total saw cut length per role, all windows, in millimetres.
  Map<PieceRole, int> get profileCutLengthMmByRole {
    final totals = <PieceRole, int>{};
    for (final piece in pieces) {
      totals.update(
        piece.role,
        (v) => v + piece.totalCutLengthMm,
        ifAbsent: () => piece.totalCutLengthMm,
      );
    }
    return Map.unmodifiable(totals);
  }

  int get totalGlassAreaMm2 =>
      glass.fold(0, (sum, pane) => sum + pane.totalAreaMm2);

  int get totalGlassPanes =>
      glass.fold(0, (sum, pane) => sum + pane.totalQuantity);
}

/// Finished sash dimension across one span bounded on each side.
///
/// Example (Atlantik 750 reference): 750 between frame and mullion
/// = 750 - 34 - 13 = 703.
int sashFinishedSpan(
  SystemDefinition system, {
  required int spanMm,
  required BoundaryKind start,
  required BoundaryKind end,
}) => _positive(
  spanMm - system.sashDeduction(start) - system.sashDeduction(end),
  'sash span $spanMm mm',
  spanMm,
);

/// Finished mullion length across one span bounded at each end.
///
/// Example (Atlantik 750 reference): 1500 between two frames
/// = 1500 - 39 - 39 = 1422.
int mullionFinishedLength(
  SystemDefinition system, {
  required int spanMm,
  required BoundaryKind start,
  required BoundaryKind end,
}) => _positive(
  spanMm - system.mullionDeduction(start) - system.mullionDeduction(end),
  'mullion span $spanMm mm',
  spanMm,
);

/// Calculates a rectangular window with no mullions: either a single fixed
/// glazed frame or a single sash (hinged left/right or tilt).
///
/// Throws [EngineRejection] for unsupported or impossible designs.
WindowCalculation calculateRectangularWindow(
  WindowDesign design,
  SystemDefinition system,
) {
  final ref = system.reference;
  if (design.system.id != ref.id || design.system.version != ref.version) {
    throw EngineRejection(
      RejectionReason.systemMismatch,
      'Design uses ${design.system.id}@${design.system.version} but system '
      '${ref.id}@${ref.version} was supplied.',
    );
  }
  if (design.system.approval != ref.approval) {
    throw EngineRejection(
      RejectionReason.systemMismatch,
      'Design approval state differs from the supplied system definition.',
    );
  }
  if (!system.supportedOpenings.contains(design.opening)) {
    throw EngineRejection(
      RejectionReason.unsupportedOpening,
      '${design.opening.name} is not supported by ${ref.id}@${ref.version}.',
    );
  }

  final w = design.widthMm;
  final h = design.heightMm;
  final n = design.quantity;
  final weld = system.weldAllowancePerWeldedEnd.mm;

  // This calculator models four full-span pieces meeting at 45-degree mitres.
  // Square/butt joints need different length rules; other angles need geometry.
  if (system.frameCornerAngle.degrees != 45 ||
      (design.opening != OpeningMode.fixed &&
          system.sashCornerAngle.degrees != 45)) {
    throw const EngineRejection(
      RejectionReason.unsupportedGeometry,
      'Only 45-degree frame and sash mitres are supported by this calculator.',
    );
  }

  CutPiece mitred(PieceRole role, PieceAxis axis, int finished, int angle) {
    final weldedEnds = angle == 90 ? 0 : 2;
    return CutPiece(
      role: role,
      axis: axis,
      finishedLengthMm: finished,
      cutLengthMm: finished + weld * weldedEnds,
      startAngleDegrees: angle,
      endAngleDegrees: angle,
      quantityPerWindow: 2,
      totalQuantity: 2 * n,
    );
  }

  final frameAngle = system.frameCornerAngle.degrees;
  final pieces = <CutPiece>[
    mitred(PieceRole.frame, PieceAxis.horizontal, w, frameAngle),
    mitred(PieceRole.frame, PieceAxis.vertical, h, frameAngle),
  ];
  final glass = <GlassPane>[];

  if (design.opening == OpeningMode.fixed) {
    final d = system.fixedGlassDeductionAtFrame!.mm;
    glass.add(
      GlassPane(
        location: GlassLocation.fixed,
        widthMm: _positive(w - 2 * d, 'fixed glass width', w),
        heightMm: _positive(h - 2 * d, 'fixed glass height', h),
        quantityPerWindow: 1,
        totalQuantity: n,
      ),
    );
  } else {
    int sash(int span) => sashFinishedSpan(
      system,
      spanMm: span,
      start: BoundaryKind.frame,
      end: BoundaryKind.frame,
    );
    final sashW = sash(w);
    final sashH = sash(h);
    final sashAngle = system.sashCornerAngle.degrees;
    pieces
      ..add(mitred(PieceRole.sash, PieceAxis.horizontal, sashW, sashAngle))
      ..add(mitred(PieceRole.sash, PieceAxis.vertical, sashH, sashAngle));
    final g = system.sashGlassDeductionPerSide.mm;
    glass.add(
      GlassPane(
        location: GlassLocation.sash,
        widthMm: _positive(sashW - 2 * g, 'sash glass width', w),
        heightMm: _positive(sashH - 2 * g, 'sash glass height', h),
        quantityPerWindow: 1,
        totalQuantity: n,
      ),
    );
  }

  return WindowCalculation(
    measuredWidthMm: w,
    measuredHeightMm: h,
    windowQuantity: n,
    opening: design.opening,
    system: ref,
    pieces: List.unmodifiable(pieces),
    glass: List.unmodifiable(glass),
    notCalculated: Set.unmodifiable(UncalculatedMaterial.values.toSet()),
  );
}

int _positive(int value, String what, int measured) {
  if (value <= 0) {
    throw EngineRejection(
      RejectionReason.tooSmall,
      '$what is $value mm after deductions (measured $measured mm).',
    );
  }
  return value;
}
