import 'dart:math' as math;
import 'dart:ui';

import 'package:pvc_engine/pvc_engine.dart';

import 'design_state.dart';
import 'window_painter.dart';

/// Renderer-neutral drawing of a window elevation: flat-filled polygons and
/// lines only, so the same scene paints identically on screen (Canvas) and
/// in PDF documents. Light comes from the top-left: top/left faces lighter,
/// bottom/right faces darker, which makes profiles read as solid extrusions.
///
/// Visual only. Profile widths are illustrative, NOT manufacturing sizes.
class ScenePoly {
  const ScenePoly(this.points, this.fill, {this.stroke, this.strokeWidth = 1});
  final List<Offset> points;
  final Color fill;
  final Color? stroke;
  final double strokeWidth;
}

class SceneLine {
  const SceneLine(
    this.a,
    this.b,
    this.color, {
    this.width = 1,
    this.dashed = false,
  });
  final Offset a;
  final Offset b;
  final Color color;
  final double width;
  final bool dashed;
}

class ElevationScene {
  ElevationScene();
  final polys = <ScenePoly>[];
  final lines = <SceneLine>[];
}

abstract final class SceneColors {
  static const outline = Color(0xff6f7f82);
  static const faceTop = Color(0xffffffff);
  static const faceLeft = Color(0xfffafbfb);
  static const faceRight = Color(0xffe4e8e8);
  static const faceBottom = Color(0xffd9dedf);
  static const rebate = Color(0xffbfc7c8);
  static const gasket = Color(0xff2c3133);
  static const glass = Color(0xffcfe6ec);
  static const glassDeep = Color(0xffb7d8e0);
  static const sheen = Color(0x8cffffff);
  static const hardware = Color(0xff8e9699);
  static const hardwareDark = Color(0xff5d6567);
  static const symbol = Color(0xff3f7f8a);
}

/// Four mitred pieces between [outer] and [outer].deflate([t]), each shaded
/// by the side it faces.
void _mitredRing(ElevationScene s, Rect outer, double t) {
  final i = outer.deflate(t);
  final o = outer;
  s.polys
    ..add(
      ScenePoly(
        [o.topLeft, o.topRight, i.topRight, i.topLeft],
        SceneColors.faceTop,
        stroke: SceneColors.outline,
      ),
    )
    ..add(
      ScenePoly(
        [o.topLeft, i.topLeft, i.bottomLeft, o.bottomLeft],
        SceneColors.faceLeft,
        stroke: SceneColors.outline,
      ),
    )
    ..add(
      ScenePoly(
        [o.topRight, o.bottomRight, i.bottomRight, i.topRight],
        SceneColors.faceRight,
        stroke: SceneColors.outline,
      ),
    )
    ..add(
      ScenePoly(
        [o.bottomLeft, i.bottomLeft, i.bottomRight, o.bottomRight],
        SceneColors.faceBottom,
        stroke: SceneColors.outline,
      ),
    );
  // Rebate: the inner step catches a little shadow on top/left.
  final r = math.max(1.0, t * 0.14);
  s.polys
    ..add(
      ScenePoly([
        i.topLeft,
        i.topRight,
        i.topRight + Offset(-r, r),
        i.topLeft + Offset(r, r),
      ], SceneColors.rebate),
    )
    ..add(
      ScenePoly([
        i.topLeft,
        i.topLeft + Offset(r, r),
        i.bottomLeft + Offset(r, -r),
        i.bottomLeft,
      ], SceneColors.rebate),
    );
}

Offset _o(double x, double y) => Offset(x, y);

List<Offset> _rect(Rect r) => [
  r.topLeft,
  r.topRight,
  r.bottomRight,
  r.bottomLeft,
];

void _glass(ElevationScene s, Rect g) {
  if (g.width < 2 || g.height < 2) return;
  s.polys.add(ScenePoly(_rect(g), SceneColors.glass));
  // Deeper tone toward the bottom-right corner.
  s.polys.add(
    ScenePoly([
      g.bottomLeft,
      g.topRight,
      g.bottomRight,
    ], SceneColors.glassDeep.withValues(alpha: 0.55)),
  );
  // Two parallel reflection bands.
  final k = g.shortestSide;
  for (final (start, width) in [(0.18, 0.10), (0.34, 0.04)]) {
    final a = start * k;
    final b = (start + width) * k;
    s.polys.add(
      ScenePoly([
        g.topLeft + _o(a, 0),
        g.topLeft + _o(b, 0),
        g.topLeft + _o(0, b),
        g.topLeft + _o(0, a),
      ], SceneColors.sheen),
    );
  }
  // Gasket around the pane.
  final gw = math.max(1.2, k * 0.012);
  for (final (p, q) in [
    (g.topLeft, g.topRight),
    (g.topRight, g.bottomRight),
    (g.bottomRight, g.bottomLeft),
    (g.bottomLeft, g.topLeft),
  ]) {
    s.lines.add(SceneLine(p, q, SceneColors.gasket, width: gw));
  }
}

void _bar(ElevationScene s, Rect bar, {required bool vertical}) {
  if (vertical) {
    final mid = bar.center.dx;
    s.polys
      ..add(
        ScenePoly([
          bar.topLeft,
          _o(mid, bar.top),
          _o(mid, bar.bottom),
          bar.bottomLeft,
        ], SceneColors.faceLeft),
      )
      ..add(
        ScenePoly([
          _o(mid, bar.top),
          bar.topRight,
          bar.bottomRight,
          _o(mid, bar.bottom),
        ], SceneColors.faceRight),
      );
  } else {
    final mid = bar.center.dy;
    s.polys
      ..add(
        ScenePoly([
          bar.topLeft,
          bar.topRight,
          _o(bar.right, mid),
          _o(bar.left, mid),
        ], SceneColors.faceTop),
      )
      ..add(
        ScenePoly([
          _o(bar.left, mid),
          _o(bar.right, mid),
          bar.bottomRight,
          bar.bottomLeft,
        ], SceneColors.faceBottom),
      );
  }
  s.polys.add(
    ScenePoly(_rect(bar), const Color(0x00000000), stroke: SceneColors.outline),
  );
}

/// Lever handle on the sash side opposite the hinges.
void _handle(ElevationScene s, Rect sash, double t, OpeningMode mode) {
  final size = math.max(3.0, t * 0.55);
  final Offset base;
  final Offset tip;
  switch (mode) {
    case OpeningMode.hingedRight:
      base = _o(sash.left + t / 2, sash.center.dy);
      tip = base + _o(0, size * 3.2);
    case OpeningMode.hingedLeft:
      base = _o(sash.right - t / 2, sash.center.dy);
      tip = base + _o(0, size * 3.2);
    case OpeningMode.tilt:
      base = _o(sash.center.dx, sash.top + t / 2);
      tip = base + _o(size * 3.2, 0);
    case OpeningMode.fixed:
      return;
  }
  final plate = Rect.fromCenter(
    center: base,
    width: size * 1.3,
    height: size * 1.3,
  );
  s.polys.add(
    ScenePoly(
      _rect(plate),
      SceneColors.hardware,
      stroke: SceneColors.hardwareDark,
      strokeWidth: 0.8,
    ),
  );
  s.lines.add(
    SceneLine(base, tip, SceneColors.hardwareDark, width: size * 0.7),
  );
}

/// Two hinge knuckles on the hinge side, sitting on the sash edge.
void _hinges(ElevationScene s, Rect sash, double t, OpeningMode mode) {
  final len = math.max(4.0, t * 1.1);
  final w = math.max(2.0, t * 0.35);
  List<Rect> rects;
  switch (mode) {
    case OpeningMode.hingedRight:
      rects = [
        for (final y in [
          sash.top + sash.height * 0.12,
          sash.bottom - sash.height * 0.12,
        ])
          Rect.fromCenter(center: _o(sash.right, y), width: w, height: len),
      ];
    case OpeningMode.hingedLeft:
      rects = [
        for (final y in [
          sash.top + sash.height * 0.12,
          sash.bottom - sash.height * 0.12,
        ])
          Rect.fromCenter(center: _o(sash.left, y), width: w, height: len),
      ];
    case OpeningMode.tilt:
      rects = [
        for (final x in [
          sash.left + sash.width * 0.15,
          sash.right - sash.width * 0.15,
        ])
          Rect.fromCenter(center: _o(x, sash.bottom), width: len, height: w),
      ];
    case OpeningMode.fixed:
      return;
  }
  for (final r in rects) {
    s.polys.add(
      ScenePoly(
        _rect(r),
        SceneColors.hardware,
        stroke: SceneColors.hardwareDark,
        strokeWidth: 0.6,
      ),
    );
  }
}

void _symbol(ElevationScene s, Rect g, OpeningMode mode) {
  final i = g.deflate(math.min(6, g.shortestSide / 8));
  final pts = switch (mode) {
    OpeningMode.hingedRight => [i.topRight, i.centerLeft, i.bottomRight],
    OpeningMode.hingedLeft => [i.topLeft, i.centerRight, i.bottomLeft],
    OpeningMode.tilt => [i.bottomLeft, i.topCenter, i.bottomRight],
    OpeningMode.fixed => <Offset>[],
  };
  for (var k = 0; k + 1 < pts.length; k++) {
    s.lines.add(
      SceneLine(pts[k], pts[k + 1], SceneColors.symbol, width: 1, dashed: true),
    );
  }
}

/// Builds the full elevation for [g].
ElevationScene buildElevation(WindowGeometry g) {
  final s = ElevationScene();
  final layout = g.layout;
  _mitredRing(s, g.outer, g.frame);
  for (var c = 0; c < layout.columnWidths.length; c++) {
    for (var r = 0; r < layout.rowHeights[c].length; r++) {
      final cell = g.cell(c, r);
      if (cell.width < 3 || cell.height < 3) continue;
      final mode = layout.openings[c][r];
      if (mode == OpeningMode.fixed) {
        final bead = math.min(
          math.max(2.0, g.frame * 0.3),
          cell.shortestSide / 6,
        );
        _mitredRing(s, cell, bead);
        _glass(s, cell.deflate(bead));
      } else {
        final t = math.min(
          math.max(g.frame * 0.85, 3.0),
          cell.shortestSide / 4,
        );
        _mitredRing(s, cell, t);
        final glassRect = cell.deflate(t);
        _glass(s, glassRect);
        _symbol(s, glassRect, mode);
        _handle(s, cell, t, mode);
        _hinges(s, cell, t, mode);
      }
    }
  }
  for (final b in g.boundaries) {
    _bar(s, b.line, vertical: b.vertical);
  }
  return s;
}

/// Paints a scene on a Flutter canvas.
void paintScene(Canvas canvas, ElevationScene scene) {
  for (final p in scene.polys) {
    final path = Path()..addPolygon(p.points, true);
    if (p.fill.a > 0) canvas.drawPath(path, Paint()..color = p.fill);
    if (p.stroke case final stroke?) {
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = p.strokeWidth
          ..strokeJoin = StrokeJoin.miter,
      );
    }
  }
  for (final l in scene.lines) {
    final paint = Paint()
      ..color = l.color
      ..strokeWidth = l.width
      ..strokeCap = StrokeCap.round;
    if (!l.dashed) {
      canvas.drawLine(l.a, l.b, paint);
      continue;
    }
    final d = l.b - l.a;
    final len = d.distance;
    if (len == 0) continue;
    final dir = d / len;
    for (double x = 0; x < len; x += 9) {
      canvas.drawLine(l.a + dir * x, l.a + dir * math.min(x + 5, len), paint);
    }
  }
}

/// Convenience for previews outside the designer (documents, lists).
ElevationScene sceneFor(ResolvedLayout layout, Size size) =>
    buildElevation(WindowGeometry(layout, size));
