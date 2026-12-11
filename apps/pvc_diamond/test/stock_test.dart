import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/finance_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/stock_repository.dart';
import 'package:pvc_diamond/data/workshop_settings.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'orders_test.dart' show snapshot;
import 'production_persistence_test.dart' show saw, source;

/// TEST-ONLY conversions: frame and sash bars of 6.5 m, handles by the box
/// of 10, glass sheets of 6 m².
WorkshopSettings stockSettings() => WorkshopSettings(
  saws: {CutMaterial.pvcProfile: saw()},
  conversions: {
    for (final (code, unit, usage, per) in [
      ('F', 'عمود', UsageUnit.metre, '6.5'),
      ('S', 'عمود', UsageUnit.metre, '6.5'),
      ('H', 'علبة', UsageUnit.piece, '10'),
      ('G', 'لوح', UsageUnit.squareMetre, '6'),
    ])
      code: UnitConversion(
        materialCode: code,
        purchaseUnitAr: unit,
        usageUnit: usage,
        usagePerPurchase: Rational.parse(per),
        provenance: source,
      ),
  },
);

final white = StockKey('F', 'أبيض');
final sashWhite = StockKey('S', 'أبيض');

/// Cutting plans of two real designs (1500×1500 and 1000×1200) of the
/// experimental test system, frame and sash profiles F and S.
List<CuttingPlan> twoDesignPlans(List<StockOffcut> offcuts) {
  const profiles = [
    MaterialProfile(
      id: 'pF',
      code: 'F',
      name: 'حلق',
      role: PieceRole.frame,
      stockLengthMm: 6500,
    ),
    MaterialProfile(
      id: 'pS',
      code: 'S',
      name: 'ضلفة',
      role: PieceRole.sash,
      stockLengthMm: 6500,
    ),
  ];
  final requests = <CutRequest>[];
  for (final (origin, s) in [
    ('صالون', snapshot(1500, 1500)),
    ('غرفة', snapshot(1000, 1200)),
  ]) {
    final calc = calculateGridWindow(s.design, s.system);
    requests.addAll(
      cutRequestsFor(
        calc,
        calculateMaterials(calc, profiles: profiles),
        origin: origin,
        colour: 'أبيض',
      ),
    );
  }
  final setup = CuttingSetup(barLengthMm: 6500, saw: saw());
  final (plans, missing) = planAll(
    requests,
    setups: {'F': setup, 'S': setup},
    offcuts: offcuts,
  );
  expect(missing, isEmpty);
  return plans;
}

Future<(AppDatabase, StockRepository, ProductionRepository)> setup() async {
  final db = AppDatabase(NativeDatabase.memory());
  final production = ProductionRepository(db);
  await production.saveSettings(stockSettings());
  return (db, StockRepository(db), production);
}

Future<int> balance(StockRepository repo, StockKey key) async =>
    (await repo.ledger()).quantityOf(key);

void main() {
  final day = DateTime(2026, 12, 3, 10);

  test(
    'purchase invoice increases the balance exactly; no conversion refused',
    () async {
      final (db, repo, _) = await setup();
      await repo.purchase(
        supplier: 'شركة الماس',
        number: 'F-101',
        date: day,
        lines: [
          InvoiceLine('F', 'أبيض', 20),
          InvoiceLine('H', '', 3),
          InvoiceLine('G', '', 2),
        ],
      );
      expect(await balance(repo, white), 130000, reason: '20 × 6.5 m in mm');
      expect(await balance(repo, StockKey('H')), 30);
      expect(await balance(repo, StockKey('G')), 12000000);
      final items = {for (final i in await repo.items()) i.balance.key: i};
      final f = items[white]!;
      expect(
        balanceText(f.balance.quantity, f.balance.unit, f.conversion),
        '20 عمود = 130 م',
      );
      expect(usageText(12000000, UsageUnit.squareMetre), '12 م²');
      expect(
        balanceText(130000 - 3500, UsageUnit.metre, f.conversion),
        '19 عمود + 3 م = 126.5 م',
      );

      await expectLater(
        repo.purchase(
          supplier: 'شركة',
          number: '2',
          date: day,
          lines: [InvoiceLine('F', 'أبيض', 1), InvoiceLine('X9', '', 4)],
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('لا يوجد تحويل وحدات للمادة X9'),
          ),
        ),
      );
      expect(await balance(repo, white), 130000, reason: 'nothing stored');
      expect((await repo.invoices()).length, 1);
      await db.close();
    },
  );

  test(
    'confirming a cut job of two designs deducts bars once; amendment reverses',
    () async {
      final (db, repo, production) = await setup();
      await repo.purchase(
        supplier: 'مورد',
        number: '1',
        date: day,
        lines: [InvoiceLine('F', 'أبيض', 10), InvoiceLine('S', 'أبيض', 10)],
      );
      await production.addOffcut(
        StockOffcut(
          id: 'old-1',
          materialCode: 'F',
          colour: 'أبيض',
          lengthMm: 1600,
        ),
        'باقٍ قديم',
      );
      final plans = twoDesignPlans(
        (await production.inventory()).map((e) => e.offcut).toList(),
      );
      final frame = plans.firstWhere((p) => p.materialCode == 'F');
      final sash = plans.firstWhere((p) => p.materialCode == 'S');
      expect(frame.offcutsUsed, 1, reason: 'the stored offcut is used');
      expect(
        frame.bars
            .map((b) => b.cuts.map((c) => c.origin))
            .expand((e) => e)
            .toSet(),
        {'صالون', 'غرفة'},
      );
      final kept = [
        for (final p in plans)
          for (final b in p.bars)
            if (b.remainderKind == RemainderKind.keptOffcut &&
                b.remainderMm > 0)
              b,
      ];
      expect(kept, isNotEmpty);

      var job = await production.ensureJob('order-7', plans);
      job = await production.confirm(job);
      expect(job.confirmed, isTrue);
      expect(await balance(repo, white), 65000 - frame.newBars * 6500);
      expect(await balance(repo, sashWhite), 65000 - sash.newBars * 6500);
      final inventory = await production.inventory(availableOnly: false);
      expect(
        inventory.singleWhere((o) => o.offcut.id == 'old-1').consumedBy,
        job.id,
      );
      expect(
        inventory.where((o) => o.offcut.id.startsWith('cut_${job.id}_')).length,
        kept.length,
      );
      final rowsAfterConfirm = (await repo.rows()).length;

      // Confirming again (twice from the UI, or after a restart) deducts nothing.
      await production.confirm(job);
      await production.confirm((await production.findJob('order-7'))!);
      expect((await repo.rows()).length, rowsAfterConfirm);
      expect(await balance(repo, white), 65000 - frame.newBars * 6500);

      // Amendment: reversed, never deleted.
      await expectLater(production.unconfirm(job, ' '), throwsFormatException);
      job = await production.unconfirm(job, 'تعديل المقاسات');
      expect(job.confirmed, isFalse);
      expect(job.checked, isEmpty);
      expect(await balance(repo, white), 65000);
      expect(await balance(repo, sashWhite), 65000);
      final rows = await repo.rows();
      expect(rows.length, rowsAfterConfirm + 2);
      expect(
        rows.where((r) => r.movement.kind == StockMovementKind.reversal).length,
        2,
      );
      final available = await production.inventory();
      expect(available.map((o) => o.offcut.id), ['old-1']);

      // Confirming again deducts once more, with new movement ids.
      await production.confirm(job);
      expect(await balance(repo, white), 65000 - frame.newBars * 6500);
      final history = await repo.history(white);
      expect(history.map((r) => r.movement.kind), [
        StockMovementKind.receipt,
        StockMovementKind.consumption,
        StockMovementKind.reversal,
        StockMovementKind.consumption,
      ]);
      await db.close();
    },
  );

  test(
    'unconfirm refused while another plan uses an offcut it produced',
    () async {
      final (db, repo, production) = await setup();
      final plans = twoDesignPlans(const []);
      var job = await production.ensureJob('a', plans);
      job = await production.confirm(job);
      final produced = (await production.inventory()).first.offcut;
      final next = planCutting(
        requests: [
          CutRequest(
            materialCode: produced.materialCode,
            colour: produced.colour,
            lengthMm: 200,
            quantity: 1,
            label: 'x',
            origin: 'b',
          ),
        ],
        setup: CuttingSetup(barLengthMm: 6500, saw: saw()),
        offcuts: [produced],
      );
      expect(next.offcutsUsed, 1);
      await production.ensureJob('b', [next]);
      await expectLater(
        production.unconfirm(job, 'خطأ'),
        throwsFormatException,
      );
      expect((await production.findJob('a'))!.confirmed, isTrue);
      expect(
        await balance(repo, white),
        isNegative,
        reason: 'no purchase recorded',
      );
      await db.close();
    },
  );

  test('stocktake records the difference; history shows it', () async {
    final (db, repo, _) = await setup();
    await repo.purchase(
      supplier: 'م',
      number: '1',
      date: day,
      lines: [InvoiceLine('H', '', 5)],
    );
    expect(await repo.stocktake(StockKey('H'), UsageUnit.piece, 50), isNull);
    final m = await repo.stocktake(
      StockKey('H'),
      UsageUnit.piece,
      47,
      date: day,
    );
    expect((m!.kind, m.quantity), (StockMovementKind.adjustment, -3));
    expect(await balance(repo, StockKey('H')), 47);
    final h = await repo.history(StockKey('H'));
    expect(h.map((r) => (r.movement.kind, r.movement.quantity)), [
      (StockMovementKind.receipt, 50),
      (StockMovementKind.adjustment, -3),
    ]);
    expect(h.last.movement.reference, 'stocktake');
    await expectLater(
      repo.stocktake(StockKey('H'), UsageUnit.metre, 1),
      throwsFormatException,
      reason: 'unit of the item is pieces',
    );
    await expectLater(
      repo.stocktake(StockKey('H'), UsageUnit.piece, -1),
      throwsFormatException,
    );
    await db.close();
  });

  test(
    'alerts: below minimum with a purchase suggestion, and negative',
    () async {
      final (db, repo, production) = await setup();
      await repo.purchase(
        supplier: 'م',
        number: '1',
        date: day,
        lines: [InvoiceLine('F', 'أبيض', 2)],
      );
      await repo.setMinimum(white, UsageUnit.metre, 30000); // 30 m
      await expectLater(
        repo.setMinimum(white, UsageUnit.piece, 3),
        throwsFormatException,
      );
      // Sash used without any purchase: negative.
      final job = await production.ensureJob('neg', twoDesignPlans(const []));
      await production.confirm(job);
      final alerts = await repo.alerts();
      final below = alerts.firstWhere(
        (a) => a.kind == StockAlertKind.belowMinimum && a.key == white,
      );
      // 30 m wanted; 13 m bought minus what the cut took.
      expect(below.messageAr, contains('تحت الحد الأدنى'));
      expect(
        below.messageAr,
        contains('اشترِ ${below.suggestedPurchase!.count} عمود'),
      );
      expect(
        alerts.any(
          (a) => a.kind == StockAlertKind.negative && a.key == sashWhite,
        ),
        isTrue,
      );
      final items = await repo.items();
      expect(
        items.firstWhere((i) => i.balance.key == white).belowMinimum,
        isTrue,
      );
      await repo.setMinimum(white, UsageUnit.metre, null);
      expect((await repo.minimums()), isEmpty);
      await db.close();
    },
  );

  test(
    'migration 6 to 7 keeps designs, cut jobs and offcuts; stock starts empty',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_stock_6to7');
      final file = File('${dir.path}/db.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      var production = ProductionRepository(db);
      await production.saveSettings(stockSettings());
      final design = await DesignRepository(
        db,
      ).create('محفوظ', snapshot(1500, 1500));
      final c = await OrderRepository(db).createCustomer(name: 'زبون');
      await OrderRepository(db).createOrder(customerId: c, title: 'طلبية');
      await production.addOffcut(
        StockOffcut(
          id: 'old-1',
          materialCode: 'F',
          colour: 'أبيض',
          lengthMm: 1600,
        ),
        'باقٍ قديم',
      );
      await production.ensureJob('kept', twoDesignPlans(const []));
      for (final t in [
        'stock_minimums',
        'stock_movements',
        'purchase_invoices',
        'order_expenses',
        'order_receipts',
        'order_agreed_totals',
      ]) {
        await db.customStatement('DROP TABLE $t');
      }
      await db.customStatement('PRAGMA user_version=6');
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      production = ProductionRepository(db);
      expect((await DesignRepository(db).load(design)).$1, 'محفوظ');
      expect((await OrderRepository(db).orders()).length, 1);
      expect((await production.inventory()).single.offcut.id, 'old-1');
      final job = (await production.findJob('kept'))!;
      final repo = StockRepository(db);
      expect(await repo.isEmpty(), isTrue);
      expect(await FinanceRepository(db).isEmpty(), isTrue);
      await repo.purchase(
        supplier: 'م',
        number: '1',
        date: day,
        lines: [InvoiceLine('F', 'أبيض', 4)],
      );
      await production.confirm(job);
      expect(await balance(repo, white), lessThan(26000));
      expect(
        (await db.customSelect('PRAGMA user_version').getSingle())
            .data
            .values
            .single,
        db.schemaVersion,
      );
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test(
    'backup v7 carries stock; corrupt stock refused, database untouched',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_stock_backup');
      final (db, repo, production) = await setup();
      await repo.purchase(
        supplier: 'مورد',
        number: '77',
        date: day,
        lines: [InvoiceLine('F', 'أبيض', 10), InvoiceLine('S', 'أبيض', 10)],
      );
      var job = await production.ensureJob('o', twoDesignPlans(const []));
      job = await production.confirm(job);
      await repo.stocktake(StockKey('H'), UsageUnit.piece, 12);
      await repo.setMinimum(white, UsageUnit.metre, 20000);
      final backups = BackupService(DesignRepository(db), dir);
      final file = await backups.create();
      final doc =
          jsonDecode(await File(file.path).readAsString())
              as Map<String, dynamic>;
      final before = jsonEncode(await repo.exportRows());

      await repo.stocktake(StockKey('H'), UsageUnit.piece, 3);
      await backups.restore(file.path);
      expect(jsonEncode(await repo.exportRows()), before);
      expect(await balance(repo, StockKey('H')), 12);

      Future<void> refused(void Function(Map<String, dynamic>) corrupt) async {
        final bad = jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;
        corrupt(bad);
        final f = File('${dir.path}/bad.json')
          ..writeAsStringSync(jsonEncode(bad));
        await expectLater(backups.restore(f.path), throwsFormatException);
        expect(
          jsonEncode(await repo.exportRows()),
          before,
          reason: 'untouched',
        );
      }

      List movements(Map<String, dynamic> d) => d['stock']['movements'] as List;
      Map movement(Map<String, dynamic> d, String kind) =>
          movements(
                d,
              ).firstWhere((m) => m['movement']['kind'] == kind)['movement']
              as Map;
      // A cut consumption that no longer matches the confirmed plan.
      await refused((d) => movement(d, 'consumption')['quantity'] = -1);
      // A purchase line of an invoice that is not in the file.
      await refused((d) => movement(d, 'receipt')['reference'] = 'invoice:404');
      // A repeated movement id.
      await refused(
        (d) => movements(d).add({...movements(d).last, 'seq': 999}),
      );
      // An unknown key.
      await refused((d) => movements(d).first['extra'] = 1);
      // The cut job reset to unconfirmed while its consumption stays.
      await refused((d) {
        final jobs = d['production']['jobs'] as List;
        jobs.single['confirmed'] = false;
        jobs.single['checked'] = [];
        for (final o in d['production']['offcuts'] as List) {
          o['consumedBy'] = null;
        }
        (d['production']['offcuts'] as List).removeWhere(
          (o) => (o['offcut']['id'] as String).startsWith('cut_'),
        );
      });
      // Missing stock section.
      await refused((d) => d.remove('stock'));

      // A version-6 file (no stock) is refused while stock rows exist.
      final old = {...doc, 'version': 6}
        ..remove('stock')
        ..remove('finance');
      final oldFile = File('${dir.path}/v6.json')
        ..writeAsStringSync(jsonEncode(old));
      await expectLater(backups.restore(oldFile.path), throwsFormatException);
      expect(jsonEncode(await repo.exportRows()), before);
      await db.close();
      await dir.delete(recursive: true);
    },
  );
}
