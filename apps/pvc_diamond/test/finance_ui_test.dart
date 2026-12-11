import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/finance_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/quote_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/documents/finance_pdf.dart';
import 'package:pvc_diamond/features/finance/finance_pages.dart';
import 'package:pvc_diamond/features/orders/order_page.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'finance_test.dart' show fixedQuote, syp, usd;
import 'orders_test.dart' show snapshot, pricing;
import 'orders_ui_test.dart' show k, tapK;
import 'pdf_text.dart';
import 'windows_findings_ui_test.dart' show phone, settle;

/// The app's own locale setup (Arabic, right to left).
Widget app(Widget home) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: home,
);

Finder inside(String key, String text) => find.descendant(
  of: k(key),
  matching: find.textContaining(text),
  matchRoot: true,
);

Future<void> enter(WidgetTester t, String key, String text) async {
  await t.enterText(k(key), text);
  await settle(t);
}

Future<void> pick(WidgetTester t, String key, String label) async {
  await t.ensureVisible(k(key));
  await t.tap(k(key));
  await settle(t);
  await t.tap(find.text(label).last);
  await settle(t);
}

void main() {
  testWidgets('order page money: receipts, reversal, expenses at 390 wide', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_finance_ui'),
    ))!;
    final storage = AppStorage(repo, BackupService(repo, dir));
    final orderId = (await t.runAsync(() async {
      final d = await repo.create('شباك', snapshot(1500, 1500));
      final orders = OrderRepository(db);
      final c = await orders.createCustomer(name: 'أبو محمد');
      final o = await orders.createOrder(customerId: c, title: 'بيت المزة');
      await orders.addDesign(o, d);
      await fixedQuote(db, o); // 1,000,000 price, 700,000 cost
      return o;
    }))!;

    await t.pumpWidget(app(OrderPage(storage: storage, orderId: orderId)));
    await settle(t);
    await tapK(t, 'money-remaining');
    expect(inside('money-agreed', '1,000,000 ليرة سورية'), findsOneWidget);
    expect(inside('money-remaining', '1,000,000 ليرة سورية'), findsOneWidget);

    // A lira receipt.
    await tapK(t, 'receive-payment');
    await enter(t, 'receipt-amount', '300000');
    await tapK(t, 'save-receipt');
    expect(inside('money-paid', '300,000 ليرة سورية'), findsOneWidget);
    expect(inside('money-remaining', '700,000 ليرة سورية'), findsOneWidget);

    // A dollar receipt asks for the day's rate.
    await tapK(t, 'receive-payment');
    await enter(t, 'receipt-amount', '20');
    await pick(t, 'receipt-currency', 'دولار أميركي');
    await tapK(t, 'save-receipt');
    expect(k('money-error'), findsOneWidget);
    await enter(t, 'receipt-rate', '13000');
    await tapK(t, 'save-receipt');
    expect(inside('money-remaining', '440,000 ليرة سورية'), findsOneWidget);

    // Reverse the first receipt with a reason: it stays, crossed out.
    await tapK(t, 'receipt-1');
    await t.tap(k('reverse-receipt'));
    await settle(t);
    await tapK(t, 'save-reason');
    expect(k('money-error'), findsOneWidget, reason: 'a reason is required');
    await enter(t, 'reason', 'رقم خاطئ');
    await tapK(t, 'save-reason');
    expect(inside('money-remaining', '740,000 ليرة سورية'), findsOneWidget);
    expect(k('receipt-1'), findsOneWidget);
    expect(inside('reversal-of-1', 'رقم خاطئ'), findsOneWidget);
    await tapK(t, 'receipt-1');
    expect(k('reverse-receipt'), findsNothing, reason: 'no second reversal');
    await t.tapAt(const Offset(195, 40));
    await settle(t);

    // Owner-only expenses and profit.
    await tapK(t, 'owner-money');
    await tapK(t, 'add-expense');
    await enter(t, 'expense-description', 'نقل');
    await enter(t, 'expense-amount', '50000');
    await tapK(t, 'save-expense');
    await tapK(t, 'money-profit');
    expect(inside('money-profit', '250,000 ليرة سورية'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
    await t.runAsync(() => dir.delete(recursive: true));
  });

  testWidgets('debts → statement → share; cheques; cashbox at 390 wide', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final today = DateTime.now();
    final (customer, cheque) = (await t.runAsync(() async {
      final orders = OrderRepository(db);
      final c = await orders.createCustomer(name: 'أبو محمد الطويل');
      final o = await orders.createOrder(customerId: c, title: 'بيت المزة');
      final c2 = await orders.createCustomer(name: 'سامر');
      final o2 = await orders.createOrder(customerId: c2, title: 'شقة');
      final repo = FinanceRepository(db);
      await repo.setManualTotal(o, syp(12500000));
      await repo.setManualTotal(o2, syp(900000));
      await repo.receive(o, amount: syp(2500000), method: 'cash', date: today);
      await repo.receive(
        o,
        amount: usd(10000),
        method: 'cash',
        date: today,
        rateMilli: 13000000,
      );
      final ch = await repo.receive(
        o2,
        amount: syp(400000),
        method: 'cheque',
        date: today,
        chequeNumber: '5501',
        chequeBank: 'بنك سورية الدولي الإسلامي',
        chequeDue: DateTime(2027, 1, 10),
      );
      return (c, (await repo.receiptDocument(ch)).row.serial);
    }))!;

    await t.pumpWidget(app(DebtsPage(db: db)));
    await settle(t);
    final first = t.getTopLeft(k('debt-$customer-syp')).dy;
    expect(find.textContaining('8,700,000 ليرة سورية'), findsOneWidget);
    expect(find.textContaining('500,000 ليرة سورية'), findsOneWidget);
    expect(first, lessThan(t.getTopLeft(find.textContaining('سامر')).dy));

    // Statement opens from the debts list; share is replaced in this test.
    await t.pumpWidget(const SizedBox());
    final shared = <(int, String, String)>[];
    await t.pumpWidget(
      app(
        StatementPage(
          db: db,
          customerId: customer,
          share: (Uint8List pdf, String name, String text) async =>
              shared.add((pdf.length, name, text)),
        ),
      ),
    );
    await settle(t);
    expect(
      inside('statement-balance-syp', '8,700,000 ليرة سورية'),
      findsOneWidget,
    );
    await tapK(t, 'statement-share');
    expect(shared.single.$1, greaterThan(1000));
    expect(shared.single.$2, endsWith('.pdf'));
    expect(
      shared.single.$3,
      startsWith('رصيدك المتبقي 8,700,000 ليرة سورية فقط'),
    );
    expect(shared.single.$3, endsWith('لا غير'));

    // Cheques: returned with a reason → unpaid again.
    await t.pumpWidget(app(ChequesPage(db: db)));
    await settle(t);
    expect(k('cheque-$cheque'), findsOneWidget);
    await tapK(t, 'returned-$cheque');
    await enter(t, 'reason', 'لا رصيد');
    await tapK(t, 'save-reason');
    expect(k('cheque-$cheque'), findsNothing);
    final debts = (await t.runAsync(FinanceRepository(db).debts))!;
    expect(debts.last.balance, syp(900000));

    // Cashbox: today's lira and dollar, never added together.
    await t.pumpWidget(app(CashboxPage(db: db)));
    await settle(t);
    expect(inside('cashbox-syp', '2,500,000 ليرة سورية'), findsWidgets);
    expect(inside('cashbox-usd', '100.00'), findsWidgets);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });

  testWidgets('receipt and statement PDFs: words, no cost or profit', (
    t,
  ) async {
    // The share test above cached the logo load inside its fake-async zone;
    // a cached future from that zone never completes in this test's zone.
    rootBundle.clear();
    final db = AppDatabase(NativeDatabase.memory());
    final (receipt, statement) = (await t.runAsync(() async {
      final d = await DesignRepository(db).create('شباك', snapshot(1500, 1500));
      final orders = OrderRepository(db);
      final c = await orders.createCustomer(name: 'أبو محمد');
      final o = await orders.createOrder(customerId: c, title: 'بيت المزة');
      await orders.addDesign(o, d);
      await QuoteRepository(
        db,
      ).saveSettings({...pricing(), 'workshop': 'ورشة الماس'});
      await fixedQuote(db, o);
      final repo = FinanceRepository(db);
      await repo.addExpense(
        o,
        description: 'نقل',
        amount: syp(50000),
        date: DateTime(2026, 12, 1),
      );
      final r = await repo.receive(
        o,
        amount: syp(250000),
        method: 'cheque',
        date: DateTime(2026, 12, 1, 10),
        chequeNumber: '771',
        chequeBank: 'البنك التجاري',
        chequeDue: DateTime(2027, 1, 15),
      );
      final header = await workshopHeader(db);
      final fonts = await PdfFonts.load();
      return (
        await buildReceiptPdf(await repo.receiptDocument(r), header, fonts),
        await buildStatementPdf(
          await repo.statement(c),
          header,
          fonts,
          DateTime(2026, 12, 2),
        ),
      );
    }))!;
    for (final bytes in [receipt, statement]) {
      final text = squash(normalizeArabicForms(pdfText(bytes)));
      expect(text, contains(squash('فقط')));
      expect(text, contains(squash('لا غير')));
      for (final secret in ['التكلفة', 'تكلفة', 'الربح', 'المصاريف', 'نقل']) {
        expect(text, isNot(contains(squash(secret))), reason: secret);
      }
    }
    final r = squash(normalizeArabicForms(pdfText(receipt)));
    expect(r, contains(squash('سند قبض رقم 1')));
    expect(r, contains('250,000'));
    expect(r, contains(squash(amountInArabicWords(syp(250000)))));
    expect(r, contains('771'));
    final s = squash(normalizeArabicForms(pdfText(statement)));
    expect(s, contains('750,000'));
    expect(s, contains(squash(amountInArabicWords(syp(750000)))));
    await t.runAsync(db.close);
  });
}
