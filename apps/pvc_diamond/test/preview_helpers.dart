import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pvc_engine/pvc_engine.dart';

/// A two-sash window (left sash hinged left, right sash hinged right) with
/// a tilt light on top of the right column.
DesignSnapshot twoSash({int w = 1600, int h = 1400}) =>
    DesignSnapshot.calculate(
      GridWindowDesign(
        widthMm: w,
        heightMm: h,
        quantity: 1,
        system: experimentalAtlantik750.reference,
        columns: [
          GridColumn(
            widthMm: w ~/ 2,
            rows: [GridRow(heightMm: h, opening: OpeningMode.hingedLeft)],
          ),
          GridColumn(
            widthMm: w - w ~/ 2,
            rows: [GridRow(heightMm: h, opening: OpeningMode.hingedRight)],
          ),
        ],
      ),
      experimentalAtlantik750,
    );

/// TEST-ONLY synthetic house front (plaster, stone band, sky), so the photo
/// mode can be shown without anybody's real house.
Future<ui.Image> syntheticFacade({int w = 1200, int h = 900}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final all = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  c.drawRect(all, Paint()..color = const Color(0xffbcd6e8));
  final wall = Rect.fromLTWH(0, h * 0.18, w.toDouble(), h * 0.82);
  c.drawRect(wall, Paint()..color = const Color(0xffd9cbb3));
  final stone = Paint()..color = const Color(0xffc8b89c);
  for (var y = wall.top; y < h; y += 46) {
    final odd = ((y - wall.top) ~/ 46).isOdd;
    for (var x = odd ? -60.0 : 0.0; x < w; x += 120) {
      c.drawRect(Rect.fromLTWH(x + 3, y + 3, 114, 40), stone);
    }
  }
  // The wall opening the window goes in.
  c.drawRect(
    Rect.fromLTWH(w * 0.36, h * 0.36, w * 0.3, h * 0.36),
    Paint()..color = const Color(0xff4a4540),
  );
  return rec.endRecording().toImage(w, h);
}

/// Loads the app fonts (Tajawal) and the Material icons so screenshots show
/// real Arabic text instead of the test font's boxes.
Future<void> loadRealFonts() async {
  final tajawal = FontLoader('Tajawal');
  for (final f in ['Regular', 'Medium', 'Bold']) {
    tajawal.addFont(rootBundle.load('assets/fonts/tajawal/Tajawal-$f.ttf'));
  }
  await tajawal.load();
  final sdk = Platform.environment['FLUTTER_ROOT'];
  if (sdk != null) {
    final icons = File(
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
      await loader.load();
    }
  }
}
