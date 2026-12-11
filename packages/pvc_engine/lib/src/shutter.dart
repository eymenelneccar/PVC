/// Roller shutters (الأباجور) — plan W2.1; reference PDF §6.4, #43, #68.
///
/// One formula set is known, for a 195 mm box and a 37 mm slat, as the
/// owner transcribed it from the reference document (task W2.1):
///
/// - slat length        = W − 70
/// - slat count         = ⌈rail ÷ 37⌉ + 1
/// - side guide rail    = H − 195 (two per shutter)
/// - box profile        = W − 20
/// - axle               = one per shutter, as long as a slat
/// - bottom (last) slat = one per shutter, as long as a slat
/// - window below an integrated shutter = H − 195
///
/// W and H are the shutter's outer width and TOTAL height (box included).
/// Every number is a [SourcedMm] or [SourcedCount] with its provenance, so a
/// later version can replace it. Motor, strap/tape, end caps and the rest
/// are listed as not calculated — never guessed. Like every other system
/// here, the fixture is EXPERIMENTAL and not production data.
library;

import 'calculation.dart';
import 'grid.dart';
import 'models.dart';
import 'system_definition.dart';

/// A non-negative whole count (not millimetres) with its provenance.
final class SourcedCount {
  SourcedCount(this.count, this.provenance) {
    if (count < 0) {
      throw ArgumentError.value(count, 'count', 'Must be zero or positive.');
    }
  }

  final int count;
  final Provenance provenance;
}

/// How the shutter is mounted.
enum ShutterKind {
  /// Box built on top of the window frame (مدمج): the window below gets
  /// the remaining height.
  integrated,

  /// Box mounted on the wall/opening, separate from the window (خارجي).
  external,
}

/// Side from which the shutter is operated (strap, crank or motor cable).
enum ShutterOperationSide { left, right }

/// The parts the engine calculates.
enum ShutterPart { guideRail, boxProfile, axle, slat, bottomSlat }

/// Materials the engine deliberately does not calculate (no sourced data).
enum ShutterNotCalculated { motor, strap, endCaps }

/// Arabic name of a shutter part.
String shutterPartLabelAr(ShutterPart p) => switch (p) {
  ShutterPart.guideRail => 'سكة جانبية',
  ShutterPart.boxProfile => 'بروفايل العلبة',
  ShutterPart.axle => 'محور',
  ShutterPart.slat => 'شفرة',
  ShutterPart.bottomSlat => 'شفرة أخيرة',
};

/// Arabic name of a material that is not calculated.
String shutterNotCalculatedLabelAr(ShutterNotCalculated m) => switch (m) {
  ShutterNotCalculated.motor => 'موتور',
  ShutterNotCalculated.strap => 'شريط',
  ShutterNotCalculated.endCaps => 'أغطية',
};

/// Arabic name of a shutter kind.
String shutterKindLabelAr(ShutterKind k) => switch (k) {
  ShutterKind.integrated => 'مدمج',
  ShutterKind.external => 'خارجي',
};

/// Versioned, sourced formula set for one roller-shutter system.
final class ShutterSystemDefinition {
  ShutterSystemDefinition({
    required this.reference,
    required Set<ShutterKind> supportedKinds,
    required this.supportedKindsProvenance,
    required this.boxHeight,
    required this.slatWidthDeduction,
    required this.slatPitch,
    required this.extraSlats,
    required this.boxProfileDeduction,
    required this.axleRule,
    required this.bottomSlatRule,
    required this.cutAngle,
    required this.minimumSlatLength,
    required this.minimumRailLength,
  }) : supportedKinds = Set.unmodifiable(supportedKinds) {
    if (supportedKinds.isEmpty) {
      throw ArgumentError('A shutter system must support at least one kind.');
    }
    if (slatPitch.mm == 0) {
      throw ArgumentError('Slat pitch must be positive.');
    }
    if (minimumSlatLength.mm == 0 || minimumRailLength.mm == 0) {
      throw ArgumentError('Minimum lengths must be at least 1 mm.');
    }
    if (reference.approval == FormulaApproval.approved &&
        !formulaProvenance.values.every((p) => p.isVerified)) {
      throw ArgumentError('An approved shutter system needs verified values');
    }
  }

  final SystemReference reference;

  /// Mounting kinds this formula set may calculate.
  final Set<ShutterKind> supportedKinds;
  final Provenance supportedKindsProvenance;

  /// Box height: rail = H − this; window below an integrated box = H − this.
  final SourcedMm boxHeight;

  /// Slat length = W − this (axle and bottom slat follow the slat length).
  final SourcedMm slatWidthDeduction;

  /// Slat count = ⌈rail ÷ this⌉ + [extraSlats].
  final SourcedMm slatPitch;
  final SourcedCount extraSlats;

  /// Box profile length = W − this.
  final SourcedMm boxProfileDeduction;

  /// Source of "one axle per shutter, as long as a slat".
  final Provenance axleRule;

  /// Source of "one bottom slat per shutter, as long as a slat".
  final Provenance bottomSlatRule;

  /// End angle of every shutter piece (90 = square cut).
  final SourcedAngle cutAngle;

  /// Smallest slat length / rail length the engine accepts (>= 1 mm).
  final SourcedMm minimumSlatLength;
  final SourcedMm minimumRailLength;

  /// Smallest outer width and total height this system accepts.
  int get minimumWidthMm => slatWidthDeduction.mm + minimumSlatLength.mm;
  int get minimumHeightMm => boxHeight.mm + minimumRailLength.mm;

  /// Every formula value keyed by a stable name, for audit and approval.
  Map<String, Provenance> get formulaProvenance => {
    'supportedKinds': supportedKindsProvenance,
    'boxHeight': boxHeight.provenance,
    'slatWidthDeduction': slatWidthDeduction.provenance,
    'slatPitch': slatPitch.provenance,
    'extraSlats': extraSlats.provenance,
    'boxProfileDeduction': boxProfileDeduction.provenance,
    'axleRule': axleRule,
    'bottomSlatRule': bottomSlatRule,
    'cutAngle': cutAngle.provenance,
    'minimumSlatLength': minimumSlatLength.provenance,
    'minimumRailLength': minimumRailLength.provenance,
  };
}

/// Arabic display name of each shutter formula key (see
/// [ShutterSystemDefinition.formulaProvenance]); unknown keys as-is.
String shutterFormulaLabelAr(String key) => switch (key) {
  'supportedKinds' => 'أنواع التركيب المسموحة',
  'boxHeight' => 'ارتفاع العلبة',
  'slatWidthDeduction' => 'خصم الشفرة من العرض',
  'slatPitch' => 'خطوة الشفرة',
  'extraSlats' => 'شفرات زائدة',
  'boxProfileDeduction' => 'خصم بروفايل العلبة من العرض',
  'axleRule' => 'قاعدة المحور',
  'bottomSlatRule' => 'قاعدة الشفرة الأخيرة',
  'cutAngle' => 'زاوية القص',
  'minimumSlatLength' => 'أقل طول شفرة',
  'minimumRailLength' => 'أقل طول سكة',
  _ => key,
};

/// A roller shutter: outer width, TOTAL height (box included), quantity.
final class ShutterDesign {
  ShutterDesign({
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
    required this.kind,
    required this.operationSide,
    required this.system,
  }) {
    if (widthMm <= 0 || heightMm <= 0 || widthMm > 10000 || heightMm > 10000) {
      throw ArgumentError(
        'مقاس الأباجور يجب أن يكون بين 1 و10000 مم (العرض $widthMm، '
        'الارتفاع $heightMm).',
      );
    }
    if (quantity <= 0) {
      throw ArgumentError.value(
        quantity,
        'quantity',
        'العدد يجب أن يكون موجباً.',
      );
    }
  }

  final int widthMm;
  final int heightMm;
  final int quantity;
  final ShutterKind kind;
  final ShutterOperationSide operationSide;
  final SystemReference system;
}

/// One group of identical shutter pieces. [lengthMm] is the cut length
/// (square cuts are not welded, so there is no weld allowance).
final class ShutterPiece {
  const ShutterPiece({
    required this.part,
    required this.lengthMm,
    required this.startAngleDegrees,
    required this.endAngleDegrees,
    required this.quantityPerShutter,
    required this.totalQuantity,
  });

  final ShutterPart part;
  final int lengthMm;
  final int startAngleDegrees;
  final int endAngleDegrees;
  final int quantityPerShutter;
  final int totalQuantity;

  int get totalLengthMm => lengthMm * totalQuantity;
}

final class ShutterCalculation {
  const ShutterCalculation({
    required this.design,
    required this.slatLengthMm,
    required this.railLengthMm,
    required this.boxProfileLengthMm,
    required this.slatCount,
    required this.windowHeightBelowMm,
    required this.pieces,
    required this.notCalculated,
  });

  final ShutterDesign design;
  final int slatLengthMm;
  final int railLengthMm;
  final int boxProfileLengthMm;

  /// Slats per shutter, without the bottom slat.
  final int slatCount;

  /// Height left for the window under an INTEGRATED shutter (H − box);
  /// null for an external shutter, whose window is not part of this size.
  final int? windowHeightBelowMm;

  final List<ShutterPiece> pieces;
  final Set<ShutterNotCalculated> notCalculated;

  /// Never true while materials are missing; the fixture is experimental.
  bool get isProductionApproved =>
      design.system.approval == FormulaApproval.approved &&
      notCalculated.isEmpty;
}

/// ⌈a ÷ b⌉ for a >= 0, b > 0, in integers (no floating point).
int _ceilDiv(int a, int b) => (a + b - 1) ~/ b;

/// Calculates a roller shutter.
///
/// Throws [EngineRejection] with an Arabic message for a different system,
/// an undeclared mounting kind, a width below
/// [ShutterSystemDefinition.minimumWidthMm] or a height below
/// [ShutterSystemDefinition.minimumHeightMm]. Nothing is rounded except the
/// slat count, which the formula itself rounds UP.
ShutterCalculation calculateShutter(
  ShutterDesign design,
  ShutterSystemDefinition system,
) {
  final ref = system.reference;
  if (design.system.id != ref.id ||
      design.system.version != ref.version ||
      design.system.approval != ref.approval) {
    throw EngineRejection(
      RejectionReason.systemMismatch,
      'التصميم يستعمل ${design.system.id}@${design.system.version} لكن النظام '
      'المعطى ${ref.id}@${ref.version}.',
    );
  }
  if (!system.supportedKinds.contains(design.kind)) {
    throw EngineRejection(
      RejectionReason.unsupportedOpening,
      'الأباجور ال${shutterKindLabelAr(design.kind)} غير معرّف في '
      '${ref.id}@${ref.version}.',
    );
  }
  if (system.cutAngle.degrees != 90) {
    throw const EngineRejection(
      RejectionReason.unsupportedGeometry,
      'المحرك يحسب قطع الأباجور بقص مستقيم 90° فقط.',
    );
  }
  if (design.widthMm < system.minimumWidthMm) {
    throw EngineRejection(
      RejectionReason.tooSmall,
      'عرض الأباجور ${design.widthMm} مم أصغر من الحد الأدنى '
      '${system.minimumWidthMm} مم (خصم الشفرة ${system.slatWidthDeduction.mm} '
      '+ أقل طول شفرة ${system.minimumSlatLength.mm}).',
    );
  }
  if (design.heightMm < system.minimumHeightMm) {
    throw EngineRejection(
      RejectionReason.tooSmall,
      'ارتفاع الأباجور ${design.heightMm} مم أصغر من الحد الأدنى '
      '${system.minimumHeightMm} مم (العلبة ${system.boxHeight.mm} '
      '+ أقل طول سكة ${system.minimumRailLength.mm}).',
    );
  }
  final slat = design.widthMm - system.slatWidthDeduction.mm;
  final rail = design.heightMm - system.boxHeight.mm;
  final box = design.widthMm - system.boxProfileDeduction.mm;
  if (box <= 0) {
    throw EngineRejection(
      RejectionReason.tooSmall,
      'بروفايل العلبة $box مم بعد الخصم؛ العرض ${design.widthMm} مم لا يكفي.',
    );
  }
  final count = _ceilDiv(rail, system.slatPitch.mm) + system.extraSlats.count;

  final n = design.quantity;
  final a = system.cutAngle.degrees;
  ShutterPiece piece(ShutterPart part, int length, int perShutter) =>
      ShutterPiece(
        part: part,
        lengthMm: length,
        startAngleDegrees: a,
        endAngleDegrees: a,
        quantityPerShutter: perShutter,
        totalQuantity: perShutter * n,
      );

  return ShutterCalculation(
    design: design,
    slatLengthMm: slat,
    railLengthMm: rail,
    boxProfileLengthMm: box,
    slatCount: count,
    windowHeightBelowMm: design.kind == ShutterKind.integrated ? rail : null,
    pieces: List.unmodifiable([
      piece(ShutterPart.guideRail, rail, 2),
      piece(ShutterPart.boxProfile, box, 1),
      piece(ShutterPart.axle, slat, 1),
      piece(ShutterPart.slat, slat, count),
      piece(ShutterPart.bottomSlat, slat, 1),
    ]),
    notCalculated: Set.unmodifiable(ShutterNotCalculated.values.toSet()),
  );
}

/// A window under an integrated shutter, calculated together.
final class ShutterWindowCalculation {
  const ShutterWindowCalculation({required this.shutter, required this.window});
  final ShutterCalculation shutter;

  /// The window at the remaining height, from [calculateGridWindow].
  final GridWindowCalculation window;
}

/// Calculates an INTEGRATED shutter and the window under it.
///
/// [windowColumns] describe the window below the box: their widths must sum
/// to the shutter width and each column's rows to the remaining height
/// (H − box). Nothing is scaled to fit. The window is calculated by
/// [calculateGridWindow], unchanged, with the shutter's quantity. Throws
/// [EngineRejection] (Arabic) for an external shutter or sizes that do not
/// add up, and passes on rejections of either calculation.
ShutterWindowCalculation calculateWindowWithShutter({
  required ShutterDesign shutter,
  required ShutterSystemDefinition shutterSystem,
  required List<GridColumn> windowColumns,
  required SystemDefinition windowSystem,
}) {
  if (shutter.kind != ShutterKind.integrated) {
    throw const EngineRejection(
      RejectionReason.unsupportedOpening,
      'ربط الشباك بالأباجور للأباجور المدمج فقط؛ الأباجور الخارجي لا يغيّر '
      'ارتفاع الشباك.',
    );
  }
  final s = calculateShutter(shutter, shutterSystem);
  final height = s.windowHeightBelowMm!;
  if (windowColumns.isEmpty) {
    throw const EngineRejection(
      RejectionReason.unsupportedGeometry,
      'الشباك تحت الأباجور يحتاج عموداً واحداً على الأقل.',
    );
  }
  final widthSum = windowColumns.fold(0, (sum, c) => sum + c.widthMm);
  if (widthSum != shutter.widthMm) {
    throw EngineRejection(
      RejectionReason.unsupportedGeometry,
      'مجموع عروض أعمدة الشباك $widthSum مم لا يساوي عرض الأباجور '
      '${shutter.widthMm} مم.',
    );
  }
  for (final (i, c) in windowColumns.indexed) {
    final rowSum = c.rows.fold(0, (sum, r) => sum + r.heightMm);
    if (rowSum != height) {
      throw EngineRejection(
        RejectionReason.unsupportedGeometry,
        'مجموع ارتفاعات صفوف العمود ${i + 1} في الشباك $rowSum مم لا يساوي '
        'الارتفاع المتبقي تحت الأباجور $height مم '
        '(${shutter.heightMm} − ${shutterSystem.boxHeight.mm}).',
      );
    }
  }
  final window = calculateGridWindow(
    GridWindowDesign(
      widthMm: shutter.widthMm,
      heightMm: height,
      quantity: shutter.quantity,
      system: windowSystem.reference,
      columns: windowColumns,
    ),
    windowSystem,
  );
  return ShutterWindowCalculation(shutter: s, window: window);
}

const _src = 'خطة-تطبيق-ورش-PVC.pdf, section 6.4';
const _fromOwner = Provenance(
  source: _src,
  evidence: EvidenceLevel.referenceDocument,
  note:
      'As transcribed by the owner in task W2.1; said to match two examples '
      'in the reference. The PDF itself was not in the repository when this '
      'was written. Not checked against a catalogue or workshop cuts.',
);
const _assumed = Provenance(
  source: _src,
  evidence: EvidenceLevel.assumption,
  note: 'Not stated in the formulas given for §6.4; chosen so the engine runs.',
);

/// EXPERIMENTAL roller shutter, 195 mm box and 37 mm slat, from the
/// reference document §6.4 as transcribed by the owner. NOT production data.
///
/// Square cuts, both mounting kinds and the 1 mm minimum lengths are
/// assumptions (see their provenance). Motor, strap and end caps are not
/// calculated.
final experimentalShutter195 = ShutterSystemDefinition(
  reference: const SystemReference(
    id: 'shutter-195-experimental',
    companyName: 'Unknown (unverified)',
    systemName: 'Roller shutter box 195 / slat 37',
    version: '0.1.0-pdf',
    approval: FormulaApproval.experimental,
  ),
  supportedKinds: const {ShutterKind.integrated, ShutterKind.external},
  supportedKindsProvenance: const Provenance(
    source: _src,
    evidence: EvidenceLevel.assumption,
    note:
        'The task lists both kinds and gives one formula set; whether §6.4 '
        'uses the same piece formulas for an external box is not checked.',
  ),
  boxHeight: SourcedMm(195, _fromOwner),
  slatWidthDeduction: SourcedMm(70, _fromOwner),
  slatPitch: SourcedMm(37, _fromOwner),
  extraSlats: SourcedCount(1, _fromOwner),
  boxProfileDeduction: SourcedMm(20, _fromOwner),
  axleRule: _fromOwner,
  bottomSlatRule: _fromOwner,
  cutAngle: SourcedAngle(90, _assumed),
  minimumSlatLength: SourcedMm(
    1,
    const Provenance(
      source: _src,
      evidence: EvidenceLevel.assumption,
      note:
          'No minimum is given; 1 mm only means "positive". A workshop '
          'minimum must replace it.',
    ),
  ),
  minimumRailLength: SourcedMm(
    1,
    const Provenance(
      source: _src,
      evidence: EvidenceLevel.assumption,
      note:
          'No minimum is given; 1 mm only means "positive". A workshop '
          'minimum must replace it.',
    ),
  ),
);
