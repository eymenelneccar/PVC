/// Purchase vs usage units (roadmap B6, plan PDF #11) and a purchase list
/// built from a materials calculation. Exact rationals; purchases round UP
/// and say so; anything without a known conversion is listed, not guessed.
library;

import 'formula.dart';
import 'grid.dart';
import 'materials.dart';
import 'pricing.dart';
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
    this.pricePerPurchase,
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
    if (pricePerPurchase case final p? when p.minor < 0) {
      throw ArgumentError('Negative price');
    }
  }

  final String materialCode;
  final String purchaseUnitAr;
  final UsageUnit usageUnit;
  final Rational usagePerPurchase;
  final Provenance provenance;

  /// Price of ONE purchase unit (one bar, one box, one tube…); null means no
  /// price entered, never zero.
  final Money? pricePerPurchase;

  /// Same conversion with [price] (null clears it).
  UnitConversion withPrice(Money? price) => UnitConversion(
    materialCode: materialCode,
    purchaseUnitAr: purchaseUnitAr,
    usageUnit: usageUnit,
    usagePerPurchase: usagePerPurchase,
    provenance: provenance,
    pricePerPurchase: price,
  );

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
    // Written only when set, so conversions saved before prices existed keep
    // their exact JSON.
    if (pricePerPurchase case final p?)
      'pricePerPurchase': {'currency': p.currency.name, 'minor': p.minor},
  };

  /// Reads a conversion with or without `pricePerPurchase` (older settings
  /// have none: the price is then null, not zero).
  static UnitConversion fromJson(Map<String, Object?> json) {
    const keys = {
      'materialCode',
      'purchaseUnitAr',
      'usageUnit',
      'usagePerPurchase',
      'provenance',
    };
    final extra = json.keys.toSet().difference(keys);
    if (!json.keys.toSet().containsAll(keys) ||
        !(extra.isEmpty ||
            (extra.length == 1 && extra.single == 'pricePerPurchase'))) {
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
    Money? price;
    if (json['pricePerPurchase'] case final Object raw) {
      if (raw is! Map<String, Object?> || raw.length != 2) {
        throw const FormatException('Invalid price');
      }
      final minor = raw['minor'];
      if (minor is! int) throw const FormatException('Invalid price');
      price = Money(
        Currency.values.firstWhere(
          (c) => c.name == raw['currency'],
          orElse: () => throw const FormatException('Invalid currency'),
        ),
        minor,
      );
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
        pricePerPurchase: price,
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

enum PurchaseKind { profile, steel, accessory, consumable }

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
    this.unitPrice,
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

  /// Price of one purchase unit from the conversion; null = no price.
  final Money? unitPrice;

  /// [unitPrice] × [purchaseCount]; null when there is no price.
  Money? get cost => unitPrice == null ? null : unitPrice! * purchaseCount;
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
        unitPrice: conv.pricePerPurchase,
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
        unitPrice: conv.pricePerPurchase,
      ),
    );
  }

  // Consumables: exact usage summed per code and colour, rounded UP only
  // here, to whole purchase units of the material's conversion.
  final consumableByCode = <(String, String?), (String, UsageUnit, Rational)>{};
  for (final c in materials.consumables) {
    final key = (c.materialCode, c.colour);
    final prev = consumableByCode[key];
    if (prev != null && prev.$2 != c.usageUnit) {
      unresolved.add(
        'المادة ${c.materialCode} لها قواعد بوحدات مختلفة '
        '(${prev.$2.labelAr} و${c.usageUnit.labelAr}).',
      );
      continue;
    }
    consumableByCode[key] = (
      prev?.$1 ?? (c.colour == null ? c.nameAr : '${c.nameAr} (${c.colour})'),
      c.usageUnit,
      (prev?.$3 ?? Rational.fromInt(0)) + c.quantity,
    );
  }
  for (final MapEntry(key: (code, _), value: (name, unit, usage))
      in consumableByCode.entries) {
    final conv = conversions[code];
    if (conv == null) {
      unresolved.add('لا يوجد تحويل شراء للمادة $code.');
      continue;
    }
    if (conv.usageUnit != unit) {
      unresolved.add(
        'المادة $code محسوبة بـ${unit.labelAr}، والتحويل '
        'بـ${conv.usageUnit.labelAr}.',
      );
      continue;
    }
    lines.add(
      PurchaseLine(
        kind: PurchaseKind.consumable,
        materialCode: code,
        nameAr: name,
        usage: usage,
        usageUnit: unit,
        purchaseCount: conv.purchaseFor(usage).count,
        purchaseUnitAr: conv.purchaseUnitAr,
        isLowerBound: false,
        unitPrice: conv.pricePerPurchase,
      ),
    );
  }
  return PurchaseList(List.unmodifiable(lines), List.unmodifiable(unresolved));
}

/// Material cost of a [PurchaseList] from purchase prices (W1.7).
///
/// Totals are kept per currency (no exchange rate is applied here). A line
/// without a price is listed in [unpriced] and never counted as zero;
/// materials the purchase list could not resolve are in [notCosted].
final class PurchaseCost {
  const PurchaseCost({
    required this.priced,
    required this.unpriced,
    required this.totals,
    required this.notCosted,
    required this.isLowerBound,
  });

  /// Lines with a price; each line's cost is [PurchaseLine.cost].
  final List<PurchaseLine> priced;

  /// Lines with no price («بلا سعر»).
  final List<PurchaseLine> unpriced;

  /// Sum of [priced] per currency.
  final Map<Currency, Money> totals;

  /// The purchase list's unresolved messages: not bought, so not costed.
  final List<String> notCosted;

  /// True when a priced line is a bar lower bound (before cut optimisation).
  final bool isLowerBound;

  bool get isComplete => unpriced.isEmpty && notCosted.isEmpty;
}

PurchaseCost purchaseCost(PurchaseList list) {
  final priced = <PurchaseLine>[];
  final unpriced = <PurchaseLine>[];
  final totals = <Currency, Money>{};
  for (final line in list.lines) {
    final cost = line.cost;
    if (cost == null) {
      unpriced.add(line);
      continue;
    }
    priced.add(line);
    totals[cost.currency] =
        (totals[cost.currency] ?? Money.zero(cost.currency)) + cost;
  }
  return PurchaseCost(
    priced: List.unmodifiable(priced),
    unpriced: List.unmodifiable(unpriced),
    totals: Map.unmodifiable(totals),
    notCosted: list.unresolved,
    isLowerBound: priced.any((l) => l.isLowerBound),
  );
}
