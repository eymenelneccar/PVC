import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../data/appointments.dart';
import '../../data/catalogue_repository.dart';
import '../../data/database.dart';
import '../../data/design_repository.dart';
import '../../data/order_repository.dart';
import '../../data/storage.dart';
import '../finance/finance_pages.dart';
import '../finance/order_money_section.dart';
import '../production/production_page.dart';
import '../designer/designer_page.dart';
import '../preview/preview_page.dart';
import '../appointments/appointment_page.dart';
import '../owner/worker_gate.dart';
import 'order_cards.dart';
import 'order_control_section.dart';
import 'order_quote_page.dart';
import 'orders_page.dart' show CustomerDialog;
import '../../data/order_quote_repository.dart';
import '../../data/pricing_models.dart';
import '../../data/quote_repository.dart';
import '../help/help_widgets.dart';
import '../help/help_texts.dart';

/// One order: its customer, stage, designs (with where each goes), and the
/// two outputs the workshop needs — one quote and one cutting plan for all.
class OrderPage extends StatefulWidget {
  const OrderPage({required this.storage, required this.orderId, super.key});
  final AppStorage storage;
  final int orderId;
  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> {
  late final repo = OrderRepository(widget.storage.repository.db);
  DesignRepository get designs => widget.storage.repository;
  Order? order;
  Customer? customer;
  List<OrderLine> lines = [];

  /// Saved design of each line (same order as [lines]); null if unreadable.
  List<GridWindowDesign?> drawings = [];

  /// Estimated price of each line and of the order from the pricing
  /// settings (a live estimate, not an issued quote).
  List<Money>? linePrices;
  Money? estimate;
  String? priceProblem;
  String? error;
  int moneyToken = 0;
  AppointmentView? next;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final o = await repo.order(widget.orderId);
      final c = await repo.customer(o.customerId);
      final l = await repo.lines(o.id);
      final n = await AppointmentRepository(designs.db).nextForOrder(o.id);
      final snapshots = <DesignSnapshot?>[];
      for (final line in l) {
        try {
          snapshots.add((await designs.load(line.designId)).$2);
        } on Object {
          snapshots.add(null);
        }
      }
      List<Money>? prices;
      Money? total;
      String? problem;
      if (l.isNotEmpty && snapshots.every((s) => s != null)) {
        try {
          final q = OrderQuoteInput(
            fields: await QuoteRepository(designs.db).settings(),
            items: [
              for (final (i, line) in l.indexed)
                OrderQuoteItem(
                  title: line.title,
                  location: line.location,
                  design: snapshots[i]!,
                ),
            ],
            extras: const [],
          ).calculate();
          prices = [
            for (final ql in q.lines.where((x) => !x.isExtra)) ql.total,
          ];
          total = q.total;
        } on PricingException catch (e) {
          problem = e.messageAr;
        } on FormatException catch (e) {
          problem = e.message;
        } on Object {
          problem = 'أكمل إعدادات التسعير لرؤية السعر التقديري.';
        }
      }
      if (mounted) {
        setState(() {
          order = o;
          customer = c;
          lines = l;
          drawings = [for (final s in snapshots) s?.design];
          linePrices = prices != null && prices.length == l.length
              ? prices
              : null;
          estimate = total;
          priceProblem = problem;
          next = n;
          error = null;
        });
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  void toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> guard(Future<void> Function() action) async {
    try {
      await action();
      await load();
    } on FormatException catch (e) {
      toast(e.message);
    }
  }

  Future<void> addDesigns() async {
    final all = await designs.list();
    final inOrder = {for (final l in lines) l.designId};
    final choices = all.where((d) => !inOrder.contains(d.id)).toList();
    if (!mounted) return;
    if (choices.isEmpty) {
      toast('لا توجد تصاميم محفوظة أخرى. احفظ التصميم من شاشة الرسم أولاً.');
      return;
    }
    final picked = await showDialog<Set<int>>(
      context: context,
      builder: (_) => _PickDesignsDialog(choices: choices),
    );
    if (picked == null || picked.isEmpty) return;
    await guard(() async {
      for (final id in picked) {
        await repo.addDesign(widget.orderId, id);
      }
    });
  }

  /// «بند جديد»: pick the product type first (window, saved design, or a
  /// type that is still «قريباً»).
  Future<void> newItem() async {
    final kind = await showDialog<ProductKind>(
      context: context,
      builder: (_) => const ProductPickerDialog(),
    );
    if (kind == null || !mounted) return;
    switch (kind) {
      case ProductKind.window:
        await drawNewItem();
      case ProductKind.savedDesign:
        await addDesigns();
      case _:
        break;
    }
  }

  /// «رسم بند جديد»: asks where it goes once, then opens the designer for
  /// a NEW design; its first save adds it to this order.
  Future<void> drawNewItem() async {
    final value = await showDialog<List<String>>(
      context: context,
      builder: (_) => const _TextFieldsDialog(
        title: 'بند جديد',
        fields: [
          ('new-item-location', 'المكان (صالون، مطبخ، غرفة النوم...)', 1),
        ],
        initial: [''],
        saveKey: 'start-new-item',
      ),
    );
    if (value == null || !mounted) return;
    await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => DesignerPage(
          storage: widget.storage,
          orderTarget: OrderTarget(
            orderId: widget.orderId,
            orderTitle: order!.title,
            location: value.single.trim(),
          ),
        ),
      ),
    );
    await load();
  }

  Future<void> editLocation(OrderLine line) async {
    final value = await showDialog<List<String>>(
      context: context,
      builder: (_) => _TextFieldsDialog(
        title: 'مكان ${line.title}',
        fields: const [
          ('item-location', 'المكان (صالون، مطبخ، غرفة النوم...)', 1),
        ],
        initial: [line.location],
        saveKey: 'save-location',
      ),
    );
    if (value != null) {
      await guard(() => repo.setLocation(line.itemId, value.single));
    }
  }

  Future<void> editOrder() async {
    final o = order!;
    final value = await showDialog<List<String>>(
      context: context,
      builder: (_) => _TextFieldsDialog(
        title: 'بيانات الطلبية',
        fields: const [
          ('order-title', 'اسم الطلبية', 1),
          ('order-notes', 'ملاحظات', 3),
        ],
        initial: [o.title, o.notes],
        saveKey: 'save-order',
      ),
    );
    if (value != null) {
      await guard(
        () => repo.updateOrder(
          o.id,
          title: value[0],
          stage: o.stage,
          notes: value[1],
        ),
      );
    }
  }

  Future<void> deleteOrder() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الطلبية؟'),
        content: const Text(
          'تُحذف الطلبية وقائمة بنودها ومواعيدها فقط؛ التصاميم المحفوظة تبقى.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await repo.deleteOrder(widget.orderId);
      if (mounted) Navigator.pop(context);
    } on FormatException catch (e) {
      toast(e.message);
    }
  }

  Future<void> openQuote() async {
    if (lines.isEmpty) {
      toast('أضف تصميماً واحداً على الأقل.');
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text('عرض سعر · ${order!.title}'),
            actions: const [HelpButton(HelpTopic.quote)],
          ),
          body: OrderQuotePage(
            db: designs.db,
            orderId: widget.orderId,
            customerName: customer!.name,
          ),
        ),
      ),
    );
    if (mounted) setState(() => moneyToken++);
  }

  /// Opens materials and cutting for ALL the order's designs together.
  Future<void> openProduction() async {
    if (lines.isEmpty) {
      toast('أضف تصميماً واحداً على الأقل.');
      return;
    }
    try {
      final first = lines.first;
      final (title, snapshot) = await designs.load(first.designId);
      final calc = calculateGridWindow(
        snapshot.design,
        snapshot.system,
        formulas: snapshot.formulas,
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ProductionPage(
            catalogueRepository: CatalogueRepository(designs.db),
            designRepository: designs,
            calculation: calc,
            currentSavedId: first.designId,
            currentTitle: title,
            initialSelection: {for (final l in lines.skip(1)) l.designId},
          ),
        ),
      );
    } on Object {
      toast('تصميم في الطلبية لا يمكن حسابه. افتحه في شاشة الرسم وأصلحه.');
    }
  }

  @override
  Widget build(BuildContext context) => WorkerModeBuilder(
    db: designs.db,
    builder: (context, mode) => _page(context, worker: mode != false),
  );

  /// [worker]: read only, with no money, quote, production, statement,
  /// edits or deletion (AGENT-016 part 4).
  /// The order's estimated total, always above the items (owner only).
  Widget totalBar() => Container(
    key: const ValueKey('order-total-bar'),
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primary,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.calculate_outlined, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            estimate == null
                ? (priceProblem ?? 'السعر التقديري غير متاح.')
                : 'المجموع التقديري: ${moneyText(estimate!)}',
            key: const ValueKey('order-estimate'),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
        ),
        TextButton(
          onPressed: openQuote,
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          child: const Text('عرض السعر'),
        ),
      ],
    ),
  );

  Widget itemMenu(OrderLine l, int i, {required bool worker}) =>
      PopupMenuButton<String>(
        tooltip: 'خيارات البند',
        onSelected: (v) => switch (v) {
          'up' => guard(() => repo.move(l.itemId, -1)),
          'down' => guard(() => repo.move(l.itemId, 1)),
          'place' => editLocation(l),
          'preview' => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  PreviewPage(storage: widget.storage, designId: l.designId),
            ),
          ),
          _ => guard(() => repo.removeItem(l.itemId)),
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'preview', child: Text('معاينة ملوّنة')),
          if (!worker) ...[
            const PopupMenuItem(value: 'place', child: Text('المكان')),
            if (i > 0) const PopupMenuItem(value: 'up', child: Text('لأعلى')),
            if (i < lines.length - 1)
              const PopupMenuItem(value: 'down', child: Text('لأسفل')),
            const PopupMenuItem(
              value: 'remove',
              child: Text('إزالة من الطلبية'),
            ),
          ],
        ],
      );

  Widget _page(BuildContext context, {required bool worker}) {
    final o = order;
    final c = customer;
    if (o == null || c == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('الطلبية')),
        body: Center(child: Text(error ?? 'جارٍ التحميل')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(o.title),
        actions: [
          const HelpButton(HelpTopic.order),
          if (!worker) ...[
            IconButton(
              tooltip: 'تعديل اسم الطلبية والملاحظات',
              icon: const Icon(Icons.edit_outlined),
              onPressed: editOrder,
            ),
            IconButton(
              tooltip: 'حذف الطلبية',
              icon: const Icon(Icons.delete_outline),
              onPressed: deleteOrder,
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(c.name),
              subtitle: Text(
                [c.phone, c.address].where((s) => s.isNotEmpty).join(' · '),
              ),
              trailing: worker ? null : const Icon(Icons.edit_outlined),
              onTap: worker
                  ? null
                  : () async {
                      await showDialog<bool>(
                        context: context,
                        builder: (_) => CustomerDialog(repo: repo, customer: c),
                      );
                      await load();
                    },
            ),
          ),
          if (!worker)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('customer-statement'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        StatementPage(db: designs.db, customerId: c.id),
                  ),
                ),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('كشف حساب الزبون'),
              ),
            ),
          appointments(c, worker: worker),
          if (worker)
            Text(
              'المرحلة: ${orderStageLabels[o.stage] ?? o.stage}',
              key: const ValueKey('order-stage-text'),
            )
          else
            DropdownButtonFormField<String>(
              key: const ValueKey('order-stage'),
              initialValue: o.stage,
              decoration: const InputDecoration(labelText: 'المرحلة'),
              items: [
                for (final s in orderStages)
                  DropdownMenuItem(value: s, child: Text(orderStageLabels[s]!)),
              ],
              onChanged: (v) => guard(
                () => repo.updateOrder(
                  o.id,
                  title: o.title,
                  stage: v!,
                  notes: o.notes,
                ),
              ),
            ),
          if (o.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('ملاحظات: ${o.notes}'),
            ),
          const SizedBox(height: 16),
          if (!worker && lines.isNotEmpty) totalBar(),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'البنود (${lines.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (!worker) ...[
                TextButton.icon(
                  key: const ValueKey('add-designs'),
                  onPressed: addDesigns,
                  icon: const Icon(Icons.folder_copy_outlined),
                  label: const Text('تصاميم محفوظة'),
                ),
                FilledButton.icon(
                  key: const ValueKey('draw-new-item'),
                  onPressed: newItem,
                  icon: const Icon(Icons.add),
                  label: const Text('بند جديد'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (lines.isEmpty && worker)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('لا بنود بعد.', textAlign: TextAlign.center),
            ),
          LayoutBuilder(
            builder: (context, box) {
              final columns = (box.maxWidth / 250).floor().clamp(1, 5);
              final width = (box.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, l) in lines.indexed)
                    SizedBox(
                      width: width,
                      child: OrderItemCard(
                        key: ValueKey('line-${l.itemId}'),
                        index: i,
                        line: l,
                        design: i < drawings.length ? drawings[i] : null,
                        price: worker ? null : linePrices?[i],
                        onTap: worker ? null : () => editLocation(l),
                        menu: itemMenu(l, i, worker: worker),
                      ),
                    ),
                  if (!worker)
                    SizedBox(
                      width: width,
                      height: lines.isEmpty ? 160 : 252,
                      child: AddItemCard(
                        key: const ValueKey('add-item-card'),
                        onTap: newItem,
                      ),
                    ),
                ],
              );
            },
          ),
          if (!worker) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('order-quote'),
              onPressed: openQuote,
              icon: const Icon(Icons.request_quote_outlined),
              label: const Text('عرض سعر للطلبية كاملة'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('order-production'),
              onPressed: openProduction,
              icon: const Icon(Icons.factory_outlined),
              label: const Text('المواد والقص للطلبية كاملة'),
            ),
            const SizedBox(height: 24),
            OrderMoneySection(
              db: designs.db,
              orderId: o.id,
              refreshToken: moneyToken,
            ),
            OrderControlSection(
              db: designs.db,
              orderId: o.id,
              refreshToken: moneyToken,
            ),
          ],
        ],
      ),
    );
  }
}

extension on _OrderPageState {
  Future<void> openAppointment(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute<bool>(builder: (_) => page),
    );
    await load();
  }

  /// The order's next appointment and «موعد تركيب».
  Widget appointments(Customer c, {bool worker = false}) {
    final n = next;
    final db = designs.db;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (n != null)
            Card(
              key: const ValueKey('order-next-appointment'),
              child: ListTile(
                leading: Icon(kindIcon(n.appointment.kind)),
                title: Text('الموعد القادم: ${n.appointment.kind.label}'),
                subtitle: Text(
                  '${dayLabel(n.appointment.startsAt)} · '
                  '${timeLabel(n.appointment.startsAt)}'
                  '${n.appointment.team.isEmpty ? '' : ' · ${n.appointment.team}'}',
                ),
                onTap: () => openAppointment(
                  AppointmentPage(db: db, appointmentId: n.id),
                ),
              ),
            ),
          if (!worker)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('order-new-appointment'),
                onPressed: () => openAppointment(
                  AppointmentPage(
                    db: db,
                    orderId: widget.orderId,
                    address: c.address,
                  ),
                ),
                icon: const Icon(Icons.event_available_outlined),
                label: const Text('موعد تركيب'),
              ),
            ),
        ],
      ),
    );
  }
}

class _PickDesignsDialog extends StatefulWidget {
  const _PickDesignsDialog({required this.choices});
  final List<DesignSummary> choices;
  @override
  State<_PickDesignsDialog> createState() => _PickDesignsDialogState();
}

class _PickDesignsDialogState extends State<_PickDesignsDialog> {
  final picked = <int>{};
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('اختر التصاميم'),
    content: SizedBox(
      width: 420,
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final d in widget.choices)
            CheckboxListTile(
              key: ValueKey('pick-${d.id}'),
              value: picked.contains(d.id),
              title: Text(d.title),
              subtitle: Text(
                '${d.widthMm} × ${d.heightMm} مم · العدد ${d.quantity}',
              ),
              onChanged: (v) =>
                  setState(() => v! ? picked.add(d.id) : picked.remove(d.id)),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        key: const ValueKey('confirm-pick'),
        onPressed: () => Navigator.pop(context, picked),
        child: Text('إضافة (${picked.length})'),
      ),
    ],
  );
}

/// A small form dialog that owns its controllers (they must outlive the
/// closing animation). Returns the texts in field order, or null.
class _TextFieldsDialog extends StatefulWidget {
  const _TextFieldsDialog({
    required this.title,
    required this.fields,
    required this.initial,
    required this.saveKey,
  });
  final String title;

  /// (key, label, lines)
  final List<(String, String, int)> fields;
  final List<String> initial;
  final String saveKey;
  @override
  State<_TextFieldsDialog> createState() => _TextFieldsDialogState();
}

class _TextFieldsDialogState extends State<_TextFieldsDialog> {
  late final controllers = [
    for (final v in widget.initial) TextEditingController(text: v),
  ];
  @override
  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void save() => Navigator.pop(context, [for (final c in controllers) c.text]);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, (key, label, lines)) in widget.fields.indexed)
          TextField(
            key: ValueKey(key),
            controller: controllers[i],
            autofocus: i == 0,
            maxLines: lines,
            decoration: InputDecoration(labelText: label),
            onSubmitted: lines == 1 ? (_) => save() : null,
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        key: ValueKey(widget.saveKey),
        onPressed: save,
        child: const Text('حفظ'),
      ),
    ],
  );
}
