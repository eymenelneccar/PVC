import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/workshop_settings.dart';

const source = Provenance(
  source: 'Workshop fixture',
  evidence: EvidenceLevel.assumption,
);
SawSettings saw({int trim = 0}) => SawSettings(
  trimStartMm: trim,
  id: 'saw',
  nameAr: 'Test saw',
  material: CutMaterial.pvcProfile,
  kerfMicrometres: 3200,
  allowedAngles: {45, 90},
  defaultBarLengthMm: 6500,
  minReusableOffcutMm: 100,
  provenance: source,
);
WorkshopSettings settings() => WorkshopSettings(
  saws: {CutMaterial.pvcProfile: saw()},
  conversions: {
    'F': UnitConversion(
      materialCode: 'F',
      purchaseUnitAr: 'bar',
      usageUnit: UsageUnit.metre,
      usagePerPurchase: Rational.parse('6.5'),
      provenance: source,
    ),
  },
);
CuttingPlan plan() => planCutting(
  requests: [
    CutRequest(
      materialCode: 'F',
      lengthMm: 300,
      quantity: 2,
      label: 'Frame',
      origin: 'order1',
    ),
  ],
  setup: CuttingSetup(barLengthMm: 6500, saw: saw()),
  offcuts: [
    StockOffcut(id: 'source-offcut', materialCode: 'F', lengthMm: 1000),
  ],
);
DesignSnapshot snapshot() => DesignSnapshot.calculate(
  GridWindowDesign.single(
    WindowDesign(
      widthMm: 600,
      heightMm: 600,
      quantity: 1,
      opening: OpeningMode.hingedRight,
      system: experimentalAtlantik750.reference,
    ),
  ),
  experimentalAtlantik750,
);
void main() {
  test('cut angles roundtrip, unknown legacy angles and validation', () {
    final p = planCutting(
      requests: [
        CutRequest(
          materialCode: 'F',
          lengthMm: 300,
          quantity: 2,
          label: 'Angles',
          startAngleDegrees: 45,
          endAngleDegrees: 90,
        ),
      ],
      setup: CuttingSetup(barLengthMm: 6500, saw: saw()),
    );
    final j = planJson(p);
    final restored = plansFromJson([j]).single;
    expect(restored.bars.single.cuts.first.startAngleDegrees, 45);
    expect(restored.bars.single.cuts.first.endAngleDegrees, 90);
    expect(restored.angleSettings, p.angleSettings);
    final cuts = ((j['bars'] as List).single as Map)['cuts'] as List;
    for (final c in cuts.cast<Map>()) {
      c.remove('startAngleDegrees');
      c.remove('endAngleDegrees');
    }
    expect(
      plansFromJson([j]).single.bars.single.cuts.first.startAngleDegrees,
      isNull,
    );
    (cuts.first as Map)['startAngleDegrees'] = 181;
    expect(() => plansFromJson([j]), throwsFormatException);
    (cuts.first as Map)['startAngleDegrees'] = 135;
    expect(
      plansFromJson([j]).single.bars.single.cuts.first.startAngleDegrees,
      135,
    );
    (cuts.first as Map)['startAngleDegrees'] = '45';
    expect(() => plansFromJson([j]), throwsFormatException);
  });

  test(
    'glass specification and supplier minimum survive restart and backup',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_glass');
      final file = File('${dir.path}/database.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      var r = ProductionRepository(db);
      final id = await DesignRepository(db).create('Glass order', snapshot());
      await r.saveGlassSpec(id, '4-16-4 شفاف');
      await r.saveSettings(
        WorkshopSettings(
          minimumGlassAreaMm2: 500000,
          minimumGlassAreaSource: 'قائمة المصنع',
        ),
      );
      await db.close();
      db = AppDatabase(NativeDatabase(file));
      r = ProductionRepository(db);
      expect(await r.glassSpec(id), '4-16-4 شفاف');
      expect((await r.settings()).minimumGlassAreaMm2, 500000);
      final backup = BackupService(DesignRepository(db), dir);
      final saved = await backup.create();
      await r.saveGlassSpec(id, 'Changed');
      await r.saveSettings(WorkshopSettings());
      await backup.restore(saved.path);
      expect(await r.glassSpec(id), '4-16-4 شفاف');
      expect((await r.settings()).minimumGlassAreaSource, 'قائمة المصنع');
      expect(await r.glassSpec(999), '');
      expect(
        WorkshopSettings.fromJson({
          'version': 1,
          'saws': [],
          'conversions': [],
        }).minimumGlassAreaMm2,
        isNull,
      );
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test('trimmed new bar saves confirms reopens and restores backup', () async {
    final dir = await Directory.systemTemp.createTemp('pvc_trim');
    final file = File('${dir.path}/database.sqlite');
    var db = AppDatabase(NativeDatabase(file));
    var r = ProductionRepository(db);
    final p = planCutting(
      requests: [
        CutRequest(
          materialCode: 'F',
          lengthMm: 300,
          quantity: 2,
          label: 'Frame',
          origin: 'trim-order',
          startAngleDegrees: 45,
          endAngleDegrees: 90,
        ),
      ],
      setup: CuttingSetup(barLengthMm: 6500, saw: saw(trim: 10)),
    );
    final bar = p.bars.single;
    expect(bar.trimMm, 10);
    expect(bar.cuts.first.startMicrometres, 0);
    expect(bar.cuts[1].startMicrometres, 303200);
    expect(bar.remainderMicrometres, 5883600);
    var job = await r.ensureJob('trim-order', [p]);
    job = await r.mark(job, cutMark(p, bar, bar.cuts.first), true);
    await db.close();
    db = AppDatabase(NativeDatabase(file));
    r = ProductionRepository(db);
    job = (await r.findJob('trim-order'))!;
    expect(job.checked.length, 1);
    expect(job.plans.single.bars.single.trimMm, 10);
    expect(job.plans.single.bars.single.cuts.first.startAngleDegrees, 45);
    expect(job.plans.single.bars.single.cuts.first.endAngleDegrees, 90);
    await r.confirm(job);
    expect((await r.inventory()).single.offcut.lengthMm, 5883);
    final before = jsonEncode(await r.exportState());
    final backups = BackupService(DesignRepository(db), dir);
    final backup = await backups.create();
    await backups.restore(backup.path);
    expect(jsonEncode(await r.exportState()), before);
    await db.close();
    db = AppDatabase(NativeDatabase(file));
    r = ProductionRepository(db);
    job = (await r.findJob('trim-order'))!;
    expect(job.confirmed, isTrue);
    await r.confirm(job);
    expect(jsonEncode(await r.exportState()), before);
    final stock = (await r.inventory()).single.offcut;
    final next = planCutting(
      requests: [
        CutRequest(
          materialCode: 'F',
          lengthMm: 500,
          quantity: 2,
          label: 'Next order',
          origin: 'next-order',
        ),
      ],
      setup: CuttingSetup(barLengthMm: 6500, saw: saw(trim: 10)),
      offcuts: [stock],
    );
    expect(next.bars.single.source, BarSource.offcut);
    expect(next.bars.single.offcutId, stock.id);
    expect(next.bars.single.trimMm, 0);
    expect(next.bars.single.cuts.first.startMicrometres, 0);
    final nextJob = await r.ensureJob('next-order', [next]);
    await r.confirm(nextJob);
    expect((await r.inventory()).any((i) => i.offcut.id == stock.id), isFalse);
    expect(
      (await r.inventory(
        availableOnly: false,
      )).singleWhere((i) => i.offcut.id == stock.id).consumedBy,
      nextJob.id,
    );
    await db.close();
    await dir.delete(recursive: true);
  });

  test('trim reduces valid placement and remainder bounds', () {
    final p = planCutting(
      requests: [
        CutRequest(
          materialCode: 'F',
          lengthMm: 300,
          quantity: 1,
          label: 'Frame',
          origin: 'trim-order',
        ),
      ],
      setup: CuttingSetup(barLengthMm: 6500, saw: saw(trim: 10)),
    );
    final json = planJson(p);
    final bar = (json['bars'] as List).single as Map;
    final cut = (bar['cuts'] as List).single as Map;
    cut['startMicrometres'] = 10001;
    expect(() => plansFromJson([json]), throwsFormatException);
    bar['remainderMicrometres'] = 6490001;
    expect(() => plansFromJson([json]), throwsFormatException);
    expect(plansFromJson([planJson(plan())]).single.bars.single.trimMm, 0);
  });

  test(
    'confirmed stock and checked cuts restore without duplicating remnants',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_confirm_backup');
      final db = AppDatabase(NativeDatabase.memory());
      final r = ProductionRepository(db);
      final backups = BackupService(DesignRepository(db), dir);
      await r.addOffcut(
        StockOffcut(id: 'source-offcut', materialCode: 'F', lengthMm: 1000),
        'source',
      );
      final job = await r.ensureJob('confirmed', [plan()]);
      await r.confirm(job);
      final before = jsonEncode(await r.exportState());
      final file = await backups.create();
      await r.saveSettings(settings());
      await backups.restore(file.path);
      expect(jsonEncode(await r.exportState()), before);
      await r.confirm((await r.findJob('confirmed'))!);
      expect(jsonEncode(await r.exportState()), before);
      final state = await r.exportState();
      (state['offcuts'] as List).removeWhere(
        (entry) => (entry as Map)['consumedBy'] == null,
      );
      expect(
        () => ProductionRepository.validateState(state),
        throwsFormatException,
      );
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test(
    'legacy workshop JSON imports once without deleting the original',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_legacy');
      final file = File('${dir.path}/settings.json');
      await file.writeAsString(jsonEncode(settings().toJson()));
      final db = AppDatabase(NativeDatabase.memory());
      final r = ProductionRepository(db);
      await r.importLegacySettings(legacyFile: file);
      expect((await r.settings()).conversions.length, 1);
      await r.saveSettings(WorkshopSettings());
      await r.importLegacySettings(legacyFile: file);
      expect((await r.settings()).conversions, isEmpty);
      expect(await file.exists(), isTrue);
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test(
    'settings stock marks and preference survive real SQLite close/reopen',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_reopen');
      final file = File('${dir.path}/database.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      var r = ProductionRepository(db);
      await r.saveSettings(settings());
      await r.chooseSystem(experimentalAtlantik750);
      await r.addOffcut(
        StockOffcut(id: 'source-offcut', materialCode: 'F', lengthMm: 1000),
        'Source label',
      );
      var job = await r.ensureJob('order1', [plan()]);
      final p = job.plans.single;
      final b = p.bars.single;
      job = await r.mark(job, cutMark(p, b, b.cuts.first), true);
      expect((await r.inventory()).length, 1);
      expect(job.confirmed, isFalse);
      await db.close();
      db = AppDatabase(NativeDatabase(file));
      r = ProductionRepository(db);
      expect(
        (await r.settings()).saws[CutMaterial.pvcProfile]!.kerfMicrometres,
        3200,
      );
      expect(
        (await r.preferredSystem())!.reference.id,
        experimentalAtlantik750.reference.id,
      );
      expect((await r.inventory()).single.source, 'Source label');
      job = (await r.findJob('order1'))!;
      expect(job.checked.length, 1);
      expect((await r.inventory()).single.offcut.id, 'source-offcut');
      final confirmed = await r.confirm(job);
      expect(confirmed.confirmed, isTrue);
      expect(
        (await r.inventory()).single.offcut.lengthMm,
        plan().bars.single.remainderMm,
      );
      final count = (await r.inventory(availableOnly: false)).length;
      await r.confirm(confirmed);
      expect((await r.inventory(availableOnly: false)).length, count);
      await db.close();
      await dir.delete(recursive: true);
    },
  );
  test(
    'backup restores settings offcuts checks preference IDs; old backups preserve state',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_backup');
      final db = AppDatabase(NativeDatabase.memory());
      final r = ProductionRepository(db);
      final designs = DesignRepository(db);
      final backups = BackupService(designs, dir);
      final designId = await designs.create('Order', snapshot());
      await r.saveSettings(settings());
      await r.chooseSystem(experimentalAtlantik750);
      await r.addOffcut(
        StockOffcut(id: 'source-offcut', materialCode: 'F', lengthMm: 1000),
        'source',
      );
      var job = await r.ensureJob('order1', [plan()]);
      final p = job.plans.single;
      final b = p.bars.single;
      job = await r.mark(job, cutMark(p, b, b.cuts.first), true);
      final f = await backups.create();
      final before = jsonEncode(await r.exportState());
      await r.confirm(job);
      await r.saveSettings(WorkshopSettings());
      await designs.delete(designId);
      await backups.restore(f.path);
      expect(jsonEncode(await r.exportState()), before);
      expect((await designs.load(designId)).$1, 'Order');
      final doc =
          jsonDecode(await File(f.path).readAsString()) as Map<String, Object?>;
      doc['version'] = 2;
      doc.remove('production');
      await File(f.path).writeAsString(jsonEncode(doc));
      await backups.restore(f.path);
      expect(jsonEncode(await r.exportState()), before);
      doc['version'] = 1;
      doc.remove('catalogue');
      await File(f.path).writeAsString(jsonEncode(doc));
      await backups.restore(f.path);
      expect(jsonEncode(await r.exportState()), before);
      await db.close();
      await dir.delete(recursive: true);
    },
  );
  test('invalid restored state leaves current data untouched', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final r = ProductionRepository(db);
    await r.saveSettings(settings());
    final state = await r.exportState();
    final before = jsonEncode(state);
    (state['records'] as List).add({
      'key': 'settings',
      'value': settings().toJson(),
    });
    await expectLater(r.restoreState(state), throwsFormatException);
    expect(jsonEncode(await r.exportState()), before);
    await db.close();
  });
  test('concurrent plans cannot consume one offcut twice', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final r = ProductionRepository(db);
    await r.addOffcut(
      StockOffcut(id: 'source-offcut', materialCode: 'F', lengthMm: 1000),
      'source',
    );
    final a = await r.ensureJob('a', [plan()]);
    final b = await r.ensureJob('b', [plan()]);
    await r.confirm(a);
    final before = jsonEncode(await r.exportState());
    await expectLater(r.confirm(b), throwsStateError);
    expect(jsonEncode(await r.exportState()), before);
    await db.close();
  });
  for (final from in [1, 2]) {
    test('schema $from to 3 preserves saved designs', () async {
      final dir = await Directory.systemTemp.createTemp('pvc_migrate');
      final file = File('${dir.path}/db.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      final id = await DesignRepository(db).create('kept', snapshot());
      for (final table in ['workshop_records', 'stock_offcuts', 'cut_jobs']) {
        await db.customStatement('DROP TABLE $table');
      }
      if (from == 1) await db.customStatement('DROP TABLE workshop_catalogue');
      await db.customStatement('DROP TABLE IF EXISTS saved_quotes');
      await db.customStatement('PRAGMA user_version=$from');
      await db.close();
      db = AppDatabase(NativeDatabase(file));
      expect((await DesignRepository(db).load(id)).$1, 'kept');
      await ProductionRepository(db).saveSettings(settings());
      expect((await ProductionRepository(db).settings()).conversions.length, 1);
      await db.close();
      await dir.delete(recursive: true);
    });
  }
}
