import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

/// Experimental output only. No export/production action until data is approved.
class CalculationPanel extends StatelessWidget {
  const CalculationPanel({required this.design, super.key});
  final WindowDesign design;

  @override
  Widget build(BuildContext context) {
    final WindowCalculation result;
    try {
      result = calculateRectangularWindow(design, experimentalAtlantik750);
    } on EngineRejection catch (error) {
      final message = switch (error.reason) {
        RejectionReason.unsupportedOpening =>
          design.opening == OpeningMode.fixed
              ? 'حساب الشباك الثابت غير متاح لهذا النظام: خصم الزجاج الثابت غير موثّق. لم تُحسب أي قطع.'
              : 'نوع الفتح هذا غير مدعوم في هذا النظام. لم تُحسب أي قطع.',
        RejectionReason.tooSmall =>
          'المقاسات صغيرة على خصومات هذا النظام. عدّل العرض أو الارتفاع؛ لم تُحسب أي قطع.',
        RejectionReason.systemMismatch =>
          'النظام المحدد لا يطابق نظام الحساب. لم تُحسب أي قطع.',
        RejectionReason.unsupportedGeometry =>
          'زوايا الوصل غير مدعومة بهذا الحساب. لم تُحسب أي قطع.',
      };
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(message, key: const ValueKey('calculation-error')),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'نتائج الحساب التجريبية',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          '${result.system.systemName} · ${result.system.version} · ${result.windowQuantity} شباك',
        ),
        const Text(
          'الأطوال بالمليمتر. النتائج ليست ورقة قص معتمدة، والرسم توضيحي للمقاس الخارجي.',
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 1000
                ? 4
                : constraints.maxWidth >= 600
                ? 2
                : 1;
            final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final piece in result.pieces)
                  SizedBox(width: width, child: _piece(piece)),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الزجاج',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                for (final pane in result.glass) ...[
                  Text(
                    '${pane.widthMm} × ${pane.heightMm} mm',
                    key: const ValueKey('glass-size'),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 22),
                  ),
                  Text('عدد الألواح: ${pane.totalQuantity}'),
                ],
                Text(
                  'إجمالي مساحة الزجاج: ${(result.totalGlassAreaMm2 / 1000000).toStringAsFixed(3)} م²',
                ),
                const Divider(),
                for (final entry in result.profileCutLengthMmByRole.entries)
                  Text(
                    'مجموع أطوال قص ${_role(entry.key)}: ${(entry.value / 1000).toStringAsFixed(3)} م',
                  ),
                const Text(
                  'مجموع الأطوال لا يشمل فاقد المنشار أو توزيع القطع على الأعواد.',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: const Color(0xffffedcd),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'مواد غير محسوبة',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                for (final material in result.notCalculated)
                  Text('• ${_material(material)}'),
                const SizedBox(height: 12),
                const Text(
                  'المصدر: خطة تطبيق ورش PVC، صفحة 12. سماحية اللحام سؤال مفتوح في صفحة 14. يلزم مطابقة الكتالوج وقصّ فعلي قبل اعتماد النتائج.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _piece(CutPiece piece) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_role(piece.role)} · ${piece.axis == PieceAxis.horizontal ? 'أفقي' : 'عمودي'}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Text(
            '${piece.cutLengthMm} مم',
            key: ValueKey('cut-${piece.role.name}-${piece.axis.name}'),
            style: const TextStyle(
              fontSize: 24,
              color: Color(0xff165e69),
              fontWeight: FontWeight.bold,
            ),
          ),
          Text('طول القص التجريبي · بعد التجميع: ${piece.finishedLengthMm} مم'),
          Text(
            'الزاويتان: ${piece.startAngleDegrees}° / ${piece.endAngleDegrees}°',
          ),
          Text(
            'لكل شباك: ${piece.quantityPerWindow} · الإجمالي: ${piece.totalQuantity}',
            key: ValueKey('quantity-${piece.role.name}-${piece.axis.name}'),
          ),
        ],
      ),
    ),
  );

  String _role(PieceRole role) => switch (role) {
    PieceRole.frame => 'الحلق',
    PieceRole.sash => 'الضلفة',
    PieceRole.mullion => 'القاطع',
  };
  String _material(UncalculatedMaterial material) => switch (material) {
    UncalculatedMaterial.steelReinforcement => 'حديد التقوية',
    UncalculatedMaterial.glazingBead => 'حليات تثبيت الزجاج',
    UncalculatedMaterial.gasket => 'الجوانات',
    UncalculatedMaterial.hardware => 'المفصلات والأقفال',
    UncalculatedMaterial.drainageAndAccessories => 'التصريف وبقية الإكسسوارات',
  };
}
