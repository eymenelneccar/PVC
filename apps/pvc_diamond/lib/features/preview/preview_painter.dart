import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../data/design_preview.dart';
import '../designer/design_state.dart';
import '../designer/elevation_scene.dart';
import '../designer/window_painter.dart';

/// Which face of the window the customer looks at.
enum PreviewSide {
  inside('من الداخل'),
  outside('من الخارج');

  const PreviewSide(this.label);
  final String label;
}

/// The scene palette of a profile colour (wood laminates get their grain).
ScenePalette paletteOf(ProfileColour c) => ScenePalette.profile(
  c.base,
  grain: c.grain,
  symbol: c.base.computeLuminance() < 0.2
      ? const Color(0xffcfe6ec)
      : SceneColors.symbol,
);

/// The drawing layout of a saved design (same as the designer and quotes).
ResolvedLayout layoutOfDesign(GridWindowDesign design) {
  final columns = [
    for (final c in design.columns)
      EditableColumn(c.widthMm, [
        for (final r in c.rows) EditableRow(r.heightMm, r.opening),
      ]),
  ];
  final layout = resolveLayout(
    width: formatLength(design.widthMm),
    height: formatLength(design.heightMm),
    quantity: '${design.quantity}',
    columns: columns,
  );
  for (final c in columns) {
    c.dispose();
  }
  return layout;
}

/// The coloured elevation of [layout] filling exactly [target] (frame in
/// true proportion). The outside view is the mirror image in the outside
/// colour, without handles and hinges (they are on the room side).
ElevationScene previewScene(
  ResolvedLayout layout,
  Rect target,
  DesignPreview preview,
  PreviewSide side,
) {
  final g = WindowGeometry(
    layout,
    Size(target.width + 128, target.height + 100),
    trueProportions: true,
  );
  final outside = side == PreviewSide.outside;
  final scene = buildElevation(
    g,
    palette: paletteOf(outside ? preview.outside : preview.inside),
    hardware: !outside,
    symbolOpacity: outside ? 0.25 : 0.45,
  );
  final view = outside ? scene.mirrored(g.outer.center.dx) : scene;
  final d = target.topLeft - g.outer.topLeft;
  return view.shifted(d);
}

/// Where the photo and the window sit on a canvas of [size].
typedef PreviewBoxes = ({Rect image, Rect window});

/// Lays out the preview: the photo (if shown) fitted inside [size], and
/// the window either placed on it or centred on the plain background.
PreviewBoxes previewBoxes(
  Size size,
  DesignPreview preview,
  ResolvedLayout layout, {
  Size? photoSize,
}) {
  final aspect = layout.widthMm / math.max(1, layout.heightMm);
  final all = Offset.zero & size;
  if (preview.background == PreviewBackground.photo &&
      photoSize != null &&
      preview.placement != null) {
    final fit = applyBoxFit(BoxFit.contain, photoSize, size).destination;
    final image = Alignment.center.inscribe(fit, all);
    final p = preview.placement!;
    final w = p.width * image.width;
    return (
      image: image,
      window: Rect.fromCenter(
        center: Offset(
          image.left + p.cx * image.width,
          image.top + p.cy * image.height,
        ),
        width: w,
        height: w / aspect,
      ),
    );
  }
  final margin = preview.background == PreviewBackground.wall ? 0.16 : 0.08;
  final room = all.deflate(math.min(size.width, size.height) * margin);
  final w = math.min(room.width, room.height * aspect);
  return (
    image: all,
    window: Rect.fromCenter(center: room.center, width: w, height: w / aspect),
  );
}

/// Converts a window rectangle drawn on [image] back to a placement.
PreviewPlacement placementOf(Rect window, Rect image) {
  double clamp01(double v) => v.clamp(0.0, 1.0);
  return PreviewPlacement(
    clamp01((window.center.dx - image.left) / image.width),
    clamp01((window.center.dy - image.top) / image.height),
    (window.width / image.width).clamp(PreviewPlacement.minWidth, 1.0),
  );
}

const _wall = Color(0xffeae4da);

/// Paints the coloured preview: background (plain, wall or the customer's
/// photo), a soft shadow and the coloured window. Never prices, costs or
/// any owner data: only the window.
class PreviewPainter extends CustomPainter {
  PreviewPainter({
    required this.layout,
    required this.preview,
    required this.side,
    this.photo,
    this.showGrips = false,
  });

  final ResolvedLayout layout;
  final DesignPreview preview;
  final PreviewSide side;
  final ui.Image? photo;

  /// Corner grips for dragging the window on the photo.
  final bool showGrips;

  bool get _onPhoto =>
      preview.background == PreviewBackground.photo && photo != null;

  @override
  void paint(Canvas canvas, Size size) {
    if (!layout.isValid || layout.columnWidths.isEmpty) return;
    final photoSize = photo == null
        ? null
        : Size(photo!.width.toDouble(), photo!.height.toDouble());
    final boxes = previewBoxes(
      size,
      _onPhoto ? preview : _withoutPhoto(preview),
      layout,
      photoSize: photoSize,
    );
    final all = Offset.zero & size;
    if (_onPhoto) {
      canvas.drawRect(all, Paint()..color = const Color(0xff1c1c1c));
      paintImage(
        canvas: canvas,
        rect: boxes.image,
        image: photo!,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
      );
    } else if (preview.background == PreviewBackground.wall) {
      _paintWall(canvas, size);
    } else {
      canvas.drawRect(all, Paint()..color = Colors.white);
    }
    final w = boxes.window;
    canvas.drawRect(
      w.shift(Offset(w.width * 0.012, w.height * 0.018)),
      Paint()
        ..color = const Color(0x44000000)
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          math.max(2, w.shortestSide * 0.02),
        ),
    );
    paintScene(canvas, previewScene(layout, w, preview, side));
    if (showGrips && _onPhoto) {
      final grip = Paint()..color = const Color(0xffA085FE);
      final ring = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      for (final c in [w.topLeft, w.topRight, w.bottomLeft, w.bottomRight]) {
        canvas
          ..drawCircle(c, 9, grip)
          ..drawCircle(c, 9, ring);
      }
    }
  }

  void _paintWall(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(all.topCenter, all.bottomCenter, [
          const Color(0xfff1ece4),
          _wall,
        ]),
    );
    // Soft plaster speckle, deterministic.
    var seed = 7;
    double next() {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return seed / 0x7fffffff;
    }

    final dot = Paint()..color = const Color(0x10000000);
    final count = (size.width * size.height / 900).clamp(50, 3000).toInt();
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
        Offset(next() * size.width, next() * size.height),
        0.6 + next() * 0.9,
        dot,
      );
    }
    // Skirting line near the floor.
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.93, size.width, size.height * 0.07),
      Paint()..color = const Color(0xffd8d0c4),
    );
  }

  @override
  bool shouldRepaint(PreviewPainter old) =>
      old.preview != preview ||
      old.side != side ||
      old.photo != photo ||
      old.layout != layout ||
      old.showGrips != showGrips;
}

DesignPreview _withoutPhoto(DesignPreview p) =>
    p.background == PreviewBackground.photo
    ? DesignPreview(
        inside: p.inside,
        outside: p.outside,
        background: PreviewBackground.wall,
      )
    : p;

/// Renders the preview to a PNG ([width] px wide; the photo's proportions
/// when on the photo, 4:3 otherwise).
Future<Uint8List> renderPreviewPng({
  required ResolvedLayout layout,
  required DesignPreview preview,
  required PreviewSide side,
  ui.Image? photo,
  double width = 1600,
}) async {
  final onPhoto =
      preview.background == PreviewBackground.photo && photo != null;
  final size = onPhoto
      ? Size(width, (width * photo.height / photo.width).roundToDouble())
      : Size(width, (width * 0.75).roundToDouble());
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  PreviewPainter(
    layout: layout,
    preview: preview,
    side: side,
    photo: photo,
  ).paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.round(), size.height.round());
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
