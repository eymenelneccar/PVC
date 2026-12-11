import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/appointments.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/device_settings.dart';
import 'package:pvc_diamond/data/measurement_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/quote_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/data/worker_mode.dart';
import 'package:pvc_diamond/features/catalogue/catalogue_import_page.dart';
import 'package:pvc_diamond/features/catalogue/catalogue_page.dart';
import 'package:pvc_diamond/features/finance/export_page.dart';
import 'package:pvc_diamond/features/finance/finance_pages.dart';
import 'package:pvc_diamond/features/finance/order_money_section.dart';
import 'package:pvc_diamond/features/home/home_page.dart';
import 'package:pvc_diamond/features/orders/order_control_section.dart';
import 'package:pvc_diamond/features/orders/order_quote_page.dart';
import 'package:pvc_diamond/features/pricing/pricing_settings_page.dart';
import 'package:pvc_diamond/features/settings/settings_page.dart';

import 'finance_test.dart' show syp;
import 'measurement_test.dart' show line;
import 'order_control_test.dart' show Fixture, fixture;
import 'orders_ui_test.dart' show k, tapK;
import 'windows_findings_ui_test.dart' show settle;

/// Words and amounts that must never show on a worker's screen. The
/// fixture's money: quote 1,000,000 (cost 700,000), receipt 400,000,
/// expense 150,000, deposit 500,000.
const moneyWords = [
  'ليرة',
  'دولار',
  r'$',
  // «عرض سعر» alone is the name of the first order stage, not a price.
  'السعر',
  'أسعار',
  'سعر الصرف',
  'سعر البيع',
  'تكلفة',
  'ربح',
  'الديون',
  'دين',
  'صندوق',
  'شيك',
  'عربون',
  'دفعة',
  'دفعات',
  'مدفوع',
  'المتبقي',
  'مصروف',
  'مصاريف',
  'قبض',
  'المخطط والفعلي',
  '1,000,000',
  '1000000',
  '700,000',
  '400,000',
  '150,000',
  '500,000',
  '500000',
];

/// Every text on screen: labels, rich text and typed field values.
List<String> screenTexts(WidgetTester t) => [
  for (final r in t.widgetList<RichText>(find.byType(RichText)))
    r.text.toPlainText(),
  for (final e in t.widgetList<EditableText>(find.byType(EditableText)))
    e.controller.text,
];

void expectNoMoney(WidgetTester t, String screen) {
  final texts = screenTexts(t);
  expect(texts, isNotEmpty, reason: screen);
  for (final text in texts) {
    for (final w in moneyWords) {
      expect(
        text.contains(w),
        isFalse,
        reason: 'worker mode, $screen: «$text» shows «$w»',
      );
    }
  }
  for (final type in [OrderMoneySection, OrderControlSection]) {
    expect(find.byType(type), findsNothing, reason: screen);
  }
}

Future<void> back(WidgetTester t) async {
  t.state<NavigatorState>(find.byType(Navigator).last).pop();
  await settle(t);
}

class WorkerFixture {
  WorkerFixture(this.f, this.storage, this.dir, this.sheet, this.appointment);
  final Fixture f;
  final AppStorage storage;
  final Directory dir;
  final int sheet, appointment;
  AppDatabase get db => f.db;
}

/// Tomorrow (the order page shows the next appointment from now).
DateTime appointmentDay() {
  final d = DateTime.now().add(const Duration(days: 1));
  return DateTime(d.year, d.month, d.day);
}

Future<WorkerFixture> workerFixture() async {
  final f = await fixture();
  final dir = await Directory.systemTemp.createTemp('pvc_worker');
  final repo = DesignRepository(f.db);
  final storage = AppStorage(
    repo,
    BackupService(repo, Directory('${dir.path}/backups')),
  );
  final order = await OrderRepository(f.db).order(f.order);
  final sheet = await MeasurementRepository(f.db).create(
    customerId: order.customerId,
    orderId: f.order,
    address: 'المزة',
    date: DateTime(2026, 12, 10),
    lines: [line('ضلفتان', 1500, 1400, location: 'صالون')],
    deposit: MeasurementDeposit(syp(500000), 'cash'),
  );
  final appointment = await AppointmentRepository(f.db).create(
    orderId: f.order,
    kind: AppointmentKind.install,
    startsAt: appointmentDay().add(const Duration(hours: 9)),
    durationMinutes: 120,
    team: 'فريق أحمد',
  );
  await OwnerLock.of(f.db).setPin('2468');
  return WorkerFixture(f, storage, dir, sheet, appointment);
}

void main() {
  test(
    'worker mode: PIN needed to turn on, locks the owner, fails closed',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final mode = WorkerMode.of(db);
      expect(await mode.load(), isFalse);
      await expectLater(mode.enable(), throwsA(isA<FormatException>()));
      expect(mode.active.value, isFalse, reason: 'no PIN: stays off');

      final lock = OwnerLock.of(db);
      await lock.setPin('2468');
      expect(lock.unlockedThisSession, isTrue);
      await mode.enable();
      expect(mode.active.value, isTrue);
      expect(lock.unlockedThisSession, isFalse, reason: 'owner locked at once');
      await expectLater(mode.disable(), throwsA(isA<FormatException>()));
      expect(await lock.unlock('2468'), isTrue);
      await mode.disable();
      expect(mode.active.value, isFalse);
      expect(await DeviceSettings(db).read(WorkerMode.key), {
        'version': 1,
        'on': false,
      });

      // A damaged row reads as worker mode on (never shows money by mistake).
      for (final bad in [
        {'version': 1, 'on': 'no'},
        {'version': 2, 'on': false},
        {'on': false},
      ]) {
        final other = AppDatabase(NativeDatabase.memory());
        await DeviceSettings(other).write(WorkerMode.key, bad);
        expect(await WorkerMode.of(other).load(), isTrue, reason: '$bad');
        await other.close();
      }
      await db.close();
    },
  );

  for (final (name, size) in [
    ('390', const Size(390, 844)),
    ('desktop', const Size(1280, 800)),
  ]) {
    testWidgets(
      'worker mode at $name: every route shows no money; PIN to leave',
      (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final w = (await t.runAsync(workerFixture))!;
        await t.runAsync(() => WorkerMode.of(w.db).enable());
        final clock = appointmentDay().add(const Duration(hours: 8));

        await t.pumpWidget(
          MaterialApp(
            home: HomePage(storage: w.storage, clock: () => clock),
          ),
        );
        await settle(t);
        expect(k('worker-home'), findsOneWidget);
        for (final owner in [
          'home-new-order',
          'home-orders',
          'home-catalogue',
          'home-debts',
          'home-stock',
          'home-settings',
          'home-designer',
          'home-customers',
          'alert-cheques',
        ]) {
          expect(k(owner), findsNothing, reason: owner);
        }
        expectNoMoney(t, 'home');

        // الطلبيات (read only) → order → preview and appointment.
        await tapK(t, 'worker-orders');
        expectNoMoney(t, 'orders');
        for (final key in ['finance-menu', 'customers', 'new-order']) {
          expect(k(key), findsNothing, reason: key);
        }
        await tapK(t, 'order-${w.f.order}');
        expectNoMoney(t, 'order');
        for (final key in [
          'order-quote',
          'order-production',
          'customer-statement',
          'draw-new-item',
          'add-designs',
          'order-stage',
          'order-new-appointment',
          'owner-money-locked',
          'order-control-locked',
        ]) {
          expect(k(key), findsNothing, reason: key);
        }
        expect(k('order-stage-text'), findsOneWidget);
        await t.tap(find.byTooltip('خيارات البند').first);
        await settle(t);
        expect(find.text('معاينة ملوّنة'), findsOneWidget);
        expect(find.text('إزالة من الطلبية'), findsNothing);
        await t.tap(find.text('معاينة ملوّنة'));
        await settle(t);
        expectNoMoney(t, 'preview');
        await back(t);
        await tapK(t, 'order-next-appointment');
        expectNoMoney(t, 'appointment from order');
        await back(t);
        await back(t);
        await back(t);

        // ورقة القياس: no deposit, no conversion; its order is read only.
        await tapK(t, 'worker-measurements');
        expectNoMoney(t, 'measurements');
        await tapK(t, 'sheet-${w.sheet}');
        expectNoMoney(t, 'measurement sheet');
        for (final key in [
          'deposit-amount',
          'deposit-currency',
          'deposit-method',
          'convert-sheet',
          'record-deposit',
        ]) {
          expect(k(key), findsNothing, reason: key);
        }
        expect(k('add-line'), findsOneWidget, reason: 'measuring stays');
        await tapK(t, 'open-sheet-order');
        expectNoMoney(t, 'order from sheet');
        expect(k('order-quote'), findsNothing);
        await back(t);
        await back(t);
        await back(t);

        // ورقة القص / وضع المنشار.
        await tapK(t, 'worker-cuts');
        expectNoMoney(t, 'cut plans');
        await tapK(t, 'job-${w.f.job.id}');
        expectNoMoney(t, 'saw mode');
        await back(t);
        await back(t);

        // المواعيد.
        await tapK(t, 'worker-appointments');
        expectNoMoney(t, 'appointments');
        await tapK(t, 'appointment-${w.appointment}');
        expectNoMoney(t, 'appointment');
        expect(k('appointment-new-order'), findsNothing);
        await back(t);
        await back(t);
        expect(t.takeException(), isNull, reason: 'no overflow');

        // Leaving needs the owner PIN; a wrong one keeps worker mode.
        await tapK(t, 'worker-exit');
        await t.enterText(k('owner-pin'), '1111');
        await t.testTextInput.receiveAction(TextInputAction.done);
        await settle(t);
        expect(find.text('الرمز غير صحيح.'), findsOneWidget);
        await t.tap(find.text('إلغاء'));
        await settle(t);
        expect(k('worker-home'), findsOneWidget);
        await tapK(t, 'worker-exit');
        await t.enterText(k('owner-pin'), '2468');
        await t.testTextInput.receiveAction(TextInputAction.done);
        await settle(t);
        expect(k('worker-home'), findsNothing);
        expect(k('home-catalogue'), findsOneWidget);
        expect(WorkerMode.of(w.db).active.value, isFalse);
        await t.runAsync(() => w.dir.delete(recursive: true));
        await t.runAsync(w.db.close);
      },
    );
  }

  testWidgets('every money screen checks worker mode through the one helper', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final w = (await t.runAsync(workerFixture))!;
    await t.runAsync(() => WorkerMode.of(w.db).enable());
    final customer = (await t.runAsync(
      () => OrderRepository(w.db).order(w.f.order),
    ))!.customerId;
    final screens = <String, Widget>{
      'debts': DebtsPage(db: w.db),
      'cheques': ChequesPage(db: w.db),
      'cashbox': CashboxPage(db: w.db),
      'statement': StatementPage(db: w.db, customerId: customer),
      'export': ExportPage(db: w.db, folder: w.dir),
      'settings': SettingsPage(storage: w.storage),
      'catalogue': CataloguePage(repository: CatalogueRepository(w.db)),
      'import': CatalogueImportPage(db: w.db, folder: w.dir),
      'price list': PriceListPage(db: w.db),
      'pricing': PricingSettingsPage(repository: QuoteRepository(w.db)),
      'order quote': Scaffold(
        body: OrderQuotePage(
          db: w.db,
          orderId: w.f.order,
          customerName: 'أبو محمد',
        ),
      ),
      'money section': Scaffold(
        body: OrderMoneySection(db: w.db, orderId: w.f.order),
      ),
      'control section': Scaffold(
        body: OrderControlSection(db: w.db, orderId: w.f.order),
      ),
    };
    // Even with the owner screens unlocked on this device.
    await t.runAsync(() => OwnerLock.of(w.db).unlock('2468'));
    for (final MapEntry(key: name, value: page) in screens.entries) {
      await t.pumpWidget(MaterialApp(home: page));
      await settle(t);
      expect(k('worker-blocked'), findsOneWidget, reason: name);
      for (final text in screenTexts(t)) {
        for (final word in moneyWords) {
          expect(text.contains(word), isFalse, reason: '$name: $text');
        }
      }
    }
    await t.runAsync(() => w.dir.delete(recursive: true));
    await t.runAsync(w.db.close);
  });

  testWidgets('settings: worker mode needs a PIN, then opens the worker home', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_worker_settings'),
    ))!;
    final storage = AppStorage(
      repo,
      BackupService(repo, Directory('${dir.path}/backups')),
    );
    await t.pumpWidget(MaterialApp(home: HomePage(storage: storage)));
    await settle(t);
    await tapK(t, 'home-settings');
    await tapK(t, 'worker-mode-on');
    expect(k('worker-mode-error'), findsOneWidget, reason: 'no PIN yet');
    expect(WorkerMode.of(db).active.value, isFalse);

    await t.runAsync(() async {
      await OwnerLock.of(db).setPin('2468');
      OwnerLock.of(db).lock();
    });
    await tapK(t, 'worker-mode-on');
    await t.enterText(k('owner-pin'), '2468');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(k('worker-home'), findsOneWidget);
    expect(OwnerLock.of(db).unlockedThisSession, isFalse);
    expect(t.takeException(), isNull);
    await t.runAsync(() => dir.delete(recursive: true));
    await t.runAsync(db.close);
  });
}
