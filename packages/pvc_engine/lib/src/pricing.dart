/// Pricing and quotes (roadmap E1, E9; plan PDF #49–#53, #61).
///
/// Money is an integer count of the currency's smallest unit: whole liras
/// for the (new) Syrian pound, cents for the US dollar. Nothing is a
/// double. Every rounding is half away from zero to the smallest unit and
/// happens at a named step (unit price, percentage, conversion, total
/// step), so a printed quote always adds up line by line.
///
/// The engine never supplies prices, rates, margins or tax: they all come
/// from the workshop. The exchange rate used is part of the quote, so a
/// saved quote does not change when the rate changes later.
library;

enum Currency {
  /// Syrian pound (new, after the redenomination). No fractions.
  syp(1),

  /// US dollar, counted in cents.
  usd(100);

  const Currency(this.minorPerUnit);
  final int minorPerUnit;
}

/// Rounds n / d half away from zero. [d] must be positive.
int _divRound(BigInt n, BigInt d) {
  final negative = n.isNegative;
  final a = n.abs();
  final q = (a * BigInt.two + d) ~/ (d * BigInt.two);
  return (negative ? -q : q).toInt();
}

final class Money implements Comparable<Money> {
  const Money(this.currency, this.minor);
  const Money.zero(this.currency) : minor = 0;

  final Currency currency;

  /// Smallest units (liras or cents). May be negative (discounts, loss).
  final int minor;

  void _same(Money o) {
    if (o.currency != currency) {
      throw ArgumentError('Currency mismatch: $currency and ${o.currency}');
    }
  }

  Money operator +(Money o) {
    _same(o);
    return Money(currency, minor + o.minor);
  }

  Money operator -(Money o) {
    _same(o);
    return Money(currency, minor - o.minor);
  }

  Money operator *(int quantity) => Money(currency, minor * quantity);

  /// [basisPoints] / 10000 of this amount (100 bp = 1%), rounded.
  Money percent(int basisPoints) => Money(
    currency,
    _divRound(
      BigInt.from(minor) * BigInt.from(basisPoints),
      BigInt.from(10000),
    ),
  );

  bool get isNegative => minor < 0;

  @override
  int compareTo(Money o) {
    _same(o);
    return minor.compareTo(o.minor);
  }

  @override
  bool operator ==(Object other) =>
      other is Money && other.currency == currency && other.minor == minor;
  @override
  int get hashCode => Object.hash(currency, minor);
  @override
  String toString() => 'Money(${currency.name}, $minor)';
}

/// Liras per one US dollar, in thousandths of a lira (so 3 decimals),
/// as entered by the workshop on the day.
final class ExchangeRate {
  ExchangeRate({required this.sypPerUsdMilli}) {
    if (sypPerUsdMilli <= 0) {
      throw ArgumentError.value(sypPerUsdMilli, 'sypPerUsdMilli');
    }
  }
  final int sypPerUsdMilli;

  /// Converts and rounds to the target currency's smallest unit.
  Money convert(Money m, Currency to) {
    if (m.currency == to) return m;
    final rate = BigInt.from(sypPerUsdMilli);
    return switch (to) {
      // cents * (milli-lira per dollar) / (100 cents * 1000 milli)
      Currency.syp => Money(
        to,
        _divRound(BigInt.from(m.minor) * rate, BigInt.from(100000)),
      ),
      // liras * 100 cents * 1000 milli / (milli-lira per dollar)
      Currency.usd => Money(
        to,
        _divRound(BigInt.from(m.minor) * BigInt.from(100000), rate),
      ),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is ExchangeRate && other.sypPerUsdMilli == sypPerUsdMilli;
  @override
  int get hashCode => sypPerUsdMilli.hashCode;
}

/// How one item's selling price is found.
sealed class PricingMethod {
  const PricingMethod();
}

/// Price per square metre of the item (outer size), with an optional
/// minimum charged area per item (as the workshop sets it, no default).
final class AreaPricing extends PricingMethod {
  AreaPricing({required this.pricePerSquareMetre, this.minimumAreaMm2}) {
    if (pricePerSquareMetre.minor < 0) throw ArgumentError('Negative price');
    final m = minimumAreaMm2;
    if (m != null && m <= 0) throw ArgumentError.value(m, 'minimumAreaMm2');
  }
  final Money pricePerSquareMetre;
  final int? minimumAreaMm2;
}

/// Cost + overhead + profit. Overhead is a percentage of the cost; profit
/// is a percentage of (cost + overhead) — a markup, not a margin on price.
final class CostPlusPricing extends PricingMethod {
  CostPlusPricing({required this.overheadBp, required this.profitBp}) {
    if (overheadBp < 0 || overheadBp > 1000000) {
      throw ArgumentError.value(overheadBp, 'overheadBp');
    }
    if (profitBp < 0 || profitBp > 1000000) {
      throw ArgumentError.value(profitBp, 'profitBp');
    }
  }
  final int overheadBp;
  final int profitBp;
}

/// The owner sets the final unit price; profit is reported if cost is known.
final class FixedPricing extends PricingMethod {
  FixedPricing({required this.unitPrice}) {
    if (unitPrice.minor < 0) throw ArgumentError('Negative price');
  }
  final Money unitPrice;
}

/// One window/door (or group of identical ones) to price.
final class PricingItem {
  PricingItem({
    required this.description,
    required this.quantity,
    required this.method,
    this.areaMm2,
    this.unitCost,
  }) {
    if (quantity <= 0 || quantity > 100000) {
      throw ArgumentError.value(quantity, 'quantity');
    }
    final a = areaMm2;
    if (a != null && a <= 0) throw ArgumentError.value(a, 'areaMm2');
    final c = unitCost;
    if (c != null && c.minor < 0) throw ArgumentError('Negative cost');
  }
  final String description;
  final int quantity;
  final PricingMethod method;

  /// Outer area of ONE item in mm² (needed for [AreaPricing]).
  final int? areaMm2;

  /// Material/labour cost of ONE item (needed for [CostPlusPricing]).
  final Money? unitCost;
}

/// A service or accessory priced per unit (installation, transport, ...).
final class ExtraLine {
  ExtraLine({
    required this.description,
    required this.quantity,
    required this.unitPrice,
    this.unitCost,
  }) {
    if (quantity <= 0 || quantity > 100000) {
      throw ArgumentError.value(quantity, 'quantity');
    }
    if (unitPrice.minor < 0) throw ArgumentError('Negative price');
    final c = unitCost;
    if (c != null && c.minor < 0) throw ArgumentError('Negative cost');
  }
  final String description;
  final int quantity;
  final Money unitPrice;
  final Money? unitCost;
}

/// A discount: a fixed amount or a percentage of the subtotal.
sealed class Discount {
  const Discount();
}

final class AmountDiscount extends Discount {
  AmountDiscount(this.amount) {
    if (amount.minor < 0) throw ArgumentError('Negative discount');
  }
  final Money amount;
}

final class PercentDiscount extends Discount {
  PercentDiscount(this.basisPoints) {
    if (basisPoints < 0 || basisPoints > 10000) {
      throw ArgumentError.value(basisPoints, 'basisPoints');
    }
  }
  final int basisPoints;
}

/// A priced line of the quote, in the quote's currency.
final class QuoteLine {
  const QuoteLine({
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.unitCost,
    required this.chargedAreaMm2,
    required this.isExtra,
  });
  final String description;
  final int quantity;
  final Money unitPrice;

  /// Converted to the quote currency; `null` when the cost is not known.
  final Money? unitCost;

  /// Area the price was based on ([AreaPricing] only), after the minimum.
  final int? chargedAreaMm2;
  final bool isExtra;

  Money get total => unitPrice * quantity;
  Money? get totalCost => unitCost == null ? null : unitCost! * quantity;

  /// Owner-only: price minus cost for the line.
  Money? get profit => unitCost == null ? null : total - totalCost!;
  bool get belowCost => unitCost != null && unitPrice.minor < unitCost!.minor;
}

final class Quote {
  const Quote({
    required this.currency,
    required this.rate,
    required this.lines,
    required this.subtotal,
    required this.discount,
    required this.taxBp,
    required this.tax,
    required this.roundingStepMinor,
    required this.roundingAdjustment,
    required this.total,
    required this.totalCost,
  });
  final Currency currency;

  /// The rate used for any conversion; `null` if none was needed.
  final ExchangeRate? rate;
  final List<QuoteLine> lines;
  final Money subtotal;

  /// Amount taken off the subtotal (never more than the subtotal).
  final Money discount;
  final int? taxBp;
  final Money tax;
  final int? roundingStepMinor;

  /// What rounding the total to the step added (+) or removed (−).
  final Money roundingAdjustment;

  /// What the customer pays: subtotal − discount + tax + adjustment.
  final Money total;

  /// Owner-only. `null` unless every line has a known cost.
  final Money? totalCost;

  /// Owner-only: total without tax, minus cost.
  Money? get profit => totalCost == null ? null : total - tax - totalCost!;

  /// Owner-only loss warning: selling below known cost overall.
  bool get belowCost => profit != null && profit!.isNegative;
}

/// Thrown when a quote cannot be priced as asked (always with a reason in
/// Arabic for the user).
final class PricingException implements Exception {
  const PricingException(this.messageAr);
  final String messageAr;
  @override
  String toString() => 'PricingException: $messageAr';
}

/// Builds a quote in [currency].
///
/// - [rate] is required as soon as any price or cost is in the other
///   currency.
/// - [taxBp] is off (`null`) unless the workshop turns it on; tax applies
///   after the discount.
/// - [roundTotalToMinor] rounds the final total to a step (e.g. 100 liras);
///   the difference is shown as `roundingAdjustment`.
Quote buildQuote({
  required Currency currency,
  required List<PricingItem> items,
  List<ExtraLine> extras = const [],
  Discount? discount,
  int? taxBp,
  int? roundTotalToMinor,
  ExchangeRate? rate,
}) {
  if (items.isEmpty && extras.isEmpty) {
    throw const PricingException('لا توجد بنود للتسعير.');
  }
  if (taxBp != null && (taxBp < 0 || taxBp > 10000)) {
    throw ArgumentError.value(taxBp, 'taxBp');
  }
  if (roundTotalToMinor != null && roundTotalToMinor <= 0) {
    throw ArgumentError.value(roundTotalToMinor, 'roundTotalToMinor');
  }
  var usedRate = false;
  Money toQuote(Money m) {
    if (m.currency == currency) return m;
    if (rate == null) {
      throw const PricingException(
        'يوجد مبلغ بعملة أخرى. أدخل سعر الصرف أولاً.',
      );
    }
    usedRate = true;
    return rate.convert(m, currency);
  }

  final lines = <QuoteLine>[];
  for (final item in items) {
    final cost = item.unitCost == null ? null : toQuote(item.unitCost!);
    int? charged;
    final Money unit;
    switch (item.method) {
      case AreaPricing(:final pricePerSquareMetre, :final minimumAreaMm2):
        final area = item.areaMm2;
        if (area == null) {
          throw PricingException(
            '«${item.description}»: التسعير بالمتر يحتاج مساحة البند.',
          );
        }
        charged = minimumAreaMm2 != null && area < minimumAreaMm2
            ? minimumAreaMm2
            : area;
        // Price in its own currency first, then convert once.
        unit = toQuote(
          Money(
            pricePerSquareMetre.currency,
            _divRound(
              BigInt.from(pricePerSquareMetre.minor) * BigInt.from(charged),
              BigInt.from(1000000),
            ),
          ),
        );
      case CostPlusPricing(:final overheadBp, :final profitBp):
        if (cost == null) {
          throw PricingException(
            '«${item.description}»: التسعير بالتكلفة يحتاج تكلفة البند.',
          );
        }
        final withOverhead = cost + cost.percent(overheadBp);
        unit = withOverhead + withOverhead.percent(profitBp);
      case FixedPricing(:final unitPrice):
        unit = toQuote(unitPrice);
    }
    lines.add(
      QuoteLine(
        description: item.description,
        quantity: item.quantity,
        unitPrice: unit,
        unitCost: cost,
        chargedAreaMm2: charged,
        isExtra: false,
      ),
    );
  }
  for (final e in extras) {
    lines.add(
      QuoteLine(
        description: e.description,
        quantity: e.quantity,
        unitPrice: toQuote(e.unitPrice),
        unitCost: e.unitCost == null ? null : toQuote(e.unitCost!),
        chargedAreaMm2: null,
        isExtra: true,
      ),
    );
  }

  final zero = Money.zero(currency);
  final subtotal = lines.fold(zero, (s, l) => s + l.total);
  final off = switch (discount) {
    null => zero,
    AmountDiscount(:final amount) => toQuote(amount),
    PercentDiscount(:final basisPoints) => subtotal.percent(basisPoints),
  };
  if (off.minor > subtotal.minor) {
    throw const PricingException('الخصم أكبر من مجموع البنود.');
  }
  final net = subtotal - off;
  final tax = taxBp == null ? zero : net.percent(taxBp);
  final exact = net + tax;
  var total = exact;
  if (roundTotalToMinor != null) {
    total = Money(
      currency,
      _divRound(BigInt.from(exact.minor), BigInt.from(roundTotalToMinor)) *
          roundTotalToMinor,
    );
  }
  final costs = [for (final l in lines) l.totalCost];
  return Quote(
    currency: currency,
    rate: usedRate ? rate : null,
    lines: List.unmodifiable(lines),
    subtotal: subtotal,
    discount: off,
    taxBp: taxBp,
    tax: tax,
    roundingStepMinor: roundTotalToMinor,
    roundingAdjustment: total - exact,
    total: total,
    totalCost: costs.any((c) => c == null)
        ? null
        : costs.fold<Money>(zero, (s, c) => s + c!),
  );
}
