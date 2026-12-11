import '../../data/order_repository.dart';
import '../owner/owner_pin.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/backup_service.dart';
import '../../data/design_repository.dart';
import '../../data/storage.dart';
import '../preview/preview_page.dart';

String formatDate(DateTime d) {
  final l = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${l.year}/${two(l.month)}/${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

/// Saved designs and backups. Pops with the id of a design to open.
class SavedDesignsPage extends StatefulWidget {
  const SavedDesignsPage({required this.storage, super.key});
  final AppStorage storage;

  @override
  State<SavedDesignsPage> createState() => _SavedDesignsPageState();
}

class _SavedDesignsPageState extends State<SavedDesignsPage> {
  List<DesignSummary>? _designs;
  List<BackupFile>? _backups;
  bool _busy = false;

  DesignRepository get _repo => widget.storage.repository;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final designs = await _repo.list();
    final backups = await widget.storage.backups.list();
    if (!mounted) return;
    setState(() {
      _designs = designs;
      _backups = backups;
    });
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
      await _reload();
    }
  }

  Future<void> _rename(DesignSummary d) async {
    final title = await askTitle(context, 'تغيير الاسم', d.title);
    if (title == null) return;
    await _run(() => _repo.rename(d.id, title));
  }

  Future<void> _delete(DesignSummary d) async {
    final used = await OrderRepository(
      widget.storage.repository.db,
    ).ordersUsingDesign(d.id);
    if (!mounted) return;
    if (used.isNotEmpty) {
      _toast('«${d.title}» مستعمل في طلبية؛ أزله من الطلبية أولاً.');
      return;
    }
    final ok = await confirm(
      context,
      title: 'حذف «${d.title}»؟',
      message: 'لا يمكن التراجع عن الحذف. النسخ الاحتياطية السابقة لا تتأثر.',
      action: 'حذف',
      danger: true,
    );
    if (!ok) return;
    await _run(() => _repo.delete(d.id));
    _toast('تم الحذف');
  }

  Future<void> _backupNow() => _run(() async {
    final f = await widget.storage.backups.create();
    _toast('تم إنشاء نسخة احتياطية (${f.designCount} تصميم)');
  });

  Future<void> _restore(BackupFile b) async {
    if (!await requireOwner(context, widget.storage.repository.db) ||
        !mounted) {
      return;
    }
    final ok = await confirm(
      context,
      title: 'استرجاع نسخة ${formatDate(b.createdAt)}؟',
      message:
          'ستُستبدل التصاميم الحالية بـ ${b.designCount} تصميم من هذه النسخة، وكذلك الكتالوج وإعدادات الورشة ومخزون البواقي وخطط القص وتأشير القطع والقوالب وعروض الأسعار والزبائن والطلبيات، إذا كانت موجودة في النسخة. '
          'قبل الاسترجاع تُحفظ نسخة احتياطية تلقائية من الوضع الحالي.',
      action: 'استرجاع',
    );
    if (!ok) return;
    try {
      await _run(() async {
        final n = await widget.storage.backups.restore(b.path);
        _toast('تم استرجاع $n تصميم');
      });
    } on FormatException {
      _toast('الملف تالف أو من نسخة أحدث. لم يتغيّر شيء.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('المحفوظات')),
    body: _designs == null
        ? const Center(child: CircularProgressIndicator())
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  _sectionTitle('التصاميم المحفوظة', '${_designs!.length}'),
                  if (_designs!.isEmpty)
                    const _Empty(
                      icon: Icons.folder_open,
                      text: 'لا توجد تصاميم محفوظة بعد. احفظ من مساحة التصميم.',
                    ),
                  for (final d in _designs!) _designTile(d),
                  const SizedBox(height: 24),
                  _sectionTitle('النسخ الاحتياطية', '${_backups!.length}'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'نسخة من التصاميم والكتالوج وإعدادات الورشة ومخزون البواقي وخطط القص وتأشير القطع والقوالب المحفوظة وعروض الأسعار في ملف واحد. انسخ المجلد إلى فلاشة أو حساب سحابي للأمان.',
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            widget.storage.backupFolder,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              color: Palette.muted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            key: const ValueKey('backup-now'),
                            onPressed: _busy ? null : _backupNow,
                            icon: const Icon(Icons.backup_outlined),
                            label: const Text('إنشاء نسخة احتياطية الآن'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final b in _backups!)
                    Card(
                      margin: const EdgeInsets.only(top: 8),
                      child: ListTile(
                        leading: const Icon(
                          Icons.inventory_2_outlined,
                          color: Palette.primary,
                        ),
                        title: Text(formatDate(b.createdAt)),
                        subtitle: Text(
                          '${b.designCount} تصميم · ${b.name}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: TextButton(
                          onPressed: _busy ? null : () => _restore(b),
                          child: const Text('استرجاع'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
  );

  Widget _sectionTitle(String text, String count) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
    child: Row(
      children: [
        Text(text, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          decoration: BoxDecoration(
            color: Palette.primarySoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(count, style: const TextStyle(color: Palette.primary)),
        ),
      ],
    ),
  );

  Widget _designTile(DesignSummary d) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      key: ValueKey('design-${d.id}'),
      onTap: () => Navigator.pop(context, d.id),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Palette.primarySoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.window_outlined, color: Palette.primary),
      ),
      title: Text(d.title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        '${d.widthMm} × ${d.heightMm} مم · ${d.quantity} شباك · ${formatDate(d.updatedAt)}'
        '${d.hasResult ? '' : ' · بدون حساب'}',
        style: const TextStyle(fontSize: 13),
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'خيارات',
        onSelected: (v) => switch (v) {
          'rename' => _rename(d),
          'preview' => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  PreviewPage(storage: widget.storage, designId: d.id),
            ),
          ),
          _ => _delete(d),
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'preview', child: Text('معاينة ملوّنة')),
          PopupMenuItem(value: 'rename', child: Text('تغيير الاسم')),
          PopupMenuItem(
            value: 'delete',
            child: Text('حذف', style: TextStyle(color: Palette.danger)),
          ),
        ],
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Column(
      children: [
        Icon(icon, size: 40, color: Palette.muted),
        const SizedBox(height: 8),
        Text(text, style: const TextStyle(color: Palette.muted)),
      ],
    ),
  );
}

/// Asks for a design title. Returns null when cancelled.
Future<String?> askTitle(
  BuildContext context,
  String heading,
  String initial,
) => showDialog<String>(
  context: context,
  builder: (_) => _TitleDialog(heading: heading, initial: initial),
);

class _TitleDialog extends StatefulWidget {
  const _TitleDialog({required this.heading, required this.initial});
  final String heading;
  final String initial;

  @override
  State<_TitleDialog> createState() => _TitleDialogState();
}

class _TitleDialogState extends State<_TitleDialog> {
  late final _c = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() {
    final t = _c.text.trim();
    if (t.isNotEmpty) Navigator.pop(context, t);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.heading),
    content: TextField(
      key: const ValueKey('title-input'),
      controller: _c,
      autofocus: true,
      maxLength: 120,
      decoration: InputDecoration(
        labelText: widget.heading,
        hintText: widget.heading,
      ),
      onSubmitted: (_) => _ok(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(onPressed: _ok, child: const Text('حفظ')),
    ],
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: danger
                ? FilledButton.styleFrom(backgroundColor: Palette.danger)
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
