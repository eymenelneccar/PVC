import 'dart:io';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../app/theme.dart';
import '../../data/auto_backup.dart';
import '../../data/backup_service.dart';
import '../../data/storage.dart';
import '../library/saved_designs_page.dart' show formatDate;

/// Shares one backup file. Replaceable in tests.
typedef ShareBackup = Future<void> Function(BackupFile file, Directory folder);

/// Opens the backups folder in the system file manager (Windows: Explorer).
/// `dart:io` only, no package.
Future<void> openBackupFolder(Directory folder) async {
  await folder.create(recursive: true);
  final command = Platform.isWindows
      ? 'explorer'
      : Platform.isMacOS
      ? 'open'
      : 'xdg-open';
  await Process.start(command, [folder.path], mode: ProcessStartMode.detached);
}

/// «مشاركة النسخة»: the share sheet on Android/iOS through `printing` (the
/// same share AGENT-012 uses for statements, so no new package); on a
/// desktop it opens the backups folder instead, because `printing` there
/// only opens the file.
Future<void> shareBackupWithSystem(BackupFile file, Directory folder) async {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await openBackupFolder(folder);
    return;
  }
  await Printing.sharePdf(
    bytes: await File(file.path).readAsBytes(),
    filename: file.name,
    subject: 'نسخة احتياطية PVC DIAMOND',
  );
}

/// The backups block in «الإعدادات»: last backup, last automatic backup,
/// the last automatic failure, the folder path, «نسخة احتياطية الآن» and
/// «مشاركة النسخة».
class BackupCard extends StatefulWidget {
  const BackupCard({
    required this.storage,
    this.share = shareBackupWithSystem,
    super.key,
  });
  final AppStorage storage;
  final ShareBackup share;
  @override
  State<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<BackupCard> {
  List<BackupFile>? files;
  AutoBackupState? auto;
  bool busy = false;
  String? error;

  BackupService get backups => widget.storage.backups;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final f = await backups.list();
      final s = await widget.storage.autoBackup.state();
      if (mounted) {
        setState(() {
          files = f;
          auto = s;
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          files = const [];
          error = 'تعذّرت قراءة مجلد النسخ.';
        });
      }
    }
  }

  void toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> backupNow() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final f = await backups.create();
      toast('تم إنشاء نسخة احتياطية (${formatDate(f.createdAt)})');
    } on Object catch (e) {
      if (mounted) setState(() => error = AutoBackup.describe(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
    await load();
  }

  Future<void> share() async {
    final newest = files?.firstOrNull;
    if (newest == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.share(newest, backups.directory);
    } on Object {
      if (mounted) setState(() => error = 'تعذّرت مشاركة النسخة.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = files;
    final a = auto;
    final last = f?.firstOrNull;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'النسخ الاحتياطية',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (f == null)
              const LinearProgressIndicator()
            else ...[
              Text(
                last == null
                    ? 'لا توجد نسخة احتياطية بعد.'
                    : 'آخر نسخة: ${formatDate(last.createdAt)}',
                key: const ValueKey('backup-last'),
              ),
              Text(
                a?.lastAutoAt == null
                    ? 'النسخة التلقائية: لم تُنشأ بعد (تُنشأ عند فتح التطبيق مرة يومياً).'
                    : 'آخر نسخة تلقائية: ${formatDate(a!.lastAutoAt!)} · يُحتفظ بآخر $keepAutoBackups نسخة تلقائية وبكل النسخ اليدوية.',
                key: const ValueKey('backup-last-auto'),
              ),
              if (a?.failure != null)
                Text(
                  'فشلت آخر نسخة تلقائية${a!.failureAt == null ? '' : ' (${formatDate(a.failureAt!)})'}: ${a.failure}',
                  key: const ValueKey('backup-failure'),
                  style: const TextStyle(color: Palette.warning),
                ),
              const SizedBox(height: 8),
              const Text('مجلد النسخ:'),
              SelectableText(
                backups.directory.path,
                key: const ValueKey('backup-folder'),
                textDirection: TextDirection.ltr,
              ),
            ],
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Text(
                error!,
                key: const ValueKey('backup-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('backup-now'),
                  onPressed: busy || f == null ? null : backupNow,
                  icon: const Icon(Icons.backup_outlined),
                  label: const Text('نسخة احتياطية الآن'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('backup-share'),
                  onPressed: busy || last == null ? null : share,
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('مشاركة النسخة'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
