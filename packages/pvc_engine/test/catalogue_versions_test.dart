import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

const _verified = Provenance(
  source: 'test catalogue p.3',
  evidence: EvidenceLevel.catalogueVerified,
);

SystemDefinition _def({
  String id = 'sys',
  String version = '1',
  FormulaApproval approval = FormulaApproval.approved,
  int sashAtFrame = 34,
  String company = 'Company A',
}) => SystemDefinition(
  reference: SystemReference(
    id: id,
    companyName: company,
    systemName: 'System',
    version: version,
    approval: approval,
  ),
  supportedOpenings: {OpeningMode.hingedLeft, OpeningMode.tilt},
  frameCornerAngle: SourcedAngle(45, _verified),
  sashCornerAngle: SourcedAngle(45, _verified),
  mullionEndAngle: SourcedAngle(90, _verified),
  sashDeductionAtFrame: SourcedMm(sashAtFrame, _verified),
  sashDeductionAtMullion: SourcedMm(13, _verified),
  mullionDeductionAtFrame: SourcedMm(39, _verified),
  mullionDeductionAtMullion: SourcedMm(18, _verified),
  sashGlassDeductionPerSide: SourcedMm(65, _verified),
  fixedGlassDeductionAtFrame: null,
  weldAllowancePerWeldedEnd: SourcedMm(3, _verified),
);

final _company = CatalogueCompany(id: 'co', name: 'Company A');

CatalogueProfile _profile(
  String id,
  String code, {
  String systemId = 'sys',
  String? version,
  int? stock,
}) => CatalogueProfile(
  id: id,
  systemId: systemId,
  systemVersion: version,
  code: code,
  name: 'Profile $code',
  role: ProfileRole.frame,
  stockLengthMm: stock,
);

WorkshopCatalogue _v1() => WorkshopCatalogue(
  companies: [_company],
  systems: [CatalogueSystem(companyId: 'co', definition: _def())],
  profiles: [_profile('p1', 'F-1', stock: 6500), _profile('p2', 'S-1')],
);

int _sash600(SystemDefinition d) => sashFinishedSpan(
  d,
  spanMm: 600,
  start: BoundaryKind.frame,
  end: BoundaryKind.frame,
);

void main() {
  group('several versions under one stable system ID', () {
    test('new version: same ID and company, experimental, lineage', () {
      final v1 = _v1();
      final c = v1.createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {'p1': 'p1v2', 'p2': 'p2v2'},
      );
      expect(c.systemIds, ['sys']);
      expect(c.versionsOf('sys').map((s) => s.version), ['1', '2']);
      final newest = c.latestVersion('sys')!;
      expect(newest.key, const SystemVersionKey('sys', '2'));
      expect(newest.companyId, 'co');
      expect(newest.derivedFrom, const SystemVersionKey('sys', '1'));
      expect(
        newest.definition.reference.approval,
        FormulaApproval.experimental,
      );
      // The source keeps its approval and formulas.
      expect(
        c.system('sys', '1')!.definition.reference.approval,
        FormulaApproval.approved,
      );
      // Provenance travels with the copied formulas.
      expect(
        newest.definition.sashDeductionAtFrame.provenance.evidence,
        EvidenceLevel.catalogueVerified,
      );
      expect(_sash600(newest.definition), 532);
      expect(
        mullionFinishedLength(
          newest.definition,
          spanMm: 1500,
          start: BoundaryKind.frame,
          end: BoundaryKind.frame,
        ),
        1422,
      );
    });

    test('profiles belong to one version and are copied, not shared', () {
      final c = _v1().createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {'p1': 'p1v2', 'p2': 'p2v2'},
      );
      final v1 = c.profilesOf(const SystemVersionKey('sys', '1'));
      final v2 = c.profilesOf(const SystemVersionKey('sys', '2'));
      expect(v1.map((p) => p.id), ['p1', 'p2']);
      expect(v2.map((p) => p.id), ['p1v2', 'p2v2']);
      expect(v2.map((p) => p.code), ['F-1', 'S-1']);
      expect(v2.first.stockLengthMm, 6500);
      // Same code is allowed in different versions, not within one.
      expect(
        () => WorkshopCatalogue(
          companies: c.companies,
          systems: c.systems,
          profiles: [
            ...c.profiles,
            _profile('dup', 'F-1', version: '2'),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('versions are independent: changing v2 leaves v1 and designs', () {
      final c = _v1().createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {'p1': 'p1v2', 'p2': 'p2v2'},
      );
      // Workshop corrects v2's deduction (a new formula set for v2 only).
      final edited = WorkshopCatalogue(
        companies: c.companies,
        systems: [
          c.system('sys', '1')!,
          CatalogueSystem(
            companyId: 'co',
            derivedFrom: const SystemVersionKey('sys', '1'),
            definition: _def(
              version: '2',
              approval: FormulaApproval.experimental,
              sashAtFrame: 36,
            ),
          ),
        ],
        profiles: [
          for (final p in c.profiles)
            p.id == 'p1v2'
                ? _profile('p1v2', 'F-1', version: '2', stock: 6000)
                : p,
        ],
      );
      expect(_sash600(edited.system('sys', '1')!.definition), 532);
      expect(_sash600(edited.system('sys', '2')!.definition), 528);
      expect(
        edited
            .profilesOf(const SystemVersionKey('sys', '1'))
            .first
            .stockLengthMm,
        6500,
      );

      // A design saved on v1 keeps v1's formulas in its own snapshot.
      final v1def = edited.system('sys', '1')!.definition;
      final design = GridWindowDesign(
        widthMm: 600,
        heightMm: 600,
        quantity: 1,
        system: v1def.reference,
        columns: [
          GridColumn(
            widthMm: 600,
            rows: [GridRow(heightMm: 600, opening: OpeningMode.tilt)],
          ),
        ],
      );
      final saved = jsonEncode(
        DesignSnapshot.calculate(design, v1def).toJson(),
      );
      final reopened = DesignSnapshot.fromJson(
        jsonDecode(saved) as Map<String, Object?>,
      );
      expect(reopened.system.reference.version, '1');
      expect(reopened.result!.cells.single.sashWidthMm, 532);
    });
  });

  group('rejections', () {
    test('duplicate system ID + version', () {
      expect(
        () => WorkshopCatalogue(
          companies: [_company],
          systems: [
            CatalogueSystem(companyId: 'co', definition: _def()),
            CatalogueSystem(companyId: 'co', definition: _def()),
          ],
          profiles: [],
        ),
        throwsArgumentError,
      );
      expect(
        () => _v1().createSystemVersion(
          'sys',
          fromVersion: '1',
          newVersion: '1',
          profileIds: {'p1': 'a', 'p2': 'b'},
        ),
        throwsArgumentError,
      );
    });

    test('unknown source version, missing profile IDs', () {
      expect(
        () => _v1().createSystemVersion(
          'sys',
          fromVersion: '9',
          newVersion: '2',
          profileIds: {},
        ),
        throwsArgumentError,
      );
      expect(
        () => _v1().createSystemVersion(
          'sys',
          fromVersion: '1',
          newVersion: '2',
          profileIds: {'p1': 'x'},
        ),
        throwsArgumentError,
      );
    });

    test('versions of one system must share one company', () {
      final other = CatalogueCompany(id: 'co2', name: 'Company B');
      expect(
        () => WorkshopCatalogue(
          companies: [_company, other],
          systems: [
            CatalogueSystem(companyId: 'co', definition: _def()),
            CatalogueSystem(
              companyId: 'co2',
              definition: _def(version: '2', company: 'Company B'),
            ),
          ],
          profiles: [],
        ),
        throwsArgumentError,
      );
    });

    test('profile version must exist and be explicit when ambiguous', () {
      final two = _v1().createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {'p1': 'a', 'p2': 'b'},
      );
      expect(
        () => WorkshopCatalogue(
          companies: two.companies,
          systems: two.systems,
          profiles: [_profile('x', 'X')],
        ),
        throwsArgumentError,
        reason: 'two versions exist: the profile must name one',
      );
      expect(
        () => WorkshopCatalogue(
          companies: two.companies,
          systems: two.systems,
          profiles: [_profile('x', 'X', version: '7')],
        ),
        throwsArgumentError,
      );
      // With a single version the link is resolved and stored explicitly.
      expect(_v1().profiles.first.systemVersion, '1');
    });

    test('a version cannot derive from itself', () {
      expect(
        () => CatalogueSystem(
          companyId: 'co',
          derivedFrom: const SystemVersionKey('sys', '1'),
          definition: _def(),
        ),
        throwsArgumentError,
      );
    });

    test('clone of a multi-version system must name the source version', () {
      final two = _v1().createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {'p1': 'a', 'p2': 'b'},
      );
      expect(
        () => two.cloneSystem(
          'sys',
          newId: 'copy',
          newName: 'Copy',
          newVersion: '1',
          profileIds: {'a': 'c1', 'b': 'c2'},
        ),
        throwsArgumentError,
      );
      final cloned = two.cloneSystem(
        'sys',
        sourceVersion: '2',
        newId: 'copy',
        newName: 'Copy',
        newVersion: '1',
        profileIds: {'a': 'c1', 'b': 'c2'},
      );
      final copy = cloned.latestVersion('copy')!;
      expect(copy.derivedFrom, const SystemVersionKey('sys', '2'));
      expect(copy.definition.reference.approval, FormulaApproval.experimental);
      expect(cloned.profilesOf(copy.key).map((p) => p.id), ['c1', 'c2']);
      expect(
        () => two.cloneSystem(
          'sys',
          sourceVersion: '1',
          newId: 'sys',
          newName: 'x',
          newVersion: '3',
          profileIds: {'p1': 'q1', 'p2': 'q2'},
        ),
        throwsArgumentError,
        reason: 'same ID is a new version, not a clone',
      );
    });
  });

  group('JSON format 2 and migration from format 1', () {
    Map<String, Object?> decode(Object json) =>
        jsonDecode(jsonEncode(json)) as Map<String, Object?>;

    /// Exactly what the previous engine wrote (format 1).
    Map<String, Object?> formatOne() => decode({
      'format': 'pvc-diamond-catalogue',
      'version': 1,
      'companies': [
        {'id': 'co', 'name': 'Company A', 'country': 'SY', 'notes': null},
      ],
      'systems': [
        {'companyId': 'co', 'definition': systemDefinitionToJson(_def())},
      ],
      'profiles': [
        {
          'id': 'p1',
          'systemId': 'sys',
          'code': 'F-1',
          'name': 'Profile F-1',
          'role': 'frame',
          'wallThicknessMicrometres': 2800,
          'stockLengthMm': 6500,
          'imageAssetId': null,
        },
      ],
    });

    test('format 1 migrates without losing companies, formulas, profiles', () {
      final old = formatOne();
      final c = WorkshopCatalogue.fromJson(old);
      expect(c.companies.single.country, 'SY');
      expect(c.systems.single.key, const SystemVersionKey('sys', '1'));
      expect(c.systems.single.derivedFrom, isNull);
      expect(
        jsonEncode(systemDefinitionToJson(c.systems.single.definition)),
        jsonEncode((old['systems']! as List).first['definition']),
        reason: 'formula set and provenance byte-identical',
      );
      final p = c.profiles.single;
      expect(
        (p.systemVersion, p.wallThicknessMicrometres, p.stockLengthMm),
        ('1', 2800, 6500),
      );
      final written = c.toJson();
      expect(written['version'], catalogueFormatVersion);
      expect(
        jsonEncode(WorkshopCatalogue.fromJson(decode(written)).toJson()),
        jsonEncode(written),
      );
    });

    test(
      'migrateCatalogueJson is explicit and leaves the current format alone',
      () {
        final migrated = migrateCatalogueJson(formatOne());
        expect(migrated['version'], catalogueFormatVersion);
        expect(
          ((migrated['profiles']! as List).single as Map)['systemVersion'],
          '1',
        );
        final current = decode(_v1().toJson());
        expect(identical(migrateCatalogueJson(current), current), isTrue);
      },
    );

    test('format 2 round trip with several versions is byte-identical', () {
      final c = _v1().createSystemVersion(
        'sys',
        fromVersion: '1',
        newVersion: '2',
        profileIds: {'p1': 'p1v2', 'p2': 'p2v2'},
      );
      final text = jsonEncode(c.toJson());
      final back = WorkshopCatalogue.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(jsonEncode(back.toJson()), text);
      expect(back.latestVersion('sys')!.derivedFrom!.version, '1');
    });

    test(
      'the current format is strict; newer and foreign formats are refused',
      () {
        final ok = decode(_v1().toJson());
        Matcher bad() => throwsFormatException;

        final extra = decode(ok);
        ((extra['profiles']! as List).first as Map)['stockLenghtMm'] = 1;
        expect(() => WorkshopCatalogue.fromJson(extra), bad());

        final missing = decode(ok);
        ((missing['profiles']! as List).first as Map).remove('systemVersion');
        expect(() => WorkshopCatalogue.fromJson(missing), bad());

        final dup = decode(ok);
        (dup['systems']! as List).add((dup['systems']! as List).first);
        expect(() => WorkshopCatalogue.fromJson(dup), bad());

        expect(
          () => WorkshopCatalogue.fromJson(
            decode({...ok, 'version': catalogueFormatVersion + 1}),
          ),
          bad(),
        );
        expect(
          () => WorkshopCatalogue.fromJson(decode({...ok, 'format': 'other'})),
          bad(),
        );

        final orphan = formatOne();
        ((orphan['profiles']! as List).first as Map)['systemId'] = 'nope';
        expect(() => WorkshopCatalogue.fromJson(orphan), bad());
      },
    );
  });
}
