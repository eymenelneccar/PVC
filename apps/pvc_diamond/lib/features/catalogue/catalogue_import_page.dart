import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';

import '../../app/theme.dart';
import '../../data/catalogue_import.dart';
import '../../data/database.dart';
import '../settings/backup_card.dart' show openBackupFolder;
import '../owner/worker_gate.dart';

/// Opens a folder in the file manager (Explorer on Windows). Replaceable in
/// tests.
typedef OpenFolder = Future<void> Function(Directory folder);

/// Hands a saved template to the owner: on a desktop the folder opens; on a
/// phone the share sheet (through `printing`, as backups do). Replaceable in
/// tests.
typedef ShareTemplates =
    Future<void> Function(List<File> files, Directory folder);

Future<void> shareTemplatesWithSystem(
  List<File> files,
  Directory folder,
) async {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await openBackupFolder(folder);
    return;
  }
  for (final f in files) {
    await Printing.sharePdf(
      bytes: await f.readAsBytes(),
      filename: p.basename(f.path),
      subject: 'قالب استيراد PVC DIAMOND',
    );
  }
}

/// «استيراد من Excel»: save the two templates, pick a CSV from the import
/// folder (or type its full path), preview, then import in one go. Owner
/// only (the catalogue page asks for the PIN before opening it).
///
/// No file-picker package (AGENT-014 allows none): the owner saves the
/// sheet as CSV into [folder], which this page lists.
class CatalogueImportPage extends StatefulWidget {
  const CatalogueImportPage({
    required this.db,
    this.folder,
    this.clock,
    this.openFolder = openBackupFolder,
    this.shareTemplates = shareTemplatesWithSystem,
    super.key,
  });

  final AppDatabase db;

  /// `Documents/PVC DIAMOND/import`; null when the device has no folder
  /// (only a typed path works then).
  final Directory? folder;
  final DateTime Function()? clock;
  final OpenFolder openFolder;
  final ShareTemplates shareTemplates;

  @override
  State<CatalogueImportPage> createState() => _CatalogueImportPageState();
}

class _CatalogueImportPageState extends State<CatalogueImportPage> {
  late final _importer = CatalogueImporter(widget.db, clock: widget.clock);
  final _path = TextEditingController();
  List<File> _files = [];
  ImportPlan? _plan;
  String? _message;
  bool _ok = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _list();
  }

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  Future<void> _list() async {
    final folder = widget.folder;
    if (folder == null) return;
    final files = <File>[];
    if (await folder.exists()) {
      await for (final e in folder.list()) {
        if (e is File && e.path.toLowerCase().endsWith('.csv')) files.add(e);
      }
    }
    files.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    if (mounted) setState(() => _files = files);
  }

  void _say(String text, {bool ok = false}) => setState(() {
    _message = text;
    _ok = ok;
  });

  Future<void> _saveTemplates() async {
    final folder = widget.folder;
    if (folder == null) return;
    setState(() => _busy = true);
    try {
      await folder.create(recursive: true);
      final files = [
        for (final kind in ImportKind.values)
          await File(
            p.join(folder.path, templateFileName(kind)),
          ).writeAsString(templateCsv(kind), flush: true),
      ];
      await _list();
      _say(
        'حُفظ القالبان في مجلد الاستيراد. افتح القالب في Excel، احذف سطر المثال، ثم «حفظ باسم» ← CSV UTF-8 في المجلد نفسه.',
        ok: true,
      );
      await widget.shareTemplates(files, folder);
    } on Object {
      _say('تعذّر حفظ القوالب. تأكد من مساحة القرص وأعد المحاولة.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preview(File file) async {
    setState(() {
      _busy = true;
      _plan = null;
      _message = null;
    });
    try {
      final String text;
      try {
        text = utf8.decode(await file.readAsBytes());
      } on FormatException {
        _say(
          'الملف ليس بترميز UTF-8. في Excel اختر «حفظ باسم» ← «CSV UTF-8 (محدد بفواصل)».',
        );
        return;
      } on FileSystemException {
        _say('تعذّر فتح الملف. تأكد من المسار وأن Excel أغلقه.');
        return;
      }
      final plan = await _importer.preview(text, p.basename(file.path));
      if (mounted) setState(() => _plan = plan);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final plan = _plan;
    if (plan == null || !plan.canImport) return;
    setState(() => _busy = true);
    try {
      await _importer.apply(plan);
      if (!mounted) return;
      setState(() => _plan = null);
      _say(
        'تم الاستيراد من ${plan.fileName}: أُضيف ${plan.adds.length}، حُدّث ${plan.updates.length}${plan.refused.isEmpty ? '' : '، ولم يُستورد ${plan.refused.length}'}.',
        ok: true,
      );
    } on FormatException catch (e) {
      _say(e.message);
    } on Object {
      _say('تعذّر الاستيراد. لم يُكتب شيء.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _cancel() => setState(() {
    _plan = null;
    _message = 'أُلغي الاستيراد. لم يتغيّر شيء.';
    _ok = true;
  });

  @override
  Widget build(BuildContext context) => NotForWorker.page(
    db: widget.db,
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(title: const Text('استيراد من Excel')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_message != null)
            Card(
              key: const ValueKey('import-message'),
              color: _ok ? Palette.primarySoft : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _message!,
                  style: TextStyle(color: _ok ? null : Palette.danger),
                ),
              ),
            ),
          if (plan == null) ..._chooser() else ..._previewOf(plan),
        ],
      ),
    );
  }

  List<Widget> _chooser() {
    final folder = widget.folder;
    return [
      const Text(
        '١. احفظ القالب وافتحه في Excel.\n'
        '٢. املأ سطراً لكل قطاع أو مادة واحذف سطر المثال.\n'
        '٣. «حفظ باسم» ← CSV UTF-8 في مجلد الاستيراد.\n'
        '٤. اختر الملف هنا وراجع المعاينة ثم «استيراد».\n'
        'الأسعار والوحدات فقط تُستورد؛ المعادلات والخصومات تبقى في محرر المعادلات.',
      ),
      const SizedBox(height: 12),
      if (folder != null) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const ValueKey('import-templates'),
              onPressed: _busy ? null : _saveTemplates,
              icon: const Icon(Icons.download_outlined),
              label: const Text('حفظ القالبين'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('import-open-folder'),
              onPressed: _busy
                  ? null
                  : () async {
                      await folder.create(recursive: true);
                      await widget.openFolder(folder);
                    },
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('فتح مجلد الاستيراد'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('import-refresh'),
              onPressed: _busy ? null : _list,
              icon: const Icon(Icons.refresh),
              label: const Text('تحديث القائمة'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SelectableText(
          'مجلد الاستيراد: ${folder.path}',
          style: const TextStyle(color: Palette.muted),
        ),
        const SizedBox(height: 8),
        if (_files.isEmpty)
          const Padding(
            key: ValueKey('import-empty'),
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'لا توجد ملفات CSV في مجلد الاستيراد — اضغط «حفظ القالبين» ثم احفظ ملفك هناك.',
            ),
          )
        else
          Card(
            child: Column(
              children: [
                for (final f in _files)
                  ListTile(
                    key: ValueKey('import-file-${p.basename(f.path)}'),
                    leading: const Icon(Icons.table_chart_outlined),
                    title: Text(p.basename(f.path)),
                    subtitle: const Text('اضغط للمعاينة'),
                    onTap: _busy ? null : () => _preview(f),
                  ),
              ],
            ),
          ),
      ],
      const SizedBox(height: 16),
      const Text('أو اكتب المسار الكامل لملف CSV:'),
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('import-path'),
              controller: _path,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                hintText: r'C:\Users\...\prices.csv',
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: const ValueKey('import-path-preview'),
            onPressed: _busy || _path.text.trim().isEmpty
                ? null
                : () => _preview(File(_path.text.trim())),
            child: const Text('معاينة'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _previewOf(ImportPlan plan) {
    const shown = 50;
    Widget section(String key, String title, List<Widget> rows, int total) =>
        Card(
          key: ValueKey(key),
          child: ExpansionTile(
            initiallyExpanded: key == 'import-refused',
            title: Text(title),
            children: [
              ...rows.take(shown),
              if (total > shown)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text('و${total - shown} غيرها.'),
                ),
            ],
          ),
        );
    return [
      Text(
        'معاينة ${plan.fileName} — ${plan.kind == ImportKind.materials ? 'مواد' : 'قطاعات'}',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      if (plan.error != null)
        Text(
          plan.error!,
          key: const ValueKey('import-error'),
          style: const TextStyle(color: Palette.danger),
        )
      else
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              key: const ValueKey('import-count-add'),
              label: Text('سيُضاف: ${plan.adds.length}'),
            ),
            Chip(
              key: const ValueKey('import-count-update'),
              label: Text('سيُحدَّث: ${plan.updates.length}'),
            ),
            Chip(
              key: const ValueKey('import-count-refused'),
              label: Text('مرفوض: ${plan.refused.length}'),
            ),
          ],
        ),
      const SizedBox(height: 8),
      if (plan.refused.isNotEmpty)
        section('import-refused', 'الأسطر المرفوضة (لن تُستورد)', [
          for (final r in plan.refused)
            ListTile(
              dense: true,
              title: Text('السطر ${r.line}'),
              subtitle: Text(r.reason),
            ),
        ], plan.refused.length),
      if (plan.ignoredColumns.isNotEmpty)
        section('import-ignored', 'أعمدة لن تُستورد', [
          for (final c in plan.ignoredColumns)
            ListTile(
              dense: true,
              title: Text(c.header),
              subtitle: Text(c.reason),
            ),
        ], plan.ignoredColumns.length),
      if (plan.adds.isNotEmpty)
        section('import-adds', 'سيُضاف', [
          for (final r in plan.adds)
            ListTile(
              dense: true,
              title: Text('${r.code} — ${r.name}'),
              subtitle: Text('السطر ${r.line} · ${r.detail}'),
            ),
        ], plan.adds.length),
      if (plan.updates.isNotEmpty)
        section('import-updates', 'سيُحدَّث (الكود نفسه)', [
          for (final r in plan.updates)
            ListTile(
              dense: true,
              title: Text('${r.code} — ${r.name}'),
              subtitle: Text('السطر ${r.line} · ${r.detail}'),
            ),
        ], plan.updates.length),
      const SizedBox(height: 8),
      Text(
        'المصدر المسجّل للأسعار والوحدات: ${plan.fileName} — ${plan.importedOn}',
        style: const TextStyle(color: Palette.muted),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            key: const ValueKey('import-confirm'),
            onPressed: _busy || !plan.canImport ? null : _import,
            icon: const Icon(Icons.check),
            label: const Text('استيراد'),
          ),
          OutlinedButton(
            key: const ValueKey('import-cancel'),
            onPressed: _busy ? null : _cancel,
            child: const Text('إلغاء'),
          ),
        ],
      ),
    ];
  }
}

/// «قائمة الأسعار المستوردة»: every imported price with its source file
/// and date. Read-only; a new import replaces lines with the same code.
class PriceListPage extends StatelessWidget {
  const PriceListPage({required this.db, super.key});
  final AppDatabase db;

  @override
  Widget build(BuildContext context) => NotForWorker.page(
    db: db,
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('قائمة الأسعار المستوردة')),
    body: FutureBuilder<PriceList>(
      future: PriceList.load(db),
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('تعذّر فتح قائمة الأسعار.'));
        }
        final list = snap.data;
        if (list == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (list.items.isEmpty) {
          return const Center(
            key: ValueKey('prices-empty'),
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'لا توجد أسعار مستوردة — اضغط «استيراد من Excel» في الكتالوج.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final i in list.items)
              Card(
                child: ListTile(
                  title: Text('${i.code} — ${i.name}'),
                  subtitle: Text(
                    [
                      i.kind == ImportKind.profiles ? 'قطاع' : 'مادة',
                      if (i.price != null)
                        '${moneyTextShort(i.price!)}${i.purchaseUnit == null ? '' : ' لكل ${i.purchaseUnit}'}',
                      if (i.colour.isNotEmpty) i.colour,
                      'المصدر: ${i.sourceFile} — ${i.importedOn}',
                    ].join(' · '),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
