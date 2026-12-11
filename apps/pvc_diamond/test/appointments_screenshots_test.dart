import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/app/theme.dart';
import 'package:pvc_diamond/data/appointments.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/features/appointments/appointments_page.dart';

import 'preview_helpers.dart' show loadRealFonts;
import 'windows_findings_ui_test.dart' show settle;

/// Writes the calendar screenshots in docs/screenshots/. Off in the normal
/// test run; run with `flutter test --no-pub --dart-define=SCREENSHOTS=true
/// test/appointments_screenshots_test.dart`.
const _enabled = bool.fromEnvironment('SCREENSHOTS');

void main() {
  for (final (file, size, ratio, week) in [
    ('appointments-phone-390.png', const Size(390, 844), 2.0, false),
    ('appointments-desktop-1280.png', const Size(1280, 800), 1.0, true),
  ]) {
    testWidgets('screenshot $file', skip: !_enabled, (t) async {
      t.view.physicalSize = size * ratio;
      t.view.devicePixelRatio = ratio;
      addTearDown(t.view.reset);
      await t.runAsync(loadRealFonts);
      final now = DateTime(2027, 2, 10, 8);
      final db = AppDatabase(NativeDatabase.memory());
      await t.runAsync(() async {
        final orders = OrderRepository(db);
        final repo = AppointmentRepository(db, clock: () => now);
        Future<int> order(String customer, String title) async =>
            orders.createOrder(
              customerId: await orders.createCustomer(name: customer),
              title: title,
            );
        final a = await order('أبو محمد', 'بيت المزة');
        final b = await order('أم خالد', 'شقة ركن الدين');
        final c = await order('أبو سامر', 'محل المالكي');
        for (final (o, kind, start, minutes, team) in [
          (b, AppointmentKind.measure, DateTime(2027, 2, 10, 17), 60, ''),
          (
            a,
            AppointmentKind.install,
            DateTime(2027, 2, 13, 9),
            180,
            'فريق سامي',
          ),
          (
            b,
            AppointmentKind.delivery,
            DateTime(2027, 2, 13, 11),
            60,
            'فريق سامي',
          ),
          (
            c,
            AppointmentKind.install,
            DateTime(2027, 2, 15, 10),
            240,
            'فريق رامي',
          ),
          (c, AppointmentKind.measure, DateTime(2027, 2, 22, 12), 60, ''),
        ]) {
          await repo.create(
            orderId: o,
            kind: kind,
            startsAt: start,
            durationMinutes: minutes,
            team: team,
          );
        }
      });
      const key = ValueKey('shot');
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: AppointmentsPage(db: db, clock: () => now),
          ),
        ),
      );
      await settle(t);
      if (week) {
        await t.tap(find.text('أسبوع'));
        await settle(t);
        await t.tap(find.byKey(const ValueKey('appointments-next')));
        await settle(t);
      } else {
        await t.tap(find.byKey(const ValueKey('day-2027-02-13')));
        await settle(t);
      }
      final boundary = t.renderObject(find.byKey(key)) as RenderRepaintBoundary;
      final bytes = (await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: ratio);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.buffer.asUint8List();
      }))!;
      final out = File('../../docs/screenshots/$file');
      await t.runAsync(() async {
        await out.parent.create(recursive: true);
        await out.writeAsBytes(bytes);
      });
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    });
  }
}
