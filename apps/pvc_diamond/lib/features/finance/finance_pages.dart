import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:printing/printing.dart';

import '../../data/database.dart';
import '../../data/finance_repository.dart';
import '../../data/pricing_models.dart';
import '../../data/quote_repository.dart';
import '../../documents/cut_sheet_pdf.dart';
import '../../documents/finance_pdf.dart';
import 'finance_widgets.dart';
import '../help/help_widgets.dart';
import '../share/whatsapp.dart';
import '../owner/worker_gate.dart';

Future<WorkshopHeader> workshopHeader(AppDatabase db) async =>
    WorkshopHeader.fromFields(await QuoteRepository(db).settings());

/// Opens the PDF of receipt (or reversal) [receiptId].
Future<void> openReceiptPdf(
  BuildContext context,
  AppDatabase db,
  int receiptId,
) async {
  final doc = await FinanceRepository(db).receiptDocument(receiptId);
  final header = await workshopHeader(db);
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(receiptTitle(doc))),
        body: PdfPreview(
          build: (_) async =>
              buildReceiptPdf(doc, header, await PdfFonts.load()),
          pdfFileName: 'سند-${doc.row.serial}.pdf',
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
        ),
      ),
    ),
  );
}

/// Shares a statement PDF with its short text through the system share
/// sheet (the owner picks WhatsApp there). Replaceable in tests.
typedef ShareStatement =
    Future<void> Function(Uint8List pdf, String fileName, String text);

Future<void> shareWithSystem(
  Uint8List pdf,
  String fileName,
  String text, {
  String subject = 'كشف حساب',
}) async {
  // Windows has no share sheet in `printing`: it opens the PDF instead, so
  // the text also goes to the clipboard to paste next to it in WhatsApp.
  await Clipboard.setData(ClipboardData(text: text));
  await Printing.sharePdf(
    bytes: pdf,
    filename: fileName,
    subject: subject,
    body: text,
  );
}

/// Customer statement (#99): orders and receipts with a running balance,
/// PDF, and «مشاركة».
class StatementPage extends StatefulWidget {
  const StatementPage({
    required this.db,
    required this.customerId,
    this.share = shareWithSystem,
    this.clock = DateTime.now,
    this.whatsApp,
    super.key,
  });
  final AppDatabase db;
  final int customerId;
  final ShareStatement share;

  /// The WhatsApp steps (replaceable in tests); the system's by default.
  final WhatsAppSender? whatsApp;
  final DateTime Function() clock;
  @override
  State<StatementPage> createState() => _StatementPageState();
}

class _StatementPageState extends State<StatementPage> {
  CustomerStatement? statement;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final s = await FinanceRepository(widget.db).statement(widget.customerId);
      if (mounted) setState(() => statement = s);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<Uint8List> pdf() async => buildStatementPdf(
    statement!,
    await workshopHeader(widget.db),
    await PdfFonts.load(),
    widget.clock(),
  );

  String get fileName => 'كشف-حساب-${statement!.customer.name}.pdf';

  Future<void> share() async {
    setState(() => busy = true);
    try {
      await widget.share(await pdf(), fileName, statementShareText(statement!));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('نُسخ نص الرصيد أيضاً؛ يمكن لصقه في الرسالة.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => NotForWorker.page(
    db: widget.db,
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final s = statement;
    return Scaffold(
      appBar: AppBar(
        title: Text(s == null ? 'كشف حساب' : 'كشف حساب ${s.customer.name}'),
        actions: [
          if (s != null) ...[
            IconButton(
              key: const ValueKey('statement-pdf'),
              tooltip: 'PDF',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('كشف الحساب')),
                    body: PdfPreview(
                      build: (_) => pdf(),
                      pdfFileName: fileName,
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                      canDebug: false,
                    ),
                  ),
                ),
              ),
            ),
            WhatsAppButton(
              db: widget.db,
              keyName: 'statement-whatsapp',
              sender: widget.whatsApp,
              message: () async => WhatsAppMessage(
                pdf: await pdf(),
                fileName: fileName,
                text: statementWhatsAppText(
                  s,
                  (await workshopHeader(widget.db)).name,
                ),
                phone: s.customer.phone,
              ),
            ),
            IconButton(
              key: const ValueKey('statement-share'),
              tooltip: 'مشاركة',
              icon: const Icon(Icons.share_outlined),
              onPressed: busy ? null : share,
            ),
          ],
        ],
      ),
      body: s == null
          ? Center(child: Text(error ?? 'جارٍ التحميل'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final m in s.balances.values)
                  AmountRow(
                    m.minor >= 0 ? 'الرصيد المتبقي' : 'رصيد لصالح الزبون',
                    moneyText(Money(m.currency, m.minor.abs())),
                    bold: true,
                    key: ValueKey('statement-balance-${m.currency.name}'),
                  ),
                if (s.entries.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Text(
                      'لا حركات على هذا الحساب — أصدر عرض سعر لطلبيته أو سجّل دفعة من شاشة الطلبية.',
                      key: ValueKey('statement-empty'),
                    ),
                  ),
                const Divider(),
                for (final e in s.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.description),
                    subtitle: Text(
                      '${dayText(e.date)} · ${e.debit ? 'عليه' : 'له'} ${moneyText(e.amount)}',
                    ),
                    trailing: Text(moneyText(e.balance)),
                  ),
              ],
            ),
    );
  }
}

/// «الديون» (#95): customers owing money, largest first.
class DebtsPage extends StatefulWidget {
  const DebtsPage({required this.db, super.key});
  final AppDatabase db;
  @override
  State<DebtsPage> createState() => _DebtsPageState();
}

class _DebtsPageState extends State<DebtsPage> {
  List<DebtRow>? rows;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final r = await FinanceRepository(widget.db).debts();
    if (mounted) setState(() => rows = r);
  }

  @override
  Widget build(BuildContext context) => NotForWorker.page(
    db: widget.db,
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final list = rows;
    return Scaffold(
      appBar: AppBar(title: const Text('الديون')),
      body: list == null
          ? const Center(child: Text('جارٍ التحميل'))
          : list.isEmpty
          ? const EmptyState(
              'debts-empty',
              'لا ديون على أي زبون. عندما يُصدر عرض سعر لطلبية ولا يُدفع كاملاً يظهر الباقي هنا.',
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final d in list)
                  Card(
                    key: ValueKey(
                      'debt-${d.customerId}-${d.balance.currency.name}',
                    ),
                    child: ListTile(
                      title: Text(d.customerName),
                      subtitle: Text(
                        'أقدم مبلغ غير مسدد: ${dayText(d.oldestUnpaid)}',
                      ),
                      trailing: Text(
                        moneyText(d.balance),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => StatementPage(
                              db: widget.db,
                              customerId: d.customerId,
                            ),
                          ),
                        );
                        await load();
                      },
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Cheques not cashed yet (#97), by due date; «صُرف» or «رُدّ».
class ChequesPage extends StatefulWidget {
  const ChequesPage({required this.db, super.key});
  final AppDatabase db;
  @override
  State<ChequesPage> createState() => _ChequesPageState();
}

class _ChequesPageState extends State<ChequesPage> {
  late final repo = FinanceRepository(widget.db);
  List<ChequeView>? cheques;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final c = await repo.pendingCheques();
    if (mounted) setState(() => cheques = c);
  }

  Future<void> cashed(ChequeView c) async {
    try {
      await repo.setChequeStatus(c.row.id, 'cashed');
    } on FormatException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
    await load();
  }

  Future<void> returned(ChequeView c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => ReasonDialog(
        title: 'شيك مرتجع',
        message:
            'يُعكس سند القبض ${c.row.serial} ويعود ${moneyText(c.amount)} غير مدفوع على ${c.customerName}.',
        onSave: (reason) =>
            repo.setChequeStatus(c.row.id, 'returned', reason: reason),
      ),
    );
    if (ok == true) await load();
  }

  @override
  Widget build(BuildContext context) => NotForWorker.page(
    db: widget.db,
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final list = cheques;
    final today = localDay(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const Text('الشيكات')),
      body: list == null
          ? const Center(child: Text('جارٍ التحميل'))
          : list.isEmpty
          ? const EmptyState(
              'cheques-empty',
              'لا شيكات بانتظار الصرف. لتسجيل شيك اضغط «قبض دفعة» في الطلبية واختر «شيك».',
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final c in list)
                  Card(
                    key: ValueKey('cheque-${c.row.serial}'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${moneyText(c.amount)} · ${c.customerName}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'يستحق ${dayText(c.row.chequeDue!)}${localDay(c.row.chequeDue!).isBefore(today) ? ' (فات موعده)' : ''}',
                          ),
                          Text(
                            'شيك ${c.row.chequeNumber} · ${c.row.chequeBank} · سند ${c.row.serial} · «${c.orderTitle}»',
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton.tonal(
                                key: ValueKey('cashed-${c.row.serial}'),
                                onPressed: () => cashed(c),
                                child: const Text('صُرف'),
                              ),
                              OutlinedButton(
                                key: ValueKey('returned-${c.row.serial}'),
                                onPressed: () => returned(c),
                                child: const Text('رُدّ'),
                              ),
                            ],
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

/// The cashbox (#98): one local day's movements and the balance per
/// currency. Currencies are never added together.
class CashboxPage extends StatefulWidget {
  const CashboxPage({required this.db, this.day, super.key});
  final AppDatabase db;
  final DateTime? day;
  @override
  State<CashboxPage> createState() => _CashboxPageState();
}

class _CashboxPageState extends State<CashboxPage> {
  late DateTime day = localDay(widget.day ?? DateTime.now());
  CashboxDay? data;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await FinanceRepository(widget.db).cashbox(day);
    if (mounted) setState(() => data = d);
  }

  void shift(int days) {
    setState(() => day = DateTime(day.year, day.month, day.day + days));
    load();
  }

  @override
  Widget build(BuildContext context) => NotForWorker.page(
    db: widget.db,
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(title: const Text('الصندوق')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'اليوم السابق',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => shift(-1),
              ),
              Expanded(
                child: Text(
                  dayText(day),
                  key: const ValueKey('cashbox-day'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'اليوم التالي',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => shift(1),
              ),
            ],
          ),
          if (d != null) ...[
            if (d.totals.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'لا حركات في الصندوق بعد — كل دفعة تقبضها أو مصروف تسجّله في طلبية يظهر هنا.',
                  key: ValueKey('cashbox-empty'),
                ),
              ),
            for (final MapEntry(key: currency, value: t) in d.totals.entries)
              Card(
                key: ValueKey('cashbox-${currency.name}'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        currencyAr(currency),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      AmountRow('رصيد أول اليوم', moneyText(t.opening)),
                      AmountRow('الوارد', moneyText(t.incoming)),
                      AmountRow('الصادر', moneyText(t.outgoing)),
                      AmountRow(
                        'رصيد آخر اليوم',
                        moneyText(t.closing),
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (d.movements.isEmpty && d.totals.isNotEmpty)
              const Text(
                'لا حركات في هذا اليوم. اختر يوماً آخر لترى حركاته.',
                key: ValueKey('cashbox-day-empty'),
              ),
            for (final m in d.movements)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  m.incoming ? Icons.south_west : Icons.north_east,
                  color: m.incoming ? Colors.green : Colors.red,
                ),
                title: Text(m.description),
                trailing: Text(
                  '${m.incoming ? '+' : '−'}${moneyText(m.amount)}',
                ),
              ),
          ],
        ],
      ),
    );
  }
}
