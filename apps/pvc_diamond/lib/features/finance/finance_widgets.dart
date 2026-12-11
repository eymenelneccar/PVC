import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../data/finance_repository.dart';
import '../../data/pricing_models.dart';
import '../designer/design_state.dart' show normalizeDigits;
import 'amount_field.dart';

String dayText(DateTime d) {
  final l = d.toLocal();
  return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
}

/// Parses "2026-12-11" (or with / and Arabic digits) as a local day.
DateTime dayInput(String text, String label) {
  final s = normalizeDigits(text).trim().replaceAll('/', '-');
  final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(s);
  if (m == null) throw FormatException('أدخل $label بالشكل 2026-12-31.');
  final y = int.parse(m[1]!);
  final mo = int.parse(m[2]!);
  final d = int.parse(m[3]!);
  final date = DateTime(y, mo, d);
  if (date.year != y || date.month != mo || date.day != d || y < 2000) {
    throw FormatException('$label غير صحيح.');
  }
  return date;
}

/// The date a receipt typed for [day] is recorded at: now when it is today,
/// otherwise noon of that local day (inside the day in any time zone shift).
DateTime receiptMoment(DateTime day, DateTime now) {
  final d = localDay(day);
  return d == localDay(now) ? now : DateTime(d.year, d.month, d.day, 12);
}

/// A date text field with a calendar button.
class DateField extends StatelessWidget {
  const DateField({
    required this.controller,
    required this.label,
    required this.fieldKey,
    super.key,
  });
  final TextEditingController controller;
  final String label;
  final String fieldKey;
  @override
  Widget build(BuildContext context) => TextField(
    key: ValueKey(fieldKey),
    controller: controller,
    keyboardType: TextInputType.datetime,
    decoration: InputDecoration(
      labelText: label,
      helperText: 'مثال: 2026-12-31',
      suffixIcon: IconButton(
        tooltip: 'اختيار من التقويم',
        icon: const Icon(Icons.calendar_month_outlined),
        onPressed: () async {
          DateTime initial;
          try {
            initial = dayInput(controller.text, label);
          } on FormatException {
            initial = DateTime.now();
          }
          final picked = await showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (picked != null) controller.text = dayText(picked);
        },
      ),
    ),
  );
}

/// A row "label ……… value" that wraps on narrow screens.
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.value, {this.bold = false, super.key});
  final String label;
  final String value;
  final bool bold;
  @override
  Widget build(BuildContext context) {
    final style = bold
        ? const TextStyle(fontWeight: FontWeight.bold)
        : const TextStyle();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(value, style: style, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}

/// Base for the small money forms: shows the Arabic refusal inside the
/// dialog and closes only when [save] succeeds.
abstract class MoneyFormState<T extends StatefulWidget> extends State<T> {
  String? error;
  bool busy = false;
  final controllers = <String, TextEditingController>{};

  TextEditingController c(String key, [String initial = '']) =>
      controllers.putIfAbsent(key, () => TextEditingController(text: initial));

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save();

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await save();
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    String key,
    String label, {
    TextInputType? keyboard,
    int lines = 1,
    String? helper,
  }) => TextField(
    key: ValueKey(key),
    controller: c(key),
    keyboardType: keyboard,
    maxLines: lines,
    decoration: InputDecoration(labelText: label, helperText: helper),
  );

  /// The amount field; with liras it converts old liras («بالقديمة»).
  Widget amount(String key, String label, Currency currency) => AmountField(
    fieldKey: ValueKey(key),
    label: label,
    syp: currency == Currency.syp,
    controller: c(key),
  );

  Widget dialog(String title, String saveKey, List<Widget> children) =>
      AlertDialog(
        title: Text(title),
        scrollable: true,
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...children,
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    key: const ValueKey('money-error'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: ValueKey(saveKey),
            onPressed: busy ? null : submit,
            child: const Text('حفظ'),
          ),
        ],
      );
}

/// «قبض دفعة»: amount, currency, rate (other currency), method, date,
/// cheque number/bank/due date, note.
class ReceiveDialog extends StatefulWidget {
  const ReceiveDialog({
    required this.repo,
    required this.orderId,
    required this.orderCurrency,
    super.key,
  });
  final FinanceRepository repo;
  final int orderId;
  final Currency orderCurrency;
  @override
  State<ReceiveDialog> createState() => _ReceiveDialogState();
}

class _ReceiveDialogState extends MoneyFormState<ReceiveDialog> {
  late Currency currency = widget.orderCurrency;
  String method = 'cash';
  late final date = c('receipt-date', dayText(DateTime.now()));
  late final due = c('cheque-due');

  @override
  Future<void> save() async {
    final amount = moneyInput(c('receipt-amount').text, currency, 'المبلغ');
    final day = dayInput(date.text, 'التاريخ');
    await widget.repo.receive(
      widget.orderId,
      amount: amount,
      method: method,
      date: receiptMoment(day, DateTime.now()),
      rateMilli: currency == widget.orderCurrency
          ? null
          : rateInput(c('receipt-rate').text),
      chequeNumber: c('cheque-number').text,
      chequeBank: c('cheque-bank').text,
      chequeDue: method == 'cheque'
          ? dayInput(due.text, 'تاريخ الاستحقاق')
          : null,
      note: c('receipt-note').text,
    );
  }

  @override
  Widget build(BuildContext context) => dialog('قبض دفعة', 'save-receipt', [
    amount('receipt-amount', 'المبلغ', currency),
    DropdownButtonFormField<Currency>(
      key: const ValueKey('receipt-currency'),
      initialValue: currency,
      decoration: const InputDecoration(labelText: 'العملة'),
      items: [
        for (final c in Currency.values)
          DropdownMenuItem(value: c, child: Text(currencyAr(c))),
      ],
      onChanged: (v) => setState(() => currency = v!),
    ),
    if (currency != widget.orderCurrency)
      field(
        'receipt-rate',
        'سعر الصرف اليوم (ليرة لكل دولار)',
        keyboard: const TextInputType.numberWithOptions(decimal: true),
        helper: 'يُحفظ مع السند ولا يتغير لاحقاً',
      ),
    DropdownButtonFormField<String>(
      key: const ValueKey('receipt-method'),
      initialValue: method,
      decoration: const InputDecoration(labelText: 'طريقة الدفع'),
      items: [
        for (final m in receiptMethods)
          DropdownMenuItem(value: m, child: Text(receiptMethodLabels[m]!)),
      ],
      onChanged: (v) => setState(() => method = v!),
    ),
    if (method == 'cheque') ...[
      field('cheque-number', 'رقم الشيك'),
      field('cheque-bank', 'البنك'),
      DateField(
        controller: due,
        label: 'تاريخ الاستحقاق',
        fieldKey: 'cheque-due',
      ),
    ],
    DateField(controller: date, label: 'تاريخ القبض', fieldKey: 'receipt-date'),
    field('receipt-note', 'ملاحظة'),
  ]);
}

/// Owner expense of an order (#100).
class ExpenseDialog extends StatefulWidget {
  const ExpenseDialog({
    required this.repo,
    required this.orderId,
    required this.orderCurrency,
    super.key,
  });
  final FinanceRepository repo;
  final int orderId;
  final Currency orderCurrency;
  @override
  State<ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends MoneyFormState<ExpenseDialog> {
  late Currency currency = widget.orderCurrency;
  late final date = c('expense-date', dayText(DateTime.now()));

  @override
  Future<void> save() => widget.repo.addExpense(
    widget.orderId,
    description: c('expense-description').text,
    amount: moneyInput(c('expense-amount').text, currency, 'المبلغ'),
    date: receiptMoment(dayInput(date.text, 'التاريخ'), DateTime.now()),
    rateMilli: currency == widget.orderCurrency
        ? null
        : rateInput(c('expense-rate').text),
    note: c('expense-note').text,
  );

  @override
  Widget build(BuildContext context) =>
      dialog('مصروف على الطلبية', 'save-expense', [
        field('expense-description', 'البيان (نقل، أجور تركيب...)'),
        amount('expense-amount', 'المبلغ', currency),
        DropdownButtonFormField<Currency>(
          key: const ValueKey('expense-currency'),
          initialValue: currency,
          decoration: const InputDecoration(labelText: 'العملة'),
          items: [
            for (final c in Currency.values)
              DropdownMenuItem(value: c, child: Text(currencyAr(c))),
          ],
          onChanged: (v) => setState(() => currency = v!),
        ),
        if (currency != widget.orderCurrency)
          field(
            'expense-rate',
            'سعر الصرف (ليرة لكل دولار)',
            keyboard: const TextInputType.numberWithOptions(decimal: true),
          ),
        DateField(controller: date, label: 'التاريخ', fieldKey: 'expense-date'),
        field('expense-note', 'ملاحظة'),
      ]);
}

/// Manual agreed total when the order has no issued quote.
class ManualTotalDialog extends StatefulWidget {
  const ManualTotalDialog({
    required this.repo,
    required this.orderId,
    this.initial,
    super.key,
  });
  final FinanceRepository repo;
  final int orderId;
  final Money? initial;
  @override
  State<ManualTotalDialog> createState() => _ManualTotalDialogState();
}

class _ManualTotalDialogState extends MoneyFormState<ManualTotalDialog> {
  late Currency currency = widget.initial?.currency ?? Currency.syp;

  @override
  Future<void> save() => widget.repo.setManualTotal(
    widget.orderId,
    moneyInput(c('manual-total').text, currency, 'المبلغ المتفق عليه'),
    note: c('manual-note').text,
  );

  @override
  Widget build(BuildContext context) =>
      dialog('المبلغ المتفق عليه', 'save-manual-total', [
        const Text('يُستعمل عندما لا يوجد عرض سعر صادر للطلبية.'),
        amount('manual-total', 'المبلغ', currency),
        DropdownButtonFormField<Currency>(
          key: const ValueKey('manual-currency'),
          initialValue: currency,
          decoration: const InputDecoration(labelText: 'العملة'),
          items: [
            for (final c in Currency.values)
              DropdownMenuItem(value: c, child: Text(currencyAr(c))),
          ],
          onChanged: (v) => setState(() => currency = v!),
        ),
        field('manual-note', 'ملاحظة'),
      ]);
}

/// Asks for a reason (reversal, returned cheque) and runs [onSave] with it.
class ReasonDialog extends StatefulWidget {
  const ReasonDialog({
    required this.title,
    required this.message,
    required this.onSave,
    super.key,
  });
  final String title;
  final String message;
  final Future<void> Function(String reason) onSave;
  @override
  State<ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends MoneyFormState<ReasonDialog> {
  @override
  Future<void> save() => widget.onSave(c('reason').text);

  @override
  Widget build(BuildContext context) => dialog(widget.title, 'save-reason', [
    Text(widget.message),
    field('reason', 'السبب', lines: 2),
  ]);
}
