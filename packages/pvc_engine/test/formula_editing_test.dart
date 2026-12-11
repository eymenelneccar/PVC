import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

const _authored = Provenance(
  source: 'محرر المعادلات - تجربة',
  evidence: EvidenceLevel.assumption,
);

SystemFormula _f(
  String id,
  String expression, {
  FormulaTarget target = FormulaTarget.sashSpan,
}) => SystemFormula(
  target: target,
  formula: SourcedFormula(
    id: id,
    expression: expression,
    resultUnit: FormulaUnit.mm,
    provenance: _authored,
  ),
);

CatalogueSystem _system({
  List<SystemFormula> formulas = const [],
  List<GoldenExample>? examples,
}) => CatalogueSystem(
  companyId: 'co',
  definition: experimentalAtlantik750,
  formulas: formulas,
  examples: examples ?? atlantik750ReferenceExamples,
);

WorkshopCatalogue _catalogue(CatalogueSystem s) => WorkshopCatalogue(
  companies: [
    CatalogueCompany(
      id: 'co',
      name: experimentalAtlantik750.reference.companyName,
    ),
  ],
  systems: [s],
  profiles: [],
);

SystemVersionKey _key(CatalogueSystem s) => s.key;

void main() {
  test('the fixed-number formula passes every reference example', () {
    final check = checkFormulaSave(
      _system(),
      _f('sash.span', 'span - deductStart - deductEnd'),
    );
    expect(check.canSave, isTrue);
    expect(check.checks, isNotEmpty);
    expect(check.failedCount, 0);
    expect(check.warningAr, isNull);
  });

  test('a formula that misses one example is refused, with the count', () {
    final check = checkFormulaSave(
      _system(),
      _f('sash.span', 'span - deductStart - deductEnd - 1mm'),
    );
    expect(check.canSave, isFalse);
    expect(check.failedCount, check.checks.length);
    expect(check.blockedAr, contains('لا تُحفظ المعادلة'));
  });

  test('a new formula for a target replaces the old one', () {
    final old = _f('sash.old', 'span - deductStart - deductEnd');
    final other = _f(
      'glass',
      'sash - 2 * glassDeduction',
      target: FormulaTarget.sashGlass,
    );
    final check = checkFormulaSave(
      _system(formulas: [old, other]),
      _f('sash.new', 'span - (deductStart + deductEnd)'),
    );
    expect(check.canSave, isTrue);
    expect(check.replaced.map((f) => f.id), ['sash.old']);
    expect(check.proposed.map((f) => f.id), ['glass', 'sash.new']);
  });

  test('no examples for the target: allowed with a warning', () {
    final check = checkFormulaSave(
      _system(examples: const []),
      _f('sash.span', 'span - deductStart - deductEnd'),
    );
    expect(check.canSave, isTrue);
    expect(check.checks, isEmpty);
    expect(check.warningAr, contains('لا توجد أمثلة'));
  });

  test('an approved version refuses any save', () {
    const v = Provenance(
      source: 'test catalogue',
      evidence: EvidenceLevel.catalogueVerified,
    );
    final approved = CatalogueSystem(
      companyId: 'co',
      definition: SystemDefinition(
        reference: const SystemReference(
          id: 'sys',
          companyName: 'Company A',
          systemName: 'System',
          version: '1',
          approval: FormulaApproval.approved,
        ),
        supportedOpenings: {OpeningMode.hingedLeft},
        frameCornerAngle: SourcedAngle(45, v),
        sashCornerAngle: SourcedAngle(45, v),
        mullionEndAngle: SourcedAngle(90, v),
        sashDeductionAtFrame: SourcedMm(34, v),
        sashDeductionAtMullion: SourcedMm(13, v),
        mullionDeductionAtFrame: SourcedMm(39, v),
        mullionDeductionAtMullion: SourcedMm(18, v),
        sashGlassDeductionPerSide: SourcedMm(65, v),
        fixedGlassDeductionAtFrame: null,
        weldAllowancePerWeldedEnd: SourcedMm(3, v),
      ),
    );
    final check = checkFormulaSave(
      approved,
      _f('sash.span', 'span - deductStart - deductEnd'),
    );
    expect(check.canSave, isFalse);
    expect(check.blockedAr, contains('معتمد'));
  });

  group('putCheckedFormula', () {
    test('stores a passing formula and drops the replaced one', () {
      final s = _system(
        formulas: [_f('sash.old', 'span - deductStart - deductEnd')],
      );
      final next = _catalogue(s).putCheckedFormula(
        _key(s),
        _f('sash.new', 'span - deductEnd - deductStart'),
      );
      final stored = next.system(s.id, s.version)!;
      expect(stored.formulas.map((f) => f.id), ['sash.new']);
      expect(stored.verify().every((c) => c.passed), isTrue);
    });

    test('refuses a failing formula and leaves the catalogue unchanged', () {
      final s = _system();
      final catalogue = _catalogue(s);
      expect(
        () => catalogue.putCheckedFormula(
          _key(s),
          _f('glass', 'sash - glassDeduction', target: FormulaTarget.sashGlass),
        ),
        throwsA(isA<FormulaSaveRefused>()),
      );
      expect(catalogue.system(s.id, s.version)!.formulas, isEmpty);
    });
  });
}
