/// Stock ledger (roadmap F5/F6, plan PDF #87–#92).
///
/// - quantities are exact integers in a base unit (see [StockUnit]);
/// - the ledger is append-only: a mistake is undone by a reversal, never by
///   editing or deleting a movement;
/// - balances are always computed from the movements;
/// - nothing is seeded: no levels, minimums, pack sizes or prices.
library;

import 'cutting.dart';
import 'formula.dart';
import 'units.dart';

/// Base unit of each usage unit: whole millimetres, square millimetres,
/// pieces, grams and millilitres.
extension StockUnit on UsageUnit {
  /// Base units in one usage unit (1 m = 1000 mm, 1 m² = 1 000 000 mm²...).
  int get basePerUnit => switch (this) {
    UsageUnit.metre => 1000,
    UsageUnit.squareMetre => 1000000,
    UsageUnit.piece => 1,
    UsageUnit.kilogram => 1000,
    UsageUnit.litre => 1000,
  };

  String get baseLabelAr => switch (this) {
    UsageUnit.metre => 'مم',
    UsageUnit.squareMetre => 'مم²',
    UsageUnit.piece => 'قطعة',
    UsageUnit.kilogram => 'غ',
    UsageUnit.litre => 'مل',
  };

  /// Exact usage-unit value of [base] base units.
  Rational toUsage(int base) =>
      Rational(BigInt.from(base)) / Rational.fromInt(basePerUnit);
}

/// A stocked item: material code + colour ('' when colourless).
final class StockKey implements Comparable<StockKey> {
  StockKey(this.materialCode, [this.colour = '']) {
    if (materialCode.trim().isEmpty || materialCode.length > 200) {
      throw ArgumentError('materialCode must contain 1–200 characters');
    }
    if (colour.length > 100) {
      throw ArgumentError('colour must contain at most 100 characters');
    }
  }

  final String materialCode;
  final String colour;

  @override
  bool operator ==(Object other) =>
      other is StockKey &&
      other.materialCode == materialCode &&
      other.colour == colour;

  @override
  int get hashCode => Object.hash(materialCode, colour);

  @override
  int compareTo(StockKey other) {
    final c = materialCode.compareTo(other.materialCode);
    return c != 0 ? c : colour.compareTo(other.colour);
  }

  @override
  String toString() => colour.isEmpty ? materialCode : '$materialCode/$colour';
}

enum StockMovementKind {
  /// Goods received (purchase invoice / receipt).
  receipt,

  /// Used in production.
  consumption,

  /// Manual correction or stocktake difference.
  adjustment,

  /// Cancels an earlier movement exactly.
  reversal,
}

/// One immutable ledger line. [quantity] is signed, in base units.
final class StockMovement {
  StockMovement({
    required this.id,
    required this.kind,
    required this.key,
    required this.unit,
    required this.quantity,
    this.reference = '',
    this.note = '',
    this.reversesId,
  }) {
    if (id.trim().isEmpty || id.length > 200) {
      throw ArgumentError('id must contain 1–200 characters');
    }
    if (reference.length > 200 || note.length > 1000) {
      throw ArgumentError('reference or note too long');
    }
    final ok = switch (kind) {
      StockMovementKind.receipt => quantity > 0,
      StockMovementKind.consumption => quantity < 0,
      StockMovementKind.adjustment => quantity != 0,
      StockMovementKind.reversal => quantity != 0,
    };
    if (!ok) {
      throw ArgumentError.value(quantity, 'quantity', 'Wrong sign for $kind');
    }
    if (quantity.abs() > _maxQuantity) {
      throw ArgumentError.value(quantity, 'quantity', 'Out of range');
    }
    if ((kind == StockMovementKind.reversal) != (reversesId != null)) {
      throw ArgumentError('Only a reversal references another movement');
    }
  }

  /// 10^15 base units: far beyond any workshop, safe in 64-bit sums.
  static const _maxQuantity = 1000000000000000;

  final String id;
  final StockMovementKind kind;
  final StockKey key;
  final UsageUnit unit;
  final int quantity;

  /// Order, invoice or stocktake this movement belongs to.
  final String reference;
  final String note;
  final String? reversesId;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'materialCode': key.materialCode,
    'colour': key.colour,
    'unit': unit.name,
    'quantity': quantity,
    'reference': reference,
    'note': note,
    'reversesId': reversesId,
  };

  static StockMovement fromJson(Map<String, Object?> json) {
    const keys = {
      'id',
      'kind',
      'materialCode',
      'colour',
      'unit',
      'quantity',
      'reference',
      'note',
      'reversesId',
    };
    if (json.length != keys.length || !json.keys.toSet().containsAll(keys)) {
      throw const FormatException('Invalid stock movement keys');
    }
    T f<T>(String k) =>
        json[k] is T ? json[k] as T : throw FormatException('Invalid $k');
    E e<E extends Enum>(List<E> values, String k) => values.firstWhere(
      (v) => v.name == json[k],
      orElse: () => throw FormatException('Invalid $k'),
    );
    try {
      return StockMovement(
        id: f<String>('id'),
        kind: e(StockMovementKind.values, 'kind'),
        key: StockKey(f<String>('materialCode'), f<String>('colour')),
        unit: e(UsageUnit.values, 'unit'),
        quantity: f<int>('quantity'),
        reference: f<String>('reference'),
        note: f<String>('note'),
        reversesId: f<String?>('reversesId'),
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid stock movement: ${e.message}');
    }
  }
}

/// Raised for a ledger operation that would corrupt the history.
final class StockException implements Exception {
  const StockException(this.messageAr);
  final String messageAr;
  @override
  String toString() => 'StockException: $messageAr';
}

/// Current balance of one item.
final class StockBalance {
  const StockBalance(this.key, this.unit, this.quantity);
  final StockKey key;
  final UsageUnit unit;
  final int quantity;
  bool get isNegative => quantity < 0;
  Rational get usage => unit.toUsage(quantity);
}

/// The append-only ledger. Validates every new movement against the history.
final class StockLedger {
  StockLedger([Iterable<StockMovement> movements = const []]) {
    movements.forEach(append);
  }

  final List<StockMovement> _movements = [];
  final Map<String, StockMovement> _byId = {};
  final Map<StockKey, UsageUnit> _units = {};
  final Set<String> _reversed = {};

  List<StockMovement> get movements => List.unmodifiable(_movements);

  /// Adds [m] or throws [StockException] (duplicate id, unit change, bad or
  /// repeated reversal).
  void append(StockMovement m) {
    if (_byId.containsKey(m.id)) {
      throw StockException('حركة مكررة: ${m.id}');
    }
    final unit = _units[m.key];
    if (unit != null && unit != m.unit) {
      throw StockException(
        'وحدة ${m.key} هي ${unit.labelAr}، لا ${m.unit.labelAr}',
      );
    }
    if (m.kind == StockMovementKind.reversal) {
      final target = _byId[m.reversesId];
      if (target == null) {
        throw StockException('لا توجد حركة بالرقم ${m.reversesId}');
      }
      if (target.kind == StockMovementKind.reversal) {
        throw const StockException('لا يمكن عكس حركة عكس');
      }
      if (_reversed.contains(target.id)) {
        throw StockException('الحركة ${target.id} معكوسة مسبقاً');
      }
      if (target.key != m.key || m.quantity != -target.quantity) {
        throw const StockException('العكس يجب أن يطابق الحركة الأصلية تماماً');
      }
      _reversed.add(target.id);
    }
    _movements.add(m);
    _byId[m.id] = m;
    _units[m.key] = m.unit;
  }

  /// The exact reversal of movement [id] (not yet appended).
  StockMovement reversalOf(
    String id, {
    required String newId,
    String note = '',
  }) {
    final t = _byId[id];
    if (t == null) throw StockException('لا توجد حركة بالرقم $id');
    return StockMovement(
      id: newId,
      kind: StockMovementKind.reversal,
      key: t.key,
      unit: t.unit,
      quantity: -t.quantity,
      reference: t.reference,
      note: note,
      reversesId: id,
    );
  }

  bool isReversed(String id) => _reversed.contains(id);

  int quantityOf(StockKey key) =>
      _movements.where((m) => m.key == key).fold(0, (s, m) => s + m.quantity);

  UsageUnit? unitOf(StockKey key) => _units[key];

  /// Every item with movements, sorted by key.
  List<StockBalance> balances() {
    final keys = _units.keys.toList()..sort();
    return [for (final k in keys) StockBalance(k, _units[k]!, quantityOf(k))];
  }

  /// Movements of one item, in ledger order (#91 movement history).
  List<StockMovement> historyOf(StockKey key) => [
    for (final m in _movements)
      if (m.key == key) m,
  ];

  /// The adjustment that brings [key] to the [counted] stocktake value, or
  /// null when the count matches (#91).
  StockMovement? stocktake({
    required String id,
    required StockKey key,
    required UsageUnit unit,
    required int counted,
    String reference = '',
  }) {
    if (counted < 0) throw ArgumentError.value(counted, 'counted');
    final diff = counted - quantityOf(key);
    if (diff == 0) return null;
    return StockMovement(
      id: id,
      kind: StockMovementKind.adjustment,
      key: key,
      unit: unit,
      quantity: diff,
      reference: reference,
      note: 'جرد',
    );
  }
}

/// A receipt entered in purchase units (#88), e.g. 20 bars of 6.5 m.
StockMovement receiptFromPurchase({
  required String id,
  required StockKey key,
  required UnitConversion conversion,
  required int purchaseCount,
  String reference = '',
  String note = '',
}) {
  if (conversion.materialCode != key.materialCode) {
    throw const StockException('التحويل لمادة أخرى');
  }
  if (purchaseCount <= 0) {
    throw ArgumentError.value(purchaseCount, 'purchaseCount');
  }
  final base =
      Rational.fromInt(purchaseCount) *
      conversion.usagePerPurchase *
      Rational.fromInt(conversion.usageUnit.basePerUnit);
  if (base.denominator != BigInt.one) {
    throw StockException(
      'الكمية لا تعطي ${conversion.usageUnit.baseLabelAr} كاملة؛ راجع التحويل',
    );
  }
  return StockMovement(
    id: id,
    kind: StockMovementKind.receipt,
    key: key,
    unit: conversion.usageUnit,
    quantity: base.numerator.toInt(),
    reference: reference,
    note: note,
  );
}

/// What a set of cutting plans takes from stock (#92).
final class CutConsumption {
  const CutConsumption({
    required this.movements,
    required this.usedOffcutIds,
    required this.keptOffcuts,
  });

  /// One consumption per material/colour: new bars × bar length (mm).
  final List<StockMovement> movements;

  /// Offcuts taken from the offcut store (remove them there).
  final List<String> usedOffcutIds;

  /// New offcuts to add to the offcut store.
  final List<({StockKey key, int lengthMm})> keptOffcuts;
}

/// Consumption for confirmed cutting [plans] of [reference] (an order or cut
/// job). Movement ids are `<idPrefix>-<n>`. Offcuts live in their own store,
/// so only new bars are deducted from the bar ledger.
CutConsumption consumptionFromPlans({
  required List<CuttingPlan> plans,
  required String idPrefix,
  required String reference,
}) {
  if (idPrefix.trim().isEmpty) throw ArgumentError('idPrefix is empty');
  final mm = <StockKey, int>{};
  final used = <String>[];
  final kept = <({StockKey key, int lengthMm})>[];
  for (final p in plans) {
    if (p.unplaced.isNotEmpty) {
      throw StockException(
        'خطة ${p.materialCode} فيها قطع لم توزَّع؛ لا يمكن خصمها من المخزن',
      );
    }
    final key = StockKey(p.materialCode, p.colour);
    for (final b in p.bars) {
      if (b.source == BarSource.newBar) {
        mm[key] = (mm[key] ?? 0) + b.lengthMm;
      } else {
        used.add(b.offcutId!);
      }
      if (b.remainderKind == RemainderKind.keptOffcut) {
        kept.add((key: key, lengthMm: b.remainderMm));
      }
    }
  }
  final keys = mm.keys.toList()..sort();
  var n = 0;
  return CutConsumption(
    movements: [
      for (final k in keys)
        StockMovement(
          id: '$idPrefix-${++n}',
          kind: StockMovementKind.consumption,
          key: k,
          unit: UsageUnit.metre,
          quantity: -mm[k]!,
          reference: reference,
          note: 'قص',
        ),
    ],
    usedOffcutIds: used,
    keptOffcuts: kept,
  );
}

/// Owner-entered minimum level for an item (#90).
final class StockMinimum {
  StockMinimum(this.key, this.unit, this.minimum) {
    if (minimum < 0) throw ArgumentError.value(minimum, 'minimum');
  }
  final StockKey key;
  final UsageUnit unit;
  final int minimum;
}

enum StockAlertKind {
  /// Balance below zero: used without a recorded receipt.
  negative,

  /// Balance below the owner's minimum.
  belowMinimum,

  /// Not enough for the given requirement (e.g. pending orders).
  short,
}

final class StockAlert {
  const StockAlert({
    required this.kind,
    required this.key,
    required this.unit,
    required this.balance,
    required this.deficit,
    required this.suggestedPurchase,
    required this.messageAr,
  });
  final StockAlertKind kind;
  final StockKey key;
  final UsageUnit unit;
  final int balance;

  /// Base units missing to reach the minimum / requirement (0 for negative
  /// alone: the fix there is a missing receipt, not a purchase).
  final int deficit;

  /// Whole purchase units covering [deficit], or null when no conversion is
  /// known for the material (then [messageAr] says so).
  final PurchaseNeed? suggestedPurchase;
  final String messageAr;
}

/// Alerts for [ledger] (#90, #91). [requirements] are needs in base units (for
/// example pending orders); [conversions] by material code turn a deficit
/// into a purchase suggestion. Sorted by key, then kind.
List<StockAlert> stockAlerts(
  StockLedger ledger, {
  List<StockMinimum> minimums = const [],
  Map<StockKey, int> requirements = const {},
  Map<String, UnitConversion> conversions = const {},
}) {
  final keys = <StockKey>{
    for (final b in ledger.balances()) b.key,
    for (final m in minimums) m.key,
    ...requirements.keys,
  }.toList()..sort();
  final minByKey = {for (final m in minimums) m.key: m};
  final alerts = <StockAlert>[];
  for (final k in keys) {
    final unit = ledger.unitOf(k) ?? minByKey[k]?.unit;
    if (unit == null) {
      throw StockException('وحدة $k غير معروفة: أضف حداً أدنى بوحدته');
    }
    final min = minByKey[k];
    if (min != null && min.unit != unit) {
      throw StockException('وحدة الحد الأدنى لـ $k لا تطابق المخزن');
    }
    final balance = ledger.quantityOf(k);
    StockAlert make(StockAlertKind kind, int deficit, String what) {
      final c = conversions[k.materialCode];
      final usable = c != null && c.usageUnit == unit;
      final need = deficit > 0 && usable
          ? c.purchaseFor(unit.toUsage(deficit))
          : null;
      final buy = deficit == 0
          ? ''
          : usable
          ? '، اشترِ ${need!.count} ${c.purchaseUnitAr}'
          : '، ينقص $deficit ${unit.baseLabelAr} (لا تحويل معروف للشراء)';
      return StockAlert(
        kind: kind,
        key: k,
        unit: unit,
        balance: balance,
        deficit: deficit,
        suggestedPurchase: need,
        messageAr: '$k: $what$buy',
      );
    }

    if (balance < 0) {
      alerts.add(
        make(StockAlertKind.negative, 0, 'رصيد سالب — هل نُسيت فاتورة شراء؟'),
      );
    }
    if (min != null && balance < min.minimum) {
      alerts.add(
        make(
          StockAlertKind.belowMinimum,
          min.minimum - balance,
          'تحت الحد الأدنى',
        ),
      );
    }
    final need = requirements[k];
    if (need != null && need > 0 && balance < need) {
      alerts.add(
        make(StockAlertKind.short, need - balance, 'لا يكفي للطلبيات'),
      );
    }
  }
  return alerts;
}
