import '../pricing/pricing_settings_page.dart';
import '../owner/owner_pin.dart';
import '../../data/quote_repository.dart';
import '../../data/pricing_models.dart' show decimalInput, moneyText;
import '../../widgets/decimal_amount.dart';
import '../designer/design_state.dart' show normalizeDigits;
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
  Future<void> edit(bool saw, {UnitConversion? initial}) async {
    final result = await showDialog<Object>(
      context: context,
      builder: (_) => SettingsDialog(saw: saw, initial: initial),
    );
    if (result == null || !mounted) return;
    final next = WorkshopSettings(
      minimumGlassAreaMm2: settings.minimumGlassAreaMm2,
      minimumGlassAreaSource: settings.minimumGlassAreaSource,
      installationGapMm: settings.installationGapMm,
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

  Future<void> editGlassMinimum() async {
    final value = TextEditingController(
      text: settings.minimumGlassAreaMm2 == null
          ? ''
          : (settings.minimumGlassAreaMm2! / 1000000).toString(),
    );
    final source = TextEditingController(text: settings.minimumGlassAreaSource);
    String? problem;
    final route = DialogRoute<WorkshopSettings>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('حد مساحة الزجاج عند المصنع'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const ValueKey('glass-minimum-area'),
                  controller: value,
                  decoration: const InputDecoration(
                    labelText: 'الحد الأدنى للوح بالمتر المربع',
                    helperText: 'اختياري — اتركه فارغاً لإلغاء الحد',
                  ),
                ),
                TextField(
                  key: const ValueKey('glass-minimum-source'),
                  controller: source,
                  decoration: const InputDecoration(
                    labelText: 'المصدر: اسم المصنع أو قائمة شروطه',
                  ),
                ),
                if (problem != null) Text(problem!),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                final text = normalizeDigits(
                  value.text,
                ).trim().replaceAll('٫', '.').replaceAll('،', '.');
                final area = text.isEmpty ? null : double.tryParse(text);
                if (text.isNotEmpty &&
                    (area == null ||
                        !area.isFinite ||
                        area * 1000000 < 1 ||
                        area > 100 ||
                        (area * 1000000 - (area * 1000000).round()).abs() >
                            0.000001 ||
                        source.text.trim().isEmpty)) {
                  refresh(
                    () => problem = 'أدخل مساحة موجبة حتى 100 م² مع مصدرها.',
                  );
                  return;
                }
                Navigator.pop(
                  context,
                  WorkshopSettings(
                    saws: settings.saws,
                    conversions: settings.conversions,
                    installationGapMm: settings.installationGapMm,
                    minimumGlassAreaMm2: area == null
                        ? null
                        : (area * 1000000).round(),
                    minimumGlassAreaSource: area == null
                        ? ''
                        : source.text.trim(),
                  ),
                );
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    final result = await Navigator.of(context).push(route);
    route.completed.then((_) {
      value.dispose();
      source.dispose();
    });
    if (result == null || !mounted) return;
    try {
      final repo = widget.repository;
      if (repo == null) throw StateError('Persistent repository required');
      await repo.saveSettings(result);
      if (mounted) setState(() => settings = result);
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
        ListTile(
          title: const Text('إعدادات التسعير'),
          leading: const Icon(Icons.payments_outlined),
          onTap: widget.repository == null
              ? null
              : () async {
                  final db = widget.repository!.db;
                  if (!await requireOwner(context, db) || !context.mounted) {
                    return;
                  }
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          PricingSettingsPage(repository: QuoteRepository(db)),
                    ),
                  );
                },
        ),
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
        ListTile(
          title: const Text('الحد الأدنى لمساحة لوح الزجاج'),
          subtitle: Text(
            settings.minimumGlassAreaMm2 == null
                ? 'غير محدد — تُحسب المساحة الفعلية فقط'
                : '${(settings.minimumGlassAreaMm2! / 1000000).toStringAsFixed(3)} م² · ${settings.minimumGlassAreaSource}',
          ),
          onTap: editGlassMinimum,
        ),
        ListTile(
          key: const ValueKey('installation-gap'),
          title: const Text('فراغ التركيب من كل جهة'),
          subtitle: Text(
            settings.installationGapMm == null
                ? 'غير محدد — يُسأل عنه عند قياس فتحة جدار'
                : '${settings.installationGapMm} مم من كل جهة (يُطرح من فتحة الجدار)',
          ),
          onTap: () async {
            final repo = widget.repository;
            if (repo == null) return;
            final next = await askInstallationGap(context, repo);
            if (next != null && mounted) setState(() => settings = next);
          },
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
            key: ValueKey('conversion-${c.materialCode}'),
            title: Text(c.materialCode),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => edit(false, initial: c),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecimalAmount(
                  value: c.usagePerPurchase,
                  unit: c.usageUnit.labelAr,
                  prefix: '1 ${c.purchaseUnitAr} = ',
                ),
                Text(
                  c.pricePerPurchase == null
                      ? 'بلا سعر شراء'
                      : 'سعر ${c.purchaseUnitAr}: ${moneyText(c.pricePerPurchase!)}',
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
  const SettingsDialog({required this.saw, this.initial, super.key});
  final bool saw;

  /// Purchase conversion being edited (its code, unit and price are filled
  /// in); null for a new one.
  final UnitConversion? initial;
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
      'price',
      'source',
    ])
      k: TextEditingController(),
  };
  CutMaterial material = CutMaterial.pvcProfile;
  UsageUnit usage = UsageUnit.metre;
  Currency currency = Currency.syp;
  String? error;

  @override
  void initState() {
    super.initState();
    final c = widget.initial;
    if (c == null) return;
    fields['code']!.text = c.materialCode;
    fields['name']!.text = c.purchaseUnitAr;
    fields['ratio']!.text = c.usagePerPurchase.isInteger
        ? '${c.usagePerPurchase.numerator}'
        : c.usagePerPurchase.toDecimalString(places: 6);
    fields['source']!.text = c.provenance.source;
    usage = c.usageUnit;
    if (c.pricePerPurchase case final p?) {
      currency = p.currency;
      final unit = p.currency.minorPerUnit;
      fields['price']!.text = unit == 1
          ? '${p.minor}'
          : '${p.minor ~/ unit}.${(p.minor % unit).toString().padLeft(2, '0')}';
    }
  }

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
                  key: const ValueKey('conversion-usage-unit'),
                  initialValue: usage,
                  items: [
                    for (final u in UsageUnit.values)
                      DropdownMenuItem(value: u, child: Text(u.labelAr)),
                  ],
                  onChanged: (v) => usage = v!,
                ),
                field('ratio', 'الاستهلاك لكل وحدة شراء (عدد عشري)'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        key: const ValueKey('conversion-price'),
                        controller: fields['price'],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'سعر وحدة الشراء (اختياري)',
                          helperText: 'فارغ = بلا سعر، ولا يُحسب صفراً',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<Currency>(
                        key: const ValueKey('conversion-currency'),
                        initialValue: currency,
                        isExpanded: true,
                        items: [
                          for (final c in Currency.values)
                            DropdownMenuItem(
                              value: c,
                              child: Text(
                                c == Currency.syp ? 'ليرة سورية' : 'دولار',
                              ),
                            ),
                        ],
                        onChanged: (v) => currency = v!,
                        decoration: const InputDecoration(labelText: 'العملة'),
                      ),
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
                    pricePerPurchase: switch (decimalInput(
                      fields['price']!.text,
                      currency == Currency.usd ? 2 : 0,
                      'السعر',
                      optional: true,
                    )) {
                      null => null,
                      final minor => Money(currency, minor),
                    },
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

/// Asks the installation gap per side (mm) and saves it in the workshop
/// settings. Returns the saved settings, or null when cancelled.
Future<WorkshopSettings?> askInstallationGap(
  BuildContext context,
  ProductionRepository repository,
) async {
  final current = await repository.settings();
  if (!context.mounted) return null;
  final controller = TextEditingController(
    text: current.installationGapMm?.toString() ?? '',
  );
  final mm = await showDialog<int>(
    context: context,
    builder: (context) {
      String? problem;
      return StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('فراغ التركيب من كل جهة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'يُطرح من كل جهة من مقاس فتحة الجدار للحصول على مقاس الإطار. '
                'لا توجد قيمة مفترضة: أدخل ما تعمل به ورشتك.',
              ),
              TextField(
                key: const ValueKey('installation-gap-mm'),
                controller: controller,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText:
                      'الفراغ بالمليمتر (0 إلى ${WorkshopSettings.maxInstallationGapMm})',
                  errorText: problem,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const ValueKey('save-installation-gap'),
              onPressed: () {
                final v = int.tryParse(normalizeDigits(controller.text).trim());
                if (v == null ||
                    v < 0 ||
                    v > WorkshopSettings.maxInstallationGapMm) {
                  refresh(
                    () => problem =
                        'أدخل عدداً صحيحاً من 0 إلى ${WorkshopSettings.maxInstallationGapMm}.',
                  );
                  return;
                }
                Navigator.pop(context, v);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      );
    },
  );
  if (mm == null) return null;
  final next = (await repository.settings()).withInstallationGap(mm);
  await repository.saveSettings(next);
  return next;
}
