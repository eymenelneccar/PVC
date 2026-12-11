/// Special shapes (الأشكال الخاصة) — plan W2.3; reference «خطة تطبيق ورش PVC»
/// §6.5, #40, #65, #69, #79.
///
/// The outer frame is a convex polygon with whole-millimetre corners. Its
/// GEOMETRY is confirmed mathematically by the reference (§6.5), as the owner
/// transcribed it in task W2.3:
///
/// - slope of a slanted side           θ = arctan(h ÷ w)
/// - cut between vertical and slanted  (90 + θ) ÷ 2
/// - cut between horizontal and slanted (180 − θ) ÷ 2
/// - cut at a gable apex               (180 − 2θ) ÷ 2
/// - slanted side length               √(w² + h²)
///
/// All five are one rule: at every corner both pieces are cut on the
/// bisector, so each cut angle is HALF the interior angle of the polygon
/// there (a rectangle's 90° corner gives the usual 45° mitre). The engine
/// computes the interior angle from the integer corner coordinates.
///
/// Every MANUFACTURING value (weld allowance, glass deduction, the minimum
/// side) stays experimental or unknown, and nothing here is production data.
///
/// Explicit decisions of this module (additive; models.dart, [SourcedAngle]
/// and [CutPiece] are unchanged):
/// - Angles are [TenthDegreeAngle]s: whole tenths of a degree, rounded once
///   from the exact value, half away from zero. The exact value is kept.
/// - Lengths are [ShapedLength]s: the exact length is √[ShapedLength.squaredMm2]
///   (an integer, so nothing is lost) and the whole millimetres follow the
///   design's explicit [MillimetrePolicy]. [MillimetrePolicy.exact] refuses a
///   length that is not a whole millimetre. Nothing is rounded silently:
///   [ShapedLength.isRounded] says so.
/// - A piece's length is measured on the OUTER edge of the frame (the
///   polygon side), tip to tip of the mitres.
/// - A piece's two angles are ORDERED: lay the piece in the drawing plane
///   with its outer edge down and its outer face toward you; `start` is the
///   left end. Two pieces with the same length and the same ordered angles
///   are the same piece; reversed angles are its mirror image.
library;

import 'dart:math' as math;

import 'calculation.dart';
import 'formula.dart' show MillimetrePolicy;
import 'models.dart';
import 'system_definition.dart';

// ------------------------------------------------------------------ angles

/// An angle in whole tenths of a degree (0.1°), with the exact value it was
/// rounded from. Used only by special shapes; [SourcedAngle] (whole
/// degrees) is unchanged.
///
/// Rounding: half away from zero to 0.1°, once, from the exact value (never
/// from an already rounded θ). For integer corner coordinates an exact tie
/// cannot occur except at values that are already whole tenths (22.5°,
/// 45°, 67.5°, 90°), because a rational slope has a rational angle in
/// degrees only at multiples of 45°.
final class TenthDegreeAngle {
  TenthDegreeAngle._(this.tenths, this.exactDegrees);

  /// Rounds [exactDegrees] (finite, in (0, 180)) to tenths of a degree.
  factory TenthDegreeAngle.fromDegrees(double exactDegrees) {
    if (!exactDegrees.isFinite || exactDegrees <= 0 || exactDegrees >= 180) {
      throw ArgumentError.value(
        exactDegrees,
        'exactDegrees',
        'يجب أن تكون الزاوية بين 0 و180 درجة.',
      );
    }
    return TenthDegreeAngle._(_roundHalfAway(exactDegrees * 10), exactDegrees);
  }

  /// Whole tenths of a degree (694 = 69.4°).
  final int tenths;

  /// The value before rounding (floating point, from the corner geometry).
  final double exactDegrees;

  /// The rounded value in degrees (69.4).
  double get degrees => tenths / 10;

  /// True when [tenths] differs from [exactDegrees] by more than floating
  /// point noise (1e-9 of a tenth).
  bool get isRounded => (exactDegrees * 10 - tenths).abs() > 1e-9;

  /// "69.4°" (always one decimal; "45.0°").
  String get label => '${tenthsLabel(tenths)}°';

  @override
  String toString() => label;
}

/// "69.4" for 694, "45.0" for 450.
String tenthsLabel(int tenths) =>
    '${tenths < 0 ? '-' : ''}${tenths.abs() ~/ 10}.${tenths.abs() % 10}';

int _roundHalfAway(double v) =>
    v < 0 ? -((-v) + 0.5).floor() : (v + 0.5).floor();

// ----------------------------------------------------------------- lengths

/// A straight length whose exact value is √[squaredMm2] mm, with the whole
/// millimetres given by an explicit [MillimetrePolicy].
final class ShapedLength {
  ShapedLength._(this.squaredMm2, this.policy, this.mm);

  /// Length of the segment (dx, dy) in whole-millimetre coordinates.
  /// Returns null when [policy] is [MillimetrePolicy.exact] and the length
  /// is not a whole millimetre (the caller refuses it).
  static ShapedLength? ofSegment(int dx, int dy, MillimetrePolicy policy) {
    final sq = dx * dx + dy * dy;
    if (sq <= 0) throw ArgumentError('A segment needs a positive length.');
    final r = _isqrt(sq);
    final whole = r * r == sq;
    final int mm;
    switch (policy) {
      case MillimetrePolicy.exact:
        if (!whole) return null;
        mm = r;
      case MillimetrePolicy.floor:
        mm = r;
      case MillimetrePolicy.ceil:
        mm = whole ? r : r + 1;
      case MillimetrePolicy.roundHalfAwayFromZero:
        // √sq ≥ r + ½  ⇔  4·sq ≥ (2r + 1)²; equality is impossible (parity).
        mm = 4 * sq >= (2 * r + 1) * (2 * r + 1) ? r + 1 : r;
    }
    return ShapedLength._(sq, policy, mm);
  }

  /// The exact length is √[squaredMm2] millimetres.
  final int squaredMm2;

  /// How [mm] was obtained from the exact length.
  final MillimetrePolicy policy;

  /// Whole millimetres per [policy].
  final int mm;

  /// The exact length (floating point, for display).
  double get exactMm => math.sqrt(squaredMm2);

  /// True when the exact length is a whole millimetre.
  bool get isWhole => _isqrt(squaredMm2) * _isqrt(squaredMm2) == squaredMm2;

  /// True when [mm] is not the exact length.
  bool get isRounded => !isWhole;

  /// "531.51" (two decimals) or "650" when whole.
  String get exactLabel => isWhole ? '$mm' : exactMm.toStringAsFixed(2);
}

int _isqrt(int n) {
  var r = math.sqrt(n).floor();
  while (r * r > n) {
    r--;
  }
  while ((r + 1) * (r + 1) <= n) {
    r++;
  }
  return r;
}

/// Arabic description of a millimetre rounding policy.
String millimetrePolicyLabelAr(MillimetrePolicy p) => switch (p) {
  MillimetrePolicy.exact => 'بلا تقريب (يُرفض الطول غير الصحيح)',
  MillimetrePolicy.roundHalfAwayFromZero => 'لأقرب مليمتر (النصف للأعلى)',
  MillimetrePolicy.ceil => 'للأعلى',
  MillimetrePolicy.floor => 'للأسفل',
};

// ------------------------------------------------------------------ shapes

/// A corner cut off a rectangle: [horizontalMm] along the horizontal side
/// (w) and [verticalMm] along the vertical side (h). The slanted side is
/// √(w² + h²) and its slope θ = arctan(h ÷ w).
final class CornerCut {
  CornerCut({required this.horizontalMm, required this.verticalMm}) {
    if (horizontalMm <= 0 ||
        verticalMm <= 0 ||
        horizontalMm > _maxMm ||
        verticalMm > _maxMm) {
      throw ArgumentError(
        'مقدار قطع الركن يجب أن يكون بين 1 و$_maxMm مم أفقياً وعمودياً '
        '(الأفقي $horizontalMm، العمودي $verticalMm).',
      );
    }
  }

  final int horizontalMm;
  final int verticalMm;
}

/// The outline kinds. Every size is whole millimetres; the outer width and
/// height are on [ShapedFrameDesign].
sealed class FrameShape {
  const FrameShape();

  /// Arabic name of the shape kind.
  String get labelAr;
}

/// A rectangle with one or more corners cut (مستطيل بركن مقطوع). Use
/// [OctagonShape] for the same cut on all four corners.
final class CutCornersShape extends FrameShape {
  CutCornersShape({
    this.topLeft,
    this.topRight,
    this.bottomLeft,
    this.bottomRight,
  }) {
    if (topLeft == null &&
        topRight == null &&
        bottomLeft == null &&
        bottomRight == null) {
      throw ArgumentError('اختر ركناً مقطوعاً واحداً على الأقل.');
    }
  }

  final CornerCut? topLeft;
  final CornerCut? topRight;
  final CornerCut? bottomLeft;
  final CornerCut? bottomRight;

  @override
  String get labelAr => 'مستطيل بركن مقطوع';
}

/// An octagon (مثمّن): a rectangle with the same [corner] cut at all four
/// corners.
final class OctagonShape extends FrameShape {
  const OctagonShape(this.corner);
  final CornerCut corner;

  @override
  String get labelAr => 'مثمّن';
}

/// A gable (جملون): vertical sides [sideHeightMm] high, rising to an apex at
/// the full height, [apexFromLeftMm] from the left (null = centred, which
/// needs an even width).
final class GableShape extends FrameShape {
  GableShape({required this.sideHeightMm, this.apexFromLeftMm}) {
    if (sideHeightMm <= 0 || sideHeightMm > _maxMm) {
      throw ArgumentError(
        'ارتفاع جانب الجملون يجب أن يكون بين 1 و$_maxMm مم ($sideHeightMm).',
      );
    }
    if (apexFromLeftMm case final a? when a <= 0 || a > _maxMm) {
      throw ArgumentError(
        'موضع قمة الجملون يجب أن يكون بين 1 و$_maxMm مم من اليسار ($a).',
      );
    }
  }

  final int sideHeightMm;
  final int? apexFromLeftMm;

  @override
  String get labelAr => 'جملون';
}

/// A trapezoid (شبه منحرف): the full width at the bottom, the top edge set
/// in by [topLeftInsetMm] and [topRightInsetMm] (at least one positive).
final class TrapezoidShape extends FrameShape {
  TrapezoidShape({
    required this.topLeftInsetMm,
    required this.topRightInsetMm,
  }) {
    if (topLeftInsetMm < 0 ||
        topRightInsetMm < 0 ||
        topLeftInsetMm > _maxMm ||
        topRightInsetMm > _maxMm) {
      throw ArgumentError(
        'إزاحة الحافة العلوية يجب أن تكون بين 0 و$_maxMm مم '
        '(يسار $topLeftInsetMm، يمين $topRightInsetMm).',
      );
    }
    if (topLeftInsetMm == 0 && topRightInsetMm == 0) {
      throw ArgumentError(
        'شبه المنحرف يحتاج إزاحة موجبة في جهة واحدة على الأقل؛ '
        'بلا إزاحة يكون مستطيلاً.',
      );
    }
  }

  final int topLeftInsetMm;
  final int topRightInsetMm;

  @override
  String get labelAr => 'شبه منحرف';
}

/// A triangle (مثلث): the full width at the bottom, the apex at the full
/// height, [apexFromLeftMm] from the left (0 = right angle at the left,
/// the width = right angle at the right).
final class TriangleShape extends FrameShape {
  TriangleShape({required this.apexFromLeftMm}) {
    if (apexFromLeftMm < 0 || apexFromLeftMm > _maxMm) {
      throw ArgumentError(
        'موضع رأس المثلث يجب أن يكون بين 0 و$_maxMm مم من اليسار '
        '($apexFromLeftMm).',
      );
    }
  }

  final int apexFromLeftMm;

  @override
  String get labelAr => 'مثلث';
}

const _maxMm = 10000;

/// A corner of the outline, in millimetres: x to the right from the left
/// edge, y UP from the bottom edge (as drawn, viewed from outside).
final class OutlinePoint {
  const OutlinePoint(this.x, this.y);
  final int x;
  final int y;

  @override
  bool operator ==(Object other) =>
      other is OutlinePoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x, $y)';
}

// ------------------------------------------------------------------ system

/// Things the shaped-frame calculation deliberately does not produce.
enum ShapedNotCalculated {
  /// No weld allowance is known: lengths are outer-edge lengths.
  weldAllowance,

  /// Steel, beads, gaskets, hardware — as for every other product.
  reinforcementAndAccessories,

  /// Sashes inside a special shape (refused, see [calculateShapedFrame]).
  sashes,
}

/// Arabic label of something not calculated.
String shapedNotCalculatedLabelAr(ShapedNotCalculated m) => switch (m) {
  ShapedNotCalculated.weldAllowance => 'سماحية اللحام (الطول على الحافة فقط)',
  ShapedNotCalculated.reinforcementAndAccessories =>
    'الحديد والكلبس والجوانات والإكسسوار',
  ShapedNotCalculated.sashes => 'الضلفات داخل الشكل',
};

/// Versioned, sourced rule set for special-shape frames.
///
/// The geometry ([geometry], [cornerJoin]) comes from the reference; the
/// rest are workshop values that must be verified before approval.
final class ShapedFrameSystemDefinition {
  ShapedFrameSystemDefinition({
    required this.reference,
    required this.geometry,
    required this.cornerJoin,
    required this.lengthReference,
    required this.angleRounding,
    required this.minimumSideLength,
    this.weldAllowancePerWeldedEnd,
  }) {
    if (minimumSideLength.mm == 0) {
      throw ArgumentError('Minimum side length must be at least 1 mm.');
    }
    if (reference.approval == FormulaApproval.approved &&
        !formulaProvenance.values.every((p) => p.isVerified)) {
      throw ArgumentError(
        'An approved shaped-frame system needs verified values',
      );
    }
  }

  final SystemReference reference;

  /// Source of θ, the cut-angle formulas and √(w² + h²).
  final Provenance geometry;

  /// Source of "both pieces are cut on the bisector of every corner".
  final Provenance cornerJoin;

  /// Source of "a piece's length is measured on the outer edge".
  final Provenance lengthReference;

  /// Source of "angles in tenths of a degree, half away from zero".
  final Provenance angleRounding;

  /// Shortest side the engine accepts (>= 1 mm).
  final SourcedMm minimumSideLength;

  /// Added to the outer-edge length for each mitred end. `null` = unknown:
  /// lengths stay outer-edge lengths and the result says so.
  final SourcedMm? weldAllowancePerWeldedEnd;

  /// Every value keyed by a stable name, for audit and approval checks.
  Map<String, Provenance> get formulaProvenance => {
    'geometry': geometry,
    'cornerJoin': cornerJoin,
    'lengthReference': lengthReference,
    'angleRounding': angleRounding,
    'minimumSideLength': minimumSideLength.provenance,
    if (weldAllowancePerWeldedEnd case final w?)
      'weldAllowancePerWeldedEnd': w.provenance,
  };
}

/// Arabic display name of each shaped-frame formula key.
String shapedFormulaLabelAr(String key) => switch (key) {
  'geometry' => 'هندسة الأشكال (θ والزوايا والضلع المائل)',
  'cornerJoin' => 'القص على منصّف الزاوية',
  'lengthReference' => 'الطول على الحافة الخارجية',
  'angleRounding' => 'تقريب الزاوية لعُشر الدرجة',
  'minimumSideLength' => 'أقل طول ضلع',
  'weldAllowancePerWeldedEnd' => 'سماحية اللحام',
  _ => key,
};

const _src = 'خطة-تطبيق-ورش-PVC.pdf, section 6.5';

const _geometryFromOwner = Provenance(
  source: _src,
  evidence: EvidenceLevel.referenceDocument,
  note:
      'Mathematically confirmed geometry, as transcribed by the owner in task '
      'W2.3 (the PDF is not in the repository): θ = arctan(h/w), '
      '(90+θ)/2, (180−θ)/2, (180−2θ)/2, √(w²+h²).',
);

const _shapeAssumption = Provenance(
  source: 'Claude, task W2.3 (CLAUDE-014)',
  evidence: EvidenceLevel.assumption,
);

/// Experimental shaped-frame rules: reference geometry, no weld allowance,
/// 1 mm minimum side. NOT production data.
final experimentalShapedFrame = ShapedFrameSystemDefinition(
  reference: const SystemReference(
    id: 'shaped-frame-experimental',
    companyName: 'Experimental',
    systemName: 'Special shapes (plan §6.5)',
    version: '0.1.0-plan',
    approval: FormulaApproval.experimental,
  ),
  geometry: _geometryFromOwner,
  cornerJoin: const Provenance(
    source: _src,
    evidence: EvidenceLevel.referenceDocument,
    note:
        'Each reference angle equals half the interior angle, i.e. a cut on '
        'the bisector for both pieces.',
  ),
  lengthReference: const Provenance(
    source: 'Claude, task W2.3 (CLAUDE-014)',
    evidence: EvidenceLevel.assumption,
    note: 'Length on the outer edge, tip to tip, as the owner asked.',
  ),
  angleRounding: const Provenance(
    source: 'Claude, task W2.3 (CLAUDE-014)',
    evidence: EvidenceLevel.assumption,
    note: 'Saw setting precision 0.1°, half away from zero.',
  ),
  minimumSideLength: SourcedMm(1, _shapeAssumption),
);

// ------------------------------------------------------------------ design

/// A special-shape frame: outer width and height (the bounding rectangle),
/// the [shape], and an EXPLICIT [lengthRounding] policy (no default).
///
/// Only a frame is calculated: [opening] must be [OpeningMode.fixed];
/// sashes inside special shapes are refused by [calculateShapedFrame].
final class ShapedFrameDesign {
  ShapedFrameDesign({
    required this.widthMm,
    required this.heightMm,
    required this.shape,
    required this.quantity,
    required this.opening,
    required this.lengthRounding,
    required this.system,
  }) {
    if (widthMm <= 0 ||
        heightMm <= 0 ||
        widthMm > _maxMm ||
        heightMm > _maxMm) {
      throw ArgumentError(
        'مقاس الشكل يجب أن يكون بين 1 و$_maxMm مم (العرض $widthMm، '
        'الارتفاع $heightMm).',
      );
    }
    if (quantity <= 0 || quantity > 10000) {
      throw ArgumentError.value(
        quantity,
        'quantity',
        'العدد يجب أن يكون بين 1 و10000.',
      );
    }
  }

  final int widthMm;
  final int heightMm;
  final FrameShape shape;
  final int quantity;
  final OpeningMode opening;
  final MillimetrePolicy lengthRounding;
  final SystemReference system;

  /// The outline corners, counter-clockwise (y up), validated.
  ///
  /// Throws [EngineRejection] (Arabic) when the sizes cannot make the shape:
  /// [RejectionReason.tooSmall] for sides of zero or negative length,
  /// [RejectionReason.unsupportedGeometry] for a concave, self-crossing or
  /// degenerate outline.
  List<OutlinePoint> outline() {
    final w = widthMm, h = heightMm;
    final pts = <OutlinePoint>[];
    void add(int x, int y) => pts.add(OutlinePoint(x, y));
    Never small(String why) =>
        throw EngineRejection(RejectionReason.tooSmall, why);

    switch (shape) {
      case OctagonShape(:final corner):
        return CutCornersShape(
          topLeft: corner,
          topRight: corner,
          bottomLeft: corner,
          bottomRight: corner,
        )._outline(this);
      case final CutCornersShape s:
        return s._outline(this);
      case GableShape(:final sideHeightMm, :final apexFromLeftMm):
        if (sideHeightMm >= h) {
          small(
            'ارتفاع جانب الجملون $sideHeightMm مم يجب أن يكون أقل من '
            'الارتفاع الكلي $h مم.',
          );
        }
        final int apex;
        if (apexFromLeftMm == null) {
          if (w.isOdd) {
            throw EngineRejection(
              RejectionReason.unsupportedGeometry,
              'العرض $w مم فردي فلا تقع القمة في المنتصف على مليمتر صحيح؛ '
              'حدّد موضع القمة من اليسار بالمليمتر.',
            );
          }
          apex = w ~/ 2;
        } else {
          apex = apexFromLeftMm;
        }
        if (apex >= w) {
          small('موضع قمة الجملون $apex مم يجب أن يكون أقل من العرض $w مم.');
        }
        add(0, 0);
        add(w, 0);
        add(w, sideHeightMm);
        add(apex, h);
        add(0, sideHeightMm);
      case TrapezoidShape(:final topLeftInsetMm, :final topRightInsetMm):
        if (topLeftInsetMm + topRightInsetMm >= w) {
          small(
            'مجموع إزاحتي الحافة العلوية ${topLeftInsetMm + topRightInsetMm} '
            'مم يجب أن يكون أقل من العرض $w مم.',
          );
        }
        add(0, 0);
        add(w, 0);
        add(w - topRightInsetMm, h);
        add(topLeftInsetMm, h);
      case TriangleShape(:final apexFromLeftMm):
        if (apexFromLeftMm > w) {
          small('موضع رأس المثلث $apexFromLeftMm مم أكبر من العرض $w مم.');
        }
        add(0, 0);
        add(w, 0);
        add(apexFromLeftMm, h);
    }
    _validateOutline(pts, w, h);
    return List.unmodifiable(pts);
  }
}

extension on CutCornersShape {
  List<OutlinePoint> _outline(ShapedFrameDesign d) {
    final w = d.widthMm, h = d.heightMm;
    int hz(CornerCut? c) => c?.horizontalMm ?? 0;
    int vt(CornerCut? c) => c?.verticalMm ?? 0;
    void need(int used, int whole, String what, String dim) {
      if (used >= whole) {
        throw EngineRejection(
          RejectionReason.tooSmall,
          'مجموع قطع الركنين $what $used مم يجب أن يكون أقل من $dim $whole مم '
          'ليبقى ضلع موجب بينهما.',
        );
      }
    }

    need(hz(topLeft) + hz(topRight), w, 'العلويين (أفقياً)', 'العرض');
    need(hz(bottomLeft) + hz(bottomRight), w, 'السفليين (أفقياً)', 'العرض');
    need(vt(topLeft) + vt(bottomLeft), h, 'الأيسرين (عمودياً)', 'الارتفاع');
    need(vt(topRight) + vt(bottomRight), h, 'الأيمنين (عمودياً)', 'الارتفاع');

    final pts = <OutlinePoint>[];
    void add(int x, int y) => pts.add(OutlinePoint(x, y));
    if (bottomLeft case final c?) {
      add(0, c.verticalMm);
      add(c.horizontalMm, 0);
    } else {
      add(0, 0);
    }
    if (bottomRight case final c?) {
      add(w - c.horizontalMm, 0);
      add(w, c.verticalMm);
    } else {
      add(w, 0);
    }
    if (topRight case final c?) {
      add(w, h - c.verticalMm);
      add(w - c.horizontalMm, h);
    } else {
      add(w, h);
    }
    if (topLeft case final c?) {
      add(c.horizontalMm, h);
      add(0, h - c.verticalMm);
    } else {
      add(0, h);
    }
    _validateOutline(pts, w, h);
    return List.unmodifiable(pts);
  }
}

/// Safety net for every outline: at least 3 corners, no zero-length side,
/// strictly convex and counter-clockwise (so it cannot cross itself), and
/// its bounding rectangle is exactly width × height.
void _validateOutline(List<OutlinePoint> p, int w, int h) {
  final n = p.length;
  if (n < 3) {
    throw const EngineRejection(
      RejectionReason.unsupportedGeometry,
      'الشكل يحتاج ثلاثة أركان على الأقل.',
    );
  }
  for (var i = 0; i < n; i++) {
    final a = p[i], b = p[(i + 1) % n];
    if (a == b) {
      throw EngineRejection(
        RejectionReason.tooSmall,
        'ضلع طوله صفر عند الركن $a.',
      );
    }
  }
  var turning = 0.0;
  for (var i = 0; i < n; i++) {
    final a = p[(i + n - 1) % n], b = p[i], c = p[(i + 1) % n];
    final e1x = b.x - a.x, e1y = b.y - a.y;
    final e2x = c.x - b.x, e2y = c.y - b.y;
    final cross = e1x * e2y - e1y * e2x;
    if (cross == 0) {
      throw EngineRejection(
        RejectionReason.unsupportedGeometry,
        'ثلاثة أركان على خط واحد عند $b: هذا ليس ركناً؛ '
        'غيّر نوع الشكل أو المقاسات.',
      );
    }
    if (cross < 0) {
      throw EngineRejection(
        RejectionReason.unsupportedGeometry,
        'الشكل غير محدّب أو أضلاعه متقاطعة عند $b؛ '
        'المحرك يحسب الأشكال المحدّبة فقط.',
      );
    }
    turning += math.atan2(cross.toDouble(), (e1x * e2x + e1y * e2y).toDouble());
  }
  if ((turning - 2 * math.pi).abs() > 1e-9) {
    throw const EngineRejection(
      RejectionReason.unsupportedGeometry,
      'أضلاع الشكل تلتف أكثر من دورة واحدة (متقاطعة).',
    );
  }
  var minX = p[0].x, maxX = p[0].x, minY = p[0].y, maxY = p[0].y;
  for (final q in p) {
    minX = math.min(minX, q.x);
    maxX = math.max(maxX, q.x);
    minY = math.min(minY, q.y);
    maxY = math.max(maxY, q.y);
  }
  if (minX != 0 || minY != 0 || maxX != w || maxY != h) {
    throw EngineRejection(
      RejectionReason.unsupportedGeometry,
      'الشكل لا يملأ المستطيل المحيط $w × $h مم.',
    );
  }
}

// ----------------------------------------------------------------- results

/// Where a side sits in the drawing (viewed from outside).
enum ShapedSidePosition {
  bottom,
  right,
  top,
  left,
  upperRight,
  upperLeft,
  lowerLeft,
  lowerRight,
}

/// Arabic name of a frame side's position.
String shapedSidePositionLabelAr(ShapedSidePosition p) => switch (p) {
  ShapedSidePosition.bottom => 'حلق سفلي',
  ShapedSidePosition.top => 'حلق علوي',
  ShapedSidePosition.left => 'حلق جانبي يسار',
  ShapedSidePosition.right => 'حلق جانبي يمين',
  ShapedSidePosition.upperLeft => 'حلق علوي مائل يسار',
  ShapedSidePosition.upperRight => 'حلق علوي مائل يمين',
  ShapedSidePosition.lowerLeft => 'حلق سفلي مائل يسار',
  ShapedSidePosition.lowerRight => 'حلق سفلي مائل يمين',
};

/// Which way round an asymmetric piece is (it has a mirror twin).
///
/// With the piece laid outer edge down, outer face toward you: [symmetric]
/// when both cuts are equal, otherwise where the sharper end (the smaller
/// cut angle) is.
enum ShapedPieceHand { symmetric, sharperEndLeft, sharperEndRight }

/// Arabic name of a hand.
String shapedPieceHandLabelAr(ShapedPieceHand h) => switch (h) {
  ShapedPieceHand.symmetric => 'متماثلة الطرفين',
  ShapedPieceHand.sharperEndLeft => 'الطرف الأحدّ يسار',
  ShapedPieceHand.sharperEndRight => 'الطرف الأحدّ يمين',
};

/// One side of the outline, from corner [index] to the next corner
/// (counter-clockwise).
final class ShapedFrameSide {
  const ShapedFrameSide({
    required this.index,
    required this.from,
    required this.to,
    required this.position,
    required this.outerEdgeLength,
    required this.startCut,
    required this.endCut,
    required this.slope,
  });

  final int index;
  final OutlinePoint from;
  final OutlinePoint to;
  final ShapedSidePosition position;

  /// Exact length on the outer edge, and its whole mm.
  final ShapedLength outerEdgeLength;

  /// Cut at [from] (the piece's start) and at [to] (its end).
  final TenthDegreeAngle startCut;
  final TenthDegreeAngle endCut;

  /// θ = arctan(|dy| ÷ |dx|) for a slanted side; null when horizontal or
  /// vertical.
  final TenthDegreeAngle? slope;
}

/// One group of identical frame pieces of a special shape.
final class ShapedFramePiece {
  ShapedFramePiece({
    required this.outerEdgeLength,
    required this.cutLengthMm,
    required this.startAngle,
    required this.endAngle,
    required List<ShapedSidePosition> positions,
    required this.quantityPerFrame,
    required this.totalQuantity,
  }) : positions = List.unmodifiable(positions);

  /// Exact outer-edge length (√ of an integer) and its whole mm.
  final ShapedLength outerEdgeLength;

  /// What the saw cuts: the outer-edge whole mm plus the weld allowance
  /// when the system has one (it has none now).
  final int cutLengthMm;

  /// Ordered: start = left end with the outer edge down, face toward you.
  final TenthDegreeAngle startAngle;
  final TenthDegreeAngle endAngle;

  /// Where the pieces of this group sit (one entry per piece, in side order).
  final List<ShapedSidePosition> positions;
  final int quantityPerFrame;
  final int totalQuantity;

  /// True when [cutLengthMm] comes from a rounded (not whole) length.
  bool get isLengthRounded => outerEdgeLength.isRounded;

  ShapedPieceHand get hand => startAngle.tenths == endAngle.tenths
      ? ShapedPieceHand.symmetric
      : startAngle.tenths < endAngle.tenths
      ? ShapedPieceHand.sharperEndLeft
      : ShapedPieceHand.sharperEndRight;

  /// Arabic positions, without repeats ("حلق علوي مائل يسار، حلق سفلي مائل يمين").
  String get positionsLabelAr =>
      positions.toSet().map(shapedSidePositionLabelAr).join('، ');

  int get totalCutLengthMm => cutLengthMm * totalQuantity;
}

/// Result of [calculateShapedFrame]. Never present it as production-ready.
final class ShapedFrameCalculation {
  ShapedFrameCalculation({
    required this.design,
    required this.system,
    required List<OutlinePoint> outline,
    required List<TenthDegreeAngle> interiorAngles,
    required List<ShapedFrameSide> sides,
    required List<ShapedFramePiece> pieces,
    required Set<ShapedNotCalculated> notCalculated,
    required this.outerAreaTwiceMm2,
  }) : outline = List.unmodifiable(outline),
       interiorAngles = List.unmodifiable(interiorAngles),
       sides = List.unmodifiable(sides),
       pieces = List.unmodifiable(pieces),
       notCalculated = Set.unmodifiable(notCalculated);

  final ShapedFrameDesign design;
  final SystemReference system;

  /// Corners counter-clockwise (y up); [interiorAngles] has one per corner.
  final List<OutlinePoint> outline;
  final List<TenthDegreeAngle> interiorAngles;

  /// Side i goes from corner i to corner i + 1.
  final List<ShapedFrameSide> sides;

  /// Grouped pieces, longest first.
  final List<ShapedFramePiece> pieces;
  final Set<ShapedNotCalculated> notCalculated;

  /// Twice the outer area in mm² (exact integer; the area may end in .5).
  final int outerAreaTwiceMm2;

  double get outerAreaMm2 => outerAreaTwiceMm2 / 2;

  /// Exact outer perimeter in mm (sum of square roots, floating point).
  double get outerPerimeterMm =>
      sides.fold(0.0, (s, e) => s + e.outerEdgeLength.exactMm);

  /// True when any piece length was rounded by the design's policy.
  bool get hasRoundedLengths => pieces.any((p) => p.isLengthRounded);

  bool get isSystemApproved => system.approval == FormulaApproval.approved;

  bool get isProductionApproved => isSystemApproved && notCalculated.isEmpty;
}

// ------------------------------------------------------------- calculation

double _deg(double radians) => radians * 180 / math.pi;

/// Interior angle at corner b between a—b—c (exact, degrees, floating).
double _interior(OutlinePoint a, OutlinePoint b, OutlinePoint c) {
  final ux = a.x - b.x, uy = a.y - b.y;
  final vx = c.x - b.x, vy = c.y - b.y;
  final cross = (ux * vy - uy * vx).abs();
  final dot = ux * vx + uy * vy;
  return _deg(math.atan2(cross.toDouble(), dot.toDouble()));
}

ShapedSidePosition _position(int dx, int dy) {
  if (dy == 0) {
    return dx > 0 ? ShapedSidePosition.bottom : ShapedSidePosition.top;
  }
  if (dx == 0) {
    return dy > 0 ? ShapedSidePosition.right : ShapedSidePosition.left;
  }
  // Counter-clockwise: the outer side of travel (dx, dy) is (dy, −dx).
  final upper = dx < 0;
  final right = dy > 0;
  return switch ((upper, right)) {
    (true, true) => ShapedSidePosition.upperRight,
    (true, false) => ShapedSidePosition.upperLeft,
    (false, true) => ShapedSidePosition.lowerRight,
    (false, false) => ShapedSidePosition.lowerLeft,
  };
}

/// Calculates the outer-frame pieces of a special shape.
///
/// Throws [EngineRejection] with an Arabic message for another system, an
/// opening other than fixed (sashes in special shapes are not supported),
/// an invalid outline (see [ShapedFrameDesign.outline]), a side shorter
/// than the system minimum, or a length that is not a whole millimetre
/// when the design's policy is [MillimetrePolicy.exact].
ShapedFrameCalculation calculateShapedFrame(
  ShapedFrameDesign design,
  ShapedFrameSystemDefinition system,
) {
  final ref = system.reference;
  if (design.system.id != ref.id ||
      design.system.version != ref.version ||
      design.system.approval != ref.approval) {
    throw EngineRejection(
      RejectionReason.systemMismatch,
      'التصميم يستعمل ${design.system.id}@${design.system.version} '
      'والنظام المعطى ${ref.id}@${ref.version}.',
    );
  }
  if (design.opening != OpeningMode.fixed) {
    throw const EngineRejection(
      RejectionReason.unsupportedGeometry,
      'الضلفات داخل الأشكال الخاصة غير مدعومة بعد (المهمة W2.3 تحسب الحلق '
      'فقط)؛ اختر «ثابت».',
    );
  }

  final pts = design.outline();
  final n = pts.length;
  final interior = <TenthDegreeAngle>[];
  final cuts = <TenthDegreeAngle>[];
  for (var i = 0; i < n; i++) {
    final exact = _interior(pts[(i + n - 1) % n], pts[i], pts[(i + 1) % n]);
    interior.add(TenthDegreeAngle.fromDegrees(exact));
    cuts.add(TenthDegreeAngle.fromDegrees(exact / 2));
  }

  final minSide = system.minimumSideLength.mm;
  final sides = <ShapedFrameSide>[];
  for (var i = 0; i < n; i++) {
    final a = pts[i], b = pts[(i + 1) % n];
    final dx = b.x - a.x, dy = b.y - a.y;
    final position = _position(dx, dy);
    final length = ShapedLength.ofSegment(dx, dy, design.lengthRounding);
    if (length == null) {
      throw EngineRejection(
        RejectionReason.unsupportedGeometry,
        '${shapedSidePositionLabelAr(position)} طوله '
        '${math.sqrt(dx * dx + dy * dy).toStringAsFixed(2)} مم ليس عدداً '
        'صحيحاً من المليمترات، وسياسة التقريب «بلا تقريب»؛ اختر سياسة تقريب '
        'صريحة.',
      );
    }
    if (length.squaredMm2 < minSide * minSide) {
      throw EngineRejection(
        RejectionReason.tooSmall,
        '${shapedSidePositionLabelAr(position)} طوله ${length.exactLabel} مم '
        'أقصر من الحد الأدنى $minSide مم.',
      );
    }
    sides.add(
      ShapedFrameSide(
        index: i,
        from: a,
        to: b,
        position: position,
        outerEdgeLength: length,
        startCut: cuts[i],
        endCut: cuts[(i + 1) % n],
        slope: dx == 0 || dy == 0
            ? null
            : TenthDegreeAngle.fromDegrees(
                _deg(math.atan2(dy.abs().toDouble(), dx.abs().toDouble())),
              ),
      ),
    );
  }

  final weld = system.weldAllowancePerWeldedEnd?.mm;
  final groups = <(int, int, int, int), List<ShapedFrameSide>>{};
  for (final s in sides) {
    final cut = s.outerEdgeLength.mm + 2 * (weld ?? 0);
    groups
        .putIfAbsent((
          s.outerEdgeLength.squaredMm2,
          cut,
          s.startCut.tenths,
          s.endCut.tenths,
        ), () => [])
        .add(s);
  }
  final keys = groups.keys.toList()
    ..sort((x, y) {
      final byCut = y.$2.compareTo(x.$2);
      if (byCut != 0) return byCut;
      final bySq = y.$1.compareTo(x.$1);
      if (bySq != 0) return bySq;
      final byStart = x.$3.compareTo(y.$3);
      return byStart != 0 ? byStart : x.$4.compareTo(y.$4);
    });
  final q = design.quantity;
  final pieces = [
    for (final k in keys)
      ShapedFramePiece(
        outerEdgeLength: groups[k]!.first.outerEdgeLength,
        cutLengthMm: k.$2,
        startAngle: groups[k]!.first.startCut,
        endAngle: groups[k]!.first.endCut,
        positions: [for (final s in groups[k]!) s.position],
        quantityPerFrame: groups[k]!.length,
        totalQuantity: groups[k]!.length * q,
      ),
  ];

  var twiceArea = 0;
  for (var i = 0; i < n; i++) {
    final a = pts[i], b = pts[(i + 1) % n];
    twiceArea += a.x * b.y - b.x * a.y;
  }

  return ShapedFrameCalculation(
    design: design,
    system: ref,
    outline: pts,
    interiorAngles: interior,
    sides: sides,
    pieces: pieces,
    notCalculated: {
      if (weld == null) ShapedNotCalculated.weldAllowance,
      ShapedNotCalculated.reinforcementAndAccessories,
      ShapedNotCalculated.sashes,
    },
    outerAreaTwiceMm2: twiceArea,
  );
}

// --------------------------------------------------------------- cut order

/// One saw setting and the pieces cut with it, longest first.
final class ShapedCutStep {
  ShapedCutStep({
    required this.startAngle,
    required this.endAngle,
    required List<ShapedFramePiece> pieces,
  }) : pieces = List.unmodifiable(pieces);

  final TenthDegreeAngle startAngle;
  final TenthDegreeAngle endAngle;
  final List<ShapedFramePiece> pieces;

  int get totalQuantity => pieces.fold(0, (s, p) => s + p.totalQuantity);
}

/// Saw order for a special shape (#65): pieces needing the same ORDERED
/// pair of angles are cut one after another. Settings are listed by their
/// smaller angle, then the larger, then the start angle, so a piece and its
/// mirror twin are next to each other. One setting per step.
List<ShapedCutStep> shapedFrameCutOrder(ShapedFrameCalculation calc) {
  final bySetting = <(int, int), List<ShapedFramePiece>>{};
  final angles = <(int, int), (TenthDegreeAngle, TenthDegreeAngle)>{};
  for (final p in calc.pieces) {
    final key = (p.startAngle.tenths, p.endAngle.tenths);
    bySetting.putIfAbsent(key, () => []).add(p);
    angles.putIfAbsent(key, () => (p.startAngle, p.endAngle));
  }
  final keys = bySetting.keys.toList()
    ..sort((x, y) {
      final lo = math.min(x.$1, x.$2).compareTo(math.min(y.$1, y.$2));
      if (lo != 0) return lo;
      final hi = math.max(x.$1, x.$2).compareTo(math.max(y.$1, y.$2));
      return hi != 0 ? hi : x.$1.compareTo(y.$1);
    });
  return [
    for (final k in keys)
      ShapedCutStep(
        startAngle: angles[k]!.$1,
        endAngle: angles[k]!.$2,
        pieces: bySetting[k]!
          ..sort((a, b) => b.cutLengthMm.compareTo(a.cutLengthMm)),
      ),
  ];
}

// ------------------------------------------------------------ glass shape

/// A corner of the glass template (fractional millimetres, y up).
typedef GlassPoint = ({double x, double y});

/// Shaped glass template (#69, #79): the frame outline moved inward by a
/// deduction per side that the CALLER supplies with its provenance.
final class ShapedGlassTemplate {
  ShapedGlassTemplate._({
    required this.deduction,
    required this.notCalculatedReasonAr,
    required List<GlassPoint> outline,
    required this.areaMm2,
    required this.perimeterMm,
    required this.boundingWidthMm,
    required this.boundingHeightMm,
  }) : outline = List.unmodifiable(outline);

  /// The deduction used, or null when none was given.
  final SourcedMm? deduction;

  /// «غير محسوب: …» when no deduction was given; null when calculated.
  final String? notCalculatedReasonAr;

  /// Corners, counter-clockwise, exact up to floating point.
  final List<GlassPoint> outline;

  /// Real glass area (not the bounding rectangle), mm².
  final double? areaMm2;
  final double? perimeterMm;

  /// Bounding rectangle, exact (floating point), mm.
  final double? boundingWidthMm;
  final double? boundingHeightMm;

  bool get isCalculated => notCalculatedReasonAr == null;

  /// Bounding rectangle rounded UP to whole mm (so it contains the
  /// template); null when not calculated.
  int? get boundingWidthCeilMm =>
      boundingWidthMm == null ? null : (boundingWidthMm! - 1e-9).ceil();
  int? get boundingHeightCeilMm =>
      boundingHeightMm == null ? null : (boundingHeightMm! - 1e-9).ceil();

  /// Area of the rounded-up bounding rectangle, mm² (what a cutter needs).
  int? get boundingAreaMm2 => boundingWidthCeilMm == null
      ? null
      : boundingWidthCeilMm! * boundingHeightCeilMm!;
}

/// The glass template of [calc]'s outline, moved inward by
/// [deductionPerSide] on every side. No number is invented: with no
/// deduction the template is «غير محسوب».
///
/// Throws [EngineRejection] ([RejectionReason.tooSmall], Arabic) when the
/// deduction is too large for the shape (a side would vanish or turn over).
ShapedGlassTemplate shapedGlassTemplate(
  ShapedFrameCalculation calc, {
  required SourcedMm? deductionPerSide,
}) {
  if (deductionPerSide == null) {
    return ShapedGlassTemplate._(
      deduction: null,
      notCalculatedReasonAr:
          'غير محسوب: لم يُعطَ خصم الزجاج عن الحلق للأشكال الخاصة.',
      outline: const [],
      areaMm2: null,
      perimeterMm: null,
      boundingWidthMm: null,
      boundingHeightMm: null,
    );
  }
  final d = deductionPerSide.mm.toDouble();
  final p = calc.outline;
  final n = p.length;
  // Inward unit normal of side i (counter-clockwise: the left of travel).
  final normals = [
    for (var i = 0; i < n; i++)
      () {
        final dx = (p[(i + 1) % n].x - p[i].x).toDouble();
        final dy = (p[(i + 1) % n].y - p[i].y).toDouble();
        final len = math.sqrt(dx * dx + dy * dy);
        return (x: -dy / len, y: dx / len);
      }(),
  ];
  final pts = <GlassPoint>[];
  for (var i = 0; i < n; i++) {
    final n1 = normals[(i + n - 1) % n], n2 = normals[i];
    final k = d / (1 + n1.x * n2.x + n1.y * n2.y);
    pts.add((x: p[i].x + k * (n1.x + n2.x), y: p[i].y + k * (n1.y + n2.y)));
  }
  var area2 = 0.0, perimeter = 0.0;
  for (var i = 0; i < n; i++) {
    final a = pts[i], b = pts[(i + 1) % n];
    final ox = (p[(i + 1) % n].x - p[i].x).toDouble();
    final oy = (p[(i + 1) % n].y - p[i].y).toDouble();
    final ex = b.x - a.x, ey = b.y - a.y;
    final len = math.sqrt(ex * ex + ey * ey);
    if (len < 1e-6 || ex * ox + ey * oy <= 0) {
      throw EngineRejection(
        RejectionReason.tooSmall,
        'خصم الزجاج ${deductionPerSide.mm} مم أكبر مما يتسع له الشكل '
        '(يختفي ضلع من قالب الزجاج).',
      );
    }
    perimeter += len;
    area2 += a.x * b.y - b.x * a.y;
  }
  final xs = pts.map((q) => q.x), ys = pts.map((q) => q.y);
  return ShapedGlassTemplate._(
    deduction: deductionPerSide,
    notCalculatedReasonAr: null,
    outline: pts,
    areaMm2: area2 / 2,
    perimeterMm: perimeter,
    boundingWidthMm: xs.reduce(math.max) - xs.reduce(math.min),
    boundingHeightMm: ys.reduce(math.max) - ys.reduce(math.min),
  );
}
