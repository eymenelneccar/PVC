import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pvc_engine/pvc_engine.dart' show OpeningMode;

import '../../app/theme.dart';
import '../../data/template_repository.dart';
import '../library/saved_designs_page.dart' show askTitle, confirm;
import 'design_state.dart';

/// What the templates page returns: a template plus the new outer size.
class TemplateApplication {
  const TemplateApplication(this.template, this.widthMm, this.heightMm);
  final DesignTemplate template;
  final int widthMm;
  final int heightMm;
}

/// Lists saved splits (C13): apply (asking for a new size), rename and delete.
class TemplatesPage extends StatefulWidget {
  const TemplatesPage({
    required this.repository,
    required this.systemName,
    required this.supportedOpenings,
    super.key,
  });

  final TemplateRepository repository;

  /// The system the template will be applied on; only used for the warning.
  final String systemName;
  final Set<OpeningMode> supportedOpenings;

  @override
  State<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends State<TemplatesPage> {
  List<StoredTemplate>? _items;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final items = await widget.repository.list();
      if (!mounted) return;
      setState(() => _items = items);
    } on Object {
      if (!mounted) return;
      setState(() => _items = []);
      _toast('تعذّر قراءة القوالب.');
    }
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
      await _reload();
    }
  }

  Future<void> _apply(StoredTemplate s) async {
    final size = await showDialog<(int, int)>(
      context: context,
      builder: (_) => _TemplateSizeDialog(template: s.template),
    );
    if (size == null || !mounted) return;
    Navigator.pop(context, TemplateApplication(s.template, size.$1, size.$2));
  }

  Future<void> _rename(StoredTemplate s) async {
    final name = await askTitle(context, 'تغيير اسم القالب', s.template.name);
    if (name == null || !mounted) return;
    await _run(() => widget.repository.rename(s.id, name));
  }

  Future<void> _delete(StoredTemplate s) async {
    final ok = await confirm(
      context,
      title: 'حذف القالب «${s.template.name}»؟',
      message: 'لا يمكن التراجع عن الحذف. التصاميم المحفوظة لا تتأثر.',
      action: 'حذف',
      danger: true,
    );
    if (!ok || !mounted) return;
    await _run(() => widget.repository.delete(s.id));
    _toast('تم الحذف');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('القوالب')),
    body: _items == null
        ? const Center(child: CircularProgressIndicator())
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  const Text(
                    'القالب يحفظ تقسيم التصميم فقط: الأعمدة والصفوف وأنواع الفتح. '
                    'لا يحفظ النظام ولا المقاسات ولا الزبون؛ يُطبَّق على النظام '
                    'المختار حالياً بمقاس تسأله عند التطبيق.',
                    style: TextStyle(color: Palette.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  if (_items!.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        children: [
                          Icon(
                            Icons.bookmarks_outlined,
                            size: 40,
                            color: Palette.muted,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'لا توجد قوالب محفوظة. احفظ تقسيم التصميم من '
                            'لوحة «التقسيم» في مساحة التصميم.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Palette.muted),
                          ),
                        ],
                      ),
                    ),
                  for (final s in _items!) _tile(s),
                ],
              ),
            ),
          ),
  );

  Widget _tile(StoredTemplate s) {
    final t = s.template;
    final unsupported = [
      for (final o in t.openings)
        if (!widget.supportedOpenings.contains(o)) o,
    ];
    return Card(
      key: ValueKey('template-${s.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                PopupMenuButton<String>(
                  key: ValueKey('template-menu-${s.id}'),
                  tooltip: 'خيارات',
                  onSelected: (v) => v == 'rename' ? _rename(s) : _delete(s),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('تغيير الاسم')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        'حذف',
                        style: TextStyle(color: Palette.danger),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Text(
              '\u2066${t.columnCount}\u2069 أعمدة · \u2066${t.maxRows}\u2069 صفوف · '
              '\u2066${t.widthMm} × ${t.heightMm}\u2069 مم',
              textDirection: TextDirection.rtl,
              style: const TextStyle(color: Palette.muted, fontSize: 13),
            ),
            if (unsupported.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'نوع الفتح '
                '${unsupported.map(openingLabel).join('، ')} غير مدعوم في '
                '${widget.systemName}؛ سيرفض التطبيق.',
                style: const TextStyle(color: Palette.danger, fontSize: 12),
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                key: ValueKey('template-apply-${s.id}'),
                onPressed: _busy ? null : () => _apply(s),
                icon: const Icon(Icons.add_box_outlined, size: 18),
                label: const Text('تطبيق على تصميم جديد'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for the new outer size; the template's own size is the default.
class _TemplateSizeDialog extends StatefulWidget {
  const _TemplateSizeDialog({required this.template});
  final DesignTemplate template;

  @override
  State<_TemplateSizeDialog> createState() => _TemplateSizeDialogState();
}

class _TemplateSizeDialogState extends State<_TemplateSizeDialog> {
  late final _width = TextEditingController(
    text: formatLength(widget.template.widthMm),
  );
  late final _height = TextEditingController(
    text: formatLength(widget.template.heightMm),
  );
  String? _error;

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  void _submit() {
    final w = parseLength(_width.text);
    final h = parseLength(_height.text);
    if (w == null || h == null) {
      setState(() {
        _error =
            'أدخل العرض والارتفاع بالـ${unitLabel()} '
            '(حتى ${formatLength(maxDimensionMm)}).';
      });
      return;
    }
    Navigator.pop(context, (w, h));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('تطبيق «${widget.template.name}»'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'القوالب توزّع الأعمدة والصفوف بنفس النسب الأصلية؛ الباقي '
          'بالمليمتر للعمود أو الصف الأخير.',
          style: TextStyle(color: Palette.muted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('template-width'),
          controller: _width,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          inputFormatters: [
            lengthInputFormatter,
            LengthLimitingTextInputFormatter(16),
          ],
          decoration: InputDecoration(
            labelText: 'العرض',
            suffixText: unitLabel(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('template-height'),
          controller: _height,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          inputFormatters: [
            lengthInputFormatter,
            LengthLimitingTextInputFormatter(16),
          ],
          decoration: InputDecoration(
            labelText: 'الارتفاع',
            suffixText: unitLabel(),
          ),
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            key: const ValueKey('template-size-error'),
            style: const TextStyle(color: Palette.danger, fontSize: 13),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        key: const ValueKey('template-apply-confirm'),
        onPressed: _submit,
        child: const Text('تطبيق'),
      ),
    ],
  );
}
