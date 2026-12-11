import 'package:flutter/material.dart';

import '../../data/material_catalogue.dart';

/// A material code field with a searchable picker (AGENT-016 part 1).
/// Typing a code stays possible; a code the catalogue does not know shows
/// [unknownMaterialText] under the field.
class MaterialCodeField extends StatefulWidget {
  const MaterialCodeField({
    required this.controller,
    required this.choices,
    required this.fieldKey,
    required this.label,
    this.onPicked,
    super.key,
  });
  final TextEditingController controller;

  /// Null while loading: no warning is shown yet.
  final List<MaterialChoice>? choices;
  final String fieldKey;
  final String label;
  final void Function(MaterialChoice choice)? onPicked;

  @override
  State<MaterialCodeField> createState() => _MaterialCodeFieldState();
}

class _MaterialCodeFieldState extends State<MaterialCodeField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(MaterialCodeField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> pick() async {
    final choices = widget.choices;
    if (choices == null) return;
    final picked = await showDialog<MaterialChoice>(
      context: context,
      builder: (_) => MaterialPickerDialog(
        choices: choices,
        initialQuery: widget.controller.text.trim(),
      ),
    );
    if (picked == null) return;
    widget.controller.text = picked.code;
    widget.onPicked?.call(picked);
  }

  @override
  Widget build(BuildContext context) {
    final choices = widget.choices;
    final text = widget.controller.text.trim();
    final unknown =
        choices != null && text.isNotEmpty && !isKnownMaterial(choices, text);
    final known = choices == null || text.isEmpty
        ? null
        : choices.where((m) => m.code == text).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: ValueKey(widget.fieldKey),
          controller: widget.controller,
          decoration: InputDecoration(
            labelText: widget.label,
            helperText: known == null || known.nameAr.isEmpty
                ? null
                : known.nameAr,
            suffixIcon: IconButton(
              key: ValueKey('${widget.fieldKey}-pick'),
              tooltip: 'اختيار من الكتالوج',
              icon: const Icon(Icons.manage_search),
              onPressed: choices == null ? null : pick,
            ),
          ),
        ),
        if (unknown)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, top: 2),
            child: Text(
              unknownMaterialText,
              key: ValueKey('${widget.fieldKey}-unknown'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }
}

/// Searchable list of the catalogue's materials: code, Arabic name, colour
/// and usage unit. Returns the picked [MaterialChoice].
class MaterialPickerDialog extends StatefulWidget {
  const MaterialPickerDialog({
    required this.choices,
    this.initialQuery = '',
    super.key,
  });
  final List<MaterialChoice> choices;
  final String initialQuery;
  @override
  State<MaterialPickerDialog> createState() => _MaterialPickerDialogState();
}

class _MaterialPickerDialogState extends State<MaterialPickerDialog> {
  late final query = TextEditingController(text: widget.initialQuery);

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = searchMaterials(widget.choices, query.text);
    return AlertDialog(
      title: const Text('اختيار مادة'),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const ValueKey('material-search'),
              controller: query,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'بحث بالكود أو الاسم أو اللون',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: widget.choices.isEmpty
                  ? const Center(
                      child: Text(
                        'الكتالوج فارغ — أضف القطاعات والمواد من «الكتالوج» أو «استيراد من Excel».',
                        key: ValueKey('material-catalogue-empty'),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : shown.isEmpty
                  ? const Center(
                      child: Text(
                        'لا مادة تطابق البحث.',
                        key: ValueKey('material-search-empty'),
                      ),
                    )
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (_, i) {
                        final m = shown[i];
                        return ListTile(
                          key: ValueKey('pick-${m.code}-${m.colour}'),
                          dense: true,
                          title: Text(
                            m.nameAr.isEmpty
                                ? m.code
                                : '${m.code} · ${m.nameAr}',
                          ),
                          subtitle: Text(
                            [
                              m.colour.isEmpty ? 'بلا لون' : m.colour,
                              m.unit?.labelAr ?? 'الوحدة غير معروفة',
                              m.source.labelAr,
                            ].join(' · '),
                          ),
                          onTap: () => Navigator.pop(context, m),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
      ],
    );
  }
}

/// Asks before saving codes the catalogue does not know. True = go on.
Future<bool> confirmUnknownMaterials(
  BuildContext context,
  List<String> codes,
) async {
  if (codes.isEmpty) return true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text(unknownMaterialText),
      content: Text(
        'هذه الأكواد ليست في الكتالوج: ${codes.join('، ')}.\n'
        'تأكد من الكتابة أو اخترها من القائمة. هل تحفظ على أي حال؟',
        key: const ValueKey('unknown-materials'),
      ),
      actions: [
        TextButton(
          key: const ValueKey('unknown-back'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('رجوع'),
        ),
        FilledButton(
          key: const ValueKey('unknown-continue'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('حفظ على أي حال'),
        ),
      ],
    ),
  );
  return ok == true;
}
