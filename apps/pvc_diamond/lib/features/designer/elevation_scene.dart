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
  const ScenePoly(
    this.points,
    this.fill, {
    this.stroke,
    this.strokeWidth = 1,
    this.profile = false,
    this.hardware = false,
  });
  final List<Offset> points;
  final Color fill;
  final Color? stroke;
  final double strokeWidth;

  /// A face of a profile (frame, sash, bead, mullion): it takes the
  /// laminate's wood grain in the coloured preview.
  final bool profile;

  /// Handles and hinges: painted after the wood grain so it never covers
  /// them.
  final bool hardware;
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

  /// Wood grain, painted between the faces and the hardware.
  final grain = <SceneLine>[];

  /// The same scene moved by [d].
  ElevationScene shifted(Offset d) {
    final out = ElevationScene();
    for (final p in polys) {
      out.polys.add(
        ScenePoly(
          [for (final q in p.points) q + d],
          p.fill,
          stroke: p.stroke,
          strokeWidth: p.strokeWidth,
          profile: p.profile,
          hardware: p.hardware,
        ),
      );
    }
    SceneLine line(SceneLine l) =>
        SceneLine(l.a + d, l.b + d, l.color, width: l.width, dashed: l.dashed);
    out.lines.addAll(lines.map(line));
    out.grain.addAll(grain.map(line));
    return out;
  }

  /// The same scene seen from the other side: mirrored about [axisX].
  ElevationScene mirrored(double axisX) {
    Offset m(Offset p) => Offset(2 * axisX - p.dx, p.dy);
    final out = ElevationScene();
    for (final p in polys) {
      out.polys.add(
        ScenePoly(
          [for (final q in p.points.reversed) m(q)],
          p.fill,
          stroke: p.stroke,
          strokeWidth: p.strokeWidth,
          profile: p.profile,
          hardware: p.hardware,
        ),
      );
    }
    SceneLine line(SceneLine l) =>
        SceneLine(m(l.a), m(l.b), l.color, width: l.width, dashed: l.dashed);
    out.lines.addAll(lines.map(line));
    out.grain.addAll(grain.map(line));
    return out;
  }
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

/// The colours a scene is drawn with. [standard] is the neutral white of the
/// designer and the documents; [ScenePalette.profile] shades any profile
/// colour the same way (light from the top-left).
class ScenePalette {
  const ScenePalette({
    this.outline = SceneColors.outline,
    this.faceTop = SceneColors.faceTop,
    this.faceLeft = SceneColors.faceLeft,
    this.faceRight = SceneColors.faceRight,
    this.faceBottom = SceneColors.faceBottom,
    this.rebate = SceneColors.rebate,
    this.glass = SceneColors.glass,
    this.glassDeep = SceneColors.glassDeep,
    this.sheen = SceneColors.sheen,
    this.hardware = SceneColors.hardware,
    this.hardwareDark = SceneColors.hardwareDark,
    this.symbol = SceneColors.symbol,
    this.grain,
  });

  /// Faces shaded from one [base] colour. [grain] (a darker tone of the
  /// wood) adds a procedural grain to every profile face.
  factory ScenePalette.profile(
    Color base, {
    Color? grain,
    Color symbol = SceneColors.symbol,
  }) {
    Color mix(Color to, double t) => Color.lerp(base, to, t)!;
    const white = Color(0xffffffff);
    const black = Color(0xff000000);
    final dark = base.computeLuminance() < 0.2;
    return ScenePalette(
      outline: dark ? mix(black, 0.55) : mix(black, 0.42),
      faceTop: mix(white, dark ? 0.16 : 0.10),
      faceLeft: mix(white, dark ? 0.08 : 0.04),
      faceRight: mix(black, 0.10),
      faceBottom: mix(black, 0.18),
      rebate: mix(black, 0.28),
      hardware: dark ? const Color(0xff9aa1a4) : SceneColors.hardware,
      hardwareDark: dark ? const Color(0xff6b7275) : SceneColors.hardwareDark,
      symbol: symbol,
      grain: grain,
    );
  }

  static const standard = ScenePalette();

  final Color outline;
  final Color faceTop;
  final Color faceLeft;
  final Color faceRight;
  final Color faceBottom;
  final Color rebate;
  final Color glass;
  final Color glassDeep;
  final Color sheen;
  final Color hardware;
  final Color hardwareDark;
  final Color symbol;
  final Color? grain;
}

/// Four mitred pieces between [outer] and [outer].deflate([t]), each shaded
/// by the side it faces.
void _mitredRing(ElevationScene s, Rect outer, double t, ScenePalette c) {
  final i = outer.deflate(t);
  final o = outer;
  s.polys
    ..add(
      ScenePoly(
        [o.topLeft, o.topRight, i.topRight, i.topLeft],
        c.faceTop,
        stroke: c.outline,
        profile: true,
      ),
    )
    ..add(
      ScenePoly(
        [o.topLeft, i.topLeft, i.bottomLeft, o.bottomLeft],
        c.faceLeft,
        stroke: c.outline,
        profile: true,
      ),
    )
    ..add(
      ScenePoly(
        [o.topRight, o.bottomRight, i.bottomRight, i.topRight],
        c.faceRight,
        stroke: c.outline,
        profile: true,
      ),
    )
    ..add(
      ScenePoly(
        [o.bottomLeft, i.bottomLeft, i.bottomRight, o.bottomRight],
        c.faceBottom,
        stroke: c.outline,
        profile: true,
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
      ], c.rebate),
    )
    ..add(
      ScenePoly([
        i.topLeft,
        i.topLeft + Offset(r, r),
        i.bottomLeft + Offset(r, -r),
        i.bottomLeft,
      ], c.rebate),
    );
}

Offset _o(double x, double y) => Offset(x, y);

List<Offset> _rect(Rect r) => [
  r.topLeft,
  r.topRight,
  r.bottomRight,
  r.bottomLeft,
];

void _glass(ElevationScene s, Rect g, ScenePalette c) {
  if (g.width < 2 || g.height < 2) return;
  s.polys.add(ScenePoly(_rect(g), c.glass));
  // Deeper tone toward the bottom-right corner.
  s.polys.add(
    ScenePoly([
      g.bottomLeft,
      g.topRight,
      g.bottomRight,
    ], c.glassDeep.withValues(alpha: 0.55)),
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
      ], c.sheen),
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

void _bar(
  ElevationScene s,
  Rect bar,
  ScenePalette c, {
  required bool vertical,
}) {
  if (vertical) {
    final mid = bar.center.dx;
    s.polys
      ..add(
        ScenePoly(
          [bar.topLeft, _o(mid, bar.top), _o(mid, bar.bottom), bar.bottomLeft],
          c.faceLeft,
          profile: true,
        ),
      )
      ..add(
        ScenePoly(
          [
            _o(mid, bar.top),
            bar.topRight,
            bar.bottomRight,
            _o(mid, bar.bottom),
          ],
          c.faceRight,
          profile: true,
        ),
      );
  } else {
    final mid = bar.center.dy;
    s.polys
      ..add(
        ScenePoly(
          [bar.topLeft, bar.topRight, _o(bar.right, mid), _o(bar.left, mid)],
          c.faceTop,
          profile: true,
        ),
      )
      ..add(
        ScenePoly(
          [
            _o(bar.left, mid),
            _o(bar.right, mid),
            bar.bottomRight,
            bar.bottomLeft,
          ],
          c.faceBottom,
          profile: true,
        ),
      );
  }
  s.polys.add(
    ScenePoly(_rect(bar), const Color(0x00000000), stroke: c.outline),
  );
}

/// Lever handle on the sash side opposite the hinges.
void _handle(
  ElevationScene s,
  Rect sash,
  double t,
  OpeningMode mode,
  ScenePalette c,
) {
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
      c.hardware,
      stroke: c.hardwareDark,
      strokeWidth: 0.8,
      hardware: true,
    ),
  );
  s.lines.add(SceneLine(base, tip, c.hardwareDark, width: size * 0.7));
}

/// Two hinge knuckles on the hinge side, sitting on the sash edge.
void _hinges(
  ElevationScene s,
  Rect sash,
  double t,
  OpeningMode mode,
  ScenePalette c,
) {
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
        c.hardware,
        stroke: c.hardwareDark,
        strokeWidth: 0.6,
        hardware: true,
      ),
    );
  }
}

void _symbol(ElevationScene s, Rect g, OpeningMode mode, Color color) {
  final i = g.deflate(math.min(6, g.shortestSide / 8));
  final pts = switch (mode) {
    OpeningMode.hingedRight => [i.topRight, i.centerLeft, i.bottomRight],
    OpeningMode.hingedLeft => [i.topLeft, i.centerRight, i.bottomLeft],
    OpeningMode.tilt => [i.bottomLeft, i.topCenter, i.bottomRight],
    OpeningMode.fixed => <Offset>[],
  };
  for (var k = 0; k + 1 < pts.length; k++) {
    s.lines.add(SceneLine(pts[k], pts[k + 1], color, width: 1, dashed: true));
  }
}

/// Builds the full elevation for [g]. The coloured preview passes its own
/// [palette], drops the [hardware] for the outside view and makes the
/// opening [symbols] fainter; the defaults draw the designer's elevation.
ElevationScene buildElevation(
  WindowGeometry g, {
  ScenePalette palette = ScenePalette.standard,
  bool hardware = true,
  double symbolOpacity = 1,
}) {
  final s = ElevationScene();
  final c = palette;
  final layout = g.layout;
  final symbolColor = c.symbol.withValues(alpha: c.symbol.a * symbolOpacity);
  _mitredRing(s, g.outer, g.frame, c);
  for (var col = 0; col < layout.columnWidths.length; col++) {
    for (var r = 0; r < layout.rowHeights[col].length; r++) {
      final cell = g.cell(col, r);
      if (cell.width < 3 || cell.height < 3) continue;
      final mode = layout.openings[col][r];
      if (mode == OpeningMode.fixed) {
        final bead = math.min(
          math.max(2.0, g.frame * 0.3),
          cell.shortestSide / 6,
        );
        _mitredRing(s, cell, bead, c);
        _glass(s, cell.deflate(bead), c);
      } else {
        final t = math.min(
          math.max(g.frame * 0.85, 3.0),
          cell.shortestSide / 4,
        );
        _mitredRing(s, cell, t, c);
        final glassRect = cell.deflate(t);
        _glass(s, glassRect, c);
        if (symbolOpacity > 0) _symbol(s, glassRect, mode, symbolColor);
        if (hardware) {
          _handle(s, cell, t, mode, c);
          _hinges(s, cell, t, mode, c);
        }
      }
    }
  }
  for (final b in g.boundaries) {
    _bar(s, b.line, c, vertical: b.vertical);
  }
  if (c.grain case final grain?) addWoodGrain(s, grain);
  return s;
}

/// Adds a procedural wood grain to every profile face of [s]: wavy lines
/// along each piece's long side, clipped to the piece. Deterministic (the
/// same window always gets the same grain), drawn as plain lines so it
/// paints the same on screen and in a PDF. No image of any brand's laminate.
void addWoodGrain(ElevationScene s, Color grain) {
  final added = <SceneLine>[];
  var seed = 0x2545F491;
  double next() {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return seed / 0x7fffffff;
  }

  for (final p in s.polys) {
    if (!p.profile || p.points.length < 3) continue;
    // The grain follows the longest edge of the piece.
    var dir = Offset.zero;
    for (var i = 0; i < p.points.length; i++) {
      final e = p.points[(i + 1) % p.points.length] - p.points[i];
      if (e.distance > dir.distance) dir = e;
    }
    final len = dir.distance;
    if (len < 2) continue;
    final u = dir / len;
    final n = Offset(-u.dy, u.dx);
    var minU = double.infinity, maxU = -double.infinity;
    var minN = double.infinity, maxN = -double.infinity;
    final origin = p.points.first;
    for (final q in p.points) {
      final d = q - origin;
      final a = d.dx * u.dx + d.dy * u.dy;
      final b = d.dx * n.dx + d.dy * n.dy;
      minU = math.min(minU, a);
      maxU = math.max(maxU, a);
      minN = math.min(minN, b);
      maxN = math.max(maxN, b);
    }
    final width = maxN - minN;
    if (width < 1.5) continue;
    final spacing = math.max(1.1, math.min(2.6, width / 4));
    for (var b = minN + spacing * next(); b < maxN; b += spacing) {
      final alpha = 0.18 + 0.32 * next();
      final strokeWidth = 0.35 + 0.5 * next();
      final wave = width * (0.04 + 0.06 * next());
      final period = 40 + 80 * next();
      final phase = next() * math.pi * 2;
      const steps = 10;
      final span = maxU - minU;
      Offset at(double a) {
        final off = wave * math.sin(phase + a / period * math.pi * 2);
        return origin + u * a + n * (b + off);
      }

      for (var k = 0; k < steps; k++) {
        final a0 = minU + span * k / steps;
        final a1 = minU + span * (k + 1) / steps;
        final seg = _clipToConvex(at(a0), at(a1), p.points);
        if (seg == null) continue;
        added.add(
          SceneLine(
            seg.$1,
            seg.$2,
            grain.withValues(alpha: grain.a * alpha),
            width: strokeWidth,
          ),
        );
      }
    }
  }
  s.grain.addAll(added);
}

/// Cyrus–Beck clipping of the segment [a]–[b] to a convex polygon.
(Offset, Offset)? _clipToConvex(Offset a, Offset b, List<Offset> poly) {
  // Orientation of the polygon (sign of its area).
  var area = 0.0;
  for (var i = 0; i < poly.length; i++) {
    final p = poly[i];
    final q = poly[(i + 1) % poly.length];
    area += p.dx * q.dy - q.dx * p.dy;
  }
  if (area.abs() < 1e-9) return null;
  final sign = area > 0 ? 1.0 : -1.0;
  var t0 = 0.0, t1 = 1.0;
  final d = b - a;
  for (var i = 0; i < poly.length; i++) {
    final p = poly[i];
    final e = poly[(i + 1) % poly.length] - p;
    // Inward normal.
    final nx = -e.dy * sign;
    final ny = e.dx * sign;
    final num = (a.dx - p.dx) * nx + (a.dy - p.dy) * ny;
    final den = d.dx * nx + d.dy * ny;
    if (den.abs() < 1e-12) {
      if (num < 0) return null;
      continue;
    }
    final t = -num / den;
    if (den > 0) {
      t0 = math.max(t0, t);
    } else {
      t1 = math.min(t1, t);
    }
    if (t0 > t1) return null;
  }
  return (a + d * t0, a + d * t1);
}

/// Paints a scene on a Flutter canvas.
void paintScene(Canvas canvas, ElevationScene scene) {
  void poly(ScenePoly p) {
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

  void line(SceneLine l) {
    final paint = Paint()
      ..color = l.color
      ..strokeWidth = l.width
      ..strokeCap = StrokeCap.round;
    if (!l.dashed) {
      canvas.drawLine(l.a, l.b, paint);
      return;
    }
    final d = l.b - l.a;
    final len = d.distance;
    if (len == 0) return;
    final dir = d / len;
    for (double x = 0; x < len; x += 9) {
      canvas.drawLine(l.a + dir * x, l.a + dir * math.min(x + 5, len), paint);
    }
  }

  scene.polys.where((p) => !p.hardware).forEach(poly);
  scene.grain.forEach(line);
  scene.polys.where((p) => p.hardware).forEach(poly);
  scene.lines.forEach(line);
}

/// Convenience for previews outside the designer (documents, lists).
ElevationScene sceneFor(
  ResolvedLayout layout,
  Size size, {
  ScenePalette palette = ScenePalette.standard,
}) => buildElevation(WindowGeometry(layout, size), palette: palette);
