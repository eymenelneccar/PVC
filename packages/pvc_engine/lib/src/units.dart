/// Purchase vs usage units (roadmap B6, plan PDF #11) and a purchase list
/// built from a materials calculation. Exact rationals; purchases round UP
/// and say so; anything without a known conversion is listed, not guessed.
library;

import 'formula.dart';
import 'grid.dart';
import 'materials.dart';
import 'saw.dart';
import 'system_definition.dart';

/// How a material is consumed in production.
enum UsageUnit {
  metre('م'),
  squareMetre('م²'),
  piece('قطعة'),
  kilogram('كغ'),
  litre('لتر');

  const UsageUnit(this.labelAr);
  final String labelAr;
}

/// "1 [purchaseUnitAr] = [usagePerPurchase] [usageUnit]", e.g. one bar
/// (عمود) = 6.5 m, one box (علبة) = 100 pieces, one sheet (لوح) = 6 m².
final class UnitConversion {
  UnitConversion({
    required this.materialCode,
    required this.purchaseUnitAr,
    required this.usageUnit,
    required this.usagePerPurchase,
    required this.provenance,
  }) {
    if (materialCode.trim().isEmpty || materialCode.length > 200) {
      throw ArgumentError('materialCode must contain 1–200 characters');
    }
    if (purchaseUnitAr.trim().isEmpty || purchaseUnitAr.length > 50) {
      throw ArgumentError('purchaseUnitAr must contain 1–50 characters');
    }
    if (usagePerPurchase.compareTo(Rational.fromInt(0)) <= 0 ||
        usagePerPurchase.compareTo(Rational.fromInt(1000000)) > 0) {
      throw ArgumentError('usagePerPurchase must be positive and sane');
    }
  }

  final String materialCode;
  final String purchaseUnitAr;
  final UsageUnit usageUnit;
  final Rational usagePerPurchase;
  final Provenance provenance;

  /// Whole purchase units for [usage] (rounded UP), with what is left over.
  PurchaseNeed purchaseFor(Rational usage) {
    if (usage.numerator.isNegative) throw ArgumentError('Negative usage');
    final count = (usage / usagePerPurchase).ceil();
    final bought = Rational(count) * usagePerPurchase;
    return PurchaseNeed(
      count: count.toInt(),
      leftover: bought - usage,
      roundedUp: bought != usage,
    );
  }

  Map<String, Object?> toJson() => {
    'materialCode': materialCode,
    'purchaseUnitAr': purchaseUnitAr,
    'usageUnit': usageUnit.name,
    'usagePerPurchase': {
      'numerator': usagePerPurchase.numerator.toString(),
      'denominator': usagePerPurchase.denominator.toString(),
    },
    'provenance': {
      'source': provenance.source,
      'evidence': provenance.evidence.name,
      'note': provenance.note,
    },
  };

  static UnitConversion fromJson(Map<String, Object?> json) {
    const keys = {
      'materialCode',
      'purchaseUnitAr',
      'usageUnit',
      'usagePerPurchase',
      'provenance',
    };
    if (json.length != keys.length || !json.keys.toSet().containsAll(keys)) {
      throw const FormatException('Invalid conversion keys');
    }
    T f<T>(Map<String, Object?> o, String k) =>
        o[k] is T ? o[k] as T : throw FormatException('Invalid $k');
    final r = f<Map<String, Object?>>(json, 'usagePerPurchase');
    final p = f<Map<String, Object?>>(json, 'provenance');
    if (r.length != 2 || p.length != 3) {
      throw const FormatException('Invalid conversion');
    }
    final n = BigInt.tryParse(f<String>(r, 'numerator'));
    final d = BigInt.tryParse(f<String>(r, 'denominator'));
    if (n == null || d == null || d <= BigInt.zero) {
      throw const FormatException('Invalid ratio');
    }
    try {
      return UnitConversion(
        materialCode: f<String>(json, 'materialCode'),
        purchaseUnitAr: f<String>(json, 'purchaseUnitAr'),
        usageUnit: UsageUnit.values.firstWhere(
          (u) => u.name == json['usageUnit'],
          orElse: () => throw const FormatException('Invalid usage unit'),
        ),
        usagePerPurchase: Rational(n, d),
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
      throw FormatException('Invalid conversion: ${e.message}');
    }
  }
}

final class PurchaseNeed {
  const PurchaseNeed({
    required this.count,
    required this.leftover,
    required this.roundedUp,
  });
  final int count;
  final Rational leftover;
  final bool roundedUp;
}

enum PurchaseKind { profile, steel, accessory }

final class PurchaseLine {
  const PurchaseLine({
    required this.kind,
    required this.materialCode,
    required this.nameAr,
    required this.usage,
    required this.usageUnit,
    required this.purchaseCount,
    required this.purchaseUnitAr,
    required this.isLowerBound,
  });
  final PurchaseKind kind;
  final String materialCode;
  final String nameAr;

  /// Exact consumption (metres include saw kerf for profiles and steel).
  final Rational usage;
  final UsageUnit usageUnit;
  final int purchaseCount;
  final String purchaseUnitAr;

  /// True for bars: a floor until the cutting optimiser (D3) plans them.
  final bool isLowerBound;
}

final class PurchaseList {
  const PurchaseList(this.lines, this.unresolved);
  final List<PurchaseLine> lines;
  final List<String> unresolved;
}

/// Builds a purchase list. [conversions] are keyed by material code
/// (profile code, steel code or accessory material code). Bars use the
/// [saws] setting for their material (kerf, trim) and give a lower bound.
PurchaseList purchaseList(
  GridWindowCalculation calc,
  MaterialsCalculation materials, {
  required Map<String, UnitConversion> conversions,
  Map<CutMaterial, SawSettings> saws = const {},
}) {
  final lines = <PurchaseLine>[];
  final unresolved = <String>[];

  void bars(
    PurchaseKind kind,
    String code,
    String name,
    List<int> lengths,
    CutMaterial material,
  ) {
    final conv = conversions[code];
    if (conv == null) {
      unresolved.add('لا يوجد تحويل شراء للمادة $code.');
      return;
    }
    if (conv.usageUnit != UsageUnit.metre) {
      unresolved.add(
        'المادة $code تُستعمل بالمتر، والتحويل المعرّف بغير المتر.',
      );
      return;
    }
    final barMm = conv.usagePerPurchase * Rational.fromInt(1000);
    if (!barMm.isInteger) {
      unresolved.add('طول عمود $code ليس مليمتراً كاملاً.');
      return;
    }
    final saw = saws[material];
    if (saw == null) {
      unresolved.add('لا توجد إعدادات منشار لـ ${material.name}.');
      return;
    }
    final bound = saw.barsLowerBound(lengths, barMm.numerator.toInt());
    if (bound.tooLongMm.isNotEmpty) {
      unresolved.add(
        '$code: قطع أطول من العمود (${bound.tooLongMm.join('، ')} مم).',
      );
      return;
    }
    lines.add(
      PurchaseLine(
        kind: kind,
        materialCode: code,
        nameAr: name,
        usage: Rational(
          BigInt.from(bound.totalWithKerfMicrometres),
          BigInt.from(1000000),
        ),
        usageUnit: UsageUnit.metre,
        purchaseCount: bound.bars,
        purchaseUnitAr: conv.purchaseUnitAr,
        isLowerBound: true,
      ),
    );
  }

  for (final p in materials.profiles) {
    bars(PurchaseKind.profile, p.code, p.name, [
      for (final piece in calc.pieces.where((x) => x.role == p.role))
        for (var i = 0; i < piece.totalQuantity; i++) piece.cutLengthMm,
    ], CutMaterial.pvcProfile);
  }

  final steelByCode = <String, (String, List<int>)>{};
  for (final s in materials.steel) {
    final entry = steelByCode.putIfAbsent(s.steelCode, () => (s.steelName, []));
    for (var i = 0; i < s.quantity; i++) {
      entry.$2.add(s.lengthMm);
    }
  }
  for (final e in steelByCode.entries) {
    bars(PurchaseKind.steel, e.key, e.value.$1, e.value.$2, CutMaterial.steel);
  }

  // One line per material code AND colour: a white and a brown handle are
  // bought separately (plan #9). Conversions are per material code.
  final accessoryByCode = <(String, String?), (String, int)>{};
  for (final a in materials.accessories) {
    final key = (a.materialCode, a.colour);
    final prev = accessoryByCode[key];
    accessoryByCode[key] = (
      prev?.$1 ?? (a.colour == null ? a.nameAr : '${a.nameAr} (${a.colour})'),
      (prev?.$2 ?? 0) + a.quantity,
    );
  }
  for (final MapEntry(key: (code, _), :value) in accessoryByCode.entries) {
    final e = (key: code, value: value);
    final conv = conversions[e.key];
    if (conv == null) {
      unresolved.add('لا يوجد تحويل شراء للمادة ${e.key}.');
      continue;
    }
    if (conv.usageUnit != UsageUnit.piece) {
      unresolved.add('المادة ${e.key} محسوبة بالقطعة، والتحويل بغير القطعة.');
      continue;
    }
    final usage = Rational.fromInt(e.value.$2);
    lines.add(
      PurchaseLine(
        kind: PurchaseKind.accessory,
        materialCode: e.key,
        nameAr: e.value.$1,
        usage: usage,
        usageUnit: UsageUnit.piece,
        purchaseCount: conv.purchaseFor(usage).count,
        purchaseUnitAr: conv.purchaseUnitAr,
        isLowerBound: false,
      ),
    );
  }
  return PurchaseList(List.unmodifiable(lines), List.unmodifiable(unresolved));
}
