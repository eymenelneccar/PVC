import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

const _authored = Provenance(
  source: 'مختبر المعادلات - تجربة',
  evidence: EvidenceLevel.assumption,
  note: 'غير معتمد للتصنيع',
);

const _verified = Provenance(
  source: 'test catalogue p.3',
  evidence: EvidenceLevel.catalogueVerified,
);

SystemDefinition _def({
  String version = '1',
  FormulaApproval approval = FormulaApproval.experimental,
}) => SystemDefinition(
  reference: SystemReference(
    id: 'sys',
    companyName: 'Company A',
    systemName: 'System',
    version: version,
    approval: approval,
  ),
  supportedOpenings: {OpeningMode.hingedLeft, OpeningMode.tilt},
  frameCornerAngle: SourcedAngle(45, _verified),
  sashCornerAngle: SourcedAngle(45, _verified),
  mullionEndAngle: SourcedAngle(90, _verified),
  sashDeductionAtFrame: SourcedMm(34, _verified),
  sashDeductionAtMullion: SourcedMm(13, _verified),
  mullionDeductionAtFrame: SourcedMm(39, _verified),
  mullionDeductionAtMullion: SourcedMm(18, _verified),
  sashGlassDeductionPerSide: SourcedMm(65, _verified),
  fixedGlassDeductionAtFrame: null,
  weldAllowancePerWeldedEnd: SourcedMm(3, _verified),
);

SystemFormula _formula(
  String id,
  String expression, {
  FormulaTarget target = FormulaTarget.sashSpan,
  int version = 1,
}) => SystemFormula(
  target: target,
  formula: SourcedFormula(
    id: id,
    expression: expression,
    resultUnit: FormulaUnit.mm,
    provenance: _authored,
    formulaVersion: version,
  ),
);

WorkshopCatalogue _catalogue({
  FormulaApproval approval = FormulaApproval.experimental,
  List<SystemFormula>? formulas,
}) => WorkshopCatalogue(
  companies: [CatalogueCompany(id: 'co', name: 'Company A')],
  systems: [
    CatalogueSystem(
      companyId: 'co',
      definition: _def(approval: approval),
      formulas:
          formulas ??
          [
            _formula('sash.span', 'span - deductStart - deductEnd'),
            _formula(
              'sash.glass',
              'sash - 2 * glassDeduction',
              target: FormulaTarget.sashGlass,
            ),
            _formula(
              'cut',
              'finished + weld * weldedEnds',
              target: FormulaTarget.cutLength,
            ),
          ],
    ),
  ],
  profiles: [
    CatalogueProfile(
      id: 'p1',
      systemId: 'sys',
      code: 'F-1',
      name: 'Frame',
      role: ProfileRole.frame,
    ),
  ],
);

Map<String, Object?> _decode(Object json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

const _v1 = SystemVersionKey('sys', '1');

void main() {
  group('formulas stored inside a system version', () {
    test('save and restore are byte-identical and still evaluate', () {
      final text = jsonEncode(_catalogue().toJson());
      final back = WorkshopCatalogue.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(jsonEncode(back.toJson()), text);
      final sys = back.system('sys', '1')!;
      expect(sys.formulas.map((f) => f.id), ['sash.span', 'sash.glass', 'cut']);
      final f = sys.formula('sash.span')!;
      expect(f.target, FormulaTarget.sashSpan);
      expect(f.formula.provenance.evidence, EvidenceLevel.assumption);
      expect(
        f.compiled.evaluateMillimetres({
          'span': 600,
          'deductStart': 34,
          'deductEnd': 34,
        }).mm,
        532,
      );
      expect(
        sys.formula('cut')!.compiled.evaluateMillimetres({
          'finished': 1132,
          'weld': 3,
          'weldedEnds': 2,
        }).mm,
        1138,
      );
    });

    test('each formula is checked against its target vocabulary', () {
      // `span` is not a sash-glass variable.
      expect(
        () => _formula(
          'g',
          'span - 2 * glassDeduction',
          target: FormulaTarget.sashGlass,
        ),
        throwsArgumentError,
      );
      // Unit errors are refused at storage time too.
      expect(() => _formula('u', 'span - 34'), throwsArgumentError);
      // Count results are not allowed for millimetre targets.
      expect(
        () => SystemFormula(
          target: FormulaTarget.cutLength,
          formula: SourcedFormula(
            id: 'n',
            expression: 'weldedEnds',
            resultUnit: FormulaUnit.count,
            provenance: _authored,
          ),
        ),
        throwsArgumentError,
      );
    });

    test('formula IDs are unique within a version', () {
      expect(
        () => _catalogue(
          formulas: [
            _formula('a', 'span - deductStart - deductEnd'),
            _formula('a', 'span - deductStart'),
          ],
        ),
        throwsArgumentError,
      );
      final dup = _decode(_catalogue().toJson());
      final list =
          ((dup['systems']! as List).first as Map)['formulas']! as List;
      list.add(list.first);
      expect(() => WorkshopCatalogue.fromJson(dup), throwsFormatException);
    });

    test('invalid or hostile expressions never load', () {
      for (final bad in ["eval('1')", 'span - glass', 'span -', 'span - 34']) {
        final j = _decode(_catalogue().toJson());
        final f =
            (((j['systems']! as List).first as Map)['formulas']! as List).first
                as Map;
        (f['formula']! as Map)['expression'] = bad;
        expect(
          () => WorkshopCatalogue.fromJson(j),
          throwsFormatException,
          reason: bad,
        );
      }
      final unknownTarget = _decode(_catalogue().toJson());
      ((((unknownTarget['systems']! as List).first as Map)['formulas']! as List)
                  .first
              as Map)['target'] =
          'priceTotal';
      expect(
        () => WorkshopCatalogue.fromJson(unknownTarget),
        throwsFormatException,
      );
    });
  });

  group('editing, versions and clones', () {
    test('put/remove edit one version; approved versions are frozen', () {
      final c = _catalogue();
      final edited = c.putFormula(
        _v1,
        _formula(
          'sash.span',
          'span - deductStart - deductEnd - 2mm',
          version: 2,
        ),
      );
      final f = edited.system('sys', '1')!.formula('sash.span')!;
      expect(f.formula.formulaVersion, 2);
      expect(edited.system('sys', '1')!.formulas.length, 3);
      final removed = edited.removeFormula(_v1, 'cut');
      expect(removed.system('sys', '1')!.formula('cut'), isNull);
      expect(() => c.removeFormula(_v1, 'nope'), throwsArgumentError);

      final approved = WorkshopCatalogue(
        companies: c.companies,
        systems: [
          CatalogueSystem(
            companyId: 'co',
            definition: _def(approval: FormulaApproval.approved),
            formulas: c.systems.single.formulas,
          ),
        ],
        profiles: c.profiles,
      );
      expect(
        () => approved.putFormula(_v1, _formula('x', 'span - deductStart')),
        throwsArgumentError,
      );
      expect(() => approved.removeFormula(_v1, 'cut'), throwsArgumentError);
    });

    test('a new version copies formulas independently, as experimental', () {
      final approved = WorkshopCatalogue(
        companies: [CatalogueCompany(id: 'co', name: 'Company A')],
        systems: [
          CatalogueSystem(
            companyId: 'co',
            definition: _def(approval: FormulaApproval.approved),
            formulas: _catalogue().systems.single.formulas,
          ),
        ],
        profiles: [],
      );
      final two = approved.createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {},
      );
      final v2 = two.system('sys', '2')!;
      expect(v2.definition.reference.approval, FormulaApproval.experimental);
      expect(
        jsonEncode([for (final f in v2.formulas) f.toJson()]),
        jsonEncode([
          for (final f in two.system('sys', '1')!.formulas) f.toJson(),
        ]),
      );
      expect(
        identical(v2.formulas.first, two.system('sys', '1')!.formulas.first),
        isFalse,
      );
      // Editing v2 leaves v1 (approved, frozen) exactly as it was.
      final edited = two.putFormula(
        const SystemVersionKey('sys', '2'),
        _formula('sash.span', 'span - deductStart - deductEnd - 1mm'),
      );
      expect(
        edited.system('sys', '1')!.formula('sash.span')!.formula.expression,
        'span - deductStart - deductEnd',
      );
      expect(
        edited.system('sys', '2')!.formula('sash.span')!.formula.expression,
        'span - deductStart - deductEnd - 1mm',
      );
      expect(
        v2.formula('sash.span')!.formula.provenance.source,
        _authored.source,
      );
    });

    test('a clone into a new system also copies formulas', () {
      final cloned = _catalogue().cloneSystem(
        'sys',
        newId: 'copy',
        newName: 'Copy',
        newVersion: '1',
        profileIds: {'p1': 'p1c'},
      );
      expect(cloned.latestVersion('copy')!.formulas.length, 3);
    });

    test('copyWith keeps formulas (e.g. renaming a version)', () {
      final sys = _catalogue().systems.single;
      final json = systemDefinitionToJson(sys.definition);
      (json['reference']! as Map)['systemName'] = 'Renamed';
      final renamed = sys.copyWith(definition: systemDefinitionFromJson(json));
      expect(renamed.formulas.length, 3);
      expect(renamed.definition.reference.systemName, 'Renamed');
    });
  });

  group('migration and compatibility', () {
    test(
      'format 2 documents gain empty formula lists, nothing else changes',
      () {
        final three = _decode(_catalogue(formulas: []).toJson());
        final two = _decode({
          ...three,
          'version': 2,
          'systems': [
            for (final s in three['systems']! as List)
              {...(s as Map<String, Object?>)}
                ..remove('formulas')
                ..remove('examples')
                ..remove('approvedBy')
                ..remove('steelRules')
                ..remove('accessoryRules')
                ..remove('glassGramsPerSquareMetre')
                ..remove('consumableRules'),
          ],
          'profiles': [
            for (final p in three['profiles']! as List)
              {...(p as Map<String, Object?>)}..remove('weightGramsPerMetre'),
          ],
        });
        final c = WorkshopCatalogue.fromJson(two);
        expect(c.systems.single.formulas, isEmpty);
        expect(jsonEncode(c.toJson()), jsonEncode(three));
      },
    );

    test('format 1 documents migrate through every step', () {
      final old = _decode({
        'format': 'pvc-diamond-catalogue',
        'version': 1,
        'companies': [
          {'id': 'co', 'name': 'Company A', 'country': null, 'notes': null},
        ],
        'systems': [
          {'companyId': 'co', 'definition': systemDefinitionToJson(_def())},
        ],
        'profiles': [
          {
            'id': 'p1',
            'systemId': 'sys',
            'code': 'F-1',
            'name': 'Frame',
            'role': 'frame',
            'wallThicknessMicrometres': null,
            'stockLengthMm': 6500,
            'imageAssetId': null,
          },
        ],
      });
      final c = WorkshopCatalogue.fromJson(old);
      expect(c.toJson()['version'], catalogueFormatVersion);
      expect(c.systems.single.formulas, isEmpty);
      expect(c.profiles.single.systemVersion, '1');
      expect(c.profiles.single.stockLengthMm, 6500);
    });

    test('the current format is strict about formulas', () {
      final j = _decode(_catalogue().toJson());
      ((j['systems']! as List).first as Map).remove('formulas');
      expect(() => WorkshopCatalogue.fromJson(j), throwsFormatException);
      final extra = _decode(_catalogue().toJson());
      ((((extra['systems']! as List).first as Map)['formulas']! as List).first
              as Map)['note'] =
          'x';
      expect(() => WorkshopCatalogue.fromJson(extra), throwsFormatException);
      // A "format 2" document claiming to carry formulas is malformed.
      final fake = _decode({..._catalogue().toJson(), 'version': 2});
      expect(() => WorkshopCatalogue.fromJson(fake), throwsFormatException);
    });

    test('design snapshots and manufacturing calculations are unchanged', () {
      final c = _catalogue(
        formulas: [
          _formula('sash.span', 'span - deductStart - deductEnd - 99mm'),
        ],
      );
      final def = c.system('sys', '1')!.definition;
      expect(systemDefinitionToJson(def).containsKey('formulas'), isFalse);
      final design = GridWindowDesign(
        widthMm: 600,
        heightMm: 600,
        quantity: 1,
        system: def.reference,
        columns: [
          GridColumn(
            widthMm: 600,
            rows: [GridRow(heightMm: 600, opening: OpeningMode.tilt)],
          ),
        ],
      );
      // The authored formula is NOT used by the manufacturing calculation.
      final calc = calculateGridWindow(design, def);
      expect(calc.cells.single.sashWidthMm, 532);
      final snap = jsonEncode(DesignSnapshot.calculate(design, def).toJson());
      final back = DesignSnapshot.fromJson(
        jsonDecode(snap) as Map<String, Object?>,
      );
      expect(jsonEncode(back.toJson()), snap);
    });
  });
}
