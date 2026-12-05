import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_engine/pvc_engine.dart';

GridWindowDesign _design(int width, {OpeningMode right = OpeningMode.tilt}) =>
    GridWindowDesign(
      widthMm: width,
      heightMm: 1500,
      quantity: 2,
      system: experimentalAtlantik750.reference,
      columns: [
        GridColumn(
          widthMm: 750,
          rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedLeft)],
        ),
        GridColumn(
          widthMm: width - 750,
          rows: [GridRow(heightMm: 1500, opening: right)],
        ),
      ],
    );

DesignSnapshot _snap(int width) =>
    DesignSnapshot.calculate(_design(width), experimentalAtlantik750);

void main() {
  late AppDatabase db;
  late DesignRepository repo;
  var tick = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    tick = 0;
    repo = DesignRepository(
      db,
      clock: () => DateTime.utc(2026, 12, 5, 10, 0, tick++),
    );
  });
  tearDown(() => db.close());

  group('DesignRepository', () {
    test('create, list, load round trip keeps the exact snapshot', () async {
      final snap = _snap(1500);
      final id = await repo.create('  مطبخ أبو أحمد  ', snap);
      final list = await repo.list();
      expect(list.single.title, 'مطبخ أبو أحمد');
      expect(list.single.widthMm, 1500);
      expect(list.single.hasResult, isTrue);
      final (title, loaded) = await repo.load(id);
      expect(title, 'مطبخ أبو أحمد');
      expect(DesignRepository.encode(loaded), DesignRepository.encode(snap));
      expect(loaded.result!.pieces, isNotEmpty);
    });

    test('design without a result can still be saved', () async {
      final fixed = DesignSnapshot(
        design: _design(1500, right: OpeningMode.fixed),
        system: experimentalAtlantik750,
      );
      final id = await repo.create('ثابت', fixed);
      expect((await repo.list()).single.hasResult, isFalse);
      expect((await repo.load(id)).$2.result, isNull);
    });

    test('update, rename, ordering and delete', () async {
      final a = await repo.create('أ', _snap(1500));
      final b = await repo.create('ب', _snap(1600));
      expect((await repo.list()).map((s) => s.id), [b, a]);
      await repo.update(a, 'أ٢', _snap(1700));
      expect((await repo.list()).first.id, a);
      expect((await repo.load(a)).$2.design.widthMm, 1700);
      await repo.rename(b, 'بيت');
      expect((await repo.list()).first.title, 'بيت');
      await repo.delete(a);
      expect((await repo.list()).map((s) => s.id), [b]);
      expect(() => repo.update(a, 'x', _snap(1500)), throwsStateError);
      expect(() => repo.load(a), throwsStateError);
    });

    test('empty titles are refused', () {
      expect(() => repo.create('   ', _snap(1500)), throwsArgumentError);
    });

    test('a tampered row is rejected on load, not silently repaired', () async {
      final id = await repo.create('x', _snap(1500));
      await db.customStatement(
        "UPDATE saved_designs SET snapshot_json = "
        "replace(snapshot_json, '\"widthMm\":1500', '\"widthMm\":1499') "
        'WHERE id = $id',
      );
      expect(() => repo.load(id), throwsFormatException);
    });
  });

  group('BackupService', () {
    late Directory dir;
    late BackupService backups;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('pvc_backup_test');
      backups = BackupService(
        repo,
        dir,
        clock: () => DateTime.utc(2026, 12, 5, 11, 0, tick++),
      );
    });
    tearDown(() => dir.delete(recursive: true));

    test(
      'backup restores catalogue atomically and legacy backup preserves it',
      () async {
        final catalogueRepo = CatalogueRepository(db);
        final c = WorkshopCatalogue(
          companies: [CatalogueCompany(id: 'a', name: 'A')],
          systems: [],
          profiles: [],
        );
        await catalogueRepo.save(c);
        final backup = await backups.create();
        await catalogueRepo.save(
          WorkshopCatalogue(companies: [], systems: [], profiles: []),
        );
        await backups.restore(backup.path);
        expect((await catalogueRepo.load()).companies.single.name, 'A');
        final doc =
            jsonDecode(File(backup.path).readAsStringSync())
                as Map<String, Object?>;
        doc['version'] = 1;
        doc.remove('catalogue');
        File(backup.path).writeAsStringSync(jsonEncode(doc));
        await backups.restore(backup.path);
        expect((await catalogueRepo.load()).companies.single.name, 'A');
      },
    );
    test('backup then restore brings the designs back exactly', () async {
      await repo.create('أ', _snap(1500));
      await repo.create('ب', _snap(1600));
      final before = [
        for (final s in await repo.list())
          DesignRepository.encode((await repo.load(s.id)).$2),
      ];
      final file = await backups.create();
      expect(file.designCount, 2);
      expect(File('${file.path}.tmp').existsSync(), isFalse);

      for (final s in await repo.list()) {
        await repo.delete(s.id);
      }
      await repo.create('غريب', _snap(1800));

      expect(await backups.restore(file.path), 2);
      final after = [
        for (final s in await repo.list())
          DesignRepository.encode((await repo.load(s.id)).$2),
      ];
      expect(after, before);
      expect((await repo.list()).map((s) => s.title).toSet(), {'أ', 'ب'});
    });

    test('restore takes a safety backup of the current data first', () async {
      await repo.create('أ', _snap(1500));
      final file = await backups.create();
      await repo.create('جديد', _snap(1600));
      await backups.restore(file.path);
      final names = (await backups.list()).map((b) => b.name);
      expect(names.where((n) => n.startsWith('before-restore')), hasLength(1));
      final safety = (await backups.list()).firstWhere(
        (b) => b.name.startsWith('before-restore'),
      );
      expect(safety.designCount, 2);
    });

    test('a corrupt backup leaves the database untouched', () async {
      await repo.create('أ', _snap(1500));
      final file = await backups.create();
      final doc =
          jsonDecode(File(file.path).readAsStringSync())
              as Map<String, Object?>;
      final designs = doc['designs']! as List<Object?>;
      final snap = (designs.first! as Map)['snapshot']! as Map;
      ((snap['design']! as Map))['widthMm'] = 1;
      File(file.path).writeAsStringSync(jsonEncode(doc));

      await repo.create('ب', _snap(1600));
      await expectLater(backups.restore(file.path), throwsFormatException);
      expect((await repo.list()).map((s) => s.title).toSet(), {'أ', 'ب'});
    });

    test('foreign or newer files are refused', () async {
      final f = File('${dir.path}/other.json')
        ..writeAsStringSync('{"format":"something","version":1}');
      await expectLater(backups.restore(f.path), throwsFormatException);
      f.writeAsStringSync(
        '{"format":"$backupFormat","version":${backupFormatVersion + 1}}',
      );
      await expectLater(backups.restore(f.path), throwsFormatException);
      expect(await backups.list(), isEmpty);
    });
  });
}
