import 'models.dart';

/// How strongly a formula value is backed by evidence.
///
/// Only [catalogueVerified] and [workshopVerified] may appear in an
/// [FormulaApproval.approved] system. Values read from a planning document
/// (such as the reference PDF) stay [referenceDocument] until checked.
enum EvidenceLevel {
  /// Not stated by any source; chosen so the engine can run. Must be verified.
  assumption,

  /// Read from a reference/planning document; not checked against a catalogue.
  referenceDocument,

  /// Checked against the manufacturer's technical catalogue.
  catalogueVerified,

  /// Checked against real workshop cuts.
  workshopVerified,
}

/// Where a formula value came from.
final class Provenance {
  const Provenance({
    required this.source,
    required this.evidence,
    this.note = '',
  });

  /// Human-readable citation, e.g. document title and page.
  final String source;
  final EvidenceLevel evidence;
  final String note;

  bool get isVerified =>
      evidence == EvidenceLevel.catalogueVerified ||
      evidence == EvidenceLevel.workshopVerified;
}

/// A non-negative whole-millimetre value with its provenance.
///
/// For deductions the value is subtracted PER SIDE / PER END, never in total.
final class SourcedMm {
  SourcedMm(this.mm, this.provenance) {
    if (mm < 0) {
      throw ArgumentError.value(mm, 'mm', 'Must be zero or positive.');
    }
  }

  final int mm;
  final Provenance provenance;
}

/// A cut angle in whole degrees measured from the profile axis
/// (90 = square cut, 45 = mitre), with its provenance.
final class SourcedAngle {
  SourcedAngle(this.degrees, this.provenance) {
    if (degrees <= 0 || degrees > 90) {
      throw ArgumentError.value(degrees, 'degrees', 'Must be in (0, 90].');
    }
  }

  final int degrees;
  final Provenance provenance;
}

/// What a sash edge or mullion end butts against.
enum BoundaryKind { frame, mullion }

/// Versioned, sourced formula set for one rectangular profile system.
///
/// Measured dimensions are OUTER frame sizes. Every deduction here is applied
/// per side (or per end) to a measured span and produces a FINISHED piece
/// length. Cut length = finished length + weld allowance per welded end.
final class SystemDefinition {
  SystemDefinition({
    required this.reference,
    required Set<OpeningMode> supportedOpenings,
    required this.frameCornerAngle,
    required this.sashCornerAngle,
    required this.mullionEndAngle,
    required this.sashDeductionAtFrame,
    required this.sashDeductionAtMullion,
    required this.mullionDeductionAtFrame,
    required this.mullionDeductionAtMullion,
    required this.sashGlassDeductionPerSide,
    required this.fixedGlassDeductionAtFrame,
    this.fixedGlassDeductionAtMullion,
    required this.weldAllowancePerWeldedEnd,
  }) : supportedOpenings = Set.unmodifiable(supportedOpenings) {
    if (supportedOpenings.isEmpty) {
      throw ArgumentError('A system must support at least one opening mode.');
    }
    if (supportedOpenings.contains(OpeningMode.fixed) &&
        fixedGlassDeductionAtFrame == null) {
      throw ArgumentError(
        'Fixed opening declared without a fixed-glass deduction formula.',
      );
    }
    if (reference.approval == FormulaApproval.approved) {
      final unverified = formulaProvenance.entries
          .where((e) => !e.value.isVerified)
          .map((e) => e.key)
          .toList();
      if (unverified.isNotEmpty) {
        throw ArgumentError(
          'An approved system cannot contain unverified formulas: '
          '${unverified.join(', ')}.',
        );
      }
    }
  }

  final SystemReference reference;

  /// Opening modes this formula set is allowed to calculate.
  final Set<OpeningMode> supportedOpenings;

  final SourcedAngle frameCornerAngle;
  final SourcedAngle sashCornerAngle;
  final SourcedAngle mullionEndAngle;

  /// Sash finished size = span - deduction at each side, chosen by boundary.
  final SourcedMm sashDeductionAtFrame;
  final SourcedMm sashDeductionAtMullion;

  /// Mullion finished length = span - deduction at each end, chosen by boundary.
  final SourcedMm mullionDeductionAtFrame;
  final SourcedMm mullionDeductionAtMullion;

  /// Sash glass = sash finished size - this value on each side.
  final SourcedMm sashGlassDeductionPerSide;

  /// Fixed glass = outer frame size - this value on each side.
  /// `null` means the formula is unknown and fixed glazing is unsupported.
  final SourcedMm? fixedGlassDeductionAtFrame;

  /// Fixed glass edge at a mullion/transom centre line, per side.
  /// `null` means fixed cells touching a mullion cannot be calculated.
  final SourcedMm? fixedGlassDeductionAtMullion;

  /// Added to the finished length for each mitred (welded) end of a piece.
  /// Square-cut (90 degree) ends are not welded and receive no allowance.
  final SourcedMm weldAllowancePerWeldedEnd;

  /// Every formula value keyed by a stable name, for audit and approval checks.
  Map<String, Provenance> get formulaProvenance => {
    'frameCornerAngle': frameCornerAngle.provenance,
    'sashCornerAngle': sashCornerAngle.provenance,
    'mullionEndAngle': mullionEndAngle.provenance,
    'sashDeductionAtFrame': sashDeductionAtFrame.provenance,
    'sashDeductionAtMullion': sashDeductionAtMullion.provenance,
    'mullionDeductionAtFrame': mullionDeductionAtFrame.provenance,
    'mullionDeductionAtMullion': mullionDeductionAtMullion.provenance,
    'sashGlassDeductionPerSide': sashGlassDeductionPerSide.provenance,
    if (fixedGlassDeductionAtFrame case final d?)
      'fixedGlassDeductionAtFrame': d.provenance,
    if (fixedGlassDeductionAtMullion case final d?)
      'fixedGlassDeductionAtMullion': d.provenance,
    'weldAllowancePerWeldedEnd': weldAllowancePerWeldedEnd.provenance,
  };

  int sashDeduction(BoundaryKind boundary) => switch (boundary) {
    BoundaryKind.frame => sashDeductionAtFrame.mm,
    BoundaryKind.mullion => sashDeductionAtMullion.mm,
  };

  int mullionDeduction(BoundaryKind boundary) => switch (boundary) {
    BoundaryKind.frame => mullionDeductionAtFrame.mm,
    BoundaryKind.mullion => mullionDeductionAtMullion.mm,
  };
}

/// Arabic display name of each formula value key (see
/// [SystemDefinition.formulaProvenance]); unknown keys are returned as-is.
String formulaLabelAr(String key) => switch (key) {
  'frameCornerAngle' => 'زاوية الحلق',
  'sashCornerAngle' => 'زاوية الضلفة',
  'mullionEndAngle' => 'زاوية نهاية القاطع',
  'sashDeductionAtFrame' => 'خصم الضلفة عند الحلق',
  'sashDeductionAtMullion' => 'خصم الضلفة عند القاطع',
  'mullionDeductionAtFrame' => 'خصم القاطع عند الحلق',
  'mullionDeductionAtMullion' => 'خصم القاطع عند القاطع',
  'sashGlassDeductionPerSide' => 'خصم زجاج الضلفة',
  'fixedGlassDeductionAtFrame' => 'خصم الزجاج الثابت عند الحلق',
  'fixedGlassDeductionAtMullion' => 'خصم الزجاج الثابت عند القاطع',
  'weldAllowancePerWeldedEnd' => 'سماحية اللحام',
  _ => key,
};

/// Arabic name of an evidence level.
String evidenceLabelAr(EvidenceLevel e) => switch (e) {
  EvidenceLevel.assumption => 'افتراض',
  EvidenceLevel.referenceDocument => 'مرجع غير متحقق',
  EvidenceLevel.catalogueVerified => 'موثّق بالكتالوج',
  EvidenceLevel.workshopVerified => 'متحقق بالورشة',
};
