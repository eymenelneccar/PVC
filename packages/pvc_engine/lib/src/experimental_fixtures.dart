import 'models.dart';
import 'system_definition.dart';

const _pdf = 'خطة-تطبيق-ورش-PVC.pdf, section 6.1 (page 12 of 74)';

/// Values read from the reference PDF, which itself derived them from
/// PDWin Ekstra screenshots and says they are initial tests only.
const _fromPdf = Provenance(
  source: _pdf,
  evidence: EvidenceLevel.referenceDocument,
  note: 'Not checked against the Atlantik catalogue or workshop cuts.',
);

/// EXPERIMENTAL Atlantik 750 (hinged) fixture. NOT production data.
///
/// Fixed glazing is deliberately unsupported: the PDF gives no fixed-glass
/// deduction. Steel, beads, gaskets and hardware are not stated and are not
/// inferred.
final experimentalAtlantik750 = SystemDefinition(
  reference: const SystemReference(
    id: 'atlantik-750-experimental',
    companyName: 'Atlantik (unverified)',
    systemName: 'Atlantik 750',
    version: '0.1.0-pdf',
    approval: FormulaApproval.experimental,
  ),
  supportedOpenings: const {
    OpeningMode.hingedLeft,
    OpeningMode.hingedRight,
    // The PDF's 600 x 600 verification example is a tilt (قلاب) sash.
    OpeningMode.tilt,
  },
  frameCornerAngle: SourcedAngle(45, _fromPdf),
  sashCornerAngle: SourcedAngle(
    45,
    const Provenance(
      source: _pdf,
      evidence: EvidenceLevel.assumption,
      note: 'PDF states 45 degrees for the frame only; sash mitre assumed.',
    ),
  ),
  mullionEndAngle: SourcedAngle(90, _fromPdf),
  sashDeductionAtFrame: SourcedMm(34, _fromPdf),
  sashDeductionAtMullion: SourcedMm(13, _fromPdf),
  mullionDeductionAtFrame: SourcedMm(39, _fromPdf),
  mullionDeductionAtMullion: SourcedMm(18, _fromPdf),
  sashGlassDeductionPerSide: SourcedMm(65, _fromPdf),
  fixedGlassDeductionAtFrame: null,
  weldAllowancePerWeldedEnd: SourcedMm(
    0,
    const Provenance(
      source: 'خطة-تطبيق-ورش-PVC.pdf, section 6.6 (page 14 of 74)',
      evidence: EvidenceLevel.assumption,
      note:
          'PDF mentions 2–3 mm per 45-degree end as an OPEN QUESTION, not an '
          'approved value. Zero is an experimental placeholder reproducing '
          'the examples. Verify whether they already include burn-off.',
    ),
  ),
);
