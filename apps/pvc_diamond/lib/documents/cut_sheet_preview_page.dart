import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'cut_sheet_pdf.dart';

/// Preview with print / share / save, for the experimental cut sheet.
class CutSheetPreviewPage extends StatelessWidget {
  const CutSheetPreviewPage({required this.data, super.key});
  final CutSheetData data;

  String get _fileName {
    final safe = data.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
    return 'ورقة-تفصيل-${safe.isEmpty ? 'تصميم' : safe}.pdf';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ورقة التفصيل')),
    body: PdfPreview(
      build: (_) async => buildCutSheetPdf(data, await PdfFonts.load()),
      initialPageFormat: PdfPageFormat.a4,
      canChangePageFormat: false,
      canChangeOrientation: false,
      canDebug: false,
      pdfFileName: _fileName,
      loadingWidget: const Center(child: CircularProgressIndicator()),
    ),
  );
}
