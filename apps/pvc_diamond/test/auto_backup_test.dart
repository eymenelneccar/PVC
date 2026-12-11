import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pvc_diamond/data/auto_backup.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/features/settings/backup_card.dart';
import 'package:pvc_diamond/features/settings/settings_page.dart';
import 'package:pvc_diamond/main.dart';

import 'finance_ui_test.dart' show app, inside;
import 'orders_ui_test.dart' show k, tapK;
import 'windows_findings_ui_test.dart' show phone, settle;

/// A storage on a temporary folder with a clock the test moves.
class Fixture {
  Fixture(this.root, this.db, this.now);
  final Directory root;
  final AppDatabase db;
  DateTime now;

  Directory get dir => Directory(p.join(root.path, 'backups'));
  late final repo = DesignRepository(db);
  late final backups = BackupService(repo, dir, clock: () => now);
  late final auto = AutoBackup(backups, clock: () => now);
  late final storage = AppStorage(repo, backups);

  static Future<Fixture> open() async => Fixture(
    await Directory.systemTemp.createTemp('pvc_auto'),
    AppDatabase(NativeDatabase.memory()),
    DateTime.utc(2026, 12, 1, 8),
  );

  List<String> names() => [
    if (dir.existsSync())
      for (final f in dir.listSync().whereType<File>()) p.basename(f.path),
  ]..sort();

  Future<void> close() async {
    await db.close();
    await root.delete(recursive: true);
  }
}

void main() {
  test('runs at most once per 24 h, and again after a clock change', () async {
    final f = await Fixture.open();
    final first = await f.auto.runIfDue();
    expect(first.file, isNotNull);
    expect(first.failure, isNull);
    expect(p.basename(first.file!.path), startsWith('auto-'));
    expect((await f.auto.state()).lastAutoAt, f.now);

    f.now = f.now.add(const Duration(hours: 23, minutes: 59));
    expect((await f.auto.runIfDue()).file, isNull, reason: 'not due yet');
    expect(f.names(), hasLength(1));

    f.now = DateTime.utc(2026, 12, 2, 8);
    expect((await f.auto.runIfDue()).file, isNotNull, reason: '24 h later');
    expect(f.names(), hasLength(2));

    // Device clock moved back before the last backup: due again.
    f.now = DateTime.utc(2026, 11, 20);
    expect((await f.auto.runIfDue()).file, isNotNull);

    // The automatic file is a normal, strictly parsed backup.
    final listed = await f.backups.list();
    expect(listed, hasLength(3));
    final doc =
        jsonDecode(await File(listed.first.path).readAsString())
            as Map<String, Object?>;
    expect(doc['version'], backupFormatVersion);
    // Device settings (PIN, unit, auto backup state) are never in a backup.
    expect(jsonEncode(doc), isNot(contains('lastAutoAt')));
    expect(await f.backups.restore(listed.first.path), 0);
    await f.close();
  });

  test('keeps the newest 14 automatic backups and every manual one', () async {
    final f = await Fixture.open();
    final manual = await f.backups.create();
    f.now = f.now.add(const Duration(minutes: 1));
    final safety = await f.backups.create(label: 'before-restore');
    final autoNames = <String>[];
    for (var day = 0; day < 17; day++) {
      f.now = DateTime.utc(2026, 12, 1, 9).add(Duration(days: day));
      final r = await f.auto.runIfDue();
      autoNames.add(p.basename(r.file!.path));
    }
    final names = f.names();
    expect(names, contains(p.basename(manual.path)));
    expect(names, contains(p.basename(safety.path)));
    final kept = names.where((n) => n.startsWith('auto-')).toList();
    expect(kept, hasLength(keepAutoBackups));
    expect(kept, autoNames.skip(3).toList()..sort(), reason: 'oldest go');
    expect(await f.auto.prune(), 0);
    await f.close();
  });

  test(
    'a failure is stored, reported once, and cleared by a success',
    () async {
      final f = await Fixture.open();
      // A FILE where the backups folder should be: every write fails.
      await File(f.dir.path).writeAsString('not a folder');
      final r1 = await f.auto.runIfDue();
      expect(r1.file, isNull);
      expect(r1.failure, contains('تعذّرت الكتابة في مجلد النسخ'));
      expect(r1.showFailure, isTrue);
      expect((await f.auto.state()).failure, r1.failure);
      expect((await f.auto.state()).lastAutoAt, isNull);

      // Not shown yet (app closed before the banner): reported again.
      expect((await f.auto.runIfDue()).showFailure, isTrue);
      await f.auto.markFailureShown();
      final r3 = await f.auto.runIfDue();
      expect(r3.failure, r1.failure, reason: 'still retried at each start');
      expect(r3.showFailure, isFalse, reason: 'banner only once');

      await File(f.dir.path).delete();
      f.now = f.now.add(const Duration(minutes: 5));
      final ok = await f.auto.runIfDue();
      expect(ok.file, isNotNull);
      final s = await f.auto.state();
      expect(s.failure, isNull);
      expect(s.lastAutoAt, f.now);
      await f.close();
    },
  );

  testWidgets('home opens without waiting; a failure shows once as a banner', (
    t,
  ) async {
    phone(t);
    final f = (await t.runAsync(Fixture.open))!;
    // Still running: the home screen is already usable.
    final pending = Completer<AutoBackupResult>();
    await t.pumpWidget(
      DiamondApp(storage: f.storage, autoBackup: pending.future),
    );
    await settle(t);
    expect(k('home-new-order'), findsOneWidget);
    expect(k('auto-backup-failed'), findsNothing);

    await t.runAsync(() => File(f.dir.path).writeAsString('x'));
    final failed = (await t.runAsync(f.auto.runIfDue))!;
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      DiamondApp(storage: f.storage, autoBackup: Future.value(failed)),
    );
    await settle(t);
    expect(
      inside('auto-backup-failed', 'لم تُنشأ النسخة الاحتياطية التلقائية'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull, reason: 'no overflow at 390 px');
    await tapK(t, 'auto-backup-dismiss');
    expect(k('auto-backup-failed'), findsNothing);

    // Next start, same failure: no banner; the settings still say it.
    final again = (await t.runAsync(f.auto.runIfDue))!;
    expect(again.showFailure, isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      DiamondApp(storage: f.storage, autoBackup: Future.value(again)),
    );
    await settle(t);
    expect(k('auto-backup-failed'), findsNothing);
    await tapK(t, 'home-settings');
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(inside('backup-failure', 'فشلت آخر نسخة تلقائية'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(f.close);
  });

  testWidgets('settings: last backup, folder, back up now, share', (t) async {
    final f = (await t.runAsync(Fixture.open))!;
    final shared = <(String, String)>[];
    Future<void> body(Size size) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              children: [
                BackupCard(
                  storage: f.storage,
                  share: (file, folder) async =>
                      shared.add((file.name, folder.path)),
                ),
              ],
            ),
          ),
        ),
      );
      await settle(t);
    }

    await body(const Size(390, 844));
    expect(inside('backup-last', 'لا توجد نسخة'), findsOneWidget);
    expect(inside('backup-last-auto', 'لم تُنشأ بعد'), findsOneWidget);
    expect(inside('backup-folder', f.dir.path), findsOneWidget);
    expect(
      t.widget<OutlinedButton>(k('backup-share')).onPressed,
      isNull,
      reason: 'nothing to share yet',
    );

    await t.runAsync(f.auto.runIfDue);
    f.now = f.now.add(const Duration(hours: 2));
    await t.runAsync(() async {
      await t.tap(k('backup-now'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await settle(t);
    expect(f.names().where((n) => n.startsWith('backup-')), hasLength(1));
    expect(inside('backup-last', 'آخر نسخة: 2026/12/01'), findsOneWidget);
    expect(inside('backup-last-auto', 'آخر نسخة تلقائية'), findsOneWidget);
    expect(t.takeException(), isNull, reason: 'no overflow at 390 px');

    await tapK(t, 'backup-share');
    expect(shared, hasLength(1));
    expect(shared.single.$1, startsWith('backup-'), reason: 'the newest');
    expect(shared.single.$2, f.dir.path);

    await body(const Size(1280, 800));
    expect(t.takeException(), isNull, reason: 'desktop width');

    await t.pumpWidget(const SizedBox());
    await t.runAsync(f.close);
  });

  testWidgets('settings page at 390 shows the backups card', (t) async {
    phone(t);
    final f = (await t.runAsync(Fixture.open))!;
    await t.pumpWidget(app(SettingsPage(storage: f.storage)));
    await settle(t);
    expect(find.byType(BackupCard), findsOneWidget);
    expect(k('backup-now'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(f.close);
  });
}
