import 'dart:convert';
import 'calculation.dart';
import 'formula_calculation.dart';
import 'grid.dart';
import 'models.dart';
import 'system_definition.dart';

/// Version of the JSON contract. Bump on any incompatible change and add a
/// migration; readers reject versions they do not know.
const engineContractVersion = 1;

/// Bump whenever calculation semantics change. Missing legacy versions use 0.
const engineAlgorithmVersion = 1;

typedef Json = Map<String, Object?>;

// ------------------------------------------------------------------ helpers

Never _bad(String what) => throw FormatException('Invalid engine JSON: $what');

T _field<T>(Json json, String key) {
  if (!json.containsKey(key)) _bad('missing "$key"');
  final value = json[key];
  if (value is! T) _bad('"$key" must be $T, got ${value.runtimeType}');
  return value;
}

int _int(Json json, String key) {
  final v = json[key];
  if (v is int) return v;
  _bad('"$key" must be an integer');
}

int? _intOrNull(Json json, String key) {
  if (!json.containsKey(key)) _bad('missing "$key"');
  final v = json[key];
  if (v == null || v is int) return v as int?;
  _bad('"$key" must be an integer or null');
}

Json _obj(Json json, String key) => _asJson(_field<Object>(json, key), key);

Json _asJson(Object? value, String what) {
  if (value is Map && value.keys.every((k) => k is String)) {
    return value.cast<String, Object?>();
  }
  _bad('$what must be an object');
}

List<Json> _list(Json json, String key) => [
  for (final (i, e) in _field<List<Object?>>(json, key).indexed)
    _asJson(e, '$key[$i]'),
];

E _enum<E extends Enum>(List<E> values, Json json, String key) {
  final name = _field<String>(json, key);
  for (final v in values) {
    if (v.name == name) return v;
  }
  _bad('unknown $key "$name"');
}

void _checkContract(Json json, String type) {
  final version = _int(json, 'contract');
  if (version != engineContractVersion) {
    _bad('unsupported contract version $version');
  }
  final actual = _field<String>(json, 'type');
  if (actual != type) _bad('expected type "$type", got "$actual"');
}

Json _header(String type) => {'contract': engineContractVersion, 'type': type};

// -------------------------------------------------------- system reference

Json systemReferenceToJson(SystemReference r) => {
  'id': r.id,
  'companyName': r.companyName,
  'systemName': r.systemName,
  'version': r.version,
  'approval': r.approval.name,
};

SystemReference systemReferenceFromJson(Json json) => SystemReference(
  id: _field<String>(json, 'id'),
  companyName: _field<String>(json, 'companyName'),
  systemName: _field<String>(json, 'systemName'),
  version: _field<String>(json, 'version'),
  approval: _enum(FormulaApproval.values, json, 'approval'),
);

// ------------------------------------------------------- system definition

Json _provenanceToJson(Provenance p) => {
  'source': p.source,
  'evidence': p.evidence.name,
  'note': p.note,
};

Provenance _provenanceFromJson(Json json) => Provenance(
  source: _field<String>(json, 'source'),
  evidence: _enum(EvidenceLevel.values, json, 'evidence'),
  note: _field<String>(json, 'note'),
);

Json _mmToJson(SourcedMm v) => {
  'mm': v.mm,
  'provenance': _provenanceToJson(v.provenance),
};

SourcedMm _mmFromJson(Json json) =>
    SourcedMm(_int(json, 'mm'), _provenanceFromJson(_obj(json, 'provenance')));

Json _angleToJson(SourcedAngle v) => {
  'degrees': v.degrees,
  'provenance': _provenanceToJson(v.provenance),
};

SourcedAngle _angleFromJson(Json json) => SourcedAngle(
  _int(json, 'degrees'),
  _provenanceFromJson(_obj(json, 'provenance')),
);

/// Full formula snapshot. Openings are written in enum order for stability.
Json systemDefinitionToJson(SystemDefinition s) => {
  ..._header('systemDefinition'),
  'reference': systemReferenceToJson(s.reference),
  'supportedOpenings': [
    for (final m in OpeningMode.values)
      if (s.supportedOpenings.contains(m)) m.name,
  ],
  'frameCornerAngle': _angleToJson(s.frameCornerAngle),
  'sashCornerAngle': _angleToJson(s.sashCornerAngle),
  'mullionEndAngle': _angleToJson(s.mullionEndAngle),
  'sashDeductionAtFrame': _mmToJson(s.sashDeductionAtFrame),
  'sashDeductionAtMullion': _mmToJson(s.sashDeductionAtMullion),
  'mullionDeductionAtFrame': _mmToJson(s.mullionDeductionAtFrame),
  'mullionDeductionAtMullion': _mmToJson(s.mullionDeductionAtMullion),
  'sashGlassDeductionPerSide': _mmToJson(s.sashGlassDeductionPerSide),
  'fixedGlassDeductionAtFrame': switch (s.fixedGlassDeductionAtFrame) {
    final v? => _mmToJson(v),
    null => null,
  },
  'fixedGlassDeductionAtMullion': switch (s.fixedGlassDeductionAtMullion) {
    final v? => _mmToJson(v),
    null => null,
  },
  'weldAllowancePerWeldedEnd': _mmToJson(s.weldAllowancePerWeldedEnd),
};

SystemDefinition systemDefinitionFromJson(Json json) {
  _checkContract(json, 'systemDefinition');
  SourcedMm? optionalMm(String key) {
    if (!json.containsKey(key)) _bad('missing "$key"');
    final v = json[key];
    return v == null ? null : _mmFromJson(_asJson(v, key));
  }

  final openings = <OpeningMode>{};
  for (final name in _field<List<Object?>>(json, 'supportedOpenings')) {
    openings.add(
      OpeningMode.values.firstWhere(
        (m) => m.name == name,
        orElse: () => _bad('unknown opening "$name"'),
      ),
    );
  }
  try {
    return SystemDefinition(
      reference: systemReferenceFromJson(_obj(json, 'reference')),
      supportedOpenings: openings,
      frameCornerAngle: _angleFromJson(_obj(json, 'frameCornerAngle')),
      sashCornerAngle: _angleFromJson(_obj(json, 'sashCornerAngle')),
      mullionEndAngle: _angleFromJson(_obj(json, 'mullionEndAngle')),
      sashDeductionAtFrame: _mmFromJson(_obj(json, 'sashDeductionAtFrame')),
      sashDeductionAtMullion: _mmFromJson(_obj(json, 'sashDeductionAtMullion')),
      mullionDeductionAtFrame: _mmFromJson(
        _obj(json, 'mullionDeductionAtFrame'),
      ),
      mullionDeductionAtMullion: _mmFromJson(
        _obj(json, 'mullionDeductionAtMullion'),
      ),
      sashGlassDeductionPerSide: _mmFromJson(
        _obj(json, 'sashGlassDeductionPerSide'),
      ),
      fixedGlassDeductionAtFrame: optionalMm('fixedGlassDeductionAtFrame'),
      fixedGlassDeductionAtMullion: optionalMm('fixedGlassDeductionAtMullion'),
      weldAllowancePerWeldedEnd: _mmFromJson(
        _obj(json, 'weldAllowancePerWeldedEnd'),
      ),
    );
  } on ArgumentError catch (e) {
    _bad('system definition rejected: ${e.message}');
  }
}

// ------------------------------------------------------------------ design

Json gridDesignToJson(GridWindowDesign d) => {
  ..._header('gridWindowDesign'),
  'widthMm': d.widthMm,
  'heightMm': d.heightMm,
  'quantity': d.quantity,
  'system': systemReferenceToJson(d.system),
  'columns': [
    for (final c in d.columns)
      {
        'widthMm': c.widthMm,
        'rows': [
          for (final r in c.rows)
            {'heightMm': r.heightMm, 'opening': r.opening.name},
        ],
      },
  ],
};

GridWindowDesign gridDesignFromJson(Json json) {
  _checkContract(json, 'gridWindowDesign');
  try {
    return GridWindowDesign(
      widthMm: _int(json, 'widthMm'),
      heightMm: _int(json, 'heightMm'),
      quantity: _int(json, 'quantity'),
      system: systemReferenceFromJson(_obj(json, 'system')),
      columns: [
        for (final c in _list(json, 'columns'))
          GridColumn(
            widthMm: _int(c, 'widthMm'),
            rows: [
              for (final r in _list(c, 'rows'))
                GridRow(
                  heightMm: _int(r, 'heightMm'),
                  opening: _enum(OpeningMode.values, r, 'opening'),
                ),
            ],
          ),
      ],
    );
  } on ArgumentError catch (e) {
    _bad('design rejected: ${e.message}');
  }
}

// ----------------------------------------------------------------- results

Json gridCalculationToJson(GridWindowCalculation c) => {
  ..._header('gridWindowCalculation'),
  'measuredWidthMm': c.measuredWidthMm,
  'measuredHeightMm': c.measuredHeightMm,
  'windowQuantity': c.windowQuantity,
  'system': systemReferenceToJson(c.system),
  'cells': [
    for (final x in c.cells)
      {
        'column': x.column,
        'row': x.row,
        'opening': x.opening.name,
        'spanWidthMm': x.spanWidthMm,
        'spanHeightMm': x.spanHeightMm,
        'sashWidthMm': x.sashWidthMm,
        'sashHeightMm': x.sashHeightMm,
        'glassWidthMm': x.glassWidthMm,
        'glassHeightMm': x.glassHeightMm,
      },
  ],
  'pieces': [
    for (final p in c.pieces)
      {
        'role': p.role.name,
        'axis': p.axis.name,
        'finishedLengthMm': p.finishedLengthMm,
        'cutLengthMm': p.cutLengthMm,
        'startAngleDegrees': p.startAngleDegrees,
        'endAngleDegrees': p.endAngleDegrees,
        'quantityPerWindow': p.quantityPerWindow,
        'totalQuantity': p.totalQuantity,
      },
  ],
  'glass': [
    for (final g in c.glass)
      {
        'location': g.location.name,
        'widthMm': g.widthMm,
        'heightMm': g.heightMm,
        'quantityPerWindow': g.quantityPerWindow,
        'totalQuantity': g.totalQuantity,
      },
  ],
  'notCalculated': [
    for (final m in UncalculatedMaterial.values)
      if (c.notCalculated.contains(m)) m.name,
  ],
  // Written only for formula-path results, so fixed-number results keep
  // exactly the JSON they always had.
  if (c.formulaTrace case final t?) 'formulaTrace': t.toJson(),
};

GridWindowCalculation gridCalculationFromJson(Json json) {
  _checkContract(json, 'gridWindowCalculation');
  final notCalculated = <UncalculatedMaterial>{};
  for (final name in _field<List<Object?>>(json, 'notCalculated')) {
    notCalculated.add(
      UncalculatedMaterial.values.firstWhere(
        (m) => m.name == name,
        orElse: () => _bad('unknown material "$name"'),
      ),
    );
  }
  return GridWindowCalculation(
    measuredWidthMm: _int(json, 'measuredWidthMm'),
    measuredHeightMm: _int(json, 'measuredHeightMm'),
    windowQuantity: _int(json, 'windowQuantity'),
    system: systemReferenceFromJson(_obj(json, 'system')),
    cells: List.unmodifiable([
      for (final x in _list(json, 'cells'))
        GridCellResult(
          column: _int(x, 'column'),
          row: _int(x, 'row'),
          opening: _enum(OpeningMode.values, x, 'opening'),
          spanWidthMm: _int(x, 'spanWidthMm'),
          spanHeightMm: _int(x, 'spanHeightMm'),
          sashWidthMm: _intOrNull(x, 'sashWidthMm'),
          sashHeightMm: _intOrNull(x, 'sashHeightMm'),
          glassWidthMm: _int(x, 'glassWidthMm'),
          glassHeightMm: _int(x, 'glassHeightMm'),
        ),
    ]),
    pieces: List.unmodifiable([
      for (final p in _list(json, 'pieces'))
        CutPiece(
          role: _enum(PieceRole.values, p, 'role'),
          axis: _enum(PieceAxis.values, p, 'axis'),
          finishedLengthMm: _int(p, 'finishedLengthMm'),
          cutLengthMm: _int(p, 'cutLengthMm'),
          startAngleDegrees: _int(p, 'startAngleDegrees'),
          endAngleDegrees: _int(p, 'endAngleDegrees'),
          quantityPerWindow: _int(p, 'quantityPerWindow'),
          totalQuantity: _int(p, 'totalQuantity'),
        ),
    ]),
    glass: List.unmodifiable([
      for (final g in _list(json, 'glass'))
        GlassPane(
          location: _enum(GlassLocation.values, g, 'location'),
          widthMm: _int(g, 'widthMm'),
          heightMm: _int(g, 'heightMm'),
          quantityPerWindow: _int(g, 'quantityPerWindow'),
          totalQuantity: _int(g, 'totalQuantity'),
        ),
    ]),
    notCalculated: Set.unmodifiable(notCalculated),
    formulaTrace: json.containsKey('formulaTrace')
        ? FormulaTrace.fromJson(json['formulaTrace'])
        : null,
  );
}

// ---------------------------------------------------------------- snapshot

/// What a saved order stores: the input, the exact formula set used, and the
/// result produced at that time. Later catalogue edits never change it.
///
/// [formulas] (plan W1.4) is the authored [FormulaSet] the result was
/// calculated with; null means the fixed numbers only, which is also what a
/// snapshot written before formulas existed reads as. A snapshot with
/// formulas is recalculated with those same formulas.
final class DesignSnapshot {
  DesignSnapshot({
    required this.design,
    required this.system,
    this.result,
    this.algorithmVersion = engineAlgorithmVersion,
    this.formulas,
  }) {
    final a = design.system;
    final b = system.reference;
    if (a.id != b.id || a.version != b.version || a.approval != b.approval) {
      throw ArgumentError('Snapshot design and system reference differ.');
    }
    if (algorithmVersion < 0) throw ArgumentError('Invalid algorithm version');
    if (formulas != null && algorithmVersion < 1) {
      throw ArgumentError('Formulas need algorithm version 1 or later.');
    }
    if (result != null) {
      _validateResult(design, result!);
      if ((result!.formulaTrace == null) != (formulas == null)) {
        throw ArgumentError(
          'Snapshot result and formulas disagree on the formula path.',
        );
      }
    }
    if (result != null && algorithmVersion == engineAlgorithmVersion) {
      final expected = calculateGridWindow(design, system, formulas: formulas);
      if (jsonEncode(gridCalculationToJson(result!)) !=
          jsonEncode(gridCalculationToJson(expected))) {
        throw ArgumentError(
          'Snapshot result does not match its design and formulas.',
        );
      }
    }
  }

  /// Calculates now and captures everything. Throws [EngineRejection] (or
  /// [FormulaRejection] with [formulas]) when the design cannot be
  /// calculated; use the constructor to store a design without a result.
  factory DesignSnapshot.calculate(
    GridWindowDesign design,
    SystemDefinition system, {
    FormulaSet? formulas,
  }) => DesignSnapshot(
    design: design,
    system: system,
    formulas: formulas,
    result: calculateGridWindow(design, system, formulas: formulas),
  );

  final GridWindowDesign design;
  final SystemDefinition system;
  final GridWindowCalculation? result;
  final int algorithmVersion;

  /// The authored formulas used; null = fixed numbers only.
  final FormulaSet? formulas;

  /// `formulas` is written only when present, so a fixed-number snapshot
  /// keeps exactly its earlier JSON.
  Json toJson() => {
    ..._header('designSnapshot'),
    'algorithmVersion': algorithmVersion,
    'design': gridDesignToJson(design),
    'system': systemDefinitionToJson(system),
    if (formulas case final f?) 'formulas': f.toJson(),
    'result': switch (result) {
      final r? => gridCalculationToJson(r),
      null => null,
    },
  };

  static DesignSnapshot fromJson(Json json) {
    _checkContract(json, 'designSnapshot');
    if (!json.containsKey('result')) _bad('missing "result"');
    final result = json['result'];
    try {
      return DesignSnapshot(
        algorithmVersion: json.containsKey('algorithmVersion')
            ? _int(json, 'algorithmVersion')
            : 0,
        design: gridDesignFromJson(_obj(json, 'design')),
        system: systemDefinitionFromJson(_obj(json, 'system')),
        formulas: json.containsKey('formulas')
            ? FormulaSet.fromJson(json['formulas'])
            : null,
        result: result == null
            ? null
            : gridCalculationFromJson(_asJson(result, 'result')),
      );
    } on EngineRejection catch (e) {
      _bad('snapshot calculation rejected: ${e.message}');
    } on FormulaRejection catch (e) {
      _bad('snapshot formula rejected: ${e.message}');
    } on ArgumentError catch (e) {
      _bad('snapshot rejected: ${e.message}');
    }
  }
}

void _validateResult(GridWindowDesign d, GridWindowCalculation r) {
  void check(bool ok) {
    if (!ok) throw ArgumentError('Invalid stored result invariants');
  }

  check(
    r.measuredWidthMm == d.widthMm &&
        r.measuredHeightMm == d.heightMm &&
        r.windowQuantity == d.quantity,
  );
  check(
    r.system.id == d.system.id &&
        r.system.version == d.system.version &&
        r.system.approval == d.system.approval,
  );
  check(r.cells.length == d.columns.fold<int>(0, (n, c) => n + c.rows.length));
  final seen = <String>{};
  for (final c in r.cells) {
    check(c.column >= 0 && c.column < d.columns.length);
    final col = d.columns[c.column];
    check(c.row >= 0 && c.row < col.rows.length);
    check(seen.add('${c.column}/${c.row}'));
    check(
      c.spanWidthMm == col.widthMm &&
          c.spanHeightMm == col.rows[c.row].heightMm &&
          c.opening == col.rows[c.row].opening,
    );
    check(
      c.glassWidthMm > 0 &&
          c.glassHeightMm > 0 &&
          c.glassWidthMm <= c.spanWidthMm &&
          c.glassHeightMm <= c.spanHeightMm,
    );
    if (c.opening == OpeningMode.fixed) {
      check(c.sashWidthMm == null && c.sashHeightMm == null);
    } else {
      check(c.sashWidthMm != null && c.sashHeightMm != null);
      check(
        c.sashWidthMm! > 0 &&
            c.sashWidthMm! <= c.spanWidthMm &&
            c.sashHeightMm! > 0 &&
            c.sashHeightMm! <= c.spanHeightMm,
      );
      check(
        c.glassWidthMm <= c.sashWidthMm! && c.glassHeightMm <= c.sashHeightMm!,
      );
    }
  }
  check(r.pieces.isNotEmpty);
  for (final p in r.pieces) {
    check(
      p.finishedLengthMm > 0 &&
          p.cutLengthMm >= p.finishedLengthMm &&
          p.quantityPerWindow > 0 &&
          p.totalQuantity == p.quantityPerWindow * d.quantity,
    );
    check(
      p.startAngleDegrees > 0 &&
          p.startAngleDegrees <= 90 &&
          p.endAngleDegrees > 0 &&
          p.endAngleDegrees <= 90,
    );
    check(
      p.finishedLengthMm <=
          (p.axis == PieceAxis.horizontal ? d.widthMm : d.heightMm),
    );
  }
  int count(PieceRole role, PieceAxis axis) => r.pieces
      .where((p) => p.role == role && p.axis == axis)
      .fold(0, (n, p) => n + p.quantityPerWindow);
  final sashCount = r.cells.where((c) => c.opening != OpeningMode.fixed).length;
  for (final axis in PieceAxis.values) {
    check(count(PieceRole.frame, axis) == 2);
    check(count(PieceRole.sash, axis) == 2 * sashCount);
  }
  check(count(PieceRole.mullion, PieceAxis.vertical) == d.columns.length - 1);
  check(
    count(PieceRole.mullion, PieceAxis.horizontal) ==
        d.columns.fold<int>(0, (n, c) => n + c.rows.length - 1),
  );
  check(r.totalGlassPanes == r.cells.length * d.quantity);
  final panes = <String, int>{};
  for (final c in r.cells) {
    final k =
        '${c.opening == OpeningMode.fixed ? 'fixed' : 'sash'}/${c.glassWidthMm}/${c.glassHeightMm}';
    panes.update(k, (n) => n + 1, ifAbsent: () => 1);
  }
  for (final g in r.glass) {
    final key = '${g.location.name}/${g.widthMm}/${g.heightMm}';
    check(
      g.widthMm > 0 &&
          g.heightMm > 0 &&
          g.quantityPerWindow > 0 &&
          g.totalQuantity == g.quantityPerWindow * d.quantity,
    );
    check(panes[key] == g.quantityPerWindow);
    panes.remove(key);
  }
  check(panes.isEmpty);
}
