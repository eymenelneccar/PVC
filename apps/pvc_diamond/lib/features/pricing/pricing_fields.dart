import 'package:flutter/material.dart';
import '../../data/lira.dart';
import '../../data/pricing_models.dart';
import '../finance/amount_field.dart';

class PricingEditor extends StatefulWidget {
  const PricingEditor({
    required this.fields,
    this.quote = false,
    this.ownerFields = const [],
    this.onChanged,
    this.invalid = const {},
    this.perItemPrices = false,
    super.key,
  });

  /// An order quote: the final price and cost are entered per design, so the
  /// single «السعر النهائي» and «تكلفة الوحدة» fields are hidden.
  final bool perItemPrices;

  /// Keys of required fields that are empty (shown with an error).
  final Set<String> invalid;
  final Fields fields;
  final VoidCallback? onChanged;
  final bool quote;
  final List<Widget> ownerFields;
  @override
  State<PricingEditor> createState() => _PricingEditorState();
}

class _PricingEditorState extends State<PricingEditor> {
  /// In a quote the workshop details come from the settings; they are only
  /// shown here when the settings do not have them yet.
  late final bool _askWorkshop =
      !widget.quote ||
      [
        'workshop',
        'address',
        'phone',
      ].any((k) => (widget.fields[k] ?? '').trim().isEmpty);
  Widget field(String key, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      key: ValueKey('price-$key'),
      initialValue: widget.fields[key] ?? '',
      decoration: InputDecoration(
        labelText: label,
        errorText: widget.invalid.contains(key) ? 'مطلوب' : null,
      ),
      onChanged: (v) {
        widget.fields[key] = v;
        if (key == 'rate') {
          widget.fields['rateUpdatedAt'] = DateTime.now()
              .toUtc()
              .toIso8601String();
        }
        widget.onChanged?.call();
      },
    ),
  );

  /// An amount in the currency chosen under [currencyKey]; with liras it
  /// offers the old-lira helper (stored amounts stay in new liras).
  Widget money(String key, String label, String currencyKey) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: AmountField(
      fieldKey: ValueKey('price-$key'),
      label: label,
      syp: widget.fields[currencyKey] == 'syp',
      initialValue: widget.fields[key] ?? '',
      errorText: widget.invalid.contains(key) ? 'مطلوب' : null,
      onChanged: (v) {
        widget.fields[key] = v;
        widget.onChanged?.call();
      },
    ),
  );
  Widget choice(String key, String label, Map<String, String> options) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          key: ValueKey('price-$key'),
          isExpanded: true,
          initialValue: widget.fields[key],
          decoration: InputDecoration(labelText: label),
          items: [
            for (final e in options.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            setState(() => widget.fields[key] = v!);
            widget.onChanged?.call();
          },
        ),
      );
  static const currencies = {'syp': 'ليرة سورية', 'usd': 'دولار أميركي'};
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_askWorkshop) ...[
        field('workshop', 'اسم الورشة'),
        field('address', 'العنوان'),
        field('phone', 'الهاتف'),
      ],
      if (widget.quote) ...[
        field('customer', 'اسم الزبون'),
        field('number', 'رقم العرض'),
      ],
      choice('currency', 'عملة العرض', currencies),
      choice('priceCurrency', 'عملة الأسعار والخدمات', currencies),
      choice('costCurrency', 'عملة التكلفة', currencies),
      field('rate', 'سعر الصرف: ليرة لكل دولار (3 منازل)'),
      Text(
        'آخر تعديل لسعر الصرف: ${widget.fields['rateUpdatedAt'] ?? 'غير مدخل'}',
      ),
      const SizedBox(height: 12),
      choice('method', 'طريقة التسعير', {
        'area': 'بالمتر المربع',
        'cost': 'تكلفة + مصاريف + ربح',
        'fixed': 'سعر نهائي',
      }),
      if (widget.fields['method'] == 'area') ...[
        money('areaPrice', 'سعر المتر المربع', 'priceCurrency'),
        field('minimumArea', 'الحد الأدنى للمساحة م² (اختياري)'),
      ],
      if (widget.fields['method'] == 'fixed' &&
          widget.quote &&
          !widget.perItemPrices)
        money('fixedPrice', 'السعر النهائي للوحدة', 'priceCurrency'),
      if (!widget.quote && widget.fields['method'] == 'cost') ...[
        field('overhead', 'نسبة المصاريف ٪'),
        field('profit', 'نسبة الربح ٪'),
      ],
      if (widget.quote)
        ExpansionTile(
          key: const ValueKey('quote-owner'),
          title: const Text('لصاحب الورشة'),
          childrenPadding: const EdgeInsets.all(12),
          children: [
            if (!widget.perItemPrices)
              money(
                'cost',
                'تكلفة الوحدة (اختياري إلا عند التسعير بالتكلفة)',
                'costCurrency',
              ),
            if (widget.fields['method'] == 'cost') ...[
              field('overhead', 'نسبة المصاريف ٪'),
              field('profit', 'نسبة الربح ٪'),
            ],
            ...widget.ownerFields,
          ],
        ),
      SwitchListTile(
        key: const ValueKey('price-tax-enabled'),
        title: const Text('تفعيل الضريبة'),
        value: widget.fields['taxEnabled'] == 'true',
        onChanged: (v) {
          setState(() => widget.fields['taxEnabled'] = '$v');
          widget.onChanged?.call();
        },
      ),
      if (widget.fields['taxEnabled'] == 'true') field('tax', 'نسبة الضريبة ٪'),
      money('roundStep', 'خطوة تقريب المجموع (فارغ = بدون تقريب)', 'currency'),
      field('validDays', 'مدة صلاحية العرض بالأيام'),
      SwitchListTile(
        key: const ValueKey('price-old-lira-line'),
        title: const Text('سطر الليرة القديمة في PDF'),
        subtitle: const Text(
          'يُكتب تحت المجموع بالليرة: (تعادل 1,500,000 ليرة قديمة)',
        ),
        value: showOldLiraLine(widget.fields),
        onChanged: (v) {
          setState(() => widget.fields[oldLiraLineKey] = '$v');
          widget.onChanged?.call();
        },
      ),
      if (widget.quote) ...[
        choice('discountType', 'الخصم', {
          'none': 'بدون خصم',
          'amount': 'بمبلغ',
          'percent': 'بنسبة',
        }),
        if (widget.fields['discountType'] == 'percent')
          field('discountValue', 'نسبة الخصم ٪'),
        if (widget.fields['discountType'] == 'amount')
          money('discountValue', 'مبلغ الخصم بعملة العرض', 'currency'),
      ],
    ],
  );
}
