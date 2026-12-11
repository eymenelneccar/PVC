import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../data/design_preview.dart';
import '../data/order_quote_repository.dart';
import '../data/lira.dart';
import '../data/pricing_models.dart';
import '../features/designer/design_state.dart';
import '../features/preview/preview_painter.dart' show paletteOf;
import 'cut_sheet_pdf.dart';
import 'quote_pdf.dart' show quoteDate, exchangeText;

/// Drawing layout of a saved design (same as the single-design quote).
ResolvedLayout _layoutOf(GridWindowDesign design) {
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

/// The preview colours frozen into an order quote for item [index], or
/// `null` when the quote prints line drawings (the default).
DesignPreview? frozenPreview(Fields f, int index) {
  if (f[colourPreviewsKey] != 'true') return null;
  return previewFromField(f[previewFieldKey(index)]);
}

/// The item's picture: the line drawing, or the coloured preview (inside,
/// and outside too when the sides differ).
pw.Widget _itemDrawing(ResolvedLayout layout, DesignPreview? preview) {
  if (preview == null) {
    return windowDrawingPdf(layout, 150, 120, monochrome: true);
  }
  pw.Widget view(ProfileColour c, double h, {bool outside = false}) =>
      windowDrawingPdf(
        layout,
        150,
        h,
        palette: paletteOf(c),
        dimensions: false,
        mirrored: outside,
      );
  if (preview.sameBothSides) return view(preview.inside, 120);
  return pw.Column(
    children: [
      view(preview.inside, 52),
      ArText('من الداخل', style: const pw.TextStyle(fontSize: 7)),
      view(preview.outside, 52, outside: true),
      ArText('من الخارج', style: const pw.TextStyle(fontSize: 7)),
    ],
  );
}

String colourLine(DesignPreview p) => p.sameBothSides
    ? 'اللون: ${p.inside.label}'
    : 'اللون: ${p.inside.label} من الداخل · ${p.outside.label} من الخارج';

/// The customer's quote for a whole order: every design with its drawing,
/// size and price, then services, totals and the amount in words. Never
/// shows cost or profit.
Future<Uint8List> buildOrderQuotePdf(
  IssuedOrderQuote issued,
  PdfFonts fonts,
) async {
  final input = issued.input;
  final f = input.fields;
  final q = issued.result;
  final logo = await rootBundle.loadString('assets/brand/logo-mono.svg');
  pw.Widget amount(String label, Money value, {bool bold = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            ArText(
              label,
              style: bold ? pw.TextStyle(fontWeight: pw.FontWeight.bold) : null,
            ),
            ArText(
              moneyText(value),
              style: bold ? pw.TextStyle(fontWeight: pw.FontWeight.bold) : null,
            ),
          ],
        ),
      );
  final lines = q.lines.where((l) => !l.isExtra).toList();
  final extras = q.lines.where((l) => l.isExtra).toList();
  if (lines.length != input.items.length) {
    throw const FormatException('بنود العرض لا تطابق التصاميم المحفوظة معه.');
  }
  final doc = pw.Document(
    title: 'عرض سعر ${f['number']}',
    author: f['workshop'],
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(30),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      build: (_) => [
        pw.Row(
          children: [
            pw.SvgImage(svg: logo, width: 58, height: 58),
            pw.SizedBox(width: 12),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  ArText(
                    f['workshop'] ?? '',
                    style: pw.TextStyle(
                      fontSize: 19,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  ArText(f['address'] ?? ''),
                  ArText(f['phone'] ?? '', textDirection: pw.TextDirection.ltr),
                ],
              ),
            ),
          ],
        ),
        pw.Divider(color: const PdfColor.fromInt(0xffA085FE)),
        ArText(
          'عرض سعر رقم ${f['number']} · نسخة ${issued.row.version}',
          style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold),
        ),
        ArText('الزبون: ${f['customer']}'),
        ArText(
          'التاريخ: ${quoteDate(issued.row.createdAt.toLocal())} · صالح حتى: ${quoteDate(issued.expiresAt.toLocal())}',
        ),
        pw.SizedBox(height: 8),
        for (final (i, item) in input.items.indexed)
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: const PdfColor.fromInt(0xffD9DDE3)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _itemDrawing(
                  _layoutOf(item.design.design),
                  frozenPreview(f, i),
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      ArText(
                        '${i + 1}. ${item.title}',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                      ),
                      if (item.location.trim().isNotEmpty)
                        ArText('المكان: ${item.location.trim()}'),
                      ArText(
                        'العرض ${item.design.design.widthMm} مم × الارتفاع ${item.design.design.heightMm} مم',
                      ),
                      if (frozenPreview(f, i) case final p?)
                        ArText(colourLine(p)),
                      ArText(
                        'العدد: ${lines[i].quantity} · سعر الوحدة: ${moneyText(lines[i].unitPrice)}',
                      ),
                      amount('الإجمالي', lines[i].total, bold: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (extras.isNotEmpty) ...[
          ArText(
            'الخدمات',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          for (final e in extras)
            amount(
              '${e.description} (${e.quantity} × ${moneyText(e.unitPrice)})',
              e.total,
            ),
        ],
        pw.Divider(),
        amount('المجموع الفرعي', q.subtotal),
        if (q.discount.minor != 0) amount('الخصم', q.discount),
        if (q.taxBp != null) amount('الضريبة', q.tax),
        if (q.roundingStepMinor != null)
          amount('فرق التقريب', q.roundingAdjustment),
        amount('المجموع', q.total, bold: true),
        ArText(amountInArabicWords(q.total)),
        if (showOldLiraLine(f) && oldLiraLine(q.total) != null)
          ArText(oldLiraLine(q.total)!),
        if (q.rate != null)
          ArText(
            'سعر الصرف المعتمد: ${exchangeText(q.rate!.sypPerUsdMilli)} ليرة لكل دولار',
          ),
        pw.SizedBox(height: 8),
        ArText(
          f[colourPreviewsKey] == 'true'
              ? 'الرسوم والألوان توضيحية؛ المقاسات حسب التصاميم المحفوظة مع العرض.'
              : 'الرسوم توضيحية؛ المقاسات حسب التصاميم المحفوظة مع العرض.',
        ),
      ],
    ),
  );
  return doc.save();
}

class OrderQuotePdfPage extends StatelessWidget {
  const OrderQuotePdfPage({required this.quote, super.key});
  final IssuedOrderQuote quote;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('عرض سعر الطلبية')),
    body: PdfPreview(
      build: (_) async => buildOrderQuotePdf(quote, await PdfFonts.load()),
      pdfFileName:
          'عرض-سعر-${quote.input.fields['number']}-v${quote.row.version}.pdf',
      canChangeOrientation: false,
      canChangePageFormat: false,
      canDebug: false,
    ),
  );
}
