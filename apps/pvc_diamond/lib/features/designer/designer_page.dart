import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../app/theme.dart';
import 'calculation_panel.dart';
import 'design_state.dart';
import 'window_painter.dart';

final sampleSystem = experimentalAtlantik750.reference;

class DesignerPage extends StatefulWidget {
  const DesignerPage({super.key});
  @override
  State<DesignerPage> createState() => _DesignerPageState();
}

class _DesignerPageState extends State<DesignerPage> {
  final _width = TextEditingController(text: '1200');
  final _height = TextEditingController(text: '1500');
  final _quantity = TextEditingController(text: '1');
  final List<EditableColumn> _columns = [];
  (int, int) _selected = (0, 0);

  /// Bumped on structural edits so editors rebuild with fresh controllers.
  int _revision = 0;
  ResolvedLayout? _lastValid;

  @override
  void initState() {
    super.initState();
    _applyPreset(layoutPresets.first, notify: false);
  }

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    _quantity.dispose();
    for (final c in _columns) {
      c.dispose();
    }
    super.dispose();
  }

  ResolvedLayout _resolve() {
    final layout = resolveLayout(
      width: _width.text,
      height: _height.text,
      quantity: _quantity.text,
      columns: _columns,
    );
    if (layout.isValid) _lastValid = layout;
    return layout;
  }

  int get _w => parsePositive(_width.text, maxDimensionMm) ?? 1200;
  int get _h => parsePositive(_height.text, maxDimensionMm) ?? 1500;

  void _edit(VoidCallback change) {
    setState(() {
      change();
      _revision++;
      final (c, r) = _selected;
      final col = c.clamp(0, _columns.length - 1);
      _selected = (col, r.clamp(0, _columns[col].rows.length - 1));
    });
  }

  void _replaceColumns(List<EditableColumn> next) {
    for (final c in _columns) {
      c.dispose();
    }
    _columns
      ..clear()
      ..addAll(next);
  }

  void _applyPreset(LayoutPreset preset, {bool notify = true}) {
    void apply() {
      final widths = splitByFractions(_w, [
        for (final c in preset.columns) c.$1,
      ]);
      _replaceColumns([
        for (final (i, (_, rows)) in preset.columns.indexed)
          EditableColumn(widths[i], [
            for (final (j, h) in splitByFractions(_h, [
              for (final r in rows) r.$1,
            ]).indexed)
              EditableRow(h, rows[j].$2),
          ]),
      ]);
      _selected = (0, 0);
    }

    notify ? _edit(apply) : apply();
  }

  void _distributeColumns() {
    final widths = splitByFractions(_w, [
      for (final _ in _columns) 1 / _columns.length,
    ]);
    for (final (i, c) in _columns.indexed) {
      c.width.text = '${widths[i]}';
    }
  }

  void _distributeRows(EditableColumn column) {
    final heights = splitByFractions(_h, [
      for (final _ in column.rows) 1 / column.rows.length,
    ]);
    for (final (i, r) in column.rows.indexed) {
      r.height.text = '${heights[i]}';
    }
  }

  void _addColumn() => _edit(() {
    _columns.add(EditableColumn(0, [EditableRow(_h, OpeningMode.hingedRight)]));
    _distributeColumns();
    _selected = (_columns.length - 1, 0);
  });

  void _removeColumn(int index) => _edit(() {
    _columns.removeAt(index).dispose();
    _distributeColumns();
  });

  void _splitSelected() => _edit(() {
    final (c, r) = _selected;
    final column = _columns[c];
    column.rows.insert(r + 1, EditableRow(0, column.rows[r].opening));
    _distributeRows(column);
    _selected = (c, r + 1);
  });

  void _removeSelectedRow() => _edit(() {
    final (c, r) = _selected;
    _columns[c].rows.removeAt(r).height.dispose();
    _distributeRows(_columns[c]);
  });

  void _reset() => _edit(() {
    _width.text = '1200';
    _height.text = '1500';
    _quantity.text = '1';
    _applyPreset(layoutPresets.first, notify: false);
  });

  @override
  Widget build(BuildContext context) {
    final layout = _resolve();
    final phone = MediaQuery.sizeOf(context).width < 520;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: phone ? 14 : 20,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Palette.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.diamond_outlined,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            const Flexible(
              child: Text(
                'PVC DIAMOND',
                textDirection: TextDirection.ltr,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16),
            child: Tooltip(
              message: 'نظام تجريبي من مرجع غير معتمد',
              child: Chip(
                avatar: const Icon(
                  Icons.science_outlined,
                  size: 18,
                  color: Palette.warning,
                ),
                label: Text(
                  phone ? 'تجريبي' : sampleSystem.systemName,
                  textDirection: phone ? null : TextDirection.ltr,
                ),
                backgroundColor: Palette.warningSoft,
                side: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1040;
          final drawing = _drawing(layout, compact: !wide);
          final results = _results(layout);
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 400,
                  child: SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      20,
                      20,
                      0,
                      20,
                    ),
                    child: _controls(layout),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _pageTitle(context),
                        const SizedBox(height: 16),
                        drawing,
                        const SizedBox(height: 20),
                        results,
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _pageTitle(context),
                const SizedBox(height: 14),
                drawing,
                const SizedBox(height: 14),
                _controls(layout),
                const SizedBox(height: 16),
                results,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _pageTitle(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('مساحة التصميم', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 2),
      const Text(
        'من أول مقاس، تبدأ دقة الشغل.',
        style: TextStyle(color: Palette.muted),
      ),
    ],
  );

  Widget _results(ResolvedLayout layout) {
    if (!layout.isValid) {
      return notice(
        key: const ValueKey('input-error'),
        title: 'أكمل المقاسات لعرض الحساب',
        message: layout.error!,
      );
    }
    return CalculationPanel(design: layout.toDesign(sampleSystem));
  }

  // ---------------------------------------------------------------- drawing

  Widget _drawing(ResolvedLayout layout, {required bool compact}) {
    final shown = layout.isValid ? layout : _lastValid;
    final total = layout.isValid
        ? layout.widthMm * layout.heightMm / 1000000
        : null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.architecture,
                  color: Palette.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'المعاينة الأمامية',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (total != null)
                  Text(
                    '${total.toStringAsFixed(2)} م² × ${layout.quantity}',
                    key: const ValueKey('outer-area'),
                    style: const TextStyle(color: Palette.muted),
                  ),
              ],
            ),
          ),
          Container(
            height: compact ? 300 : 420,
            color: Palette.background,
            child: shown == null
                ? const Center(child: Text('أدخل مقاسات صالحة لعرض الرسم'))
                : LayoutBuilder(
                    builder: (context, box) {
                      final size = Size(box.maxWidth, box.maxHeight);
                      return GestureDetector(
                        key: const ValueKey('window-drawing'),
                        onTapUp: (d) {
                          final hit = WindowGeometry(
                            shown,
                            size,
                          ).hit(d.localPosition);
                          if (hit != null) setState(() => _selected = hit);
                        },
                        child: Semantics(
                          label:
                              'شباك بعرض ${shown.widthMm} وارتفاع ${shown.heightMm} مليمتر، ${shown.columnWidths.length} عمود',
                          child: CustomPaint(
                            size: size,
                            painter: WindowPainter(shown, selected: _selected),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Row(
              children: [
                const Icon(
                  Icons.touch_app_outlined,
                  size: 16,
                  color: Palette.muted,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'اضغط على خانة لتعديلها · الرسم توضيحي وليس بمقياس القطاعات',
                    style: TextStyle(color: Palette.muted, fontSize: 13),
                  ),
                ),
                if (!layout.isValid)
                  const Text(
                    'آخر رسم صالح',
                    style: TextStyle(color: Palette.warning, fontSize: 13),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- controls

  Widget _controls(ResolvedLayout layout) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Panel(
        icon: Icons.straighten,
        title: 'المقاس الخارجي',
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _numberField(_width, 'العرض', 'width', maxDimensionMm),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _numberField(
                    _height,
                    'الارتفاع',
                    'height',
                    maxDimensionMm,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _numberField(
              _quantity,
              'العدد',
              'quantity',
              maxQuantity,
              suffix: 'شباك',
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _Panel(
        icon: Icons.dashboard_outlined,
        title: 'التقسيم',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in layoutPresets)
                  ActionChip(
                    label: Text(p.label),
                    onPressed: () => _applyPreset(p),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            for (final (i, c) in _columns.indexed) ...[
              _columnRow(i, c, layout),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _columns.length < 6 ? _addColumn : null,
                    icon: const Icon(Icons.view_column_outlined, size: 18),
                    label: const Text('إضافة عمود'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _columns.length > 1
                        ? () => _edit(_distributeColumns)
                        : null,
                    icon: const Icon(Icons.align_horizontal_center, size: 18),
                    label: const Text('توزيع متساوٍ'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _cellEditor(layout),
      const SizedBox(height: 10),
      TextButton.icon(
        onPressed: _reset,
        icon: const Icon(Icons.restart_alt, size: 18),
        label: const Text('إعادة الضبط'),
      ),
    ],
  );

  Widget _columnRow(int i, EditableColumn c, ResolvedLayout layout) {
    final isLast = i == _columns.length - 1;
    final selected = _selected.$1 == i;
    return Row(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _selected = (i, 0)),
          child: Container(
            width: 74,
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? Palette.primarySoft : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'عمود ${i + 1}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? Palette.primary : Palette.ink,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: isLast
              ? _autoValue(
                  'العرض',
                  layout.isValid ? layout.columnWidths[i] : null,
                  ValueKey('col-width-$i'),
                )
              : _numberField(
                  c.width,
                  'العرض',
                  'col-width-$i-$_revision',
                  maxDimensionMm,
                ),
        ),
        SizedBox(
          width: 40,
          child: _columns.length > 1
              ? IconButton(
                  tooltip: 'حذف العمود',
                  onPressed: () => _removeColumn(i),
                  icon: const Icon(Icons.close, size: 18, color: Palette.muted),
                )
              : null,
        ),
      ],
    );
  }

  Widget _cellEditor(ResolvedLayout layout) {
    final (c, r) = _selected;
    final column = _columns[c];
    final row = column.rows[r];
    final isLastRow = r == column.rows.length - 1;
    return _Panel(
      icon: Icons.crop_free,
      title: 'الخانة المحددة',
      trailing: Text(
        'عمود ${c + 1} · خانة ${r + 1} من ${column.rows.length}',
        key: const ValueKey('selected-cell'),
        style: const TextStyle(color: Palette.muted, fontSize: 13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'نوع الفتح',
            style: TextStyle(color: Palette.muted, fontSize: 13),
          ),
          const SizedBox(height: 6),
          SegmentedButton<OpeningMode>(
            key: const ValueKey('opening'),
            showSelectedIcon: false,
            segments: [
              for (final m in [
                OpeningMode.fixed,
                OpeningMode.hingedRight,
                OpeningMode.hingedLeft,
                OpeningMode.tilt,
              ])
                ButtonSegment(
                  value: m,
                  label: Text(openingShortLabel(m)),
                  tooltip: openingLabel(m),
                ),
            ],
            selected: {row.opening},
            onSelectionChanged: (s) => setState(() => row.opening = s.single),
          ),
          const SizedBox(height: 14),
          if (column.rows.length > 1)
            isLastRow
                ? _autoValue(
                    'ارتفاع الخانة',
                    layout.isValid ? layout.rowHeights[c][r] : null,
                    const ValueKey('row-height'),
                  )
                : _numberField(
                    row.height,
                    'ارتفاع الخانة',
                    'row-height-$c-$r-$_revision',
                    maxDimensionMm,
                  ),
          if (column.rows.length > 1) const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: column.rows.length < 4 ? _splitSelected : null,
                  icon: const Icon(Icons.horizontal_split_outlined, size: 18),
                  label: const Text('تقسيم أفقي'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: column.rows.length > 1 ? _removeSelectedRow : null,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('حذف الخانة'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _autoValue(String label, int? value, Key key) => InputDecorator(
    decoration: InputDecoration(
      labelText: '$label (تلقائي)',
      suffixText: 'مم',
      fillColor: Palette.primarySoft,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    ),
    child: Text(
      value?.toString() ?? '—',
      key: key,
      textAlign: TextAlign.right,
      textDirection: TextDirection.ltr,
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
  );

  Widget _numberField(
    TextEditingController controller,
    String label,
    String id,
    int max, {
    String suffix = 'مم',
  }) => TextFormField(
    key: ValueKey(id),
    controller: controller,
    onChanged: (_) => setState(() {}),
    keyboardType: TextInputType.number,
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.right,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(5),
    ],
    autovalidateMode: AutovalidateMode.onUserInteraction,
    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
    decoration: InputDecoration(labelText: label, suffixText: suffix),
    validator: (value) =>
        parsePositive(value ?? '', max) == null ? 'من 1 إلى $max' : null,
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
  });
  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: Palette.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    ),
  );
}
