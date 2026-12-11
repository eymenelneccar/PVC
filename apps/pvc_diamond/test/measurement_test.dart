import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/finance_repository.dart';
import 'package:pvc_diamond/data/measurement_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/data/workshop_settings.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/documents/measurement_pdf.dart';
import 'package:pvc_diamond/features/designer/design_state.dart';
import 'package:pvc_diamond/features/finance/finance_pages.dart';
import 'package:pvc_diamond/features/measurements/measurement_pages.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'finance_test.dart' show syp;
import 'finance_ui_test.dart' show app, enter, inside;
import 'orders_ui_test.dart' show k, tapK;
import 'pdf_text.dart';
import 'windows_findings_ui_test.dart' show phone, settle;

MeasurementLine line(
  String type,
  int w,
  int h, {
  String location = '',
  MeasuredAs measured = MeasuredAs.frame,
  int? gap,
  List<String> photos = const [],
}) => MeasurementLine(
  location: location,
  openingType: type,
  widthMm: w,
  heightMm: h,
  measured: measured,
  gapMm: gap,
  photos: photos,
);

/// TEST-ONLY bytes standing in for a photo (any bytes; never decoded).
Uint8List fakePhoto(int seed, [int size = 1000]) =>
    Uint8List.fromList([for (var i = 0; i < size; i++) (i * 7 + seed) % 256]);

class Fixture {
  Fixture(this.db, this.dir, this.repo, this.customer);
  final AppDatabase db;
  final Directory dir;
  final MeasurementRepository repo;
  final int customer;
  Directory get photos => Directory('${dir.path}/photos');
  Directory get backups => Directory('${dir.path}/backups');
  Future<void> close() async {
    await db.close();
    await dir.delete(recursive: true);
  }
}

Future<Fixture> fixture() async {
  final db = AppDatabase(NativeDatabase.memory());
  final dir = await Directory.systemTemp.createTemp('pvc_measure');
  final repo = MeasurementRepository(
    db,
    photos: Directory('${dir.path}/photos'),
    clock: () => DateTime(2027, 2, 3, 9, 30),
  );
  final c = await OrderRepository(db).createCustomer(name: 'أبو سامر');
  return Fixture(db, dir, repo, c);
}

Future<String> photoOnDisk(Fixture f, int seed, {int size = 1000}) async {
  final file = File('${f.dir.path}/in-$seed.jpg');
  await file.writeAsBytes(fakePhoto(seed, size));
  return f.repo.addPhoto(file);
}

void main() {
  setUp(() => lengthUnit.value = LengthUnit.mm);

  test('line: wall opening minus the gap per side; no gap, no line', () {
    final l = line('ثابت', 1220, 1020, measured: MeasuredAs.opening, gap: 10);
    expect((l.frameWidthMm, l.frameHeightMm), (1200, 1000));
    expect(line('ثابت', 1220, 1020).frameWidthMm, 1220);
    expect(
      () => line('ثابت', 1220, 1020, measured: MeasuredAs.opening),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('فراغ التركيب'),
        ),
      ),
    );
    expect(
      () => line('ثابت', 20, 1020, measured: MeasuredAs.opening, gap: 10),
      throwsFormatException,
    );
    expect(() => line('ثابت', 1220, 0), throwsFormatException);
    expect(() => line('شيء', 1220, 1020), throwsFormatException);
    final name = '${'a' * 64}.jpg';
    expect(
      () => line(
        'ثابت',
        1220,
        1020,
        photos: [name, '${'b' * 64}.jpg', '${'c' * 64}.jpg', '${'d' * 64}.jpg'],
      ),
      throwsFormatException,
    );
    expect(
      () => line('ثابت', 9, 9, photos: ['../x.jpg']),
      throwsFormatException,
    );
  });

  test('workshop gap: no default, emitted only when set', () {
    final old = WorkshopSettings();
    expect(old.installationGapMm, isNull);
    expect(old.toJson().containsKey('installationGapMm'), isFalse);
    final set = old.withInstallationGap(10);
    expect(WorkshopSettings.fromJson(set.toJson()).installationGapMm, 10);
    expect(() => old.withInstallationGap(101), throwsArgumentError);
    expect(() => old.withInstallationGap(-1), throwsArgumentError);
  });

  test('draft → final (who and when) → read-only → new version', () async {
    final f = await fixture();
    final r = f.repo;
    final id = await r.create(
      customerId: f.customer,
      address: 'المزة',
      date: DateTime(2027, 2, 2),
      measuredBy: 'سامي',
    );
    var s = await r.sheet(id);
    expect((s.isFinal, s.statusLabel, s.version), (false, 'أولي', 1));
    await expectLater(() => r.finalize(id, by: 'سامي'), throwsFormatException);
    await r.update(
      id,
      customerId: f.customer,
      address: 'المزة',
      date: DateTime(2027, 2, 2),
      measuredBy: 'سامي',
      lines: [line('ضلفتان', 1500, 1400, location: 'صالون')],
    );
    await r.finalize(id, by: 'أبو أحمد');
    s = await r.sheet(id);
    expect((s.isFinal, s.statusLabel), (true, 'نهائي'));
    expect(s.finalizedBy, 'أبو أحمد');
    expect(s.finalizedAt, DateTime(2027, 2, 3, 9, 30));
    await expectLater(
      () => r.update(
        id,
        customerId: f.customer,
        address: 'تغيير',
        date: DateTime(2027, 2, 2),
        measuredBy: 'سامي',
        lines: s.lines,
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('نسخة جديدة'),
        ),
      ),
    );
    final v2 = await r.newVersion(id);
    final s2 = await r.sheet(v2);
    expect((s2.version, s2.previousId, s2.isFinal), (2, id, false));
    expect(s2.lines.single.location, 'صالون');
    expect(await r.nextVersionOf(id), v2);
    await expectLater(() => r.newVersion(id), throwsFormatException);
    expect((await r.sheet(id)).address, 'المزة', reason: 'v1 unchanged');
    await expectLater(() => r.delete(id), throwsFormatException);
    await f.close();
  });

  test('convert: order, one design per line at frame size; listed skips; '
      'deposit only on conversion', () async {
    final f = await fixture();
    final r = f.repo;
    final id = await r.create(
      customerId: f.customer,
      address: 'دمر',
      date: DateTime(2027, 2, 2),
      lines: [
        line('ضلفتان', 1500, 1400, location: 'صالون'),
        line(
          'ضلفة واحدة',
          1220,
          1020,
          location: 'مطبخ',
          measured: MeasuredAs.opening,
          gap: 10,
        ),
        line('باب', 900, 2100, location: 'مدخل'),
        line('ضلفة واحدة', 100, 100, location: 'حمام'),
        line('ثابت', 1000, 1000, location: 'درج'),
      ],
      deposit: MeasurementDeposit(syp(500000), 'cash'),
    );
    await expectLater(
      () => r.convert(id, system: experimentalAtlantik750),
      throwsFormatException,
      reason: 'draft',
    );
    expect(await FinanceRepository(f.db).isEmpty(), isTrue);
    await r.finalize(id, by: 'سامي');
    final result = await r.convert(
      id,
      system: experimentalAtlantik750,
      orderTitle: 'بيت دمر',
    );
    expect(result.created, 2);
    expect([for (final s in result.skipped) s.$1], [3, 4, 5]);
    expect(result.skipped[0].$3, contains('باب'));
    expect(result.skipped[1].$3, contains('المقاس'));
    expect(result.skipped[2].$3, contains('نوع الفتح'));
    expect(result.depositReceiptId, isNull);
    expect(result.depositProblem, contains('المبلغ المتفق عليه'));
    final orders = OrderRepository(f.db);
    expect((await orders.order(result.orderId)).title, 'بيت دمر');
    final lines = await orders.lines(result.orderId);
    expect([for (final l in lines) l.location], ['صالون', 'مطبخ']);
    expect(
      [for (final l in lines) (l.widthMm, l.heightMm)],
      [(1500, 1400), (1200, 1000)],
    );
    final (_, snap) = await DesignRepository(f.db).load(lines.first.designId);
    expect(snap.design.columns.length, 2, reason: 'template ضلفتان');
    expect(snap.result, isNotNull);
    var s = await r.sheet(id);
    expect(s.orderId, result.orderId);
    expect(s.depositPending, isTrue);

    // Once the order has an agreed amount the deposit becomes a receipt.
    final money = FinanceRepository(f.db);
    await money.setManualTotal(result.orderId, syp(5000000));
    final (receipt, problem) = await r.recordDeposit(id);
    expect(problem, isNull);
    expect(receipt, isNotNull);
    expect((await money.orderFinance(result.orderId)).remaining, syp(4500000));
    s = await r.sheet(id);
    expect(s.depositReceiptId, receipt);
    expect(await r.recordDeposit(id), (receipt, null), reason: 'once');

    // A new version reuses the linked order; converted lines stay converted.
    final v2 = await r.newVersion(id);
    await r.update(
      v2,
      customerId: f.customer,
      orderId: result.orderId,
      address: 'دمر',
      date: DateTime(2027, 2, 2),
      measuredBy: '',
      lines: [
        ...(await r.sheet(v2)).lines.take(2),
        line('قلّاب فوق ضلفة', 800, 1200, location: 'غرفة'),
      ],
      deposit: s.deposit,
    );
    await r.finalize(v2, by: 'سامي');
    await expectLater(
      () => r.convert(id, system: experimentalAtlantik750),
      throwsFormatException,
    );
    final again = await r.convert(v2, system: experimentalAtlantik750);
    expect(again.orderId, result.orderId);
    expect((again.created, again.alreadyConverted), (1, 2));
    expect(again.depositReceiptId, receipt, reason: 'not recorded twice');
    expect((await orders.lines(result.orderId)).length, 3);
    await f.close();
  });

  test('editing a converted line\'s size drops its design link', () async {
    final f = await fixture();
    final r = f.repo;
    final id = await r.create(
      customerId: f.customer,
      date: DateTime(2027, 2, 2),
      lines: [line('ضلفة واحدة', 1000, 1000)],
    );
    await r.finalize(id, by: 'س');
    await r.convert(id, system: experimentalAtlantik750, orderTitle: 'ط');
    final v2 = await r.newVersion(id);
    final old = (await r.sheet(v2)).lines.single;
    expect(old.designId, isNotNull);
    final changed = MeasurementLine(
      location: '',
      openingType: 'ضلفة واحدة',
      widthMm: 1010,
      heightMm: 1000,
      designId: old.designId,
    );
    final v = await r.sheet(v2);
    await r.update(
      v2,
      customerId: f.customer,
      orderId: v.orderId,
      address: '',
      date: v.date,
      measuredBy: '',
      lines: [changed],
    );
    expect((await r.sheet(v2)).lines.single.designId, isNull);
    await f.close();
  });

  test(
    'customers with sheets stay; deleting an order unlinks its sheets',
    () async {
      final f = await fixture();
      final orders = OrderRepository(f.db);
      final o = await orders.createOrder(customerId: f.customer, title: 'ط');
      final id = await f.repo.create(
        customerId: f.customer,
        orderId: o,
        date: DateTime(2027, 2, 2),
      );
      final other = await orders.createCustomer(name: 'آخر');
      final o2 = await orders.createOrder(customerId: other, title: 'غير');
      await expectLater(
        () => f.repo.create(
          customerId: f.customer,
          orderId: o2,
          date: DateTime(2027),
        ),
        throwsFormatException,
      );
      await orders.deleteOrder(o);
      expect((await f.repo.sheet(id)).orderId, isNull);
      await expectLater(
        () => orders.deleteCustomer(f.customer),
        throwsFormatException,
      );
      await f.close();
    },
  );

  test('photos: copied by hash, 2 MB limit; backup v8 carries them', () async {
    final f = await fixture();
    final r = f.repo;
    final name = await photoOnDisk(f, 1);
    expect(name, matches(RegExp(r'^[0-9a-f]{64}\.jpg$')));
    expect(await File('${f.photos.path}/$name').readAsBytes(), fakePhoto(1));
    expect(await photoOnDisk(f, 1), name, reason: 'same bytes, same file');
    final big = File('${f.dir.path}/big.png');
    await big.writeAsBytes(Uint8List(maxPhotoBytes + 1));
    await expectLater(() => r.addPhoto(big), throwsFormatException);
    final txt = File('${f.dir.path}/a.txt')..writeAsStringSync('x');
    await expectLater(() => r.addPhoto(txt), throwsFormatException);

    final id = await r.create(
      customerId: f.customer,
      address: 'المالكي',
      date: DateTime(2027, 2, 2),
      lines: [
        line('ثابت', 1000, 1000, location: 'شرفة', photos: [name]),
      ],
    );
    await r.finalize(id, by: 'سامي');
    final backups = BackupService(
      DesignRepository(f.db),
      f.backups,
      photos: f.photos,
    );
    final file = await backups.create();
    final doc = jsonDecode(await File(file.path).readAsString()) as Map;
    expect(doc['version'], backupFormatVersion);
    expect((doc['measurements'] as Map)['photos'], contains(name));

    // Restore on a fresh install: sheet and photo come back.
    final db2 = AppDatabase(NativeDatabase.memory());
    final dir2 = await Directory.systemTemp.createTemp('pvc_measure2');
    final b2 = BackupService(
      DesignRepository(db2),
      Directory('${dir2.path}/backups'),
      photos: Directory('${dir2.path}/photos'),
    );
    await b2.restore(file.path);
    final restored = await b2.measurements.sheet(id);
    expect(restored.isFinal, isTrue);
    expect(restored.finalizedBy, 'سامي');
    expect(restored.lines.single.photos, [name]);
    expect(await File('${dir2.path}/photos/$name').readAsBytes(), fakePhoto(1));
    expect((await OrderRepository(db2).customer(f.customer)).name, 'أبو سامر');

    // A tampered photo is refused and nothing changes.
    final bad = jsonDecode(await File(file.path).readAsString()) as Map;
    (bad['measurements'] as Map)['photos'] = {name: base64Encode(fakePhoto(2))};
    final badFile = File('${dir2.path}/bad.json')
      ..writeAsStringSync(jsonEncode(bad));
    await expectLater(b2.restore(badFile.path), throwsFormatException);
    expect((await b2.measurements.sheets()).length, 1);

    // An unknown field in a sheet is refused.
    final extra = jsonDecode(await File(file.path).readAsString()) as Map;
    ((extra['measurements'] as Map)['sheets'] as List).first['data']['x'] = 1;
    final extraFile = File('${dir2.path}/extra.json')
      ..writeAsStringSync(jsonEncode(extra));
    await expectLater(b2.restore(extraFile.path), throwsFormatException);

    // A version-7 file would wipe the sheets: refused while sheets exist.
    final old = jsonDecode(await File(file.path).readAsString()) as Map;
    old['version'] = 7;
    (old['stock'] as Map).remove('cancellations'); // added in 12
    old.remove('measurements');
    final oldFile = File('${dir2.path}/old.json')
      ..writeAsStringSync(jsonEncode(old));
    await expectLater(
      b2.restore(oldFile.path),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('أوراق القياس'),
        ),
      ),
    );
    expect((await b2.measurements.sheets()).length, 1);
    await db2.close();
    await dir2.delete(recursive: true);
    await f.close();
  });

  test('measurement PDF: lines and sizes with unit, no money', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final f = await fixture();
    final id = await f.repo.create(
      customerId: f.customer,
      address: 'القصاع',
      date: DateTime(2027, 2, 2),
      measuredBy: 'سامي',
      lines: [
        line('ضلفتان', 1505, 1400, location: 'صالون'),
        line(
          'ثابت',
          1220,
          1020,
          location: 'مطبخ',
          measured: MeasuredAs.opening,
          gap: 10,
        ),
      ],
      deposit: MeasurementDeposit(syp(750000), 'cash'),
    );
    final s = await f.repo.sheet(id);
    final bytes = await buildMeasurementPdf(
      s,
      await OrderRepository(f.db).customer(f.customer),
      await workshopHeader(f.db),
      await PdfFonts.load(),
      LengthUnit.cm,
    );
    final text = squash(normalizeArabicForms(pdfText(bytes)));
    for (final want in [
      'ورقة قياس رقم $id',
      'أبو سامر',
      'القصاع',
      'صالون',
      'مطبخ',
      'فتحة',
      'الجدار',
      '150.5',
      '122',
      '120',
      'سم',
    ]) {
      expect(text, contains(squash(want)), reason: want);
    }
    for (final secret in ['750', 'ل.س', 'عربون', 'السعر', 'المبلغ']) {
      expect(text, isNot(contains(squash(secret))), reason: secret);
    }
    await f.close();
  });

  testWidgets('sheet UI at 390: new customer, opening asks the gap, both '
      'sizes, units, final read-only, convert lists skipped lines', (t) async {
    phone(t);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_measure_ui'),
    ))!;
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final storage = AppStorage(
      repo,
      BackupService(
        repo,
        Directory('${dir.path}/backups'),
        photos: Directory('${dir.path}/photos'),
      ),
    );
    final photo = File('${dir.path}/site.jpg');
    await t.runAsync(() => photo.writeAsBytes(fakePhoto(5)));
    final shared = <String>[];
    await t.pumpWidget(
      app(
        MeasurementsPage(
          storage: storage,
          pickPhoto: (_) async => photo,
          share: (pdf, name) async => shared.add(name),
        ),
      ),
    );
    await settle(t);
    await tapK(t, 'new-measurement');
    await tapK(t, 'measure-new-customer');
    await enter(t, 'measure-customer-name', 'أم خالد');
    await tapK(t, 'save-measure-customer');
    await enter(t, 'measure-address', 'ركن الدين');
    await enter(t, 'measure-by', 'سامي');

    // Unit toggle: cm, remembered on this device.
    await t.tap(
      find.descendant(of: k('measure-unit'), matching: find.text('سم')),
    );
    await settle(t);

    // Line 1: wall opening; the gap is not set yet, so it is asked.
    await tapK(t, 'add-line');
    await enter(t, 'line-location', 'مطبخ');
    await t.tap(find.text('فتحة الجدار'));
    await settle(t);
    expect(k('set-gap'), findsOneWidget);
    await enter(t, 'line-width', '120+2');
    await enter(t, 'line-height', '١٠٢');
    await tapK(t, 'set-gap');
    await enter(t, 'installation-gap-mm', '10');
    await tapK(t, 'save-installation-gap');
    expect(
      inside('line-both-sizes', 'فتحة الجدار 122 × 102 سم'),
      findsOneWidget,
    );
    expect(inside('line-both-sizes', 'الإطار 120 × 100 سم'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(k('add-photo'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await settle(t);
    expect(k('photo-0'), findsOneWidget);
    await tapK(t, 'save-line');
    expect(find.textContaining('الإطار 120 × 100 سم'), findsOneWidget);

    // Line 2: a door (cannot be designed); typed with a unit suffix.
    await tapK(t, 'add-line');
    await enter(t, 'line-location', 'مدخل');
    await tapK(t, 'line-type');
    await t.tap(find.text('باب').last);
    await settle(t);
    await enter(t, 'line-width', '900mm');
    await enter(t, 'line-height', '210');
    await tapK(t, 'save-line');
    expect(find.textContaining('الإطار 90 × 210 سم'), findsOneWidget);
    expect(t.takeException(), isNull, reason: 'no overflow at 390 px');

    await tapK(t, 'finalize-sheet');
    await enter(t, 'finalize-by', 'أبو خالد');
    await tapK(t, 'confirm-finalize');
    expect(inside('sheet-status', 'اعتمدها أبو خالد'), findsOneWidget);
    expect(k('add-line'), findsNothing, reason: 'final is read-only');
    expect(k('save-sheet'), findsNothing);

    await tapK(t, 'measurement-pdf');
    expect(shared.single, startsWith('measurement-'));

    await tapK(t, 'convert-sheet');
    await enter(t, 'convert-title', 'بيت ركن الدين');
    await tapK(t, 'confirm-convert');
    expect(find.text('أُضيف إلى الطلبية 1 بنداً.'), findsOneWidget);
    expect(inside('skipped-2', 'باب'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.text('إغلاق'));
    await settle(t);
    expect(k('open-sheet-order'), findsOneWidget);

    final sheets = (await t.runAsync(
      () => storage.backups.measurements.sheets(),
    ))!;
    expect(sheets.single.lines.first.photos.length, 1);
    expect(sheets.single.lines.first.gapMm, 10);
    expect((await t.runAsync(() => measurementUnit(db))), LengthUnit.cm);
    expect(
      (await t.runAsync(
        () => ProductionRepository(db).settings(),
      ))!.installationGapMm,
      10,
    );
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
  });
}
