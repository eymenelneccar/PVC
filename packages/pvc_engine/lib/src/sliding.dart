/// Sliding windows (roadmap C8; plan PDF #38 and §6.3).
///
/// The reference PDF publishes ONE sliding formula set (Perge, two sashes,
/// "needs a second example"): sash height = H - 94, sash width = (W - 12) / 2
/// ("the two sashes together are wider than the opening because of the
/// overlap"). So this module is generic but only computes what a system
/// declares with a source: each supported sash count has its own width
/// deduction; anything not declared (other sash counts, glass, mesh,
/// lift-and-slide) is refused or listed as not calculated — never guessed.
library;

import 'calculation.dart';
import 'formula.dart';
import 'models.dart';
import 'system_definition.dart';

/// Width rule for one sash count: sash width = (W - [deduction]) / count.
final class SlidingWidthRule {
  SlidingWidthRule(this.sashCount, this.deduction) {
    if (sashCount < 2 || sashCount > 6) {
      throw ArgumentError.value(sashCount, 'sashCount', 'Must be 2..6');
    }
  }
  final int sashCount;

  /// Total deduction from the outer width before dividing (whole mm, >= 0).
  final SourcedMm deduction;
}

/// Sourced parameters of one sliding system version.
final class SlidingSystemDefinition {
  SlidingSystemDefinition({
    required this.reference,
    required List<SlidingWidthRule> widthRules,
    required this.sashHeightDeduction,
    required this.frameCornerAngle,
    required this.sashCornerAngle,
    required this.weldAllowancePerWeldedEnd,
    required this.widthRounding,
    this.sashGlassWidthDeduction,
    this.sashGlassHeightDeduction,
  }) : widthRules = List.unmodifiable(widthRules) {
    if (widthRules.isEmpty) throw ArgumentError('Declare a sash count');
    final counts = <int>{};
    for (final r in widthRules) {
      if (!counts.add(r.sashCount)) {
        throw ArgumentError('Duplicate rule for ${r.sashCount} sashes');
      }
    }
    if ((sashGlassWidthDeduction == null) !=
        (sashGlassHeightDeduction == null)) {
      throw ArgumentError('Give both glass deductions or neither');
    }
    if (reference.approval == FormulaApproval.approved &&
        !formulaProvenance.values.every((p) => p.isVerified)) {
      throw ArgumentError('An approved sliding system needs verified values');
    }
  }

  final SystemReference reference;
  final List<SlidingWidthRule> widthRules;
  final SourcedMm sashHeightDeduction;
  final SourcedAngle frameCornerAngle;
  final SourcedAngle sashCornerAngle;
  final SourcedMm weldAllowancePerWeldedEnd;

  /// How a half-millimetre width is turned into whole mm, with its source.
  /// [MillimetrePolicy.exact] means "unknown": odd widths are refused.
  final (MillimetrePolicy, Provenance) widthRounding;

  /// Per-side glass deductions from the sash size; null = unknown.
  final SourcedMm? sashGlassWidthDeduction;
  final SourcedMm? sashGlassHeightDeduction;

  Set<int> get supportedSashCounts => {for (final r in widthRules) r.sashCount};

  Map<String, Provenance> get formulaProvenance => {
    for (final r in widthRules)
      'widthDeduction${r.sashCount}': r.deduction.provenance,
    'sashHeightDeduction': sashHeightDeduction.provenance,
    'frameCornerAngle': frameCornerAngle.provenance,
    'sashCornerAngle': sashCornerAngle.provenance,
    'weldAllowancePerWeldedEnd': weldAllowancePerWeldedEnd.provenance,
    'widthRounding': widthRounding.$2,
    if (sashGlassWidthDeduction case final d?)
      'sashGlassWidthDeduction': d.provenance,
    if (sashGlassHeightDeduction case final d?)
      'sashGlassHeightDeduction': d.provenance,
  };
}

/// A sliding window: outer size, number of sliding sashes, quantity.
final class SlidingWindowDesign {
  SlidingWindowDesign({
    required this.widthMm,
    required this.heightMm,
    required this.sashCount,
    required this.quantity,
    required this.system,
  }) {
    if (widthMm <= 0 || heightMm <= 0 || widthMm > 10000 || heightMm > 10000) {
      throw ArgumentError('Window dimensions must be 1..10000 mm');
    }
    if (quantity <= 0) throw ArgumentError.value(quantity, 'quantity');
    if (sashCount < 2) throw ArgumentError.value(sashCount, 'sashCount');
  }
  final int widthMm;
  final int heightMm;
  final int sashCount;
  final int quantity;
  final SystemReference system;
}

/// Not modelled yet for sliding windows (no sourced data).
enum SlidingNotCalculated { glass, mesh, liftAndSlide, tracksAndRollers, steel }

final class SlidingWindowCalculation {
  const SlidingWindowCalculation({
    required this.measuredWidthMm,
    required this.measuredHeightMm,
    required this.sashCount,
    required this.windowQuantity,
    required this.system,
    required this.sashWidthMm,
    required this.sashHeightMm,
    required this.widthRounded,
    required this.pieces,
    required this.glass,
    required this.notCalculated,
  });
  final int measuredWidthMm;
  final int measuredHeightMm;
  final int sashCount;
  final int windowQuantity;
  final SystemReference system;
  final int sashWidthMm;
  final int sashHeightMm;

  /// True when the width needed rounding (per the system's declared rule).
  final bool widthRounded;
  final List<CutPiece> pieces;

  /// Empty when the system has no sourced glass deductions.
  final List<GlassPane> glass;
  final Set<SlidingNotCalculated> notCalculated;

  bool get isProductionApproved =>
      system.approval == FormulaApproval.approved && notCalculated.isEmpty;
}

/// Calculates a sliding window. Throws [EngineRejection] for a different
/// system, an undeclared sash count, an unknown rounding rule on an odd
/// width, unsupported corner angles, or sizes too small.
SlidingWindowCalculation calculateSlidingWindow(
  SlidingWindowDesign design,
  SlidingSystemDefinition system,
) {
  final ref = system.reference;
  if (design.system.id != ref.id ||
      design.system.version != ref.version ||
      design.system.approval != ref.approval) {
    throw EngineRejection(
      RejectionReason.systemMismatch,
      'Design uses ${design.system.id}@${design.system.version} but system '
      '${ref.id}@${ref.version} was supplied.',
    );
  }
  final rule = system.widthRules
      .where((r) => r.sashCount == design.sashCount)
      .firstOrNull;
  if (rule == null) {
    throw EngineRejection(
      RejectionReason.unsupportedOpening,
      '${design.sashCount} sliding sashes are not declared for '
      '${ref.id}@${ref.version} (declared: ${system.supportedSashCounts}).',
    );
  }
  if (system.frameCornerAngle.degrees != 45 ||
      system.sashCornerAngle.degrees != 45) {
    throw const EngineRejection(
      RejectionReason.unsupportedGeometry,
      'Only 45-degree frame and sash corners are supported.',
    );
  }

  final exactWidth = Rational(
    BigInt.from(design.widthMm - rule.deduction.mm),
    BigInt.from(design.sashCount),
  );
  final policy = system.widthRounding.$1;
  final BigInt whole = switch (policy) {
    MillimetrePolicy.exact =>
      exactWidth.isInteger
          ? exactWidth.numerator
          : throw EngineRejection(
              RejectionReason.unsupportedGeometry,
              'Sash width ${exactWidth.toDecimalString()} mm is not whole and '
              'this system has no sourced rounding rule.',
            ),
    MillimetrePolicy.roundHalfAwayFromZero =>
      exactWidth.roundHalfAwayFromZero(),
    MillimetrePolicy.ceil => exactWidth.ceil(),
    MillimetrePolicy.floor => exactWidth.floor(),
  };
  final sashW = whole.toInt();
  final sashH = design.heightMm - system.sashHeightDeduction.mm;
  if (sashW <= 0 || sashH <= 0) {
    throw EngineRejection(
      RejectionReason.tooSmall,
      'Sash $sashW x $sashH mm after deductions.',
    );
  }

  final n = design.quantity;
  final weld = system.weldAllowancePerWeldedEnd.mm;
  CutPiece mitred(PieceRole role, PieceAxis axis, int length, int perWindow) =>
      CutPiece(
        role: role,
        axis: axis,
        finishedLengthMm: length,
        cutLengthMm: length + 2 * weld,
        startAngleDegrees: 45,
        endAngleDegrees: 45,
        quantityPerWindow: perWindow,
        totalQuantity: perWindow * n,
      );

  final pieces = <CutPiece>[
    mitred(PieceRole.frame, PieceAxis.horizontal, design.widthMm, 2),
    mitred(PieceRole.frame, PieceAxis.vertical, design.heightMm, 2),
    mitred(PieceRole.sash, PieceAxis.horizontal, sashW, 2 * design.sashCount),
    mitred(PieceRole.sash, PieceAxis.vertical, sashH, 2 * design.sashCount),
  ];

  final glass = <GlassPane>[];
  final gw = system.sashGlassWidthDeduction;
  final gh = system.sashGlassHeightDeduction;
  if (gw != null && gh != null) {
    final w = sashW - 2 * gw.mm;
    final h = sashH - 2 * gh.mm;
    if (w <= 0 || h <= 0) {
      throw EngineRejection(
        RejectionReason.tooSmall,
        'Sliding glass $w x $h mm after deductions.',
      );
    }
    glass.add(
      GlassPane(
        location: GlassLocation.sash,
        widthMm: w,
        heightMm: h,
        quantityPerWindow: design.sashCount,
        totalQuantity: design.sashCount * n,
      ),
    );
  }

  return SlidingWindowCalculation(
    measuredWidthMm: design.widthMm,
    measuredHeightMm: design.heightMm,
    sashCount: design.sashCount,
    windowQuantity: n,
    system: ref,
    sashWidthMm: sashW,
    sashHeightMm: sashH,
    widthRounded: Rational(whole) != exactWidth,
    pieces: List.unmodifiable(pieces),
    glass: List.unmodifiable(glass),
    notCalculated: Set.unmodifiable({
      if (glass.isEmpty) SlidingNotCalculated.glass,
      SlidingNotCalculated.mesh,
      SlidingNotCalculated.liftAndSlide,
      SlidingNotCalculated.tracksAndRollers,
      SlidingNotCalculated.steel,
    }),
  );
}

const _pergeSource = 'خطة-تطبيق-ورش-PVC.pdf, section 6.3 (page 12 of 74)';
const _perge = Provenance(
  source: _pergeSource,
  evidence: EvidenceLevel.referenceDocument,
  note: 'One example only; the PDF asks for a second example.',
);
const _pergeAssumption = Provenance(
  source: _pergeSource,
  evidence: EvidenceLevel.assumption,
  note: 'Not stated for this system in the PDF.',
);

/// EXPERIMENTAL Perge sliding (two sashes only) from the reference PDF.
/// Sash height = H - 94; sash width = (W - 12) / 2. Glass, mesh, rollers,
/// three/four sashes and the rounding of odd widths are NOT in the source:
/// odd outer widths are refused, glass is not calculated.
final experimentalPergeSliding = SlidingSystemDefinition(
  reference: const SystemReference(
    id: 'perge-sliding-experimental',
    companyName: 'Perge (unverified)',
    systemName: 'Perge sliding',
    version: '0.1.0-pdf',
    approval: FormulaApproval.experimental,
  ),
  widthRules: [SlidingWidthRule(2, SourcedMm(12, _perge))],
  sashHeightDeduction: SourcedMm(94, _perge),
  frameCornerAngle: SourcedAngle(45, _pergeAssumption),
  sashCornerAngle: SourcedAngle(45, _pergeAssumption),
  weldAllowancePerWeldedEnd: SourcedMm(0, _pergeAssumption),
  widthRounding: (MillimetrePolicy.exact, _pergeAssumption),
);
