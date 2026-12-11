import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../app/theme.dart';
import '../../data/catalogue_repository.dart';
import '../library/saved_designs_page.dart' show askTitle;

/// One colour per calculation target, shared by the drawing, the legend and
/// the variable chips, so a piece and its formula always match.
Color formulaTargetColor(FormulaTarget t) => switch (t) {
  FormulaTarget.sashSpan => const Color(0xff2f6fd6),
  FormulaTarget.mullionLength => const Color(0xffe07a1f),
  FormulaTarget.sashGlass => const Color(0xff1f9fbf),
  FormulaTarget.fixedGlass => const Color(0xff3c9a5f),
  FormulaTarget.cutLength => const Color(0xff8a4fc8),
  FormulaTarget.experiment => Palette.muted,
};

/// W1.5: visual formula editor for one system version. Pick a coloured
/// piece, write its formula and see every example of that piece checked
/// live. Saving goes through [WorkshopCatalogueFormulaEditing.putCheckedFormula],
/// so a formula whose examples fail is never stored.
class FormulaEditorPage extends StatefulWidget {
  const FormulaEditorPage({
    required this.repository,
    required this.initial,
    required this.versionKey,
    super.key,
  });
  final CatalogueRepository repository;
  final WorkshopCatalogue initial;
  final SystemVersionKey versionKey;

  @override
  State<FormulaEditorPage> createState() => _FormulaEditorPageState();
}

class _FormulaEditorPageState extends State<FormulaEditorPage> {
  late WorkshopCatalogue catalogue = widget.initial;
  FormulaTarget target = FormulaTarget.sashSpan;
  final expression = TextEditingController();
  MillimetrePolicy policy = MillimetrePolicy.exact;
  FormulaException? syntaxError;
  FormulaSaveCheck? check;
  String? saveError;
  bool busy = false;

  CatalogueSystem get version =>
      catalogue.system(widget.versionKey.systemId, widget.versionKey.version)!;
  bool get locked =>
      version.definition.reference.approval == FormulaApproval.approved;

  SystemFormula? stored(FormulaTarget t) {
    for (final f in version.formulas) {
      if (f.target == t) return f;
    }
    return null;
  }

  bool get unchanged {
    final s = stored(target);
    return s != null &&
        s.formula.expression == expression.text &&
        s.formula.rounding == policy;
  }

  @override
  void initState() {
    super.initState();
    _select(target);
  }

  @override
  void dispose() {
    expression.dispose();
    super.dispose();
  }

  void _select(FormulaTarget t) {
    final s = stored(t);
    target = t;
    expression.text =
        s?.formula.expression ??
        fixedNumberEquivalentFormulas()[t]!.formula.expression;
    policy = s?.formula.rounding ?? MillimetrePolicy.exact;
    saveError = null;
    _recheck();
  }

  SystemFormula? _candidate({String source = 'محرر المعادلات'}) {
    final s = stored(target);
    return SystemFormula(
      target: target,
      formula: SourcedFormula(
        id: s?.id ?? target.name,
        expression: expression.text,
        resultUnit: FormulaUnit.mm,
        rounding: policy,
        formulaVersion: s == null ? 1 : s.formula.formulaVersion + 1,
        provenance: Provenance(
          source: source,
          evidence: EvidenceLevel.assumption,
          note: 'تأليف في محرر المعادلات',
        ),
      ),
    );
  }

  void _recheck() {
    FormulaException? error;
    FormulaSaveCheck? next;
    try {
      CompiledFormula.compile(
        expression.text,
        target.vocabulary,
        resultUnit: FormulaUnit.mm,
      );
      next = checkFormulaSave(version, _candidate()!);
    } on FormulaException catch (e) {
      error = e;
    } on Object {
      error = null;
      next = null;
    }
    setState(() {
      syntaxError = error;
      check = next;
    });
  }

  void _insert(String text) {
    final sel = expression.selection;
    final start = sel.isValid ? sel.start : expression.text.length;
    final end = sel.isValid ? sel.end : start;
    expression.value = TextEditingValue(
      text: expression.text.replaceRange(start, end, text),
      selection: TextSelection.collapsed(offset: start + text.length),
    );
    _recheck();
  }

  Future<void> _write(
    WorkshopCatalogue Function(WorkshopCatalogue) edit,
  ) async {
    setState(() {
      busy = true;
      saveError = null;
    });
    try {
      final fresh = await widget.repository.load();
      final next = edit(fresh);
      await widget.repository.save(next);
      if (!mounted) return;
      setState(() => catalogue = next);
      _select(target);
    } on FormulaSaveRefused catch (e) {
      if (mounted) setState(() => saveError = e.messageAr);
    } catch (_) {
      if (mounted) {
        setState(() => saveError = 'تعذّر الحفظ. أعد المحاولة.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    final source = await askTitle(
      context,
      'مصدر المعادلة (كتالوج، صفحة، أو ملاحظة الورشة)',
      '',
    );
    if (source == null || source.trim().isEmpty || !mounted) return;
    final formula = _candidate(source: source.trim())!;
    await _write((c) => c.putCheckedFormula(widget.versionKey, formula));
    if (mounted && saveError == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حُفظت معادلة «${target.labelAr}».')),
      );
    }
  }

  Future<void> _remove() async {
    final s = stored(target);
    if (s == null) return;
    await _write((c) => c.removeFormula(widget.versionKey, s.id));
  }

  @override
  Widget build(BuildContext context) {
    final ref = version.definition.reference;
    return Scaffold(
      appBar: AppBar(title: Text('محرر المعادلات · ${ref.systemName}')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'الإصدار ${ref.version} · '
                '${locked ? 'معتمد ومقفل' : 'تجريبي'}. اختر قطعة ملوّنة لكتابة '
                'معادلتها. كل معادلة تُفحص على أمثلة الإصدار، ولا تُحفظ معادلة '
                'يفشل أحد أمثلتها. المعادلات تبقى «افتراضاً» حتى تُعتمد.',
                style: const TextStyle(color: Palette.muted),
              ),
              if (locked)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'هذا الإصدار معتمد؛ للتعديل أنشئ إصداراً جديداً من شاشة الكتالوج.',
                    key: ValueKey('editor-locked'),
                    style: TextStyle(color: Palette.warning),
                  ),
                ),
              const SizedBox(height: 12),
              _PiecesDiagram(
                selected: target,
                hasFormula: {
                  for (final t in calculationFormulaTargets)
                    t: stored(t) != null,
                },
                onSelect: _select,
              ),
              const SizedBox(height: 12),
              for (final t in calculationFormulaTargets) _legend(t),
              const Divider(height: 28),
              _editor(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legend(FormulaTarget t) {
    final s = stored(t);
    final count = version.examples.where((e) => e.target == t).length;
    final color = formulaTargetColor(t);
    return ListTile(
      key: ValueKey('legend-${t.name}'),
      dense: true,
      selected: t == target,
      selectedTileColor: color.withValues(alpha: 0.08),
      onTap: () => _select(t),
      leading: CircleAvatar(radius: 8, backgroundColor: color),
      title: Text(t.labelAr),
      subtitle: Text(
        s == null
            ? 'الأرقام الثابتة للنظام'
            : 'معادلة ${s.id} (الإصدار ${s.formula.formulaVersion}): '
                  '${s.formula.expression}',
        textDirection: s == null ? null : TextDirection.ltr,
        textAlign: TextAlign.start,
      ),
      trailing: Text(count == 0 ? 'لا أمثلة' : '$count أمثلة'),
    );
  }

  Widget _editor() {
    final color = formulaTargetColor(target);
    final c = check;
    final canSave =
        !locked &&
        !busy &&
        syntaxError == null &&
        c != null &&
        c.canSave &&
        !unchanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(radius: 10, backgroundColor: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                target.labelAr,
                key: const ValueKey('editor-target'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('formula-expression'),
          controller: expression,
          enabled: !locked,
          textDirection: TextDirection.ltr,
          minLines: 1,
          maxLines: 3,
          onChanged: (_) => _recheck(),
          decoration: const InputDecoration(labelText: 'المعادلة'),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final v in target.vocabulary.variables)
              Tooltip(
                message: v.labelAr,
                child: ActionChip(
                  key: ValueKey('var-${v.name}'),
                  backgroundColor: color.withValues(alpha: 0.12),
                  side: BorderSide(color: color.withValues(alpha: 0.5)),
                  label: Text(v.name, textDirection: TextDirection.ltr),
                  onPressed: locked ? null : () => _insert(v.name),
                ),
              ),
            for (final op in [' + ', ' - ', ' * ', ' / ', '(', ')', 'mm'])
              ActionChip(
                label: Text(op, textDirection: TextDirection.ltr),
                onPressed: locked ? null : () => _insert(op),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          [
            for (final v in target.vocabulary.variables)
              '${v.name}: ${v.labelAr}',
          ].join(' · '),
          style: const TextStyle(color: Palette.muted, fontSize: 13),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<MillimetrePolicy>(
          initialValue: policy,
          key: ValueKey('policy-${target.name}'),
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'تقريب المليمتر'),
          items: [
            for (final p in MillimetrePolicy.values)
              DropdownMenuItem(
                value: p,
                child: Text(switch (p) {
                  MillimetrePolicy.exact => 'دقيق — رفض الكسور',
                  MillimetrePolicy.roundHalfAwayFromZero => 'أقرب صحيح',
                  MillimetrePolicy.ceil => 'للأعلى',
                  MillimetrePolicy.floor => 'للأسفل',
                }),
              ),
          ],
          onChanged: locked
              ? null
              : (v) {
                  policy = v!;
                  _recheck();
                },
        ),
        const SizedBox(height: 12),
        _status(),
        if (c != null)
          for (final x in c.checks) _checkRow(x),
        if (saveError case final e?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              e,
              key: const ValueKey('save-error'),
              style: const TextStyle(color: Palette.danger),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const ValueKey('save-formula'),
              onPressed: canSave ? _save : null,
              icon: const Icon(Icons.save_outlined),
              label: const Text('فحص وحفظ المعادلة'),
            ),
            if (stored(target) != null)
              TextButton(
                key: const ValueKey('remove-formula'),
                onPressed: locked || busy ? null : _remove,
                child: const Text('حذف المعادلة والعودة للأرقام الثابتة'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _status() {
    final (Color color, Color soft, IconData icon, String text) = switch ((
      syntaxError,
      check,
    )) {
      (final FormulaException e, _) => (
        Palette.danger,
        Palette.dangerSoft,
        Icons.error_outline,
        e.messageAr,
      ),
      (_, final FormulaSaveCheck c) when !c.canSave => (
        Palette.danger,
        Palette.dangerSoft,
        Icons.block,
        c.blockedAr!,
      ),
      (_, final FormulaSaveCheck c) when c.warningAr != null => (
        Palette.warning,
        Palette.warningSoft,
        Icons.info_outline,
        c.warningAr!,
      ),
      (_, final FormulaSaveCheck c) when unchanged => (
        Palette.primary,
        Palette.primarySoft,
        Icons.check_circle_outline,
        'هذه هي المعادلة المحفوظة؛ ${c.passedCount} من ${c.checks.length} '
            'أمثلة مطابقة.',
      ),
      (_, final FormulaSaveCheck c) => (
        Palette.primary,
        Palette.primarySoft,
        Icons.check_circle_outline,
        'كل الأمثلة مطابقة (${c.passedCount} من ${c.checks.length}). '
            'يمكن الحفظ.',
      ),
      _ => (
        Palette.warning,
        Palette.warningSoft,
        Icons.help_outline,
        'تعذّر فحص المعادلة.',
      ),
    };
    return Container(
      key: const ValueKey('formula-status'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }

  String _boundary(BoundaryKind? b) =>
      b == BoundaryKind.mullion ? 'قاطع' : 'حلق';

  Widget _checkRow(ExampleCheck x) {
    final e = x.example;
    final inputs = switch (e.target) {
      FormulaTarget.sashSpan ||
      FormulaTarget.mullionLength ||
      FormulaTarget.fixedGlass =>
        'المسافة ${e.spanMm} مم (${_boundary(e.start)} ← ${_boundary(e.end)})',
      FormulaTarget.sashGlass => 'الضلفة ${e.sashMm} مم',
      FormulaTarget.cutLength =>
        'الطول ${e.finishedMm} مم · أطراف ملحومة ${e.weldedEnds}',
      FormulaTarget.experiment => '',
    };
    final outcome = x.problem ?? 'الناتج ${x.actualMm} مم';
    return ListTile(
      key: ValueKey('check-${e.id}'),
      dense: true,
      leading: Icon(
        x.passed ? Icons.check_circle : Icons.cancel,
        color: x.passed ? Palette.primary : Palette.danger,
      ),
      title: Text('${e.id} · $inputs'),
      subtitle: Text(
        'المتوقع ${e.expectedMm} مم · $outcome'
        '${e.noteAr.isEmpty ? '' : ' · ${e.noteAr}'}',
        style: TextStyle(color: x.passed ? null : Palette.danger),
      ),
    );
  }
}

/// A two-cell window (fixed glass | mullion | sash) where each piece is a
/// target. Drawn left-to-right like a drawing, whatever the text direction.
class _PiecesDiagram extends StatelessWidget {
  const _PiecesDiagram({
    required this.selected,
    required this.hasFormula,
    required this.onSelect,
  });
  final FormulaTarget selected;
  final Map<FormulaTarget, bool> hasFormula;
  final ValueChanged<FormulaTarget> onSelect;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: AspectRatio(
            aspectRatio: 1.6,
            child: LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                final h = box.maxHeight;
                final frame = w * 0.045;
                final mullion = w * 0.035;
                final cell = (w - 2 * frame - mullion) / 2;
                final sashBar = w * 0.04;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xffd9dddc),
                          border: Border.all(color: Palette.muted),
                        ),
                        alignment: Alignment.topCenter,
                        child: const Text(
                          'الحلق = مقاس القياس',
                          textDirection: TextDirection.rtl,
                          style: TextStyle(fontSize: 11, color: Palette.ink),
                        ),
                      ),
                    ),
                    _piece(
                      FormulaTarget.fixedGlass,
                      left: frame,
                      top: frame,
                      width: cell,
                      height: h - 2 * frame,
                      fill: true,
                    ),
                    _piece(
                      FormulaTarget.mullionLength,
                      left: frame + cell,
                      top: frame,
                      width: mullion,
                      height: h - 2 * frame,
                      fill: true,
                      label: false,
                    ),
                    _piece(
                      FormulaTarget.sashSpan,
                      left: frame + cell + mullion,
                      top: frame,
                      width: cell,
                      height: h - 2 * frame,
                      fill: false,
                      stroke: sashBar,
                    ),
                    _piece(
                      FormulaTarget.sashGlass,
                      left: frame + cell + mullion + sashBar,
                      top: frame + sashBar,
                      width: cell - 2 * sashBar,
                      height: h - 2 * frame - 2 * sashBar,
                      fill: true,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(alignment: Alignment.center, child: _cutChip()),
      ],
    ),
  );

  Widget _badge(FormulaTarget t) => Icon(
    hasFormula[t] == true ? Icons.functions : Icons.pin_outlined,
    size: 16,
    color: Colors.white,
  );

  Widget _piece(
    FormulaTarget t, {
    required double left,
    required double top,
    required double width,
    required double height,
    required bool fill,
    double stroke = 0,
    bool label = true,
  }) {
    final color = formulaTargetColor(t);
    final isSelected = t == selected;
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Semantics(
        button: true,
        selected: isSelected,
        label: t.labelAr,
        child: GestureDetector(
          key: ValueKey('piece-${t.name}'),
          behavior: fill
              ? HitTestBehavior.opaque
              : HitTestBehavior.deferToChild,
          onTap: () => onSelect(t),
          child: Container(
            decoration: BoxDecoration(
              color: fill
                  ? color.withValues(alpha: isSelected ? 0.85 : 0.55)
                  : null,
              border: Border.all(
                color: isSelected ? Palette.selection : color,
                width: fill ? (isSelected ? 3 : 1) : stroke,
              ),
            ),
            alignment: fill ? Alignment.center : Alignment.bottomCenter,
            child: label
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _badge(t),
                      Text(
                        t.labelAr,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  )
                : null,
          ),
        ),
      ),
    );
  }

  Widget _cutChip() {
    const t = FormulaTarget.cutLength;
    final color = formulaTargetColor(t);
    return ChoiceChip(
      key: const ValueKey('piece-cutLength'),
      selected: selected == t,
      selectedColor: color.withValues(alpha: 0.85),
      backgroundColor: color.withValues(alpha: 0.55),
      avatar: _badge(t),
      label: Text(
        '${t.labelAr} لكل قطعة',
        textDirection: TextDirection.rtl,
        style: const TextStyle(color: Colors.white),
      ),
      onSelected: (_) => onSelect(t),
    );
  }
}
