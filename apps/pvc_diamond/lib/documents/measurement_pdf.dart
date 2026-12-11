import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/database.dart' show Customer;
import '../data/measurement_repository.dart';
import '../features/designer/design_state.dart' show LengthUnit, formatLength;
import 'cut_sheet_pdf.dart';
import 'finance_pdf.dart' show WorkshopHeader, workshopPdfHeader;
import 'quote_pdf.dart' show quoteDate;

String measurementTitle(MeasurementSheet s) =>
    'ورقة قياس رقم ${s.id} · النسخة ${s.version} · ${s.statusLabel}';

String _size(int w, int h, LengthUnit unit) =>
    '${formatLength(w, unit)} × ${formatLength(h, unit)} ${unit.label}';

/// The measurement sheet as a PDF: lines and sizes with their unit, and NO
/// prices or money (not even the deposit).
Future<Uint8List> buildMeasurementPdf(
  MeasurementSheet s,
  Customer customer,
  WorkshopHeader workshop,
  PdfFonts fonts,
  LengthUnit unit,
) async {
  final head = await workshopPdfHeader(workshop);
  pw.Widget cell(String text, {bool header = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: ArText(
      text,
      textAlign: pw.TextAlign.center,
      textDirection: directionFor(text),
      style: pw.TextStyle(
        fontSize: header ? 9 : 8.5,
        fontWeight: header ? pw.FontWeight.bold : null,
      ),
    ),
  );
  final doc = pw.Document(title: measurementTitle(s), author: workshop.name);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      build: (_) => [
        head,
        ArText(
          measurementTitle(s),
          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
        ),
        ArText('الزبون: ${customer.name}'),
        if (s.address.isNotEmpty) ArText('العنوان: ${s.address}'),
        ArText('تاريخ القياس: ${quoteDate(s.date)}'),
        if (s.measuredBy.isNotEmpty) ArText('قاس: ${s.measuredBy}'),
        if (s.isFinal && s.finalizedAt != null)
          ArText(
            'اعتمدها نهائية: ${s.finalizedBy} في ${quoteDate(s.finalizedAt!)}',
          ),
        ArText('المقاسات بوحدة ${unit.label}.'),
        pw.SizedBox(height: 8),
        pw.Table(
          border: pw.TableBorder.all(color: const PdfColor.fromInt(0xffD9DDE3)),
          columnWidths: const {
            0: pw.FixedColumnWidth(22),
            1: pw.FlexColumnWidth(2),
            2: pw.FlexColumnWidth(1.8),
            3: pw.FlexColumnWidth(2.6),
            4: pw.FlexColumnWidth(2.6),
            5: pw.FixedColumnWidth(30),
            6: pw.FlexColumnWidth(2.2),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xffEEF0F3),
              ),
              children: [
                for (final h in [
                  '#',
                  'المكان',
                  'النوع',
                  'المقاس المقيس',
                  'مقاس الإطار',
                  'العدد',
                  'ملاحظات',
                ])
                  cell(h, header: true),
              ],
            ),
            for (final (i, l) in s.lines.indexed)
              pw.TableRow(
                children: [
                  cell('${i + 1}'),
                  cell(l.location),
                  cell(l.openingType),
                  cell(
                    '${l.measured.label}: ${_size(l.widthMm, l.heightMm, unit)}',
                  ),
                  cell(
                    l.measured == MeasuredAs.opening
                        ? '${_size(l.frameWidthMm, l.frameHeightMm, unit)} (فراغ ${l.gapMm} مم من كل جهة)'
                        : _size(l.frameWidthMm, l.frameHeightMm, unit),
                  ),
                  cell('${l.quantity}'),
                  cell(
                    [
                      l.notes,
                      if (l.photos.isNotEmpty) 'صور: ${l.photos.length}',
                    ].where((t) => t.isNotEmpty).join(' · '),
                  ),
                ],
              ),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}
