import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pvc_engine/pvc_engine.dart';

import '../data/lira.dart';
import '../data/finance_repository.dart';
import '../data/pricing_models.dart';
import 'cut_sheet_pdf.dart';
import 'quote_pdf.dart' show quoteDate;

/// Name, address and phone printed at the top of customer documents (taken
/// from the pricing settings, like the quotes).
class WorkshopHeader {
  const WorkshopHeader({
    this.name = '',
    this.address = '',
    this.phone = '',
    this.oldLiraLine = false,
  });
  factory WorkshopHeader.fromFields(Fields f) => WorkshopHeader(
    name: f['workshop'] ?? '',
    address: f['address'] ?? '',
    phone: f['phone'] ?? '',
    oldLiraLine: showOldLiraLine(f),
  );
  final String name;
  final String address;
  final String phone;

  /// Print «(تعادل … ليرة قديمة)» under lira amounts (pricing setting).
  final bool oldLiraLine;
}

/// Customer documents never carry cost, expenses or profit: only what the
/// customer agreed to and paid.

Future<pw.Widget> workshopPdfHeader(WorkshopHeader w) async {
  final logo = await rootBundle.loadString('assets/brand/logo-mono.svg');
  return pw.Column(
    children: [
      pw.Row(
        children: [
          pw.SvgImage(svg: logo, width: 52, height: 52),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                ArText(
                  w.name.isEmpty ? 'PVC DIAMOND' : w.name,
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if (w.address.isNotEmpty) ArText(w.address),
                if (w.phone.isNotEmpty)
                  ArText(w.phone, textDirection: pw.TextDirection.ltr),
              ],
            ),
          ),
        ],
      ),
      pw.Divider(color: const PdfColor.fromInt(0xffA085FE)),
    ],
  );
}

pw.Widget _row(String label, String value, {bool bold = false}) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical: 3),
  child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.SizedBox(
        width: 120,
        child: ArText(
          label,
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
      ),
      pw.Expanded(
        child: ArText(
          value,
          textDirection: directionFor(value),
          style: bold ? pw.TextStyle(fontWeight: pw.FontWeight.bold) : null,
        ),
      ),
    ],
  ),
);

String receiptTitle(ReceiptDocument d) => d.row.kind == 'receipt'
    ? 'سند قبض رقم ${d.row.serial}'
    : 'سند عكس رقم ${d.row.serial}';

/// A receipt voucher (#96): number, date, customer, order, amount, amount in
/// words, method (cheque details), exchange rate when converted.
Future<Uint8List> buildReceiptPdf(
  ReceiptDocument d,
  WorkshopHeader workshop,
  PdfFonts fonts,
) async {
  final r = d.row;
  final head = await workshopPdfHeader(workshop);
  final doc = pw.Document(title: receiptTitle(d), author: workshop.name);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5.landscape,
      margin: const pw.EdgeInsets.all(24),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          head,
          ArText(
            receiptTitle(d),
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          _row('التاريخ', quoteDate(r.date.toLocal())),
          _row('استلمنا من', d.customer.name),
          _row('عن الطلبية', d.order.title),
          _row('المبلغ', moneyText(d.amount), bold: true),
          _row('المبلغ كتابةً', amountInArabicWords(d.amount)),
          if (workshop.oldLiraLine && oldLiraLine(d.amount) != null)
            _row('بالليرة القديمة', oldLiraLine(d.amount)!),
          _row('طريقة الدفع', receiptMethodLabels[r.method]!),
          if (r.kind == 'receipt' && r.method == 'cheque') ...[
            _row('رقم الشيك', r.chequeNumber),
            _row('البنك', r.chequeBank),
            _row('تاريخ الاستحقاق', quoteDate(r.chequeDue!.toLocal())),
          ],
          if (r.rateMilli != null)
            _row(
              'سعر الصرف',
              '${FinanceRepository.rateText(r.rateMilli!)} ليرة لكل دولار · يعادل ${moneyText(Money(currencyOf(r.orderCurrency), r.appliedMinor))}',
            ),
          if (r.kind == 'reversal' && d.original != null)
            _row('يلغي', 'سند القبض رقم ${d.original!.serial}'),
          if (r.note.isNotEmpty)
            _row(r.kind == 'reversal' ? 'السبب' : 'ملاحظة', r.note),
          if (d.reversal != null)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 8),
              child: ArText(
                'هذا السند ملغى بالسند رقم ${d.reversal!.serial}: ${d.reversal!.note}',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
            ),
          pw.Spacer(),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [ArText('توقيع المستلم: ............'), ArText('الختم')],
          ),
        ],
      ),
    ),
  );
  return doc.save();
}

/// The short text sent with a statement: «رصيدك المتبقي … فقط … لا غير».
String statementShareText(CustomerStatement s) {
  final owed = [
    for (final m in s.balances.values)
      if (m.minor > 0) m,
  ];
  if (owed.isEmpty) return 'لا رصيد متبقٍ عليك. شكراً لك.';
  return [
    for (final m in owed)
      'رصيدك المتبقي ${moneyText(m)} ${amountInArabicWords(m)}',
  ].join('\n');
}

/// The WhatsApp text of a statement: a greeting with the customer's name,
/// the balance line(s) of [statementShareText], and the workshop's name.
String statementWhatsAppText(CustomerStatement s, String workshop) {
  final w = workshop.trim();
  return [
    'مرحباً ${s.customer.name.trim()}، هذا كشف حسابك${w.isEmpty ? '' : ' لدى $w'}.',
    statementShareText(s),
    if (w.isNotEmpty) '— $w',
  ].join('\n');
}

/// Customer statement (#99): every agreed order total and receipt with a
/// running balance per currency, then the final balance in words.
Future<Uint8List> buildStatementPdf(
  CustomerStatement s,
  WorkshopHeader workshop,
  PdfFonts fonts,
  DateTime printedAt,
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
  final doc = pw.Document(
    title: 'كشف حساب ${s.customer.name}',
    author: workshop.name,
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      build: (_) => [
        head,
        ArText(
          'كشف حساب: ${s.customer.name}',
          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
        ),
        if (s.customer.phone.isNotEmpty)
          ArText(s.customer.phone, textDirection: pw.TextDirection.ltr),
        ArText('تاريخ الكشف: ${quoteDate(printedAt.toLocal())}'),
        pw.SizedBox(height: 8),
        if (s.entries.isEmpty)
          ArText('لا حركات على هذا الحساب.')
        else
          pw.Table(
            border: pw.TableBorder.all(
              color: const PdfColor.fromInt(0xffD9DDE3),
            ),
            columnWidths: const {
              0: pw.FixedColumnWidth(62),
              1: pw.FlexColumnWidth(4),
              2: pw.FlexColumnWidth(1.6),
              3: pw.FlexColumnWidth(1.6),
              4: pw.FlexColumnWidth(1.8),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  color: PdfColor.fromInt(0xffEEF0F3),
                ),
                children: [
                  for (final h in ['التاريخ', 'البيان', 'عليه', 'له', 'الرصيد'])
                    cell(h, header: true),
                ],
              ),
              for (final e in s.entries)
                pw.TableRow(
                  children: [
                    cell(quoteDate(e.date.toLocal())),
                    cell(e.description),
                    cell(e.debit ? moneyText(e.amount) : ''),
                    cell(e.debit ? '' : moneyText(e.amount)),
                    cell(moneyText(e.balance)),
                  ],
                ),
            ],
          ),
        pw.SizedBox(height: 10),
        for (final m in s.balances.values) ...[
          ArText(
            m.minor > 0
                ? 'الرصيد المتبقي: ${moneyText(m)}'
                : m.minor == 0
                ? 'الرصيد: صفر (${currencyAr(m.currency)})'
                : 'رصيد لصالح الزبون: ${moneyText(Money(m.currency, -m.minor))}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          if (m.minor != 0)
            ArText(amountInArabicWords(Money(m.currency, m.minor.abs()))),
        ],
      ],
    ),
  );
  return doc.save();
}
