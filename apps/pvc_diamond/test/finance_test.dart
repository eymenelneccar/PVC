import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/finance_repository.dart';
import 'package:pvc_diamond/data/order_quote_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'orders_test.dart' show snapshot, pricing;

Money syp(int v) => Money(Currency.syp, v);
Money usd(int cents) => Money(Currency.usd, cents);

/// TEST-ONLY data: an order with one saved design and a customer.
Future<(AppDatabase, FinanceRepository, int, int)> setup({
  String customer = 'أبو محمد',
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  final design = await DesignRepository(
    db,
  ).create('شباك', snapshot(1500, 1500));
  final orders = OrderRepository(db);
  final c = await orders.createCustomer(name: customer);
  final o = await orders.createOrder(customerId: c, title: 'بيت المزة');
  await orders.addDesign(o, design);
  return (db, FinanceRepository(db), o, c);
}

/// Issues a TEST-ONLY fixed-price quote (one item, price and cost given).
Future<IssuedOrderQuote> fixedQuote(
  AppDatabase db,
  int orderId, {
  String price = '1000000',
  String cost = '700000',
  String currency = 'syp',
}) => OrderQuoteRepository(db).issue(
  orderId,
  OrderQuoteInput(
    fields: {
      ...pricing(),
      'method': 'fixed',
      'currency': currency,
      'priceCurrency': currency,
      'costCurrency': currency,
    },
    items: [
      OrderQuoteItem(
        title: 'شباك',
        location: '',
        design: snapshot(1500, 1500),
        fixedPrice: price,
        cost: cost,
      ),
    ],
    extras: const [],
  ),
);

void main() {
  final day1 = DateTime(2026, 12, 1, 10);
  final day2 = DateTime(2026, 12, 2, 10);

  test(
    'SYP order: one SYP receipt and one USD receipt at a stored rate',
    () async {
      final (db, repo, o, _) = await setup();
      await expectLater(
        repo.receive(o, amount: syp(1000), method: 'cash', date: day1),
        throwsFormatException,
        reason: 'no agreed total yet',
      );
      await repo.setManualTotal(o, syp(10000000));
      await repo.receive(o, amount: syp(2000000), method: 'cash', date: day1);
      await expectLater(
        repo.receive(o, amount: usd(10000), method: 'cash', date: day1),
        throwsFormatException,
        reason: 'a dollar receipt on a lira order needs the rate',
      );
      final id = await repo.receive(
        o,
        amount: usd(10000), // 100 $
        method: 'transfer',
        date: day2,
        rateMilli: 13000000, // 13,000 ل.س per $
      );
      var f = await repo.orderFinance(o);
      expect(f.agreed!.amount, syp(10000000));
      expect(f.agreed!.fromQuote, isFalse);
      expect(f.paid, syp(3300000));
      expect(f.remaining, syp(6700000));
      final usdRow = f.receipts.singleWhere((r) => r.row.id == id);
      expect((usdRow.amount, usdRow.applied), (usd(10000), syp(1300000)));
      expect(usdRow.row.rateMilli, 13000000);
      expect(f.receipts.map((r) => r.row.serial), [1, 2]);

      // A later quote in the same currency becomes the agreed total; the
      // receipts keep their stored conversion.
      await fixedQuote(db, o, price: '9000000');
      f = await repo.orderFinance(o);
      expect((f.agreed!.fromQuote, f.remaining), (true, syp(5700000)));
      await expectLater(
        repo.setManualTotal(o, syp(1)),
        throwsFormatException,
        reason: 'the quote is the agreed total',
      );
      await expectLater(
        fixedQuote(db, o, price: '700', cost: '500', currency: 'usd'),
        throwsFormatException,
        reason: 'receipts were converted to liras',
      );
      await db.close();
    },
  );

  test(
    'reversal restores the remaining amount; a second one is refused',
    () async {
      final (db, repo, o, _) = await setup();
      await repo.setManualTotal(o, syp(500000));
      final id = await repo.receive(
        o,
        amount: syp(200000),
        method: 'cash',
        date: day1,
      );
      expect((await repo.orderFinance(o)).remaining, syp(300000));
      await expectLater(
        repo.reverseReceipt(id, reason: '  '),
        throwsFormatException,
        reason: 'a reason is required',
      );
      final rev = await repo.reverseReceipt(
        id,
        reason: 'مبلغ خاطئ',
        date: day2,
      );
      final f = await repo.orderFinance(o);
      expect(f.remaining, syp(500000));
      expect(f.receipts.single.reversed, isTrue);
      expect(f.receipts.single.reversal!.note, 'مبلغ خاطئ');
      await expectLater(
        repo.reverseReceipt(id, reason: 'مرة ثانية'),
        throwsFormatException,
      );
      await expectLater(
        repo.reverseReceipt(rev, reason: 'عكس العكس'),
        throwsFormatException,
      );
      // Rows are never deleted: the receipt and its reversal both stay.
      expect((await db.select(db.orderReceipts).get()).length, 2);
      await db.close();
    },
  );

  test(
    'returned cheque makes the amount unpaid again; cashed one enters the cashbox',
    () async {
      final (db, _, o, _) = await setup();
      var now = DateTime(2026, 12, 5, 9);
      final repo = FinanceRepository(db, clock: () => now);
      await repo.setManualTotal(o, syp(3000000));
      await expectLater(
        repo.receive(o, amount: syp(1), method: 'cheque', date: day1),
        throwsFormatException,
        reason: 'a cheque needs number, bank and due date',
      );
      final a = await repo.receive(
        o,
        amount: syp(1000000),
        method: 'cheque',
        date: day1,
        chequeNumber: '771',
        chequeBank: 'بنك سورية والخليج',
        chequeDue: DateTime(2027, 1, 15),
      );
      final b = await repo.receive(
        o,
        amount: syp(500000),
        method: 'cheque',
        date: day1,
        chequeNumber: '772',
        chequeBank: 'البنك التجاري',
        chequeDue: DateTime(2026, 12, 20),
      );
      expect((await repo.orderFinance(o)).remaining, syp(1500000));
      expect(
        (await repo.pendingCheques()).map((c) => c.row.chequeNumber),
        ['772', '771'],
        reason: 'sorted by due date',
      );
      // Not in the cashbox while pending.
      expect((await repo.cashbox(day1)).totals, isEmpty);

      await expectLater(
        repo.setChequeStatus(a, 'returned'),
        throwsFormatException,
        reason: 'a reason is required',
      );
      await repo.setChequeStatus(a, 'returned', reason: 'لا رصيد');
      var f = await repo.orderFinance(o);
      expect(f.remaining, syp(2500000));
      expect(f.receipts.first.reversal!.note, 'شيك مرتجع: لا رصيد');
      expect(f.receipts.first.row.chequeStatus, 'returned');

      now = DateTime(2026, 12, 20, 11);
      await repo.setChequeStatus(b, 'cashed');
      await expectLater(
        repo.setChequeStatus(b, 'returned', reason: 'x'),
        throwsFormatException,
      );
      expect(await repo.pendingCheques(), isEmpty);
      f = await repo.orderFinance(o);
      expect(f.remaining, syp(2500000), reason: 'cashing changes no balance');
      final box = await repo.cashbox(DateTime(2026, 12, 20));
      expect(box.totals[Currency.syp]!.incoming, syp(500000));
      expect(box.movements.single.description, contains('سند قبض 2'));
      expect(
        (await repo.cashbox(
          DateTime(2026, 12, 21),
        )).totals[Currency.syp]!.opening,
        syp(500000),
      );
      await db.close();
    },
  );

  test(
    'cashbox: per currency, local days, expenses out, reversals out',
    () async {
      final (db, repo, o, _) = await setup();
      await repo.setManualTotal(o, syp(9000000));
      await repo.receive(o, amount: syp(1000000), method: 'cash', date: day1);
      await repo.receive(
        o,
        amount: usd(5000),
        method: 'cash',
        date: day1,
        rateMilli: 13000000,
      );
      final wrong = await repo.receive(
        o,
        amount: syp(200000),
        method: 'cash',
        date: day2,
      );
      await repo.addExpense(
        o,
        description: 'نقل',
        amount: syp(50000),
        date: day2,
      );
      await repo.reverseReceipt(wrong, reason: 'خطأ', date: day2);

      final d1 = await repo.cashbox(day1);
      expect(d1.totals[Currency.syp]!.closing, syp(1000000));
      expect(
        d1.totals[Currency.usd]!.closing,
        usd(5000),
        reason: 'never mixed',
      );
      expect(d1.movements.length, 2);

      final d2 = await repo.cashbox(day2);
      final s = d2.totals[Currency.syp]!;
      expect(
        (s.opening, s.incoming, s.outgoing),
        (syp(1000000), syp(200000), syp(250000)),
      );
      expect(s.closing, syp(950000));
      expect(d2.totals[Currency.usd]!.opening, usd(5000));
      expect(d2.movements.length, 3);
      await db.close();
    },
  );

  test('expenses and profit are owner data; reversal of an expense', () async {
    final (db, repo, o, _) = await setup();
    await fixedQuote(db, o); // price 1,000,000, cost 700,000
    var f = await repo.orderFinance(o);
    expect((f.quoteCost, f.quoteProfit), (syp(700000), syp(300000)));
    final e = await repo.addExpense(
      o,
      description: 'أجور تركيب',
      amount: syp(80000),
      date: day1,
    );
    await repo.addExpense(
      o,
      description: 'نقل',
      amount: usd(1000),
      date: day1,
      rateMilli: 12500000,
    );
    f = await repo.orderFinance(o);
    expect(f.expensesTotal, syp(205000));
    expect(f.profit, syp(95000));
    await repo.reverseExpense(e, reason: 'دفعها الزبون');
    await expectLater(
      repo.reverseExpense(e, reason: 'x'),
      throwsFormatException,
    );
    expect((await repo.orderFinance(o)).profit, syp(175000));
    // An order with money rows cannot be deleted.
    await OrderQuoteRepository(
      db,
    ).softDelete((await OrderQuoteRepository(db).list(o)).single.row.id);
    await expectLater(
      OrderRepository(db).deleteOrder(o),
      throwsFormatException,
    );
    await db.close();
  });

  test('debts list and statement balances match the receipts', () async {
    final (db, repo, o1, c1) = await setup();
    final orders = OrderRepository(db);
    final o2 = await orders.createOrder(customerId: c1, title: 'محل الشعلان');
    final c2 = await orders.createCustomer(name: 'سامر');
    final o3 = await orders.createOrder(customerId: c2, title: 'شقة');
    final c3 = await orders.createCustomer(name: 'مسدد');
    final o4 = await orders.createOrder(customerId: c3, title: 'مكتب');
    await repo.setManualTotal(o1, syp(1000000));
    await repo.setManualTotal(o2, syp(500000));
    await repo.setManualTotal(o3, syp(3000000));
    await repo.setManualTotal(o4, syp(100000));
    await repo.setManualTotal(o4, syp(200000)); // latest wins
    await repo.receive(o1, amount: syp(400000), method: 'cash', date: day1);
    await repo.receive(
      o1,
      amount: usd(2000),
      method: 'cash',
      date: day1,
      rateMilli: 10000000,
    );
    await repo.receive(o2, amount: syp(500000), method: 'cash', date: day2);
    await repo.receive(o3, amount: syp(1000000), method: 'cash', date: day2);
    await repo.receive(o4, amount: syp(200000), method: 'cash', date: day2);
    final wrong = await repo.receive(
      o3,
      amount: syp(999),
      method: 'cash',
      date: day2,
    );
    await repo.reverseReceipt(wrong, reason: 'خطأ');

    final debts = await repo.debts();
    expect(
      debts.map((d) => (d.customerName, d.balance.minor)),
      [('سامر', 2000000), ('أبو محمد', 400000)],
      reason: 'largest first; the paid-up customer is not listed',
    );
    // 1,000,000 − 400,000 − 20 $ × 10,000 = 400,000.
    final s1 = await repo.statement(c1);
    expect(s1.balances[Currency.syp], syp(400000));
    // Agreed totals are debits, receipts credits; the running balance
    // after each entry equals debits minus credits so far.
    var running = 0;
    for (final e in s1.entries) {
      running += e.debit ? e.amount.minor : -e.amount.minor;
      expect(e.balance.minor, running);
    }
    expect(s1.entries.last.balance, syp(400000));
    final s2 = await repo.statement(c2);
    expect(s2.balances[Currency.syp], debts.first.balance);
    expect(s2.entries.where((e) => e.description.startsWith('عكس')).length, 1);
    expect((await repo.statement(c3)).balances[Currency.syp], syp(0));
    await db.close();
  });

  test('migration 6 to 7 keeps orders, quotes and designs', () async {
    final dir = await Directory.systemTemp.createTemp('pvc_6to7');
    final file = File('${dir.path}/db.sqlite');
    var db = AppDatabase(NativeDatabase(file));
    final design = await DesignRepository(
      db,
    ).create('محفوظ', snapshot(1500, 1500));
    final orders = OrderRepository(db);
    final c = await orders.createCustomer(name: 'زبون');
    final o = await orders.createOrder(customerId: c, title: 'طلبية');
    await orders.addDesign(o, design, location: 'صالون');
    await fixedQuote(db, o);
    for (final t in [
      'order_expenses',
      'order_receipts',
      'order_agreed_totals',
    ]) {
      await db.customStatement('DROP TABLE $t');
    }
    await db.customStatement('PRAGMA user_version=6');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    expect((await DesignRepository(db).load(design)).$1, 'محفوظ');
    expect((await OrderRepository(db).lines(o)).single.location, 'صالون');
    expect(
      (await OrderQuoteRepository(db).list(o)).single.result.total,
      syp(1000000),
    );
    final repo = FinanceRepository(db);
    await repo.receive(o, amount: syp(250000), method: 'cash', date: day1);
    expect((await repo.orderFinance(o)).remaining, syp(750000));
    expect(
      (await db.customSelect('PRAGMA user_version').getSingle())
          .data
          .values
          .single,
      db.schemaVersion,
    );
    await db.close();
    await dir.delete(recursive: true);
  });

  test(
    'backup v7 round trip; corrupt receipt refused, database untouched',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_finance_backup');
      final (db, repo, o, _) = await setup();
      await repo.setManualTotal(o, syp(2000000));
      final a = await repo.receive(
        o,
        amount: syp(300000),
        method: 'cash',
        date: day1,
      );
      await repo.receive(
        o,
        amount: usd(5000),
        method: 'cheque',
        date: day1,
        rateMilli: 13000000,
        chequeNumber: '9',
        chequeBank: 'بنك',
        chequeDue: DateTime(2027, 2, 1),
      );
      await repo.reverseReceipt(a, reason: 'خطأ');
      await repo.addExpense(
        o,
        description: 'نقل',
        amount: syp(10000),
        date: day1,
      );
      final backups = BackupService(DesignRepository(db), dir);
      final file = await backups.create();
      final doc =
          jsonDecode(await File(file.path).readAsString())
              as Map<String, dynamic>;
      expect(doc['version'], backupFormatVersion);
      final before = await repo.orderFinance(o);

      await repo.receive(o, amount: syp(1), method: 'cash', date: day2);
      await backups.restore(file.path);
      final after = await repo.orderFinance(o);
      expect(after.remaining, before.remaining);
      expect(after.remaining, syp(1350000));
      expect(after.receipts.length, 2);
      expect(after.receipts.first.reversed, isTrue);
      expect(after.expensesTotal, syp(10000));

      Future<void> refused(void Function(Map<String, dynamic>) corrupt) async {
        final bad = jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;
        corrupt(bad);
        final f = File('${dir.path}/bad.json')
          ..writeAsStringSync(jsonEncode(bad));
        await expectLater(backups.restore(f.path), throwsFormatException);
        final now = await repo.orderFinance(o);
        expect(now.remaining, syp(1350000), reason: 'database untouched');
        expect(now.receipts.length, 2);
      }

      List receipts(Map<String, dynamic> d) => d['finance']['receipts'] as List;
      // Applied amount that does not match the stored rate.
      await refused((d) => receipts(d)[1]['appliedMinor'] = 999);
      // A second reversal of the same receipt.
      await refused(
        (d) => receipts(d).add({...receipts(d)[2], 'id': 99, 'serial': 99}),
      );
      // A receipt of an order that is not in the file.
      await refused((d) => receipts(d)[0]['orderId'] = 404);
      // An unknown key.
      await refused((d) => receipts(d)[0]['extra'] = 1);

      // A version-6 file (no money) is refused while money rows exist.
      final old = {...doc, 'version': 6}..remove('finance');
      final oldFile = File('${dir.path}/v6.json')
        ..writeAsStringSync(jsonEncode(old));
      await expectLater(backups.restore(oldFile.path), throwsFormatException);
      expect((await repo.orderFinance(o)).receipts.length, 2);
      await db.close();
      await dir.delete(recursive: true);
    },
  );
}
