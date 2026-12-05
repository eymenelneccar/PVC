import 'dart:convert';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

WorkshopCatalogue fixture() => WorkshopCatalogue(
  companies: [
    CatalogueCompany(
      id: 'c',
      name: experimentalAtlantik750.reference.companyName,
    ),
  ],
  systems: [
    CatalogueSystem(companyId: 'c', definition: experimentalAtlantik750),
  ],
  profiles: [
    CatalogueProfile(
      id: 'p',
      systemId: experimentalAtlantik750.reference.id,
      code: 'test-only',
      name: 'Test frame',
      role: ProfileRole.frame,
    ),
  ],
);
void main() {
  test('company mismatch and unsafe IDs and oversized stock rejected', () {
    final a = fixture();
    expect(
      () => WorkshopCatalogue(
        companies: [CatalogueCompany(id: 'c', name: 'Other')],
        systems: a.systems,
        profiles: a.profiles,
      ),
      throwsArgumentError,
    );
    expect(
      () => CatalogueCompany(id: 'bad\n1', name: 'Name'),
      throwsArgumentError,
    );
    expect(
      () => CatalogueProfile(
        id: 'x',
        systemId: 's',
        code: 'x',
        name: 'x',
        role: ProfileRole.frame,
        stockLengthMm: 999999999,
      ),
      throwsArgumentError,
    );
    expect(
      () => a.cloneSystem(
        'missing',
        newId: 'copy',
        newName: 'Copy',
        newVersion: '1',
        profileIds: {},
      ),
      throwsArgumentError,
    );
  });
  test('JSON duplicate IDs and duplicate codes rejected', () {
    final j = fixture().toJson();
    (j['companies'] as List).add((j['companies'] as List).first);
    expect(() => WorkshopCatalogue.fromJson(j), throwsFormatException);
    final a = fixture();
    final p = a.profiles.single;
    expect(
      () => WorkshopCatalogue(
        companies: a.companies,
        systems: a.systems,
        profiles: [
          p,
          CatalogueProfile(
            id: 'other',
            systemId: p.systemId,
            code: p.code,
            name: 'Other',
            role: p.role,
          ),
        ],
      ),
      throwsArgumentError,
    );
  });
  test('approved clone resets approval and preserves provenance', () {
    final a = fixture();
    final json = systemDefinitionToJson(a.systems.single.definition);
    (json['reference'] as Map)['approval'] = 'approved';
    for (final value in json.values) {
      if (value is Map && value['provenance'] is Map) {
        (value['provenance'] as Map)['evidence'] = 'workshopVerified';
      }
    }
    final approved = systemDefinitionFromJson(json);
    final c = WorkshopCatalogue(
      companies: a.companies,
      systems: [CatalogueSystem(companyId: 'c', definition: approved)],
      profiles: a.profiles,
    );
    final copy = c
        .cloneSystem(
          approved.reference.id,
          newId: 'copy',
          newName: 'Copy',
          newVersion: '1',
          profileIds: {'p': 'p2'},
        )
        .systems
        .last
        .definition;
    expect(copy.reference.approval, FormulaApproval.experimental);
    expect(
      systemDefinitionToJson(copy)['sashDeductionAtFrame'],
      json['sashDeductionAtFrame'],
    );
  });

  test('deterministic round trip preserves unknown dimensions', () {
    final text = jsonEncode(fixture().toJson());
    final copy = WorkshopCatalogue.fromJson(
      jsonDecode(text) as Map<String, Object?>,
    );
    expect(jsonEncode(copy.toJson()), text);
    expect(copy.profiles.single.stockLengthMm, isNull);
  });
  test('clone separates identities and preserves experimental formulas', () {
    final a = fixture();
    final b = a.cloneSystem(
      a.systems.single.id,
      newId: 'copy',
      newName: 'Copy',
      newVersion: '1',
      profileIds: {'p': 'p2'},
    );
    expect(
      b.systems.last.definition.reference.approval,
      FormulaApproval.experimental,
    );
    expect(b.profiles.last.id, 'p2');
    expect(b.profiles.last.systemId, 'copy');
    expect(a.systems.length, 1);
    expect(
      sashFinishedSpan(
        b.systems.last.definition,
        spanMm: 600,
        start: BoundaryKind.frame,
        end: BoundaryKind.frame,
      ),
      532,
    );
    expect(
      mullionFinishedLength(
        b.systems.last.definition,
        spanMm: 1500,
        start: BoundaryKind.frame,
        end: BoundaryKind.frame,
      ),
      1422,
    );
  });
  test('duplicates and missing relationships rejected', () {
    final a = fixture();
    expect(
      () => WorkshopCatalogue(
        companies: [...a.companies, ...a.companies],
        systems: a.systems,
        profiles: a.profiles,
      ),
      throwsArgumentError,
    );
    expect(
      () => WorkshopCatalogue(
        companies: [],
        systems: a.systems,
        profiles: a.profiles,
      ),
      throwsArgumentError,
    );
    expect(
      () => WorkshopCatalogue(
        companies: a.companies,
        systems: [],
        profiles: a.profiles,
      ),
      throwsArgumentError,
    );
    expect(
      () => a.cloneSystem(
        a.systems.single.id,
        newId: a.systems.single.id,
        newName: 'x',
        newVersion: '2',
        profileIds: {'p': 'p2'},
      ),
      throwsArgumentError,
    );
  });
  test('invalid import, dimensions and image paths rejected', () {
    final j = fixture().toJson();
    j['version'] = 99;
    expect(() => WorkshopCatalogue.fromJson(j), throwsFormatException);
    expect(
      () => CatalogueProfile(
        id: 'x',
        systemId: 's',
        code: 'x',
        name: 'x',
        role: ProfileRole.frame,
        stockLengthMm: 0,
      ),
      throwsArgumentError,
    );
    expect(
      () => CatalogueProfile(
        id: 'x',
        systemId: 's',
        code: 'x',
        name: 'x',
        role: ProfileRole.frame,
        imageAssetId: '../secret',
      ),
      throwsArgumentError,
    );
    final k = fixture().toJson();
    (k['profiles'] as List).first['role'] = 'unknown';
    expect(() => WorkshopCatalogue.fromJson(k), throwsFormatException);
  });
  test('collections immutable', () {
    expect(() => fixture().companies.clear(), throwsUnsupportedError);
  });
}
