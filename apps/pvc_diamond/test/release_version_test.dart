import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pvc_diamond/app/app_version.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/features/settings/settings_page.dart';

import 'auto_backup_test.dart' show Fixture;
import 'finance_ui_test.dart' show app;
import 'orders_test.dart' show snapshot;
import 'orders_ui_test.dart' show k;
import 'windows_findings_ui_test.dart' show phone, settle;

void main() {
  test('parses the pubspec version line', () {
    final v = AppVersion.parse('name: x\nversion: 1.0.0+7\nenvironment:\n');
    expect(v.name, '1.0.0');
    expect(v.build, 7);
    expect(v.full, '1.0.0+7');
    expect(v.label, 'الإصدار 1.0.0 (بناء 7)');
    expect(AppVersion.parse('version: 2.3.4\n').full, '2.3.4+1');
    expect(
      () => AppVersion.parse('name: x\n'),
      throwsA(isA<FormatException>()),
    );
  });

  test('the bundled pubspec is the one source of the version', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final file = AppVersion.parse(await File('pubspec.yaml').readAsString());
    final bundled = await AppVersion.load(rootBundle);
    expect(bundled.full, file.full);
    expect(file.name, '1.0.0', reason: 'release 1.0');
  });

  test('backups carry the app version and still restore', () async {
    final dir = await Directory.systemTemp.createTemp('pvc_version');
    final db = AppDatabase(NativeDatabase(File(p.join(dir.path, 'db'))));
    final repo = DesignRepository(db);
    await repo.create('بند', snapshot(1500, 1500));
    final backups = BackupService(
      repo,
      Directory(p.join(dir.path, 'backups')),
      appVersion: '1.0.0+3',
    );
    final f = await backups.create();
    final doc = jsonDecode(await File(f.path).readAsString()) as Map;
    expect(doc['appVersion'], '1.0.0+3');
    expect(doc['version'], backupFormatVersion, reason: 'format unchanged');
    expect(await backups.restore(f.path), 1);
    await db.close();
    await dir.delete(recursive: true);
  });

  testWidgets('settings show «الإصدار … (بناء …)» at 390 px', (t) async {
    phone(t);
    final f = (await t.runAsync(Fixture.open))!;
    final expected = AppVersion.parse(
      (await t.runAsync(() => File('pubspec.yaml').readAsString()))!,
    );
    await t.pumpWidget(app(SettingsPage(storage: f.storage)));
    await settle(t);
    await t.scrollUntilVisible(
      k('settings-version'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await settle(t);
    expect(
      find.descendant(
        of: k('settings-version'),
        matching: find.text(expected.label),
      ),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(f.close);
  });
}
