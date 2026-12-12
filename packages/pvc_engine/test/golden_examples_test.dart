import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

const _verified = Provenance(
  source: 'test catalogue p.3',
  evidence: EvidenceLevel.catalogueVerified,
);

const _measured = Provenance(
  source: 'ورشة - قص فعلي',
  evidence: EvidenceLevel.workshopVerified,
);

SystemDefinition _def({
  String version = '1',
  FormulaApproval approval = FormulaApproval.experimental,
  int sashAtFrame = 34,
  Provenance provenance = _verified,
}) => SystemDefinition(
  reference: SystemReference(
    id: 'sys',
    companyName: 'Company A',
    systemName: 'System',
    version: version,
    approval: approval,
  ),
  supportedOpenings: {OpeningMode.hingedLeft, OpeningMode.tilt},
  frameCornerAngle: SourcedAngle(45, provenance),
  sashCornerAngle: SourcedAngle(45, provenance),
  mullionEndAngle: SourcedAngle(90, provenance),
  sashDeductionAtFrame: SourcedMm(sashAtFrame, provenance),
  sashDeductionAtMullion: SourcedMm(13, provenance),
  mullionDeductionAtFrame: SourcedMm(39, provenance),
  mullionDeductionAtMullion: SourcedMm(18, provenance),
  sashGlassDeductionPerSide: SourcedMm(65, provenance),
  fixedGlassDeductionAtFrame: null,
  weldAllowancePerWeldedEnd: SourcedMm(3, provenance),
);

SystemFormula _formula(
  String expression, {
  String id = 'sash.span',
  String? reviewedBy = 'مهندس الورشة',
}) => SystemFormula(
  target: FormulaTarget.sashSpan,
  formula: SourcedFormula(
    id: id,
    expression: expression,
    resultUnit: FormulaUnit.mm,
    provenance: _measured,
    reviewedBy: reviewedBy,
  ),
);

WorkshopCatalogue _catalogue({
  SystemDefinition? definition,
  List<GoldenExample>? examples,
  List<SystemFormula> formulas = const [],
}) => WorkshopCatalogue(
  companies: [CatalogueCompany(id: 'co', name: 'Company A')],
  systems: [
    CatalogueSystem(
      companyId: 'co',
      definition: definition ?? _def(),
      formulas: formulas,
      examples: examples ?? atlantik750ReferenceExamples,
    ),
  ],
  profiles: [],
);

const _key = SystemVersionKey('sys', '1');

void main() {
  group('reference examples (PDF §6.1, p.12)', () {
    test('the experimental Atlantik fixture reproduces all of them', () {
      final checks = checkExamples(
        experimentalAtlantik750,
        atlantik750ReferenceExamples,
        const [],
      );
      expect(checks.length, 12);
      for (final c in checks) {
        expect(c.passed, isTrue, reason: '${c.example.id}: ${c.actualMm}');
      }
      expect(
        atlantik750ReferenceExamples.map((e) => e.target).toSet(),
        requiredExampleTargets,
      );
    });

    test('authored formulas are checked against the same examples', () {
      final good = _formula('span - deductStart - deductEnd');
      final bad = _formula('span - deductStart - deductEnd - 1mm', id: 'bad');
      final checks = checkExamples(
        experimentalAtlantik750,
        atlantik750ReferenceExamples,
        [good, bad],
      );
      final byRule = <String, List<ExampleCheck>>{};
      for (final c in checks) {
        byRule.putIfAbsent(c.rule, () => []).add(c);
      }
      // 7 sash-span examples per formula; glass/mullion only "deductions".
      expect(byRule['sash.span']!.every((c) => c.passed), isTrue);
      expect(byRule['sash.span']!.length, 7);
      expect(byRule['bad']!.every((c) => !c.passed), isTrue);
      expect(byRule['bad']!.first.actualMm, 531);
    });

    test('unknown deductions are reported, not guessed', () {
      final fixed = GoldenExample(
        id: 'fixed',
        target: FormulaTarget.fixedGlass,
        spanMm: 600,
        start: BoundaryKind.frame,
        end: BoundaryKind.frame,
        expectedMm: 520,
        provenance: _measured,
      );
      final c = checkExamples(experimentalAtlantik750, [fixed], const []);
      expect(c.single.passed, isFalse);
      expect(c.single.actualMm, isNull);
      expect(c.single.problem, contains('unknown'));
    });

    test('cut length uses the version weld allowance', () {
      final cut = GoldenExample(
        id: 'cut',
        target: FormulaTarget.cutLength,
        finishedMm: 1132,
        weldedEnds: 2,
        expectedMm: 1138,
        provenance: _measured,
      );
      expect(checkExamples(_def(), [cut], const []).single.passed, isTrue);
      // The experimental fixture has weld 0 (placeholder), so it differs.
      expect(
        checkExamples(experimentalAtlantik750, [cut], const []).single.actualMm,
        1132,
      );
    });
  });

  group('example records', () {
    test('inputs must match the target', () {
      expect(
        () => GoldenExample(
          id: 'x',
          target: FormulaTarget.sashGlass,
          spanMm: 600,
          start: BoundaryKind.frame,
          end: BoundaryKind.frame,
          expectedMm: 400,
          provenance: _measured,
        ),
        throwsArgumentError,
      );
      expect(
        () => GoldenExample(
          id: 'x',
          target: FormulaTarget.cutLength,
          finishedMm: 1000,
          weldedEnds: 3,
          expectedMm: 1006,
          provenance: _measured,
        ),
        throwsArgumentError,
      );
      expect(
        () => GoldenExample(
          id: 'x y',
          target: FormulaTarget.sashGlass,
          sashMm: 600,
          expectedMm: 470,
          provenance: _measured,
        ),
        throwsArgumentError,
      );
      expect(
        () => GoldenExample(
          id: 'x',
          target: FormulaTarget.experiment,
          expectedMm: 1,
          provenance: _measured,
        ),
        throwsArgumentError,
      );
    });

    test('JSON round trip is exact and strict', () {
      for (final e in atlantik750ReferenceExamples) {
        final text = jsonEncode(e.toJson());
        final back = GoldenExample.fromJson(
          jsonDecode(text) as Map<String, Object?>,
        );
        expect(jsonEncode(back.toJson()), text);
      }
      Map<String, Object?> j() =>
          jsonDecode(jsonEncode(atlantik750ReferenceExamples.first.toJson()))
              as Map<String, Object?>;
      expect(
        () => GoldenExample.fromJson(j()..['extra'] = 1),
        throwsFormatException,
      );
      expect(
        () => GoldenExample.fromJson(
          j()..['inputs'] = {'spanMm': 600, 'start': 'frame', 'end': 'wall'},
        ),
        throwsFormatException,
      );
      expect(
        () => GoldenExample.fromJson(j()..['inputs'] = {'sashMm': 600}),
        throwsFormatException,
      );
    });
  });

  group('approval gate', () {
    test('the experimental fixture cannot be approved (unverified values)', () {
      final c = WorkshopCatalogue(
        companies: [CatalogueCompany(id: 'co', name: 'Atlantik (unverified)')],
        systems: [
          CatalogueSystem(
            companyId: 'co',
            definition: experimentalAtlantik750,
            examples: atlantik750ReferenceExamples,
          ),
        ],
        profiles: [],
      );
      final key = c.systems.single.key;
      final reasons = c.approvalBlockers(key);
      expect(reasons.where((r) => r.contains('غير موثّقة')).length, 9);
      // Reasons are shown to workshop users: Arabic names, no code keys.
      expect(reasons.any((r) => r.contains('«زاوية الحلق»')), isTrue);
      expect(reasons.any((r) => r.contains('مرجع غير متحقق')), isTrue);
      expect(
        reasons.any(
          (r) =>
              r.contains('frameCornerAngle') || r.contains('referenceDocument'),
        ),
        isFalse,
      );
      expect(
        () => c.approveVersion(key, approvedBy: 'x'),
        throwsA(isA<ApprovalRefused>()),
      );
    });

    test('verified values + passing examples + reviewed formulas approve', () {
      final c = _catalogue(
        formulas: [_formula('span - deductStart - deductEnd')],
      );
      expect(c.approvalBlockers(_key), isEmpty);
      final approved = c.approveVersion(_key, approvedBy: 'صاحب الورشة');
      final s = approved.system('sys', '1')!;
      expect(s.definition.reference.approval, FormulaApproval.approved);
      expect(s.approvedBy, 'صاحب الورشة');
      // Approved versions are frozen.
      expect(
        () => approved.putExample(_key, atlantik750ReferenceExamples.first),
        throwsArgumentError,
      );
      expect(
        () => approved.putFormula(_key, _formula('span - deductStart')),
        throwsArgumentError,
      );
      // JSON keeps the approver.
      final back = WorkshopCatalogue.fromJson(
        jsonDecode(jsonEncode(approved.toJson())) as Map<String, Object?>,
      );
      expect(back.system('sys', '1')!.approvedBy, 'صاحب الورشة');

      // A new version from it starts experimental with no approver, and
      // keeps independent copies of the examples.
      final next = approved.createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {},
      );
      final v2 = next.system('sys', '2')!;
      expect(v2.definition.reference.approval, FormulaApproval.experimental);
      expect(v2.approvedBy, isNull);
      expect(v2.examples.length, 12);
      expect(next.system('sys', '1')!.approvedBy, 'صاحب الورشة');
    });

    test('each missing piece blocks approval with its own reason', () {
      final noGlass = _catalogue(
        examples: atlantik750ReferenceExamples
            .where((e) => e.target != FormulaTarget.sashGlass)
            .toList(),
      );
      expect(noGlass.approvalBlockers(_key).single, contains('زجاج الضلفة'));

      final wrongValue = _catalogue(definition: _def(sashAtFrame: 35));
      final reasons = wrongValue.approvalBlockers(_key);
      expect(reasons.any((r) => r.contains('pdf12.tilt600')), isTrue);

      final unreviewed = _catalogue(
        formulas: [
          _formula('span - deductStart - deductEnd', reviewedBy: null),
        ],
      );
      expect(unreviewed.approvalBlockers(_key).single, contains('بلا مراجِع'));

      final failingFormula = _catalogue(
        formulas: [_formula('span - deductStart - deductEnd + 1mm')],
      );
      expect(
        failingFormula.approvalBlockers(_key).length,
        7,
        reason: 'one reason per failing sash-span example',
      );
    });

    test('putExample/removeExample edit one experimental version', () {
      final c = _catalogue(examples: []);
      final added = c.putExample(_key, atlantik750ReferenceExamples.first);
      expect(added.system('sys', '1')!.examples.length, 1);
      final removed = added.removeExample(_key, 'pdf12.tilt600');
      expect(removed.system('sys', '1')!.examples, isEmpty);
      expect(() => c.removeExample(_key, 'nope'), throwsArgumentError);
      expect(
        () => WorkshopCatalogue(
          companies: c.companies,
          systems: [
            c.systems.single.copyWith(
              examples: [
                atlantik750ReferenceExamples.first,
                atlantik750ReferenceExamples.first,
              ],
            ),
          ],
          profiles: [],
        ),
        throwsArgumentError,
      );
    });

    test('approvedBy is refused on experimental versions', () {
      expect(
        () => CatalogueSystem(
          companyId: 'co',
          definition: _def(),
          approvedBy: 'x',
        ),
        throwsArgumentError,
      );
    });
  });

  group('migration to format 4', () {
    test('format 3 gains empty examples and no approver', () {
      final current =
          jsonDecode(jsonEncode(_catalogue(examples: []).toJson()))
              as Map<String, Object?>;
      final three = {
        ...current,
        'version': 3,
        'systems': [
          for (final s in current['systems']! as List)
            {...(s as Map<String, Object?>)}
              ..remove('examples')
              ..remove('approvedBy')
              ..remove('steelRules')
              ..remove('accessoryRules')
              ..remove('glassGramsPerSquareMetre')
              ..remove('consumableRules'),
        ],
        'profiles': [
          for (final p in current['profiles']! as List)
            {...(p as Map<String, Object?>)}..remove('weightGramsPerMetre'),
        ],
      };
      final c = WorkshopCatalogue.fromJson(three);
      expect(c.systems.single.examples, isEmpty);
      expect(c.systems.single.approvedBy, isNull);
      expect(jsonEncode(c.toJson()), jsonEncode(current));
    });

    test('a version approved before format 4 keeps approval, no approver', () {
      final approvedDef = _def(approval: FormulaApproval.approved);
      final three = {
        'format': 'pvc-diamond-catalogue',
        'version': 3,
        'companies': [
          {'id': 'co', 'name': 'Company A', 'country': null, 'notes': null},
        ],
        'systems': [
          {
            'companyId': 'co',
            'derivedFrom': null,
            'definition': systemDefinitionToJson(approvedDef),
            'formulas': <Object?>[],
          },
        ],
        'profiles': <Object?>[],
      };
      final c = WorkshopCatalogue.fromJson(
        jsonDecode(jsonEncode(three)) as Map<String, Object?>,
      );
      final s = c.systems.single;
      expect(s.definition.reference.approval, FormulaApproval.approved);
      expect(s.approvedBy, isNull);
    });
  });
}
