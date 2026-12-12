import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/device_settings.dart';
import 'package:pvc_diamond/data/home_alerts.dart';
import 'package:pvc_diamond/data/measurement_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/stock_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/features/catalogue/catalogue_page.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/features/home/home_page.dart';
import 'package:pvc_diamond/features/orders/order_page.dart';
import 'package:pvc_diamond/features/stock/stock_pages.dart';
import 'package:pvc_diamond/main.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/features/help/help_widgets.dart';

import 'finance_test.dart' show setup, syp;
import 'orders_test.dart' show snapshot;
import 'finance_ui_test.dart' show app, enter, inside;
import 'orders_ui_test.dart' show k, tapK;
import 'stock_test.dart' show stockSettings, twoDesignPlans, white;
import 'windows_findings_ui_test.dart' show phone, settle;

String hex(List<int> b) =>
    b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();

/// TEST-ONLY: two pending cheques due inside the 7-day window (one overdue),
/// one outside it, one cashed; stock F below its minimum; one confirmed and
/// one unconfirmed cut plan.
Future<(AppDatabase, int)> alertFixture() async {
  final (db, repo, o, _) = await setup();
  await repo.setManualTotal(o, syp(10000000));
  Future<int> cheque(DateTime due) => repo.receive(
    o,
    amount: syp(100000),
    method: 'cheque',
    date: DateTime(2027, 1, 1),
    chequeNumber: '${due.day}',
    chequeBank: 'بنك',
    chequeDue: due,
  );
  await cheque(DateTime(2027, 1, 8)); // in 3 days
  await cheque(DateTime(2027, 1, 2)); // overdue: still due
  await cheque(DateTime(2027, 1, 20)); // later
  final cashed = await cheque(DateTime(2027, 1, 6));
  await repo.setChequeStatus(cashed, 'cashed');
  final production = ProductionRepository(db);
  await production.saveSettings(stockSettings());
  await StockRepository(db).setMinimum(white, UsageUnit.metre, 60000);
  final done = await production.ensureJob('a', twoDesignPlans(const []));
  await production.confirm(done);
  await production.ensureJob('b', twoDesignPlans(const []));
  return (db, o);
}

final now = DateTime(2027, 1, 5, 10);

void main() {
  test('sha256 matches the FIPS 180-4 test vectors', () {
    expect(
      hex(sha256(const [])),
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    );
    expect(
      hex(sha256(utf8.encode('abc'))),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(
      hex(
        sha256(
          utf8.encode(
            'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
          ),
        ),
      ),
      '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
    );
  });

  test(
    'owner PIN: stored salted hash, not the PIN; once per session',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final lock = OwnerLock.of(db);
      expect(await lock.isOpen(), isTrue, reason: 'no PIN: as today');
      expect(() => lock.setPin('123'), throwsFormatException);
      expect(() => lock.setPin('123456789'), throwsFormatException);
      expect(() => lock.setPin('12a4'), throwsFormatException);
      await lock.setPin('٤٨٢٩'); // Arabic-Indic digits = 4829
      final raw =
          (await db
                  .customSelect(
                    "SELECT json FROM device_settings WHERE key='owner_pin'",
                  )
                  .getSingle())
              .read<String>('json');
      expect(raw, isNot(contains('4829')));
      expect(raw, isNot(contains('٤٨٢٩')));
      final stored = jsonDecode(raw) as Map<String, Object?>;
      expect(stored['hash'], isNot('4829'));
      expect((stored['hash']! as String).length, 64);
      expect(base64Decode(stored['salt']! as String).length, 16);

      // A new session (same database, lock state reset) must ask again.
      lock.lock();
      expect(await lock.isOpen(), isFalse);
      expect(await lock.unlock('0000'), isFalse);
      expect(await lock.isOpen(), isFalse);
      expect(await lock.unlock('4829'), isTrue);
      expect(await lock.isOpen(), isTrue);

      // Changing needs the current PIN; the salt changes every time.
      lock.lock();
      expect(() => lock.setPin('1111', current: '9999'), throwsFormatException);
      await lock.setPin('1111', current: '4829');
      lock.lock();
      expect(await lock.unlock('4829'), isFalse);
      expect(await lock.unlock('1111'), isTrue);
      await lock.removePin('1111');
      lock.lock();
      expect(await lock.isOpen(), isTrue);

      // The PIN never enters a backup.
      await lock.setPin('2468');
      final dir = await Directory.systemTemp.createTemp('pvc_pin_backup');
      final f = await BackupService(DesignRepository(db), dir).create();
      final text = await File(f.path).readAsString();
      expect(text, isNot(contains('owner_pin')));
      expect(text, isNot(contains('device_settings')));
      await dir.delete(recursive: true);
      await db.close();
    },
  );

  test('home alerts count cheques within 7 days, stock, unconfirmed', () async {
    final (db, _) = await alertFixture();
    final a = await HomeAlerts.load(db, now);
    expect(a.chequesDue, 2);
    expect(a.stockBelowMinimum, 1);
    expect(a.unconfirmedCutJobs, 1);
    await db.close();
  });

  testWidgets('home: three buttons, links and alert counts at 390 wide', (
    t,
  ) async {
    phone(t);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_home'),
    ))!;
    final (db, _) = (await t.runAsync(alertFixture))!;
    // A workshop past its first launch: the first-run tour (tested in
    // help_tour_test.dart) was already seen on this device.
    await t.runAsync(
      () => DeviceSettings(db).write(tourSettingKey, {'closed': 'finished'}),
    );
    final repo = DesignRepository(db);
    final storage = AppStorage(repo, BackupService(repo, dir));
    await t.pumpWidget(
      DiamondApp(
        storage: storage,
        home: HomePage(storage: storage, clock: () => now),
      ),
    );
    await settle(t);
    for (final key in ['home-new-order', 'home-orders', 'home-catalogue']) {
      expect(k(key), findsOneWidget);
    }
    for (final key in [
      'home-customers',
      'home-debts',
      'home-stock',
      'home-settings',
    ]) {
      expect(k(key), findsOneWidget);
    }
    expect(inside('alert-cheques', ': 2'), findsOneWidget);
    expect(inside('alert-stock', ': 1'), findsOneWidget);
    expect(inside('alert-cuts', ': 1'), findsOneWidget);
    expect(t.takeException(), isNull, reason: 'no overflow at 390 px');

    // Tap → the screen.
    await tapK(t, 'alert-cuts');
    expect(find.text('خطط قص غير مؤكدة'), findsOneWidget);
    expect(find.textContaining('مقصوص 0 من'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await settle(t);

    // «طلبية جديدة» = the new-order dialog, then the order page.
    await tapK(t, 'home-new-order');
    await enter(t, 'customer-search', 'أبو');
    await t.tap(find.text('أبو محمد').last);
    await settle(t);
    await enter(t, 'new-order-title', 'مطبخ البيت');
    await tapK(t, 'create-order');
    expect(find.byType(OrderPage), findsOneWidget);
    expect(find.text('مطبخ البيت'), findsWidgets);
    expect(k('draw-new-item'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
  });

  testWidgets('home at desktop width: three buttons in one row', (t) async {
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const DiamondApp());
    await settle(t);
    final ys = {
      for (final key in ['home-new-order', 'home-orders', 'home-catalogue'])
        t.getCenter(k(key)).dy,
    };
    expect(ys.length, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'PIN guards stocktake, owner money and catalogue; asked once per session',
    (t) async {
      phone(t);
      final (db, o) = (await t.runAsync(() async {
        final r = await alertFixture();
        await OwnerLock.of(r.$1).setPin('4829');
        OwnerLock.of(r.$1).lock();
        return r;
      }))!;

      // Stocktake refuses without the PIN.
      await t.pumpWidget(app(StockItemPage(db: db, stockKey: white)));
      await settle(t);
      await tapK(t, 'stocktake');
      expect(k('owner-pin'), findsOneWidget);
      await t.tap(find.text('إلغاء').last);
      await settle(t);
      expect(k('stocktake-count'), findsNothing, reason: 'refused');
      await tapK(t, 'stocktake');
      await enter(t, 'owner-pin', '1234');
      await tapK(t, 'owner-pin-ok');
      expect(find.text('الرمز غير صحيح.'), findsOneWidget);
      await tapK(t, 'forgot-pin');
      expect(find.textContaining('لا يوجد باب خلفي'), findsOneWidget);
      await t.tap(find.text('فهمت'));
      await settle(t);
      await enter(t, 'owner-pin', '٤٨٢٩');
      await tapK(t, 'owner-pin-ok');
      expect(k('stocktake-count'), findsOneWidget, reason: 'accepted');
      await t.tap(find.text('إلغاء').last);
      await settle(t);

      // Same session: no second question, on any guarded screen.
      await tapK(t, 'stocktake');
      expect(k('owner-pin'), findsNothing);
      expect(k('stocktake-count'), findsOneWidget);
      await t.tap(find.text('إلغاء').last);
      await settle(t);

      // New session: the owner money section of an order is locked.
      OwnerLock.of(db).lock();
      final repo = DesignRepository(db);
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_pin_ui'),
      ))!;
      final storage = AppStorage(repo, BackupService(repo, dir));
      await t.pumpWidget(app(OrderPage(storage: storage, orderId: o)));
      await settle(t);
      await tapK(t, 'owner-money-locked');
      expect(k('owner-pin'), findsOneWidget);
      await t.tap(find.text('إلغاء').last);
      await settle(t);
      expect(k('owner-money'), findsNothing, reason: 'still locked');
      await tapK(t, 'owner-money-locked');
      await enter(t, 'owner-pin', '4829');
      await tapK(t, 'owner-pin-ok');
      expect(k('owner-money'), findsOneWidget);

      // Catalogue editing in a new session: refused, then accepted once.
      OwnerLock.of(db).lock();
      await t.pumpWidget(
        app(CataloguePage(repository: CatalogueRepository(db))),
      );
      await settle(t);
      await t.tap(find.text('إضافة شركة'));
      await settle(t);
      expect(k('owner-pin'), findsOneWidget);
      await t.tap(find.text('إلغاء').last);
      await settle(t);
      expect(find.text('إضافة شركة'), findsOneWidget);
      expect(OwnerLock.of(db).unlockedThisSession, isFalse);

      await t.pumpWidget(const SizedBox());
      await t.runAsync(() async {
        await db.close();
        await dir.delete(recursive: true);
      });
    },
  );

  testWidgets('order page: «رسم بند جديد» saves a new design into the order', (
    t,
  ) async {
    phone(t);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_draw_item'),
    ))!;
    final (db, o) = (await t.runAsync(() async {
      final (db, _, o, _) = await setup();
      return (db, o);
    }))!;
    final repo = DesignRepository(db);
    final storage = AppStorage(repo, BackupService(repo, dir));
    await t.pumpWidget(app(OrderPage(storage: storage, orderId: o)));
    await settle(t);
    await tapK(t, 'draw-new-item');
    await tapK(t, 'pick-product-window');
    await enter(t, 'new-item-location', 'مطبخ');
    await tapK(t, 'start-new-item');
    expect(find.textContaining('بند جديد'), findsWidgets);
    expect(k('library'), findsNothing, reason: 'order mode');
    await tapK(t, 'save');
    // Title dialog of a new design.
    await t.tap(find.text('حفظ').last);
    await settle(t);
    expect(find.byType(OrderPage), findsOneWidget, reason: 'back to order');
    final lines = (await t.runAsync(() => OrderRepository(db).lines(o)))!;
    expect(lines.length, 2);
    expect(lines.last.location, 'مطبخ');
    expect(lines.last.widthMm, 1200);
    expect(
      (await t.runAsync(() => repo.load(lines.last.designId)))!.$2.result,
      isNotNull,
    );
    // No draft was written by the order-mode designer.
    final drafts = (await t.runAsync(
      () => db
          .customSelect("SELECT * FROM workshop_records WHERE key='draft'")
          .get(),
    ))!;
    expect(drafts, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
  });

  test(
    'migration 7 to 8 on a file keeps data and adds device_settings',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_7to8');
      final file = File('${dir.path}/db.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      final design = await DesignRepository(
        db,
      ).create('محفوظ', snapshot(1500, 1500));
      final orders = OrderRepository(db);
      final c = await orders.createCustomer(name: 'زبون');
      final o = await orders.createOrder(customerId: c, title: 'طلبية');
      await orders.addDesign(o, design, location: 'صالون');
      await db.customStatement('DROP TABLE device_settings');
      await db.customStatement('DROP TABLE measurement_sheets');
      await db.customStatement('PRAGMA user_version=7');
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      expect((await DesignRepository(db).load(design)).$1, 'محفوظ');
      expect((await OrderRepository(db).lines(o)).single.location, 'صالون');
      expect(await OwnerLock.of(db).isOpen(), isTrue);
      await OwnerLock.of(db).setPin('4829');
      expect(await OwnerLock.of(db).hasPin(), isTrue);
      expect(await MeasurementRepository(db).isEmpty(), isTrue);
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
}
