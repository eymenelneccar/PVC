import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../app/theme.dart';
import 'design_state.dart';

enum DimKind { width, height, column, row }

/// A clickable dimension on the drawing.
class DimLabel {
  const DimLabel(this.kind, this.column, this.index, this.value, this.rect);
  final DimKind kind;

  /// Column of a row dimension; otherwise -1.
  final int column;

  /// Column index for [DimKind.column], row index for [DimKind.row].
  final int index;
  final int value;
  final Rect rect;
}

/// A draggable mullion (vertical, between columns [index] and index+1) or
/// transom (horizontal, in [column], between rows [index] and index+1).
class Boundary {
  const Boundary(this.vertical, this.column, this.index, this.line);
  final bool vertical;
  final int column;
  final int index;
  final Rect line;
}

/// How each span should look.
typedef SpanFlags = ({bool entered, bool locked});

/// Illustrative front elevation geometry. Proportions follow the measured
/// spans; profile widths are visual only, NOT manufacturing dimensions.
class WindowGeometry {
  WindowGeometry(this.layout, Size size, {this.selectedColumn = 0}) {
    const padX = 64.0;
    const padY = 50.0;
    final w = layout.widthMm.toDouble();
    final h = layout.heightMm.toDouble();
    scale = math.max(
      0.0001,
      math.min((size.width - padX * 2) / w, (size.height - padY * 2) / h),
    );
    outer = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: w * scale,
      height: h * scale,
    );
    frame = (70 * scale).clamp(5.0, 16.0);
    mullion = frame * 0.9;
  }

  final ResolvedLayout layout;
  final int selectedColumn;
  late final double scale;
  late final Rect outer;
  late final double frame;
  late final double mullion;

  int get _cols => layout.columnWidths.length;

  double colX(int c) {
    var x = 0;
    for (var i = 0; i < c; i++) {
      x += layout.columnWidths[i];
    }
    return outer.left + x * scale;
  }

  double rowY(int c, int r) {
    var y = 0;
    for (var i = 0; i < r; i++) {
      y += layout.rowHeights[c][i];
    }
    return outer.top + y * scale;
  }

  /// Cell interior (glass/sash area) inside frame and mullions.
  Rect cell(int c, int r) {
    final rows = layout.rowHeights[c].length;
    final left = colX(c) + (c == 0 ? frame : mullion / 2);
    final right = colX(c + 1) - (c == _cols - 1 ? frame : mullion / 2);
    final top = rowY(c, r) + (r == 0 ? frame : mullion / 2);
    final bottom = rowY(c, r + 1) - (r == rows - 1 ? frame : mullion / 2);
    return Rect.fromLTRB(
      left,
      top,
      math.max(left, right),
      math.max(top, bottom),
    );
  }

  List<Boundary> get boundaries => [
    for (var c = 0; c < _cols - 1; c++)
      Boundary(
        true,
        -1,
        c,
        Rect.fromLTRB(
          colX(c + 1) - mullion / 2,
          outer.top + frame,
          colX(c + 1) + mullion / 2,
          outer.bottom - frame,
        ),
      ),
    for (var c = 0; c < _cols; c++)
      for (var r = 0; r < layout.rowHeights[c].length - 1; r++)
        Boundary(
          false,
          c,
          r,
          Rect.fromLTRB(
            colX(c) + (c == 0 ? frame : mullion / 2),
            rowY(c, r + 1) - mullion / 2,
            colX(c + 1) - (c == _cols - 1 ? frame : mullion / 2),
            rowY(c, r + 1) + mullion / 2,
          ),
        ),
  ];

  static Rect _labelRect(Offset center, int value, bool locked) =>
      Rect.fromCenter(
        center: center,
        width: 14 + '$value'.length * 7.6 + (locked ? 14 : 0),
        height: 20,
      );

  int get _rowColumn => selectedColumn.clamp(0, _cols - 1);

  /// Dimension labels. [lockedOf] tells whether a span is locked.
  List<DimLabel> labels(bool Function(DimKind, int, int) lockedOf) {
    final o = outer;
    final out = <DimLabel>[
      DimLabel(
        DimKind.width,
        -1,
        0,
        layout.widthMm,
        _labelRect(Offset(o.center.dx, o.top - 24), layout.widthMm, false),
      ),
      DimLabel(
        DimKind.height,
        -1,
        0,
        layout.heightMm,
        _labelRect(Offset(o.right + 32, o.center.dy), layout.heightMm, false),
      ),
    ];
    if (_cols > 1) {
      for (final (i, w) in layout.columnWidths.indexed) {
        final x = (colX(i) + colX(i + 1)) / 2;
        out.add(
          DimLabel(
            DimKind.column,
            -1,
            i,
            w,
            _labelRect(
              Offset(x, o.bottom + 24),
              w,
              lockedOf(DimKind.column, -1, i),
            ),
          ),
        );
      }
    }
    final c = _rowColumn;
    final rows = layout.rowHeights[c];
    if (rows.length > 1) {
      for (final (r, h) in rows.indexed) {
        final y = (rowY(c, r) + rowY(c, r + 1)) / 2;
        out.add(
          DimLabel(
            DimKind.row,
            c,
            r,
            h,
            _labelRect(Offset(o.left - 32, y), h, lockedOf(DimKind.row, c, r)),
          ),
        );
      }
    }
    return out;
  }

  (int, int)? hitCell(Offset p) {
    for (var c = 0; c < _cols; c++) {
      for (var r = 0; r < layout.rowHeights[c].length; r++) {
        if (cell(c, r).inflate(mullion / 2).contains(p)) return (c, r);
      }
    }
    return null;
  }

  /// Mullion under [p], with a finger-friendly 10 px half-width at least.
  Boundary? hitBoundary(Offset p) {
    final grow = math.max(0.0, 10 - mullion / 2);
    for (final b in boundaries) {
      final l = b.line;
      final area = b.vertical
          ? Rect.fromLTRB(l.left - grow, l.top, l.right + grow, l.bottom)
          : Rect.fromLTRB(l.left, l.top - grow, l.right, l.bottom + grow);
      if (area.contains(p)) return b;
    }
    return null;
  }

  DimLabel? hitLabel(Offset p, bool Function(DimKind, int, int) lockedOf) {
    for (final l in labels(lockedOf)) {
      if (l.rect.inflate(6).contains(p)) return l;
    }
    return null;
  }
}

class WindowPainter extends CustomPainter {
  WindowPainter(this.layout, {this.selected, this.flagsOf, this.active});

  final ResolvedLayout layout;
  final (int, int)? selected;

  /// Visual state of a span; `null` paints everything as computed.
  final SpanFlags Function(DimKind kind, int column, int index)? flagsOf;

  /// Boundary being dragged: (vertical, column, index).
  final (bool, int, int)? active;

  bool _locked(DimKind k, int c, int i) =>
      flagsOf?.call(k, c, i).locked ?? false;

  @override
  void paint(Canvas canvas, Size size) {
    _paper(canvas, size);
    if (!layout.isValid || layout.columnWidths.isEmpty) return;
    final g = WindowGeometry(layout, size, selectedColumn: selected?.$1 ?? 0);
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
    final line = Paint()
      ..color = const Color(0xff36555b)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRect(outer, Paint()..color = Palette.profile);
    canvas.drawRect(outer, line);
    canvas.drawRect(outer.deflate(g.frame), line);

    for (var c = 0; c < layout.columnWidths.length; c++) {
      for (var r = 0; r < layout.rowHeights[c].length; r++) {
        _cell(canvas, g, c, r);
      }
    }
    for (final b in g.boundaries) {
      final isActive = active == (b.vertical, b.column, b.index);
      canvas.drawRect(
        b.line,
        Paint()..color = isActive ? Palette.selection : Palette.profile,
      );
      canvas.drawRect(b.line, line);
      final c = b.line.center;
      final grip = Paint()
        ..color = isActive ? Colors.white : const Color(0xff8fa3a6)
        ..strokeWidth = 1.2;
      for (final d in [-4.0, 0.0, 4.0]) {
        b.vertical
            ? canvas.drawLine(c + Offset(-2, d), c + Offset(2, d), grip)
            : canvas.drawLine(c + Offset(d, -2), c + Offset(d, 2), grip);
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
    final s = glassRect.shortestSide * 0.18;
    canvas.drawLine(
      glassRect.topLeft + Offset(s * 0.6, s * 1.4),
      glassRect.topLeft + Offset(s * 1.4, s * 0.6),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 1.2,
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
    final stroke = Paint()
      ..color = const Color(0xff8a9799)
      ..strokeWidth = 1;
    void tick(Offset p) => canvas.drawLine(
      p + const Offset(-4, 4),
      p + const Offset(4, -4),
      stroke,
    );
    void hLine(double y, double x1, double x2) {
      canvas.drawLine(Offset(x1, y), Offset(x2, y), stroke);
      tick(Offset(x1, y));
      tick(Offset(x2, y));
    }

    void vLine(double x, double y1, double y2) {
      canvas.drawLine(Offset(x, y1), Offset(x, y2), stroke);
      tick(Offset(x, y1));
      tick(Offset(x, y2));
    }

    hLine(o.top - 24, o.left, o.right);
    vLine(o.right + 32, o.top, o.bottom);
    final cols = layout.columnWidths;
    if (cols.length > 1) {
      for (var i = 0; i < cols.length; i++) {
        hLine(o.bottom + 24, g.colX(i), g.colX(i + 1));
      }
    }
    final c = g.selectedColumn.clamp(0, cols.length - 1);
    final rows = layout.rowHeights[c];
    if (rows.length > 1) {
      for (var r = 0; r < rows.length; r++) {
        vLine(o.left - 32, g.rowY(c, r), g.rowY(c, r + 1));
      }
      // Marks which column the left-hand row dimensions belong to.
      canvas.drawLine(
        Offset(g.colX(c), o.top - 6),
        Offset(g.colX(c + 1), o.top - 6),
        Paint()
          ..color = Palette.selection
          ..strokeWidth = 3,
      );
    }

    for (final label in g.labels(_locked)) {
      final flags =
          flagsOf?.call(label.kind, label.column, label.index) ??
          (entered: false, locked: false);
      final entered =
          flags.entered ||
          label.kind == DimKind.width ||
          label.kind == DimKind.height;
      _label(canvas, label, entered: entered, locked: flags.locked);
    }
  }

  void _label(
    Canvas canvas,
    DimLabel label, {
    required bool entered,
    required bool locked,
  }) {
    final box = label.rect;
    final rrect = RRect.fromRectAndRadius(box, const Radius.circular(6));
    canvas.drawRRect(
      rrect,
      Paint()..color = entered ? Palette.primary : Colors.white,
    );
    if (!entered) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = const Color(0xffb9c3c2)
          ..style = PaintingStyle.stroke,
      );
    }
    final color = entered ? Colors.white : Palette.muted;
    final tp = TextPainter(
      text: TextSpan(
        text: '${label.value}',
        style: TextStyle(
          fontFamily: appFontFamily,
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final lockSpace = locked ? 14.0 : 0.0;
    tp.paint(
      canvas,
      Offset(
        box.left + lockSpace + (box.width - lockSpace - tp.width) / 2,
        box.center.dy - tp.height / 2,
      ),
    );
    if (locked) _padlock(canvas, Offset(box.left + 10, box.center.dy), color);
  }

  void _padlock(Canvas canvas, Offset c, Color color) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c + const Offset(0, 2), width: 8, height: 6),
        const Radius.circular(1.5),
      ),
      Paint()..color = color,
    );
    canvas.drawArc(
      Rect.fromCenter(center: c + const Offset(0, -1), width: 5.5, height: 7),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(WindowPainter old) => true;
}
