import 'production_repository.dart';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app/app_version.dart';
import 'auto_backup.dart';
import 'backup_service.dart';
import 'database.dart';
import 'design_repository.dart';

/// Durable storage available on this device.
class AppStorage {
  AppStorage(this.repository, this.backups);
  final DesignRepository repository;
  final BackupService backups;
  ProductionRepository get production => ProductionRepository(repository.db);

  String get backupFolder => backups.directory.path;

  /// Where the owner puts CSV files to import and where the templates are
  /// saved: `Documents/PVC DIAMOND/import`, next to the backups.
  Directory get importFolder =>
      Directory(p.join(p.dirname(backups.directory.path), 'import'));

  /// Where «تصدير إلى Excel» saves its CSV files:
  /// `Documents/PVC DIAMOND/exports`, next to the backups.
  Directory get exportFolder =>
      Directory(p.join(p.dirname(backups.directory.path), 'exports'));

  /// The daily automatic backup (uses the backup service's folder).
  AutoBackup get autoBackup => AutoBackup(backups);

  Future<void> close() => repository.db.close();
}

/// Opens on-device storage. Returns `null` on web: the browser preview has no
/// durable storage yet, and the UI must say so rather than pretend to save.
Future<AppStorage?> openDeviceStorage() async {
  if (kIsWeb) return null;
  final docs = await getApplicationDocumentsDirectory();
  final db = AppDatabase.device();
  final repo = DesignRepository(db);
  await ProductionRepository(db).importLegacySettings();
  final dir = Directory(p.join(docs.path, 'PVC DIAMOND', 'backups'));
  final version = await AppVersion.load();
  return AppStorage(repo, BackupService(repo, dir, appVersion: version.full));
}
