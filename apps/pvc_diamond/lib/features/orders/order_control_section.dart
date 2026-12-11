import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../data/database.dart';
import '../../data/device_settings.dart';
import '../../data/order_control.dart';
import '../../data/pricing_models.dart';
import '../../data/stock_repository.dart';
import '../finance/finance_widgets.dart';
import '../owner/owner_pin.dart';
import '../owner/worker_gate.dart';

String _bars(int bars, int mm) =>
    '$bars ${bars == 1 ? 'عود' : 'أعواد'} (${usageText(mm, UsageUnit.metre)})';

/// «المخطط والفعلي» on the order page (AGENT-016 part 3). Owner only: locked
/// behind the PIN like the expenses and profit, and absent in worker mode
/// (the order page leaves it out there).
class OrderControlSection extends StatefulWidget {
  const OrderControlSection({
    required this.db,
    required this.orderId,
    this.refreshToken = 0,
    super.key,
  });
  final AppDatabase db;
  final int orderId;
  final int refreshToken;
  @override
  State<OrderControlSection> createState() => _OrderControlSectionState();
}

class _OrderControlSectionState extends State<OrderControlSection> {
  late final repo = OrderControlRepository(widget.db);
  final percent = TextEditingController();
  OrderControl? control;
  bool ownerOpen = false;
  String? error;
  String? percentMessage;
  bool percentOk = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(OrderControlSection old) {
    super.didUpdateWidget(old);
    if (old.refreshToken != widget.refreshToken) load();
  }

  @override
  void dispose() {
    percent.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final open = await OwnerLock.of(widget.db).isOpen();
    if (!open) {
      if (mounted) setState(() => ownerOpen = false);
      return;
    }
    try {
      final c = await repo.load(widget.orderId);
      if (mounted) {
        setState(() {
          ownerOpen = true;
          control = c;
          error = null;
          percent.text = c.expenseWarnPercent?.toString() ?? '';
        });
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> savePercent() async {
    try {
      await OrderControlSettings.save(widget.db, percent.text);
      percentOk = true;
      percentMessage = percent.text.trim().isEmpty
          ? 'أُلغي التنبيه على المصاريف.'
          : 'حُفظت نسبة التنبيه لكل الطلبيات.';
      await load();
    } on FormatException catch (e) {
      setState(() {
        percentOk = false;
        percentMessage = e.message;
      });
    }
  }

  Widget missing(String label, String? reason, {Key? key}) =>
      AmountRow(label, '$notAvailableText: ${reason ?? ''}', key: key);

  @override
  Widget build(BuildContext context) => NotForWorker(
    db: widget.db,
    blocked: const WorkerBlockedText(),
    child: Builder(builder: _section),
  );

  Widget _section(BuildContext context) {
    if (!ownerOpen) {
      return Card(
        child: ListTile(
          key: const ValueKey('order-control-locked'),
          leading: const Icon(Icons.lock_outline),
          title: const Text('للمالك فقط: المخطط والفعلي'),
          subtitle: const Text('يحتاج رمز صاحب الورشة'),
          onTap: () async {
            if (await requireOwner(context, widget.db)) await load();
          },
        ),
      );
    }
    final c = control;
    final scheme = Theme.of(context).colorScheme;
    final warn = TextStyle(color: scheme.error, fontWeight: FontWeight.bold);
    return Card(
      child: ExpansionTile(
        key: const ValueKey('order-control'),
        title: const Text('المخطط والفعلي'),
        subtitle: Text(
          c == null
              ? 'للمالك فقط'
              : c.anyBarsOver || c.expensesOver
              ? 'يوجد فرق يحتاج انتباهك'
              : 'للمالك فقط · لا يظهر في مستندات الزبون',
          style: c != null && (c.anyBarsOver || c.expensesOver) ? warn : null,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) Text(error!, style: warn),
          if (c != null) ...[
            Text('المخطط', style: Theme.of(context).textTheme.titleSmall),
            if (c.quoteTotal != null)
              AmountRow(
                'إجمالي آخر عرض سعر',
                moneyText(c.quoteTotal!),
                key: const ValueKey('control-quote'),
              )
            else
              missing(
                'إجمالي آخر عرض سعر',
                c.quoteMissing,
                key: const ValueKey('control-quote'),
              ),
            if (c.plannedCost != null)
              AmountRow(
                'تكلفة البنود في العرض',
                moneyText(c.plannedCost!),
                key: const ValueKey('control-planned-cost'),
              )
            else
              missing(
                'تكلفة البنود في العرض',
                c.plannedCostMissing,
                key: const ValueKey('control-planned-cost'),
              ),
            const Divider(),
            Text(
              'الأعواد: المخطط في خطط القص المؤكدة ← المخصوم فعلاً من المخزن',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (c.barsMissing != null)
              Text(
                '$notAvailableText: ${c.barsMissing}',
                key: const ValueKey('control-bars-missing'),
              ),
            for (final b in c.bars)
              ListTile(
                key: ValueKey(
                  'control-bar-${b.key.materialCode}-${b.key.colour}',
                ),
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: b.overPlan
                    ? Icon(Icons.warning_amber, color: scheme.error)
                    : const Icon(Icons.straighten),
                title: Text(
                  b.key.colour.isEmpty
                      ? b.key.materialCode
                      : '${b.key.materialCode} · ${b.key.colour}',
                ),
                subtitle: Text(
                  'المخطط: ${_bars(b.plannedBars, b.plannedMm)}\n'
                  'الفعلي: ${b.actualMm == null
                      ? notAvailableText
                      : b.actualBars == null
                      ? usageText(b.actualMm!, UsageUnit.metre)
                      : _bars(b.actualBars!, b.actualMm!)}'
                  '${b.overPlan ? '\nخُصم أكثر من المخطط بـ ${usageText(b.actualMm! - b.plannedMm, UsageUnit.metre)}' : ''}',
                  style: b.overPlan ? warn : null,
                ),
              ),
            for (final (i, n) in c.notes.indexed)
              Text(n, key: ValueKey('control-note-$i')),
            const Divider(),
            Text('الفعلي', style: Theme.of(context).textTheme.titleSmall),
            if (c.moneyMissing != null) ...[
              missing(
                'المصاريف',
                c.moneyMissing,
                key: const ValueKey('control-expenses'),
              ),
              missing(
                'المقبوض',
                c.moneyMissing,
                key: const ValueKey('control-paid'),
              ),
            ] else ...[
              AmountRow(
                'المصاريف',
                moneyText(c.expenses!),
                key: const ValueKey('control-expenses'),
              ),
              AmountRow(
                'المقبوض',
                moneyText(c.paid!),
                key: const ValueKey('control-paid'),
              ),
            ],
            if (c.expenseLimit != null)
              AmountRow(
                'حد التنبيه (${c.expenseWarnPercent}% من العرض)',
                moneyText(c.expenseLimit!),
                key: const ValueKey('control-limit'),
              )
            else
              missing(
                'حد التنبيه للمصاريف',
                c.expenseLimitMissing,
                key: const ValueKey('control-limit'),
              ),
            if (c.expensesOver)
              Text(
                'المصاريف تجاوزت ${c.expenseWarnPercent}% من عرض السعر بـ '
                '${moneyText(c.expenses! - c.expenseLimit!)}.',
                key: const ValueKey('control-expenses-over'),
                style: warn,
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('control-percent'),
                    controller: percent,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'نسبة التنبيه للمصاريف %',
                      helperText: 'فارغة = بلا تنبيه. تنطبق على كل الطلبيات.',
                      helperMaxLines: 2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('control-percent-save'),
                  onPressed: savePercent,
                  child: const Text('حفظ'),
                ),
              ],
            ),
            if (percentMessage != null)
              Text(
                percentMessage!,
                key: const ValueKey('control-percent-message'),
                style: percentOk ? null : warn,
              ),
          ],
        ],
      ),
    );
  }
}
