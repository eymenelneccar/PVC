import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/app/theme.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_preview.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/features/preview/preview_page.dart';

import 'preview_helpers.dart';
import 'preview_test.dart' show facadeFile;
import 'windows_findings_ui_test.dart' show settle;

/// Writes the screenshots in docs/screenshots/. Off in the normal test run;
/// run with `flutter test --no-pub --dart-define=SCREENSHOTS=true
/// test/preview_screenshots_test.dart`.
const _enabled = bool.fromEnvironment('SCREENSHOTS');

void main() {
  for (final (file, size, ratio, preview) in [
    (
      'preview-phone-390.png',
      const Size(390, 844),
      2.0,
      DesignPreview(
        inside: ProfileColour.goldenOak,
        outside: ProfileColour.anthracite,
      ),
    ),
    ('preview-desktop-1280.png', const Size(1280, 800), 1.0, null),
  ]) {
    testWidgets('screenshot $file', skip: !_enabled, (t) async {
      t.view.physicalSize = size * ratio;
      t.view.devicePixelRatio = ratio;
      addTearDown(t.view.reset);
      await t.runAsync(loadRealFonts);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = DesignRepository(db);
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_shots'),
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
        final id = await repo.create('شباك الصالون', twoSash());
        final previews = storage.backups.previews;
        if (preview != null) {
          await previews.save(id, preview);
        } else {
          final name = await previews.addPhoto(await facadeFile(dir));
          await previews.save(
            id,
            DesignPreview(
              inside: ProfileColour.walnut,
              outside: ProfileColour.walnut,
              background: PreviewBackground.photo,
              photo: name,
              placement: PreviewPlacement(0.51, 0.54, 0.29),
            ),
          );
        }
        return id;
      }))!;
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
            home: PreviewPage(storage: storage, designId: id),
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      await settle(t);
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
      await t.runAsync(() => dir.delete(recursive: true));
    });
  }
}
