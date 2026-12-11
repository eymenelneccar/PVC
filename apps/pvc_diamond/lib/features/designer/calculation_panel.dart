import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../app/theme.dart';

/// Experimental output only. No export/production action until data is approved.
class CalculationPanel extends StatelessWidget {
  const CalculationPanel({
    required this.design,
    this.system,
    this.formulas,
    super.key,
  });

  final GridWindowDesign design;
  final SystemDefinition? system;

  /// Authored formulas of the system version; null = fixed numbers.
  final FormulaSet? formulas;

  @override
  Widget build(BuildContext context) {
    final GridWindowCalculation result;
    try {
      result = calculateGridWindow(
        design,
        system ?? experimentalAtlantik750,
        formulas: formulas,
      );
    } on FormulaRejection catch (error) {
      return _Notice(
        key: const ValueKey('calculation-error'),
        icon: Icons.functions,
        color: Palette.danger,
        background: Palette.dangerSoft,
        title: 'لم تُحسب أي قطع: معادلة النظام رفضت التصميم',
        message: error.messageAr,
      );
    } on EngineRejection catch (error) {
      return _Notice(
        key: const ValueKey('calculation-error'),
        icon: Icons.block,
        color: Palette.danger,
        background: Palette.dangerSoft,
        title: 'لم تُحسب أي قطع',
        message: _rejection(error),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context, result),
            const SizedBox(height: 14),
            _summary(result),
            const SizedBox(height: 16),
            _Section(
              title: 'قائمة القص',
              subtitle: 'الأطوال بالمليمتر · مجمّعة حسب القطعة',
              child: wide ? _cutTable(result) : _cutList(result),
            ),
            const SizedBox(height: 16),
            _Section(
              title: 'الزجاج',
              subtitle: 'مقاس اللوح النهائي، لا مقاس الفتحة',
              child: _glass(result, wide),
            ),
            const SizedBox(height: 16),
            _assumptions(context, result),
          ],
        );
      },
    );
  }

  String _rejection(EngineRejection error) => switch (error.reason) {
    RejectionReason.unsupportedOpening =>
      _hasFixed
          ? 'الخانة الثابتة غير متاحة لهذا النظام: خصم الزجاج الثابت غير موثّق في المصدر. حوّلها إلى ضلفة أو انتظر بيانات الكتالوج.'
          : 'نوع الفتح هذا غير مدعوم في هذا النظام.',
    RejectionReason.tooSmall =>
      'إحدى الخانات صغيرة على خصومات هذا النظام. كبّر العرض أو الارتفاع، أو قلّل عدد الخانات.',
    RejectionReason.systemMismatch => 'النظام المحدد لا يطابق نظام الحساب.',
    RejectionReason.unsupportedGeometry =>
      'زوايا الوصل في هذا النظام غير مدعومة بهذا الحساب.',
  };

  bool get _hasFixed => design.columns.any(
    (c) => c.rows.any((r) => r.opening == OpeningMode.fixed),
  );

  Widget _header(BuildContext context, GridWindowCalculation r) => Wrap(
    spacing: 12,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text('نتائج الحساب', style: Theme.of(context).textTheme.titleLarge),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Palette.warningSoft,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'تجريبي · غير معتمد للتصنيع',
          style: TextStyle(
            color: Palette.warning,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      Text(
        '${r.system.systemName} · ${r.system.version} · ${r.windowQuantity} شباك',
        style: const TextStyle(color: Palette.muted),
      ),
    ],
  );

  Widget _summary(GridWindowCalculation r) {
    final byRole = r.profileCutLengthMmByRole;
    String metres(int mm) => (mm / 1000).toStringAsFixed(2);
    final pieces = r.pieces.fold(0, (s, p) => s + p.totalQuantity);
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _Stat('قطع البروفيل', '$pieces', 'قطعة'),
        for (final role in PieceRole.values)
          if (byRole[role] case final mm?)
            _Stat('أطوال ${roleLabel(role)}', metres(mm), 'م'),
        _Stat('ألواح الزجاج', '${r.totalGlassPanes}', 'لوح'),
        _Stat(
          'مساحة الزجاج',
          (r.totalGlassAreaMm2 / 1000000).toStringAsFixed(2),
          'م²',
          valueKey: const ValueKey('glass-area'),
        ),
      ],
    );
  }

  Widget _cutTable(GridWindowCalculation r) {
    const head = TextStyle(
      fontWeight: FontWeight.w700,
      color: Palette.muted,
      fontSize: 13,
    );
    TableRow row(List<Widget> cells, {Color? color}) => TableRow(
      decoration: BoxDecoration(color: color),
      children: [
        for (final c in cells)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: c,
          ),
      ],
    );
    return Table(
      columnWidths: const {0: FlexColumnWidth(1.6)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: const TableBorder(
        horizontalInside: BorderSide(color: Palette.border),
      ),
      children: [
        row(const [
          Text('القطعة', style: head),
          Text('طول القص', style: head),
          Text('بعد التجميع', style: head),
          Text('الزاويتان', style: head),
          Text('لكل شباك', style: head),
          Text('الإجمالي', style: head),
        ], color: const Color(0xfff7f8f7)),
        for (final p in r.pieces)
          row([
            Row(
              children: [
                _RoleDot(p.role),
                const SizedBox(width: 8),
                Flexible(child: Text(pieceLabel(p))),
              ],
            ),
            _num(
              '${p.cutLengthMm}',
              bold: true,
              key: ValueKey(
                'cut-${p.role.name}-${p.axis.name}-${p.finishedLengthMm}',
              ),
            ),
            _num('${p.finishedLengthMm}'),
            _num('${p.startAngleDegrees}° / ${p.endAngleDegrees}°'),
            _num('${p.quantityPerWindow}'),
            _num('${p.totalQuantity}', bold: true),
          ]),
      ],
    );
  }

  Widget _cutList(GridWindowCalculation r) => Column(
    children: [
      for (final (i, p) in r.pieces.indexed) ...[
        if (i > 0) const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              _RoleDot(p.role),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pieceLabel(p),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'بعد التجميع ${p.finishedLengthMm} · ${p.startAngleDegrees}°/${p.endAngleDegrees}° · لكل شباك ${p.quantityPerWindow}',
                      style: const TextStyle(
                        color: Palette.muted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _num(
                    '${p.cutLengthMm}',
                    bold: true,
                    size: 18,
                    key: ValueKey(
                      'cut-${p.role.name}-${p.axis.name}-${p.finishedLengthMm}',
                    ),
                  ),
                  Text(
                    '× ${p.totalQuantity}',
                    style: const TextStyle(color: Palette.muted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ],
  );

  Widget _glass(GridWindowCalculation r, bool wide) => Column(
    children: [
      for (final (i, g) in r.glass.indexed) ...[
        if (i > 0) const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(
                Icons.window_outlined,
                color: Palette.primary,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  g.location == GlassLocation.sash ? 'زجاج ضلفة' : 'زجاج ثابت',
                ),
              ),
              _num(
                '${g.widthMm} × ${g.heightMm}',
                bold: true,
                size: 17,
                key: const ValueKey('glass-size'),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: wide ? 140 : 64,
                child: Text(
                  wide
                      ? 'لكل شباك ${g.quantityPerWindow} · الإجمالي ${g.totalQuantity}'
                      : '× ${g.totalQuantity}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(color: Palette.muted),
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );

  Widget _assumptions(BuildContext context, GridWindowCalculation r) => Card(
    color: Palette.warningSoft,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: Color(0xfff3dfb8)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        leading: const Icon(Icons.info_outline, color: Palette.warning),
        title: const Text(
          'افتراضات ومواد غير محسوبة',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        childrenPadding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'غير محسوب في هذه النسخة:',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          for (final m in r.notCalculated) Text('• ${materialLabel(m)}'),
          if (r.formulaTrace case final trace?) ...[
            const SizedBox(height: 10),
            const Text(
              'معادلات النظام المستعملة:',
              key: ValueKey('formula-trace'),
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final n in trace.notesAr) Text('• $n'),
          ],
          const SizedBox(height: 10),
          const Text(
            'الخصومات من خطة تطبيق ورش PVC، صفحة 12. سماحية اللحام (0 مم) وزاوية الضلفة (45°) افتراضان مؤقتان؛ الصفحة 14 تذكر 2–3 مم كسؤال مفتوح. وصلات القواطع وفاقد المنشار غير محسوبة. يلزم مطابقة الكتالوج وقصّ فعلي قبل الاعتماد.',
          ),
        ],
      ),
    ),
  );
}

String roleLabel(PieceRole role) => switch (role) {
  PieceRole.frame => 'الحلق',
  PieceRole.sash => 'الضلفة',
  PieceRole.mullion => 'القواطع',
};

String pieceLabel(CutPiece p) => switch ((p.role, p.axis)) {
  (PieceRole.frame, PieceAxis.horizontal) => 'حلق · أفقي',
  (PieceRole.frame, PieceAxis.vertical) => 'حلق · عمودي',
  (PieceRole.sash, PieceAxis.horizontal) => 'ضلفة · أفقي',
  (PieceRole.sash, PieceAxis.vertical) => 'ضلفة · عمودي',
  (PieceRole.mullion, PieceAxis.horizontal) => 'قاطع أفقي',
  (PieceRole.mullion, PieceAxis.vertical) => 'قاطع عمودي',
};

String materialLabel(UncalculatedMaterial m) => switch (m) {
  UncalculatedMaterial.steelReinforcement => 'حديد التقوية',
  UncalculatedMaterial.glazingBead => 'كلبس تثبيت الزجاج',
  UncalculatedMaterial.gasket => 'الجوانات',
  UncalculatedMaterial.hardware => 'المفصلات والأقفال',
  UncalculatedMaterial.drainageAndAccessories => 'التصريف وبقية الإكسسوارات',
};

Widget _num(String text, {bool bold = false, double size = 15, Key? key}) =>
    Text(
      text,
      key: key,
      textDirection: TextDirection.ltr,
      style: TextStyle(
        fontSize: size,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

class _RoleDot extends StatelessWidget {
  const _RoleDot(this.role);
  final PieceRole role;
  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: switch (role) {
        PieceRole.frame => Palette.primaryDark,
        PieceRole.sash => const Color(0xff3c9aa5),
        PieceRole.mullion => const Color(0xffb07d2b),
      },
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.unit, {this.valueKey});
  final String label;
  final String value;
  final String unit;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 140),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Palette.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Palette.muted, fontSize: 13)),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              key: valueKey,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Palette.primaryDark,
              ),
            ),
            const SizedBox(width: 4),
            Text(unit, style: const TextStyle(color: Palette.muted)),
          ],
        ),
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  subtitle,
                  style: const TextStyle(color: Palette.muted, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        child,
      ],
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.message,
    super.key,
  });
  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: color.withValues(alpha: 0.25)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(color: color, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(message),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Exposed for the designer page to show the same notice style.
Widget notice({required String title, required String message, Key? key}) =>
    _Notice(
      key: key,
      icon: Icons.edit_note,
      color: Palette.warning,
      background: Palette.warningSoft,
      title: title,
      message: message,
    );
