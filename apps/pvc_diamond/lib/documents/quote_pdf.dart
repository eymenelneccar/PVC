import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:pvc_engine/pvc_engine.dart';
import '../data/quote_repository.dart';
import '../data/lira.dart';
import '../data/pricing_models.dart';
import '../features/designer/design_state.dart';
import 'cut_sheet_pdf.dart';

String quoteDate(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
String exchangeText(int value) =>
    '${value ~/ 1000}.${(value % 1000).toString().padLeft(3, '0')}';
Future<Uint8List> buildQuotePdf(IssuedQuote issued, PdfFonts fonts) async {
  final input = issued.input;
  final f = input.fields;
  final q = issued.result;
  final design = input.design.design;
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
  final logo = await rootBundle.loadString('assets/brand/logo-mono.svg');
  pw.Widget amount(String label, Money value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [ArText(label), ArText(moneyText(value))],
    ),
  );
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
        pw.Center(child: windowDrawingPdf(layout, 480, 185, monochrome: true)),
        ArText(
          input.title,
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
        ArText('العرض ${design.widthMm} مم × الارتفاع ${design.heightMm} مم'),
        for (final line in q.lines) ...[
          if (line.isExtra) ArText(line.description),
          ArText(
            'العدد: ${line.quantity} · سعر الوحدة: ${moneyText(line.unitPrice)}',
          ),
          amount('الإجمالي', line.total),
        ],
        pw.Divider(),
        amount('المجموع الفرعي', q.subtotal),
        if (q.discount.minor != 0) amount('الخصم', q.discount),
        if (q.taxBp != null) amount('الضريبة', q.tax),
        if (q.roundingStepMinor != null)
          amount('فرق التقريب', q.roundingAdjustment),
        amount('المجموع', q.total),
        ArText(amountInArabicWords(q.total)),
        if (showOldLiraLine(f) && oldLiraLine(q.total) != null)
          ArText(oldLiraLine(q.total)!),
        if (q.rate != null)
          ArText(
            'سعر الصرف المعتمد: ${exchangeText(q.rate!.sypPerUsdMilli)} ليرة لكل دولار',
          ),
        pw.SizedBox(height: 8),
        ArText('الرسم توضيحي؛ المقاسات حسب التصميم المحفوظ.'),
      ],
    ),
  );
  return doc.save();
}

class QuotePdfPage extends StatelessWidget {
  const QuotePdfPage({required this.quote, super.key});
  final IssuedQuote quote;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('عرض السعر')),
    body: PdfPreview(
      build: (_) async => buildQuotePdf(quote, await PdfFonts.load()),
      pdfFileName: 'عرض-سعر-v${quote.row.version}.pdf',
      canChangeOrientation: false,
      canChangePageFormat: false,
      canDebug: false,
    ),
  );
}
