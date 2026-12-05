import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

const formulaKeys = <String>[
  'frameCornerAngle',
  'sashCornerAngle',
  'mullionEndAngle',
  'sashDeductionAtFrame',
  'sashDeductionAtMullion',
  'mullionDeductionAtFrame',
  'mullionDeductionAtMullion',
  'sashGlassDeductionPerSide',
  'fixedGlassDeductionAtFrame',
  'fixedGlassDeductionAtMullion',
  'weldAllowancePerWeldedEnd',
];

/// Only changed values lose their previous evidence. Never changes the source.
SystemDefinition updateFormulaValues(
  SystemDefinition source,
  Map<String, int?> values,
  String note,
) {
  final json = systemDefinitionToJson(source);
  for (final e in values.entries) {
    if (!formulaKeys.contains(e.key)) {
      throw ArgumentError('Unknown formula');
    }
    final old = json[e.key] as Map<String, Object?>?;
    final unit = e.key.endsWith('Angle') ? 'degrees' : 'mm';
    if (old?[unit] == e.value) continue;
    if (e.value == null) {
      json[e.key] = null;
      continue;
    }
    json[e.key] = {
      unit: e.value,
      'provenance': {
        'source': note,
        'evidence': 'assumption',
        'note': 'تعديل يدوي تجريبي؛ يحتاج مراجعة الكتالوج والورشة.',
      },
    };
  }
  (json['reference'] as Map)['approval'] = 'experimental';
  return systemDefinitionFromJson(json);
}

class FormulaEditor extends StatefulWidget {
  const FormulaEditor({required this.system, super.key});
  final SystemDefinition system;
  @override
  State<FormulaEditor> createState() => _FormulaEditorState();
}

class _FormulaEditorState extends State<FormulaEditor> {
  final form = GlobalKey<FormState>();
  final source = TextEditingController();
  late final json = systemDefinitionToJson(widget.system);
  late final fields = {
    for (final key in formulaKeys)
      key: TextEditingController(
        text:
            ((json[key] as Map?)?[key.endsWith('Angle') ? 'degrees' : 'mm'])
                ?.toString() ??
            '',
      ),
  };
  String? error;
  @override
  void dispose() {
    source.dispose();
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('معادلات إصدار تجريبي جديد')),
    body: Form(
      key: form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'تعديل قيم الخصومات والسماحيات. الحفظ ينشئ إصداراً جديداً؛ لا يغيّر الإصدار الأصلي أو التصاميم المحفوظة.',
          ),
          const Text(
            'الضلفة = المقاس − خصم الجهة الأولى − خصم الجهة الثانية\nالزجاج = الضلفة بعد التجميع − خصمين للزجاج\nالقص = طول التجميع + سماحية كل طرف ملحوم',
          ),
          const SizedBox(height: 16),
          for (final e in fields.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: TextFormField(
                key: ValueKey(e.key),
                controller: e.value,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: formulaLabelAr(e.key),
                  suffixText: e.key.endsWith('Angle') ? 'درجة' : 'مم',
                  helperText: json[e.key] == null
                      ? 'غير معروف؛ تركه فارغاً يبقيه مجهولاً'
                      : evidenceLabelAr(
                          EvidenceLevel.values.byName(
                            ((json[e.key] as Map)['provenance']
                                    as Map)['evidence']
                                as String,
                          ),
                        ),
                ),
                validator: (text) {
                  if (text!.isEmpty) {
                    return e.key.startsWith('fixedGlass')
                        ? null
                        : 'القيمة مطلوبة';
                  }
                  final n = int.tryParse(text);
                  final angle = e.key.endsWith('Angle');
                  return n == null ||
                          n < (angle ? 1 : 0) ||
                          n > (angle ? 90 : 10000)
                      ? 'أدخل عدداً صحيحاً ضمن المجال'
                      : null;
                },
              ),
            ),
          TextFormField(
            controller: source,
            decoration: const InputDecoration(
              labelText: 'مصدر التعديل أو ملاحظة المراجعة',
            ),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'اذكر مصدر التعديل' : null,
          ),
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              try {
                final updated = updateFormulaValues(widget.system, {
                  for (final e in fields.entries)
                    e.key: e.value.text.isEmpty
                        ? null
                        : int.parse(e.value.text),
                }, source.text.trim());
                Navigator.pop(context, updated);
              } catch (_) {
                setState(
                  () => error =
                      'القيم لا تشكل نظاماً صالحاً. راجع الخصومات ودعم الزجاج الثابت.',
                );
              }
            },
            child: const Text('متابعة لإنشاء الإصدار'),
          ),
        ],
      ),
    ),
  );
}
