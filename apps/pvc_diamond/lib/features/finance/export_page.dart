import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';

import '../../app/theme.dart';
import '../../data/database.dart';
import '../../data/excel_export.dart';
import 'finance_widgets.dart';
import '../owner/worker_gate.dart';

/// Hands an exported file to the owner: on a desktop the folder opens; on a
/// phone the share sheet (through `printing`, as backups and the import
/// templates do). Replaceable in tests.
typedef ShareExport = Future<void> Function(File file, Directory folder);

Future<void> shareExportWithSystem(File file, Directory folder) async {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await folder.create(recursive: true);
    final command = Platform.isWindows
        ? 'explorer'
        : Platform.isMacOS
        ? 'open'
        : 'xdg-open';
    await Process.start(command, [
      folder.path,
    ], mode: ProcessStartMode.detached);
    return;
  }
  await Printing.sharePdf(
    bytes: await file.readAsBytes(),
    filename: p.basename(file.path),
    subject: 'تصدير PVC DIAMOND',
  );
}

/// «تصدير إلى Excel» (AGENT-016 part 3). Owner only: the orders page asks
/// for the PIN before opening it, and worker mode never shows it. Saves a
/// CSV (UTF-8 with BOM) into `Documents/PVC DIAMOND/exports`.
class ExportPage extends StatefulWidget {
  const ExportPage({
    required this.db,
    this.folder,
    this.clock = DateTime.now,
    this.share = shareExportWithSystem,
    super.key,
  });
  final AppDatabase db;

  /// Null when the device has no folder (web preview): nothing is saved.
  final Directory? folder;
  final DateTime Function() clock;
  final ShareExport share;

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  late final exporter = ExcelExporter(widget.db);
  late final from = TextEditingController(
    text: dayText(DateTime(widget.clock().year, widget.clock().month)),
  );
  late final to = TextEditingController(text: dayText(widget.clock()));
  String? message;
  bool ok = false;
  bool busy = false;

  @override
  void dispose() {
    from.dispose();
    to.dispose();
    super.dispose();
  }

  void say(String text, {bool good = false}) => setState(() {
    message = text;
    ok = good;
  });

  Future<void> export(ExportKind kind) async {
    final folder = widget.folder;
    if (folder == null) {
      say('التصدير يحتاج نسخة الجهاز (Windows أو الهاتف).');
      return;
    }
    setState(() => busy = true);
    try {
      DateTime? start, end;
      if (periodExports.contains(kind)) {
        start = dayInput(from.text, 'بداية الفترة');
        end = dayInput(to.text, 'نهاية الفترة');
      }
      final text = await exporter.csv(kind, from: start, to: end);
      await folder.create(recursive: true);
      final file = File(
        p.join(
          folder.path,
          ExcelExporter.fileName(kind, widget.clock(), from: start, to: end),
        ),
      );
      await file.writeAsString(text, flush: true);
      say(
        'حُفظ «${exportLabels[kind]}» في الملف ${p.basename(file.path)}. '
        'افتحه في Excel.',
        good: true,
      );
      try {
        await widget.share(file, folder);
      } on Object {
        say(
          'حُفظ الملف ${p.basename(file.path)} لكن تعذّر فتح المجلد. '
          'افتحه من: ${folder.path}',
          good: true,
        );
      }
    } on FormatException catch (e) {
      say(e.message);
    } on FileSystemException {
      say('تعذّر حفظ الملف. إن كان مفتوحاً في Excel أغلقه وأعد المحاولة.');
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
    final folder = widget.folder;
    return Scaffold(
      appBar: AppBar(title: const Text('تصدير إلى Excel')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (message != null)
            Card(
              key: const ValueKey('export-message'),
              color: ok ? Palette.primarySoft : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  message!,
                  style: TextStyle(color: ok ? null : Palette.danger),
                ),
              ),
            ),
          const Text(
            'ملفات CSV تفتح في Excel بالعربي. المبالغ أرقام بلا فواصل والعملة '
            'في عمود وحدها، فلا تُجمع عملتان معاً. هذه البيانات للمالك فقط.',
          ),
          const SizedBox(height: 12),
          for (final kind in [
            ExportKind.orders,
            ExportKind.debts,
            ExportKind.stockBalances,
          ])
            _button(kind),
          const Divider(height: 32),
          Text('لفترة', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 160,
                child: TextField(
                  key: const ValueKey('export-from'),
                  controller: from,
                  decoration: const InputDecoration(labelText: 'من يوم'),
                ),
              ),
              SizedBox(
                width: 160,
                child: TextField(
                  key: const ValueKey('export-to'),
                  controller: to,
                  decoration: const InputDecoration(labelText: 'إلى يوم'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final kind in [ExportKind.receipts, ExportKind.stockMovements])
            _button(kind),
          if (folder != null) ...[
            const SizedBox(height: 12),
            SelectableText(
              'مجلد التصدير: ${folder.path}',
              style: const TextStyle(color: Palette.muted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _button(ExportKind kind) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: OutlinedButton.icon(
      key: ValueKey('export-${kind.name}'),
      onPressed: busy ? null : () => export(kind),
      icon: const Icon(Icons.table_view_outlined),
      label: Text(exportLabels[kind]!),
    ),
  );
}
