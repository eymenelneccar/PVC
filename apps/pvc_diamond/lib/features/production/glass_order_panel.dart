import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:printing/printing.dart';
import '../../documents/glass_order_pdf.dart';
import '../../documents/cut_sheet_pdf.dart' show PdfFonts;

/// Width × height in an LTR isolate, so RTL text cannot reorder the two
/// numbers (the same defect previously fixed in the cut-sheet PDF).
String glassSize(int widthMm, int heightMm) =>
    '\u2066$widthMm × $heightMm\u2069';

class GlassOrderPanel extends StatelessWidget {
  const GlassOrderPanel({
    required this.order,
    this.minimumSource = '',
    super.key,
  });
  final GlassOrder order;
  final String minimumSource;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('تجريبي — راجع المقاسات ومواصفات الزجاج قبل التصنيع.'),
      const Text(
        'المساحات بالمتر المربع مقربة إلى 3 منازل عشرية (نصف لأعلى) من مساحة صحيحة بالمليمتر المربع.',
      ),
      if (order.hasUnspecified)
        const Text('نوع الزجاج غير محدد — حدده في التصميم قبل إرسال الطلبية.'),
      if (order.panes == 0) const Text('لا توجد ألواح زجاج محسوبة.'),
      FilledButton.icon(
        key: const ValueKey('glass-pdf'),
        onPressed: order.hasUnspecified || order.panes == 0
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('طلبية الزجاج للمصنع')),
                    body: PdfPreview(
                      build: (_) async => buildGlassOrderPdf(
                        order,
                        await PdfFonts.load(),
                        minimumSource: minimumSource,
                      ),
                      pdfFileName: 'طلبية-الزجاج.pdf',
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                      canDebug: false,
                    ),
                  ),
                ),
              ),
        icon: const Icon(Icons.picture_as_pdf_outlined),
        label: const Text('طباعة أو حفظ طلبية الزجاج'),
      ),
      if (order.minimumChargeableAreaMm2 != null)
        Text(
          'الحد الأدنى للوح: ${glassArea(order.minimumChargeableAreaMm2!)} م² · $minimumSource',
        ),
      for (final group in order.groups)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  group.spec.isEmpty ? 'غير محدد' : group.spec,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final line in group.lines)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${glassSize(line.widthMm, line.heightMm)} مم · ${line.quantity} لوح',
                    ),
                    subtitle: Text(
                      'فعلي: ${glassArea(line.totalAreaMm2)} م² · محتسب: ${glassArea(line.chargeableAreaMm2)} م²\n${line.origins.join('، ')}${line.belowMinimum ? ' · طُبق حد المصنع' : ''}',
                    ),
                  ),
                Text(
                  'إجمالي النوع: ${group.panes} لوح · ${glassArea(group.totalAreaMm2)} م²',
                ),
              ],
            ),
          ),
        ),
      Text(
        'الإجمالي: ${order.panes} لوح · فعلي ${glassArea(order.totalAreaMm2)} م² · محتسب ${glassArea(order.chargeableAreaMm2)} م²',
      ),
    ],
  );
}
