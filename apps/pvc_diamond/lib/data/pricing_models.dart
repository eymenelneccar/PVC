import 'package:pvc_engine/pvc_engine.dart';
import '../features/designer/design_state.dart' show normalizeDigits;

typedef Fields = Map<String, String>;
String currencyAr(Currency c) =>
    c == Currency.syp ? 'ليرة سورية' : 'دولار أميركي';
String moneyText(Money m) {
  final digits = m.minor.abs().toString().padLeft(
    m.currency == Currency.usd ? 3 : 1,
    '0',
  );
  final whole = m.currency == Currency.usd
      ? digits.substring(0, digits.length - 2)
      : digits;
  final grouped = whole.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return '${m.minor < 0 ? '-' : ''}$grouped${m.currency == Currency.usd ? '.${digits.substring(digits.length - 2)}' : ''} ${currencyAr(m.currency)}';
}

int? decimalInput(
  String? text,
  int places,
  String label, {
  bool optional = false,
}) {
  final s = normalizeDigits(text ?? '').trim().replaceAll('٫', '.');
  if (s.isEmpty && optional) return null;
  if (!RegExp(r'^\d+(?:\.\d+)?$').hasMatch(s)) {
    throw FormatException('أدخل $label.');
  }
  final parts = s.split('.');
  if (parts.length > 1 && parts[1].length > places) {
    throw FormatException('$label: الحد $places منازل عشرية.');
  }
  final scale = BigInt.from(10).pow(places);
  final n =
      BigInt.parse(parts[0]) * scale +
      BigInt.parse(parts.length == 1 ? '0' : parts[1].padRight(places, '0'));
  if (n > BigInt.from(99999999999999)) {
    throw FormatException('$label أكبر من الحد المدعوم.');
  }
  return n.toInt();
}

Fields pricingDefaults() => {
  'currency': 'syp',
  'priceCurrency': 'syp',
  'costCurrency': 'syp',
  'method': 'area',
  'taxEnabled': 'false',
  'discountType': 'none',
};
Fields readFields(Object? value) {
  if (value is! Map ||
      value.entries.any(
        (e) =>
            e.key is! String ||
            e.value is! String ||
            (e.value as String).length > 2000,
      )) {
    throw const FormatException('بيانات التسعير غير صالحة.');
  }
  return Map<String, String>.from(value);
}

void validatePricingSettings(Fields f) {
  for (final key in ['currency', 'priceCurrency', 'costCurrency']) {
    if (!['syp', 'usd'].contains(f[key])) {
      throw const FormatException('اختر العملة.');
    }
  }
  if (!['area', 'cost', 'fixed'].contains(f['method'])) {
    throw const FormatException('اختر طريقة التسعير.');
  }
  final rate = decimalInput(f['rate'], 3, 'سعر الصرف', optional: true);
  if (rate != null && rate <= 0) {
    throw const FormatException('سعر الصرف يجب أن يكون موجباً.');
  }
  final currency = Currency.values.byName(f['priceCurrency']!);
  decimalInput(
    f['areaPrice'],
    currency == Currency.usd ? 2 : 0,
    'سعر المتر',
    optional: true,
  );
  for (final key in ['overhead', 'profit']) {
    final n = decimalInput(
      f[key],
      2,
      key == 'profit' ? 'نسبة الربح' : 'نسبة المصاريف',
      optional: true,
    );
    if (n != null && n > 1000000) {
      throw const FormatException('النسبة أكبر من الحد المدعوم.');
    }
  }
  final min = decimalInput(
    f['minimumArea'],
    6,
    'الحد الأدنى للمساحة',
    optional: true,
  );
  if (min != null && min <= 0) {
    throw const FormatException('مساحة الحد الأدنى يجب أن تكون موجبة.');
  }
  if (f['taxEnabled'] == 'true') {
    final tax = decimalInput(f['tax'], 2, 'نسبة الضريبة')!;
    if (tax > 10000) throw const FormatException('الضريبة لا تتجاوز 100٪.');
  }
  final round = decimalInput(
    f['roundStep'],
    f['currency'] == 'usd' ? 2 : 0,
    'خطوة التقريب',
    optional: true,
  );
  if (round != null && round <= 0) {
    throw const FormatException('خطوة التقريب يجب أن تكون موجبة.');
  }
  final days = decimalInput(f['validDays'], 0, 'مدة الصلاحية', optional: true);
  if (days != null && (days <= 0 || days > 3650)) {
    throw const FormatException('مدة الصلاحية بين يوم و3650 يوماً.');
  }
}

Map<String, Object?> moneyJson(Money m) => {
  'currency': m.currency.name,
  'minor': m.minor,
};
Money moneyRead(Object? value) {
  final j = value as Map;
  return Money(
    Currency.values.byName(j['currency'] as String),
    j['minor'] as int,
  );
}

Map<String, Object?> quoteJson(Quote q) => {
  'currency': q.currency.name,
  'rate': q.rate?.sypPerUsdMilli,
  'lines': [
    for (final l in q.lines)
      {
        'description': l.description,
        'quantity': l.quantity,
        'unitPrice': moneyJson(l.unitPrice),
        'unitCost': l.unitCost == null ? null : moneyJson(l.unitCost!),
        'area': l.chargedAreaMm2,
        'extra': l.isExtra,
      },
  ],
  'subtotal': moneyJson(q.subtotal),
  'discount': moneyJson(q.discount),
  'taxBp': q.taxBp,
  'tax': moneyJson(q.tax),
  'step': q.roundingStepMinor,
  'adjustment': moneyJson(q.roundingAdjustment),
  'total': moneyJson(q.total),
  'cost': q.totalCost == null ? null : moneyJson(q.totalCost!),
};
Quote quoteRead(Object? value) {
  final j = value as Map;
  final q = Quote(
    currency: Currency.values.byName(j['currency'] as String),
    rate: j['rate'] == null
        ? null
        : ExchangeRate(sypPerUsdMilli: j['rate'] as int),
    lines: [
      for (final l in j['lines'] as List)
        QuoteLine(
          description: l['description'] as String,
          quantity: l['quantity'] as int,
          unitPrice: moneyRead(l['unitPrice']),
          unitCost: l['unitCost'] == null ? null : moneyRead(l['unitCost']),
          chargedAreaMm2: l['area'] as int?,
          isExtra: l['extra'] as bool,
        ),
    ],
    subtotal: moneyRead(j['subtotal']),
    discount: moneyRead(j['discount']),
    taxBp: j['taxBp'] as int?,
    tax: moneyRead(j['tax']),
    roundingStepMinor: j['step'] as int?,
    roundingAdjustment: moneyRead(j['adjustment']),
    total: moneyRead(j['total']),
    totalCost: j['cost'] == null ? null : moneyRead(j['cost']),
  );
  final amounts = [
    q.subtotal,
    q.discount,
    q.tax,
    q.roundingAdjustment,
    q.total,
    if (q.totalCost != null) q.totalCost!,
    for (final l in q.lines) l.unitPrice,
    for (final l in q.lines)
      if (l.unitCost != null) l.unitCost!,
  ];
  if (q.lines.isEmpty ||
      amounts.any((m) => m.currency != q.currency) ||
      q.lines.any(
        (l) =>
            l.quantity <= 0 ||
            l.unitPrice.minor < 0 ||
            (l.unitCost?.minor ?? 0) < 0,
      ) ||
      q.subtotal !=
          q.lines.fold(Money.zero(q.currency), (v, l) => v + l.total) ||
      q.discount.minor < 0 ||
      q.discount.minor > q.subtotal.minor ||
      q.tax.minor < 0 ||
      q.total != q.subtotal - q.discount + q.tax + q.roundingAdjustment ||
      q.total.minor < 0) {
    throw const FormatException('نتيجة العرض المحفوظ غير متسقة.');
  }
  final allCosts = q.lines.every((l) => l.unitCost != null);
  if ((allCosts &&
          q.totalCost !=
              q.lines.fold(
                Money.zero(q.currency),
                (v, l) => v + l.totalCost!,
              )) ||
      (!allCosts && q.totalCost != null) ||
      (q.taxBp != null && (q.taxBp! < 0 || q.taxBp! > 10000)) ||
      (q.roundingStepMinor != null && q.roundingStepMinor! <= 0)) {
    throw const FormatException('تكلفة العرض أو إعداداته غير متسقة.');
  }
  return q;
}

class QuoteInput {
  QuoteInput({
    required this.fields,
    required this.design,
    required this.title,
    required this.extras,
  });
  final Fields fields;
  final DesignSnapshot design;
  final String title;
  final List<Fields> extras;
  Map<String, Object?> toJson() => {
    'fields': fields,
    'design': design.toJson(),
    'title': title,
    'extras': extras,
  };
  factory QuoteInput.fromJson(Map<String, Object?> j) => QuoteInput(
    fields: readFields(j['fields']),
    design: DesignSnapshot.fromJson(
      Map<String, Object?>.from(j['design'] as Map),
    ),
    title: j['title'] as String,
    extras: [for (final e in j['extras'] as List) readFields(e)],
  );
  Quote calculate() => priceItems(fields, [
    PriceableItem(
      description: title,
      quantity: design.design.quantity,
      areaMm2: design.design.widthMm * design.design.heightMm,
      cost: fields['cost'],
      fixedPrice: fields['fixedPrice'],
    ),
  ], extras);
}

/// One priced line: a design (with its own cost/fixed price when the method
/// needs one) before the quote is built.
class PriceableItem {
  const PriceableItem({
    required this.description,
    required this.quantity,
    required this.areaMm2,
    this.cost,
    this.fixedPrice,
  });
  final String description;
  final int quantity;
  final int areaMm2;
  final String? cost;
  final String? fixedPrice;
}

/// The only pricing calculation for issued quotes: [f] holds the pricing
/// settings, [items] the designs, [extras] the services.
Quote priceItems(Fields f, List<PriceableItem> items, List<Fields> extras) {
  validatePricingSettings(f);
  if (extras.any(
    (e) =>
        (e['description'] ?? '').trim().isEmpty ||
        (e['description'] ?? '').length > 200,
  )) {
    throw const FormatException('أدخل وصفاً لكل خدمة (حتى 200 حرف).');
  }
  final currency = Currency.values.byName(f['currency']!);
  final priceCurrency = Currency.values.byName(f['priceCurrency']!);
  final costCurrency = Currency.values.byName(f['costCurrency']!);
  Money price(String? text, Currency c, String label) =>
      Money(c, decimalInput(text, c == Currency.usd ? 2 : 0, label)!);
  Money? costOf(String? text) =>
      (text ?? '').trim().isEmpty ? null : price(text, costCurrency, 'التكلفة');
  PricingMethod methodFor(PriceableItem item) => switch (f['method']) {
    'area' => AreaPricing(
      pricePerSquareMetre: price(f['areaPrice'], priceCurrency, 'سعر المتر'),
      minimumAreaMm2: decimalInput(
        f['minimumArea'],
        6,
        'الحد الأدنى للمساحة',
        optional: true,
      ),
    ),
    'cost' => CostPlusPricing(
      overheadBp: decimalInput(f['overhead'], 2, 'نسبة المصاريف')!,
      profitBp: decimalInput(f['profit'], 2, 'نسبة الربح')!,
    ),
    _ => FixedPricing(
      unitPrice: price(item.fixedPrice, priceCurrency, 'السعر النهائي'),
    ),
  };
  final Discount? discount = switch (f['discountType']) {
    'amount' => AmountDiscount(
      price(f['discountValue'], currency, 'مبلغ الخصم'),
    ),
    'percent' => PercentDiscount(
      decimalInput(f['discountValue'], 2, 'نسبة الخصم')!,
    ),
    _ => null,
  };
  final rate = decimalInput(f['rate'], 3, 'سعر الصرف', optional: true);
  return buildQuote(
    currency: currency,
    items: [
      for (final item in items)
        PricingItem(
          description: item.description,
          quantity: item.quantity,
          method: methodFor(item),
          areaMm2: item.areaMm2,
          unitCost: costOf(item.cost),
        ),
    ],
    extras: [
      for (final e in extras)
        ExtraLine(
          description: e['description'] ?? '',
          quantity: decimalInput(e['quantity'], 0, 'عدد الخدمة')!,
          unitPrice: price(e['price'], priceCurrency, 'سعر الخدمة'),
          unitCost: (e['cost'] ?? '').isEmpty
              ? null
              : price(e['cost'], costCurrency, 'تكلفة الخدمة'),
        ),
    ],
    discount: discount,
    taxBp: f['taxEnabled'] == 'true'
        ? decimalInput(f['tax'], 2, 'نسبة الضريبة')
        : null,
    roundTotalToMinor: decimalInput(
      f['roundStep'],
      currency == Currency.usd ? 2 : 0,
      'خطوة التقريب',
      optional: true,
    ),
    rate: rate == null ? null : ExchangeRate(sypPerUsdMilli: rate),
  );
}
