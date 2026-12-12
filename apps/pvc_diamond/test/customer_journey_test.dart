import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/order_quote_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/pricing_models.dart';
import 'package:pvc_diamond/data/quote_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/features/orders/order_page.dart';
import 'package:pvc_diamond/features/orders/orders_page.dart';

import 'finance_ui_test.dart' show enter;
import 'orders_test.dart' show pricing, snapshot;
import 'orders_ui_test.dart' show k, tapK;
import 'windows_findings_ui_test.dart' show phone, settle;

Future<(AppDatabase, AppStorage)> _storage(WidgetTester t) async {
  final db = AppDatabase(NativeDatabase.memory());
  final repo = DesignRepository(db);
  final dir = (await t.runAsync(
    () => Directory.systemTemp.createTemp('pvc_journey'),
  ))!;
  addTearDown(() async {
    await t.runAsync(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
  });
  return (db, AppStorage(repo, BackupService(repo, dir)));
}

void main() {
  testWidgets('step 1: find a customer by phone, order name defaults', (
    t,
  ) async {
    phone(t);
    final (db, storage) = await _storage(t);
    await t.runAsync(() async {
      final r = OrderRepository(db);
      await r.createCustomer(name: 'أبو محمد', phone: '0933 111 222');
      await r.createCustomer(name: 'أم خالد', phone: '0944555666');
    });
    await t.pumpWidget(MaterialApp(home: OrdersPage(storage: storage)));
    await settle(t);
    await tapK(t, 'new-order');
    // Arabic-Indic digits and spaces still match.
    await enter(t, 'customer-search', '٠٩٣٣١١١');
    expect(find.text('أبو محمد'), findsOneWidget);
    expect(find.text('أم خالد'), findsNothing);
    await t.tap(find.text('أبو محمد'));
    await settle(t);
    expect(k('picked-customer'), findsOneWidget);
    await tapK(t, 'create-order');
    expect(find.byType(OrderPage), findsOneWidget);
    final orders = (await t.runAsync(() => OrderRepository(db).orders()))!;
    expect(orders.single.title, 'طلبية أبو محمد');
    expect(t.takeException(), isNull);
  });

  testWidgets('step 1: a typed name that matches nobody becomes the new '
      'customer', (t) async {
    phone(t);
    final (db, storage) = await _storage(t);
    await t.runAsync(
      () => OrderRepository(db).createCustomer(name: 'أبو محمد'),
    );
    await t.pumpWidget(MaterialApp(home: OrdersPage(storage: storage)));
    await settle(t);
    await tapK(t, 'new-order');
    await enter(t, 'customer-search', 'أبو سامر');
    expect(find.text('لا زبون بهذا الاسم أو الرقم.'), findsOneWidget);
    await tapK(t, 'add-new-customer');
    final name = t.widget<TextField>(k('new-customer-name'));
    expect(name.controller!.text, 'أبو سامر');
    await enter(t, 'new-customer-phone', '0955000111');
    await tapK(t, 'create-order');
    final customers = (await t.runAsync(
      () => OrderRepository(db).customers(),
    ))!;
    expect(customers.map((c) => c.name), contains('أبو سامر'));
  });

  testWidgets('step 2: item cards with drawing and price, total on top', (
    t,
  ) async {
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final (db, storage) = await _storage(t);
    final (order, expected) = (await t.runAsync(() async {
      final designs = DesignRepository(db);
      final a = await designs.create('شباك صالون', snapshot(1500, 1500));
      final b = await designs.create(
        'شباك غرفة',
        snapshot(1000, 1200, quantity: 2),
      );
      final r = OrderRepository(db);
      final c = await r.createCustomer(name: 'أبو محمد');
      final o = await r.createOrder(customerId: c, title: 'بيت المزة');
      await r.addDesign(o, a);
      await r.addDesign(o, b);
      final settings = {
        ...pricing()
          ..remove('customer')
          ..remove('number'),
      };
      await QuoteRepository(db).saveSettings(settings);
      final q = OrderQuoteInput(
        fields: settings,
        items: [
          for (final l in await r.lines(o))
            OrderQuoteItem(
              title: l.title,
              location: l.location,
              design: (await designs.load(l.designId)).$2,
            ),
        ],
        extras: const [],
      ).calculate();
      return (o, q);
    }))!;
    await t.pumpWidget(
      MaterialApp(
        home: OrderPage(storage: storage, orderId: order),
      ),
    );
    await settle(t);
    expect(k('order-total-bar'), findsOneWidget);
    expect(
      find.text('المجموع التقديري: ${moneyText(expected.total)}'),
      findsOneWidget,
    );
    final lines = (await t.runAsync(() => OrderRepository(db).lines(order)))!;
    for (final (i, l) in lines.indexed) {
      expect(
        find.descendant(
          of: k('line-price-${l.itemId}'),
          matching: find.text(moneyText(expected.lines[i].total)),
        ),
        findsOneWidget,
      );
    }
    expect(find.byType(CustomPaint), findsWidgets);
    expect(k('add-item-card'), findsOneWidget);
    expect(t.takeException(), isNull);

    // «بند جديد» offers the product types; a type not built yet says so.
    await tapK(t, 'add-item-card');
    expect(k('pick-product-window'), findsOneWidget);
    await t.tap(k('pick-product-door'));
    await t.pump();
    expect(find.textContaining('W2.10'), findsOneWidget);
    await t.tap(find.text('إلغاء').last);
    await settle(t);
  });

  testWidgets('step 2: without pricing settings the bar explains why', (
    t,
  ) async {
    phone(t);
    final (db, storage) = await _storage(t);
    final order = (await t.runAsync(() async {
      final a = await DesignRepository(db).create('شباك', snapshot(1500, 1500));
      final r = OrderRepository(db);
      final c = await r.createCustomer(name: 'أبو محمد');
      final o = await r.createOrder(customerId: c, title: 'بيت');
      await r.addDesign(o, a);
      return o;
    }))!;
    await t.pumpWidget(
      MaterialApp(
        home: OrderPage(storage: storage, orderId: order),
      ),
    );
    await settle(t);
    final text = t.widget<Text>(k('order-estimate')).data!;
    expect(text, isNot(startsWith('المجموع التقديري')));
    expect(t.takeException(), isNull);
  });
}
