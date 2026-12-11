import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';
import '../../data/quote_repository.dart';
import '../../data/design_repository.dart';
import '../../data/pricing_models.dart';
import '../finance/amount_field.dart';
import '../../documents/quote_pdf.dart';
import 'pricing_fields.dart';
import '../owner/worker_gate.dart';

class QuotePage extends StatefulWidget {
  const QuotePage({required this.designId, required this.designs, super.key});
  final int designId;
  final DesignRepository designs;
  @override
  State<QuotePage> createState() => _QuotePageState();
}

class _QuotePageState extends State<QuotePage> {
  late final repo = QuoteRepository(widget.designs.db);
  Fields? fields;
  DesignSnapshot? design;
  String title = '';
  final extras = <Fields>[];
  List<IssuedQuote> issued = [];
  Quote? result;
  String? error;
  String? rootId;
  int revision = 0;
  bool busy = false;
  Set<String> invalid = const {};
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  /// Required text fields that are still empty.
  Set<String> missing() => {
    for (final k in const ['workshop', 'customer', 'number'])
      if ((fields![k] ?? '').trim().isEmpty) k,
  };

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final f = await repo.settings();
      final d = await widget.designs.load(widget.designId);
      final list = await repo.list(widget.designId);
      if (mounted) {
        setState(() {
          fields = f;
          design = d.$2;
          title = d.$1;
          issued = list;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'تعذّر تحميل التصميم أو إعدادات التسعير.');
      }
    }
  }

  QuoteInput input() => QuoteInput(
    fields: {...fields!},
    design: design!,
    title: title,
    extras: [
      for (final e in extras) {...e},
    ],
  );
  void fail(Object e) {
    setState(
      () => error = e is PricingException
          ? e.messageAr
          : e is FormatException
          ? e.message
          : 'راجع الحقول والأرقام المدخلة.',
    );
  }

  Future<void> issue() async {
    if (busy) return;
    final empty = missing();
    if (empty.isNotEmpty) {
      setState(() {
        invalid = empty;
        error = 'أكمل الحقول المعلّمة بالأحمر في أعلى الصفحة.';
      });
      if (scroll.hasClients) {
        await scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
      return;
    }
    setState(() => busy = true);
    try {
      final q = await repo.issue(widget.designId, input(), rootId: rootId);
      final list = await repo.list(widget.designId);
      if (mounted) {
        setState(() {
          issued = list;
          rootId = q.row.rootId;
          result = q.result;
          error = null;
        });
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => QuotePdfPage(quote: q)),
        );
      }
    } catch (e) {
      if (mounted) fail(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => NotForWorker(
    db: widget.designs.db,
    blocked: const WorkerBlockedText(),
    child: Builder(builder: _section),
  );

  Widget _section(BuildContext context) {
    final f = fields;
    if (f == null) return Center(child: Text(error ?? 'جارٍ التحميل'));
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'التسعير من التصميم المحفوظ؛ احفظ تعديلات الرسم أولاً. العرض الصادر لقطة مستقلة لا تتغير مع الإعدادات.',
        ),
        Text(
          '$title · ${design!.design.widthMm} × ${design!.design.heightMm} مم · العدد ${design!.design.quantity}',
        ),
        PricingEditor(
          key: ValueKey(revision),
          fields: f,
          onChanged: () => setState(() {
            result = null;
            if (invalid.isNotEmpty) invalid = missing();
          }),
          quote: true,
          invalid: invalid,
          ownerFields: [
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
            for (final (i, e) in extras.indexed)
              AmountField(
                fieldKey: ValueKey('extra-cost-$revision-$i'),
                label: 'تكلفة خدمة ${i + 1} (اختياري)',
                syp: f['costCurrency'] == 'syp',
                initialValue: e['cost'],
                onChanged: (v) => setState(() {
                  e['cost'] = v;
                  result = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        const Text('الخدمات الإضافية'),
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
                      key: ValueKey('extra-$revision-$i-${entry.key}'),
                      initialValue: e[entry.key],
                      decoration: InputDecoration(labelText: entry.value),
                      onChanged: (v) => setState(() {
                        e[entry.key] = v;
                        result = null;
                      }),
                    ),
                  AmountField(
                    fieldKey: ValueKey('extra-$revision-$i-price'),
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
          key: const ValueKey('add-quote-extra'),
          onPressed: () => setState(() {
            extras.add({});
            revision++;
          }),
          icon: const Icon(Icons.add),
          label: const Text('إضافة خدمة'),
        ),
        if (error != null) Text(error!, key: const ValueKey('quote-error')),
        OutlinedButton(
          key: const ValueKey('calculate-quote'),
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
                '${l.quantity} × ${moneyText(l.unitPrice)}\nالإجمالي: ${moneyText(l.total)}',
              ),
            ),
          Text('المجموع الفرعي: ${moneyText(result!.subtotal)}'),
          Text('الخصم: ${moneyText(result!.discount)}'),
          if (result!.taxBp != null) Text('الضريبة: ${moneyText(result!.tax)}'),
          if (result!.roundingStepMinor != null)
            Text('فرق التقريب: ${moneyText(result!.roundingAdjustment)}'),
          Text(
            'المجموع: ${moneyText(result!.total)}',
            key: const ValueKey('quote-total'),
          ),
        ],
        FilledButton(
          key: const ValueKey('issue-quote'),
          onPressed: busy ? null : issue,
          child: Text(
            rootId == null ? 'إصدار عرض سعر PDF' : 'إصدار نسخة جديدة من العرض',
          ),
        ),
        const SizedBox(height: 16),
        const Text('العروض الصادرة — محفوظة بأسعارها الأصلية'),
        for (final q in issued)
          Card(
            child: ListTile(
              title: Text('${q.input.fields['number']} · v${q.row.version}'),
              subtitle: Text(moneyText(q.result.total)),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => QuotePdfPage(quote: q)),
              ),
              trailing: IconButton(
                tooltip: 'تحرير كنسخة جديدة',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => setState(() {
                  fields = {...q.input.fields};
                  extras
                    ..clear()
                    ..addAll(q.input.extras.map((e) => {...e}));
                  design = q.input.design;
                  title = q.input.title;
                  rootId = q.row.rootId;
                  result = q.result;
                  revision++;
                  error = null;
                }),
              ),
            ),
          ),
      ],
    );
  }
}
