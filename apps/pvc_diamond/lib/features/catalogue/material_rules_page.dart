import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';
import '../../data/catalogue_repository.dart';

class MaterialRulesPage extends StatefulWidget {
  const MaterialRulesPage({
    required this.repository,
    required this.initial,
    required this.versionKey,
    super.key,
  });
  final CatalogueRepository repository;
  final WorkshopCatalogue initial;
  final SystemVersionKey versionKey;
  @override
  State<MaterialRulesPage> createState() => _MaterialRulesPageState();
}

class _MaterialRulesPageState extends State<MaterialRulesPage> {
  late WorkshopCatalogue catalogue = widget.initial;
  String? error;
  CatalogueSystem get version =>
      catalogue.system(widget.versionKey.systemId, widget.versionKey.version)!;
  Future<void> edit(bool steel) async {
    final rule = await showDialog<Object>(
      context: context,
      builder: (_) => MaterialRuleDialog(
        steel: steel,
        profiles: catalogue.profilesOf(widget.versionKey),
      ),
    );
    if (rule == null || !mounted) return;
    try {
      final WorkshopCatalogue next;
      if (rule is SteelRule) {
        final old = version.steelRules
            .where((r) => r.id == rule.id)
            .firstOrNull;
        next = catalogue.putSteelRule(
          widget.versionKey,
          SteelRule(
            id: rule.id,
            profileId: rule.profileId,
            steelCode: rule.steelCode,
            steelName: rule.steelName,
            endDeduction: rule.endDeduction,
            minPieceLengthMm: old?.minPieceLengthMm,
          ),
        );
      } else {
        final accessory = rule as AccessoryRule;
        final old = version.accessoryRules
            .where((r) => r.id == accessory.id)
            .firstOrNull;
        next = catalogue.putAccessoryRule(
          widget.versionKey,
          AccessoryRule(
            id: accessory.id,
            materialCode: accessory.materialCode,
            nameAr: accessory.nameAr,
            unitAr: accessory.unitAr,
            openings: accessory.openings,
            quantity: accessory.quantity,
            conditions: old?.conditions ?? const [],
          ),
        );
      }
      await widget.repository.save(next);
      if (mounted) setState(() => catalogue = next);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'قاعدة غير صالحة أو الإصدار معتمد ومقفل.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked =
        version.definition.reference.approval == FormulaApproval.approved;
    return Scaffold(
      appBar: AppBar(title: const Text('قواعد المواد')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (locked)
            const Text('الإصدار معتمد ومقفل. أنشئ إصداراً جديداً للتعديل.'),
          if (error != null) Text(error!),
          Wrap(
            spacing: 12,
            children: [
              FilledButton(
                onPressed: locked ? null : () => edit(true),
                child: const Text('إضافة أو تعديل حديد'),
              ),
              OutlinedButton(
                onPressed: locked ? null : () => edit(false),
                child: const Text('إضافة أو تعديل إكسسوار'),
              ),
            ],
          ),
          if (version.steelRules.isEmpty && version.accessoryRules.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'لا قواعد مواد بعد — اضغط «إضافة أو تعديل حديد» أو «إضافة أو تعديل إكسسوار».',
                key: ValueKey('material-rules-empty'),
              ),
            ),
          for (final r in version.steelRules)
            ListTile(
              title: Text('${r.id} · ${r.steelCode}'),
              subtitle: Text(
                'قطاع ${r.profileId} · خصم كل طرف ${r.endDeduction.mm} مم · ${r.endDeduction.provenance.source}',
              ),
            ),
          for (final r in version.accessoryRules)
            ListTile(
              title: Text('${r.id} · ${r.nameAr}'),
              subtitle: Text(
                '${r.quantity.expression} · ${r.quantity.provenance.source}',
              ),
            ),
          const Text(
            'لتعديل قاعدة أدخل معرّفها نفسه. كل إدخال جديد تجريبي وغير معتمد.',
          ),
        ],
      ),
    );
  }
}

class MaterialRuleDialog extends StatefulWidget {
  const MaterialRuleDialog({
    required this.steel,
    required this.profiles,
    super.key,
  });
  final bool steel;
  final List<CatalogueProfile> profiles;
  @override
  State<MaterialRuleDialog> createState() => _MaterialRuleDialogState();
}

class _MaterialRuleDialogState extends State<MaterialRuleDialog> {
  final form = GlobalKey<FormState>();
  final fields = {
    for (final k in [
      'id',
      'code',
      'name',
      'deduction',
      'unit',
      'expression',
      'source',
    ])
      k: TextEditingController(),
  };
  String? profile;
  final openings = <OpeningMode>{};
  String? error;
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget field(String key, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: fields[key],
      decoration: InputDecoration(labelText: label),
      validator: (v) => (v ?? '').trim().isEmpty ? 'مطلوب' : null,
    ),
  );
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.steel ? 'قاعدة حديد' : 'قاعدة إكسسوار'),
    content: SizedBox(
      width: 440,
      child: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              field('id', 'معرّف القاعدة'),
              field('code', 'كود المادة'),
              field('name', 'الاسم'),
              if (widget.steel) ...[
                DropdownButtonFormField<String>(
                  items: [
                    for (final p in widget.profiles)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text('${p.code} · ${p.name}'),
                      ),
                  ],
                  onChanged: (v) => profile = v,
                  validator: (v) => v == null ? 'اختر القطاع' : null,
                  decoration: const InputDecoration(
                    labelText: 'القطاع المقوّى',
                  ),
                ),
                field('deduction', 'خصم الحديد لكل طرف مم'),
              ] else ...[
                field('unit', 'اسم وحدة الاستعمال'),
                field('expression', 'تعبير الكمية — عدد صحيح'),
                Wrap(
                  children: [
                    for (final m in OpeningMode.values)
                      FilterChip(
                        label: Text(switch (m) {
                          OpeningMode.fixed => 'ثابت',
                          OpeningMode.hingedLeft => 'مفصلي يسار',
                          OpeningMode.hingedRight => 'مفصلي يمين',
                          OpeningMode.tilt => 'قلاب',
                        }),
                        selected: openings.contains(m),
                        onSelected: (v) => setState(() {
                          if (v) {
                            openings.add(m);
                          } else {
                            openings.remove(m);
                          }
                        }),
                      ),
                  ],
                ),
                const Text('متغيرات الكمية'),
                Wrap(
                  children: [
                    for (final v in accessoryVocabulary.variables)
                      ActionChip(
                        label: Text(v.labelAr),
                        onPressed: () {
                          fields['expression']!.text += v.name;
                        },
                      ),
                  ],
                ),
              ],
              field('source', 'المصدر'),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          try {
            final p = Provenance(
              source: fields['source']!.text,
              evidence: EvidenceLevel.assumption,
              note: 'قاعدة مواد مدخلة يدوياً',
            );
            final Object r = widget.steel
                ? SteelRule(
                    id: fields['id']!.text,
                    profileId: profile!,
                    steelCode: fields['code']!.text,
                    steelName: fields['name']!.text,
                    endDeduction: SourcedMm(
                      int.parse(fields['deduction']!.text),
                      p,
                    ),
                  )
                : AccessoryRule(
                    id: fields['id']!.text,
                    materialCode: fields['code']!.text,
                    nameAr: fields['name']!.text,
                    unitAr: fields['unit']!.text,
                    openings: openings,
                    quantity: SourcedFormula(
                      id: fields['id']!.text,
                      expression: fields['expression']!.text,
                      resultUnit: FormulaUnit.count,
                      provenance: p,
                    ),
                  );
            Navigator.pop(context, r);
          } catch (_) {
            setState(
              () => error =
                  'قيم غير صالحة؛ اختر أنواع الفتح وافحص التعبير والوحدات.',
            );
          }
        },
        child: const Text('حفظ'),
      ),
    ],
  );
}
