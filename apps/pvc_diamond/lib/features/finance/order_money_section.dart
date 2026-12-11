import 'package:flutter/material.dart';

import '../../data/database.dart';
import '../../data/device_settings.dart';
import '../owner/owner_pin.dart';
import '../../data/finance_repository.dart';
import '../../data/pricing_models.dart';
import 'finance_pages.dart';
import 'finance_widgets.dart';
import '../owner/worker_gate.dart';

/// «الدفعات» of an order: agreed total, paid, remaining and the receipts;
/// then the owner-only expenses and profit (never on customer documents).
class OrderMoneySection extends StatefulWidget {
  const OrderMoneySection({
    required this.db,
    required this.orderId,
    this.refreshToken = 0,
    super.key,
  });
  final AppDatabase db;
  final int orderId;

  /// Bump to reload (for example after a quote was issued).
  final int refreshToken;
  @override
  State<OrderMoneySection> createState() => _OrderMoneySectionState();
}

class _OrderMoneySectionState extends State<OrderMoneySection> {
  late final repo = FinanceRepository(widget.db);
  OrderFinance? finance;
  String? error;

  /// False while an owner PIN is set and not typed this session.
  bool ownerOpen = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(OrderMoneySection old) {
    super.didUpdateWidget(old);
    if (old.refreshToken != widget.refreshToken) load();
  }

  Future<void> load() async {
    try {
      final f = await repo.orderFinance(widget.orderId);
      final open = await OwnerLock.of(widget.db).isOpen();
      if (mounted) {
        setState(() {
          finance = f;
          ownerOpen = open;
          error = null;
        });
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> open(Widget dialog) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => dialog);
    if (ok == true) await load();
  }

  Future<void> receiptActions(ReceiptView v) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('receipt-pdf'),
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('سند القبض PDF'),
              onTap: () => Navigator.pop(context, 'pdf'),
            ),
            if (v.reversal != null)
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: const Text('سند العكس PDF'),
                onTap: () => Navigator.pop(context, 'reversal-pdf'),
              ),
            if (!v.reversed)
              ListTile(
                key: const ValueKey('reverse-receipt'),
                leading: const Icon(Icons.undo),
                title: const Text('عكس السند (إلغاء بخطأ)'),
                onTap: () => Navigator.pop(context, 'reverse'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'pdf':
        await openReceiptPdf(context, widget.db, v.row.id);
      case 'reversal-pdf':
        await openReceiptPdf(context, widget.db, v.reversal!.id);
      case 'reverse':
        await open(
          ReasonDialog(
            title: 'عكس السند ${v.row.serial}',
            message:
                'لا يُحذف السند؛ يبقى مشطوباً وتحته سند عكس بالسبب، ويعود المبلغ غير مدفوع.',
            onSave: (reason) => repo.reverseReceipt(v.row.id, reason: reason),
          ),
        );
    }
  }

  Widget receiptTile(ReceiptView v) {
    final r = v.row;
    final strike = v.reversed
        ? const TextStyle(decoration: TextDecoration.lineThrough)
        : null;
    final converted = r.rateMilli == null
        ? ''
        : ' · بسعر ${FinanceRepository.rateText(r.rateMilli!)} = ${moneyText(v.applied)}';
    final cheque = r.method == 'cheque'
        ? ' · شيك ${r.chequeNumber} (${r.chequeBank}) يستحق ${dayText(r.chequeDue!)} · ${chequeStatusLabels[r.chequeStatus]}'
        : '';
    return Card(
      key: ValueKey('receipt-${r.serial}'),
      child: ListTile(
        onTap: () => receiptActions(v),
        title: Text('سند ${r.serial} · ${moneyText(v.amount)}', style: strike),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${dayText(r.date)} · ${receiptMethodLabels[r.method]}$converted$cheque',
              style: strike,
            ),
            if (r.note.isNotEmpty) Text(r.note, style: strike),
            if (v.reversal != null)
              Text(
                'عُكس بالسند ${v.reversal!.serial} (${dayText(v.reversal!.date)}): ${v.reversal!.note}',
                key: ValueKey('reversal-of-${r.serial}'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }

  Widget expenseTile(ExpenseView v) {
    final strike = v.reversed
        ? const TextStyle(decoration: TextDecoration.lineThrough)
        : null;
    return ListTile(
      key: ValueKey('expense-${v.row.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(
        '${v.row.description} · ${moneyText(v.amount)}',
        style: strike,
      ),
      subtitle: Text(
        [
          dayText(v.row.date),
          if (v.row.rateMilli != null) 'يعادل ${moneyText(v.applied)}',
          if (v.reversal != null) 'عُكس: ${v.reversal!.note}',
        ].join(' · '),
      ),
      trailing: v.reversed
          ? null
          : IconButton(
              tooltip: 'عكس المصروف',
              icon: const Icon(Icons.undo),
              onPressed: () => open(
                ReasonDialog(
                  title: 'عكس المصروف',
                  message: 'يبقى المصروف مشطوباً مع سبب العكس.',
                  onSave: (reason) =>
                      repo.reverseExpense(v.row.id, reason: reason),
                ),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) => NotForWorker(
    db: widget.db,
    blocked: const WorkerBlockedText(),
    child: Builder(builder: _section),
  );

  Widget _section(BuildContext context) {
    final f = finance;
    if (f == null) {
      return Text(error ?? 'جارٍ تحميل الدفعات');
    }
    final agreed = f.agreed;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('الدفعات', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (agreed == null)
                  const Text(
                    'لم يُحدد المبلغ المتفق عليه بعد: أصدر عرض سعر للطلبية أو أدخله يدوياً.',
                  )
                else ...[
                  AmountRow(
                    agreed.fromQuote
                        ? 'المتفق عليه (من عرض السعر)'
                        : 'المتفق عليه (يدوي)',
                    moneyText(agreed.amount),
                    key: const ValueKey('money-agreed'),
                  ),
                  AmountRow(
                    'المدفوع',
                    moneyText(f.paid!),
                    key: const ValueKey('money-paid'),
                  ),
                  AmountRow(
                    'الباقي',
                    moneyText(f.remaining!),
                    bold: true,
                    key: const ValueKey('money-remaining'),
                  ),
                ],
                if (f.currencyConflict)
                  Text(
                    'تنبيه: بعض الدفعات محسوبة بعملة غير عملة المبلغ المتفق عليه ولم تُجمع.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (agreed != null)
                      FilledButton.icon(
                        key: const ValueKey('receive-payment'),
                        onPressed: () => open(
                          ReceiveDialog(
                            repo: repo,
                            orderId: widget.orderId,
                            orderCurrency: agreed.amount.currency,
                          ),
                        ),
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('قبض دفعة'),
                      ),
                    if (agreed == null || !agreed.fromQuote)
                      OutlinedButton(
                        key: const ValueKey('manual-total-button'),
                        onPressed: () => open(
                          ManualTotalDialog(
                            repo: repo,
                            orderId: widget.orderId,
                            initial: agreed?.amount,
                          ),
                        ),
                        child: Text(
                          agreed == null
                              ? 'إدخال المبلغ يدوياً'
                              : 'تعديل المبلغ اليدوي',
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (f.receipts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'لا دفعات بعد — اضغط «قبض دفعة» عندما يدفع الزبون.',
              key: ValueKey('receipts-empty'),
            ),
          ),
        for (final v in f.receipts.reversed) receiptTile(v),
        if (agreed != null && !ownerOpen)
          Card(
            child: ListTile(
              key: const ValueKey('owner-money-locked'),
              leading: const Icon(Icons.lock_outline),
              title: const Text('للمالك فقط: المصاريف والربح'),
              subtitle: const Text('يحتاج رمز صاحب الورشة'),
              onTap: () async {
                if (await requireOwner(context, widget.db)) await load();
              },
            ),
          ),
        if (agreed != null && ownerOpen)
          Card(
            child: ExpansionTile(
              key: const ValueKey('owner-money'),
              title: const Text('للمالك فقط: المصاريف والربح'),
              subtitle: const Text('لا تظهر في أي مستند للزبون'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                for (final v in f.expenses) expenseTile(v),
                if (f.expenses.isEmpty)
                  const Text(
                    'لا مصاريف مسجلة — اضغط «إضافة مصروف» لتسجيل النقل أو أجور التركيب.',
                    key: ValueKey('expenses-empty'),
                  ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const ValueKey('add-expense'),
                    onPressed: () => open(
                      ExpenseDialog(
                        repo: repo,
                        orderId: widget.orderId,
                        orderCurrency: agreed.amount.currency,
                      ),
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة مصروف'),
                  ),
                ),
                AmountRow('مجموع المصاريف', moneyText(f.expensesTotal!)),
                if (f.quoteCost != null)
                  AmountRow('تكلفة البنود (من العرض)', moneyText(f.quoteCost!)),
                AmountRow(
                  'الربح',
                  f.profit == null
                      ? 'غير معروف: التكلفة غير مدخلة في عرض السعر'
                      : moneyText(f.profit!),
                  bold: true,
                  key: const ValueKey('money-profit'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
