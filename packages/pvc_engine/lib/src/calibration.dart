/// Calibration from one window the workshop already cut (W1.10): the
/// deductions are worked BACK from measured pieces, so a workshop needs no
/// catalogue. Pure arithmetic on whole millimetres; anything that does not
/// come out whole or consistent is refused or warned about, never rounded.
library;

import 'catalogue.dart';
import 'golden_examples.dart';
import 'serialization.dart';
import 'system_definition.dart';
import 'system_formulas.dart';

/// What the master measured on ONE single-sash window (hinged or tilt, no
/// mullion), all in whole millimetres, plus an optional window with one
/// vertical mullion for the mullion deduction.
final class WindowCalibrationInput {
  const WindowCalibrationInput({
    required this.frameWidthMm,
    required this.frameHeightMm,
    required this.sashCutWidthMm,
    required this.sashCutHeightMm,
    required this.glassWidthMm,
    required this.glassHeightMm,
    this.frameCutWidthMm,
    this.weldPerEndMm,
    this.mullionFrameHeightMm,
    this.mullionCutMm,
  });

  /// Outer frame size after welding (tape measure on the finished frame).
  final int frameWidthMm;
  final int frameHeightMm;

  /// Length of the horizontal frame piece as CUT, before welding. Gives the
  /// weld allowance: (cut − finished) ÷ 2.
  final int? frameCutWidthMm;

  /// The weld allowance per welded end when the master knows it. Used only
  /// when [frameCutWidthMm] is not given.
  final int? weldPerEndMm;

  /// Sash pieces as CUT (before welding).
  final int sashCutWidthMm;
  final int sashCutHeightMm;

  /// The glass pane of that sash.
  final int glassWidthMm;
  final int glassHeightMm;

  /// Optional: a window with one vertical mullion: its outer frame height
  /// and the mullion as cut (square ends, not welded).
  final int? mullionFrameHeightMm;
  final int? mullionCutMm;
}

/// A calibration that cannot be worked out, with the reason in Arabic.
final class CalibrationException implements Exception {
  const CalibrationException(this.messageAr);
  final String messageAr;
  @override
  String toString() => 'CalibrationException: $messageAr';
}

/// One derived number and how it was worked out (shown to the master).
final class CalibrationStep {
  const CalibrationStep({
    required this.key,
    required this.labelAr,
    required this.mm,
    required this.workingAr,
  });

  /// The [SystemDefinition] JSON key it sets.
  final String key;
  final String labelAr;
  final int mm;

  /// e.g. «(1206 − 1200) ÷ 2 = 3».
  final String workingAr;
}

final class WindowCalibration {
  const WindowCalibration({
    required this.input,
    required this.weldPerEndMm,
    required this.sashFinishedWidthMm,
    required this.sashFinishedHeightMm,
    required this.steps,
    required this.warningsAr,
  });
  final WindowCalibrationInput input;
  final int weldPerEndMm;
  final int sashFinishedWidthMm;
  final int sashFinishedHeightMm;
  final List<CalibrationStep> steps;

  /// Not blocking, but worth a second look (e.g. width and height disagree).
  final List<String> warningsAr;

  int? valueOf(String key) {
    for (final s in steps) {
      if (s.key == key) return s.mm;
    }
    return null;
  }

  /// The measured window as examples the version must keep reproducing.
  List<GoldenExample> examples(Provenance provenance) {
    final i = input;
    return [
      GoldenExample(
        id: 'cal.sash.width',
        target: FormulaTarget.sashSpan,
        spanMm: i.frameWidthMm,
        start: BoundaryKind.frame,
        end: BoundaryKind.frame,
        expectedMm: sashFinishedWidthMm,
        provenance: provenance,
        noteAr: 'عرض الضلفة بعد اللحام في الشباك المقاس',
      ),
      GoldenExample(
        id: 'cal.sash.height',
        target: FormulaTarget.sashSpan,
        spanMm: i.frameHeightMm,
        start: BoundaryKind.frame,
        end: BoundaryKind.frame,
        expectedMm: sashFinishedHeightMm,
        provenance: provenance,
        noteAr: 'ارتفاع الضلفة بعد اللحام في الشباك المقاس',
      ),
      GoldenExample(
        id: 'cal.glass.width',
        target: FormulaTarget.sashGlass,
        sashMm: sashFinishedWidthMm,
        expectedMm: i.glassWidthMm,
        provenance: provenance,
        noteAr: 'عرض زجاج الضلفة في الشباك المقاس',
      ),
      GoldenExample(
        id: 'cal.glass.height',
        target: FormulaTarget.sashGlass,
        sashMm: sashFinishedHeightMm,
        expectedMm: i.glassHeightMm,
        provenance: provenance,
        noteAr: 'ارتفاع زجاج الضلفة في الشباك المقاس',
      ),
      if ((i.mullionFrameHeightMm, i.mullionCutMm) case (final h?, final m?))
        GoldenExample(
          id: 'cal.mullion',
          target: FormulaTarget.mullionLength,
          spanMm: h,
          start: BoundaryKind.frame,
          end: BoundaryKind.frame,
          expectedMm: m,
          provenance: provenance,
          noteAr: 'طول القاطع في الشباك المقاس',
        ),
      if (i.frameCutWidthMm case final cut?)
        GoldenExample(
          id: 'cal.frame.cut',
          target: FormulaTarget.cutLength,
          finishedMm: i.frameWidthMm,
          weldedEnds: 2,
          expectedMm: cut,
          provenance: provenance,
          noteAr: 'قص الحلق الأفقي قبل اللحام',
        ),
    ];
  }
}

void _positive(int? v, String labelAr) {
  if (v != null && (v <= 0 || v > 100000)) {
    throw CalibrationException('$labelAr يجب أن يكون بين 1 و100000 مم.');
  }
}

/// Splits a difference over two sides. Refuses an odd or negative total:
/// half a millimetre cannot be stored, and a negative deduction means a
/// measurement is swapped or wrong.
int _half(int total, String labelAr, String workingAr) {
  if (total < 0) {
    throw CalibrationException(
      '$labelAr: الناتج سالب ($workingAr). راجع القياسات؛ ربما تبادل رقمان.',
    );
  }
  if (total.isOdd) {
    throw CalibrationException(
      '$labelAr: الفرق $total مم لا ينقسم على جهتين بمليمتر كامل '
      '($workingAr). أعد القياس بدقة.',
    );
  }
  return total ~/ 2;
}

/// Works the deductions back from [i].
///
/// - weld per end = (frame cut − frame outer) ÷ 2, or the given value;
/// - sash finished = sash cut − 2 × weld;
/// - sash deduction at frame = (frame outer − sash finished) ÷ 2;
/// - sash glass per side = (sash finished − glass) ÷ 2;
/// - mullion at frame = (frame height − mullion cut) ÷ 2 (square ends).
/// Width and height must agree; when they do not, the width is used and a
/// warning names both.
WindowCalibration calibrateFromWindow(WindowCalibrationInput i) {
  for (final (v, l) in [
    (i.frameWidthMm, 'عرض الحلق'),
    (i.frameHeightMm, 'ارتفاع الحلق'),
    (i.frameCutWidthMm, 'قص الحلق'),
    (i.sashCutWidthMm, 'قص عرض الضلفة'),
    (i.sashCutHeightMm, 'قص ارتفاع الضلفة'),
    (i.glassWidthMm, 'عرض الزجاج'),
    (i.glassHeightMm, 'ارتفاع الزجاج'),
    (i.mullionFrameHeightMm, 'ارتفاع شباك القاطع'),
    (i.mullionCutMm, 'قص القاطع'),
  ]) {
    _positive(v, l);
  }
  if (i.weldPerEndMm case final w? when w < 0 || w > 20) {
    throw const CalibrationException('سماحية اللحام يجب أن تكون بين 0 و20 مم.');
  }
  if ((i.mullionFrameHeightMm == null) != (i.mullionCutMm == null)) {
    throw const CalibrationException(
      'للقاطع: أدخل ارتفاع الشباك وطول القاطع معاً، أو اتركهما فارغين.',
    );
  }

  final steps = <CalibrationStep>[];
  final warnings = <String>[];

  final int weld;
  if (i.frameCutWidthMm case final cut?) {
    final w = '($cut − ${i.frameWidthMm}) ÷ 2';
    weld = _half(cut - i.frameWidthMm, 'سماحية اللحام', w);
    steps.add(
      CalibrationStep(
        key: 'weldAllowancePerWeldedEnd',
        labelAr: 'سماحية اللحام لكل طرف',
        mm: weld,
        workingAr: '$w = $weld',
      ),
    );
    if (i.weldPerEndMm case final given? when given != weld) {
      warnings.add(
        'اللحام المحسوب من قص الحلق $weld مم، والذي أدخلته $given مم. '
        'اعتُمد المحسوب.',
      );
    }
  } else if (i.weldPerEndMm case final given?) {
    weld = given;
    steps.add(
      CalibrationStep(
        key: 'weldAllowancePerWeldedEnd',
        labelAr: 'سماحية اللحام لكل طرف',
        mm: weld,
        workingAr: 'كما قالها المعلّم = $weld',
      ),
    );
  } else {
    throw const CalibrationException(
      'أدخل طول قص الحلق الأفقي قبل اللحام، أو سماحية اللحام مباشرة.',
    );
  }

  final sashW = i.sashCutWidthMm - 2 * weld;
  final sashH = i.sashCutHeightMm - 2 * weld;
  if (sashW <= 0 || sashH <= 0) {
    throw const CalibrationException('قص الضلفة أقصر من اللحام؛ راجع القياس.');
  }

  final sashWorkW = '(${i.frameWidthMm} − $sashW) ÷ 2';
  final sashAtFrame = _half(
    i.frameWidthMm - sashW,
    'خصم الضلفة عند الحلق',
    sashWorkW,
  );
  final sashFromH = i.frameHeightMm - sashH;
  if (sashFromH != 2 * sashAtFrame) {
    warnings.add(
      'خصم الضلفة من العرض $sashAtFrame مم، ومن الارتفاع '
      '${sashFromH / 2} مم. اعتُمد العرض؛ تأكد من قياس الارتفاع.',
    );
  }
  steps.add(
    CalibrationStep(
      key: 'sashDeductionAtFrame',
      labelAr: 'خصم الضلفة عند الحلق (كل جهة)',
      mm: sashAtFrame,
      workingAr:
          'الضلفة بعد اللحام = ${i.sashCutWidthMm} − 2 × $weld = $sashW؛ '
          '$sashWorkW = $sashAtFrame',
    ),
  );

  final glassWork = '($sashW − ${i.glassWidthMm}) ÷ 2';
  final glass = _half(sashW - i.glassWidthMm, 'خصم زجاج الضلفة', glassWork);
  final glassFromH = sashH - i.glassHeightMm;
  if (glassFromH != 2 * glass) {
    warnings.add(
      'خصم الزجاج من العرض $glass مم، ومن الارتفاع ${glassFromH / 2} مم. '
      'اعتُمد العرض؛ تأكد من قياس الزجاج.',
    );
  }
  steps.add(
    CalibrationStep(
      key: 'sashGlassDeductionPerSide',
      labelAr: 'خصم زجاج الضلفة (كل جهة)',
      mm: glass,
      workingAr: '$glassWork = $glass',
    ),
  );

  if ((i.mullionFrameHeightMm, i.mullionCutMm) case (final h?, final m?)) {
    final work = '($h − $m) ÷ 2';
    final mullion = _half(h - m, 'خصم القاطع عند الحلق', work);
    steps.add(
      CalibrationStep(
        key: 'mullionDeductionAtFrame',
        labelAr: 'خصم القاطع عند الحلق (كل طرف)',
        mm: mullion,
        workingAr: '$work = $mullion',
      ),
    );
  }

  return WindowCalibration(
    input: i,
    weldPerEndMm: weld,
    sashFinishedWidthMm: sashW,
    sashFinishedHeightMm: sashH,
    steps: List.unmodifiable(steps),
    warningsAr: List.unmodifiable(warnings),
  );
}

extension WorkshopCatalogueCalibration on WorkshopCatalogue {
  /// A NEW experimental version [newVersion] of [base] carrying the
  /// calibrated values (evidence: workshop, with [source]) and the measured
  /// window as its examples. Values the window does not give keep the base
  /// version's values and provenance. The base version is untouched; the
  /// base version's examples are not carried over (they were evidence for
  /// the old numbers).
  WorkshopCatalogue applyCalibration(
    SystemVersionKey base,
    WindowCalibration calibration, {
    required String newVersion,
    required String source,
    required Map<String, String> profileIds,
  }) {
    final copied = createSystemVersion(
      base.systemId,
      fromVersion: base.version,
      newVersion: newVersion,
      profileIds: profileIds,
    );
    final key = SystemVersionKey(base.systemId, newVersion);
    final version = copied.system(key.systemId, key.version)!;
    final provenance = Provenance(
      source: source,
      evidence: EvidenceLevel.workshopVerified,
      note: 'معايرة من شباك مقصوص في الورشة',
    );
    final json = systemDefinitionToJson(version.definition);
    for (final s in calibration.steps) {
      json[s.key] = {
        'mm': s.mm,
        'provenance': {
          'source': provenance.source,
          'evidence': provenance.evidence.name,
          'note': '${provenance.note}: ${s.workingAr}',
        },
      };
    }
    final calibrated = version.copyWith(
      definition: systemDefinitionFromJson(json),
      examples: calibration.examples(provenance),
    );
    return WorkshopCatalogue(
      companies: copied.companies,
      systems: [for (final s in copied.systems) s.key == key ? calibrated : s],
      profiles: copied.profiles,
    );
  }
}
