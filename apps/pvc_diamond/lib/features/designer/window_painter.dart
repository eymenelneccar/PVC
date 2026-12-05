import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../app/theme.dart';
import 'design_state.dart';

/// Illustrative front elevation. Proportions follow the measured spans; the
/// profile widths are visual only and are NOT manufacturing dimensions.
class WindowGeometry {
  WindowGeometry(this.layout, Size size) {
    const pad = 46.0;
    final w = layout.widthMm.toDouble();
    final h = layout.heightMm.toDouble();
    scale = math
        .min((size.width - pad * 2) / w, (size.height - pad * 2) / h)
        .clamp(0.0001, double.infinity);
    outer = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: w * scale,
      height: h * scale,
    );
    frame = (70 * scale).clamp(5.0, 16.0);
    mullion = frame * 0.9;
  }

  final ResolvedLayout layout;
  late final double scale;
  late final Rect outer;
  late final double frame;
  late final double mullion;

  /// Cell interior (glass/sash area) inside frame and mullions.
  Rect cell(int c, int r) {
    var x = 0;
    for (var i = 0; i < c; i++) {
      x += layout.columnWidths[i];
    }
    var y = 0;
    for (var i = 0; i < r; i++) {
      y += layout.rowHeights[c][i];
    }
    final cols = layout.columnWidths.length;
    final rows = layout.rowHeights[c].length;
    final left = outer.left + x * scale + (c == 0 ? frame : mullion / 2);
    final right =
        outer.left +
        (x + layout.columnWidths[c]) * scale -
        (c == cols - 1 ? frame : mullion / 2);
    final top = outer.top + y * scale + (r == 0 ? frame : mullion / 2);
    final bottom =
        outer.top +
        (y + layout.rowHeights[c][r]) * scale -
        (r == rows - 1 ? frame : mullion / 2);
    return Rect.fromLTRB(
      left,
      top,
      math.max(left, right),
      math.max(top, bottom),
    );
  }

  (int, int)? hit(Offset p) {
    for (var c = 0; c < layout.columnWidths.length; c++) {
      for (var r = 0; r < layout.rowHeights[c].length; r++) {
        if (cell(c, r).inflate(mullion / 2).contains(p)) return (c, r);
      }
    }
    return null;
  }
}

class WindowPainter extends CustomPainter {
  WindowPainter(this.layout, {this.selected});

  final ResolvedLayout layout;
  final (int, int)? selected;

  @override
  void paint(Canvas canvas, Size size) {
    _paper(canvas, size);
    if (!layout.isValid || layout.columnWidths.isEmpty) return;
    final g = WindowGeometry(layout, size);
    final outer = g.outer;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        outer.shift(const Offset(0, 3)),
        const Radius.circular(3),
      ),
      Paint()
        ..color = const Color(0x1a0a3f46)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    final profileFill = Paint()..color = Palette.profile;
    final profileLine = Paint()
      ..color = const Color(0xff36555b)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRect(outer, profileFill);
    canvas.drawRect(outer, profileLine);
    canvas.drawRect(outer.deflate(g.frame), profileLine);

    for (var c = 0; c < layout.columnWidths.length; c++) {
      for (var r = 0; r < layout.rowHeights[c].length; r++) {
        _cell(canvas, g, c, r);
      }
    }
    _dimensions(canvas, g);
  }

  void _paper(Canvas canvas, Size size) {
    final dot = Paint()..color = const Color(0xffd9dfdc);
    for (double x = 12; x < size.width; x += 20) {
      for (double y = 12; y < size.height; y += 20) {
        canvas.drawCircle(Offset(x, y), 0.9, dot);
      }
    }
  }

  void _cell(Canvas canvas, WindowGeometry g, int c, int r) {
    final rect = g.cell(c, r);
    if (rect.width < 2 || rect.height < 2) return;
    final opening = layout.openings[c][r];
    final line = Paint()
      ..color = const Color(0xff36555b)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    var glassRect = rect;
    if (opening != OpeningMode.fixed) {
      final sash = math.min(
        math.max(g.frame * 0.9, 3.0),
        rect.shortestSide / 4,
      );
      canvas.drawRect(rect, Paint()..color = Palette.profile);
      canvas.drawRect(rect, line);
      glassRect = rect.deflate(sash);
    }
    canvas.drawRect(
      glassRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffdbeff3), Palette.glass],
        ).createShader(glassRect),
    );
    canvas.drawRect(glassRect, line);
    // Glass sheen.
    final sheen = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 1.2;
    final s = glassRect.shortestSide * 0.18;
    canvas.drawLine(
      glassRect.topLeft + Offset(s * 0.6, s * 1.4),
      glassRect.topLeft + Offset(s * 1.4, s * 0.6),
      sheen,
    );

    final symbol = Paint()
      ..color = Palette.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final i = glassRect.deflate(4);
    final path = Path();
    switch (opening) {
      case OpeningMode.fixed:
        break;
      case OpeningMode.hingedRight:
        path
          ..moveTo(i.right, i.top)
          ..lineTo(i.left, i.center.dy)
          ..lineTo(i.right, i.bottom);
      case OpeningMode.hingedLeft:
        path
          ..moveTo(i.left, i.top)
          ..lineTo(i.right, i.center.dy)
          ..lineTo(i.left, i.bottom);
      case OpeningMode.tilt:
        path
          ..moveTo(i.left, i.bottom)
          ..lineTo(i.center.dx, i.top)
          ..lineTo(i.right, i.bottom);
    }
    canvas.drawPath(path, symbol);

    final label = '${layout.columnWidths[c]} × ${layout.rowHeights[c][r]}';
    if (rect.width > 64 && rect.height > 36) {
      _text(
        canvas,
        label,
        rect.center,
        color: Palette.primaryDark,
        size: 11,
        background: Colors.white.withValues(alpha: 0.8),
      );
    }

    if (selected == (c, r)) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.inflate(2), const Radius.circular(3)),
        Paint()
          ..color = Palette.selection
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  void _dimensions(Canvas canvas, WindowGeometry g) {
    final o = g.outer;
    final paint = Paint()
      ..color = const Color(0xff5c6b6d)
      ..strokeWidth = 1;
    void hLine(double y, double x1, double x2, String text) {
      canvas.drawLine(Offset(x1, y), Offset(x2, y), paint);
      for (final x in [x1, x2]) {
        canvas.drawLine(Offset(x - 4, y + 4), Offset(x + 4, y - 4), paint);
        canvas.drawLine(Offset(x, y - 6), Offset(x, y + 6), paint);
      }
      _text(
        canvas,
        text,
        Offset((x1 + x2) / 2, y),
        background: Palette.background,
      );
    }

    void vLine(double x, double y1, double y2, String text) {
      canvas.drawLine(Offset(x, y1), Offset(x, y2), paint);
      for (final y in [y1, y2]) {
        canvas.drawLine(Offset(x - 4, y + 4), Offset(x + 4, y - 4), paint);
        canvas.drawLine(Offset(x - 6, y), Offset(x + 6, y), paint);
      }
      _text(
        canvas,
        text,
        Offset(x, (y1 + y2) / 2),
        background: Palette.background,
      );
    }

    hLine(o.top - 22, o.left, o.right, '${layout.widthMm}');
    vLine(o.right + 24, o.top, o.bottom, '${layout.heightMm}');
    if (layout.columnWidths.length > 1) {
      var x = o.left;
      for (final w in layout.columnWidths) {
        final next = x + w * g.scale;
        hLine(o.bottom + 22, x, next, '$w');
        x = next;
      }
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset center, {
    Color color = Palette.ink,
    double size = 12,
    Color? background,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: appFontFamily,
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = Rect.fromCenter(
      center: center,
      width: tp.width + 10,
      height: tp.height + 2,
    );
    if (background != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(4)),
        Paint()..color = background,
      );
    }
    tp.paint(canvas, Offset(box.left + 5, box.top + 1));
  }

  @override
  bool shouldRepaint(WindowPainter old) => true;
}
