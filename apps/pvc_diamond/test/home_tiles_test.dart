import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/device_settings.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/features/help/help_widgets.dart';
import 'package:pvc_diamond/features/home/home_page.dart';
import 'package:pvc_diamond/features/orders/order_page.dart';
import 'package:pvc_diamond/main.dart';

import 'home_owner_test.dart' show alertFixture, now;
import 'orders_ui_test.dart' show k, tapK;
import 'windows_findings_ui_test.dart' show settle;

Future<void> _pump(WidgetTester t, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final dir = (await t.runAsync(
    () => Directory.systemTemp.createTemp('pvc_tiles'),
  ))!;
  final (db, _) = (await t.runAsync(alertFixture))!;
  await t.runAsync(
    () => DeviceSettings(db).write(tourSettingKey, {'closed': 'finished'}),
  );
  final repo = DesignRepository(db);
  final storage = AppStorage(repo, BackupService(repo, dir));
  addTearDown(() async {
    await t.runAsync(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
  });
  await t.pumpWidget(
    DiamondApp(
      storage: storage,
      home: HomePage(storage: storage, clock: () => now),
    ),
  );
  await settle(t);
}

void main() {
  testWidgets('desktop: menu bar, start panel with recent orders, tiles', (
    t,
  ) async {
    await _pump(t, const Size(1366, 900));
    expect(k('home-menu-bar'), findsOneWidget);
    expect(k('home-start-panel'), findsOneWidget);
    expect(find.text('ابدأ'), findsOneWidget);
    expect(find.text('السابق'), findsOneWidget);
    for (final key in [
      'home-new-order',
      'home-orders',
      'home-designer',
      'home-catalogue',
      'home-measurements',
      'home-appointments',
      'home-customers',
      'home-cuts',
      'home-stock',
      'home-debts',
      'home-settings',
      'home-help',
      'home-about',
    ]) {
      expect(k(key), findsOneWidget, reason: key);
    }
    // Today's counts on the tiles: one unconfirmed cut plan, two cheques.
    expect(
      find.descendant(of: k('home-cuts'), matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: k('home-debts'), matching: find.text('2')),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);

    // A recent order opens the order.
    final recent = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('recent-order-'),
    );
    expect(recent, findsOneWidget);
    await t.tap(recent);
    await settle(t);
    expect(find.byType(OrderPage), findsOneWidget);
  });

  testWidgets('a «قريباً» tile explains itself and its plan task', (t) async {
    await _pump(t, const Size(1366, 900));
    await tapK(t, 'home-updates');
    await settle(t);
    expect(find.textContaining('W4.11'), findsOneWidget);
    await t.tap(find.text('حسناً'));
    await settle(t);
  });

  testWidgets('help tile opens the home help', (t) async {
    await _pump(t, const Size(1366, 900));
    await tapK(t, 'home-help');
    await settle(t);
    expect(find.byType(HelpPage), findsOneWidget);
  });

  testWidgets('phone: tiles in two columns, no menu bar, no overflow', (
    t,
  ) async {
    await _pump(t, const Size(360, 780));
    expect(k('home-menu-bar'), findsNothing);
    expect(k('home-start-panel'), findsNothing);
    expect(k('home-new-order'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
