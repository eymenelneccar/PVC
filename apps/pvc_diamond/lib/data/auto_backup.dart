import 'dart:io';

import 'package:path/path.dart' as p;

import 'backup_service.dart';
import 'device_settings.dart';

/// File-name prefix of automatic backups. Every other backup (manual,
/// before-restore) is kept forever; only these are pruned.
const autoBackupLabel = 'auto';

/// How many automatic backups are kept (the newest).
const keepAutoBackups = 14;

/// The automatic backup runs when the last successful one is at least this
/// old.
const autoBackupInterval = Duration(hours: 24);

/// What the last automatic backup did, kept in the device table (never in a
/// backup).
class AutoBackupState {
  const AutoBackupState({this.lastAutoAt, this.failure, this.failureAt});

  /// Last successful automatic backup (UTC).
  final DateTime? lastAutoAt;

  /// Reason of the last failed attempt, cleared by the next success.
  final String? failure;
  final DateTime? failureAt;
}

/// Outcome of [AutoBackup.runIfDue].
class AutoBackupResult {
  const AutoBackupResult._({this.file, this.failure, this.showFailure = false});
  static const notDue = AutoBackupResult._();

  /// The backup written, when one was due and it succeeded.
  final BackupFile? file;

  /// Why the attempt failed (Arabic, for the owner).
  final String? failure;

  /// True only the first time this failure is reported, so the home screen
  /// shows it once as a banner. The settings keep showing it until a
  /// backup succeeds.
  final bool showFailure;
}

/// Daily automatic backup (AGENT-013 part 4). Started once when the app
/// opens, after the first frame; never awaited by the UI.
class AutoBackup {
  AutoBackup(this.backups, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final BackupService backups;
  final DateTime Function() _clock;
  static const _key = 'auto_backup';

  DeviceSettings get _settings => DeviceSettings(backups.repository.db);

  Future<AutoBackupState> state() async {
    final v = await _settings.read(_key);
    DateTime? date(Object? s) => s is String ? DateTime.tryParse(s) : null;
    return AutoBackupState(
      lastAutoAt: date(v?['lastAutoAt']),
      failure: v?['failure'] is String ? v!['failure']! as String : null,
      failureAt: date(v?['failureAt']),
    );
  }

  /// Due when there was never an automatic backup, the last one is at least
  /// [autoBackupInterval] old, or the clock now reads earlier than it (the
  /// device clock was moved back).
  bool isDue(AutoBackupState s, DateTime now) {
    final last = s.lastAutoAt;
    if (last == null) return true;
    return now.difference(last) >= autoBackupInterval || last.isAfter(now);
  }

  /// Writes an automatic backup when one is due, then keeps the newest
  /// [keepAutoBackups] automatic files. Never throws: a failure is stored
  /// and returned.
  Future<AutoBackupResult> runIfDue() async {
    AutoBackupState before;
    try {
      before = await state();
    } on Object catch (e) {
      return AutoBackupResult._(failure: describe(e), showFailure: true);
    }
    final now = _clock().toUtc();
    if (!isDue(before, now)) return AutoBackupResult.notDue;
    try {
      final file = await backups.create(
        label: autoBackupLabel,
        background: true,
      );
      await _settings.write(_key, {'lastAutoAt': now.toIso8601String()});
      await prune();
      return AutoBackupResult._(file: file);
    } on Object catch (e) {
      final reason = describe(e);
      // Shown once: a failure the owner already saw is not shown again on
      // the next start, only in the settings.
      final seen = await _seen(reason);
      try {
        await _settings.write(_key, {
          if (before.lastAutoAt case final last?)
            'lastAutoAt': last.toIso8601String(),
          'failure': reason,
          'failureAt': now.toIso8601String(),
          'failureShown': seen,
        });
      } on Object {
        // The database itself failed; the banner still tells the owner.
      }
      return AutoBackupResult._(failure: reason, showFailure: !seen);
    }
  }

  Future<bool> _seen(String reason) async {
    try {
      final v = await _settings.read(_key);
      return v?['failure'] == reason && v?['failureShown'] == true;
    } on Object {
      return false;
    }
  }

  /// Called once the home screen has shown the failure banner.
  Future<void> markFailureShown() async {
    final v = await _settings.read(_key);
    if (v == null || v['failure'] == null) return;
    await _settings.write(_key, {...v, 'failureShown': true});
  }

  /// Deletes automatic backups beyond the newest [keepAutoBackups]. Manual
  /// and before-restore backups are never touched.
  Future<int> prune() async {
    final auto = [
      for (final b in await backups.list())
        if (p.basename(b.path).startsWith('$autoBackupLabel-')) b,
    ]; // newest first
    var removed = 0;
    for (final b in auto.skip(keepAutoBackups)) {
      try {
        await File(b.path).delete();
        removed++;
      } on FileSystemException {
        // Locked or already gone: try again after the next backup.
      }
    }
    return removed;
  }

  /// A short Arabic reason for the owner.
  static String describe(Object e) => switch (e) {
    FileSystemException(:final osError?, :final path) =>
      'تعذّرت الكتابة في مجلد النسخ (${osError.message})${path == null ? '' : ': $path'}',
    FileSystemException(:final message) =>
      'تعذّرت الكتابة في مجلد النسخ ($message)',
    _ => 'تعذّر إنشاء النسخة الاحتياطية ($e)',
  };
}
