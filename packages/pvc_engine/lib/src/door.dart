/// Hinged doors (roadmap C9; plan PDF #39, #33, #41, #44).
///
/// The reference PDF shows doors (entrance, balcony, bathroom; glass over a
/// panel; with or without a threshold) but publishes NO door deductions. So
/// this module, like sliding, is generic and computes only what a system
/// version declares with a source. Undeclared leaf counts and bottom types
/// are refused; fills without sourced deductions, steel, hardware and
/// gaskets are listed as not calculated — never guessed.
library;

import 'calculation.dart';
import 'formula.dart';
import 'models.dart';
import 'system_definition.dart';

/// How the bottom of the door frame is made.
enum DoorBottom {
  /// Four-sided welded frame (bottom frame profile).
  frame,

  /// Separate threshold profile at the bottom (usually a butt joint).
  threshold,

  /// No bottom profile at all (Turkish «eşiksiz»): three-sided frame.
  none,
}

/// What the door is for; selects hardware kits in the app (#39).
enum DoorUse { entrance, balcony, bathroom, interior }

enum DoorHinge { left, right }

/// What fills a leaf section.
enum DoorFill { glass, panel }

/// Leaf width rule: leaf width = (W - [deduction]) / [leafCount].
final class DoorLeafRule {
  DoorLeafRule(this.leafCount, this.deduction) {
    if (leafCount < 1 || leafCount > 2) {
      throw ArgumentError.value(leafCount, 'leafCount', 'Must be 1 or 2');
    }
  }
  final int leafCount;

  /// Total deduction from the outer width before dividing (whole mm).
  final SourcedMm deduction;
}

/// Sourced values for one bottom type.
final class DoorBottomRule {
  DoorBottomRule({
    required this.bottom,
    required this.leafBottomDeduction,
    required this.frameVerticalDeduction,
    required this.bottomJointAngle,
    this.thresholdEndDeduction,
  }) {
    if ((bottom == DoorBottom.threshold) != (thresholdEndDeduction != null)) {
      throw ArgumentError('Only a threshold bottom has a threshold length');
    }
    if (bottom == DoorBottom.frame && bottomJointAngle.degrees != 45) {
      throw ArgumentError('A welded bottom frame needs 45-degree corners');
    }
    if (bottom != DoorBottom.frame && bottomJointAngle.degrees != 90) {
      throw ArgumentError('Threshold/no-bottom frames need a 90-degree end');
    }
  }

  final DoorBottom bottom;

  /// Leaf height = H - top deduction - this.
  final SourcedMm leafBottomDeduction;

  /// Frame verticals are H minus this (0 for a four-sided frame).
  final SourcedMm frameVerticalDeduction;

  /// Angle at the bottom end of the frame verticals.
  final SourcedAngle bottomJointAngle;

  /// Threshold length = W - 2 × this (per end). Threshold only.
  final SourcedMm? thresholdEndDeduction;
}

/// Sourced parameters of one door system version.
final class DoorSystemDefinition {
  DoorSystemDefinition({
    required this.reference,
    required List<DoorLeafRule> leafRules,
    required List<DoorBottomRule> bottomRules,
    required this.leafTopDeduction,
    required this.frameCornerAngle,
    required this.leafCornerAngle,
    required this.weldAllowancePerWeldedEnd,
    required this.widthRounding,
    this.leafTransomEndDeduction,
    this.fillEdgeDeduction,
    this.fillTransomDeduction,
  }) : leafRules = List.unmodifiable(leafRules),
       bottomRules = List.unmodifiable(bottomRules) {
    if (leafRules.isEmpty) throw ArgumentError('Declare a leaf count');
    if (bottomRules.isEmpty) throw ArgumentError('Declare a bottom type');
    if (leafRules.map((r) => r.leafCount).toSet().length != leafRules.length) {
      throw ArgumentError('Duplicate leaf rule');
    }
    if (bottomRules.map((r) => r.bottom).toSet().length != bottomRules.length) {
      throw ArgumentError('Duplicate bottom rule');
    }
    if (reference.approval == FormulaApproval.approved &&
        !formulaProvenance.values.every((p) => p.isVerified)) {
      throw ArgumentError('An approved door system needs verified values');
    }
  }

  final SystemReference reference;
  final List<DoorLeafRule> leafRules;
  final List<DoorBottomRule> bottomRules;
  final SourcedMm leafTopDeduction;
  final SourcedAngle frameCornerAngle;
  final SourcedAngle leafCornerAngle;
  final SourcedMm weldAllowancePerWeldedEnd;

  /// How a half-millimetre leaf width becomes whole mm, with its source.
  /// [MillimetrePolicy.exact] means "unknown": fractional widths are refused.
  final (MillimetrePolicy, Provenance) widthRounding;

  /// Leaf transom length = leaf width - 2 × this. Null = transom unknown.
  final SourcedMm? leafTransomEndDeduction;

  /// Fill (glass or panel) per-side deduction from the leaf edge, and from
  /// the leaf transom centre line. Null = fills not calculated.
  final SourcedMm? fillEdgeDeduction;
  final SourcedMm? fillTransomDeduction;

  Set<int> get supportedLeafCounts => {for (final r in leafRules) r.leafCount};
  Set<DoorBottom> get supportedBottoms => {
    for (final r in bottomRules) r.bottom,
  };

  Map<String, Provenance> get formulaProvenance => {
    for (final r in leafRules)
      'leafWidthDeduction${r.leafCount}': r.deduction.provenance,
    for (final r in bottomRules) ...{
      'leafBottomDeduction.${r.bottom.name}': r.leafBottomDeduction.provenance,
      'frameVerticalDeduction.${r.bottom.name}':
          r.frameVerticalDeduction.provenance,
      'bottomJointAngle.${r.bottom.name}': r.bottomJointAngle.provenance,
      if (r.thresholdEndDeduction case final d?)
        'thresholdEndDeduction': d.provenance,
    },
    'leafTopDeduction': leafTopDeduction.provenance,
    'frameCornerAngle': frameCornerAngle.provenance,
    'leafCornerAngle': leafCornerAngle.provenance,
    'weldAllowancePerWeldedEnd': weldAllowancePerWeldedEnd.provenance,
    'widthRounding': widthRounding.$2,
    if (leafTransomEndDeduction case final d?)
      'leafTransomEndDeduction': d.provenance,
    if (fillEdgeDeduction case final d?) 'fillEdgeDeduction': d.provenance,
    if (fillTransomDeduction case final d?)
      'fillTransomDeduction': d.provenance,
  };
}

/// A hinged door. With [transomFromLeafBottomMm] the leaf is split by a
/// horizontal transom (its centre line, measured from the leaf's bottom
/// edge): [lowerFill] below, [upperFill] above. Without it the whole leaf
/// is [upperFill].
final class DoorDesign {
  DoorDesign({
    required this.widthMm,
    required this.heightMm,
    required this.leafCount,
    required this.bottom,
    required this.use,
    required this.hinge,
    required this.quantity,
    required this.system,
    this.upperFill = DoorFill.glass,
    this.transomFromLeafBottomMm,
    this.lowerFill,
  }) {
    if (widthMm <= 0 || heightMm <= 0 || widthMm > 6000 || heightMm > 4000) {
      throw ArgumentError('Door dimensions must be within 1..6000 × 1..4000');
    }
    if (quantity <= 0) throw ArgumentError.value(quantity, 'quantity');
    if ((transomFromLeafBottomMm == null) != (lowerFill == null)) {
      throw ArgumentError('A transom needs a lower fill and vice versa');
    }
    if (transomFromLeafBottomMm case final t? when t <= 0) {
      throw ArgumentError.value(t, 'transomFromLeafBottomMm');
    }
  }

  final int widthMm;
  final int heightMm;
  final int leafCount;
  final DoorBottom bottom;
  final DoorUse use;
  final DoorHinge hinge;
  final int quantity;
  final SystemReference system;
  final DoorFill upperFill;
  final int? transomFromLeafBottomMm;
  final DoorFill? lowerFill;
}

/// One group of identical panels (lambri) — finished size.
final class DoorPanel {
  const DoorPanel({
    required this.widthMm,
    required this.heightMm,
    required this.quantityPerDoor,
    required this.totalQuantity,
  });
  final int widthMm;
  final int heightMm;
  final int quantityPerDoor;
  final int totalQuantity;
  int get areaMm2PerPanel => widthMm * heightMm;
}

/// Not modelled yet for doors (no sourced data).
enum DoorNotCalculated { fills, steel, hardware, gaskets }

final class DoorCalculation {
  const DoorCalculation({
    required this.design,
    required this.leafWidthMm,
    required this.leafHeightMm,
    required this.widthRounded,
    required this.pieces,
    required this.thresholdPieces,
    required this.glass,
    required this.panels,
    required this.notCalculated,
  });

  final DoorDesign design;
  final int leafWidthMm;
  final int leafHeightMm;
  final bool widthRounded;

  /// Frame (role frame), leaves (role sash), leaf transoms (role mullion).
  final List<CutPiece> pieces;

  /// The threshold profile, kept apart because it is a different profile
  /// (empty unless the bottom is [DoorBottom.threshold]).
  final List<CutPiece> thresholdPieces;
  final List<GlassPane> glass;
  final List<DoorPanel> panels;
  final Set<DoorNotCalculated> notCalculated;

  bool get isProductionApproved =>
      design.system.approval == FormulaApproval.approved &&
      notCalculated.isEmpty;
}

/// Calculates a hinged door. Throws [EngineRejection] for a different
/// system, an undeclared leaf count or bottom, unsupported corner angles,
/// a transom the system does not declare, or sizes too small.
DoorCalculation calculateDoor(DoorDesign design, DoorSystemDefinition system) {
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
  final leafRule = system.leafRules
      .where((r) => r.leafCount == design.leafCount)
      .firstOrNull;
  if (leafRule == null) {
    throw EngineRejection(
      RejectionReason.unsupportedOpening,
      '${design.leafCount}-leaf doors are not declared for '
      '${ref.id}@${ref.version} (declared: ${system.supportedLeafCounts}).',
    );
  }
  final bottomRule = system.bottomRules
      .where((r) => r.bottom == design.bottom)
      .firstOrNull;
  if (bottomRule == null) {
    throw EngineRejection(
      RejectionReason.unsupportedOpening,
      'Bottom "${design.bottom.name}" is not declared for '
      '${ref.id}@${ref.version} (declared: ${system.supportedBottoms}).',
    );
  }
  if (system.frameCornerAngle.degrees != 45 ||
      system.leafCornerAngle.degrees != 45) {
    throw const EngineRejection(
      RejectionReason.unsupportedGeometry,
      'Only 45-degree frame and leaf corners are supported.',
    );
  }

  final exactWidth = Rational(
    BigInt.from(design.widthMm - leafRule.deduction.mm),
    BigInt.from(design.leafCount),
  );
  final BigInt whole = switch (system.widthRounding.$1) {
    MillimetrePolicy.exact =>
      exactWidth.isInteger
          ? exactWidth.numerator
          : throw EngineRejection(
              RejectionReason.unsupportedGeometry,
              'Leaf width ${exactWidth.toDecimalString()} mm is not whole and '
              'this system has no sourced rounding rule.',
            ),
    MillimetrePolicy.roundHalfAwayFromZero =>
      exactWidth.roundHalfAwayFromZero(),
    MillimetrePolicy.ceil => exactWidth.ceil(),
    MillimetrePolicy.floor => exactWidth.floor(),
  };
  final leafW = whole.toInt();
  final leafH =
      design.heightMm -
      system.leafTopDeduction.mm -
      bottomRule.leafBottomDeduction.mm;
  final frameV = design.heightMm - bottomRule.frameVerticalDeduction.mm;
  if (leafW <= 0 || leafH <= 0 || frameV <= 0) {
    throw EngineRejection(
      RejectionReason.tooSmall,
      'Leaf $leafW × $leafH mm, frame vertical $frameV mm after deductions.',
    );
  }

  final n = design.quantity;
  final leaves = design.leafCount;
  final weld = system.weldAllowancePerWeldedEnd.mm;
  CutPiece piece(
    PieceRole role,
    PieceAxis axis,
    int length,
    int start,
    int end,
    int perDoor,
  ) => CutPiece(
    role: role,
    axis: axis,
    finishedLengthMm: length,
    cutLengthMm: length + weld * ((start == 45 ? 1 : 0) + (end == 45 ? 1 : 0)),
    startAngleDegrees: start,
    endAngleDegrees: end,
    quantityPerWindow: perDoor,
    totalQuantity: perDoor * n,
  );

  final bottomAngle = bottomRule.bottomJointAngle.degrees;
  final pieces = <CutPiece>[
    if (design.bottom == DoorBottom.frame)
      piece(PieceRole.frame, PieceAxis.horizontal, design.widthMm, 45, 45, 2)
    else
      piece(PieceRole.frame, PieceAxis.horizontal, design.widthMm, 45, 45, 1),
    piece(PieceRole.frame, PieceAxis.vertical, frameV, 45, bottomAngle, 2),
    piece(PieceRole.sash, PieceAxis.horizontal, leafW, 45, 45, 2 * leaves),
    piece(PieceRole.sash, PieceAxis.vertical, leafH, 45, 45, 2 * leaves),
  ];

  final threshold = <CutPiece>[];
  if (bottomRule.thresholdEndDeduction case final d?) {
    final len = design.widthMm - 2 * d.mm;
    if (len <= 0) {
      throw EngineRejection(RejectionReason.tooSmall, 'Threshold $len mm.');
    }
    threshold.add(piece(PieceRole.frame, PieceAxis.horizontal, len, 90, 90, 1));
  }

  final transom = design.transomFromLeafBottomMm;
  if (transom != null) {
    final d = system.leafTransomEndDeduction;
    if (d == null) {
      throw EngineRejection(
        RejectionReason.unsupportedOpening,
        'A leaf transom is not declared for ${ref.id}@${ref.version}.',
      );
    }
    if (transom >= leafH) {
      throw EngineRejection(
        RejectionReason.tooSmall,
        'Transom at $transom mm is outside a $leafH mm leaf.',
      );
    }
    final len = leafW - 2 * d.mm;
    if (len <= 0) {
      throw EngineRejection(RejectionReason.tooSmall, 'Transom $len mm.');
    }
    pieces.add(
      piece(PieceRole.mullion, PieceAxis.horizontal, len, 90, 90, leaves),
    );
  }

  final glass = <GlassPane>[];
  final panels = <DoorPanel>[];
  final edge = system.fillEdgeDeduction;
  final atTransom = system.fillTransomDeduction;
  final fillsKnown = edge != null && (transom == null || atTransom != null);
  if (fillsKnown) {
    final w = leafW - 2 * edge.mm;
    final sections = transom == null
        ? [(design.upperFill, leafH - 2 * edge.mm)]
        : [
            (design.lowerFill!, transom - edge.mm - atTransom!.mm),
            (design.upperFill, leafH - transom - edge.mm - atTransom.mm),
          ];
    for (final (fill, h) in sections) {
      if (w <= 0 || h <= 0) {
        throw EngineRejection(
          RejectionReason.tooSmall,
          'Leaf section $w × $h mm after deductions.',
        );
      }
      switch (fill) {
        case DoorFill.glass:
          glass.add(
            GlassPane(
              location: GlassLocation.sash,
              widthMm: w,
              heightMm: h,
              quantityPerWindow: leaves,
              totalQuantity: leaves * n,
            ),
          );
        case DoorFill.panel:
          panels.add(
            DoorPanel(
              widthMm: w,
              heightMm: h,
              quantityPerDoor: leaves,
              totalQuantity: leaves * n,
            ),
          );
      }
    }
  }

  return DoorCalculation(
    design: design,
    leafWidthMm: leafW,
    leafHeightMm: leafH,
    widthRounded: Rational(whole) != exactWidth,
    pieces: List.unmodifiable(pieces),
    thresholdPieces: List.unmodifiable(threshold),
    glass: List.unmodifiable(glass),
    panels: List.unmodifiable(panels),
    notCalculated: Set.unmodifiable({
      if (!fillsKnown) DoorNotCalculated.fills,
      DoorNotCalculated.steel,
      DoorNotCalculated.hardware,
      DoorNotCalculated.gaskets,
    }),
  );
}
