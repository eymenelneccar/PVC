import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/csv.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/device_settings.dart';
import 'package:pvc_diamond/data/excel_export.dart';
import 'package:pvc_diamond/data/finance_repository.dart';
import 'package:pvc_diamond/data/order_control.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/stock_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/features/finance/export_page.dart';
import 'package:pvc_diamond/features/orders/order_page.dart';
import 'package:pvc_diamond/features/orders/orders_page.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'finance_test.dart' show fixedQuote, syp;
import 'orders_test.dart' show snapshot;
import 'orders_ui_test.dart' show k, tapK;
import 'stock_test.dart' show stockSettings, twoDesignPlans, white, sashWhite;
import 'windows_findings_ui_test.dart' show phone, settle;

/// TEST-ONLY fixture: «بيت المزة» with the two designs the cut plans of
/// [twoDesignPlans] are made for, 10 bars of F and S bought, a fixed quote
/// (price 1,000,000, cost 700,000), its cut confirmed, one receipt and one
/// expense. A second order «محل» has its own design and confirmed plan.
class Fixture {
  Fixture(this.db, this.order, this.other, this.job, this.otherJob);
  final AppDatabase db;
  final int order, other;
  final StoredCutJob job, otherJob;
}

Future<Fixture> fixture() async {
  final db = AppDatabase(NativeDatabase.memory());
  final production = ProductionRepository(db);
  await production.saveSettings(stockSettings());
  final designs = DesignRepository(db);
  final orders = OrderRepository(db);
  final c = await orders.createCustomer(name: 'أبو محمد');
  final o = await orders.createOrder(customerId: c, title: 'بيت المزة');
  final d1 = await designs.create('صالون', snapshot(1500, 1500));
  final d2 = await designs.create('غرفة', snapshot(1000, 1200));
  await orders.addDesign(o, d1);
  await orders.addDesign(o, d2);
  final other = await orders.createOrder(customerId: c, title: 'محل');
  final d3 = await designs.create('واجهة', snapshot(1500, 1500));
  await orders.addDesign(other, d3);

  await StockRepository(db).purchase(
    supplier: 'شركة الماس',
    number: 'F-1',
    date: DateTime(2026, 12, 1, 9),
    lines: [InvoiceLine('F', 'أبيض', 10), InvoiceLine('S', 'أبيض', 10)],
  );
  await fixedQuote(db, o);
  final finance = FinanceRepository(db);
  await finance.receive(
    o,
    amount: syp(400000),
    method: 'cash',
    date: DateTime(2026, 12, 2, 10),
  );
  await finance.addExpense(
    o,
    description: 'نقل',
    amount: syp(150000),
    date: DateTime(2026, 12, 3, 10),
  );
  var job = await production.ensureJob(
    jsonEncode({
      'format': 2,
      'design': d1,
      'additional': [d2],
    }),
    twoDesignPlans(const []),
  );
  job = await production.confirm(job);
  var otherJob = await production.ensureJob(
    jsonEncode({'format': 2, 'design': d3, 'additional': <int>[]}),
    twoDesignPlans(const []).where((p) => p.materialCode == 'F').toList(),
  );
  otherJob = await production.confirm(otherJob);
  return Fixture(db, o, other, job, otherJob);
}

int newBars(StoredCutJob job, String code) =>
    job.plans.where((p) => p.materialCode == code).single.newBars;

void main() {
  test(
    'planned vs actual matches the fixture order end to end; differences flagged',
    () async {
      final f = await fixture();
      final repo = OrderControlRepository(f.db);
      var c = await repo.load(f.order);
      expect(c.quoteTotal, syp(1000000));
      expect(c.plannedCost, syp(700000));
      expect(c.barsMissing, isNull);
      expect(c.notes, isEmpty);
      final frame = c.bars.singleWhere((b) => b.key == white);
      final sash = c.bars.singleWhere((b) => b.key == sashWhite);
      expect(frame.plannedBars, newBars(f.job, 'F'));
      expect(frame.plannedMm, newBars(f.job, 'F') * 6500);
      expect(frame.actualMm, frame.plannedMm, reason: 'the confirm deducted');
      expect(frame.actualBars, frame.plannedBars);
      expect(sash.actualMm, sash.plannedMm);
      expect(c.anyBarsOver, isFalse, reason: 'other order never counted');
      expect((c.expenses, c.paid), (syp(150000), syp(400000)));
      expect(c.expenseWarnPercent, isNull);
      expect(c.expenseLimit, isNull);
      expect(c.expenseLimitMissing, contains('لم تُحدَّد'));
      expect(c.expensesOver, isFalse, reason: 'empty X = no warning');

      // X = 10 %: 150,000 > 100,000 → warned. X = 20 % → not.
      await OrderControlSettings.save(f.db, '١٠');
      c = await repo.load(f.order);
      expect(c.expenseLimit, syp(100000));
      expect(c.expensesOver, isTrue);
      await OrderControlSettings.save(f.db, '20');
      expect((await repo.load(f.order)).expensesOver, isFalse);
      for (final bad in ['0', '1001', '5.5', 'abc', '-3']) {
        await expectLater(
          OrderControlSettings.save(f.db, bad),
          throwsA(isA<FormatException>()),
          reason: bad,
        );
      }

      // One more frame bar taken out for this job than the plan needs.
      final stock = StockRepository(f.db);
      await stock.append([
        StockMovement(
          id: 'extra-1',
          kind: StockMovementKind.consumption,
          key: white,
          unit: UsageUnit.metre,
          quantity: -6500,
          reference: 'cut-job:${f.job.id}',
          note: 'قص إضافي',
        ),
      ], DateTime(2026, 12, 4));
      c = await repo.load(f.order);
      final over = c.bars.singleWhere((b) => b.key == white);
      expect(over.overPlan, isTrue);
      expect(over.actualBars, over.plannedBars + 1);
      expect(c.bars.singleWhere((b) => b.key == sashWhite).overPlan, isFalse);
      await f.db.close();
    },
  );

  test('never guesses: missing data says غير متوفر with the reason', () async {
    final f = await fixture();
    final repo = OrderControlRepository(f.db);

    // «محل» has no quote and no agreed total.
    var c = await repo.load(f.other);
    expect(c.quoteTotal, isNull);
    expect(c.quoteMissing, 'لا يوجد عرض سعر لهذه الطلبية.');
    expect(c.plannedCost, isNull);
    expect(c.moneyMissing, contains('لا يوجد مبلغ متفق عليه'));
    expect(c.expenses, isNull);
    expect(c.bars.single.key, white, reason: 'its own plan only');

    // A plan shared with designs outside the order is left out, said so.
    final orders = OrderRepository(f.db);
    final extra = await DesignRepository(
      f.db,
    ).create('مطبخ', snapshot(1000, 1200));
    final lines = await orders.lines(f.other);
    final production = ProductionRepository(f.db);
    await production.ensureJob(
      jsonEncode({
        'format': 2,
        'design': lines.single.designId,
        'additional': [extra],
      }),
      twoDesignPlans(const []),
    );
    c = await repo.load(f.other);
    expect(c.notes.single, contains('من خارج الطلبية'));

    // Unconfirmed plans are named, not counted.
    await orders.addDesign(f.other, extra);
    c = await repo.load(f.other);
    expect(c.notes.single, contains('لم يُؤكَّد قصها'));

    // A confirmed plan with no ledger rows (confirmed before the ledger):
    // the deducted bars are unknown, never assumed equal to the plan.
    await f.db.customStatement(
      "DELETE FROM stock_movements WHERE json LIKE '%cut-job:${f.otherJob.id}\"%'",
    );
    c = await repo.load(f.other);
    expect(c.barsMissing, contains('أُكّدت قبل'));
    expect(c.bars.every((b) => b.actualMm == null && !b.overPlan), isTrue);

    // An order without designs.
    final empty = await orders.createOrder(
      customerId: (await orders.order(f.order)).customerId,
      title: 'فارغة',
    );
    expect((await repo.load(empty)).barsMissing, 'لا تصاميم في هذه الطلبية.');
    await f.db.close();
  });

  test(
    'the warning percentage is strict in backups and travels with them',
    () async {
      final f = await fixture();
      await OrderControlSettings.save(f.db, '15');
      final state = await ProductionRepository(f.db).exportState();
      final records = state['records']! as List;
      expect(
        records.cast<Map>().singleWhere(
          (r) => r['key'] == 'order_control',
        )['value'],
        {'version': 1, 'expenseWarnPercent': 15},
      );
      final copy = AppDatabase(NativeDatabase.memory());
      await ProductionRepository(
        copy,
      ).restoreState(jsonDecode(jsonEncode(state)) as Map<String, Object?>);
      expect((await OrderControlSettings.read(copy)).expenseWarnPercent, 15);
      for (final bad in <Object?>[
        {'version': 1, 'expenseWarnPercent': 0},
        {'version': 1, 'expenseWarnPercent': '15'},
        {'version': 2, 'expenseWarnPercent': 15},
        {'version': 1},
        {'version': 1, 'expenseWarnPercent': 15, 'x': 1},
      ]) {
        final broken = jsonDecode(jsonEncode(state)) as Map<String, Object?>;
        for (final r in broken['records']! as List) {
          if ((r as Map)['key'] == 'order_control') r['value'] = bad;
        }
        expect(
          () => ProductionRepository.validateState(broken),
          throwsA(isA<FormatException>()),
          reason: '$bad',
        );
      }
      await copy.close();
      await f.db.close();
    },
  );

  test(
    'CSV exports: BOM, Arabic columns, plain amounts, periods, no formulas',
    () async {
      final f = await fixture();
      final orders = OrderRepository(f.db);
      await orders.createCustomer(name: '=HYPERLINK("x")');
      final ex = ExcelExporter(f.db);

      final text = await ex.csv(ExportKind.orders);
      expect(text.startsWith('﻿'), isTrue, reason: 'Excel needs the BOM');
      expect(utf8.encode(text).take(3), [0xEF, 0xBB, 0xBF]);
      final rows = parseCsv(text).map((r) => r.cells).toList();
      expect(rows.first, orderColumns);
      final mezzeh = rows.singleWhere((r) => r[1] == 'بيت المزة');
      expect(mezzeh.sublist(5, 9), [
        'ليرة سورية',
        '1000000',
        '400000',
        '600000',
      ]);
      final shop = rows.singleWhere((r) => r[1] == 'محل');
      expect(shop.sublist(5, 9), ['', '', '', ''], reason: 'no agreed total');

      final debts = parseCsv(
        await ex.csv(ExportKind.debts),
      ).map((r) => r.cells);
      expect(debts.first, debtColumns);
      expect(debts.skip(1).single.sublist(0, 3), [
        'أبو محمد',
        'ليرة سورية',
        '600000',
      ]);

      final receipts = parseCsv(
        await ex.csv(
          ExportKind.receipts,
          from: DateTime(2026, 12, 2),
          to: DateTime(2026, 12, 2),
        ),
      ).map((r) => r.cells).toList();
      expect(receipts.first, receiptColumns);
      expect(receipts.length, 2);
      expect(receipts[1][2], 'قبض');
      expect(receipts[1][7], '400000');
      expect(
        parseCsv(
          await ex.csv(
            ExportKind.receipts,
            from: DateTime(2026, 12, 3),
            to: DateTime(2026, 12, 31),
          ),
        ).length,
        1,
        reason: 'outside the period: header only',
      );
      await expectLater(
        ex.csv(
          ExportKind.receipts,
          from: DateTime(2026, 12, 5),
          to: DateTime(2026, 12, 1),
        ),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        ex.csv(ExportKind.stockMovements),
        throwsA(isA<FormatException>()),
      );

      final balances = parseCsv(
        await ex.csv(ExportKind.stockBalances),
      ).map((r) => r.cells).toList();
      expect(balances.first, balanceColumns);
      final ledger = await StockRepository(f.db).ledger();
      final f1 = balances.singleWhere((r) => r[0] == 'F');
      expect(f1.sublist(1, 3), ['أبيض', 'م']);
      expect(f1[3], quantityCell(ledger.quantityOf(white), UsageUnit.metre));

      final moves = parseCsv(
        await ex.csv(
          ExportKind.stockMovements,
          from: DateTime(2026, 12, 1),
          to: DateTime(2026, 12, 1),
        ),
      ).map((r) => r.cells).toList();
      expect(moves.first, movementColumns);
      expect(moves.skip(1).map((r) => (r[1], r[2], r[5])), [
        ('شراء', 'F', '65'),
        ('شراء', 'S', '65'),
      ]);

      // Text typed by people never becomes a formula in Excel.
      expect(textCell('=1+2'), "'=1+2");
      expect(textCell('-x'), "'-x");
      expect(textCell('@SUM'), "'@SUM");
      expect(textCell('بيت'), 'بيت');
      expect(amountCell(Money(Currency.usd, -1250)), '-12.50');
      expect(quantityCell(2500, UsageUnit.metre), '2.5');
      await f.db.close();
    },
  );

  for (final (name, size) in [
    ('390', const Size(390, 844)),
    ('desktop', const Size(1280, 800)),
  ]) {
    testWidgets('order page section and export page at $name', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final f = (await t.runAsync(fixture))!;
      final repo = DesignRepository(f.db);
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_control'),
      ))!;
      final storage = AppStorage(
        repo,
        BackupService(repo, Directory('${dir.path}/backups')),
      );
      expect(
        storage.exportFolder.path.replaceAll(r'\', '/'),
        '${dir.path.replaceAll(r'\', '/')}/exports',
      );
      await t.runAsync(() async {
        await OwnerLock.of(f.db).setPin('2468');
        OwnerLock.of(f.db).lock();
        await OrderControlSettings.save(f.db, '10');
      });

      await t.pumpWidget(
        MaterialApp(
          home: OrderPage(storage: storage, orderId: f.order),
        ),
      );
      await settle(t);
      expect(k('order-control'), findsNothing, reason: 'locked by the PIN');
      await tapK(t, 'order-control-locked');
      await t.enterText(k('owner-pin'), '2468');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle(t);
      await tapK(t, 'order-control');
      expect(find.textContaining('يوجد فرق يحتاج انتباهك'), findsOneWidget);
      expect(k('control-expenses-over'), findsOneWidget);
      expect(
        find.descendant(
          of: k('control-planned-cost'),
          matching: find.textContaining('700,000'),
        ),
        findsOneWidget,
      );
      expect(k('control-bar-F-أبيض'), findsOneWidget);
      expect(t.takeException(), isNull, reason: 'no overflow');

      // Clearing X removes the warning.
      await t.enterText(k('control-percent'), '');
      await tapK(t, 'control-percent-save');
      expect(k('control-expenses-over'), findsNothing);
      expect(
        find.descendant(
          of: k('control-limit'),
          matching: find.textContaining('غير متوفر'),
        ),
        findsOneWidget,
      );

      // Export page from the orders menu (owner already unlocked).
      final shared = <String>[];
      await t.pumpWidget(
        MaterialApp(
          home: OrdersPage(
            storage: storage,
            shareExport: (file, _) async => shared.add(file.path),
          ),
        ),
      );
      await settle(t);
      OwnerLock.of(f.db).lock();
      await tapK(t, 'finance-menu');
      await tapK(t, 'open-export');
      expect(k('owner-pin'), findsOneWidget, reason: 'owner only');
      await t.enterText(k('owner-pin'), '2468');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle(t);
      await tapK(t, 'export-orders');
      expect(find.textContaining('orders-'), findsWidgets);
      final file = (await t.runAsync(() => storage.exportFolder.list().first))!;
      expect(shared, [file.path]);
      final bytes = (await t.runAsync(() => File(file.path).readAsBytes()))!;
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);

      await t.enterText(k('export-from'), '2026-12-02');
      await t.enterText(k('export-to'), '2026-12-02');
      await tapK(t, 'export-receipts');
      expect(
        find.textContaining('receipts-2026-12-02-to-2026-12-02.csv'),
        findsOneWidget,
      );
      await t.enterText(k('export-to'), 'أمس');
      await tapK(t, 'export-stockMovements');
      expect(find.textContaining('بالشكل 2026-12-31'), findsOneWidget);
      expect(t.takeException(), isNull, reason: 'no overflow');
      await t.runAsync(() => dir.delete(recursive: true));
      await t.runAsync(f.db.close);
    });
  }

  testWidgets('export page without a device folder saves nothing', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    await t.pumpWidget(MaterialApp(home: ExportPage(db: db)));
    await settle(t);
    await tapK(t, 'export-debts');
    expect(find.textContaining('نسخة الجهاز'), findsOneWidget);
    await t.runAsync(db.close);
  });
}
