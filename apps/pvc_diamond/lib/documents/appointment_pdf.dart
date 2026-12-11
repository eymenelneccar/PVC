import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/appointments.dart';
import 'cut_sheet_pdf.dart';

/// A small card of one appointment for the customer (shared with the short
/// text). No prices, no notes, no team.
Future<Uint8List> buildAppointmentPdf(AppointmentView v, PdfFonts fonts) {
  final a = v.appointment;
  final doc = pw.Document(title: 'موعد ${a.kind.label}');
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a6,
      margin: const pw.EdgeInsets.all(20),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          ArText(
            'موعد ${a.kind.label}',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.Divider(color: const PdfColor.fromInt(0xffA085FE)),
          ArText('الزبون: ${v.customerName}'),
          pw.SizedBox(height: 6),
          ArText('اليوم: ${dayLabel(a.startsAt)}'),
          pw.SizedBox(height: 6),
          ArText('الساعة: ${timeLabel(a.startsAt)}'),
          if (a.address.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            ArText('العنوان: ${a.address}'),
          ],
        ],
      ),
    ),
  );
  return doc.save();
}
