import 'package:flutter/material.dart';
import '../../data/pricing_models.dart';
import '../../data/quote_repository.dart';
import 'pricing_fields.dart';

class PricingSettingsPage extends StatefulWidget {
  const PricingSettingsPage({required this.repository, super.key});
  final QuoteRepository repository;
  @override
  State<PricingSettingsPage> createState() => _PricingSettingsPageState();
}

class _PricingSettingsPageState extends State<PricingSettingsPage> {
  Fields? fields;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final f = await widget.repository.settings();
      if (mounted) setState(() => fields = f);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر قراءة إعدادات التسعير.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إعدادات التسعير')),
    body: fields == null
        ? Center(child: Text(error ?? 'جارٍ التحميل'))
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'أدخل أسعار الورشة ونسبها. لا توجد أرقام مالية مفترضة.',
              ),
              PricingEditor(key: ValueKey(fields), fields: fields!),
              if (error != null)
                Text(error!, key: const ValueKey('pricing-error')),
              FilledButton(
                key: const ValueKey('save-pricing-settings'),
                onPressed: () async {
                  try {
                    await widget.repository.saveSettings(fields!);
                    if (mounted) {
                      setState(() => error = null);
                      await load();
                    }
                  } on FormatException catch (e) {
                    if (mounted) setState(() => error = e.message);
                  } catch (_) {
                    if (mounted) {
                      setState(
                        () => error = 'تعذّر حفظ الإعدادات. راجع القيم.',
                      );
                    }
                  }
                },
                child: const Text('حفظ إعدادات التسعير'),
              ),
            ],
          ),
  );
}
