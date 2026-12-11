import 'package:flutter/material.dart';
import '../../data/pricing_models.dart';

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
        field('areaPrice', 'سعر المتر المربع'),
        field('minimumArea', 'الحد الأدنى للمساحة م² (اختياري)'),
      ],
      if (widget.fields['method'] == 'fixed' &&
          widget.quote &&
          !widget.perItemPrices)
        field('fixedPrice', 'السعر النهائي للوحدة'),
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
              field('cost', 'تكلفة الوحدة (اختياري إلا عند التسعير بالتكلفة)'),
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
      field('roundStep', 'خطوة تقريب المجموع (فارغ = بدون تقريب)'),
      field('validDays', 'مدة صلاحية العرض بالأيام'),
      if (widget.quote) ...[
        choice('discountType', 'الخصم', {
          'none': 'بدون خصم',
          'amount': 'بمبلغ',
          'percent': 'بنسبة',
        }),
        if (widget.fields['discountType'] != 'none')
          field(
            'discountValue',
            widget.fields['discountType'] == 'percent'
                ? 'نسبة الخصم ٪'
                : 'مبلغ الخصم بعملة العرض',
          ),
      ],
    ],
  );
}
