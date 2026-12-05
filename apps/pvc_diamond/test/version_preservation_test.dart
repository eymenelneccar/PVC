import 'package:pvc_diamond/features/catalogue/system_edits.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_engine/pvc_engine.dart';

void main() {
  test('approvedBy survives metadata rename', () {
    final j = systemDefinitionToJson(experimentalAtlantik750);
    (j['reference'] as Map)['approval'] = 'approved';
    for (final value in j.values) {
      if (value is Map && value['provenance'] is Map) {
        (value['provenance'] as Map)['evidence'] = 'workshopVerified';
      }
    }
    final a = CatalogueSystem(
      companyId: 'company',
      definition: systemDefinitionFromJson(j),
      approvedBy: 'Reviewer',
    );
    (j['reference'] as Map)['systemName'] = 'Renamed';
    expect(
      replaceVersionDefinition(a, systemDefinitionFromJson(j)).approvedBy,
      'Reviewer',
    );
  });

  test('definition edits retain full system payload', () {
    const p = Provenance(source: 'test', evidence: EvidenceLevel.assumption);
    var s = CatalogueSystem(
      companyId: 'company',
      definition: experimentalAtlantik750,
      formulas: [
        SystemFormula(
          target: FormulaTarget.sashSpan,
          formula: SourcedFormula(
            id: 'f',
            expression: 'span-deductStart-deductEnd',
            resultUnit: FormulaUnit.mm,
            provenance: p,
          ),
        ),
      ],
      examples: [
        GoldenExample(
          id: 'e',
          target: FormulaTarget.sashSpan,
          expectedMm: 532,
          spanMm: 600,
          start: BoundaryKind.frame,
          end: BoundaryKind.frame,
          provenance: p,
        ),
      ],
      steelRules: [
        SteelRule(
          id: 'st',
          profileId: 'profile',
          steelCode: 'ST',
          steelName: 'Steel',
          endDeduction: SourcedMm(10, p),
        ),
      ],
      accessoryRules: [
        AccessoryRule(
          id: 'hw',
          materialCode: 'HW',
          nameAr: 'Hardware',
          unitAr: 'piece',
          openings: {OpeningMode.hingedRight},
          quantity: SourcedFormula(
            id: 'q',
            expression: '2',
            resultUnit: FormulaUnit.count,
            provenance: p,
          ),
        ),
      ],
    );
    for (final field in ['companyName', 'systemName', 'deduction']) {
      final json = systemDefinitionToJson(s.definition);
      if (field == 'deduction') {
        (json['sashDeductionAtFrame'] as Map)['mm'] = 35;
      } else {
        (json['reference'] as Map)[field] = 'Changed';
      }
      s = replaceVersionDefinition(s, systemDefinitionFromJson(json));
      expect(s.formulas.single.id, 'f');
      expect(s.examples.single.id, 'e');
      expect(s.steelRules.single.id, 'st');
      expect(s.accessoryRules.single.id, 'hw');
    }
  });
}
