/// Saw settings (roadmap B9, plan PDF #15) and simple, honest checks that
/// do not need the cutting optimiser (D3).
library;

import 'grid.dart';
import 'system_definition.dart';

enum CutMaterial { pvcProfile, steel }

/// One saw setup for one material kind. Kerf is in micrometres because real
/// blades are not whole millimetres (e.g. 3.2 mm = 3200 µm). The weld
/// allowance is NOT here: it belongs to the system version, which already
/// adds it to cut lengths.
final class SawSettings {
  SawSettings({
    required this.id,
    required this.nameAr,
    required this.material,
    required this.kerfMicrometres,
    required this.provenance,
    required Set<int> allowedAngles,
    this.trimStartMm = 0,
    this.defaultBarLengthMm,
    this.minReusableOffcutMm,
  }) : allowedAngles = Set.unmodifiable(allowedAngles) {
    if (!RegExp(r'^[A-Za-z0-9_.-]{1,100}$').hasMatch(id)) {
      throw ArgumentError.value(id, 'id', 'Invalid ID');
    }
    if (nameAr.trim().isEmpty || nameAr.length > 200) {
      throw ArgumentError('nameAr must contain 1–200 characters');
    }
    if (kerfMicrometres < 0 || kerfMicrometres > 20000) {
      throw ArgumentError.value(kerfMicrometres, 'kerfMicrometres');
    }
    if (trimStartMm < 0 || trimStartMm > 1000) {
      throw ArgumentError.value(trimStartMm, 'trimStartMm');
    }
    if (defaultBarLengthMm != null &&
        (defaultBarLengthMm! <= trimStartMm || defaultBarLengthMm! > 20000)) {
      throw ArgumentError.value(defaultBarLengthMm, 'defaultBarLengthMm');
    }
    if (minReusableOffcutMm != null &&
        (minReusableOffcutMm! <= 0 || minReusableOffcutMm! > 20000)) {
      throw ArgumentError.value(minReusableOffcutMm, 'minReusableOffcutMm');
    }
    if (allowedAngles.isEmpty || allowedAngles.any((a) => a <= 0 || a > 90)) {
      throw ArgumentError('Allowed angles must be within 1..90 degrees');
    }
  }

  final String id;
  final String nameAr;
  final CutMaterial material;
  final int kerfMicrometres;

  /// Cleaning cut at the start of every bar.
  final int trimStartMm;

  /// Used when a profile has no stock length of its own.
  final int? defaultBarLengthMm;

  /// Offcuts at least this long are kept for reuse (#72); shorter is waste.
  final int? minReusableOffcutMm;
  final Set<int> allowedAngles;
  final Provenance provenance;

  /// Arabic problems for pieces this saw cannot cut as specified.
  List<String> anglesProblems(GridWindowCalculation calc) => [
    for (final p in calc.pieces)
      for (final a in {p.startAngleDegrees, p.endAngleDegrees})
        if (!allowedAngles.contains(a))
          'المنشار «$nameAr» لا يقص زاوية $a° (قطعة ${p.cutLengthMm} مم).',
  ];

  /// Smallest number of bars that could possibly hold [cutLengthsMm]
  /// (each entry is one piece) — NOT a cutting plan. Each piece consumes its
  /// length plus one kerf; each bar loses [trimStartMm].
  BarLowerBound barsLowerBound(List<int> cutLengthsMm, int barLengthMm) {
    if (barLengthMm <= trimStartMm) {
      throw ArgumentError.value(barLengthMm, 'barLengthMm');
    }
    final usableUm = (barLengthMm - trimStartMm) * 1000;
    final tooLong = <int>[];
    var totalUm = 0;
    for (final len in cutLengthsMm) {
      if (len <= 0) throw ArgumentError.value(len, 'cut length');
      final need = len * 1000 + kerfMicrometres;
      if (need > usableUm) tooLong.add(len);
      totalUm += need;
    }
    final bars = (totalUm + usableUm - 1) ~/ usableUm;
    return BarLowerBound(
      bars: bars,
      totalWithKerfMicrometres: totalUm,
      usablePerBarMm: barLengthMm - trimStartMm,
      tooLongMm: List.unmodifiable(tooLong),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'nameAr': nameAr,
    'material': material.name,
    'kerfMicrometres': kerfMicrometres,
    'trimStartMm': trimStartMm,
    'defaultBarLengthMm': defaultBarLengthMm,
    'minReusableOffcutMm': minReusableOffcutMm,
    'allowedAngles': (allowedAngles.toList()..sort()),
    'provenance': {
      'source': provenance.source,
      'evidence': provenance.evidence.name,
      'note': provenance.note,
    },
  };

  static SawSettings fromJson(Map<String, Object?> json) {
    const keys = {
      'id',
      'nameAr',
      'material',
      'kerfMicrometres',
      'trimStartMm',
      'defaultBarLengthMm',
      'minReusableOffcutMm',
      'allowedAngles',
      'provenance',
    };
    if (json.length != keys.length || !json.keys.toSet().containsAll(keys)) {
      throw const FormatException('Invalid saw settings keys');
    }
    T f<T>(Map<String, Object?> o, String k) =>
        o[k] is T ? o[k] as T : throw FormatException('Invalid $k');
    final p = f<Map<String, Object?>>(json, 'provenance');
    if (p.length != 3) throw const FormatException('Invalid provenance');
    try {
      return SawSettings(
        id: f<String>(json, 'id'),
        nameAr: f<String>(json, 'nameAr'),
        material: CutMaterial.values.firstWhere(
          (m) => m.name == json['material'],
          orElse: () => throw const FormatException('Invalid material'),
        ),
        kerfMicrometres: f<int>(json, 'kerfMicrometres'),
        trimStartMm: f<int>(json, 'trimStartMm'),
        defaultBarLengthMm: f<int?>(json, 'defaultBarLengthMm'),
        minReusableOffcutMm: f<int?>(json, 'minReusableOffcutMm'),
        allowedAngles: {
          for (final a in f<List<Object?>>(json, 'allowedAngles'))
            a is int ? a : throw const FormatException('Invalid angle'),
        },
        provenance: Provenance(
          source: f<String>(p, 'source'),
          evidence: EvidenceLevel.values.firstWhere(
            (e) => e.name == p['evidence'],
            orElse: () => throw const FormatException('Invalid evidence'),
          ),
          note: f<String>(p, 'note'),
        ),
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid saw settings: ${e.message}');
    }
  }
}

/// A floor on bar usage; real plans (D3) can only need the same or more.
final class BarLowerBound {
  const BarLowerBound({
    required this.bars,
    required this.totalWithKerfMicrometres,
    required this.usablePerBarMm,
    required this.tooLongMm,
  });
  final int bars;
  final int totalWithKerfMicrometres;
  final int usablePerBarMm;

  /// Pieces that cannot fit any bar at all (need a longer bar or a joint).
  final List<int> tooLongMm;
}
