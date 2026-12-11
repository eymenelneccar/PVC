import 'package:flutter/material.dart';

import '../../data/database.dart';
import '../../data/order_repository.dart';
import '../../data/storage.dart';
import '../finance/export_page.dart';
import '../finance/finance_pages.dart';
import '../owner/owner_pin.dart';
import '../owner/worker_gate.dart';
import '../stock/stock_pages.dart';
import 'order_page.dart';
import '../help/help_widgets.dart';

String _date(DateTime d) {
  final l = d.toLocal();
  return '${l.year}/${l.month.toString().padLeft(2, '0')}/${l.day.toString().padLeft(2, '0')}';
}

/// «الطلبيات»: every customer order, newest first, with search (plan #18).
class OrdersPage extends StatefulWidget {
  const OrdersPage({
    required this.storage,
    this.shareExport = shareExportWithSystem,
    super.key,
  });
  final AppStorage storage;

  /// How «تصدير إلى Excel» hands the saved file over (replaced in tests).
  final ShareExport shareExport;
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  late final repo = OrderRepository(widget.storage.repository.db);
  List<OrderSummary>? orders;
  String search = '';
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final list = await repo.orders(search: search);
      if (mounted) setState(() => orders = list);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر تحميل الطلبيات.');
    }
  }

  Future<void> open(int id) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OrderPage(storage: widget.storage, orderId: id),
      ),
    );
    await load();
  }

  Future<void> newOrder() async {
    final id = await showDialog<int>(
      context: context,
      builder: (_) => NewOrderDialog(repo: repo),
    );
    if (id != null) await open(id);
  }

  @override
  Widget build(BuildContext context) => WorkerModeBuilder(
    db: widget.storage.repository.db,
    builder: (context, mode) => _page(context, worker: mode != false),
  );

  /// [worker]: read-only list (no money menu, customers or new order).
  Widget _page(BuildContext context, {required bool worker}) {
    final list = orders;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الطلبيات'),
        actions: [
          if (!worker) ...[
            PopupMenuButton<String>(
              key: const ValueKey('finance-menu'),
              tooltip: 'المال والمخزن',
              icon: const Icon(Icons.account_balance_wallet_outlined),
              onSelected: (v) async {
                final db = widget.storage.repository.db;
                if (v == 'export' && !await requireOwner(context, db)) return;
                if (!context.mounted) return;
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => switch (v) {
                      'debts' => DebtsPage(db: db),
                      'cheques' => ChequesPage(db: db),
                      'stock' => StockPage(db: db),
                      'export' => ExportPage(
                        db: db,
                        folder: widget.storage.exportFolder,
                        share: widget.shareExport,
                      ),
                      _ => CashboxPage(db: db),
                    },
                  ),
                );
                await load();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  key: ValueKey('open-stock'),
                  value: 'stock',
                  child: Text('المخزن'),
                ),
                PopupMenuItem(
                  key: ValueKey('open-debts'),
                  value: 'debts',
                  child: Text('الديون'),
                ),
                PopupMenuItem(
                  key: ValueKey('open-cheques'),
                  value: 'cheques',
                  child: Text('الشيكات'),
                ),
                PopupMenuItem(
                  key: ValueKey('open-cashbox'),
                  value: 'cashbox',
                  child: Text('الصندوق'),
                ),
                PopupMenuItem(
                  key: ValueKey('open-export'),
                  value: 'export',
                  child: Text('تصدير إلى Excel'),
                ),
              ],
            ),
            IconButton(
              key: const ValueKey('customers'),
              tooltip: 'الزبائن',
              icon: const Icon(Icons.people_outline),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => CustomersPage(repo: repo),
                  ),
                );
                await load();
              },
            ),
          ],
        ],
      ),
      floatingActionButton: worker
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('new-order'),
              onPressed: newOrder,
              icon: const Icon(Icons.add),
              label: const Text('طلبية جديدة'),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              key: const ValueKey('order-search'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'بحث باسم الطلبية أو الزبون',
              ),
              onChanged: (v) {
                search = v;
                load();
              },
            ),
          ),
          if (error != null) Text(error!),
          Expanded(
            child: list == null
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                ? EmptyState(
                    'orders-empty',
                    search.trim().isEmpty
                        ? 'لا توجد طلبيات — اضغط «طلبية جديدة» واكتب اسم الزبون.'
                        : 'لا طلبية تطابق «${search.trim()}». جرّب اسماً آخر أو امسح البحث.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final o = list[i];
                      return ListTile(
                        key: ValueKey('order-${o.id}'),
                        leading: const Icon(Icons.assignment_outlined),
                        title: Text('${o.title} · ${o.customerName}'),
                        subtitle: Text(
                          '${orderStageLabels[o.stage]} · ${o.itemCount} بند · ${_date(o.updatedAt)}',
                        ),
                        onTap: () => open(o.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Picks an existing customer (or adds one) and names the order.
class NewOrderDialog extends StatefulWidget {
  const NewOrderDialog({required this.repo, super.key});
  final OrderRepository repo;
  @override
  State<NewOrderDialog> createState() => _NewOrderDialogState();
}

class _NewOrderDialogState extends State<NewOrderDialog> {
  List<Customer> customers = [];
  int? customerId;
  bool newCustomer = false;
  final name = TextEditingController();
  final phone = TextEditingController();
  final title = TextEditingController();
  String? error;

  @override
  void initState() {
    super.initState();
    widget.repo.customers().then((c) {
      if (mounted) {
        setState(() {
          customers = c;
          newCustomer = c.isEmpty;
        });
      }
    });
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    title.dispose();
    super.dispose();
  }

  Future<void> create() async {
    try {
      var id = customerId;
      if (newCustomer) {
        id = await widget.repo.createCustomer(
          name: name.text,
          phone: phone.text,
        );
      } else if (id == null) {
        throw const FormatException('اختر الزبون.');
      }
      final order = await widget.repo.createOrder(
        customerId: id,
        title: title.text,
      );
      if (mounted) Navigator.pop(context, order);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('طلبية جديدة'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (customers.isNotEmpty)
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('زبون موجود')),
                ButtonSegment(value: true, label: Text('زبون جديد')),
              ],
              selected: {newCustomer},
              onSelectionChanged: (v) => setState(() => newCustomer = v.first),
            ),
          const SizedBox(height: 12),
          if (newCustomer) ...[
            TextField(
              key: const ValueKey('new-customer-name'),
              controller: name,
              decoration: const InputDecoration(labelText: 'اسم الزبون'),
            ),
            TextField(
              key: const ValueKey('new-customer-phone'),
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'الهاتف (اختياري)'),
            ),
          ] else
            DropdownButtonFormField<int>(
              key: const ValueKey('order-customer'),
              isExpanded: true,
              initialValue: customerId,
              decoration: const InputDecoration(labelText: 'الزبون'),
              items: [
                for (final c in customers)
                  DropdownMenuItem(
                    value: c.id,
                    child: Text(
                      c.phone.isEmpty ? c.name : '${c.name} · ${c.phone}',
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => customerId = v),
            ),
          TextField(
            key: const ValueKey('new-order-title'),
            controller: title,
            decoration: const InputDecoration(
              labelText: 'اسم الطلبية (مثلاً: بيت المزة)',
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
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
        key: const ValueKey('create-order'),
        onPressed: create,
        child: const Text('إنشاء'),
      ),
    ],
  );
}

/// «الزبائن»: list, add and edit customers (plan #16).
class CustomersPage extends StatefulWidget {
  const CustomersPage({required this.repo, super.key});
  final OrderRepository repo;
  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  List<Customer>? customers;
  String search = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final c = await widget.repo.customers(search: search);
    if (mounted) setState(() => customers = c);
  }

  Future<void> edit([Customer? c]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => CustomerDialog(repo: widget.repo, customer: c),
    );
    if (saved == true) await load();
  }

  @override
  Widget build(BuildContext context) {
    final list = customers;
    return Scaffold(
      appBar: AppBar(title: const Text('الزبائن')),
      floatingActionButton: FloatingActionButton(
        key: const ValueKey('add-customer'),
        tooltip: 'زبون جديد',
        onPressed: edit,
        child: const Icon(Icons.person_add_alt),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'بحث بالاسم أو الهاتف',
              ),
              onChanged: (v) {
                search = v;
                load();
              },
            ),
          ),
          Expanded(
            child: list == null
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                ? EmptyState(
                    'customers-empty',
                    search.trim().isEmpty
                        ? 'لا يوجد زبائن بعد — اضغط زر «زبون جديد» في أسفل الشاشة.'
                        : 'لا زبون يطابق «${search.trim()}». جرّب اسماً آخر أو رقم الهاتف.',
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 88),
                    children: [
                      for (final c in list)
                        ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: Text(c.name),
                          subtitle: Text(
                            [
                              c.phone,
                              c.address,
                            ].where((s) => s.isNotEmpty).join(' · '),
                          ),
                          onTap: () => edit(c),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class CustomerDialog extends StatefulWidget {
  const CustomerDialog({required this.repo, this.customer, super.key});
  final OrderRepository repo;
  final Customer? customer;
  @override
  State<CustomerDialog> createState() => _CustomerDialogState();
}

class _CustomerDialogState extends State<CustomerDialog> {
  late final name = TextEditingController(text: widget.customer?.name);
  late final phone = TextEditingController(text: widget.customer?.phone);
  late final address = TextEditingController(text: widget.customer?.address);
  late final notes = TextEditingController(text: widget.customer?.notes);
  String? error;

  @override
  void dispose() {
    for (final c in [name, phone, address, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    try {
      final c = widget.customer;
      if (c == null) {
        await widget.repo.createCustomer(
          name: name.text,
          phone: phone.text,
          address: address.text,
          notes: notes.text,
        );
      } else {
        await widget.repo.updateCustomer(
          c.id,
          name: name.text,
          phone: phone.text,
          address: address.text,
          notes: notes.text,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Future<void> delete() async {
    try {
      await widget.repo.deleteCustomer(widget.customer!.id);
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.customer == null ? 'زبون جديد' : 'بيانات الزبون'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('customer-name'),
            controller: name,
            decoration: const InputDecoration(labelText: 'الاسم'),
          ),
          TextField(
            key: const ValueKey('customer-phone'),
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'الهاتف'),
          ),
          TextField(
            controller: address,
            decoration: const InputDecoration(labelText: 'العنوان'),
          ),
          TextField(
            controller: notes,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'ملاحظات'),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      if (widget.customer != null)
        TextButton(onPressed: delete, child: const Text('حذف')),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        key: const ValueKey('save-customer'),
        onPressed: save,
        child: const Text('حفظ'),
      ),
    ],
  );
}
