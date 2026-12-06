import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pvc_engine/pvc_engine.dart';
import 'cut_sheet_pdf.dart' show PdfFonts, directionFor;

// Round exact integer mm² to three m² decimals without binary-float ties.
String glassArea(int mm2) {
  final thousandths = (mm2 + 500) ~/ 1000;
  return '${thousandths ~/ 1000}.${(thousandths % 1000).toString().padLeft(3, '0')}';
}

pw.Widget _cell(String text, {bool header = false}) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
  child: pw.Text(
    text,
    textAlign: pw.TextAlign.center,
    // Sizes and areas are numbers: LTR keeps «1002 × 1302» width first.
    textDirection: directionFor(text),
    style: header
        ? pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)
        : const pw.TextStyle(fontSize: 10),
  ),
);

/// Table read right to left: the first header sits on the right.
pw.Widget _table(List<String> headers, List<List<String>> rows) => pw.Table(
  border: const pw.TableBorder(
    horizontalInside: pw.BorderSide(color: PdfColors.grey400, width: 0.5),
    bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.5),
  ),
  children: [
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
      children: [for (final h in headers.reversed) _cell(h, header: true)],
    ),
    for (final row in rows)
      pw.TableRow(children: [for (final value in row.reversed) _cell(value)]),
  ],
);

Future<Uint8List> buildGlassOrderPdf(
  GlassOrder order,
  PdfFonts fonts, {
  String minimumSource = '',
}) async {
  if (order.hasUnspecified || order.panes == 0) {
    throw StateError('Glass order must have a specification for every pane');
  }
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      textDirection: pw.TextDirection.rtl,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => [
        pw.Text(
          'PVC DIAMOND',
          textDirection: pw.TextDirection.ltr,
          style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          'طلبية الزجاج للمصنع',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text('تجريبي — راجع المقاسات ومواصفات الزجاج قبل التصنيع.'),
        pw.Text(
          'المقاسات بالمليمتر: العرض × الارتفاع. اتجاه الألواح محفوظ ولا تُدار.',
        ),
        pw.Text(
          'المساحات بالمتر المربع مقربة إلى 3 منازل عشرية (نصف لأعلى) من مساحة صحيحة بالمليمتر المربع.',
        ),
        if (order.minimumChargeableAreaMm2 != null)
          pw.Text(
            'الحد الأدنى للوح: ${glassArea(order.minimumChargeableAreaMm2!)} م² · المصدر: $minimumSource',
          ),
        for (final group in order.groups) ...[
          pw.SizedBox(height: 12),
          pw.Text(
            group.spec,
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
          _table(
            [
              'التصاميم',
              'المساحة المحتسبة م²',
              'المساحة الفعلية م²',
              'العدد',
              'المقاس مم (العرض × الارتفاع)',
            ],
            [
              for (final line in group.lines)
                [
                  line.origins.join('، '),
                  glassArea(line.chargeableAreaMm2),
                  glassArea(line.totalAreaMm2),
                  '${line.quantity}',
                  '${line.widthMm} × ${line.heightMm}',
                ],
            ],
          ),
          pw.Text(
            'إجمالي النوع: ${group.panes} لوح · ${glassArea(group.totalAreaMm2)} م² فعلي · ${glassArea(group.chargeableAreaMm2)} م² محتسب',
          ),
        ],
        pw.SizedBox(height: 12),
        pw.Text(
          'الإجمالي: ${order.panes} لوح · ${glassArea(order.totalAreaMm2)} م² فعلي · ${glassArea(order.chargeableAreaMm2)} م² محتسب',
        ),
      ],
    ),
  );
  return doc.save();
}
