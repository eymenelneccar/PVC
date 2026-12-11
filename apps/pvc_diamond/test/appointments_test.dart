import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/appointments.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_preview.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/device_settings.dart';
import 'package:pvc_diamond/data/home_alerts.dart';
import 'package:pvc_diamond/data/measurement_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/documents/appointment_pdf.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/features/appointments/appointments_page.dart';
import 'package:pvc_diamond/features/help/help_widgets.dart'
    show tourSettingKey;
import 'package:pvc_diamond/features/home/home_page.dart';
import 'package:pvc_diamond/features/measurements/measurement_pages.dart';
import 'package:pvc_diamond/features/orders/order_page.dart';

import 'finance_ui_test.dart' show app, enter, inside;
import 'orders_test.dart' show snapshot;
import 'orders_ui_test.dart' show k, tapK;
import 'pdf_text.dart';
import 'windows_findings_ui_test.dart' show phone, settle;

/// Wednesday 10 February 2027, 8:00 (the workshop's "now" in these tests).
final now = DateTime(2027, 2, 10, 8);

class Setup {
  Setup(this.db, this.repo, this.order, this.customer, this.other);
  final AppDatabase db;
  final AppointmentRepository repo;
  final int order;
  final int customer;
  final int other;
}

Future<Setup> setUp() async {
  final db = AppDatabase(NativeDatabase.memory());
  final orders = OrderRepository(db);
  final c = await orders.createCustomer(
    name: 'أبو محمد',
    phone: '0933111222',
    address: 'المزة، جانب الجامع',
  );
  final o = await orders.createOrder(customerId: c, title: 'بيت المزة');
  final c2 = await orders.createCustomer(name: 'أم خالد');
  final o2 = await orders.createOrder(customerId: c2, title: 'شقة ركن الدين');
  return Setup(db, AppointmentRepository(db, clock: () => now), o, c, o2);
}

Appointment probe(
  DateTime start,
  int minutes, {
  String team = 'فريق سامي',
  int id = 0,
  AppointmentStatus status = AppointmentStatus.upcoming,
}) => Appointment(
  id: id,
  orderId: 1,
  kind: AppointmentKind.install,
  startsAt: start,
  durationMinutes: minutes,
  team: team,
  address: '',
  notes: '',
  status: status,
  createdAt: now,
  updatedAt: now,
);

void main() {
  group('calendar helpers', () {
    test('Saturday-first weeks and Arabic month and day names', () {
      // 13 Feb 2027 is a Saturday, 19 Feb a Friday.
      expect(saturdayIndex(DateTime(2027, 2, 13)), 0);
      expect(saturdayIndex(DateTime(2027, 2, 19)), 6);
      expect(weekStart(DateTime(2027, 2, 19, 15)), DateTime(2027, 2, 13));
      expect(weekStart(DateTime(2027, 2, 13)), DateTime(2027, 2, 13));
      expect(weekStart(DateTime(2027, 3, 2)), DateTime(2027, 2, 27));
      expect(dayLabel(DateTime(2027, 2, 13)), 'السبت 13 شباط 2027');
      expect(dayLabel(DateTime(2027, 12, 3)), 'الجمعة 3 كانون الأول 2027');
      expect(timeLabel(DateTime(2027, 2, 13, 9, 30)), '9:30 صباحاً');
      expect(timeLabel(DateTime(2027, 2, 13, 16)), '4:00 مساءً');
      expect(timeLabel(DateTime(2027, 2, 13, 12, 15)), '12:15 مساءً');
      expect(durationLabel(90), 'ساعة ونص');
      expect(durationLabel(120), 'ساعتين');
      expect(durationLabel(480), '8 ساعات');
      expect(arabicMonths, hasLength(12));
      expect(arabicWeekdays.first, 'السبت');
    });

    test('overlap: same team, upcoming, times crossing', () {
      final a = probe(DateTime(2027, 2, 13, 9), 120, id: 1);
      expect(clash(a, probe(DateTime(2027, 2, 13, 10), 60)), isTrue);
      expect(
        clash(a, probe(DateTime(2027, 2, 13, 10), 60, team: ' فريق   سامي ')),
        isTrue,
        reason: 'extra spaces do not make another team',
      );
      // Back to back is not an overlap.
      expect(clash(a, probe(DateTime(2027, 2, 13, 11), 60)), isFalse);
      expect(clash(a, probe(DateTime(2027, 2, 13, 8), 60)), isFalse);
      expect(
        clash(a, probe(DateTime(2027, 2, 13, 10), 60, team: 'فريق رامي')),
        isFalse,
      );
      expect(clash(a, probe(DateTime(2027, 2, 13, 10), 60, team: '')), isFalse);
      expect(
        clash(
          a,
          probe(
            DateTime(2027, 2, 13, 10),
            60,
            status: AppointmentStatus.postponed,
          ),
        ),
        isFalse,
      );
      expect(clash(a, a), isFalse);
    });
  });

  group('appointment storage', () {
    test('create, edit, status, lists, next, alerts and delete with the '
        'order', () async {
      final s = await setUp();
      final id = await s.repo.create(
        orderId: s.order,
        kind: AppointmentKind.install,
        startsAt: DateTime(2027, 2, 13, 9, 30),
        durationMinutes: 180,
        team: ' فريق سامي ',
        address: 'المزة',
        notes: 'الطابق الثالث',
      );
      final v = await s.repo.view(id);
      expect(v.customerName, 'أبو محمد');
      expect(v.orderTitle, 'بيت المزة');
      expect(v.appointment.team, 'فريق سامي');
      expect(v.appointment.startsAt, DateTime(2027, 2, 13, 9, 30));
      expect(v.appointment.endsAt, DateTime(2027, 2, 13, 12, 30));
      expect(v.appointment.status, AppointmentStatus.upcoming);
      // Stored as the workshop's wall-clock time.
      final raw = await s.db
          .customSelect('SELECT starts_at FROM appointments')
          .getSingle();
      expect(raw.data['starts_at'], '2027-02-13T09:30');

      await s.repo.update(
        id,
        orderId: s.order,
        kind: AppointmentKind.delivery,
        startsAt: DateTime(2027, 2, 14, 16),
        durationMinutes: 60,
        team: 'فريق رامي',
        address: 'المزة',
        notes: '',
        status: AppointmentStatus.postponed,
      );
      var e = (await s.repo.view(id)).appointment;
      expect(e.kind, AppointmentKind.delivery);
      expect(e.startsAt, DateTime(2027, 2, 14, 16));
      expect(e.status, AppointmentStatus.postponed);
      await s.repo.setStatus(id, AppointmentStatus.done);
      e = (await s.repo.view(id)).appointment;
      expect(e.status, AppointmentStatus.done);

      // Today (10 Feb) and tomorrow; a done one is not counted.
      final today = await s.repo.create(
        orderId: s.order,
        kind: AppointmentKind.measure,
        startsAt: DateTime(2027, 2, 10, 17),
        durationMinutes: 60,
      );
      await s.repo.create(
        orderId: s.other,
        kind: AppointmentKind.install,
        startsAt: DateTime(2027, 2, 11, 9),
        durationMinutes: 120,
      );
      await s.repo.create(
        orderId: s.other,
        kind: AppointmentKind.delivery,
        startsAt: DateTime(2027, 2, 11, 23, 59),
        durationMinutes: 30,
      );
      await s.repo.create(
        orderId: s.other,
        kind: AppointmentKind.delivery,
        startsAt: DateTime(2027, 2, 12),
        durationMinutes: 30,
      );
      expect(await s.repo.soon(now), (today: 1, tomorrow: 2));
      final alerts = await HomeAlerts.load(s.db, now);
      expect(alerts.appointmentsToday, 1);
      expect(alerts.appointmentsTomorrow, 2);

      final week = await s.repo.between(
        DateTime(2027, 2, 6),
        DateTime(2027, 2, 13),
      );
      expect(week.map((v) => v.appointment.startsAt.day), [10, 11, 11, 12]);
      expect((await s.repo.nextForOrder(s.order))!.id, today);
      await s.repo.setStatus(today, AppointmentStatus.done);
      expect(await s.repo.nextForOrder(s.order), isNull);

      // Validation.
      await expectLater(
        s.repo.create(
          orderId: 999,
          kind: AppointmentKind.install,
          startsAt: now,
          durationMinutes: 60,
        ),
        throwsFormatException,
      );
      for (final m in [10, 24 * 60 + 1]) {
        await expectLater(
          s.repo.create(
            orderId: s.order,
            kind: AppointmentKind.install,
            startsAt: now,
            durationMinutes: m,
          ),
          throwsFormatException,
        );
      }
      await expectLater(
        s.repo.create(
          orderId: s.order,
          kind: AppointmentKind.install,
          startsAt: now,
          durationMinutes: 60,
          team: 'x' * 81,
        ),
        throwsFormatException,
      );

      // Deleting the order deletes its appointments.
      await OrderRepository(s.db).deleteOrder(s.order);
      expect(await s.repo.forOrder(s.order), isEmpty);
      expect(await s.repo.forOrder(s.other), hasLength(3));
      await s.db.close();
    });

    test(
      'clashes: the warning finds the other appointment, never blocks',
      () async {
        final s = await setUp();
        final first = await s.repo.create(
          orderId: s.order,
          kind: AppointmentKind.install,
          startsAt: DateTime(2027, 2, 13, 9),
          durationMinutes: 180,
          team: 'فريق سامي',
        );
        final found = await s.repo.clashes(
          probe(DateTime(2027, 2, 13, 11), 120, team: 'فريق سامي'),
        );
        expect(found.map((v) => v.id), [first]);
        final second = await s.repo.create(
          orderId: s.other,
          kind: AppointmentKind.install,
          startsAt: DateTime(2027, 2, 13, 11),
          durationMinutes: 120,
          team: 'فريق سامي',
        );
        final day = await s.repo.between(
          DateTime(2027, 2, 13),
          DateTime(2027, 2, 14),
        );
        expect(AppointmentRepository.clashing(day), {first, second});
        await s.repo.setStatus(second, AppointmentStatus.postponed);
        expect(
          AppointmentRepository.clashing(
            await s.repo.between(DateTime(2027, 2, 13), DateTime(2027, 2, 14)),
          ),
          isEmpty,
        );
        await s.db.close();
      },
    );

    testWidgets('share text and card: no prices, no notes', (t) async {
      final s = (await t.runAsync(setUp))!;
      final id = (await t.runAsync(
        () => s.repo.create(
          orderId: s.order,
          kind: AppointmentKind.install,
          startsAt: DateTime(2027, 2, 13, 9, 30),
          durationMinutes: 180,
          team: 'فريق سامي',
          address: 'المزة، جانب الجامع',
          notes: 'المفتاح عند الناطور',
        ),
      ))!;
      final v = (await t.runAsync(() => s.repo.view(id)))!;
      expect(
        appointmentShareText(v),
        'مرحباً أبو محمد،\n'
        'موعد تركيب شبابيكم يوم السبت 13 شباط 2027 الساعة 9:30 صباحاً.\n'
        'العنوان: المزة، جانب الجامع',
      );
      final pdf = (await t.runAsync(
        () async => buildAppointmentPdf(v, await PdfFonts.load()),
      ))!;
      final text = squash(normalizeArabicForms(pdfText(pdf)));
      expect(text, contains(squash('موعد تركيب')));
      expect(text, contains(squash('9:30')));
      expect(text, isNot(contains(squash('الناطور'))));
      expect(text, isNot(contains(squash('فريق سامي'))));
      await t.runAsync(s.db.close);
    });

    test('backup 11 round trip; strict; older files refused while '
        'appointments exist', () async {
      final s = await setUp();
      final dir = await Directory.systemTemp.createTemp('pvc_appt_bk');
      final a = await s.repo.create(
        orderId: s.order,
        kind: AppointmentKind.install,
        startsAt: DateTime(2027, 2, 13, 9, 30),
        durationMinutes: 180,
        team: 'فريق سامي',
        address: 'المزة',
        notes: 'الطابق الثالث',
      );
      await s.repo.create(
        orderId: s.other,
        kind: AppointmentKind.measure,
        startsAt: DateTime(2027, 2, 14, 10),
        durationMinutes: 60,
        status: AppointmentStatus.postponed,
      );
      final backups = BackupService(
        DesignRepository(s.db),
        Directory('${dir.path}/backups'),
      );
      final file = await backups.create();
      final doc = jsonDecode(await File(file.path).readAsString()) as Map;
      expect(doc['version'], backupFormatVersion);
      expect(doc['appointments'], hasLength(2));

      final db2 = AppDatabase(NativeDatabase.memory());
      final b2 = BackupService(
        DesignRepository(db2),
        Directory('${dir.path}/backups2'),
      );
      await b2.restore(file.path);
      final repo2 = AppointmentRepository(db2);
      Future<String> dump(AppointmentRepository r) async =>
          jsonEncode(await r.exportRows());
      expect(await dump(repo2), await dump(s.repo));
      expect((await repo2.view(a)).customerName, 'أبو محمد');

      Future<void> refused(void Function(Map doc) change) async {
        final bad = jsonDecode(await File(file.path).readAsString()) as Map;
        change(bad);
        final f = File('${dir.path}/bad.json')
          ..writeAsStringSync(jsonEncode(bad));
        await expectLater(b2.restore(f.path), throwsFormatException);
        expect(await dump(repo2), await dump(s.repo));
      }

      Map first(Map d) => (d['appointments'] as List).first as Map;
      await refused((d) => first(d)['x'] = 1);
      await refused((d) => first(d)['orderId'] = 999);
      await refused((d) => first(d)['startsAt'] = '2027-02-30T09:30');
      await refused((d) => first(d)['startsAt'] = '2027-02-13 09:30');
      await refused((d) => first(d)['durationMinutes'] = 5);
      await refused((d) => first(d)['kind'] = 'party');
      await refused((d) => first(d)['status'] = 'cancelled');
      await refused((d) => (d['appointments'] as List).add(Map.of(first(d))));
      await refused((d) => d.remove('appointments'));

      // A version-10 file would delete the appointments: refused.
      final old = jsonDecode(await File(file.path).readAsString()) as Map;
      old['version'] = 10;
      (old['stock'] as Map).remove('cancellations'); // added in 12
      old.remove('appointments');
      final oldFile = File('${dir.path}/old.json')
        ..writeAsStringSync(jsonEncode(old));
      await expectLater(
        b2.restore(oldFile.path),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('المواعيد'),
          ),
        ),
      );
      // On a device without appointments it restores.
      final db3 = AppDatabase(NativeDatabase.memory());
      final b3 = BackupService(
        DesignRepository(db3),
        Directory('${dir.path}/backups3'),
      );
      await b3.restore(oldFile.path);
      expect(await AppointmentRepository(db3).isEmpty(), isTrue);
      expect(await OrderRepository(db3).orders(), hasLength(2));

      await s.db.close();
      await db2.close();
      await db3.close();
      await dir.delete(recursive: true);
    });

    test(
      'migration 9 to 10 on a file keeps data and adds appointments',
      () async {
        final dir = await Directory.systemTemp.createTemp('pvc_9to10');
        final file = File('${dir.path}/db.sqlite');
        var db = AppDatabase(NativeDatabase(file));
        final design = await DesignRepository(
          db,
        ).create('محفوظ', snapshot(1500, 1500));
        await DesignPreviewRepository(
          db,
        ).save(design, DesignPreview(inside: ProfileColour.walnut));
        final orders = OrderRepository(db);
        final c = await orders.createCustomer(name: 'زبون', address: 'دمر');
        final o = await orders.createOrder(customerId: c, title: 'طلبية');
        await orders.addDesign(o, design, location: 'صالون');
        final sheets = MeasurementRepository(
          db,
          photos: Directory('${dir.path}/p'),
        );
        expect(await sheets.isEmpty(), isTrue);
        await db.customStatement('DROP TABLE appointments');
        await db.customStatement('PRAGMA user_version=9');
        await db.close();

        db = AppDatabase(NativeDatabase(file));
        expect((await DesignRepository(db).load(design)).$1, 'محفوظ');
        expect(
          (await DesignPreviewRepository(db).load(design)).inside,
          ProfileColour.walnut,
        );
        expect((await OrderRepository(db).lines(o)).single.location, 'صالون');
        final repo = AppointmentRepository(db);
        expect(await repo.isEmpty(), isTrue);
        await repo.create(
          orderId: o,
          kind: AppointmentKind.install,
          startsAt: DateTime(2027, 3, 1, 9),
          durationMinutes: 120,
        );
        expect(await repo.forOrder(o), hasLength(1));
        expect(
          (await db.customSelect('PRAGMA user_version').getSingle())
              .data
              .values
              .single,
          db.schemaVersion,
        );
        // 10 when written; AGENT-016 adds schema 11 on top.
        expect(db.schemaVersion, greaterThanOrEqualTo(10));
        await db.close();
        await dir.delete(recursive: true);
      },
    );
  });

  group('appointments screens', () {
    Future<Setup> seeded(WidgetTester t) async {
      final s = (await t.runAsync(setUp))!;
      await t.runAsync(() async {
        await s.repo.create(
          orderId: s.order,
          kind: AppointmentKind.install,
          startsAt: DateTime(2027, 2, 13, 9),
          durationMinutes: 180,
          team: 'فريق سامي',
        );
        await s.repo.create(
          orderId: s.other,
          kind: AppointmentKind.delivery,
          startsAt: DateTime(2027, 2, 13, 11),
          durationMinutes: 60,
          team: 'فريق سامي',
        );
        await s.repo.create(
          orderId: s.other,
          kind: AppointmentKind.measure,
          startsAt: DateTime(2027, 2, 10, 17),
          durationMinutes: 60,
        );
      });
      return s;
    }

    for (final (name, size) in [
      ('phone 390', const Size(390, 844)),
      ('desktop', const Size(1280, 800)),
    ]) {
      testWidgets('$name: month and week views, clash mark, no overflow', (
        t,
      ) async {
        if (name.startsWith('phone')) {
          phone(t);
        } else {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
        }
        final s = await seeded(t);
        await t.pumpWidget(app(AppointmentsPage(db: s.db, clock: () => now)));
        await settle(t);
        expect(find.text('شباط 2027'), findsOneWidget);
        // Today's measuring appointment is listed under today.
        expect(find.textContaining('اليوم · الأربعاء 10 شباط'), findsOneWidget);
        expect(find.text('قياس · أم خالد'), findsOneWidget);
        // The month grid starts on Saturday 30 January.
        final first = t.getTopLeft(k('day-2027-01-30'));
        final second = t.getTopLeft(k('day-2027-01-31'));
        expect(first.dy, second.dy);
        expect(first.dx, greaterThan(second.dx), reason: 'RTL: Saturday right');

        await tapK(t, 'day-2027-02-13');
        expect(find.text('تركيب · أبو محمد'), findsOneWidget);
        expect(find.text('تسليم · أم خالد'), findsOneWidget);
        expect(find.byKey(const ValueKey('clash-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('clash-2')), findsOneWidget);

        await tapK(t, 'appointments-next');
        expect(find.text('آذار 2027'), findsOneWidget);
        await tapK(t, 'appointments-prev');
        await tapK(t, 'appointments-prev');
        expect(find.text('كانون الثاني 2027'), findsOneWidget);

        await tapK(t, 'appointments-today');
        await t.tap(find.text('أسبوع'));
        await settle(t);
        expect(find.text('6 – 12 شباط 2027'), findsOneWidget);
        expect(k('day-title-2027-02-06'), findsOneWidget);
        await t.scrollUntilVisible(
          k('day-title-2027-02-12'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tapK(t, 'appointments-next');
        expect(find.text('13 – 19 شباط 2027'), findsOneWidget);
        expect(find.text('تركيب · أبو محمد'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        await t.runAsync(s.db.close);
      });
    }

    testWidgets('new appointment from the calendar warns about the team, '
        'saves anyway; edit status; share', (t) async {
      phone(t);
      final s = await seeded(t);
      final shared = <String>[];
      await t.pumpWidget(
        app(
          AppointmentsPage(
            db: s.db,
            clock: () => now,
            share: (v, text) async => shared.add(text),
          ),
        ),
      );
      await settle(t);
      await tapK(t, 'day-2027-02-13');
      await tapK(t, 'new-appointment');
      expect(find.text('موعد تركيب جديد'), findsOneWidget);
      await t.tap(k('appointment-order'));
      await settle(t);
      await t.tap(find.text('بيت المزة — أبو محمد').last);
      await settle(t);
      // The customer's address is filled in.
      expect(
        t.widget<TextField>(k('appointment-address')).controller!.text,
        'المزة، جانب الجامع',
      );
      await t.tap(k('kind-delivery'));
      await settle(t);
      await enter(t, 'appointment-team', '  فريق   سامي');
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await settle(t);
      expect(k('appointment-clash'), findsOneWidget);
      expect(inside('appointment-clash', 'يمكنك الحفظ'), findsOneWidget);
      await t.ensureVisible(k('save-appointment'));
      await tapK(t, 'save-appointment');
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await settle(t);
      final day = (await t.runAsync(
        () => s.repo.between(DateTime(2027, 2, 13), DateTime(2027, 2, 14)),
      ))!;
      expect(day, hasLength(3));
      // Same start as the installation: listed by time, then by id.
      expect(day.map((v) => v.id), [1, 4, 2]);
      final made = day[1].appointment;
      expect(made.kind, AppointmentKind.delivery);
      expect(made.startsAt, DateTime(2027, 2, 13, 9));
      expect(made.team, 'فريق سامي');
      expect(made.address, 'المزة، جانب الجامع');

      // Edit: mark done, then share.
      await t.tap(find.text('تركيب · أبو محمد'));
      await settle(t);
      expect(find.text('الموعد'), findsOneWidget);
      await t.ensureVisible(k('status-done'));
      await tapK(t, 'status-done');
      await t.ensureVisible(k('save-appointment'));
      await tapK(t, 'save-appointment');
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await settle(t);
      expect(
        (await t.runAsync(() => s.repo.view(1)))!.appointment.status,
        AppointmentStatus.done,
      );
      expect(find.textContaining('تم'), findsWidgets);
      await t.tap(find.text('تركيب · أبو محمد'));
      await settle(t);
      await t.ensureVisible(k('appointment-share'));
      await tapK(t, 'appointment-share');
      expect(
        inside('appointment-share-text', 'موعد تركيب شبابيكم يوم السبت'),
        findsOneWidget,
      );
      await tapK(t, 'appointment-send');
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await settle(t);
      expect(shared.single, contains('الساعة 9:00 صباحاً'));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(s.db.close);
    });

    testWidgets('order page: «موعد تركيب» and its next appointment', (t) async {
      phone(t);
      final s = (await t.runAsync(setUp))!;
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_appt_order'),
      ))!;
      final repo = DesignRepository(s.db);
      final storage = AppStorage(repo, BackupService(repo, dir));
      await t.pumpWidget(app(OrderPage(storage: storage, orderId: s.order)));
      await settle(t);
      expect(k('order-next-appointment'), findsNothing);
      await tapK(t, 'order-new-appointment');
      expect(find.text('موعد تركيب جديد'), findsOneWidget);
      expect(k('appointment-order'), findsNothing, reason: 'order is fixed');
      expect(
        t.widget<TextField>(k('appointment-address')).controller!.text,
        'المزة، جانب الجامع',
      );
      await enter(t, 'appointment-team', 'فريق سامي');
      await t.ensureVisible(k('save-appointment'));
      await tapK(t, 'save-appointment');
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await settle(t);
      expect(k('order-next-appointment'), findsOneWidget);
      expect(
        inside('order-next-appointment', 'الموعد القادم: تركيب'),
        findsOneWidget,
      );
      expect(inside('order-next-appointment', 'فريق سامي'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(s.db.close);
      await t.runAsync(() => dir.delete(recursive: true));
    });

    testWidgets('measurement sheet: «موعد قياس» with a new order for the '
        'customer', (t) async {
      phone(t);
      final s = (await t.runAsync(setUp))!;
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_appt_sheet'),
      ))!;
      final repo = DesignRepository(s.db);
      final storage = AppStorage(
        repo,
        BackupService(
          repo,
          Directory('${dir.path}/backups'),
          photos: Directory('${dir.path}/photos'),
        ),
      );
      final newCustomer = (await t.runAsync(
        () => OrderRepository(s.db).createCustomer(name: 'أبو سامر'),
      ))!;
      final sheet = (await t.runAsync(
        () => storage.backups.measurements.create(
          customerId: newCustomer,
          address: 'المالكي',
          date: DateTime(2027, 2, 9),
          lines: const [],
        ),
      ))!;
      await t.pumpWidget(
        app(MeasurementSheetPage(storage: storage, sheetId: sheet)),
      );
      await settle(t);
      await t.ensureVisible(k('sheet-appointment'));
      await tapK(t, 'sheet-appointment');
      expect(find.text('موعد قياس جديد'), findsOneWidget);
      expect(find.text('لا توجد طلبية لهذا الزبون بعد.'), findsOneWidget);
      expect(
        t.widget<TextField>(k('appointment-address')).controller!.text,
        'المالكي',
      );
      await tapK(t, 'appointment-new-order');
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await settle(t);
      expect(find.textContaining('قياس — المالكي'), findsWidgets);
      await t.ensureVisible(k('save-appointment'));
      await tapK(t, 'save-appointment');
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await settle(t);
      final orders = (await t.runAsync(
        () => OrderRepository(s.db).orders(customerId: newCustomer),
      ))!;
      final list = (await t.runAsync(() => s.repo.forOrder(orders.single.id)))!;
      expect(list.single.appointment.kind, AppointmentKind.measure);
      expect(list.single.appointment.address, 'المالكي');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(s.db.close);
      await t.runAsync(() => dir.delete(recursive: true));
    });

    testWidgets('home: today and tomorrow appointment alerts open the '
        'calendar', (t) async {
      phone(t);
      final s = await seeded(t);
      await t.runAsync(
        () =>
            DeviceSettings(s.db).write(tourSettingKey, {'closed': 'finished'}),
      );
      await t.runAsync(
        () => s.repo.create(
          orderId: s.order,
          kind: AppointmentKind.install,
          startsAt: DateTime(2027, 2, 11, 8),
          durationMinutes: 120,
        ),
      );
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_appt_home'),
      ))!;
      final repo = DesignRepository(s.db);
      final storage = AppStorage(repo, BackupService(repo, dir));
      await t.pumpWidget(app(HomePage(storage: storage, clock: () => now)));
      await settle(t);
      expect(inside('alert-appointments', ': 1'), findsOneWidget);
      expect(inside('alert-appointments-tomorrow', ': 1'), findsOneWidget);
      expect(k('home-appointments'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.ensureVisible(k('alert-appointments'));
      await tapK(t, 'alert-appointments');
      expect(find.text('المواعيد'), findsWidgets);
      expect(find.text('قياس · أم خالد'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(s.db.close);
      await t.runAsync(() => dir.delete(recursive: true));
    });
  });
}
