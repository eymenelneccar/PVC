import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/finance_repository.dart';
import 'package:pvc_diamond/data/lira.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/pricing_models.dart';
import 'package:pvc_diamond/data/quote_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/documents/finance_pdf.dart';
import 'package:pvc_diamond/documents/quote_pdf.dart';
import 'package:pvc_diamond/features/finance/amount_field.dart';
import 'package:pvc_diamond/features/orders/order_page.dart';
import 'package:pvc_diamond/features/pricing/pricing_fields.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'finance_test.dart' show fixedQuote, syp;
import 'finance_ui_test.dart' show app, enter, inside;
import 'orders_test.dart' show snapshot;
import 'orders_ui_test.dart' show k, tapK;
import 'pdf_text.dart';
import 'pricing_autosave_test.dart' show fixture, input;
import 'windows_findings_ui_test.dart' show phone, settle;

String fieldText(WidgetTester t, String key) =>
    t.widget<TextField>(k(key)).controller!.text;

void main() {
  group('conversion', () {
    test('old to new is exact: 100 old liras = 1 new lira', () {
      final a = oldLiraInput('1,500,000');
      expect((a.oldLiras, a.newLiras), (1500000, 15000));
      expect(a.both, '15,000 ليرة جديدة = 1,500,000 ليرة قديمة');
      expect(oldLiraInput('١٬٥٠٠٬٠٠٠').newLiras, 15000);
      expect(oldLiraInput('100').newLiras, 1);
      expect(oldLiraInput('99999999999900').newLiras, 999999999999);
    });

    test('old liras that are not a multiple of 100 are refused in Arabic', () {
      for (final bad in ['1,500,050', '150', '99']) {
        expect(
          () => oldLiraInput(bad),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              oldLiraMultipleError,
            ),
          ),
        );
      }
      expect(() => oldLiraInput('1500.5'), throwsFormatException);
      expect(() => oldLiraInput(''), throwsFormatException);
      expect(() => oldLiraInput('0'), throwsFormatException);
    });

    test('the word «قديمة» marks an amount typed in old liras', () {
      expect(oldLiraTyped('1,500,000 قديمة')!.newLiras, 15000);
      expect(oldLiraTyped('1500000 ل.س قديمة')!.newLiras, 15000);
      expect(oldLiraTyped('1500000 ليرة قديمة')!.newLiras, 15000);
      expect(oldLiraTyped('1500000بالقديمة')!.newLiras, 15000);
      expect(oldLiraTyped('15000'), isNull);
      expect(oldLiraTyped('1500000 قديم'), isNull, reason: 'still typing');
      expect(() => oldLiraTyped('1,500,050 قديمة'), throwsFormatException);
    });

    test('the PDF line is only for liras', () {
      expect(
        oldLiraLine(const Money(Currency.syp, 15000)),
        '(تعادل 1,500,000 ليرة قديمة)',
      );
      expect(oldLiraLine(const Money(Currency.usd, 15000)), isNull);
    });
  });

  group('field', () {
    Widget host(Widget child) => app(
      Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );

    testWidgets('typing «قديمة» converts in place and shows both at 390 px', (
      t,
    ) async {
      phone(t);
      final changes = <String>[];
      await t.pumpWidget(
        host(
          AmountField(
            fieldKey: const ValueKey('a'),
            label: 'المبلغ',
            initialValue: '',
            onChanged: changes.add,
          ),
        ),
      );
      await t.enterText(k('a'), '1,500,000 قديمة');
      await t.pump();
      expect(fieldText(t, 'a'), '15000');
      expect(changes.last, '15000', reason: 'the form gets new liras');
      expect(
        inside('a-lira', '15,000 ليرة جديدة = 1,500,000 ليرة قديمة'),
        findsOneWidget,
      );
      expect(t.widget<FilterChip>(k('a-old')).selected, isTrue);

      // Pressing «بالقديمة» again undoes the conversion.
      await t.tap(k('a-old'));
      await t.pump();
      expect(fieldText(t, 'a'), '1,500,000');
      expect(t.widget<FilterChip>(k('a-old')).selected, isFalse);

      // … and pressing it once more converts what is in the field.
      await t.tap(k('a-old'));
      await t.pump();
      expect(fieldText(t, 'a'), '15000');

      // A new amount typed by hand shows its old-lira value.
      await t.enterText(k('a'), '2500');
      await t.pump();
      expect(inside('a-lira', 'تعادل 250,000 ليرة قديمة'), findsOneWidget);
      expect(t.widget<FilterChip>(k('a-old')).selected, isFalse);

      // Not a multiple of 100: refused, the field keeps what was typed.
      await t.enterText(k('a'), '1,500,050 قديمة');
      await t.pump();
      expect(fieldText(t, 'a'), '1,500,050 قديمة');
      expect(inside('a-lira', 'مضاعفات 100'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('dollars get no old-lira helper', (t) async {
      phone(t);
      await t.pumpWidget(
        host(
          const AmountField(
            fieldKey: ValueKey('a'),
            label: 'المبلغ',
            syp: false,
            initialValue: '',
          ),
        ),
      );
      expect(k('a-old'), findsNothing);
      await t.enterText(k('a'), '1500000 قديمة');
      await t.pump();
      expect(fieldText(t, 'a'), '1500000 قديمة');
    });

    testWidgets('pricing stores new liras; setting off by default', (t) async {
      phone(t);
      final f = pricingDefaults();
      await t.pumpWidget(
        host(SingleChildScrollView(child: PricingEditor(fields: f))),
      );
      await t.enterText(k('price-areaPrice'), '250,000 قديمة');
      await t.pump();
      expect(f['areaPrice'], '2500');
      expect(showOldLiraLine(f), isFalse);
      await t.ensureVisible(k('price-old-lira-line'));
      await t.tap(k('price-old-lira-line'));
      await t.pump();
      expect(f[oldLiraLineKey], 'true');
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('a receipt typed in old liras is saved in new liras', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_lira_ui'),
    ))!;
    final storage = AppStorage(repo, BackupService(repo, dir));
    final orderId = (await t.runAsync(() async {
      final d = await repo.create('شباك', snapshot(1500, 1500));
      final orders = OrderRepository(db);
      final c = await orders.createCustomer(name: 'أبو محمد');
      final o = await orders.createOrder(customerId: c, title: 'بيت المزة');
      await orders.addDesign(o, d);
      await fixedQuote(db, o); // 1,000,000 new liras
      return o;
    }))!;
    await t.pumpWidget(app(OrderPage(storage: storage, orderId: orderId)));
    await settle(t);
    await tapK(t, 'money-remaining');
    await tapK(t, 'receive-payment');
    await enter(t, 'receipt-amount', '30,000,000 قديمة');
    expect(fieldText(t, 'receipt-amount'), '300000');
    expect(
      inside('receipt-amount-lira', '300,000 ليرة جديدة = 30,000,000'),
      findsOneWidget,
    );
    await tapK(t, 'save-receipt');
    expect(inside('money-paid', '300,000 ليرة سورية'), findsOneWidget);
    final rows = (await t.runAsync(
      () => FinanceRepository(db).orderFinance(orderId),
    ))!;
    expect(rows.receipts.single.amount, syp(300000));

    // The expense dialog has the same helper.
    await tapK(t, 'owner-money');
    await tapK(t, 'add-expense');
    await enter(t, 'expense-description', 'نقل');
    await enter(t, 'expense-amount', '5,000,000 قديمة');
    expect(fieldText(t, 'expense-amount'), '50000');
    await tapK(t, 'save-expense');
    expect(t.takeException(), isNull);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
    await t.runAsync(() => dir.delete(recursive: true));
  });

  group('PDF line', () {
    Future<String> quoteText(Fields f) async {
      final db = AppDatabase(NativeDatabase.memory());
      final id = await DesignRepository(db).create('window', input().design);
      final issued = await QuoteRepository(
        db,
        clock: () => DateTime.utc(2026, 12, 7),
      ).issue(id, input(f));
      final text = squash(
        normalizeArabicForms(
          pdfText(await buildQuotePdf(issued, await PdfFonts.load())),
        ),
      );
      await db.close();
      return text;
    }

    Fields lira([bool? line]) => {
      ...fixture(),
      'currency': 'syp',
      'costCurrency': 'syp',
      'rate': '',
      'discountType': 'none',
      'taxEnabled': 'false',
      'roundStep': '',
      'fixedPrice': '15000',
      'cost': '',
      if (line != null) oldLiraLineKey: '$line',
    };

    test('quote: off by default, printed when on', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final off = await quoteText(lira());
      expect(off, contains('15,250'));
      expect(off, isNot(contains('قديمة')));
      expect(await quoteText(lira(false)), isNot(contains('قديمة')));
      final on = squash(await quoteText(lira(true)));
      // Bidi extraction moves the brackets; compare without them.
      expect(
        on.replaceAll(RegExp(r'[() ]'), ''),
        contains('تعادل1,525,000ليرةقديمة'),
      );
      // A dollar quote never gets the line.
      final usd = await quoteText({
        ...lira(true),
        'currency': 'usd',
        'rate': '13000',
      });
      expect(usd, isNot(contains('قديمة')));
    });

    test('receipt: off by default, printed when on', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final db = AppDatabase(NativeDatabase.memory());
      final repo = FinanceRepository(db);
      final o = await OrderRepository(db).createOrder(
        customerId: await OrderRepository(db).createCustomer(name: 'زبون'),
        title: 'طلبية',
      );
      await repo.setManualTotal(o, syp(1000000));
      final r = await repo.receive(
        o,
        amount: syp(15000),
        method: 'cash',
        date: DateTime(2026, 12, 1, 10),
      );
      final doc = await repo.receiptDocument(r);
      final fonts = await PdfFonts.load();
      Future<String> text(bool line) async => squash(
        normalizeArabicForms(
          pdfText(
            await buildReceiptPdf(
              doc,
              WorkshopHeader(name: 'ورشة', oldLiraLine: line),
              fonts,
            ),
          ),
        ),
      ).replaceAll(RegExp(r'[() ]'), '');
      expect(await text(false), isNot(contains('قديمة')));
      expect(await text(true), contains('تعادل1,500,000ليرةقديمة'));
      expect(
        WorkshopHeader.fromFields(pricingDefaults()).oldLiraLine,
        isFalse,
        reason: 'off by default',
      );
      await db.close();
    });
  });
}
