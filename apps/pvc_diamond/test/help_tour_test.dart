import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/device_settings.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/features/designer/designer_page.dart';
import 'package:pvc_diamond/features/finance/finance_pages.dart';
import 'package:pvc_diamond/features/help/help_texts.dart';
import 'package:pvc_diamond/features/help/help_widgets.dart';
import 'package:pvc_diamond/features/home/home_page.dart';
import 'package:pvc_diamond/features/measurements/measurement_pages.dart';
import 'package:pvc_diamond/features/orders/order_page.dart';
import 'package:pvc_diamond/features/orders/orders_page.dart';
import 'package:pvc_diamond/features/production/cut_jobs_page.dart';
import 'package:pvc_diamond/features/production/saw_mode_page.dart';
import 'package:pvc_diamond/main.dart';

import 'finance_ui_test.dart' show app;
import 'orders_test.dart' show snapshot;
import 'orders_ui_test.dart' show k, tapK;
import 'saw_mode_test.dart' show savedJob;
import 'windows_findings_ui_test.dart' show phone, settle;

/// A fresh storage on [db] (temporary backup folder) and its cleanup.
Future<(AppStorage, Directory)> storageOn(
  WidgetTester t,
  AppDatabase db,
) async {
  final dir = (await t.runAsync(
    () => Directory.systemTemp.createTemp('pvc_help'),
  ))!;
  final repo = DesignRepository(db);
  return (AppStorage(repo, BackupService(repo, dir)), dir);
}

Future<void> close(WidgetTester t, AppDatabase db, Directory dir) async {
  await t.pumpWidget(const SizedBox());
  await t.runAsync(db.close);
  await t.runAsync(() => dir.delete(recursive: true));
}

/// Opens the «?» of [topic] and checks the page: purpose, steps, mistake,
/// nothing overflowing. Comes back.
Future<void> checkHelp(
  WidgetTester t,
  HelpTopic topic, {
  bool viaMenu = false,
}) async {
  if (viaMenu) await tapK(t, 'more');
  await tapK(t, 'help-${topic.name}');
  final h = helpTexts[topic]!;
  expect(find.text('مساعدة: ${h.title}'), findsOneWidget);
  expect(find.text(h.purpose), findsOneWidget);
  expect(find.text(h.steps.first), findsOneWidget);
  expect(k('help-mistake'), findsOneWidget);
  expect(t.takeException(), isNull, reason: '${topic.name}: no overflow');
  await t.tap(find.byType(BackButton).last);
  await settle(t);
}

void main() {
  test(
    'help texts: every screen has a purpose, 3 to 6 steps and a mistake',
    () {
      expect(helpTexts.keys, HelpTopic.values);
      for (final h in helpTexts.values) {
        expect(h.title, isNotEmpty);
        expect(h.purpose, isNotEmpty);
        expect(h.steps.length, inInclusiveRange(3, 6), reason: h.title);
        expect(h.mistake, isNotEmpty);
      }
      expect(tourCards, hasLength(3));
    },
  );

  testWidgets('every help page fits at 390 px and on a desktop', (t) async {
    for (final size in const [Size(390, 844), Size(1280, 800)]) {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      for (final topic in HelpTopic.values) {
        await t.pumpWidget(app(HelpPage(topic)));
        await t.pump();
        expect(t.takeException(), isNull, reason: '${topic.name} at $size');
      }
    }
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
  });

  testWidgets('first-run tour: three cards, shown once, remembered', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final (storage, dir) = await storageOn(t, db);
    Future<void> home() async {
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        DiamondApp(
          storage: storage,
          home: HomePage(storage: storage),
        ),
      );
      await settle(t);
    }

    await home();
    expect(k('tour'), findsOneWidget);
    expect(find.text(tourCards[0].title), findsOneWidget);
    expect(t.takeException(), isNull, reason: 'no overflow at 390 px');
    await tapK(t, 'tour-next');
    expect(find.text(tourCards[1].title), findsOneWidget);
    await tapK(t, 'tour-next');
    expect(find.text(tourCards[2].title), findsOneWidget);
    expect(k('tour-next'), findsNothing);
    await tapK(t, 'tour-done');
    expect(k('tour'), findsNothing);
    final seen = await t.runAsync(
      () => DeviceSettings(db).read(tourSettingKey),
    );
    expect(seen!['closed'], 'finished');

    await home();
    expect(k('tour'), findsNothing, reason: 'shown once');
    // The home «?» still explains the screen.
    await checkHelp(t, HelpTopic.home);

    // Skipping on the first card also counts, and is never in a backup.
    await t.runAsync(() => DeviceSettings(db).remove(tourSettingKey));
    await home();
    await tapK(t, 'tour-skip');
    expect(k('tour'), findsNothing);
    await home();
    expect(k('tour'), findsNothing);
    final doc = (await t.runAsync(
      () => ProductionRepository(db).exportState(),
    ))!;
    expect(doc.toString(), isNot(contains(tourSettingKey)));
    await close(t, db, dir);
  });

  testWidgets('«?» on the designer, order, quote, sheet and saw screens', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final (storage, dir) = await storageOn(t, db);

    await t.pumpWidget(
      DiamondApp(
        storage: storage,
        home: DesignerPage(storage: storage),
      ),
    );
    await settle(t);
    // No room in a phone's app bar: «?» is the first entry of «المزيد».
    await checkHelp(t, HelpTopic.designer, viaMenu: true);
    t.view.physicalSize = const Size(1280, 800);
    await settle(t);
    await checkHelp(t, HelpTopic.designer);
    phone(t);

    final orderId = (await t.runAsync(() async {
      final d = await storage.repository.create('شباك', snapshot(1500, 1500));
      final orders = OrderRepository(db);
      final c = await orders.createCustomer(name: 'أبو محمد');
      final o = await orders.createOrder(customerId: c, title: 'بيت المزة');
      await orders.addDesign(o, d);
      return o;
    }))!;
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app(OrderPage(storage: storage, orderId: orderId)));
    await settle(t);
    await checkHelp(t, HelpTopic.order);
    await tapK(t, 'order-quote');
    await checkHelp(t, HelpTopic.quote);

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app(MeasurementSheetPage(storage: storage)));
    await settle(t);
    await checkHelp(t, HelpTopic.measurement);

    final job = (await t.runAsync(() => savedJob(db)))!;
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      app(
        SawModePage(
          repository: ProductionRepository(db),
          signature: job.signature,
        ),
      ),
    );
    await settle(t);
    await checkHelp(t, HelpTopic.saw);
    await close(t, db, dir);
  });

  testWidgets('empty lists say what to do next, at 390 px', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final (storage, dir) = await storageOn(t, db);
    Future<void> show(Widget page, String key, String hint) async {
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(app(page));
      await settle(t);
      expect(k(key), findsOneWidget, reason: key);
      expect(
        find.descendant(
          of: k(key),
          matching: find.textContaining(hint),
          matchRoot: true,
        ),
        findsOneWidget,
        reason: key,
      );
      expect(t.takeException(), isNull, reason: '$key: no overflow');
    }

    await show(OrdersPage(storage: storage), 'orders-empty', 'طلبية جديدة');
    await show(
      CustomersPage(repo: OrderRepository(db)),
      'customers-empty',
      'زبون جديد',
    );
    await show(
      MeasurementsPage(storage: storage),
      'measurements-empty',
      'ورقة قياس جديدة',
    );
    await show(
      CutJobsPage(production: storage.production, designs: storage.repository),
      'cut-jobs-empty',
      'احفظ خطة القص',
    );
    await show(DebtsPage(db: db), 'debts-empty', 'عرض سعر');
    await show(ChequesPage(db: db), 'cheques-empty', 'قبض دفعة');

    // A search with no match says so rather than «no orders».
    await show(OrdersPage(storage: storage), 'orders-empty', 'طلبية جديدة');
    await t.enterText(k('order-search'), 'غير موجود');
    await settle(t);
    expect(find.textContaining('لا طلبية تطابق'), findsOneWidget);
    await close(t, db, dir);
  });
}
