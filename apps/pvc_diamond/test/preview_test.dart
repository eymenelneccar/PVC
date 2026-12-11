import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_preview.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/measurement_repository.dart';
import 'package:pvc_diamond/data/order_quote_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/pricing_models.dart' show Fields;
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/documents/order_quote_pdf.dart';
import 'package:pvc_diamond/features/designer/elevation_scene.dart';
import 'package:pvc_diamond/features/orders/order_quote_page.dart'
    show withFrozenPreviews;
import 'package:pvc_diamond/features/preview/preview_page.dart';
import 'package:pvc_diamond/features/preview/preview_painter.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'finance_ui_test.dart' show app;
import 'orders_test.dart' show pricing;
import 'orders_ui_test.dart' show k, tapK;
import 'pdf_text.dart';
import 'preview_helpers.dart';
import 'windows_findings_ui_test.dart' show phone, settle;

/// One sash opening [mode] on the experimental system.
DesignSnapshot single(OpeningMode mode, {int w = 800, int h = 1200}) =>
    DesignSnapshot.calculate(
      GridWindowDesign(
        widthMm: w,
        heightMm: h,
        quantity: 1,
        system: experimentalAtlantik750.reference,
        columns: [
          GridColumn(
            widthMm: w,
            rows: [GridRow(heightMm: h, opening: mode)],
          ),
        ],
      ),
      experimentalAtlantik750,
    );

Rect bounds(Iterable<Offset> points) {
  var r = Rect.fromPoints(points.first, points.first);
  for (final p in points) {
    r = r.expandToInclude(Rect.fromPoints(p, p));
  }
  return r;
}

Offset centre(ScenePoly p) => bounds(p.points).center;

const target = Rect.fromLTWH(100, 50, 400, 600);

ElevationScene sceneOf(
  DesignSnapshot s,
  DesignPreview p, [
  PreviewSide side = PreviewSide.inside,
]) => previewScene(layoutOfDesign(s.design), target, p, side);

/// A real, decodable PNG of the synthetic facade (test-only, no real house).
Future<File> facadeFile(Directory dir) async {
  final image = await syntheticFacade(w: 600, h: 450);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File('${dir.path}/facade.png');
  await file.writeAsBytes(data!.buffer.asUint8List());
  return file;
}

void main() {
  group('colour preview drawing', () {
    test('inside: hinges left, handle right; outside: mirrored, no '
        'hardware', () {
      final s = single(OpeningMode.hingedLeft);
      final inside = sceneOf(s, DesignPreview());
      final hardware = inside.polys.where((p) => p.hardware).toList();
      expect(hardware, isNotEmpty);
      final mid = target.center.dx;
      // Hinges on the left edge, the handle on the right (the opening side).
      expect(
        hardware.where((p) => centre(p).dx < target.left + target.width * .15),
        isNotEmpty,
      );
      expect(
        hardware.where((p) => centre(p).dx > target.right - target.width * .2),
        isNotEmpty,
      );
      // The other way round for a sash hinged on the right.
      final right = sceneOf(single(OpeningMode.hingedRight), DesignPreview());
      expect(
        right.polys
            .where((p) => p.hardware)
            .where((p) => centre(p).dx > target.right - target.width * .15),
        isNotEmpty,
      );
      expect(
        right.polys
            .where((p) => p.hardware)
            .where((p) => centre(p).dx < target.left + target.width * .2),
        isNotEmpty,
      );

      final outside = sceneOf(s, DesignPreview(), PreviewSide.outside);
      expect(outside.polys.where((p) => p.hardware), isEmpty);
      // Same footprint, mirrored opening symbol.
      final frameIn = bounds(inside.polys.expand((p) => p.points));
      final frameOut = bounds(outside.polys.expand((p) => p.points));
      expect(frameOut.left, closeTo(frameIn.left, 0.01));
      expect(frameOut.right, closeTo(frameIn.right, 0.01));
      // The opening symbol's tip (at mid-height) points to the handle side
      // inside and to the other side outside.
      double tipX(ElevationScene sc) {
        final points = [
          for (final l in sc.lines.where((l) => l.dashed)) ...[l.a, l.b],
        ];
        points.sort(
          (a, b) => (a.dy - target.center.dy).abs().compareTo(
            (b.dy - target.center.dy).abs(),
          ),
        );
        return points.first.dx;
      }

      expect(tipX(inside), greaterThan(mid + target.width * .3));
      expect(tipX(outside), lessThan(mid - target.width * .3));
      // The drawing fills the target in true proportion (800 × 1200 mm).
      expect(frameIn.width / frameIn.height, closeTo(800 / 1200, 0.01));
    });

    test('six colours, two with wood grain inside the window, glass with '
        'shine', () {
      final s = twoSash();
      final faces = <Color>{};
      for (final c in ProfileColour.values) {
        final sc = sceneOf(s, DesignPreview(inside: c, outside: c));
        final profile = sc.polys.where((p) => p.profile).toList();
        expect(profile, isNotEmpty, reason: c.name);
        faces.add(profile.first.fill);
        if (c.grain == null) {
          expect(sc.grain, isEmpty, reason: c.name);
        } else {
          expect(sc.grain.length, greaterThan(20), reason: c.name);
          final box = bounds(sc.polys.expand((p) => p.points)).inflate(0.5);
          for (final l in sc.grain) {
            expect(box.contains(l.a) && box.contains(l.b), isTrue);
          }
        }
        final palette = paletteOf(c);
        expect(sc.polys.where((p) => p.fill == palette.glass), hasLength(2));
        expect(sc.polys.where((p) => p.fill == palette.sheen), isNotEmpty);
      }
      expect(faces, hasLength(6));
      expect(
        ProfileColour.values.where((c) => c.grain != null).map((c) => c.name),
        ['goldenOak', 'walnut'],
      );
      expect(ProfileColour.anthracite.label, contains('7016'));
    });

    test('preview settings JSON is strict', () {
      final p = DesignPreview(
        inside: ProfileColour.walnut,
        outside: ProfileColour.anthracite,
        background: PreviewBackground.photo,
        photo: '${'a' * 64}.jpg',
        placement: PreviewPlacement(0.3, 0.6, 0.25),
      );
      expect(DesignPreview.fromJson(jsonDecode(jsonEncode(p.toJson()))), p);
      expect(
        () => DesignPreview.fromJson({...p.toJson(), 'price': 1}),
        throwsFormatException,
      );
      expect(
        () => DesignPreview(background: PreviewBackground.photo),
        throwsFormatException,
      );
      expect(() => PreviewPlacement(1.2, 0.5, 0.3), throwsFormatException);
      expect(() => PreviewPlacement(0.5, 0.5, 0.01), throwsFormatException);
    });

    testWidgets('PNG export is a PNG of the requested width', (t) async {
      final png = (await t.runAsync(
        () => renderPreviewPng(
          layout: layoutOfDesign(twoSash().design),
          preview: DesignPreview(inside: ProfileColour.goldenOak),
          side: PreviewSide.inside,
          width: 400,
        ),
      ))!;
      expect(png.sublist(1, 4), utf8.encode('PNG'));
      final codec = (await t.runAsync(() => ui.instantiateImageCodec(png)))!;
      final frame = (await t.runAsync(codec.getNextFrame))!;
      expect(frame.image.width, 400);
      expect(frame.image.height, 300);
      frame.image.dispose();
    });
  });

  group('preview storage', () {
    test('colour change leaves the design, cuts, glass and prices as they '
        'were', () async {
      final db = AppDatabase(NativeDatabase.memory());
      final designs = DesignRepository(db);
      final id = await designs.create('شباك صالون', twoSash());
      final before = jsonEncode((await designs.load(id)).$2.toJson());
      final orders = OrderRepository(db);
      final c = await orders.createCustomer(name: 'أبو محمد');
      final o = await orders.createOrder(customerId: c, title: 'بيت');
      await orders.addDesign(o, id);
      final stored = (await designs.load(id)).$2;
      OrderQuoteInput input(Fields f) => OrderQuoteInput(
        fields: f,
        items: [
          OrderQuoteItem(title: 'شباك صالون', location: '', design: stored),
        ],
        extras: const [],
      );
      final quotes = OrderQuoteRepository(db);
      final plain = await quotes.issue(o, input(pricing()));

      final repo = DesignPreviewRepository(db);
      final colours = DesignPreview(
        inside: ProfileColour.goldenOak,
        outside: ProfileColour.anthracite,
      );
      await repo.save(id, colours);
      expect(await repo.load(id), colours);
      expect(jsonEncode((await designs.load(id)).$2.toJson()), before);

      final coloured = await quotes.issue(
        o,
        input(
          withFrozenPreviews(
            {...pricing(), colourPreviewsKey: 'true'},
            [colours],
          ),
        ),
      );
      expect(coloured.input.fields[previewFieldKey(0)], isNotNull);
      expect(
        jsonEncode(quoteToJsonForTest(coloured)),
        jsonEncode(quoteToJsonForTest(plain)),
      );
      await db.close();
    });

    test('background photo and placement are stored and restored', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final db = AppDatabase(NativeDatabase.memory());
      final dir = await Directory.systemTemp.createTemp('pvc_preview');
      final photos = Directory('${dir.path}/photos');
      final repo = DesignPreviewRepository(db, photos: photos);
      final id = await DesignRepository(db).create('شباك', twoSash());
      expect(await repo.load(id), DesignPreview());
      final name = await repo.addPhoto(await facadeFile(dir));
      final saved = DesignPreview(
        inside: ProfileColour.cream,
        background: PreviewBackground.photo,
        photo: name,
        placement: PreviewPlacement(0.4, 0.55, 0.3),
      );
      await repo.save(id, saved);
      expect(await DesignPreviewRepository(db, photos: photos).load(id), saved);
      expect(repo.photoFile(name)!.existsSync(), isTrue);
      await expectLater(repo.save(id + 99, saved), throwsA(anything));
      await db.close();
      await dir.delete(recursive: true);
    });

    test('backup 10 carries previews and photos; strict; older files drop '
        'them', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final db = AppDatabase(NativeDatabase.memory());
      final dir = await Directory.systemTemp.createTemp('pvc_preview_bk');
      final photos = Directory('${dir.path}/photos');
      final designs = DesignRepository(db);
      final id = await designs.create('شباك', twoSash());
      final repo = DesignPreviewRepository(db, photos: photos);
      final name = await repo.addPhoto(await facadeFile(dir));
      final saved = DesignPreview(
        inside: ProfileColour.walnut,
        outside: ProfileColour.white,
        background: PreviewBackground.photo,
        photo: name,
        placement: PreviewPlacement(0.5, 0.5, 0.35),
      );
      await repo.save(id, saved);
      final backups = BackupService(
        designs,
        Directory('${dir.path}/backups'),
        photos: photos,
      );
      final file = await backups.create();
      final doc = jsonDecode(await File(file.path).readAsString()) as Map;
      expect(doc['version'], backupFormatVersion);
      expect(((doc['previews'] as Map)['photos'] as Map).keys, [name]);

      final db2 = AppDatabase(NativeDatabase.memory());
      final dir2 = await Directory.systemTemp.createTemp('pvc_preview_bk2');
      final b2 = BackupService(
        DesignRepository(db2),
        Directory('${dir2.path}/backups'),
        photos: Directory('${dir2.path}/photos'),
      );
      await b2.restore(file.path);
      expect(await b2.previews.load(id), saved);
      expect(File('${dir2.path}/photos/$name').existsSync(), isTrue);

      Future<void> refused(void Function(Map doc) change) async {
        final bad = jsonDecode(await File(file.path).readAsString()) as Map;
        change(bad);
        final f = File('${dir2.path}/bad.json')
          ..writeAsStringSync(jsonEncode(bad));
        await expectLater(b2.restore(f.path), throwsFormatException);
        expect(await b2.previews.load(id), saved);
      }

      await refused(
        (d) => ((d['previews'] as Map)['settings'] as List).first['x'] = 1,
      );
      await refused(
        (d) => ((d['previews'] as Map)['settings'] as List).first['designId'] =
            id + 50,
      );
      await refused(
        (d) => (d['previews'] as Map)['photos'] = {
          name: base64Encode(Uint8List(10)),
        },
      );

      // A version-9 file restores everything else and leaves previews empty
      // (display settings only; nothing to manufacture or bill is lost).
      final old = jsonDecode(await File(file.path).readAsString()) as Map;
      old['version'] = 9;
      (old['stock'] as Map).remove('cancellations'); // added in 12
      old.remove('previews');
      final oldFile = File('${dir2.path}/old.json')
        ..writeAsStringSync(jsonEncode(old));
      await b2.restore(oldFile.path);
      expect(await b2.previews.isEmpty(), isTrue);
      expect((await DesignRepository(db2).load(id)).$1, 'شباك');

      await db.close();
      await db2.close();
      await dir.delete(recursive: true);
      await dir2.delete(recursive: true);
    });

    test(
      'migration 8 to 9 on a file keeps data and adds design_previews',
      () async {
        final dir = await Directory.systemTemp.createTemp('pvc_8to9');
        final file = File('${dir.path}/db.sqlite');
        var db = AppDatabase(NativeDatabase(file));
        final design = await DesignRepository(db).create('محفوظ', twoSash());
        final m = MeasurementRepository(db, photos: Directory('${dir.path}/p'));
        expect(await m.isEmpty(), isTrue);
        await db.customStatement('DROP TABLE design_previews');
        await db.customStatement('PRAGMA user_version=8');
        await db.close();

        db = AppDatabase(NativeDatabase(file));
        expect((await DesignRepository(db).load(design)).$1, 'محفوظ');
        final repo = DesignPreviewRepository(db);
        expect(await repo.isEmpty(), isTrue);
        await repo.save(design, DesignPreview(inside: ProfileColour.brown));
        expect((await repo.load(design)).inside, ProfileColour.brown);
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
  });

  group('order quote PDF', () {
    Future<String> quoteText(Fields extra) async {
      final db = AppDatabase(NativeDatabase.memory());
      final orders = OrderRepository(db);
      final c = await orders.createCustomer(name: 'أبو محمد');
      final o = await orders.createOrder(customerId: c, title: 'بيت');
      final issued = await OrderQuoteRepository(db).issue(
        o,
        OrderQuoteInput(
          fields: {...pricing(), ...extra},
          items: [
            OrderQuoteItem(title: 'شباك', location: '', design: twoSash()),
          ],
          extras: const [],
        ),
      );
      final bytes = await buildOrderQuotePdf(issued, await PdfFonts.load());
      await db.close();
      return squash(normalizeArabicForms(pdfText(bytes)));
    }

    testWidgets('line drawing by default; coloured preview when on', (t) async {
      final plain = (await t.runAsync(() => quoteText({})))!;
      expect(plain, isNot(contains(squash('اللون:'))));
      final on = (await t.runAsync(
        () => quoteText(
          withFrozenPreviews(
            {colourPreviewsKey: 'true'},
            [
              DesignPreview(
                inside: ProfileColour.goldenOak,
                outside: ProfileColour.anthracite,
              ),
            ],
          ),
        ),
      ))!;
      expect(on, contains(squash('بلوط ذهبي')));
      expect(on, contains(squash('من الداخل')));
      expect(on, contains(squash('من الخارج')));
      expect(on, contains(squash('توضيحية')));
      // Same prices either way.
      for (final text in [plain, on]) {
        expect(text, contains(squash('المجموع')));
      }
      // Switched off again: the frozen colours are ignored.
      final off = (await t.runAsync(
        () => quoteText(
          withFrozenPreviews({colourPreviewsKey: 'false'}, [DesignPreview()]),
        ),
      ))!;
      expect(off, isNot(contains(squash('اللون:'))));
    });
  });

  group('preview page', () {
    Future<(AppStorage, int, Directory, AppDatabase)> setUp(
      WidgetTester t, {
      DesignPreview? preview,
      bool facade = false,
    }) async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = DesignRepository(db);
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_preview_ui'),
      ))!;
      final storage = AppStorage(
        repo,
        BackupService(
          repo,
          Directory('${dir.path}/backups'),
          photos: Directory('${dir.path}/photos'),
        ),
      );
      final id = (await t.runAsync(() async {
        final id = await repo.create('شباك صالون', twoSash());
        final previews = storage.backups.previews;
        if (facade) {
          final name = await previews.addPhoto(await facadeFile(dir));
          await previews.save(
            id,
            DesignPreview(
              background: PreviewBackground.photo,
              photo: name,
              placement: PreviewPlacement.centred,
            ),
          );
        } else if (preview != null) {
          await previews.save(id, preview);
        }
        return id;
      }))!;
      return (storage, id, dir, db);
    }

    Future<void> done(WidgetTester t, Directory dir, AppDatabase db) async {
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
      await t.runAsync(() => dir.delete(recursive: true));
    }

    for (final (name, size) in [
      ('phone 390', const Size(390, 844)),
      ('desktop', const Size(1280, 800)),
    ]) {
      testWidgets('$name: colours, sides and share, no overflow, no prices', (
        t,
      ) async {
        if (name.startsWith('phone')) {
          phone(t);
        } else {
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
        }
        final (storage, id, dir, db) = await setUp(t);
        final shared = <(Uint8List, String)>[];
        await t.pumpWidget(
          app(
            PreviewPage(
              storage: storage,
              designId: id,
              share: (png, file, folder) async => shared.add((png, file)),
            ),
          ),
        );
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await settle(t);
        expect(find.text('معاينة · شباك صالون'), findsOneWidget);
        expect(find.textContaining('1600'), findsWidgets);
        expect(find.textContaining('ليرة'), findsNothing);
        expect(find.textContaining('\$'), findsNothing);

        await t.ensureVisible(k('inside-walnut'));
        await tapK(t, 'inside-walnut');
        await t.ensureVisible(k('outside-anthracite'));
        await tapK(t, 'outside-anthracite');
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        expect(
          (await t.runAsync(() => storage.backups.previews.load(id)))!,
          DesignPreview(
            inside: ProfileColour.walnut,
            outside: ProfileColour.anthracite,
          ),
        );
        await t.ensureVisible(k('preview-side'));
        await t.tap(find.text('من الخارج'));
        await settle(t);
        expect(find.textContaining('من الخارج'), findsWidgets);

        await t.ensureVisible(k('preview-share'));
        await t.tap(k('preview-share'));
        await t.runAsync(
          () => Future<void>.delayed(const Duration(seconds: 1)),
        );
        await settle(t);
        expect(shared, hasLength(1));
        expect(shared.single.$2, contains('خارج'));
        expect(shared.single.$1.sublist(1, 4), utf8.encode('PNG'));
        expect(t.takeException(), isNull);
        await done(t, dir, db);
      });
    }

    testWidgets('dragging the window on the house photo is saved', (t) async {
      phone(t);
      final (storage, id, dir, db) = await setUp(t, facade: true);
      await t.pumpWidget(app(PreviewPage(storage: storage, designId: id)));
      for (var i = 0; i < 20; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      await settle(t);
      expect(find.byKey(const ValueKey('preview-photo-problem')), findsNothing);
      expect(find.text('تغيير الصورة'), findsOneWidget);
      final painter = t
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((c) => c.painter)
          .whereType<PreviewPainter>()
          .single;
      expect(painter.photo, isNotNull, reason: 'house photo decoded');
      final canvas = t.getRect(k('preview-canvas'));
      final boxes = previewBoxes(
        canvas.size,
        (await t.runAsync(() => storage.backups.previews.load(id)))!,
        layoutOfDesign(twoSash().design),
        photoSize: const Size(600, 450),
      );
      await t.dragFrom(
        canvas.topLeft + boxes.window.center,
        const Offset(-40, 30),
      );
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await settle(t);
      final moved = (await t.runAsync(
        () => storage.backups.previews.load(id),
      ))!;
      expect(moved.background, PreviewBackground.photo);
      expect(moved.placement!.cx, lessThan(0.5));
      expect(moved.placement!.cy, greaterThan(0.5));
      expect(moved.placement!.width, closeTo(0.4, 1e-9));

      // Dragging a corner resizes, keeping the window's proportions.
      final b2 = previewBoxes(
        canvas.size,
        moved,
        layoutOfDesign(twoSash().design),
        photoSize: const Size(600, 450),
      );
      await t.dragFrom(
        canvas.topLeft + b2.window.bottomRight - const Offset(2, 2),
        const Offset(30, 20),
      );
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await settle(t);
      final bigger = (await t.runAsync(
        () => storage.backups.previews.load(id),
      ))!;
      expect(bigger.placement!.width, greaterThan(0.4));
      expect(t.takeException(), isNull);
      await done(t, dir, db);
    });
  });
}

/// The priced lines and total of an issued quote (what the customer pays).
Map<String, Object?> quoteToJsonForTest(IssuedOrderQuote q) => {
  'total': q.result.total.minor,
  'lines': [
    for (final l in q.result.lines) [l.description, l.total.minor],
  ],
};
