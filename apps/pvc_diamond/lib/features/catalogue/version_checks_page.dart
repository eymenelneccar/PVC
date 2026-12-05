import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';
import '../../data/catalogue_repository.dart';
import '../library/saved_designs_page.dart' show askTitle;

class VersionChecksPage extends StatefulWidget {
  const VersionChecksPage({
    required this.repository,
    required this.initial,
    required this.versionKey,
    super.key,
  });
  final CatalogueRepository repository;
  final WorkshopCatalogue initial;
  final SystemVersionKey versionKey;
  @override
  State<VersionChecksPage> createState() => _VersionChecksPageState();
}

class _VersionChecksPageState extends State<VersionChecksPage> {
  late WorkshopCatalogue catalogue = widget.initial;
  CatalogueSystem get version =>
      catalogue.system(widget.versionKey.systemId, widget.versionKey.version)!;
  bool get locked =>
      version.definition.reference.approval == FormulaApproval.approved;
  String? error;
  bool busy = false;
  Future<void> change(WorkshopCatalogue Function() action) async {
    setState(() => busy = true);
    try {
      final c = action();
      await widget.repository.save(c);
      if (mounted) setState(() => catalogue = c);
    } on ApprovalRefused catch (e) {
      if (mounted) setState(() => error = e.reasons.join('\n'));
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'تعذّر الحفظ؛ راجع القيم. الإصدار المعتمد مقفل.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> add() async {
    final example = await showDialog<GoldenExample>(
      context: context,
      builder: (_) => const ExampleDialog(),
    );
    if (example != null && mounted) {
      await change(() => catalogue.putExample(widget.versionKey, example));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الأمثلة والاعتماد')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('${version.definition.reference.systemName} · ${version.version}'),
        if (locked) Text('الإصدار معتمد ومقفل · ${version.approvedBy ?? ''}'),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (busy) const LinearProgressIndicator(),
        Wrap(
          spacing: 12,
          children: [
            FilledButton(
              onPressed: locked || busy ? null : add,
              child: const Text('إضافة مثال'),
            ),
            OutlinedButton(
              onPressed:
                  locked ||
                      busy ||
                      catalogue.approvalBlockers(widget.versionKey).isNotEmpty
                  ? null
                  : () async {
                      final blockers = catalogue.approvalBlockers(
                        widget.versionKey,
                      );
                      if (blockers.isNotEmpty) {
                        setState(() => error = blockers.join('\n'));
                        return;
                      }
                      final name = await askTitle(
                        context,
                        'اسم المسؤول عن الاعتماد',
                        '',
                      );
                      if (name != null && mounted) {
                        await change(
                          () => catalogue.approveVersion(
                            widget.versionKey,
                            approvedBy: name,
                          ),
                        );
                      }
                    },
              child: const Text('اعتماد الإصدار'),
            ),
          ],
        ),
        if (!locked &&
            catalogue.approvalBlockers(widget.versionKey).isNotEmpty) ...[
          const Text(
            'الاعتماد غير متاح للأسباب التالية:',
            key: ValueKey('approval-blockers'),
          ),
          for (final reason in catalogue.approvalBlockers(widget.versionKey))
            Text(reason),
        ],
        if (version.examples.isEmpty)
          const Text('لا توجد أمثلة. لا يمكن الاعتماد دون أمثلة موثقة.'),
        if (MediaQuery.sizeOf(context).width >= 700)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('المثال')),
                DataColumn(label: Text('القاعدة')),
                DataColumn(label: Text('المتوقع')),
                DataColumn(label: Text('الناتج')),
                DataColumn(label: Text('الحالة')),
                DataColumn(label: Text('السبب')),
              ],
              rows: [
                for (final check in version.verify())
                  DataRow(
                    cells: [
                      DataCell(Text(check.example.id)),
                      DataCell(
                        Text(
                          check.rule == 'deductions' ? 'الخصومات' : check.rule,
                        ),
                      ),
                      DataCell(Text('${check.example.expectedMm}')),
                      DataCell(Text('${check.actualMm ?? 'غير محسوب'}')),
                      DataCell(Text(check.passed ? '✓' : '✗')),
                      DataCell(
                        Text(
                          check.problem ??
                              (check.passed ? 'متطابق' : 'غير متطابق'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          )
        else
          for (final check in version.verify())
            Card(
              child: ListTile(
                leading: Icon(
                  check.passed
                      ? Icons.check_circle_outline
                      : Icons.error_outline,
                  color: check.passed
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  '${check.example.id} · ${check.rule == 'deductions' ? 'الخصومات' : check.rule}',
                ),
                subtitle: Text(
                  'المتوقع: ${check.example.expectedMm} مم · الناتج: ${check.actualMm ?? 'غير محسوب'}\n${check.problem ?? (check.passed ? 'متطابق' : 'غير متطابق')}',
                ),
              ),
            ),
        for (final example in version.examples)
          ListTile(
            title: Text('${example.id} · ${example.target.labelAr}'),
            subtitle: Text(example.provenance.source),
            trailing: IconButton(
              tooltip: 'حذف المثال',
              onPressed:
                  locked ||
                      busy ||
                      catalogue.approvalBlockers(widget.versionKey).isNotEmpty
                  ? null
                  : () => change(
                      () => catalogue.removeExample(
                        widget.versionKey,
                        example.id,
                      ),
                    ),
              icon: const Icon(Icons.delete_outline),
            ),
          ),
      ],
    ),
  );
}

class ExampleDialog extends StatefulWidget {
  const ExampleDialog({super.key});
  @override
  State<ExampleDialog> createState() => _ExampleDialogState();
}

class _ExampleDialogState extends State<ExampleDialog> {
  final form = GlobalKey<FormState>();
  final id = TextEditingController();
  final input = TextEditingController();
  final expected = TextEditingController();
  final source = TextEditingController();
  final ends = TextEditingController(text: '2');
  FormulaTarget target = FormulaTarget.sashSpan;
  BoundaryKind start = BoundaryKind.frame, end = BoundaryKind.frame;
  @override
  void dispose() {
    for (final c in [id, input, expected, source, ends]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget number(TextEditingController c, String label) => TextFormField(
    controller: c,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label),
    validator: (v) {
      final n = int.tryParse(v ?? '');
      return n == null || n <= 0 || n > 100000
          ? 'أدخل مليمترات صحيحة موجبة'
          : null;
    },
  );
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('مثال قياس'),
    content: SizedBox(
      width: 440,
      child: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: id,
                decoration: const InputDecoration(labelText: 'معرّف المثال'),
                validator: (v) =>
                    RegExp(r'^[A-Za-z0-9_.-]{1,100}$').hasMatch(v ?? '')
                    ? null
                    : 'معرّف لاتيني صالح مطلوب',
              ),
              DropdownButtonFormField<FormulaTarget>(
                initialValue: target,
                items: [
                  for (final t in FormulaTarget.values.where(
                    (t) => t != FormulaTarget.experiment,
                  ))
                    DropdownMenuItem(value: t, child: Text(t.labelAr)),
                ],
                onChanged: (v) => setState(() => target = v!),
                decoration: const InputDecoration(labelText: 'القاعدة'),
              ),
              number(
                input,
                target == FormulaTarget.sashGlass
                    ? 'مقاس الضلفة مم'
                    : target == FormulaTarget.cutLength
                    ? 'طول التجميع مم'
                    : 'المسافة مم',
              ),
              if ([
                FormulaTarget.sashSpan,
                FormulaTarget.mullionLength,
                FormulaTarget.fixedGlass,
              ].contains(target)) ...[
                DropdownButtonFormField<BoundaryKind>(
                  initialValue: start,
                  items: [
                    for (final b in BoundaryKind.values)
                      DropdownMenuItem(
                        value: b,
                        child: Text(b == BoundaryKind.frame ? 'حلق' : 'قاطع'),
                      ),
                  ],
                  onChanged: (v) => start = v!,
                  decoration: const InputDecoration(labelText: 'البداية'),
                ),
                DropdownButtonFormField<BoundaryKind>(
                  initialValue: end,
                  items: [
                    for (final b in BoundaryKind.values)
                      DropdownMenuItem(
                        value: b,
                        child: Text(b == BoundaryKind.frame ? 'حلق' : 'قاطع'),
                      ),
                  ],
                  onChanged: (v) => end = v!,
                  decoration: const InputDecoration(labelText: 'النهاية'),
                ),
              ],
              if (target == FormulaTarget.cutLength)
                TextFormField(
                  controller: ends,
                  decoration: const InputDecoration(
                    labelText: 'الأطراف الملحومة 0–2',
                  ),
                  validator: (v) => [0, 1, 2].contains(int.tryParse(v ?? ''))
                      ? null
                      : '0 أو 1 أو 2',
                ),
              number(expected, 'الناتج المتوقع مم'),
              TextFormField(
                controller: source,
                decoration: const InputDecoration(labelText: 'المصدر'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'المصدر مطلوب' : null,
              ),
              const Text(
                'يُسجّل المثال كافتراض حتى التحقق من المصدر. نجاح المثال وحده لا يمنح الاعتماد.',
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
          final span = [
            FormulaTarget.sashSpan,
            FormulaTarget.mullionLength,
            FormulaTarget.fixedGlass,
          ].contains(target);
          Navigator.pop(
            context,
            GoldenExample(
              id: id.text,
              target: target,
              expectedMm: int.parse(expected.text),
              provenance: Provenance(
                source: source.text,
                evidence: EvidenceLevel.assumption,
              ),
              spanMm: span ? int.parse(input.text) : null,
              start: span ? start : null,
              end: span ? end : null,
              sashMm: target == FormulaTarget.sashGlass
                  ? int.parse(input.text)
                  : null,
              finishedMm: target == FormulaTarget.cutLength
                  ? int.parse(input.text)
                  : null,
              weldedEnds: target == FormulaTarget.cutLength
                  ? int.parse(ends.text)
                  : null,
            ),
          );
        },
        child: const Text('حفظ'),
      ),
    ],
  );
}
