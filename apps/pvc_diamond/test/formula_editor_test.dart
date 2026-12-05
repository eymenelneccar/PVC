import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/features/catalogue/formula_editor.dart';

void main() {
  test('editing deduction keeps source immutable and resets evidence', () {
    final a = experimentalAtlantik750;
    final before = jsonEncode(systemDefinitionToJson(a));
    final b = updateFormulaValues(a, {
      'sashDeductionAtFrame': 35,
    }, 'Test change');
    expect(b.sashDeductionAtFrame.mm, 35);
    expect(
      b.sashDeductionAtFrame.provenance.evidence,
      EvidenceLevel.assumption,
    );
    expect(
      b.sashGlassDeductionPerSide.provenance.source,
      a.sashGlassDeductionPerSide.provenance.source,
    );
    expect(jsonEncode(systemDefinitionToJson(a)), before);
    expect(b.reference.approval, FormulaApproval.experimental);
    expect(
      sashFinishedSpan(
        b,
        spanMm: 600,
        start: BoundaryKind.frame,
        end: BoundaryKind.frame,
      ),
      530,
    );
  });
  test('unknowns remain null and invalid fields rejected', () {
    final b = updateFormulaValues(experimentalAtlantik750, {
      'fixedGlassDeductionAtFrame': null,
    }, 'test');
    expect(b.fixedGlassDeductionAtFrame, isNull);
    expect(
      () => updateFormulaValues(b, {'unknown': 2}, 'test'),
      throwsArgumentError,
    );
    expect(
      () => updateFormulaValues(b, {'sashDeductionAtFrame': -1}, 'test'),
      throwsFormatException,
    );
  });
}
