import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

class ProfileDialog extends StatefulWidget {
  const ProfileDialog({required this.profile, super.key});
  final CatalogueProfile profile;
  @override
  State<ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<ProfileDialog> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.profile.name);
  late final code = TextEditingController(text: widget.profile.code);
  late final thickness = TextEditingController(
    text: widget.profile.wallThicknessMicrometres == null
        ? ''
        : '${widget.profile.wallThicknessMicrometres! / 1000}',
  );
  late final length = TextEditingController(
    text: widget.profile.stockLengthMm?.toString() ?? '',
  );
  late final weight = TextEditingController(
    text: widget.profile.weightGramsPerMetre?.toString() ?? '',
  );
  late ProfileRole role = widget.profile.role;
  @override
  void dispose() {
    for (final c in [name, code, thickness, length, weight]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تعديل القطاع'),
    content: SizedBox(
      width: 420,
      child: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: code,
                decoration: const InputDecoration(labelText: 'الكود'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'أدخل الكود' : null,
              ),
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'الاسم'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'أدخل الاسم' : null,
              ),
              DropdownButtonFormField<ProfileRole>(
                initialValue: role,
                items: [
                  for (final r in ProfileRole.values)
                    DropdownMenuItem(
                      value: r,
                      child: Text(switch (r) {
                        ProfileRole.frame => 'حلق',
                        ProfileRole.sash => 'ضلفة',
                        ProfileRole.mullion => 'قاطع',
                        ProfileRole.bead => 'حلية الزجاج',
                        ProfileRole.threshold => 'عتبة',
                        ProfileRole.extension => 'توسعة',
                      }),
                    ),
                ],
                onChanged: (v) => role = v!,
                decoration: const InputDecoration(labelText: 'وظيفة القطاع'),
              ),
              TextFormField(
                controller: thickness,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'السماكة مم (فارغ = غير معروف)',
                ),
                validator: (v) {
                  if (v!.isEmpty) return null;
                  final n = double.tryParse(v);
                  return n == null ||
                          !n.isFinite ||
                          n <= 0 ||
                          n > 100 ||
                          (n * 1000 - (n * 1000).round()).abs() > 0.000001
                      ? 'أدخل سماكة حتى 100 مم بدقة 0.001'
                      : null;
                },
              ),
              TextFormField(
                controller: length,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'طول العود مم (فارغ = غير معروف)',
                ),
                validator: (v) {
                  if (v!.isEmpty) return null;
                  final n = int.tryParse(v);
                  return n == null || n <= 0 || n > 100000
                      ? 'أدخل طولاً حتى 100000 مم'
                      : null;
                },
              ),
              TextFormField(
                key: const ValueKey('profile-weight'),
                controller: weight,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'الوزن غرام/متر من الكتالوج (فارغ = غير معروف)',
                  helperText: 'يلزم لحساب وزن الضلفة في قواعد المفصلات',
                ),
                validator: (v) {
                  if (v!.isEmpty) return null;
                  final n = int.tryParse(v);
                  return n == null || n <= 0 || n > 100000
                      ? 'أدخل وزناً صحيحاً حتى 100000 غرام/متر'
                      : null;
                },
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
          final p = widget.profile;
          Navigator.pop(
            context,
            CatalogueProfile(
              id: p.id,
              systemId: p.systemId,
              systemVersion: p.systemVersion,
              code: code.text.trim(),
              name: name.text.trim(),
              role: role,
              wallThicknessMicrometres: thickness.text.isEmpty
                  ? null
                  : (double.parse(thickness.text) * 1000).round(),
              stockLengthMm: length.text.isEmpty
                  ? null
                  : int.parse(length.text),
              imageAssetId: p.imageAssetId,
              weightGramsPerMetre: weight.text.isEmpty
                  ? null
                  : int.parse(weight.text),
            ),
          );
        },
        child: const Text('حفظ'),
      ),
    ],
  );
}
