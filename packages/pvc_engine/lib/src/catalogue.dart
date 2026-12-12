import 'models.dart';
import 'serialization.dart';
import 'system_definition.dart';
import 'calculation.dart';
import 'golden_examples.dart';
import 'grid.dart';
import 'materials.dart';
import 'system_formulas.dart';

/// Current catalogue JSON format. Older formats are migrated on load:
/// 1 (one entry per system ID, profiles linked by ID only) and
/// 2 (versioned systems without authored formulas),
/// 3 (formulas, but no golden examples or approval record),
/// 4 (no steel or accessory rules),
/// 5 (no profile weight, glass weight or accessory colour rule),
/// 6 (no consumable rules: gasket, screws, silicone).
const catalogueFormatVersion = 7;
const _keep = Object();
const _catalogueFormat = 'pvc-diamond-catalogue';

void _name(String value, String field) {
  if (value.trim().isEmpty || value.length > 200) {
    throw ArgumentError('$field must contain 1–200 characters');
  }
}

void _id(String value) {
  if (!RegExp(r'^[A-Za-z0-9_-]{1,200}$').hasMatch(value)) {
    throw ArgumentError('Invalid stable ID');
  }
}

enum ProfileRole { frame, sash, mullion, bead, threshold, extension }

/// Identifies ONE version of a system: the stable system ID plus the version
/// label stored in its formula set (`SystemReference.id` / `.version`).
final class SystemVersionKey {
  const SystemVersionKey(this.systemId, this.version);
  final String systemId;
  final String version;

  Map<String, Object?> toJson() => {'systemId': systemId, 'version': version};

  @override
  bool operator ==(Object other) =>
      other is SystemVersionKey &&
      other.systemId == systemId &&
      other.version == version;

  @override
  int get hashCode => Object.hash(systemId, version);

  @override
  String toString() => '$systemId@$version';
}

final class CatalogueCompany {
  CatalogueCompany({
    required this.id,
    required this.name,
    this.country,
    this.notes,
  }) {
    _id(id);
    _name(name, 'name');
  }
  final String id;
  final String name;
  final String? country;
  final String? notes;
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'country': country,
    'notes': notes,
  };
}

/// One VERSION of a system. Several entries may share the stable [id]; each
/// carries its own formulas and provenance and is never changed by later
/// versions. [derivedFrom] records lineage (new version or clone source).
///
/// [formulas] are AUTHORED expressions for this version (unique IDs, each
/// checked against its target's vocabulary). They are for authoring and
/// trial only; manufacturing still uses [definition]'s deductions.
final class CatalogueSystem {
  CatalogueSystem({
    required this.companyId,
    required this.definition,
    this.derivedFrom,
    List<SystemFormula> formulas = const [],
    List<GoldenExample> examples = const [],
    List<SteelRule> steelRules = const [],
    List<AccessoryRule> accessoryRules = const [],
    List<ConsumableRule> consumableRules = const [],
    this.approvedBy,
    this.glassGramsPerSquareMetre,
  }) : formulas = List.unmodifiable(formulas),
       examples = List.unmodifiable(examples),
       steelRules = List.unmodifiable(steelRules),
       accessoryRules = List.unmodifiable(accessoryRules),
       consumableRules = List.unmodifiable(consumableRules) {
    _id(companyId);
    _id(definition.reference.id);
    _name(definition.reference.systemName, 'system name');
    _name(definition.reference.version, 'version');
    if (derivedFrom == key) {
      throw ArgumentError('A system version cannot derive from itself');
    }
    final ids = <String>{};
    for (final f in formulas) {
      if (!ids.add(f.id)) {
        throw ArgumentError('Duplicate formula ID ${f.id} in $key');
      }
    }
    final exampleIds = <String>{};
    for (final e in examples) {
      if (!exampleIds.add(e.id)) {
        throw ArgumentError('Duplicate example ID ${e.id} in $key');
      }
    }
    final ruleIds = <String>{};
    for (final id in [
      ...steelRules.map((r) => r.id),
      ...accessoryRules.map((r) => r.id),
      ...consumableRules.map((r) => r.id),
    ]) {
      if (!ruleIds.add(id)) {
        throw ArgumentError('Duplicate material rule ID $id in $key');
      }
    }
    if (glassGramsPerSquareMetre case final g? when g <= 0 || g > 200000) {
      throw ArgumentError.value(g, 'glassGramsPerSquareMetre', '1..200000');
    }
    if (approvedBy != null) {
      _name(approvedBy!, 'approvedBy');
      if (definition.reference.approval != FormulaApproval.approved) {
        throw ArgumentError('approvedBy is only for approved versions');
      }
    }
  }
  final String companyId;
  final SystemDefinition definition;
  final SystemVersionKey? derivedFrom;
  final List<SystemFormula> formulas;

  /// Measured cases this version must reproduce (roadmap B3).
  final List<GoldenExample> examples;

  /// Steel reinforcement per profile of this version (roadmap B4, #4).
  final List<SteelRule> steelRules;

  /// Accessory quantity rules (roadmap B5, #8).
  final List<AccessoryRule> accessoryRules;

  /// Consumables measured in metres, pieces, kg or litres (W1.7, #10, #11).
  final List<ConsumableRule> consumableRules;

  /// Who approved this version (null for experimental versions and for
  /// versions approved before format 4).
  final String? approvedBy;

  /// Weight of this version's standard glazing, grams per m² (e.g. 20000 for
  /// 4-16-4). Used only for the sash weight of accessory rules; null means
  /// unknown, never a default.
  final int? glassGramsPerSquareMetre;

  /// Every example against the deductions and each authored formula.
  List<ExampleCheck> verify() => checkExamples(definition, examples, formulas);

  /// Use this instead of calling the constructor again when changing one
  /// field: it keeps every other field, including [formulas].
  CatalogueSystem copyWith({
    String? companyId,
    SystemDefinition? definition,
    SystemVersionKey? derivedFrom,
    List<SystemFormula>? formulas,
    List<GoldenExample>? examples,
    List<SteelRule>? steelRules,
    List<AccessoryRule>? accessoryRules,
    List<ConsumableRule>? consumableRules,
    Object? glassGramsPerSquareMetre = _keep,
  }) => CatalogueSystem(
    companyId: companyId ?? this.companyId,
    definition: definition ?? this.definition,
    derivedFrom: derivedFrom ?? this.derivedFrom,
    formulas: formulas ?? this.formulas,
    examples: examples ?? this.examples,
    steelRules: steelRules ?? this.steelRules,
    accessoryRules: accessoryRules ?? this.accessoryRules,
    consumableRules: consumableRules ?? this.consumableRules,
    approvedBy: approvedBy,
    glassGramsPerSquareMetre: identical(glassGramsPerSquareMetre, _keep)
        ? this.glassGramsPerSquareMetre
        : glassGramsPerSquareMetre as int?,
  );

  SystemFormula? formula(String id) {
    for (final f in formulas) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// Stable system identity shared by all its versions.
  String get id => definition.reference.id;
  String get version => definition.reference.version;
  SystemVersionKey get key => SystemVersionKey(id, version);

  Map<String, Object?> toJson() => {
    'companyId': companyId,
    'derivedFrom': derivedFrom?.toJson(),
    'definition': systemDefinitionToJson(definition),
    'formulas': [for (final f in formulas) f.toJson()],
    'examples': [for (final e in examples) e.toJson()],
    'steelRules': [for (final r in steelRules) r.toJson()],
    'accessoryRules': [for (final r in accessoryRules) r.toJson()],
    'consumableRules': [for (final r in consumableRules) r.toJson()],
    'approvedBy': approvedBy,
    'glassGramsPerSquareMetre': glassGramsPerSquareMetre,
  };
}

/// Thickness is integer micrometres; stock length is integer millimetres.
/// Null means unknown. Images are portable asset IDs, never filesystem paths.
///
/// [systemVersion] links the profile to one system version. Inside a
/// [WorkshopCatalogue] it is always set: a profile constructed without it is
/// accepted only when its system has exactly one version, and the catalogue
/// stores the resolved value. With several versions it must be explicit.
final class CatalogueProfile {
  CatalogueProfile({
    required this.id,
    required this.systemId,
    required this.code,
    required this.name,
    required this.role,
    this.systemVersion,
    this.wallThicknessMicrometres,
    this.stockLengthMm,
    this.imageAssetId,
    this.weightGramsPerMetre,
  }) {
    for (final e in {
      'id': id,
      'systemId': systemId,
      'code': code,
      'name': name,
    }.entries) {
      _name(e.value, e.key);
    }
    _id(id);
    _id(systemId);
    if (systemVersion != null) _name(systemVersion!, 'systemVersion');
    if ((wallThicknessMicrometres != null && wallThicknessMicrometres! <= 0) ||
        (stockLengthMm != null && stockLengthMm! <= 0)) {
      throw ArgumentError('Known dimensions must be positive');
    }
    if ((stockLengthMm ?? 1) > 100000 ||
        (wallThicknessMicrometres ?? 1) > 100000) {
      throw ArgumentError('Dimension exceeds catalogue limit');
    }
    if (imageAssetId != null &&
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(imageAssetId!)) {
      throw ArgumentError('Image must be a portable asset ID');
    }
    if (weightGramsPerMetre case final w? when w <= 0 || w > 100000) {
      throw ArgumentError.value(w, 'weightGramsPerMetre', '1..100000');
    }
  }
  final String id, systemId, code, name;
  final String? systemVersion;
  final ProfileRole role;
  final int? wallThicknessMicrometres, stockLengthMm;
  final String? imageAssetId;

  /// Profile weight in grams per metre (catalogue value); null = unknown.
  final int? weightGramsPerMetre;

  /// The system version this profile belongs to (set inside a catalogue).
  SystemVersionKey get systemKey {
    final v = systemVersion;
    if (v == null) throw StateError('Profile $id has no resolved version');
    return SystemVersionKey(systemId, v);
  }

  CatalogueProfile _with({
    String? id,
    String? systemId,
    String? systemVersion,
  }) => CatalogueProfile(
    id: id ?? this.id,
    systemId: systemId ?? this.systemId,
    systemVersion: systemVersion ?? this.systemVersion,
    code: code,
    name: name,
    role: role,
    wallThicknessMicrometres: wallThicknessMicrometres,
    stockLengthMm: stockLengthMm,
    imageAssetId: imageAssetId,
    weightGramsPerMetre: weightGramsPerMetre,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'systemId': systemId,
    'systemVersion': systemVersion,
    'code': code,
    'name': name,
    'role': role.name,
    'wallThicknessMicrometres': wallThicknessMicrometres,
    'stockLengthMm': stockLengthMm,
    'imageAssetId': imageAssetId,
    'weightGramsPerMetre': weightGramsPerMetre,
  };
}

final class WorkshopCatalogue {
  factory WorkshopCatalogue({
    required List<CatalogueCompany> companies,
    required List<CatalogueSystem> systems,
    required List<CatalogueProfile> profiles,
  }) {
    // Resolve profiles that omit their version (only unambiguous cases).
    final versionsById = <String, List<String>>{};
    for (final s in systems) {
      versionsById.putIfAbsent(s.id, () => []).add(s.version);
    }
    final resolved = [
      for (final p in profiles)
        if (p.systemVersion != null)
          p
        else
          switch (versionsById[p.systemId]) {
            null => throw ArgumentError('Missing system: ${p.systemId}'),
            [final only] => p._with(systemVersion: only),
            _ => throw ArgumentError(
              'Profile ${p.id} must name a version of ${p.systemId}',
            ),
          },
    ];
    return WorkshopCatalogue._(companies, systems, resolved);
  }

  WorkshopCatalogue._(
    List<CatalogueCompany> companies,
    List<CatalogueSystem> systems,
    List<CatalogueProfile> profiles,
  ) : companies = List.unmodifiable(companies),
      systems = List.unmodifiable(systems),
      profiles = List.unmodifiable(profiles) {
    void unique<T>(Iterable<T> keys, String what) {
      final seen = <T>{};
      for (final k in keys) {
        if (!seen.add(k)) throw ArgumentError('Duplicate $what: $k');
      }
    }

    unique(companies.map((e) => e.id), 'ID');
    unique(systems.map((e) => e.key), 'system version');
    unique(profiles.map((e) => e.id), 'ID');

    final companyById = {for (final c in companies) c.id: c};
    final companyOfSystem = <String, String>{};
    for (final s in systems) {
      final company = companyById[s.companyId];
      if (company == null) {
        throw ArgumentError('Missing company: ${s.companyId}');
      }
      if (company.name != s.definition.reference.companyName) {
        throw ArgumentError('Company name mismatch');
      }
      final owner = companyOfSystem.putIfAbsent(s.id, () => s.companyId);
      if (owner != s.companyId) {
        throw ArgumentError('All versions of ${s.id} must share one company');
      }
    }

    final keys = systems.map((s) => s.key).toSet();
    final codes = <String>{};
    for (final p in profiles) {
      if (!keys.contains(p.systemKey)) {
        throw ArgumentError('Missing system version: ${p.systemKey}');
      }
      if (!codes.add('${p.systemKey}\u0000${p.code}')) {
        throw ArgumentError('Duplicate profile code');
      }
    }
    for (final s in systems) {
      final ids = {
        for (final p in profiles)
          if (p.systemKey == s.key) p.id,
      };
      for (final r in s.steelRules) {
        if (!ids.contains(r.profileId)) {
          throw ArgumentError(
            'Steel rule ${r.id} refers to a profile outside ${s.key}',
          );
        }
      }
    }
  }

  final List<CatalogueCompany> companies;

  /// Every system VERSION, in creation order.
  final List<CatalogueSystem> systems;
  final List<CatalogueProfile> profiles;

  /// Stable system IDs in order of first appearance.
  List<String> get systemIds =>
      List.unmodifiable({for (final s in systems) s.id}.toList());

  /// Versions of [systemId] in creation order (oldest first).
  List<CatalogueSystem> versionsOf(String systemId) =>
      List.unmodifiable(systems.where((s) => s.id == systemId));

  /// The newest version of [systemId], or null if unknown.
  CatalogueSystem? latestVersion(String systemId) {
    final v = versionsOf(systemId);
    return v.isEmpty ? null : v.last;
  }

  CatalogueSystem? system(String systemId, String version) {
    for (final s in systems) {
      if (s.id == systemId && s.version == version) return s;
    }
    return null;
  }

  /// Profiles of exactly one system version.
  List<CatalogueProfile> profilesOf(SystemVersionKey key) =>
      List.unmodifiable(profiles.where((p) => p.systemKey == key));

  Map<String, Object?> toJson() => {
    'format': _catalogueFormat,
    'version': catalogueFormatVersion,
    'companies': companies.map((e) => e.toJson()).toList(),
    'systems': systems.map((e) => e.toJson()).toList(),
    'profiles': profiles.map((e) => e.toJson()).toList(),
  };

  /// Reads format 2, or migrates format 1 (see [migrateCatalogueJson]).
  /// Format 2 is strict: unknown or missing keys are rejected.
  factory WorkshopCatalogue.fromJson(Map<String, Object?> json) {
    final doc = migrateCatalogueJson(json);
    T field<T>(Map<String, Object?> o, String k) {
      if (!o.containsKey(k) || o[k] is! T) throw FormatException('Invalid $k');
      return o[k] as T;
    }

    void exactKeys(Map<String, Object?> o, Set<String> keys, String what) {
      final extra = o.keys.toSet().difference(keys);
      final missing = keys.difference(o.keys.toSet());
      if (extra.isNotEmpty || missing.isNotEmpty) {
        throw FormatException(
          'Invalid $what keys: unknown $extra, missing $missing',
        );
      }
    }

    List<Map<String, Object?>> rows(String key) => [
      for (final r in field<List<Object?>>(doc, key))
        if (r is Map<String, Object?>)
          r
        else
          throw FormatException('Invalid $key row'),
    ];

    exactKeys(doc, {
      'format',
      'version',
      'companies',
      'systems',
      'profiles',
    }, 'catalogue');
    try {
      return WorkshopCatalogue(
        companies: [
          for (final r in rows('companies'))
            (() {
              exactKeys(r, {'id', 'name', 'country', 'notes'}, 'company');
              return CatalogueCompany(
                id: field<String>(r, 'id'),
                name: field<String>(r, 'name'),
                country: field<String?>(r, 'country'),
                notes: field<String?>(r, 'notes'),
              );
            })(),
        ],
        systems: [
          for (final r in rows('systems'))
            (() {
              exactKeys(r, {
                'companyId',
                'derivedFrom',
                'definition',
                'formulas',
                'examples',
                'steelRules',
                'accessoryRules',
                'consumableRules',
                'approvedBy',
                'glassGramsPerSquareMetre',
              }, 'system');
              final from = field<Map<String, Object?>?>(r, 'derivedFrom');
              if (from != null) {
                exactKeys(from, {'systemId', 'version'}, 'derivedFrom');
              }
              return CatalogueSystem(
                companyId: field<String>(r, 'companyId'),
                derivedFrom: from == null
                    ? null
                    : SystemVersionKey(
                        field<String>(from, 'systemId'),
                        field<String>(from, 'version'),
                      ),
                definition: systemDefinitionFromJson(
                  field<Map<String, Object?>>(r, 'definition'),
                ),
                formulas: [
                  for (final f in field<List<Object?>>(r, 'formulas'))
                    if (f is Map<String, Object?>)
                      SystemFormula.fromJson(f)
                    else
                      throw const FormatException('Invalid formula row'),
                ],
                examples: [
                  for (final e in field<List<Object?>>(r, 'examples'))
                    if (e is Map<String, Object?>)
                      GoldenExample.fromJson(e)
                    else
                      throw const FormatException('Invalid example row'),
                ],
                steelRules: [
                  for (final x in field<List<Object?>>(r, 'steelRules'))
                    if (x is Map<String, Object?>)
                      SteelRule.fromJson(x)
                    else
                      throw const FormatException('Invalid steel rule row'),
                ],
                accessoryRules: [
                  for (final x in field<List<Object?>>(r, 'accessoryRules'))
                    if (x is Map<String, Object?>)
                      AccessoryRule.fromJson(x)
                    else
                      throw const FormatException('Invalid accessory row'),
                ],
                consumableRules: [
                  for (final x in field<List<Object?>>(r, 'consumableRules'))
                    if (x is Map<String, Object?>)
                      ConsumableRule.fromJson(x)
                    else
                      throw const FormatException('Invalid consumable row'),
                ],
                approvedBy: field<String?>(r, 'approvedBy'),
                glassGramsPerSquareMetre: field<int?>(
                  r,
                  'glassGramsPerSquareMetre',
                ),
              );
            })(),
        ],
        profiles: [
          for (final r in rows('profiles'))
            (() {
              exactKeys(r, {
                'id',
                'systemId',
                'systemVersion',
                'code',
                'name',
                'role',
                'wallThicknessMicrometres',
                'stockLengthMm',
                'imageAssetId',
                'weightGramsPerMetre',
              }, 'profile');
              return CatalogueProfile(
                id: field<String>(r, 'id'),
                systemId: field<String>(r, 'systemId'),
                systemVersion: field<String>(r, 'systemVersion'),
                code: field<String>(r, 'code'),
                name: field<String>(r, 'name'),
                role: ProfileRole.values.firstWhere(
                  (v) => v.name == field<String>(r, 'role'),
                  orElse: () =>
                      throw const FormatException('Unknown profile role'),
                ),
                wallThicknessMicrometres: field<int?>(
                  r,
                  'wallThicknessMicrometres',
                ),
                stockLengthMm: field<int?>(r, 'stockLengthMm'),
                imageAssetId: field<String?>(r, 'imageAssetId'),
                weightGramsPerMetre: field<int?>(r, 'weightGramsPerMetre'),
              );
            })(),
        ],
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid catalogue: $e');
    }
  }

  /// Creates [newVersion] of [systemId] from [fromVersion]: same stable ID and
  /// company, copied formulas WITH their provenance, approval reset to
  /// experimental, lineage recorded, and copies of that version's profiles
  /// under the new version (new IDs from [profileIds], one per profile). The
  /// source version and its profiles are untouched.
  WorkshopCatalogue createSystemVersion(
    String systemId, {
    required String fromVersion,
    required String newVersion,
    required Map<String, String> profileIds,
  }) {
    final source = system(systemId, fromVersion);
    if (source == null) {
      throw ArgumentError('Unknown source version $systemId@$fromVersion');
    }
    return _copy(
      source,
      newId: systemId,
      newName: source.definition.reference.systemName,
      newVersion: newVersion,
      profileIds: profileIds,
    );
  }

  /// Copies one version into a NEW system identity (a separate system).
  /// [sourceVersion] is required when the source has several versions.
  /// IDs are supplied by the caller's ID service.
  WorkshopCatalogue cloneSystem(
    String sourceId, {
    required String newId,
    required String newName,
    required String newVersion,
    required Map<String, String> profileIds,
    String? sourceVersion,
  }) {
    final versions = versionsOf(sourceId);
    if (versions.isEmpty) throw ArgumentError('Unknown source system');
    final CatalogueSystem source;
    if (sourceVersion != null) {
      source =
          system(sourceId, sourceVersion) ??
          (throw ArgumentError('Unknown source version'));
    } else if (versions.length == 1) {
      source = versions.single;
    } else {
      throw ArgumentError('Choose which version of $sourceId to clone');
    }
    if (newId != sourceId && systemIds.contains(newId)) {
      throw ArgumentError('System ID already exists: $newId');
    }
    if (newId == sourceId) {
      throw ArgumentError(
        'A clone needs a new system ID; use createSystemVersion',
      );
    }
    return _copy(
      source,
      newId: newId,
      newName: newName,
      newVersion: newVersion,
      profileIds: profileIds,
    );
  }

  /// Adds or replaces (same ID) an authored formula in one system version.
  /// Approved versions are frozen: create a new version first.
  WorkshopCatalogue putFormula(SystemVersionKey key, SystemFormula formula) =>
      _editFormulas(key, (list) {
        final i = list.indexWhere((f) => f.id == formula.id);
        if (i < 0) {
          list.add(formula);
        } else {
          list[i] = formula;
        }
      });

  /// Removes an authored formula from one (non-approved) system version.
  WorkshopCatalogue removeFormula(SystemVersionKey key, String formulaId) =>
      _editFormulas(key, (list) {
        final before = list.length;
        list.removeWhere((f) => f.id == formulaId);
        if (list.length == before) {
          throw ArgumentError('Unknown formula $formulaId in $key');
        }
      });

  /// Adds or replaces (same ID) a golden example in one (non-approved)
  /// system version.
  WorkshopCatalogue putExample(SystemVersionKey key, GoldenExample example) =>
      _editVersion(key, (s) {
        final list = [...s.examples];
        final i = list.indexWhere((e) => e.id == example.id);
        if (i < 0) {
          list.add(example);
        } else {
          list[i] = example;
        }
        return s.copyWith(examples: list);
      });

  WorkshopCatalogue removeExample(SystemVersionKey key, String exampleId) =>
      _editVersion(key, (s) {
        final list = [...s.examples]..removeWhere((e) => e.id == exampleId);
        if (list.length == s.examples.length) {
          throw ArgumentError('Unknown example $exampleId in $key');
        }
        return s.copyWith(examples: list);
      });

  /// Adds or replaces (same ID) a steel rule in one experimental version.
  WorkshopCatalogue putSteelRule(SystemVersionKey key, SteelRule rule) =>
      _editVersion(key, (s) {
        final list = [...s.steelRules];
        final i = list.indexWhere((r) => r.id == rule.id);
        i < 0 ? list.add(rule) : list[i] = rule;
        return s.copyWith(steelRules: list);
      });

  /// Adds or replaces (same ID) an accessory rule in one experimental version.
  WorkshopCatalogue putAccessoryRule(
    SystemVersionKey key,
    AccessoryRule rule,
  ) => _editVersion(key, (s) {
    final list = [...s.accessoryRules];
    final i = list.indexWhere((r) => r.id == rule.id);
    i < 0 ? list.add(rule) : list[i] = rule;
    return s.copyWith(accessoryRules: list);
  });

  /// Adds or replaces (same ID) a consumable rule in one experimental
  /// version.
  WorkshopCatalogue putConsumableRule(
    SystemVersionKey key,
    ConsumableRule rule,
  ) => _editVersion(key, (s) {
    final list = [...s.consumableRules];
    final i = list.indexWhere((r) => r.id == rule.id);
    i < 0 ? list.add(rule) : list[i] = rule;
    return s.copyWith(consumableRules: list);
  });

  /// Removes a steel, accessory or consumable rule by ID from one
  /// experimental version.
  WorkshopCatalogue removeMaterialRule(SystemVersionKey key, String ruleId) =>
      _editVersion(key, (s) {
        final steel = [...s.steelRules]..removeWhere((r) => r.id == ruleId);
        final acc = [...s.accessoryRules]..removeWhere((r) => r.id == ruleId);
        final con = [...s.consumableRules]..removeWhere((r) => r.id == ruleId);
        if (steel.length == s.steelRules.length &&
            acc.length == s.accessoryRules.length &&
            con.length == s.consumableRules.length) {
          throw ArgumentError('Unknown rule $ruleId in $key');
        }
        return s.copyWith(
          steelRules: steel,
          accessoryRules: acc,
          consumableRules: con,
        );
      });

  /// Sets (or clears with null) the standard glazing weight of one
  /// experimental version.
  WorkshopCatalogue setGlassWeight(SystemVersionKey key, int? gramsPerM2) =>
      _editVersion(
        key,
        (s) => s.copyWith(glassGramsPerSquareMetre: gramsPerM2),
      );

  /// Materials (profiles, steel, accessories) for [calc] using version [key].
  /// [profileColour] is the window's profile colour for accessories that
  /// follow it.
  MaterialsCalculation materialsFor(
    SystemVersionKey key,
    GridWindowCalculation calc, {
    String? profileColour,
  }) {
    final s = system(key.systemId, key.version);
    if (s == null) throw ArgumentError('Unknown system version $key');
    return calculateMaterials(
      calc,
      profiles: [
        for (final p in profilesOf(key))
          MaterialProfile(
            id: p.id,
            code: p.code,
            name: p.name,
            role: switch (p.role) {
              ProfileRole.frame => PieceRole.frame,
              ProfileRole.sash => PieceRole.sash,
              ProfileRole.mullion => PieceRole.mullion,
              _ => null,
            },
            stockLengthMm: p.stockLengthMm,
            weightGramsPerMetre: p.weightGramsPerMetre,
          ),
      ],
      steelRules: s.steelRules,
      accessoryRules: s.accessoryRules,
      consumableRules: s.consumableRules,
      glassGramsPerSquareMetre: s.glassGramsPerSquareMetre,
      profileColour: profileColour,
    );
  }

  /// Reasons (Arabic) why [key] cannot be approved; empty means approvable:
  /// every formula value verified, examples cover [requiredExampleTargets],
  /// every example passes against the deductions and every authored formula,
  /// and every authored formula names its reviewer.
  List<String> approvalBlockers(SystemVersionKey key) {
    final s = system(key.systemId, key.version);
    if (s == null) return ['الإصدار غير موجود.'];
    final reasons = <String>[];
    if (s.definition.reference.approval == FormulaApproval.approved) {
      reasons.add('الإصدار معتمد مسبقاً.');
    }
    for (final e in s.definition.formulaProvenance.entries) {
      if (!e.value.isVerified) {
        reasons.add(
          'قيمة «${formulaLabelAr(e.key)}» غير موثّقة '
          '(${evidenceLabelAr(e.value.evidence)}).',
        );
      }
    }
    final covered = {for (final e in s.examples) e.target};
    for (final t in requiredExampleTargets.difference(covered)) {
      reasons.add('لا يوجد مثال ذهبي لـ «${t.labelAr}».');
    }
    for (final c in s.verify()) {
      if (!c.passed) {
        reasons.add(
          'المثال ${c.example.id} (${c.rule}): المتوقع ${c.example.expectedMm}، '
          'الناتج ${c.actualMm ?? c.problem}.',
        );
      }
    }
    for (final f in s.formulas) {
      if (f.formula.reviewedBy == null) {
        reasons.add('المعادلة ${f.id} بلا مراجِع.');
      }
    }
    for (final r in s.steelRules) {
      if (!r.endDeduction.provenance.isVerified) {
        reasons.add('خصم الحديد ${r.steelCode} (${r.id}) غير موثّق.');
      }
    }
    for (final r in s.accessoryRules) {
      if (!r.quantity.provenance.isVerified) {
        reasons.add('قاعدة الإكسسوار ${r.nameAr} (${r.id}) غير موثّقة.');
      }
      if (r.quantity.reviewedBy == null) {
        reasons.add('قاعدة الإكسسوار ${r.nameAr} (${r.id}) بلا مراجِع.');
      }
    }
    for (final r in s.consumableRules) {
      if (!r.quantity.provenance.isVerified) {
        reasons.add('قاعدة المادة ${r.nameAr} (${r.id}) غير موثّقة.');
      }
      if (r.quantity.reviewedBy == null) {
        reasons.add('قاعدة المادة ${r.nameAr} (${r.id}) بلا مراجِع.');
      }
    }
    return reasons;
  }

  /// Approves one version when [approvalBlockers] is empty; otherwise throws
  /// [ApprovalRefused] with the reasons. Only this version changes.
  WorkshopCatalogue approveVersion(
    SystemVersionKey key, {
    required String approvedBy,
  }) {
    final reasons = approvalBlockers(key);
    if (reasons.isNotEmpty) throw ApprovalRefused(reasons);
    final s = system(key.systemId, key.version)!;
    final json = systemDefinitionToJson(s.definition);
    (json['reference']! as Map<String, Object?>)['approval'] =
        FormulaApproval.approved.name;
    final approved = CatalogueSystem(
      companyId: s.companyId,
      derivedFrom: s.derivedFrom,
      definition: systemDefinitionFromJson(json),
      formulas: s.formulas,
      examples: s.examples,
      steelRules: s.steelRules,
      accessoryRules: s.accessoryRules,
      consumableRules: s.consumableRules,
      approvedBy: approvedBy,
      glassGramsPerSquareMetre: s.glassGramsPerSquareMetre,
    );
    return WorkshopCatalogue(
      companies: companies,
      systems: [for (final x in systems) x.key == key ? approved : x],
      profiles: profiles,
    );
  }

  WorkshopCatalogue _editVersion(
    SystemVersionKey key,
    CatalogueSystem Function(CatalogueSystem) edit,
  ) {
    final target = system(key.systemId, key.version);
    if (target == null) throw ArgumentError('Unknown system version $key');
    if (target.definition.reference.approval == FormulaApproval.approved) {
      throw ArgumentError(
        'Version $key is approved and frozen; create a new version to edit',
      );
    }
    final edited = edit(target);
    return WorkshopCatalogue(
      companies: companies,
      systems: [for (final s in systems) s.key == key ? edited : s],
      profiles: profiles,
    );
  }

  WorkshopCatalogue _editFormulas(
    SystemVersionKey key,
    void Function(List<SystemFormula>) edit,
  ) {
    final target = system(key.systemId, key.version);
    if (target == null) throw ArgumentError('Unknown system version $key');
    if (target.definition.reference.approval == FormulaApproval.approved) {
      throw ArgumentError(
        'Version $key is approved and frozen; create a new version to edit',
      );
    }
    final list = [...target.formulas];
    edit(list);
    return WorkshopCatalogue(
      companies: companies,
      systems: [
        for (final s in systems) s.key == key ? s.copyWith(formulas: list) : s,
      ],
      profiles: profiles,
    );
  }

  WorkshopCatalogue _copy(
    CatalogueSystem source, {
    required String newId,
    required String newName,
    required String newVersion,
    required Map<String, String> profileIds,
  }) {
    final originals = profilesOf(source.key);
    if (profileIds.length != originals.length ||
        !originals.every((p) => profileIds.containsKey(p.id))) {
      throw ArgumentError('Supply exactly one new ID per profile');
    }
    final json = systemDefinitionToJson(source.definition);
    final ref = json['reference']! as Map<String, Object?>;
    ref['id'] = newId;
    ref['systemName'] = newName;
    ref['version'] = newVersion;
    ref['approval'] = FormulaApproval.experimental.name;
    return WorkshopCatalogue(
      companies: companies,
      systems: [
        ...systems,
        CatalogueSystem(
          companyId: source.companyId,
          derivedFrom: source.key,
          definition: systemDefinitionFromJson(json),
          // Independent copies: same expressions, IDs, versions, provenance.
          formulas: [
            for (final f in source.formulas) SystemFormula.fromJson(f.toJson()),
          ],
          examples: [
            for (final e in source.examples) GoldenExample.fromJson(e.toJson()),
          ],
          steelRules: [
            for (final r in source.steelRules)
              r.withProfile(profileIds[r.profileId]!),
          ],
          accessoryRules: [
            for (final r in source.accessoryRules)
              AccessoryRule.fromJson(r.toJson()),
          ],
          consumableRules: [
            for (final r in source.consumableRules)
              ConsumableRule.fromJson(r.toJson()),
          ],
          glassGramsPerSquareMetre: source.glassGramsPerSquareMetre,
          // A copy is experimental, so it has no approver.
        ),
      ],
      profiles: [
        ...profiles,
        for (final p in originals)
          p._with(
            id: profileIds[p.id],
            systemId: newId,
            systemVersion: newVersion,
          ),
      ],
    );
  }
}

/// Converts a catalogue document of any supported format version into the
/// current format, without changing companies, formulas or profiles.
///
/// Format 4 -> 5: each system version gains empty steel/accessory rules.
/// Format 3 -> 4: each system version gains `examples: []`, `approvedBy: null`.
/// Format 2 -> 3: each system version gains `formulas: []`.
/// Format 1 -> 2: every system becomes version-keyed with `derivedFrom: null`;
/// each profile gets the version of its system (format 1 allowed exactly one
/// entry per system ID, so this is unambiguous). Unknown keys in format 1 are
/// dropped, matching how format 1 was read. Throws [FormatException] for
/// other formats or newer versions.
Map<String, Object?> migrateCatalogueJson(Map<String, Object?> json) {
  if (json['format'] != _catalogueFormat) {
    throw const FormatException('Not a PVC DIAMOND catalogue');
  }
  final version = json['version'];
  if (version == catalogueFormatVersion) return json;
  if (version is! int || version < 1 || version > catalogueFormatVersion) {
    throw FormatException('Unsupported catalogue version $version');
  }
  // Each step takes exactly the previous format, so older files chain.
  final steps = <Map<String, Object?> Function(Map<String, Object?>)>[
    _formatOneToTwo,
    _formatTwoToThree,
    _formatThreeToFour,
    _formatFourToFive,
    _formatFiveToSix,
    _formatSixToSeven,
  ];
  var doc = json;
  for (final step in steps.skip(version - 1)) {
    doc = step(doc);
  }
  return doc;
}

/// Format 6 -> 7: each system version gains empty `consumableRules`.
/// Prices are not in the catalogue (they belong to purchase conversions),
/// so nothing else changes and nothing is guessed.
Map<String, Object?> _formatSixToSeven(Map<String, Object?> json) {
  final systems = json['systems'];
  if (systems is! List<Object?>) throw const FormatException('Invalid systems');
  return {
    ...json,
    'version': 7,
    'systems': [
      for (final s in systems)
        if (s is Map<String, Object?>)
          s.containsKey('consumableRules')
              ? throw const FormatException('Format 6 has no consumable rules')
              : {...s, 'consumableRules': <Object?>[]}
        else
          throw const FormatException('Invalid systems row'),
    ],
  };
}

/// Format 5 -> 6: systems gain `glassGramsPerSquareMetre: null`, each
/// accessory rule gains `colour: fixed`, profiles gain
/// `weightGramsPerMetre: null`. Nothing is guessed.
Map<String, Object?> _formatFiveToSix(Map<String, Object?> json) {
  final systems = json['systems'];
  final profiles = json['profiles'];
  if (systems is! List<Object?> || profiles is! List<Object?>) {
    throw const FormatException('Invalid systems or profiles');
  }
  Map<String, Object?> rule(Object? r) => r is Map<String, Object?>
      ? (r.containsKey('colour')
            ? throw const FormatException('Format 5 has no accessory colour')
            : {...r, 'colour': AccessoryColour.fixed.name})
      : throw const FormatException('Invalid accessory row');
  return {
    ...json,
    'version': 6,
    'systems': [
      for (final s in systems)
        if (s is Map<String, Object?>)
          s.containsKey('glassGramsPerSquareMetre')
              ? throw const FormatException('Format 5 has no glass weight')
              : {
                  ...s,
                  'glassGramsPerSquareMetre': null,
                  if (s['accessoryRules'] case final List<Object?> rules)
                    'accessoryRules': [for (final r in rules) rule(r)],
                }
        else
          throw const FormatException('Invalid systems row'),
    ],
    'profiles': [
      for (final p in profiles)
        if (p is Map<String, Object?>)
          p.containsKey('weightGramsPerMetre')
              ? throw const FormatException('Format 5 has no profile weight')
              : {...p, 'weightGramsPerMetre': null}
        else
          throw const FormatException('Invalid profiles row'),
    ],
  };
}

/// Format 4 -> 5: each system version gains empty `steelRules` and
/// `accessoryRules`.
Map<String, Object?> _formatFourToFive(Map<String, Object?> json) {
  final systems = json['systems'];
  if (systems is! List<Object?>) throw const FormatException('Invalid systems');
  return {
    ...json,
    'version': 5,
    'systems': [
      for (final s in systems)
        if (s is Map<String, Object?>)
          (s.containsKey('steelRules') || s.containsKey('accessoryRules'))
              ? throw const FormatException('Format 4 has no material rules')
              : {...s, 'steelRules': <Object?>[], 'accessoryRules': <Object?>[]}
        else
          throw const FormatException('Invalid systems row'),
    ],
  };
}

/// Format 3 -> 4: each system version gains `examples: []` and
/// `approvedBy: null` (approvals made before format 4 have no recorded
/// approver).
Map<String, Object?> _formatThreeToFour(Map<String, Object?> json) {
  final systems = json['systems'];
  if (systems is! List<Object?>) throw const FormatException('Invalid systems');
  return {
    ...json,
    'version': 4,
    'systems': [
      for (final s in systems)
        if (s is Map<String, Object?>)
          (s.containsKey('examples') || s.containsKey('approvedBy'))
              ? throw const FormatException('Format 3 has no examples')
              : {...s, 'examples': <Object?>[], 'approvedBy': null}
        else
          throw const FormatException('Invalid systems row'),
    ],
  };
}

/// Thrown by [WorkshopCatalogue.approveVersion] with Arabic reasons.
final class ApprovalRefused implements Exception {
  ApprovalRefused(List<String> reasons) : reasons = List.unmodifiable(reasons);
  final List<String> reasons;
  @override
  String toString() => 'ApprovalRefused: ${reasons.join(' | ')}';
}

/// Format 2 -> 3: every system version gets an empty `formulas` list.
/// Nothing else changes (format 2 was already strict).
Map<String, Object?> _formatTwoToThree(Map<String, Object?> json) {
  final systems = json['systems'];
  if (systems is! List<Object?>) throw const FormatException('Invalid systems');
  return {
    ...json,
    'version': 3,
    'systems': [
      for (final s in systems)
        if (s is Map<String, Object?>)
          s.containsKey('formulas')
              ? throw const FormatException('Format 2 has no formulas')
              : {...s, 'formulas': <Object?>[]}
        else
          throw const FormatException('Invalid systems row'),
    ],
  };
}

Map<String, Object?> _formatOneToTwo(Map<String, Object?> json) {
  List<Map<String, Object?>> rows(String key) {
    final list = json[key];
    if (list is! List<Object?>) throw FormatException('Invalid $key');
    return [
      for (final r in list)
        if (r is Map<String, Object?>)
          r
        else
          throw FormatException('Invalid $key row'),
    ];
  }

  final systems = rows('systems');
  final versionOf = <String, String>{};
  for (final s in systems) {
    final def = s['definition'];
    final ref = def is Map<String, Object?> ? def['reference'] : null;
    final id = ref is Map<String, Object?> ? ref['id'] : null;
    final v = ref is Map<String, Object?> ? ref['version'] : null;
    if (id is! String || v is! String) {
      throw const FormatException('Invalid system reference');
    }
    if (versionOf.containsKey(id)) {
      throw FormatException('Duplicate ID: $id');
    }
    versionOf[id] = v;
  }
  return {
    'format': _catalogueFormat,
    'version': 2,
    'companies': [
      for (final c in rows('companies'))
        {
          'id': c['id'],
          'name': c['name'],
          'country': c['country'],
          'notes': c['notes'],
        },
    ],
    'systems': [
      for (final s in systems)
        {
          'companyId': s['companyId'],
          'derivedFrom': null,
          'definition': s['definition'],
        },
    ],
    'profiles': [
      for (final p in rows('profiles'))
        {
          'id': p['id'],
          'systemId': p['systemId'],
          'systemVersion':
              versionOf[p['systemId']] ??
              (throw FormatException('Missing system: ${p['systemId']}')),
          'code': p['code'],
          'name': p['name'],
          'role': p['role'],
          'wallThicknessMicrometres': p['wallThicknessMicrometres'],
          'stockLengthMm': p['stockLengthMm'],
          'imageAssetId': p['imageAssetId'],
        },
    ],
  };
}
