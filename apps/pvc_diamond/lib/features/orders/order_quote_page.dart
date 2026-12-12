import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'dart:convert';

import '../../data/database.dart';
import '../../data/design_preview.dart';
import '../../data/design_repository.dart';
import '../../data/order_quote_repository.dart';
import '../../data/order_repository.dart';
import '../../data/pricing_models.dart';
import '../../data/production_repository.dart';
import '../finance/amount_field.dart';
import '../../data/quote_repository.dart';
import '../../documents/order_quote_pdf.dart';
import '../pricing/pricing_fields.dart';
import '../owner/worker_gate.dart';

/// Prices a whole order in one quote. The designs are frozen into the quote
/// when it is issued; later edits never change an issued version.
/// The quote fields with each item's preview colours frozen in when the
/// coloured previews are on (display only: prices never read them).
Fields withFrozenPreviews(Fields fields, List<DesignPreview> previews) {
  final f = {
    for (final e in fields.entries)
      if (!e.key.startsWith('previewItem')) e.key: e.value,
  };
  if (f[colourPreviewsKey] == 'true') {
    for (final (i, p) in previews.indexed) {
      f[previewFieldKey(i)] = jsonEncode(p.toJson());
    }
  }
  return f;
}

class OrderQuotePage extends StatefulWidget {
  const OrderQuotePage({
    required this.db,
    required this.orderId,
    required this.customerName,
    super.key,
  });
  final AppDatabase db;
  final int orderId;
  final String customerName;
  @override
  State<OrderQuotePage> createState() => _OrderQuotePageState();
}

class _OrderQuotePageState extends State<OrderQuotePage> {
  late final quotes = OrderQuoteRepository(widget.db);
  Fields? fields;
  List<OrderQuoteItem> items = [];

  /// Preview colours of each item (the saved design's, or those frozen in
  /// the quote being copied), by index into [items].
  List<DesignPreview> previews = [];

  /// Per-item final price / cost, by index into [items].
  final prices = <int, String>{};
  final costs = <int, String>{};
  final extras = <Fields>[];
  List<IssuedOrderQuote> issued = [];
  Quote? result;
  String? error;
  String? rootId;

  /// The customer's phone and the order's name, for the WhatsApp text.
  String customerPhone = '';
  String orderTitle = '';
  int revision = 0;
  bool busy = false;
  Set<String> invalid = const {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final f = await QuoteRepository(widget.db).settings();
      final lines = await OrderRepository(widget.db).lines(widget.orderId);
      final designs = DesignRepository(widget.db);
      final loaded = <OrderQuoteItem>[];
      final colours = <DesignPreview>[];
      final previewRepo = DesignPreviewRepository(widget.db);
      final production = ProductionRepository(widget.db);
      var anyColours = false;
      for (final l in lines) {
        final (title, snapshot) = await designs.load(l.designId);
        loaded.add(
          OrderQuoteItem(
            title: title,
            location: l.location,
            design: snapshot,
            // Read now, frozen into the quote when it is issued.
            glassSpec: await production.glassSpec(l.designId),
          ),
        );
        final saved = await previewRepo.saved(l.designId);
        anyColours |= saved != null;
        colours.add(saved ?? DesignPreview());
      }
      final list = await quotes.list(widget.orderId);
      final orders = OrderRepository(widget.db);
      final order = await orders.order(widget.orderId);
      final customer = await orders.customer(order.customerId);
      if (mounted) {
        setState(() {
          customerPhone = customer.phone;
          orderTitle = order.title;
          fields = {
            ...f,
            if ((f['customer'] ?? '').trim().isEmpty)
              'customer': widget.customerName,
            // Colours chosen in the item editor print by default; the
            // owner can still switch them off. Never changes a price.
            if (anyColours) colourPreviewsKey: 'true',
          };
          items = loaded;
          previews = colours;
          issued = list;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'تعذّر تحميل تصاميم الطلبية أو إعدادات التسعير.',
        );
      }
    }
  }

  Set<String> missing() => {
    for (final k in const ['workshop', 'customer', 'number'])
      if ((fields![k] ?? '').trim().isEmpty) k,
  };

  /// The fields to issue with: the colours of every item are frozen into
  /// the quote when the coloured previews are on (display only: they do not
  /// enter any price).
  Fields issuedFields() => withFrozenPreviews(fields!, previews);

  OrderQuoteInput input() => OrderQuoteInput(
    fields: issuedFields(),
    items: [
      for (final (i, it) in items.indexed)
        OrderQuoteItem(
          title: it.title,
          location: it.location,
          design: it.design,
          cost: costs[i] ?? '',
          fixedPrice: prices[i] ?? '',
          glassSpec: it.glassSpec,
        ),
    ],
    extras: [
      for (final e in extras) {...e},
    ],
  );

  void fail(Object e) => setState(
    () => error = e is PricingException
        ? e.messageAr
        : e is FormatException
        ? e.message
        : 'راجع الحقول والأرقام المدخلة.',
  );

  Future<void> issue() async {
    if (busy) return;
    final empty = missing();
    if (empty.isNotEmpty) {
      setState(() {
        invalid = empty;
        error = 'أكمل الحقول المعلّمة بالأحمر.';
      });
      return;
    }
    setState(() => busy = true);
    try {
      final q = await quotes.issue(widget.orderId, input(), rootId: rootId);
      final list = await quotes.list(widget.orderId);
      if (!mounted) return;
      setState(() {
        issued = list;
        rootId = q.row.rootId;
        result = q.result;
        error = null;
      });
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => pdfPage(q)),
      );
    } catch (e) {
      if (mounted) fail(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void editAsNewVersion(IssuedOrderQuote q) => setState(() {
    fields = {...q.input.fields};
    items = [...q.input.items];
    previews = [
      for (final (i, _) in q.input.items.indexed)
        previewFromField(q.input.fields[previewFieldKey(i)]),
    ];
    prices
      ..clear()
      ..addAll({
        for (final (i, it) in q.input.items.indexed)
          if (it.fixedPrice.isNotEmpty) i: it.fixedPrice,
      });
    costs
      ..clear()
      ..addAll({
        for (final (i, it) in q.input.items.indexed)
          if (it.cost.isNotEmpty) i: it.cost,
      });
    extras
      ..clear()
      ..addAll(q.input.extras.map((e) => {...e}));
    rootId = q.row.rootId;
    result = q.result;
    revision++;
    error = null;
  });

  OrderQuotePdfPage pdfPage(IssuedOrderQuote q) => OrderQuotePdfPage(
    quote: q,
    db: widget.db,
    customerPhone: customerPhone,
    orderTitle: orderTitle,
  );

  Widget itemField(
    String key,
    String label,
    Map<int, String> store,
    int i, {
    required bool syp,
  }) => AmountField(
    fieldKey: ValueKey('$key-$revision-$i'),
    label: label,
    syp: syp,
    initialValue: store[i],
    onChanged: (v) => setState(() {
      store[i] = v;
      result = null;
    }),
  );

  @override
  Widget build(BuildContext context) => NotForWorker(
    db: widget.db,
    blocked: const WorkerBlockedText(),
    child: Builder(builder: _section),
  );

  Widget _section(BuildContext context) {
    final f = fields;
    if (f == null) return Center(child: Text(error ?? 'جارٍ التحميل'));
    final fixed = f['method'] == 'fixed';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          rootId == null
              ? 'التسعير من التصاميم المحفوظة في الطلبية الآن. العرض الصادر لقطة لا تتغيّر لاحقاً.'
              : 'تحرير نسخة جديدة: البنود كما كانت في العرض الأصلي.',
        ),
        const SizedBox(height: 8),
        for (final (i, it) in items.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${i + 1}. ${it.description}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${it.design.design.widthMm} × ${it.design.design.heightMm} مم · العدد ${it.design.design.quantity}',
                  ),
                  if (fixed)
                    itemField(
                      'item-price',
                      'السعر النهائي للوحدة',
                      prices,
                      i,
                      syp: f['priceCurrency'] == 'syp',
                    ),
                ],
              ),
            ),
          ),
        PricingEditor(
          key: ValueKey(revision),
          fields: f,
          quote: true,
          perItemPrices: true,
          invalid: invalid,
          onChanged: () => setState(() {
            result = null;
            if (invalid.isNotEmpty) invalid = missing();
          }),
          ownerFields: [
            for (final (i, it) in items.indexed)
              itemField(
                'item-cost',
                'تكلفة الوحدة: ${it.title}${f['method'] == 'cost' ? '' : ' (اختياري)'}',
                costs,
                i,
                syp: f['costCurrency'] == 'syp',
              ),
            if (result != null) ...[
              Text(
                'التكلفة: ${result!.totalCost == null ? 'غير مدخلة لكل البنود' : moneyText(result!.totalCost!)}',
              ),
              Text(
                'الربح: ${result!.profit == null ? 'غير محسوب' : moneyText(result!.profit!)}',
              ),
              if (result!.belowCost || result!.lines.any((l) => l.belowCost))
                const Text('أقل من التكلفة'),
            ],
          ],
        ),
        SwitchListTile(
          key: const ValueKey('quote-colour-previews'),
          title: const Text('إضافة المعاينة الملوّنة إلى عرض السعر'),
          subtitle: const Text(
            'صورة ملوّنة لكل بند بدل الرسم الخطي (الألوان من «معاينة ملوّنة»).',
          ),
          value: f[colourPreviewsKey] == 'true',
          onChanged: (v) => setState(() => f[colourPreviewsKey] = '$v'),
        ),
        const SizedBox(height: 12),
        const Text('الخدمات (تركيب، نقل، فك...)'),
        for (final (i, e) in extras.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  for (final entry in {
                    'description': 'وصف الخدمة',
                    'quantity': 'العدد',
                  }.entries)
                    TextFormField(
                      key: ValueKey('oextra-$revision-$i-${entry.key}'),
                      initialValue: e[entry.key],
                      decoration: InputDecoration(labelText: entry.value),
                      onChanged: (v) => setState(() {
                        e[entry.key] = v;
                        result = null;
                      }),
                    ),
                  AmountField(
                    fieldKey: ValueKey('oextra-$revision-$i-price'),
                    label: 'سعر الوحدة',
                    syp: f['priceCurrency'] == 'syp',
                    initialValue: e['price'],
                    onChanged: (v) => setState(() {
                      e['price'] = v;
                      result = null;
                    }),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      extras.removeAt(i);
                      revision++;
                      result = null;
                    }),
                    child: const Text('إزالة الخدمة'),
                  ),
                ],
              ),
            ),
          ),
        TextButton.icon(
          key: const ValueKey('add-order-extra'),
          onPressed: () => setState(() {
            extras.add({'quantity': '1'});
            revision++;
          }),
          icon: const Icon(Icons.add),
          label: const Text('إضافة خدمة'),
        ),
        if (error != null)
          Text(
            error!,
            key: const ValueKey('order-quote-error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        OutlinedButton(
          key: const ValueKey('calculate-order-quote'),
          onPressed: () {
            try {
              final q = input().calculate();
              setState(() {
                result = q;
                error = null;
              });
            } catch (e) {
              fail(e);
            }
          },
          child: const Text('حساب السعر'),
        ),
        if (result != null) ...[
          for (final l in result!.lines)
            ListTile(
              title: Text(l.description),
              subtitle: Text(
                '${l.quantity} × ${moneyText(l.unitPrice)} = ${moneyText(l.total)}',
              ),
            ),
          Text('المجموع الفرعي: ${moneyText(result!.subtotal)}'),
          if (result!.discount.minor != 0)
            Text('الخصم: ${moneyText(result!.discount)}'),
          if (result!.taxBp != null) Text('الضريبة: ${moneyText(result!.tax)}'),
          Text(
            'المجموع: ${moneyText(result!.total)}',
            key: const ValueKey('order-quote-total'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
        const SizedBox(height: 8),
        FilledButton(
          key: const ValueKey('issue-order-quote'),
          onPressed: busy ? null : issue,
          child: Text(
            rootId == null ? 'إصدار عرض سعر PDF' : 'إصدار نسخة جديدة من العرض',
          ),
        ),
        const SizedBox(height: 16),
        const Text('العروض الصادرة — محفوظة بأسعارها وتصاميمها الأصلية'),
        for (final q in issued)
          Card(
            child: ListTile(
              title: Text('${q.input.fields['number']} · v${q.row.version}'),
              subtitle: Text(
                '${q.input.items.length} بند · ${moneyText(q.result.total)}',
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => pdfPage(q)),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  QuoteWhatsAppButton(
                    db: widget.db,
                    quote: q,
                    customerPhone: customerPhone,
                    orderTitle: orderTitle,
                    keyName: 'whatsapp-quote-${q.row.id}',
                  ),
                  IconButton(
                    tooltip: 'تحرير كنسخة جديدة',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => editAsNewVersion(q),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
