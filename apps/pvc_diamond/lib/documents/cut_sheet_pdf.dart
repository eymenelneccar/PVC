import 'dart:typed_data';
import 'dart:ui' show Color, Offset, Size;

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pvc_engine/pvc_engine.dart';

import '../features/designer/calculation_panel.dart' show materialLabel;
import '../features/designer/design_state.dart';
import '../features/designer/elevation_scene.dart';
import '../features/designer/window_painter.dart';

/// Arabic fonts embedded in every document (offline, no system fonts).
class PdfFonts {
  const PdfFonts(this.regular, this.bold);
  final pw.Font regular;
  final pw.Font bold;

  /// IBM Plex Sans Arabic: the PDF library shapes Arabic into presentation
  /// forms, and Tajawal lacks several isolated forms (ي د و ...), which
  /// printed «عمودي» as «عموه». Plex covers U+FE70–FEFC completely.
  static Future<PdfFonts> load() async {
    Future<pw.Font> font(String file) async => pw.Font.ttf(
      await rootBundle.load('assets/fonts/ibm-plex-sans-arabic/$file'),
    );
    return PdfFonts(
      await font('IBMPlexSansArabic-Regular.ttf'),
      await font('IBMPlexSansArabic-Bold.ttf'),
    );
  }
}

/// Everything a cut sheet shows. Prices are deliberately absent (#63).
class CutSheetData {
  const CutSheetData({
    required this.title,
    required this.layout,
    required this.calculation,
    required this.createdAt,
  });
  final String title;
  final ResolvedLayout layout;
  final GridWindowCalculation calculation;
  final DateTime createdAt;
}

const _ink = PdfColor.fromInt(0xff1b2a2d);
const _muted = PdfColor.fromInt(0xff66706f);
const _primary = PdfColor.fromInt(0xff0f5c66);
const _soft = PdfColor.fromInt(0xffe3f0f1);
const _border = PdfColor.fromInt(0xffd5dbda);
const _warn = PdfColor.fromInt(0xffb26a00);
const _warnSoft = PdfColor.fromInt(0xfffff3dc);

PdfColor _pdf(Color c) => PdfColor(c.r, c.g, c.b, c.a);

String _date(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  final l = d.toLocal();
  return '${l.year}/${two(l.month)}/${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

String _opening(OpeningMode m) => openingLabel(m);

String _piece(CutPiece p) => switch ((p.role, p.axis)) {
  (PieceRole.frame, PieceAxis.horizontal) => 'حلق أفقي (علوي وسفلي)',
  (PieceRole.frame, PieceAxis.vertical) => 'حلق عمودي (يمين ويسار)',
  (PieceRole.sash, PieceAxis.horizontal) => 'ضلفة أفقي',
  (PieceRole.sash, PieceAxis.vertical) => 'ضلفة عمودي',
  (PieceRole.mullion, PieceAxis.horizontal) => 'قاطع أفقي',
  (PieceRole.mullion, PieceAxis.vertical) => 'قاطع عمودي',
};

/// Paints the shared elevation scene into PDF graphics (y axis flipped).
void _paintScene(
  PdfGraphics c,
  PdfPoint size,
  ElevationScene scene, {
  bool monochrome = false,
}) {
  PdfColor color(Color value) {
    final level = (value.r + value.g + value.b) / 3;
    return monochrome ? PdfColor(level, level, level) : _pdf(value);
  }

  PdfPoint pt(Offset o) => PdfPoint(o.dx, size.y - o.dy);
  void path(List<Offset> pts) {
    final first = pt(pts.first);
    c.moveTo(first.x, first.y);
    for (final p in pts.skip(1)) {
      final q = pt(p);
      c.lineTo(q.x, q.y);
    }
    c.closePath();
  }

  void poly(ScenePoly p) {
    if (p.fill.a > 0) {
      c.saveContext();
      if (p.fill.a < 1) c.setGraphicState(PdfGraphicState(opacity: p.fill.a));
      c.setFillColor(color(p.fill.withValues(alpha: 1)));
      path(p.points);
      c.fillPath();
      c.restoreContext();
    }
    if (p.stroke case final s?) {
      c
        ..setStrokeColor(color(s))
        ..setLineWidth(p.strokeWidth * 0.6)
        ..setLineJoin(PdfLineJoin.miter);
      path(p.points);
      c.strokePath();
    }
  }

  void line(SceneLine l) {
    c.saveContext();
    if (l.color.a < 1) c.setGraphicState(PdfGraphicState(opacity: l.color.a));
    c
      ..setStrokeColor(color(l.color.withValues(alpha: 1)))
      ..setLineWidth(l.width * 0.7)
      ..setLineCap(PdfLineCap.round);
    if (l.dashed) c.setLineDashPattern([4, 3]);
    final a = pt(l.a);
    final b = pt(l.b);
    c
      ..moveTo(a.x, a.y)
      ..lineTo(b.x, b.y)
      ..strokePath();
    c.restoreContext();
  }

  scene.polys.where((p) => !p.hardware).forEach(poly);
  scene.grain.forEach(line);
  scene.polys.where((p) => p.hardware).forEach(poly);
  scene.lines.forEach(line);
}

pw.Widget windowDrawingPdf(
  ResolvedLayout layout,
  double width,
  double height, {
  bool monochrome = false,
  ScenePalette? palette,
  bool dimensions = true,
  bool mirrored = false,
}) {
  final size = Size(width, height);
  final g = WindowGeometry(
    layout,
    dimensions ? size : Size(width + 128 - 16, height + 100 - 16),
    trueProportions: !dimensions,
  );
  var scene = buildElevation(
    g,
    palette: palette ?? ScenePalette.standard,
    hardware: !mirrored,
    symbolOpacity: palette == null ? 1 : (mirrored ? 0.25 : 0.45),
  );
  if (mirrored) scene = scene.mirrored(g.outer.center.dx);
  if (!dimensions) {
    // No dimension lines: the window fills the box (8 pt margin).
    final shift = Offset(
      (width - g.outer.width) / 2 - g.outer.left,
      (height - g.outer.height) / 2 - g.outer.top,
    );
    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.CustomPaint(
        size: PdfPoint(width, height),
        painter: (c, s) => _paintScene(c, s, scene.shifted(shift)),
      ),
    );
  }
  final o = g.outer;
  final dim = PdfColor.fromInt(0xff8a9799);

  pw.Widget label(Offset center, String text, {bool strong = false}) =>
      pw.Positioned(
        left: center.dx - 30,
        top: center.dy - 7,
        child: pw.Container(
          width: 60,
          alignment: pw.Alignment.center,
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: pw.BoxDecoration(
              color: strong
                  ? (monochrome ? PdfColors.black : _primary)
                  : PdfColors.white,
              borderRadius: pw.BorderRadius.circular(3),
              border: strong ? null : pw.Border.all(color: _border, width: .6),
            ),
            child: ArText(
              text,
              textDirection: pw.TextDirection.ltr,
              style: pw.TextStyle(
                fontSize: 8,
                color: strong ? PdfColors.white : _muted,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        ),
      );

  return pw.SizedBox(
    width: width,
    height: height,
    child: pw.Stack(
      children: [
        pw.CustomPaint(
          size: PdfPoint(width, height),
          painter: (c, s) {
            _paintScene(c, s, scene, monochrome: monochrome);
            c
              ..setStrokeColor(dim)
              ..setLineWidth(.5);
            void line(Offset a, Offset b) {
              c
                ..moveTo(a.dx, s.y - a.dy)
                ..lineTo(b.dx, s.y - b.dy)
                ..strokePath();
            }

            line(Offset(o.left, o.top - 24), Offset(o.right, o.top - 24));
            line(Offset(o.right + 32, o.top), Offset(o.right + 32, o.bottom));
            if (layout.columnWidths.length > 1) {
              line(
                Offset(o.left, o.bottom + 24),
                Offset(o.right, o.bottom + 24),
              );
              for (var i = 0; i <= layout.columnWidths.length; i++) {
                final x = g.colX(i);
                line(Offset(x, o.bottom + 20), Offset(x, o.bottom + 28));
              }
            }
          },
        ),
        label(
          Offset(o.center.dx, o.top - 24),
          '${layout.widthMm}',
          strong: true,
        ),
        label(
          Offset(o.right + 32, o.center.dy),
          '${layout.heightMm}',
          strong: true,
        ),
        if (layout.columnWidths.length > 1)
          for (final (i, w) in layout.columnWidths.indexed)
            label(Offset((g.colX(i) + g.colX(i + 1)) / 2, o.bottom + 24), '$w'),
      ],
    ),
  );
}

final _arabic = RegExp(r'[؀-ۿ]');

/// Text with no Arabic letters (sizes, angles, counts) is laid out
/// left-to-right, so "423 × 1302" is never flipped to "1302 × 423".
/// The PDF library places words by glyph advance only. The final forms of
/// ر and ز have a tail that runs under the following space, so "سعر رقم"
/// printed as "سعررقم". A second space after those letters restores the
/// visible gap (empty words add one space width each in the layout).
final _tailBeforeSpace = RegExp('([رز]) (?=[^ ])');
String pdfSpacing(String text) =>
    text.replaceAllMapped(_tailBeforeSpace, (m) => '${m[1]}  ');

/// [pw.Text] with [pdfSpacing] applied. Use it for all PDF text.
class ArText extends pw.Text {
  ArText(
    String text, {
    super.style,
    super.textAlign,
    super.textDirection,
    super.softWrap,
    super.tightBounds,
    super.textScaleFactor,
    super.maxLines,
    super.overflow,
  }) : super(pdfSpacing(text));
}

pw.TextDirection directionFor(String text) =>
    _arabic.hasMatch(text) ? pw.TextDirection.rtl : pw.TextDirection.ltr;

pw.Widget _table(
  List<String> headers,
  List<List<String>> rows, {
  Map<int, pw.TableColumnWidth>? widths,
}) {
  pw.Widget cell(String text, {bool header = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: ArText(
      text,
      textAlign: pw.TextAlign.center,
      textDirection: directionFor(text),
      style: header
          ? pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: _primary,
            )
          : const pw.TextStyle(fontSize: 9, color: _ink),
    ),
  );

  // Tables lay out left-to-right; reverse so the first column sits on the right.
  final n = headers.length;
  return pw.Table(
    border: const pw.TableBorder(
      horizontalInside: pw.BorderSide(color: _border, width: .5),
      bottom: pw.BorderSide(color: _border, width: .5),
    ),
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    columnWidths: widths == null
        ? null
        : {for (final e in widths.entries) n - 1 - e.key: e.value},
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _soft),
        children: [for (final h in headers.reversed) cell(h, header: true)],
      ),
      for (final r in rows)
        pw.TableRow(children: [for (final v in r.reversed) cell(v)]),
    ],
  );
}

pw.Widget _section(String title, pw.Widget child) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
  children: [
    pw.SizedBox(height: 10),
    ArText(
      title,
      style: pw.TextStyle(
        fontSize: 11,
        fontWeight: pw.FontWeight.bold,
        color: _primary,
      ),
    ),
    pw.SizedBox(height: 4),
    child,
  ],
);

pw.Widget _stat(String label, String value) => pw.Expanded(
  child: pw.Container(
    margin: const pw.EdgeInsets.symmetric(horizontal: 3),
    padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _border, width: .6),
      borderRadius: pw.BorderRadius.circular(4),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        ArText(label, style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
        ArText(
          value,
          textDirection: directionFor(value),
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
      ],
    ),
  ),
);

/// Builds the cut sheet PDF bytes.
Future<Uint8List> buildCutSheetPdf(CutSheetData data, PdfFonts fonts) async {
  final calc = data.calculation;
  final layout = data.layout;
  final doc = pw.Document(
    title: 'ورقة تفصيل - ${data.title}',
    author: 'PVC DIAMOND',
    creator: 'PVC DIAMOND',
  );
  final byRole = calc.profileCutLengthMmByRole;
  String metres(int mm) => (mm / 1000).toStringAsFixed(2);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      header: (context) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 6),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _primary, width: 1.2)),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  ArText(
                    'ورقة تفصيل',
                    style: const pw.TextStyle(fontSize: 9, color: _muted),
                  ),
                  ArText(
                    data.title,
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  ArText(
                    '${calc.system.systemName} · ${calc.system.version} · ${_date(data.createdAt)}',
                    style: const pw.TextStyle(fontSize: 8.5, color: _muted),
                  ),
                ],
              ),
            ),
            ArText(
              'PVC DIAMOND',
              textDirection: pw.TextDirection.ltr,
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: _primary,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ),
      footer: (context) => pw.Row(
        children: [
          pw.Expanded(
            child: ArText(
              'بدون أسعار · الأطوال بالمليمتر · المقاس الخارجي للحلق',
              style: const pw.TextStyle(fontSize: 7.5, color: _muted),
            ),
          ),
          ArText(
            '${context.pageNumber} / ${context.pagesCount}',
            textDirection: pw.TextDirection.ltr,
            style: const pw.TextStyle(fontSize: 7.5, color: _muted),
          ),
        ],
      ),
      build: (context) => [
        if (!calc.isProductionApproved)
          pw.Container(
            margin: const pw.EdgeInsets.only(top: 8),
            padding: const pw.EdgeInsets.all(7),
            decoration: pw.BoxDecoration(
              color: _warnSoft,
              border: pw.Border.all(color: _warn, width: .8),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: ArText(
              'تجريبي — غير معتمد للتصنيع. الخصومات من مرجع غير موثّق، وسماحية '
              'اللحام وزاوية الضلفة افتراضات. طابق الكتالوج وقصّاً فعلياً قبل الاعتماد.',
              style: pw.TextStyle(
                fontSize: 8.5,
                color: _warn,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        pw.SizedBox(height: 8),
        pw.Center(child: windowDrawingPdf(layout, 520, 270)),
        pw.SizedBox(height: 6),
        pw.Row(
          children: [
            _stat('المقاس الخارجي', '${layout.widthMm} × ${layout.heightMm}'),
            _stat('العدد', '${calc.windowQuantity} شباك'),
            for (final role in PieceRole.values)
              if (byRole[role] case final mm?)
                _stat(switch (role) {
                  PieceRole.frame => 'أطوال الحلق',
                  PieceRole.sash => 'أطوال الضلفة',
                  PieceRole.mullion => 'أطوال القواطع',
                }, '${metres(mm)} م'),
            _stat(
              'الزجاج',
              '${calc.totalGlassPanes} لوح · ${(calc.totalGlassAreaMm2 / 1e6).toStringAsFixed(2)} م²',
            ),
          ],
        ),
        _section(
          'قائمة القص',
          _table(
            [
              'القطعة',
              'طول القص',
              'بعد التجميع',
              'الزاويتان',
              'لكل شباك',
              'الإجمالي',
              'تم',
            ],
            [
              for (final p in calc.pieces)
                [
                  _piece(p),
                  '${p.cutLengthMm}',
                  '${p.finishedLengthMm}',
                  '${p.startAngleDegrees}° / ${p.endAngleDegrees}°',
                  '${p.quantityPerWindow}',
                  '${p.totalQuantity}',
                  '',
                ],
            ],
            widths: {
              0: const pw.FlexColumnWidth(2.6),
              6: const pw.FixedColumnWidth(22),
            },
          ),
        ),
        _section(
          'الزجاج',
          _table(
            [
              'الموقع',
              'العرض × الارتفاع',
              'لكل شباك',
              'الإجمالي',
              'المساحة م²',
            ],
            [
              for (final g in calc.glass)
                [
                  g.location == GlassLocation.sash ? 'زجاج ضلفة' : 'زجاج ثابت',
                  '${g.widthMm} × ${g.heightMm}',
                  '${g.quantityPerWindow}',
                  '${g.totalQuantity}',
                  (g.totalAreaMm2 / 1e6).toStringAsFixed(3),
                ],
            ],
          ),
        ),
        _section(
          'الخانات',
          _table(
            [
              'الخانة',
              'النوع',
              'المقاس للمحور',
              'الضلفة بعد التجميع',
              'لوح الزجاج',
            ],
            [
              for (final c in calc.cells)
                [
                  'عمود ${c.column + 1} · خانة ${c.row + 1}',
                  _opening(c.opening),
                  '${c.spanWidthMm} × ${c.spanHeightMm}',
                  c.sashWidthMm == null
                      ? '—'
                      : '${c.sashWidthMm} × ${c.sashHeightMm}',
                  '${c.glassWidthMm} × ${c.glassHeightMm}',
                ],
            ],
          ),
        ),
        if (calc.notCalculated.isNotEmpty)
          _section(
            'غير محسوب في هذه الورقة',
            ArText(
              calc.notCalculated.map(materialLabel).join(' · '),
              style: const pw.TextStyle(fontSize: 8.5, color: _muted),
            ),
          ),
      ],
    ),
  );
  return doc.save();
}
