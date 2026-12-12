import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';
import '../../data/catalogue_repository.dart';
import '../library/saved_designs_page.dart' show askTitle;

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
  Future<void> edit(bool steel, {AccessoryRule? initial}) async {
    final rule = await showDialog<Object>(
      context: context,
      builder: (_) => MaterialRuleDialog(
        steel: steel,
        profiles: catalogue.profilesOf(widget.versionKey),
        initial: initial,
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
        next = catalogue.putAccessoryRule(
          widget.versionKey,
          rule as AccessoryRule,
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

  Future<void> editGlassWeight() async {
    final current = version.glassGramsPerSquareMetre;
    final text = await askTitle(
      context,
      'وزن الزجاج المعتمد كغ/م² (فارغ = غير معروف)',
      current == null ? '' : '${current / 1000}',
    );
    if (text == null || !mounted) return;
    final kg = text.trim().isEmpty ? null : double.tryParse(text.trim());
    if (text.trim().isNotEmpty && (kg == null || kg <= 0 || kg > 200)) {
      setState(() => error = 'أدخل وزناً بين 0 و200 كغ/م².');
      return;
    }
    try {
      final next = catalogue.setGlassWeight(
        widget.versionKey,
        kg == null ? null : (kg * 1000).round(),
      );
      await widget.repository.save(next);
      if (mounted) {
        setState(() {
          catalogue = next;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'الإصدار معتمد ومقفل.');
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
          ListTile(
            key: const ValueKey('glass-weight'),
            contentPadding: EdgeInsets.zero,
            title: const Text('وزن الزجاج المعتمد لهذا الإصدار'),
            subtitle: Text(
              version.glassGramsPerSquareMetre == null
                  ? 'غير معروف — قواعد المفصلات حسب الوزن لن تُحسب'
                  : '${version.glassGramsPerSquareMetre! / 1000} كغ/م²',
            ),
            trailing: IconButton(
              tooltip: 'تعديل وزن الزجاج',
              onPressed: locked ? null : editGlassWeight,
              icon: const Icon(Icons.edit_outlined),
            ),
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
              key: ValueKey('accessory-${r.id}'),
              title: Text('${r.id} · ${r.nameAr} · ${r.colour.labelAr}'),
              subtitle: Text(
                '${r.quantity.expression} · ${accessoryConditionsAr(r)} · '
                'المصدر: ${r.quantity.provenance.source}',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: locked ? null : () => edit(false, initial: r),
            ),
          const Text(
            'اضغط قاعدة الإكسسوار لتعديلها. كل إدخال جديد تجريبي وغير معتمد.',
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
    this.initial,
    super.key,
  });
  final bool steel;
  final List<CatalogueProfile> profiles;

  /// Accessory rule being edited; null for a new rule.
  final AccessoryRule? initial;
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
  final conditions = <_ConditionRow>[];
  AccessoryColour colour = AccessoryColour.fixed;
  String? error;

  @override
  void initState() {
    super.initState();
    final r = widget.initial;
    if (r == null) return;
    fields['id']!.text = r.id;
    fields['code']!.text = r.materialCode;
    fields['name']!.text = r.nameAr;
    fields['unit']!.text = r.unitAr;
    fields['expression']!.text = r.quantity.expression;
    fields['source']!.text = r.quantity.provenance.source;
    openings.addAll(r.openings);
    colour = r.colour;
    for (final c in r.conditions) {
      conditions.add(_ConditionRow(c.variable, c.min, c.max));
    }
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    for (final c in conditions) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _condition(int i) {
    final c = conditions[i];
    int? parse(String v) => v.trim().isEmpty ? null : int.tryParse(v.trim());
    return Padding(
      key: ObjectKey(c),
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: DropdownButtonFormField<String>(
              key: ValueKey('condition-variable-$i'),
              initialValue: c.variable,
              isExpanded: true,
              items: [
                for (final v in accessoryVocabulary.variables)
                  DropdownMenuItem(value: v.name, child: Text(v.labelAr)),
              ],
              onChanged: (v) => c.variable = v!,
              decoration: const InputDecoration(labelText: 'المتغير'),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 2,
            child: TextFormField(
              key: ValueKey('condition-min-$i'),
              controller: c.min,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'من'),
              validator: (v) =>
                  v!.trim().isNotEmpty && parse(v) == null ? 'عدد صحيح' : null,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 2,
            child: TextFormField(
              key: ValueKey('condition-max-$i'),
              controller: c.max,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'إلى'),
              validator: (v) =>
                  v!.trim().isNotEmpty && parse(v) == null ? 'عدد صحيح' : null,
            ),
          ),
          IconButton(
            tooltip: 'حذف الشرط',
            onPressed: () => setState(() => conditions.removeAt(i).dispose()),
            icon: const Icon(Icons.remove_circle_outline),
          ),
        ],
      ),
    );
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
                const SizedBox(height: 8),
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'شروط (اختيارية): تُطبَّق القاعدة فقط حين تقع القيمة في '
                    'المجال، مثلاً وزن الضلفة من 41 كغ، أو ارتفاع الضلفة من '
                    '1001 إلى 1600 مم.',
                  ),
                ),
                for (var i = 0; i < conditions.length; i++) _condition(i),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const ValueKey('add-condition'),
                    onPressed: () => setState(
                      () => conditions.add(
                        _ConditionRow(accessoryVocabulary.variables.first.name),
                      ),
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة شرط'),
                  ),
                ),
                SwitchListTile(
                  key: const ValueKey('follows-profile-colour'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('لون الإكسسوار بلون القطاع'),
                  subtitle: const Text('مثل المقبض وأغطية المفصلات'),
                  value: colour == AccessoryColour.followsProfile,
                  onChanged: (v) => setState(
                    () => colour = v
                        ? AccessoryColour.followsProfile
                        : AccessoryColour.fixed,
                  ),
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
                    colour: colour,
                    conditions: [for (final c in conditions) c.toCondition()],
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

class _ConditionRow {
  _ConditionRow(this.variable, [int? min, int? max])
    : min = TextEditingController(text: min?.toString() ?? ''),
      max = TextEditingController(text: max?.toString() ?? '');
  String variable;
  final TextEditingController min;
  final TextEditingController max;

  /// Throws [ArgumentError] when neither bound is given or min > max.
  RangeCondition toCondition() {
    int? read(TextEditingController c) =>
        c.text.trim().isEmpty ? null : int.parse(c.text.trim());
    return RangeCondition(variable, min: read(min), max: read(max));
  }

  void dispose() {
    min.dispose();
    max.dispose();
  }
}
