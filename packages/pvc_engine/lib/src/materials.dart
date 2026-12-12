/// Materials layer (roadmap B4 + B5; plan PDF #4, #8). Built ON TOP of a
/// manufacturing calculation: profile lengths per profile code, steel
/// reinforcement pieces and accessory quantities from workshop-entered rules.
/// Nothing here changes the calculation or design snapshots, and nothing is
/// guessed: what cannot be resolved is listed in
/// [MaterialsCalculation.unresolved].
library;

import 'calculation.dart';
import 'formula.dart';
import 'grid.dart';
import 'models.dart';
import 'system_definition.dart';
import 'units.dart';

final _ruleId = RegExp(r'^[A-Za-z0-9_.-]{1,100}$');

void _checkId(String id, String what) {
  if (!_ruleId.hasMatch(id)) throw ArgumentError.value(id, what, 'Invalid ID');
}

void _checkText(String v, String what) {
  if (v.trim().isEmpty || v.length > 200) {
    throw ArgumentError('$what must contain 1–200 characters');
  }
}

Map<String, Object?> _provenanceJson(Provenance p) => {
  'source': p.source,
  'evidence': p.evidence.name,
  'note': p.note,
};

Provenance _provenanceFrom(Object? json) {
  if (json is! Map<String, Object?> || json.length != 3) {
    throw const FormatException('Invalid provenance');
  }
  final source = json['source'];
  final note = json['note'];
  if (source is! String || note is! String) {
    throw const FormatException('Invalid provenance');
  }
  return Provenance(
    source: source,
    evidence: EvidenceLevel.values.firstWhere(
      (e) => e.name == json['evidence'],
      orElse: () => throw const FormatException('Invalid evidence'),
    ),
    note: note,
  );
}

void _exactKeys(Map<String, Object?> json, Set<String> keys, String what) {
  if (json.length != keys.length || !json.keys.toSet().containsAll(keys)) {
    throw FormatException('Invalid $what keys');
  }
}

T _f<T>(Map<String, Object?> o, String k) =>
    o[k] is T ? o[k] as T : throw FormatException('Invalid $k');

// ------------------------------------------------------------------- steel

/// Steel reinforcement inside one PVC profile (Uptime: the profile chooses
/// its steel type). Steel length = finished piece length - [endDeduction]
/// at each end. Pieces shorter than [minPieceLengthMm] get no steel.
final class SteelRule {
  SteelRule({
    required this.id,
    required this.profileId,
    required this.steelCode,
    required this.steelName,
    required this.endDeduction,
    this.minPieceLengthMm,
  }) {
    _checkId(id, 'id');
    _checkId(profileId, 'profileId');
    _checkText(steelCode, 'steelCode');
    _checkText(steelName, 'steelName');
    if (minPieceLengthMm != null &&
        (minPieceLengthMm! <= 0 || minPieceLengthMm! > 100000)) {
      throw ArgumentError.value(minPieceLengthMm, 'minPieceLengthMm');
    }
  }

  final String id;

  /// The CatalogueProfile (of the same system version) it reinforces.
  final String profileId;
  final String steelCode;
  final String steelName;
  final SourcedMm endDeduction;
  final int? minPieceLengthMm;

  SteelRule withProfile(String newProfileId) => SteelRule(
    id: id,
    profileId: newProfileId,
    steelCode: steelCode,
    steelName: steelName,
    endDeduction: SourcedMm(endDeduction.mm, endDeduction.provenance),
    minPieceLengthMm: minPieceLengthMm,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'profileId': profileId,
    'steelCode': steelCode,
    'steelName': steelName,
    'endDeduction': {
      'mm': endDeduction.mm,
      'provenance': _provenanceJson(endDeduction.provenance),
    },
    'minPieceLengthMm': minPieceLengthMm,
  };

  static SteelRule fromJson(Map<String, Object?> json) {
    _exactKeys(json, {
      'id',
      'profileId',
      'steelCode',
      'steelName',
      'endDeduction',
      'minPieceLengthMm',
    }, 'steel rule');
    final d = _f<Map<String, Object?>>(json, 'endDeduction');
    _exactKeys(d, {'mm', 'provenance'}, 'endDeduction');
    try {
      return SteelRule(
        id: _f<String>(json, 'id'),
        profileId: _f<String>(json, 'profileId'),
        steelCode: _f<String>(json, 'steelCode'),
        steelName: _f<String>(json, 'steelName'),
        endDeduction: SourcedMm(
          _f<int>(d, 'mm'),
          _provenanceFrom(d['provenance']),
        ),
        minPieceLengthMm: _f<int?>(json, 'minPieceLengthMm'),
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid steel rule: ${e.message}');
    }
  }
}

// -------------------------------------------------------------- accessories

/// Variables an accessory rule may use, evaluated per cell.
/// Sash variables are only available for opening cells.
final accessoryVocabulary = FormulaVocabulary([
  FormulaVariable('windowWidth', FormulaUnit.mm, 'عرض الشباك'),
  FormulaVariable('windowHeight', FormulaUnit.mm, 'ارتفاع الشباك'),
  FormulaVariable('cellWidth', FormulaUnit.mm, 'عرض الخانة'),
  FormulaVariable('cellHeight', FormulaUnit.mm, 'ارتفاع الخانة'),
  FormulaVariable('sashWidth', FormulaUnit.mm, 'عرض الضلفة'),
  FormulaVariable('sashHeight', FormulaUnit.mm, 'ارتفاع الضلفة'),
  FormulaVariable('sashPerimeter', FormulaUnit.mm, 'محيط الضلفة'),
  FormulaVariable('glassWidth', FormulaUnit.mm, 'عرض الزجاج'),
  FormulaVariable('glassHeight', FormulaUnit.mm, 'ارتفاع الزجاج'),
  FormulaVariable(
    'sashWeightKg',
    FormulaUnit.count,
    'وزن الضلفة مع زجاجها (كغ، مقرّب للأعلى)',
  ),
  // W1.7: window-wide lengths for gaskets, screws and silicone. Added at the
  // end so existing rules and their saved expressions keep their meaning.
  FormulaVariable('framePerimeter', FormulaUnit.mm, 'محيط الحلق الخارجي'),
  FormulaVariable('frameLength', FormulaUnit.mm, 'مجموع أطوال قطع الحلق'),
  FormulaVariable('mullionLength', FormulaUnit.mm, 'مجموع أطوال قطع القاطع'),
  FormulaVariable('glassPerimeter', FormulaUnit.mm, 'محيط زجاج الخانة'),
  FormulaVariable('totalGlassPerimeter', FormulaUnit.mm, 'محيط كل زجاج الشباك'),
  FormulaVariable('sashCount', FormulaUnit.count, 'عدد الضلف في الشباك'),
  FormulaVariable('steelPieces', FormulaUnit.count, 'عدد قطع الحديد في الشباك'),
]);

/// Variables of [accessoryVocabulary] that describe the whole window; they
/// are the only ones available to a [ConsumableScope.window] rule.
const windowVariables = {
  'windowWidth',
  'windowHeight',
  'framePerimeter',
  'frameLength',
  'mullionLength',
  'totalGlassPerimeter',
  'sashCount',
  'steelPieces',
};

/// Consumables use the same variables as accessories.
FormulaVocabulary get consumableVocabulary => accessoryVocabulary;

/// Whether an accessory has its own colour or takes the profile colour of
/// the window (plan #9: handle and hinge covers in the profile colour).
enum AccessoryColour {
  fixed,
  followsProfile;

  String get labelAr => switch (this) {
    AccessoryColour.fixed => 'لون ثابت',
    AccessoryColour.followsProfile => 'بلون القطاع',
  };
}

/// Inclusive range on one vocabulary variable (whole units of that
/// variable). At least one bound.
final class RangeCondition {
  RangeCondition(this.variable, {this.min, this.max}) {
    if (accessoryVocabulary[variable] == null) {
      throw ArgumentError.value(variable, 'variable', 'Unknown variable');
    }
    if (min == null && max == null) throw ArgumentError('Give min or max');
    if (min != null && max != null && min! > max!) {
      throw ArgumentError('min > max');
    }
  }
  final String variable;
  final int? min;
  final int? max;

  bool matches(int value) =>
      (min == null || value >= min!) && (max == null || value <= max!);

  Map<String, Object?> toJson() => {
    'variable': variable,
    'min': min,
    'max': max,
  };

  static RangeCondition fromJson(Map<String, Object?> json) {
    _exactKeys(json, {'variable', 'min', 'max'}, 'condition');
    try {
      return RangeCondition(
        _f<String>(json, 'variable'),
        min: _f<int?>(json, 'min'),
        max: _f<int?>(json, 'max'),
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid condition: ${e.message}');
    }
  }
}

/// "Quantity = formula + condition" (Uptime; plan data model AccessoryRule).
/// Applied to every cell whose opening is in [openings] and whose variables
/// satisfy all [conditions]; [quantity] must yield a whole count.
final class AccessoryRule {
  AccessoryRule({
    required this.id,
    required this.materialCode,
    required this.nameAr,
    required this.unitAr,
    required Set<OpeningMode> openings,
    required this.quantity,
    List<RangeCondition> conditions = const [],
    this.colour = AccessoryColour.fixed,
  }) : openings = Set.unmodifiable(openings),
       conditions = List.unmodifiable(conditions) {
    _checkId(id, 'id');
    _checkText(materialCode, 'materialCode');
    _checkText(nameAr, 'nameAr');
    _checkText(unitAr, 'unitAr');
    if (openings.isEmpty) throw ArgumentError('Choose at least one opening');
    if (quantity.resultUnit != FormulaUnit.count) {
      throw ArgumentError('Accessory quantity must be a count');
    }
    try {
      compiled = quantity.compile(accessoryVocabulary);
    } on FormulaException catch (e) {
      throw ArgumentError('Accessory ${quantity.id}: $e');
    }
  }

  final String id;
  final String materialCode;
  final String nameAr;
  final String unitAr;
  final Set<OpeningMode> openings;
  final List<RangeCondition> conditions;
  final SourcedFormula quantity;
  final AccessoryColour colour;
  late final CompiledFormula compiled;

  Map<String, Object?> toJson() => {
    'id': id,
    'materialCode': materialCode,
    'nameAr': nameAr,
    'unitAr': unitAr,
    'openings': [
      for (final m in OpeningMode.values)
        if (openings.contains(m)) m.name,
    ],
    'conditions': [for (final c in conditions) c.toJson()],
    'quantity': quantity.toJson(),
    'colour': colour.name,
  };

  static AccessoryRule fromJson(Map<String, Object?> json) {
    _exactKeys(json, {
      'id',
      'materialCode',
      'nameAr',
      'unitAr',
      'openings',
      'conditions',
      'quantity',
      'colour',
    }, 'accessory rule');
    try {
      return AccessoryRule(
        id: _f<String>(json, 'id'),
        materialCode: _f<String>(json, 'materialCode'),
        nameAr: _f<String>(json, 'nameAr'),
        unitAr: _f<String>(json, 'unitAr'),
        openings: {
          for (final o in _f<List<Object?>>(json, 'openings'))
            OpeningMode.values.firstWhere(
              (m) => m.name == o,
              orElse: () => throw const FormatException('Invalid opening'),
            ),
        },
        conditions: [
          for (final c in _f<List<Object?>>(json, 'conditions'))
            c is Map<String, Object?>
                ? RangeCondition.fromJson(c)
                : throw const FormatException('Invalid condition'),
        ],
        quantity: SourcedFormula.fromJson(
          _f<Map<String, Object?>>(json, 'quantity'),
        ),
        colour: AccessoryColour.values.firstWhere(
          (c) => c.name == json['colour'],
          orElse: () => throw const FormatException('Invalid colour'),
        ),
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid accessory rule: ${e.message}');
    }
  }
}

// -------------------------------------------------------------- consumables

/// Where a consumable rule is evaluated: once per window, or once per cell
/// whose opening is in the rule's openings.
enum ConsumableScope {
  window,
  cell;

  String get labelAr => switch (this) {
    ConsumableScope.window => 'لكل شباك',
    ConsumableScope.cell => 'لكل خانة',
  };
}

/// Units a consumable rule may use. A metre rule's formula gives a length
/// (mm, e.g. `sashPerimeter`); the others give a plain number of that unit.
const consumableUnits = {
  UsageUnit.metre,
  UsageUnit.piece,
  UsageUnit.kilogram,
  UsageUnit.litre,
};

/// A material consumed in a unit other than whole pieces (plan #10, #11):
/// gasket metres from a perimeter, screws from a formula, silicone from a
/// perimeter. Quantity = formula × (100 + [wastePercent]) / 100, kept as an
/// exact rational in [usageUnit]; it is rounded only when buying
/// ([purchaseList]). Nothing is defaulted: every value comes from the
/// workshop, and a new rule's evidence is «assumption» until its source is
/// entered and verified.
final class ConsumableRule {
  ConsumableRule({
    required this.id,
    required this.materialCode,
    required this.nameAr,
    required this.usageUnit,
    required this.scope,
    required this.quantity,
    required this.wastePercent,
    Set<OpeningMode> openings = const {},
    List<RangeCondition> conditions = const [],
    this.colour = AccessoryColour.fixed,
  }) : openings = Set.unmodifiable(openings),
       conditions = List.unmodifiable(conditions) {
    _checkId(id, 'id');
    _checkText(materialCode, 'materialCode');
    _checkText(nameAr, 'nameAr');
    if (!consumableUnits.contains(usageUnit)) {
      throw ArgumentError.value(usageUnit, 'usageUnit', 'Not a consumable');
    }
    if (wastePercent < 0 || wastePercent > 100) {
      throw ArgumentError.value(wastePercent, 'wastePercent', '0..100');
    }
    switch (scope) {
      case ConsumableScope.cell when openings.isEmpty:
        throw ArgumentError('Choose at least one opening');
      case ConsumableScope.window when openings.isNotEmpty:
        throw ArgumentError('A window rule has no openings');
      default:
    }
    final expected = usageUnit == UsageUnit.metre
        ? FormulaUnit.mm
        : FormulaUnit.count;
    if (quantity.resultUnit != expected) {
      throw ArgumentError(
        'A ${usageUnit.name} rule needs a ${expected.name} formula',
      );
    }
    try {
      compiled = quantity.compile(consumableVocabulary);
    } on FormulaException catch (e) {
      throw ArgumentError('Consumable ${quantity.id}: $e');
    }
    if (scope == ConsumableScope.window) {
      final used = {
        ...compiled.variables,
        for (final c in conditions) c.variable,
      };
      final cellOnly = used.difference(windowVariables);
      if (cellOnly.isNotEmpty) {
        throw ArgumentError(
          'A window rule cannot use cell variables: ${cellOnly.join(', ')}',
        );
      }
    }
  }

  final String id;
  final String materialCode;
  final String nameAr;
  final UsageUnit usageUnit;
  final ConsumableScope scope;

  /// Empty for [ConsumableScope.window].
  final Set<OpeningMode> openings;
  final List<RangeCondition> conditions;

  /// mm for a metre rule, a count otherwise. Its provenance is the rule's.
  final SourcedFormula quantity;

  /// Whole percent added for waste (0–100).
  final int wastePercent;
  final AccessoryColour colour;
  late final CompiledFormula compiled;

  Map<String, Object?> toJson() => {
    'id': id,
    'materialCode': materialCode,
    'nameAr': nameAr,
    'usageUnit': usageUnit.name,
    'scope': scope.name,
    'openings': [
      for (final m in OpeningMode.values)
        if (openings.contains(m)) m.name,
    ],
    'conditions': [for (final c in conditions) c.toJson()],
    'quantity': quantity.toJson(),
    'wastePercent': wastePercent,
    'colour': colour.name,
  };

  static ConsumableRule fromJson(Map<String, Object?> json) {
    _exactKeys(json, {
      'id',
      'materialCode',
      'nameAr',
      'usageUnit',
      'scope',
      'openings',
      'conditions',
      'quantity',
      'wastePercent',
      'colour',
    }, 'consumable rule');
    T pick<T extends Enum>(List<T> values, String key) => values.firstWhere(
      (v) => v.name == json[key],
      orElse: () => throw FormatException('Invalid $key'),
    );
    try {
      return ConsumableRule(
        id: _f<String>(json, 'id'),
        materialCode: _f<String>(json, 'materialCode'),
        nameAr: _f<String>(json, 'nameAr'),
        usageUnit: pick(UsageUnit.values, 'usageUnit'),
        scope: pick(ConsumableScope.values, 'scope'),
        openings: {
          for (final o in _f<List<Object?>>(json, 'openings'))
            OpeningMode.values.firstWhere(
              (m) => m.name == o,
              orElse: () => throw const FormatException('Invalid opening'),
            ),
        },
        conditions: [
          for (final c in _f<List<Object?>>(json, 'conditions'))
            c is Map<String, Object?>
                ? RangeCondition.fromJson(c)
                : throw const FormatException('Invalid condition'),
        ],
        quantity: SourcedFormula.fromJson(
          _f<Map<String, Object?>>(json, 'quantity'),
        ),
        wastePercent: _f<int>(json, 'wastePercent'),
        colour: pick(AccessoryColour.values, 'colour'),
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid consumable rule: ${e.message}');
    }
  }
}

// ---------------------------------------------------------------- results

/// Profile usage for one piece role, by catalogue profile.
final class ProfileLine {
  const ProfileLine({
    required this.profileId,
    required this.code,
    required this.name,
    required this.role,
    required this.pieces,
    required this.totalCutLengthMm,
    required this.stockLengthMm,
  });
  final String profileId;
  final String code;
  final String name;
  final PieceRole role;
  final int pieces;
  final int totalCutLengthMm;

  /// Bar length if known; bar counts need the cutting optimiser (D3).
  final int? stockLengthMm;
}

final class SteelLine {
  const SteelLine({
    required this.ruleId,
    required this.steelCode,
    required this.steelName,
    required this.profileCode,
    required this.lengthMm,
    required this.quantity,
    required this.provenance,
    this.role,
    this.axis,
  });
  final String ruleId;
  final String steelCode;
  final String steelName;
  final String profileCode;
  final int lengthMm;
  final int quantity;

  /// Piece the steel goes into (frame, sash or mullion and its axis).
  final PieceRole? role;
  final PieceAxis? axis;

  /// Where the steel end deduction comes from.
  final Provenance provenance;
}

final class AccessoryLine {
  const AccessoryLine({
    required this.ruleId,
    required this.materialCode,
    required this.nameAr,
    required this.unitAr,
    required this.quantity,
    required this.provenance,
    required this.expression,
    required this.conditionsAr,
    this.colour,
  });
  final String ruleId;
  final String materialCode;
  final String nameAr;
  final String unitAr;

  /// Total for all windows.
  final int quantity;

  /// Source of the rule (the quantity formula's provenance).
  final Provenance provenance;

  /// The quantity formula as written, e.g. `ceil(sashHeight / 500mm)`.
  final String expression;

  /// Openings and conditions of the rule, in Arabic.
  final String conditionsAr;

  /// Profile colour the accessory takes; null for a fixed-colour accessory.
  final String? colour;
}

/// A consumable (gasket, screws, silicone…) for all windows, in the rule's
/// unit, NOT rounded: rounding happens when buying.
final class ConsumableLine {
  const ConsumableLine({
    required this.ruleId,
    required this.materialCode,
    required this.nameAr,
    required this.usageUnit,
    required this.netQuantity,
    required this.wastePercent,
    required this.quantity,
    required this.provenance,
    required this.expression,
    required this.conditionsAr,
    this.colour,
  });
  final String ruleId;
  final String materialCode;
  final String nameAr;
  final UsageUnit usageUnit;

  /// Formula total before waste (metres for a metre rule).
  final Rational netQuantity;
  final int wastePercent;

  /// [netQuantity] × (100 + [wastePercent]) / 100, exact.
  final Rational quantity;
  final Provenance provenance;
  final String expression;

  /// Scope, openings and conditions, in Arabic.
  final String conditionsAr;
  final String? colour;
}

final class MaterialsCalculation {
  const MaterialsCalculation({
    required this.profiles,
    required this.steel,
    required this.accessories,
    required this.unresolved,
    this.consumables = const [],
  });
  final List<ProfileLine> profiles;
  final List<SteelLine> steel;
  final List<AccessoryLine> accessories;

  /// Gaskets, screws, silicone… (W1.7), exact quantities in their units.
  final List<ConsumableLine> consumables;

  /// Arabic, one line per thing that could not be determined.
  final List<String> unresolved;

  bool get isComplete => unresolved.isEmpty;
}

/// A profile as seen by the materials layer (kept minimal so this file does
/// not depend on the catalogue).
final class MaterialProfile {
  const MaterialProfile({
    required this.id,
    required this.code,
    required this.name,
    required this.role,
    required this.stockLengthMm,
    this.weightGramsPerMetre,
  });
  final String id;
  final String code;
  final String name;

  /// Profile weight; needed for the sash weight of hinge rules.
  final int? weightGramsPerMetre;

  /// frame / sash / mullion map to piece roles; other roles are ignored.
  final PieceRole? role;
  final int? stockLengthMm;
}

String _openingAr(OpeningMode m) => switch (m) {
  OpeningMode.fixed => 'ثابت',
  OpeningMode.hingedLeft => 'مفصلي يسار',
  OpeningMode.hingedRight => 'مفصلي يمين',
  OpeningMode.tilt => 'قلّاب',
};

/// Openings and conditions of [rule] in Arabic, for the materials list.
String accessoryConditionsAr(AccessoryRule rule) {
  final parts = <String>[
    [
      for (final m in OpeningMode.values)
        if (rule.openings.contains(m)) _openingAr(m),
    ].join('، '),
    for (final c in rule.conditions)
      '${accessoryVocabulary[c.variable]?.labelAr ?? c.variable} '
          '${switch ((c.min, c.max)) {
            (final a?, final b?) => 'من $a إلى $b',
            (final a?, null) => 'من $a فأكثر',
            (null, final b?) => 'حتى $b',
            _ => '',
          }}',
  ];
  return parts.join(' · ');
}

/// Builds the materials list for [calc] from one system version's
/// [profiles], [steelRules] and [accessoryRules].
///
/// `sashWeightKg` = sash profile weight × sash perimeter + glass weight ×
/// glass area, rounded UP to whole kg (a conservative hinge choice). It
/// needs the sash profile's [MaterialProfile.weightGramsPerMetre] and
/// [glassGramsPerSquareMetre]; without them a rule that uses it is
/// unresolved, never guessed. [profileColour] is the window's profile
/// colour for [AccessoryColour.followsProfile] rules.
///
/// [consumableRules] (W1.7) give exact quantities in their own unit, with
/// waste added and nothing rounded; they share the accessory variables.
MaterialsCalculation calculateMaterials(
  GridWindowCalculation calc, {
  required List<MaterialProfile> profiles,
  List<SteelRule> steelRules = const [],
  List<AccessoryRule> accessoryRules = const [],
  List<ConsumableRule> consumableRules = const [],
  int? glassGramsPerSquareMetre,
  String? profileColour,
}) {
  final unresolved = <String>[];
  String roleAr(PieceRole r) => switch (r) {
    PieceRole.frame => 'الحلق',
    PieceRole.sash => 'الضلفة',
    PieceRole.mullion => 'القاطع',
  };

  // ---- profiles by piece role
  final profileOf = <PieceRole, MaterialProfile>{};
  for (final role in {for (final p in calc.pieces) p.role}) {
    final candidates = profiles.where((p) => p.role == role).toList();
    if (candidates.isEmpty) {
      unresolved.add('لا يوجد قطاع معرّف لدور ${roleAr(role)} في هذا الإصدار.');
    } else if (candidates.length > 1) {
      unresolved.add(
        'أكثر من قطاع لدور ${roleAr(role)} '
        '(${candidates.map((c) => c.code).join('، ')})؛ حدّد واحداً.',
      );
    } else {
      profileOf[role] = candidates.single;
    }
  }
  final profileLines = <ProfileLine>[
    for (final entry in profileOf.entries)
      ProfileLine(
        profileId: entry.value.id,
        code: entry.value.code,
        name: entry.value.name,
        role: entry.key,
        pieces: calc.pieces
            .where((p) => p.role == entry.key)
            .fold(0, (s, p) => s + p.totalQuantity),
        totalCutLengthMm: calc.pieces
            .where((p) => p.role == entry.key)
            .fold(0, (s, p) => s + p.totalCutLengthMm),
        stockLengthMm: entry.value.stockLengthMm,
      ),
  ];

  // ---- steel
  final steel = <SteelLine>[];
  var steelPiecesPerWindow = 0;
  for (final rule in steelRules) {
    final entry = profileOf.entries
        .where((e) => e.value.id == rule.profileId)
        .firstOrNull;
    if (entry == null) continue; // profile not used by this window
    for (final piece in calc.pieces.where((p) => p.role == entry.key)) {
      if (rule.minPieceLengthMm != null &&
          piece.finishedLengthMm < rule.minPieceLengthMm!) {
        continue;
      }
      final length = piece.finishedLengthMm - 2 * rule.endDeduction.mm;
      if (length <= 0) {
        unresolved.add(
          'الحديد ${rule.steelCode}: القطعة ${piece.finishedLengthMm} مم '
          'أقصر من خصم الطرفين.',
        );
        continue;
      }
      steelPiecesPerWindow += piece.quantityPerWindow;
      steel.add(
        SteelLine(
          ruleId: rule.id,
          steelCode: rule.steelCode,
          steelName: rule.steelName,
          profileCode: entry.value.code,
          lengthMm: length,
          quantity: piece.totalQuantity,
          provenance: rule.endDeduction.provenance,
          role: piece.role,
          axis: piece.axis,
        ),
      );
    }
  }

  // ---- sash weight inputs
  final sashProfile = profiles
      .where((p) => p.role == PieceRole.sash)
      .singleOrNull;
  final String? weightMissingAr = switch ((
    sashProfile?.weightGramsPerMetre,
    glassGramsPerSquareMetre,
  )) {
    (_?, _?) => null,
    (null, _) =>
      sashProfile == null
          ? 'لا يوجد قطاع ضلفة واحد معرّف'
          : 'وزن قطاع الضلفة ${sashProfile.code} للمتر غير مدخل',
    (_, null) => 'وزن الزجاج للمتر المربع غير مدخل في الإصدار',
  };
  int? sashWeightKg(GridCellResult cell) {
    final (w, h, gw, gh) = (
      cell.sashWidthMm,
      cell.sashHeightMm,
      cell.glassWidthMm,
      cell.glassHeightMm,
    );
    if (w == null || h == null || weightMissingAr != null) return null;
    // In micrograms: mm × g/m × 1000 and mm² × g/m².
    final micrograms =
        2 * (w + h) * sashProfile!.weightGramsPerMetre! * 1000 +
        gw * gh * glassGramsPerSquareMetre!;
    const perKg = 1000000000;
    return (micrograms + perKg - 1) ~/ perKg;
  }

  // ---- variables: window-wide, then per cell
  int perWindowLength(PieceRole role) => calc.pieces
      .where((p) => p.role == role)
      .fold(0, (s, p) => s + p.finishedLengthMm * p.quantityPerWindow);
  final windowValues = <String, Object>{
    'windowWidth': calc.measuredWidthMm,
    'windowHeight': calc.measuredHeightMm,
    'framePerimeter': 2 * (calc.measuredWidthMm + calc.measuredHeightMm),
    'frameLength': perWindowLength(PieceRole.frame),
    'mullionLength': perWindowLength(PieceRole.mullion),
    'totalGlassPerimeter': calc.cells.fold<int>(
      0,
      (s, c) => s + 2 * (c.glassWidthMm + c.glassHeightMm),
    ),
    'sashCount': calc.cells.where((c) => c.sashWidthMm != null).length,
    'steelPieces': steelPiecesPerWindow,
  };
  Map<String, Object> cellValues(GridCellResult cell) => {
    ...windowValues,
    'cellWidth': cell.spanWidthMm,
    'cellHeight': cell.spanHeightMm,
    'glassWidth': cell.glassWidthMm,
    'glassHeight': cell.glassHeightMm,
    'glassPerimeter': 2 * (cell.glassWidthMm + cell.glassHeightMm),
    'sashWidth': ?cell.sashWidthMm,
    'sashHeight': ?cell.sashHeightMm,
    if ((cell.sashWidthMm, cell.sashHeightMm) case (final w?, final h?))
      'sashPerimeter': 2 * (w + h),
    'sashWeightKg': ?sashWeightKg(cell),
  };
  String missing(String variable) =>
      variable == 'sashWeightKg' && weightMissingAr != null
      ? 'وزن الضلفة غير معروف: $weightMissingAr.'
      : '«$variable» غير متاح.';

  /// null = applies; otherwise a skip (no message) or a failure message.
  ({bool applies, String? problem}) check(
    List<RangeCondition> conditions,
    CompiledFormula formula,
    Map<String, Object> values,
  ) {
    for (final c in conditions) {
      final v = values[c.variable];
      if (v == null) return (applies: false, problem: missing(c.variable));
      if (!c.matches(v as int)) return (applies: false, problem: null);
    }
    final absent = formula.variables
        .where((v) => !values.containsKey(v))
        .firstOrNull;
    if (absent != null) return (applies: false, problem: missing(absent));
    return (applies: true, problem: null);
  }

  String cellWhere(GridCellResult cell) =>
      'عمود ${cell.column + 1} · خانة ${cell.row + 1}';

  // ---- accessories (per cell, then times the window quantity)
  final totals = <String, int>{};
  for (final rule in accessoryRules) {
    var perWindow = 0;
    var failed = false;
    for (final cell in calc.cells) {
      if (!rule.openings.contains(cell.opening)) continue;
      final values = cellValues(cell);
      final where = cellWhere(cell);
      final c = check(rule.conditions, rule.compiled, values);
      if (c.problem != null) {
        unresolved.add('${rule.nameAr} ($where): ${c.problem}');
        failed = true;
        continue;
      }
      if (!c.applies) continue;
      try {
        final q = rule.compiled.evaluate(values).value;
        if (!q.isInteger || q.numerator.isNegative) {
          unresolved.add(
            '${rule.nameAr} ($where): الكمية $q ليست عدداً صحيحاً موجباً؛ '
            'استعمل ceil أو round في المعادلة.',
          );
          failed = true;
          continue;
        }
        perWindow += q.numerator.toInt();
      } on FormulaException catch (e) {
        unresolved.add('${rule.nameAr} ($where): ${e.messageAr}');
        failed = true;
      }
    }
    if (!failed &&
        perWindow > 0 &&
        rule.colour == AccessoryColour.followsProfile &&
        profileColour == null) {
      unresolved.add(
        '${rule.nameAr}: لونه يتبع لون القطاع، ولون القطاع غير محدد.',
      );
      failed = true;
    }
    // A rule that failed anywhere reports no (partial, misleading) total.
    if (!failed) totals[rule.id] = perWindow * calc.windowQuantity;
  }
  final accessories = <AccessoryLine>[
    for (final rule in accessoryRules)
      if (totals[rule.id] case final q? when q > 0)
        AccessoryLine(
          ruleId: rule.id,
          materialCode: rule.materialCode,
          nameAr: rule.nameAr,
          unitAr: rule.unitAr,
          quantity: q,
          provenance: rule.quantity.provenance,
          expression: rule.quantity.expression,
          conditionsAr: accessoryConditionsAr(rule),
          colour: rule.colour == AccessoryColour.followsProfile
              ? profileColour
              : null,
        ),
  ];

  // ---- consumables: exact rationals in the rule's unit, waste added
  final consumables = <ConsumableLine>[];
  final perMetre = Rational.fromInt(1000);
  for (final rule in consumableRules) {
    var perWindow = Rational.fromInt(0);
    var failed = false;
    final places = rule.scope == ConsumableScope.window
        ? [(null, windowValues, 'الشباك')]
        : [
            for (final cell in calc.cells)
              if (rule.openings.contains(cell.opening))
                (cell, cellValues(cell), cellWhere(cell)),
          ];
    for (final (_, values, where) in places) {
      final c = check(rule.conditions, rule.compiled, values);
      if (c.problem != null) {
        unresolved.add('${rule.nameAr} ($where): ${c.problem}');
        failed = true;
        continue;
      }
      if (!c.applies) continue;
      try {
        final q = rule.compiled.evaluate(values).value;
        if (q.numerator.isNegative) {
          unresolved.add('${rule.nameAr} ($where): الكمية $q سالبة.');
          failed = true;
          continue;
        }
        perWindow =
            perWindow + (rule.usageUnit == UsageUnit.metre ? q / perMetre : q);
      } on FormulaException catch (e) {
        unresolved.add('${rule.nameAr} ($where): ${e.messageAr}');
        failed = true;
      }
    }
    if (failed || perWindow.isZero) continue;
    if (rule.colour == AccessoryColour.followsProfile &&
        profileColour == null) {
      unresolved.add(
        '${rule.nameAr}: لونه يتبع لون القطاع، ولون القطاع غير محدد.',
      );
      continue;
    }
    final net = perWindow * Rational.fromInt(calc.windowQuantity);
    consumables.add(
      ConsumableLine(
        ruleId: rule.id,
        materialCode: rule.materialCode,
        nameAr: rule.nameAr,
        usageUnit: rule.usageUnit,
        netQuantity: net,
        wastePercent: rule.wastePercent,
        quantity:
            net *
            Rational(BigInt.from(100 + rule.wastePercent), BigInt.from(100)),
        provenance: rule.quantity.provenance,
        expression: rule.quantity.expression,
        conditionsAr: consumableConditionsAr(rule),
        colour: rule.colour == AccessoryColour.followsProfile
            ? profileColour
            : null,
      ),
    );
  }

  return MaterialsCalculation(
    profiles: List.unmodifiable(profileLines),
    steel: List.unmodifiable(steel),
    accessories: List.unmodifiable(accessories),
    consumables: List.unmodifiable(consumables),
    unresolved: List.unmodifiable(unresolved),
  );
}

String _conditionsAr(List<RangeCondition> conditions) => [
  for (final c in conditions)
    '${accessoryVocabulary[c.variable]?.labelAr ?? c.variable} '
        '${switch ((c.min, c.max)) {
          (final a?, final b?) => 'من $a إلى $b',
          (final a?, null) => 'من $a فأكثر',
          (null, final b?) => 'حتى $b',
          _ => '',
        }}',
].join(' · ');

/// Scope, openings, waste and conditions of [rule] in Arabic.
String consumableConditionsAr(ConsumableRule rule) => [
  rule.scope == ConsumableScope.window
      ? rule.scope.labelAr
      : '${rule.scope.labelAr}: ${[for (final m in OpeningMode.values)
          if (rule.openings.contains(m)) _openingAr(m)].join('، ')}',
  'هالك ${rule.wastePercent}%',
  if (rule.conditions.isNotEmpty) _conditionsAr(rule.conditions),
].join(' · ');
