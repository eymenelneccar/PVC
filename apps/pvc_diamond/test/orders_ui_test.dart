import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/order_quote_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/quote_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/documents/order_quote_pdf.dart';
import 'package:pvc_diamond/features/library/saved_designs_page.dart';
import 'package:pvc_diamond/features/orders/orders_page.dart';

import 'orders_test.dart' show snapshot, pricing;
import 'pdf_text.dart';
import 'windows_findings_ui_test.dart' show phone, settle;

Finder k(String v) => find.byKey(ValueKey(v));

Future<void> tapK(WidgetTester t, String key) async {
  if (k(key).evaluate().isEmpty) {
    await t.scrollUntilVisible(
      k(key),
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(k(key));
  await settle(t);
  await t.tap(k(key));
  await settle(t);
}

void main() {
  testWidgets('customer → order → two designs → one quote at 390 wide', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_orders_ui'),
    ))!;
    final storage = AppStorage(repo, BackupService(repo, dir));
    await t.runAsync(() async {
      await repo.create('شباك صالون', snapshot(1500, 1500));
      await repo.create('شباك غرفة', snapshot(1000, 1200, quantity: 2));
      await QuoteRepository(db).saveSettings({
        ...pricing()
          ..remove('customer')
          ..remove('number'),
      });
    });

    await t.pumpWidget(MaterialApp(home: OrdersPage(storage: storage)));
    await settle(t);
    expect(find.textContaining('لا توجد طلبيات'), findsOneWidget);

    // New customer + order.
    await tapK(t, 'new-order');
    await t.enterText(k('new-customer-name'), 'أبو محمد');
    await t.enterText(k('new-customer-phone'), '0933111222');
    await t.enterText(k('new-order-title'), 'بيت المزة');
    await tapK(t, 'create-order');
    expect(find.text('بيت المزة'), findsWidgets);
    expect(find.text('أبو محمد'), findsOneWidget);

    // Add both saved designs.
    await tapK(t, 'add-designs');
    await t.tap(find.text('شباك صالون'));
    await t.tap(find.text('شباك غرفة'));
    await settle(t);
    await tapK(t, 'confirm-pick');
    expect(find.text('البنود (2)'), findsOneWidget);

    // Where the first one goes.
    await t.tap(find.text('شباك صالون'));
    await settle(t);
    await t.enterText(k('item-location'), 'صالون');
    await tapK(t, 'save-location');
    // The card shows the place as its heading and the design name below.
    final firstCard = find
        .byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              RegExp(
                r'^line-\d+$',
              ).hasMatch((w.key! as ValueKey<String>).value),
        )
        .first;
    expect(
      find.descendant(of: firstCard, matching: find.text('صالون')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: firstCard, matching: find.text('شباك صالون')),
      findsOneWidget,
    );

    // One quote for the whole order.
    await tapK(t, 'order-quote');
    await t.enterText(find.byKey(const ValueKey('price-number')), 'Q-7');
    await settle(t);
    await tapK(t, 'calculate-order-quote');
    final error = find.byKey(const ValueKey('order-quote-error'));
    expect(
      error,
      findsNothing,
      reason: error.evaluate().isEmpty
          ? ''
          : (t.widget<Text>(error).data ?? ''),
    );
    await t.scrollUntilVisible(
      k('order-quote-total'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('المجموع: 46,500 ليرة سورية'),
      findsOneWidget,
      reason: '2.25 m² + 2 × 1.2 m² at 10,000 per m²',
    );
    expect(t.takeException(), isNull);

    final orderId = (await t.runAsync(
      () => OrderRepository(db).orders(),
    ))!.single.id;
    final issued = (await t.runAsync(
      () => OrderQuoteRepository(db).issue(
        orderId,
        OrderQuoteInput(
          fields: {...pricing(), 'number': 'Q-7'},
          items: [
            OrderQuoteItem(
              title: 'شباك صالون',
              location: 'صالون',
              design: snapshot(1500, 1500),
            ),
            OrderQuoteItem(
              title: 'شباك غرفة',
              location: '',
              design: snapshot(1000, 1200, quantity: 2),
            ),
          ],
          extras: const [],
        ),
      ),
    ))!;
    final bytes = (await t.runAsync(
      () async => buildOrderQuotePdf(issued, await PdfFonts.load()),
    ))!;
    final text = squash(normalizeArabicForms(pdfText(bytes)));
    expect(text, contains('46,500'));
    expect(text, contains(squash('شباك صالون')));
    expect(text, contains('Q-7'));
    expect(text, isNot(contains(squash('التكلفة'))));
    expect(text, isNot(contains(squash('الربح'))));

    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
    await t.runAsync(() => dir.delete(recursive: true));
  });

  testWidgets('a design used in an order is not deleted from the library', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_orders_lib'),
    ))!;
    final storage = AppStorage(repo, BackupService(repo, dir));
    await t.runAsync(() async {
      final id = await repo.create('شباك مربوط', snapshot(1500, 1500));
      final orders = OrderRepository(db);
      final c = await orders.createCustomer(name: 'زبون');
      final o = await orders.createOrder(customerId: c, title: 'طلبية');
      await orders.addDesign(o, id);
    });
    await t.pumpWidget(MaterialApp(home: SavedDesignsPage(storage: storage)));
    await settle(t);
    await t.tap(find.byType(PopupMenuButton<String>).first);
    await settle(t);
    await t.tap(find.text('حذف').last);
    await settle(t);
    expect(find.textContaining('مستعمل في طلبية'), findsOneWidget);
    expect((await t.runAsync(repo.list))!.length, 1);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
    await t.runAsync(() => dir.delete(recursive: true));
  });
}
