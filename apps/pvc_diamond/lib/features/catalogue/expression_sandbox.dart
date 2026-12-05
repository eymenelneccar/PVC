import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../app/theme.dart';
import '../library/saved_designs_page.dart' show askTitle;

/// In-memory experiment. Does not change catalogue or manufacturing formulas.
class ExpressionSandbox extends StatefulWidget {
  const ExpressionSandbox({this.onSave, super.key});
  final Future<void> Function(SystemFormula)? onSave;
  @override
  State<ExpressionSandbox> createState() => _ExpressionSandboxState();
}

final _allVariables = {
  for (final t in FormulaTarget.values)
    for (final v in t.vocabulary.variables) v.name: v,
}.values.toList();

class _ExpressionSandboxState extends State<ExpressionSandbox> {
  final expression = TextEditingController(
    text: 'span - deductStart - deductEnd',
  );
  late final values = {
    for (final v in _allVariables)
      v.name: TextEditingController(
        text: switch (v.name) {
          'span' => '600',
          'deductStart' || 'deductEnd' => '34',
          'H' => '1500',
          'W' => '1200',
          'sashes' => '2',
          _ => '0',
        },
      ),
  };
  FormulaUnit unit = FormulaUnit.mm;
  FormulaTarget target = FormulaTarget.experiment;
  MillimetrePolicy policy = MillimetrePolicy.exact;
  FormulaException? error;
  String? result;
  String? detail;
  String? inputError;

  Future<String?> _ask(String label) => askTitle(context, label, '');
  @override
  void initState() {
    super.initState();
    _calculate();
  }

  @override
  void dispose() {
    expression.dispose();
    for (final c in values.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _insert(String text) {
    final selection = expression.selection;
    final start = selection.isValid ? selection.start : expression.text.length;
    final end = selection.isValid ? selection.end : start;
    expression.value = TextEditingValue(
      text: expression.text.replaceRange(start, end, text),
      selection: TextSelection.collapsed(offset: start + text.length),
    );
    _calculate();
  }

  String _unitLabel(FormulaUnit u) => switch (u) {
    FormulaUnit.mm => 'مم',
    FormulaUnit.degrees => 'درجة',
    _ => 'عدد',
  };

  /// Always ends in setState, whatever goes wrong, so the screen never keeps
  /// a stale result or message.
  void _calculate() {
    FormulaException? nextError;
    String? next;
    String? nextDetail;
    String? invalid;
    try {
      final compiled = CompiledFormula.compile(
        expression.text,
        target.vocabulary,
        resultUnit: unit,
      );
      final data = <String, Object>{};
      for (final name in compiled.variables) {
        try {
          data[name] = Rational.parse(values[name]!.text);
        } on FormatException {
          invalid = 'قيمة «$name» ليست رقماً صالحاً (مثال: 34 أو -5 أو ٩٨٫٥).';
          break;
        }
      }
      if (invalid == null) {
        if (unit == FormulaUnit.mm) {
          final r = compiled.evaluateMillimetres(data, policy: policy);
          next = '${r.mm} مم';
          final exact = r.exactValue;
          final parts = <String>[
            if (!exact.isInteger)
              'القيمة الدقيقة ${exact.isApproximate() ? '≈ ' : ''}'
                  '${exact.toDecimalString()} مم ($exact)',
            if (r.rounded) 'تم التقريب حسب السياسة المختارة',
          ];
          nextDetail = parts.isEmpty ? null : parts.join(' · ');
        } else {
          final v = compiled.evaluate(data).value;
          next =
              '${v.isApproximate() ? '≈ ' : ''}${v.toDecimalString()} '
              '${_unitLabel(unit)}';
          nextDetail = v.isInteger ? null : 'القيمة الدقيقة: $v';
        }
      }
    } on FormulaException catch (e) {
      nextError = e;
    } on Object {
      invalid = 'تعذّر الحساب بهذه القيم.';
    }
    setState(() {
      error = nextError;
      result = invalid == null ? next : null;
      detail = invalid == null ? nextDetail : null;
      inputError = invalid;
    });
  }

  void _selectError(FormulaException e) {
    final start = e.offset.clamp(0, expression.text.length);
    expression.selection = TextSelection(
      baseOffset: start,
      extentOffset: (start + e.length).clamp(start, expression.text.length),
    );
  }

  Widget _outcome() {
    if (error case final e?) {
      return _Box(
        key: const ValueKey('outcome'),
        color: Palette.danger,
        background: Palette.dangerSoft,
        icon: Icons.error_outline,
        children: [
          Text(
            e.messageAr,
            key: const ValueKey('expression-error'),
            style: const TextStyle(
              color: Palette.danger,
              fontWeight: FontWeight.w700,
            ),
          ),
          Row(
            children: [
              Text(
                'الموضع ${e.offset + 1} · الطول ${e.length}',
                style: const TextStyle(color: Palette.muted, fontSize: 13),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _selectError(e),
                child: const Text('تحديد موضع الخطأ'),
              ),
            ],
          ),
        ],
      );
    }
    if (inputError case final message?) {
      return _Box(
        key: const ValueKey('outcome'),
        color: Palette.warning,
        background: Palette.warningSoft,
        icon: Icons.edit_note,
        children: [Text(message, key: const ValueKey('input-error'))],
      );
    }
    return _Box(
      key: const ValueKey('outcome'),
      color: Palette.primary,
      background: Palette.primarySoft,
      icon: Icons.calculate_outlined,
      children: [
        SelectableText(
          result ?? '—',
          key: const ValueKey('expression-result'),
          textDirection: TextDirection.rtl,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: Palette.primaryDark,
          ),
        ),
        if (detail case final d?)
          Text(d, style: const TextStyle(color: Palette.muted, fontSize: 13)),
        if (RegExp(r'\b(round|ceil)\s*\(').hasMatch(expression.text))
          const Text(
            'التعبير فيه تقريب صريح داخل round أو ceil؛ القيمة الدقيقة تشمل أثره.',
            style: TextStyle(color: Palette.warning, fontSize: 13),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مختبر المعادلات')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'تجربة مستقلة: لا تُحفظ ولا تغيّر حسابات التصنيع. الأطوال داخل '
              'التعبير تُكتب بوحدتها مثل 34mm، وقيم المتغيرات تحت بوحداتها.',
              style: TextStyle(color: Palette.muted),
            ),
            if (widget.onSave != null) ...[
              DropdownButtonFormField<FormulaTarget>(
                initialValue: target,
                decoration: const InputDecoration(labelText: 'هدف المعادلة'),
                items: [
                  for (final t in FormulaTarget.values)
                    DropdownMenuItem(value: t, child: Text(t.labelAr)),
                ],
                onChanged: (v) {
                  target = v!;
                  unit = target.resultUnit;
                  _calculate();
                },
              ),
              FilledButton(
                onPressed: error != null
                    ? null
                    : () async {
                        final id = await _ask('معرّف المعادلة');
                        if (id == null || !mounted) return;
                        final source = await _ask('المصدر وملاحظة التعديل');
                        if (source == null || !mounted) return;
                        try {
                          await widget.onSave!(
                            SystemFormula(
                              target: target,
                              formula: SourcedFormula(
                                id: id,
                                expression: expression.text,
                                resultUnit: target.resultUnit,
                                rounding: policy,
                                provenance: Provenance(
                                  source: source,
                                  evidence: EvidenceLevel.assumption,
                                  note: 'تأليف يدوي تجريبي',
                                ),
                              ),
                            ),
                          );
                          if (context.mounted) Navigator.pop(context);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'تعذّر حفظ المعادلة؛ تحقق من الهدف والمعرّف والوحدة.',
                                ),
                              ),
                            );
                          }
                        }
                      },
                child: const Text('حفظ في الإصدار'),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('expression'),
              controller: expression,
              textDirection: TextDirection.ltr,
              maxLines: 3,
              minLines: 1,
              onChanged: (_) => _calculate(),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
              decoration: const InputDecoration(labelText: 'التعبير'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final token in [
                  ' + ',
                  ' - ',
                  ' * ',
                  ' / ',
                  '(',
                  ')',
                  'min(',
                  'max(',
                  'round(',
                  'ceil(',
                  '34mm',
                ])
                  ActionChip(
                    label: Text(token, textDirection: TextDirection.ltr),
                    onPressed: () => _insert(token),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            // Result right under the expression, visible while typing.
            _outcome(),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<FormulaUnit>(
                    initialValue: unit,
                    decoration: const InputDecoration(
                      labelText: 'وحدة النتيجة',
                    ),
                    items: [
                      for (final u in [
                        FormulaUnit.mm,
                        FormulaUnit.count,
                        FormulaUnit.degrees,
                      ])
                        DropdownMenuItem(value: u, child: Text(_unitLabel(u))),
                    ],
                    onChanged: (v) {
                      unit = v!;
                      _calculate();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<MillimetrePolicy>(
                    initialValue: policy,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'تقريب المليمتر النهائي',
                    ),
                    items: [
                      for (final p in MillimetrePolicy.values)
                        DropdownMenuItem(
                          value: p,
                          child: Text(switch (p) {
                            MillimetrePolicy.exact => 'دقيق — رفض الكسور',
                            MillimetrePolicy.roundHalfAwayFromZero =>
                              'أقرب صحيح (النصف بعيداً عن الصفر)',
                            MillimetrePolicy.ceil => 'للأعلى',
                            MillimetrePolicy.floor => 'للأسفل',
                          }),
                        ),
                    ],
                    onChanged: unit != FormulaUnit.mm
                        ? null
                        : (v) {
                            policy = v!;
                            _calculate();
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'المتغيرات وقيم التجربة',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final v in target.vocabulary.variables)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: ValueKey('value-${v.name}'),
                        controller: values[v.name],
                        textDirection: TextDirection.ltr,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        onChanged: (_) => _calculate(),
                        decoration: InputDecoration(
                          labelText:
                              '${v.labelAr} · ${v.name} (${_unitLabel(v.unit)})',
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'إضافة ${v.name} إلى التعبير',
                      onPressed: () => _insert(v.name),
                      icon: const Icon(
                        Icons.add_circle_outline,
                        color: Palette.primary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Box extends StatelessWidget {
  const _Box({
    required this.color,
    required this.background,
    required this.icon,
    required this.children,
    super.key,
  });
  final Color color;
  final Color background;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    ),
  );
}
