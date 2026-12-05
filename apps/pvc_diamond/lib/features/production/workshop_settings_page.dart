import '../../widgets/decimal_amount.dart';
import '../../data/production_repository.dart';
import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';
import '../../data/workshop_settings.dart';

class WorkshopSettingsPage extends StatefulWidget {
  const WorkshopSettingsPage({
    required this.settings,
    this.repository,
    super.key,
  });
  final WorkshopSettings settings;
  final ProductionRepository? repository;
  @override
  State<WorkshopSettingsPage> createState() => _WorkshopSettingsPageState();
}

class _WorkshopSettingsPageState extends State<WorkshopSettingsPage> {
  late WorkshopSettings settings = widget.settings;
  String? error;
  Future<void> edit(bool saw) async {
    final result = await showDialog<Object>(
      context: context,
      builder: (_) => SettingsDialog(saw: saw),
    );
    if (result == null || !mounted) return;
    final next = WorkshopSettings(
      saws: {...settings.saws},
      conversions: {...settings.conversions},
    );
    if (result is SawSettings) next.saws[result.material] = result;
    if (result is UnitConversion) {
      next.conversions[result.materialCode] = result;
    }
    try {
      final repo = widget.repository;
      if (repo == null) throw StateError('Persistent repository required');
      await repo.saveSettings(next);
      if (mounted) setState(() => settings = next);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر حفظ إعدادات الورشة.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إعدادات الورشة')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'أدخل الأرقام من إعدادات المنشار والمورد. لا توجد قيم مفترضة.',
        ),
        if (error != null) Text(error!),
        Wrap(
          spacing: 12,
          children: [
            FilledButton(
              onPressed: () => edit(true),
              child: const Text('إعداد منشار'),
            ),
            OutlinedButton(
              onPressed: () => edit(false),
              child: const Text('تحويل شراء'),
            ),
          ],
        ),
        for (final s in settings.saws.values)
          ListTile(
            title: Text(s.nameAr),
            subtitle: Text(
              '${s.material == CutMaterial.steel ? 'حديد' : 'بروفيل PVC'} · الشفرة ${s.kerfMicrometres / 1000} مم · ${s.provenance.source}',
            ),
          ),
        for (final c in settings.conversions.values)
          ListTile(
            title: Text(c.materialCode),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecimalAmount(
                  value: c.usagePerPurchase,
                  unit: c.usageUnit.labelAr,
                  prefix: '1 ${c.purchaseUnitAr} = ',
                ),
                Text(c.provenance.source),
              ],
            ),
          ),
      ],
    ),
  );
}

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({required this.saw, super.key});
  final bool saw;
  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  final form = GlobalKey<FormState>();
  final fields = {
    for (final k in [
      'code',
      'name',
      'kerf',
      'trim',
      'bar',
      'minimum',
      'angles',
      'ratio',
      'source',
    ])
      k: TextEditingController(),
  };
  CutMaterial material = CutMaterial.pvcProfile;
  UsageUnit usage = UsageUnit.metre;
  String? error;
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget field(String k, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: fields[k],
      decoration: InputDecoration(labelText: label),
      validator: (v) => (v ?? '').trim().isEmpty ? 'مطلوب' : null,
    ),
  );
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.saw ? 'إعداد منشار بمصدر' : 'وحدة شراء بمصدر'),
    content: SizedBox(
      width: 440,
      child: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              field('code', widget.saw ? 'معرّف الإعداد' : 'كود المادة'),
              field('name', widget.saw ? 'اسم المنشار' : 'اسم وحدة الشراء'),
              if (widget.saw) ...[
                DropdownButtonFormField<CutMaterial>(
                  initialValue: material,
                  items: [
                    for (final m in CutMaterial.values)
                      DropdownMenuItem(
                        value: m,
                        child: Text(m == CutMaterial.steel ? 'حديد' : 'PVC'),
                      ),
                  ],
                  onChanged: (v) => material = v!,
                ),
                field('kerf', 'الشفرة ميكرومتر (3.2 مم = 3200)'),
                field('trim', 'تنظيف البداية مم'),
                field('bar', 'طول العود مم'),
                field('minimum', 'أقل باقٍ قابل للحفظ مم'),
                field('angles', 'الزوايا بفواصل مثل 45,90'),
              ] else ...[
                DropdownButtonFormField<UsageUnit>(
                  initialValue: usage,
                  items: [
                    for (final u in UsageUnit.values)
                      DropdownMenuItem(value: u, child: Text(u.labelAr)),
                  ],
                  onChanged: (v) => usage = v!,
                ),
                field('ratio', 'الاستهلاك لكل وحدة شراء (عدد عشري)'),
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
              note: 'إعداد ورشة مدخل يدوياً — تجريبي',
            );
            final Object value = widget.saw
                ? SawSettings(
                    id: fields['code']!.text,
                    nameAr: fields['name']!.text,
                    material: material,
                    kerfMicrometres: int.parse(fields['kerf']!.text),
                    trimStartMm: int.parse(fields['trim']!.text),
                    defaultBarLengthMm: int.parse(fields['bar']!.text),
                    minReusableOffcutMm: int.parse(fields['minimum']!.text),
                    allowedAngles: fields['angles']!.text
                        .split(',')
                        .map(int.parse)
                        .toSet(),
                    provenance: p,
                  )
                : UnitConversion(
                    materialCode: fields['code']!.text,
                    purchaseUnitAr: fields['name']!.text,
                    usageUnit: usage,
                    usagePerPurchase: Rational.parse(fields['ratio']!.text),
                    provenance: p,
                  );
            Navigator.pop(context, value);
          } catch (_) {
            setState(() => error = 'قيم غير صالحة. راجع الوحدات والمجالات.');
          }
        },
        child: const Text('حفظ'),
      ),
    ],
  );
}
