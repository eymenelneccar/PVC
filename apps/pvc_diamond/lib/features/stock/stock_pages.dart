import 'package:flutter/material.dart';
import '../owner/owner_pin.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../data/database.dart';
import '../../data/material_catalogue.dart';
import '../../data/stock_repository.dart';
import '../finance/finance_widgets.dart';
import 'material_picker.dart';

enum StockFilter { all, below, negative }

String _keyText(StockKey k) =>
    k.colour.isEmpty ? k.materialCode : '${k.materialCode} · ${k.colour}';

String _itemKey(StockKey k) => 'stock-${k.materialCode}-${k.colour}';

/// «المخزن» (#87, #90): balance of every material and colour, search,
/// filters, alerts with purchase suggestions, and «فاتورة شراء».
class StockPage extends StatefulWidget {
  const StockPage({required this.db, super.key});
  final AppDatabase db;
  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  late final repo = StockRepository(widget.db);
  List<StockItem>? items;
  List<StockAlert> alerts = const [];
  String? error;
  String query = '';
  StockFilter filter = StockFilter.all;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final i = await repo.items();
      final a = await repo.alerts();
      if (mounted) {
        setState(() {
          items = i;
          alerts = a;
          error = null;
        });
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> open(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page),
    );
    await load();
  }

  List<StockItem> get shown {
    final q = query.trim().toLowerCase();
    return [
      for (final i in items ?? const <StockItem>[])
        if ((q.isEmpty ||
                i.balance.key.materialCode.toLowerCase().contains(q) ||
                i.balance.key.colour.toLowerCase().contains(q)) &&
            switch (filter) {
              StockFilter.all => true,
              StockFilter.below => i.belowMinimum,
              StockFilter.negative => i.balance.isNegative,
            })
          i,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('المخزن'),
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('stock-menu'),
            tooltip: 'جرد أو حد أدنى أو فواتير',
            onSelected: (v) async {
              if (v == 'invoices') {
                await open(PurchaseInvoicesPage(db: widget.db));
                return;
              }
              if (v == 'take' && !await requireOwner(context, widget.db)) {
                return;
              }
              if (!context.mounted) return;
              final ok = await showDialog<bool>(
                context: context,
                builder: (_) => PickedItemDialog(
                  db: widget.db,
                  repo: repo,
                  stocktake: v == 'take',
                ),
              );
              if (ok == true) await load();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                key: ValueKey('stocktake-new'),
                value: 'take',
                child: Text('جرد مادة'),
              ),
              PopupMenuItem(
                key: ValueKey('minimum-new'),
                value: 'min',
                child: Text('حد أدنى لمادة'),
              ),
              PopupMenuItem(
                key: ValueKey('open-invoices'),
                value: 'invoices',
                child: Text('فواتير الشراء'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('new-purchase'),
        onPressed: () => open(PurchaseInvoicePage(db: widget.db)),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('فاتورة شراء'),
      ),
      body: error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(error!, key: const ValueKey('stock-error')),
              ),
            )
          : items == null
          ? const Center(child: Text('جارٍ التحميل'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              children: [
                if (alerts.isNotEmpty)
                  Card(
                    key: const ValueKey('stock-alerts'),
                    color: theme.colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('تنبيهات', style: theme.textTheme.titleSmall),
                          for (final (i, a) in alerts.indexed)
                            Text('• ${a.messageAr}', key: ValueKey('alert-$i')),
                        ],
                      ),
                    ),
                  ),
                TextField(
                  key: const ValueKey('stock-search'),
                  decoration: const InputDecoration(
                    labelText: 'بحث بالكود أو اللون',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => query = v),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (f, label) in const [
                      (StockFilter.all, 'الكل'),
                      (StockFilter.below, 'تحت الحد الأدنى'),
                      (StockFilter.negative, 'سالب'),
                    ])
                      ChoiceChip(
                        key: ValueKey('filter-${f.name}'),
                        label: Text(label),
                        selected: filter == f,
                        onSelected: (_) => setState(() => filter = f),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (items!.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'لا حركات في المخزن بعد — اضغط «فاتورة شراء» أو أدخل جرداً.',
                      key: ValueKey('stock-empty'),
                    ),
                  )
                else if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'لا مادة تطابق البحث أو التصفية. امسح البحث أو اختر «الكل».',
                      key: ValueKey('stock-filter-empty'),
                    ),
                  ),
                for (final i in shown)
                  Card(
                    key: ValueKey(_itemKey(i.balance.key)),
                    child: ListTile(
                      title: Text(_keyText(i.balance.key)),
                      subtitle: Text(
                        balanceText(
                          i.balance.quantity,
                          i.balance.unit,
                          i.conversion,
                        ),
                        style: TextStyle(
                          color: i.balance.isNegative || i.belowMinimum
                              ? theme.colorScheme.error
                              : null,
                        ),
                      ),
                      trailing: i.minimum == null
                          ? null
                          : Text(
                              'الحد ${usageText(i.minimum!, i.balance.unit)}',
                              style: theme.textTheme.bodySmall,
                            ),
                      onTap: () => open(
                        StockItemPage(db: widget.db, stockKey: i.balance.key),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// One item: balance, history (#91), stocktake and minimum.
class StockItemPage extends StatefulWidget {
  const StockItemPage({required this.db, required this.stockKey, super.key});
  final AppDatabase db;
  final StockKey stockKey;
  @override
  State<StockItemPage> createState() => _StockItemPageState();
}

class _StockItemPageState extends State<StockItemPage> {
  late final repo = StockRepository(widget.db);
  StockItem? item;
  List<StockRow> history = const [];
  Set<String> reversed = const {};
  Map<int, Map<String, Object?>> invoices = const {};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final items = await repo.items();
    final h = await repo.history(widget.stockKey);
    final r = await repo.reversedIds();
    final inv = {for (final i in await repo.invoices()) i['id']! as int: i};
    if (mounted) {
      setState(() {
        item = items.where((i) => i.balance.key == widget.stockKey).firstOrNull;
        history = h;
        reversed = r;
        invoices = inv;
      });
    }
  }

  String referenceText(StockMovement m) {
    final ref = m.reference;
    if (ref.startsWith('invoice:')) {
      final inv = invoices[int.tryParse(ref.substring(8))];
      return inv == null
          ? 'فاتورة شراء'
          : 'فاتورة ${inv['number']} · ${inv['supplier']}';
    }
    if (ref.startsWith('cut-job:')) return 'خطة قص ${ref.substring(8)}';
    if (ref == 'stocktake') return 'جرد';
    return ref;
  }

  Future<void> dialog(Widget d) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => d);
    if (ok == true) await load();
  }

  @override
  Widget build(BuildContext context) {
    final i = item;
    final unit = i?.balance.unit;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_keyText(widget.stockKey))),
      body: i == null || unit == null
          ? const Center(child: Text('جارٍ التحميل'))
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AmountRow(
                          'الرصيد',
                          balanceText(i.balance.quantity, unit, i.conversion),
                          bold: true,
                          key: const ValueKey('item-balance'),
                        ),
                        AmountRow(
                          'الحد الأدنى',
                          i.minimum == null
                              ? 'غير محدد'
                              : usageText(i.minimum!, unit),
                          key: const ValueKey('item-minimum'),
                        ),
                        if (i.conversion != null)
                          Text(
                            '1 ${i.conversion!.purchaseUnitAr} = ${i.conversion!.usagePerPurchase.toDecimalString()} ${unit.labelAr}',
                            style: theme.textTheme.bodySmall,
                          ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            FilledButton(
                              key: const ValueKey('stocktake'),
                              onPressed: () async {
                                if (!await requireOwner(context, widget.db)) {
                                  return;
                                }
                                await dialog(
                                  StocktakeDialog(
                                    repo: repo,
                                    stockKey: widget.stockKey,
                                    unit: unit,
                                  ),
                                );
                              },
                              child: const Text('جرد'),
                            ),
                            OutlinedButton(
                              key: const ValueKey('set-minimum'),
                              onPressed: () => dialog(
                                MinimumDialog(
                                  repo: repo,
                                  stockKey: widget.stockKey,
                                  unit: unit,
                                  initial: i.minimum,
                                ),
                              ),
                              child: const Text('الحد الأدنى'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text('سجل الحركات', style: theme.textTheme.titleMedium),
                if (history.isEmpty)
                  const Text(
                    'لا حركات لهذه المادة بعد — أدخل فاتورة شراء أو جرداً.',
                    key: ValueKey('stock-history-empty'),
                  ),
                for (final r in history.reversed)
                  Card(
                    key: ValueKey('history-${r.seq}'),
                    child: ListTile(
                      dense: true,
                      title: Text(
                        '${movementKindAr(r.movement)} · ${r.movement.quantity > 0 ? '+' : ''}${usageText(r.movement.quantity, unit)}',
                        style: reversed.contains(r.movement.id)
                            ? const TextStyle(
                                decoration: TextDecoration.lineThrough,
                              )
                            : null,
                      ),
                      subtitle: Text(
                        [
                          dayText(r.date),
                          referenceText(r.movement),
                          if (r.movement.note.isNotEmpty) r.movement.note,
                        ].join(' · '),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class StocktakeDialog extends StatefulWidget {
  const StocktakeDialog({
    required this.repo,
    required this.stockKey,
    required this.unit,
    super.key,
  });
  final StockRepository repo;
  final StockKey stockKey;
  final UsageUnit unit;
  @override
  State<StocktakeDialog> createState() => _StocktakeDialogState();
}

class _StocktakeDialogState extends MoneyFormState<StocktakeDialog> {
  @override
  Future<void> save() => widget.repo.stocktake(
    widget.stockKey,
    widget.unit,
    quantityInput(c('stocktake-count').text, widget.unit, 'العدد الفعلي'),
  );

  @override
  Widget build(BuildContext context) => dialog('جرد', 'save-stocktake', [
    const Text(
      'أدخل الموجود فعلاً. يُسجَّل الفرق حركة تسوية ولا يُمحى أي سجل.',
    ),
    field(
      'stocktake-count',
      'العدد الفعلي (${widget.unit.labelAr})',
      keyboard: const TextInputType.numberWithOptions(decimal: true),
    ),
  ]);
}

class MinimumDialog extends StatefulWidget {
  const MinimumDialog({
    required this.repo,
    required this.stockKey,
    required this.unit,
    required this.initial,
    super.key,
  });
  final StockRepository repo;
  final StockKey stockKey;
  final UsageUnit unit;
  final int? initial;
  @override
  State<MinimumDialog> createState() => _MinimumDialogState();
}

class _MinimumDialogState extends MoneyFormState<MinimumDialog> {
  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    if (i != null) {
      c('minimum-value').text = usageText(i, widget.unit).split(' ').first;
    }
  }

  @override
  Future<void> save() {
    final text = c('minimum-value').text.trim();
    return widget.repo.setMinimum(
      widget.stockKey,
      widget.unit,
      text.isEmpty ? null : quantityInput(text, widget.unit, 'الحد الأدنى'),
    );
  }

  @override
  Widget build(BuildContext context) => dialog('الحد الأدنى', 'save-minimum', [
    field(
      'minimum-value',
      'الحد الأدنى (${widget.unit.labelAr})',
      keyboard: const TextInputType.numberWithOptions(decimal: true),
      helper: 'اتركه فارغاً لإلغاء الحد',
    ),
  ]);
}

/// «جرد مادة» / «حد أدنى لمادة» from the stock page: the material is
/// picked from the catalogue (or typed), so an item that has no movement yet
/// can be counted or given a minimum (AGENT-016 part 1).
class PickedItemDialog extends StatefulWidget {
  const PickedItemDialog({
    required this.db,
    required this.repo,
    required this.stocktake,
    super.key,
  });
  final AppDatabase db;
  final StockRepository repo;

  /// True: stocktake; false: minimum.
  final bool stocktake;
  @override
  State<PickedItemDialog> createState() => _PickedItemDialogState();
}

class _PickedItemDialogState extends MoneyFormState<PickedItemDialog> {
  List<MaterialChoice>? choices;
  UsageUnit? unit;

  /// Unit fixed by existing movements of the typed key.
  Map<StockKey, UsageUnit> fixed = const {};

  @override
  void initState() {
    super.initState();
    c('item-code').addListener(() {
      if (mounted) setState(() {});
    });
    load();
  }

  Future<void> load() async {
    final c = await materialChoices(widget.db);
    final ledger = await widget.repo.ledger();
    if (mounted) {
      setState(() {
        choices = c;
        fixed = {for (final b in ledger.balances()) b.key: b.unit};
      });
    }
  }

  StockKey? get typedKey {
    final code = c('item-code').text.trim();
    if (code.isEmpty || code.length > 200) return null;
    final colour = c('item-colour').text.trim();
    if (colour.length > 100) return null;
    return StockKey(code, colour);
  }

  /// The catalogue's unit for the typed code (and colour).
  UsageUnit? suggested(StockKey? key) {
    if (key == null) return null;
    final list = choices ?? const <MaterialChoice>[];
    return (list.where((m) => m.key == key).firstOrNull ??
            list
                .where((m) => m.code == key.materialCode && m.colour.isEmpty)
                .firstOrNull)
        ?.unit;
  }

  @override
  Future<void> save() async {
    final key = typedKey;
    if (key == null) throw const FormatException('أدخل كود المادة.');
    final u = fixed[key] ?? unit ?? suggested(key);
    if (u == null) throw const FormatException('اختر وحدة الاستعمال.');
    final known = choices ?? await materialChoices(widget.db);
    if (!isKnownMaterial(known, key.materialCode)) {
      if (!mounted) return;
      if (!await confirmUnknownMaterials(context, [key.materialCode])) {
        throw const FormatException('لم يُحفظ شيء.');
      }
    }
    final text = c('item-value').text.trim();
    if (widget.stocktake) {
      await widget.repo.stocktake(
        key,
        u,
        quantityInput(text, u, 'العدد الفعلي'),
      );
    } else {
      await widget.repo.setMinimum(
        key,
        u,
        text.isEmpty ? null : quantityInput(text, u, 'الحد الأدنى'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = typedKey;
    final locked = key == null ? null : fixed[key];
    final shownUnit = locked ?? unit ?? suggested(key);
    return dialog(
      widget.stocktake ? 'جرد مادة' : 'حد أدنى لمادة',
      'save-picked-item',
      [
        MaterialCodeField(
          fieldKey: 'item-code',
          controller: c('item-code'),
          choices: choices,
          label: 'كود المادة',
          onPicked: (m) => setState(() {
            c('item-colour').text = m.colour;
            unit = m.unit ?? unit;
          }),
        ),
        TextField(
          key: const ValueKey('item-colour'),
          controller: c('item-colour'),
          decoration: const InputDecoration(labelText: 'اللون (اختياري)'),
          onChanged: (_) => setState(() {}),
        ),
        DropdownButtonFormField<UsageUnit>(
          key: ValueKey('item-unit-${shownUnit?.name}-${locked != null}'),
          initialValue: shownUnit,
          decoration: InputDecoration(
            labelText: 'وحدة الاستعمال',
            helperText: locked == null
                ? null
                : 'محددة بحركات المخزن السابقة لهذه المادة',
          ),
          items: [
            for (final u in UsageUnit.values)
              DropdownMenuItem(value: u, child: Text(u.labelAr)),
          ],
          onChanged: locked != null ? null : (v) => setState(() => unit = v),
        ),
        field(
          'item-value',
          widget.stocktake
              ? 'العدد الفعلي${shownUnit == null ? '' : ' (${shownUnit.labelAr})'}'
              : 'الحد الأدنى${shownUnit == null ? '' : ' (${shownUnit.labelAr})'}',
          keyboard: const TextInputType.numberWithOptions(decimal: true),
          helper: widget.stocktake
              ? 'يُسجَّل الفرق حركة تسوية ولا يُمحى أي سجل.'
              : 'اتركه فارغاً لإلغاء الحد',
        ),
      ],
    );
  }
}

/// «فاتورة شراء» (#88): supplier, number, date and lines in purchase units.
class PurchaseInvoicePage extends StatefulWidget {
  const PurchaseInvoicePage({required this.db, super.key});
  final AppDatabase db;
  @override
  State<PurchaseInvoicePage> createState() => _PurchaseInvoicePageState();
}

class _Line {
  final material = TextEditingController();
  final colour = TextEditingController();
  final count = TextEditingController();
  void dispose() {
    material.dispose();
    colour.dispose();
    count.dispose();
  }
}

class _PurchaseInvoicePageState extends State<PurchaseInvoicePage> {
  late final repo = StockRepository(widget.db);
  final supplier = TextEditingController();
  final number = TextEditingController();
  final date = TextEditingController(text: dayText(DateTime.now()));
  final lines = [_Line()];
  List<MaterialChoice>? choices;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    materialChoices(widget.db).then((c) {
      if (mounted) setState(() => choices = c);
    });
  }

  @override
  void dispose() {
    supplier.dispose();
    number.dispose();
    date.dispose();
    for (final l in lines) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final parsed = [
        for (final (i, l) in lines.indexed)
          InvoiceLine(
            l.material.text,
            l.colour.text,
            quantityInput(l.count.text, UsageUnit.piece, 'كمية السطر ${i + 1}'),
          ),
      ];
      final known = choices ?? await materialChoices(widget.db);
      final unknown = {
        for (final l in parsed)
          if (l.materialCode.trim().isNotEmpty &&
              !isKnownMaterial(known, l.materialCode))
            l.materialCode.trim(),
      }.toList();
      if (!mounted) return;
      if (!await confirmUnknownMaterials(context, unknown)) return;
      await repo.purchase(
        supplier: supplier.text,
        number: number.text,
        date: receiptMoment(dayInput(date.text, 'التاريخ'), DateTime.now()),
        lines: parsed,
      );
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('فاتورة شراء')),
    body: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        TextField(
          key: const ValueKey('purchase-supplier'),
          controller: supplier,
          decoration: const InputDecoration(labelText: 'المورد'),
        ),
        TextField(
          key: const ValueKey('purchase-number'),
          controller: number,
          decoration: const InputDecoration(labelText: 'رقم الفاتورة'),
        ),
        DateField(
          controller: date,
          label: 'التاريخ',
          fieldKey: 'purchase-date',
        ),
        const SizedBox(height: 12),
        const Text(
          'الكمية بوحدة الشراء (عمود، علبة، لوح) حسب تحويل الوحدات في إعدادات الورشة.',
        ),
        for (final (i, l) in lines.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  MaterialCodeField(
                    fieldKey: 'line-$i-material',
                    controller: l.material,
                    choices: choices,
                    label: 'كود المادة (سطر ${i + 1})',
                    onPicked: (m) {
                      if (m.colour.isNotEmpty) l.colour.text = m.colour;
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: ValueKey('line-$i-colour'),
                          controller: l.colour,
                          decoration: const InputDecoration(labelText: 'اللون'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: ValueKey('line-$i-count'),
                          controller: l.count,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'الكمية',
                          ),
                        ),
                      ),
                      if (lines.length > 1)
                        IconButton(
                          tooltip: 'حذف السطر',
                          onPressed: () =>
                              setState(() => lines.removeAt(i).dispose()),
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('add-line'),
            onPressed: () => setState(() => lines.add(_Line())),
            icon: const Icon(Icons.add),
            label: const Text('سطر آخر'),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              error!,
              key: const ValueKey('purchase-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        FilledButton(
          key: const ValueKey('save-purchase'),
          onPressed: busy ? null : save,
          child: const Text('حفظ الفاتورة'),
        ),
      ],
    ),
  );
}

/// «فواتير الشراء»: every purchase invoice with its lines; a wrong one is
/// cancelled with a reason (AGENT-016 part 2) — never deleted.
class PurchaseInvoicesPage extends StatefulWidget {
  const PurchaseInvoicesPage({required this.db, super.key});
  final AppDatabase db;
  @override
  State<PurchaseInvoicesPage> createState() => _PurchaseInvoicesPageState();
}

class _PurchaseInvoicesPageState extends State<PurchaseInvoicesPage> {
  late final repo = StockRepository(widget.db);
  List<PurchaseInvoiceView>? invoices;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final v = await repo.invoiceViews();
      if (mounted) setState(() => invoices = v);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> cancel(PurchaseInvoiceView i) async {
    if (!await requireOwner(context, widget.db) || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => CancelInvoiceDialog(repo: repo, invoice: i),
    );
    if (ok == true) await load();
  }

  @override
  Widget build(BuildContext context) {
    final list = invoices;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('فواتير الشراء')),
      body: error != null
          ? Center(child: Text(error!))
          : list == null
          ? const Center(child: Text('جارٍ التحميل'))
          : list.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'لا فواتير شراء بعد — أدخلها من «فاتورة شراء» في المخزن.',
                  key: ValueKey('invoices-empty'),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final i in list)
                  Card(
                    key: ValueKey('invoice-${i.id}'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'فاتورة ${i.number} · ${i.supplier}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              decoration: i.cancelled
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          Text(
                            dayText(i.date),
                            style: theme.textTheme.bodySmall,
                          ),
                          for (final m in i.lines)
                            Text(
                              '${_keyText(m.key)}: ${usageText(m.quantity, m.unit)}',
                              style: i.cancelled
                                  ? const TextStyle(
                                      decoration: TextDecoration.lineThrough,
                                    )
                                  : null,
                            ),
                          if (i.cancelled)
                            Text(
                              'ملغاة ${dayText(i.cancelledAt!)}: ${i.cancelReason}',
                              key: ValueKey('invoice-${i.id}-cancelled'),
                              style: TextStyle(color: theme.colorScheme.error),
                            )
                          else
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton.icon(
                                key: ValueKey('cancel-invoice-${i.id}'),
                                onPressed: () => cancel(i),
                                icon: const Icon(Icons.block),
                                label: const Text('إلغاء الفاتورة'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class CancelInvoiceDialog extends StatefulWidget {
  const CancelInvoiceDialog({
    required this.repo,
    required this.invoice,
    super.key,
  });
  final StockRepository repo;
  final PurchaseInvoiceView invoice;
  @override
  State<CancelInvoiceDialog> createState() => _CancelInvoiceDialogState();
}

class _CancelInvoiceDialogState extends MoneyFormState<CancelInvoiceDialog> {
  @override
  Future<void> save() =>
      widget.repo.cancelInvoice(widget.invoice.id, c('cancel-reason').text);

  @override
  Widget build(BuildContext context) => dialog(
    'إلغاء الفاتورة ${widget.invoice.number}',
    'confirm-cancel-invoice',
    [
      const Text(
        'تُعكس كل مواد الفاتورة في المخزن وتبقى الفاتورة ظاهرة مشطوبة. لا يُحذف شيء.',
      ),
      field('cancel-reason', 'سبب الإلغاء (إلزامي)', lines: 2),
    ],
  );
}
