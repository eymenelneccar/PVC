import 'package:flutter/gestures.dart';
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

  /// Size of the drawing canvas from the last layout pass.
  Size _canvas = Size.zero;
  _Drag? _drag;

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

  void _distributeColumns() => distributeEqual(_columns, _w);

  void _distributeRows(EditableColumn column) =>
      distributeEqual(column.rows, _h);

  SpanFlags _flags(DimKind kind, int column, int index) {
    EditableSpan? span;
    if (kind == DimKind.column && index < _columns.length) {
      span = _columns[index];
    } else if (kind == DimKind.row &&
        column < _columns.length &&
        index < _columns[column].rows.length) {
      span = _columns[column].rows[index];
    }
    return (entered: span?.entered ?? true, locked: span?.locked ?? false);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ------------------------------------------------------ drawing gestures

  WindowGeometry? _geometry() {
    final shown = _lastValid;
    if (shown == null || _canvas == Size.zero) return null;
    return WindowGeometry(shown, _canvas, selectedColumn: _selected.$1);
  }

  bool _canDrag(Offset p, {required bool vertical}) =>
      _geometry()?.hitBoundary(p)?.vertical == vertical;

  void _dragStart(DragStartDetails d) {
    final g = _geometry();
    final b = g?.hitBoundary(d.localPosition);
    if (g == null || b == null) return;
    final layout = g.layout;
    final int a;
    final int pair;
    if (b.vertical) {
      a = layout.columnWidths[b.index];
      pair = a + layout.columnWidths[b.index + 1];
    } else {
      a = layout.rowHeights[b.column][b.index];
      pair = a + layout.rowHeights[b.column][b.index + 1];
      _selected = (b.column, b.index);
    }
    setState(() {
      _drag = _Drag(
        b,
        b.vertical ? d.localPosition.dx : d.localPosition.dy,
        a,
        pair,
        g.scale,
      );
    });
  }

  void _dragUpdate(DragUpdateDetails d) {
    final drag = _drag;
    if (drag == null) return;
    final b = drag.boundary;
    final pos = b.vertical ? d.localPosition.dx : d.localPosition.dy;
    final mm = ((pos - drag.start) / drag.scale).round();
    final spans = b.vertical
        ? _columns as List<EditableSpan>
        : _columns[b.column].rows;
    final moved = moveBoundary(spans, b.index, drag.startA + mm, drag.pair);
    if (!moved) {
      _toast('أحد الجزأين مقفل. افتح القفل أولاً لتحريك القاطع.');
      setState(() => _drag = null);
      return;
    }
    setState(() {});
  }

  void _dragEnd([Object? _]) => setState(() => _drag = null);

  void _tap(TapUpDetails d) {
    final g = _geometry();
    if (g == null) return;
    final label = g.hitLabel(
      d.localPosition,
      (k, c, i) => _flags(k, c, i).locked,
    );
    if (label != null) {
      _editDimension(label);
      return;
    }
    final hit = g.hitCell(d.localPosition);
    if (hit != null) setState(() => _selected = hit);
  }

  Future<void> _editDimension(DimLabel label) async {
    final List<EditableSpan>? spans = switch (label.kind) {
      DimKind.column => _columns,
      DimKind.row => _columns[label.column].rows,
      _ => null,
    };
    final isAuto = spans != null && label.index == spans.length - 1;
    final span = spans?[label.index];
    final title = switch (label.kind) {
      DimKind.width => 'عرض الشباك',
      DimKind.height => 'ارتفاع الشباك',
      DimKind.column => 'عرض العمود ${label.index + 1}',
      DimKind.row =>
        'ارتفاع الخانة ${label.index + 1} · عمود ${label.column + 1}',
    };
    final result = await showDialog<(int, bool)>(
      context: context,
      builder: (context) => _DimensionDialog(
        title: title,
        value: label.value,
        isAuto: isAuto,
        canLock: span != null && !isAuto,
        locked: span?.locked ?? false,
      ),
    );
    if (result == null || !mounted) return;
    final (value, lock) = result;
    String? error;
    _edit(() {
      switch (label.kind) {
        case DimKind.width:
          _width.text = '$value';
        case DimKind.height:
          _height.text = '$value';
        case DimKind.column || DimKind.row:
          span!.locked = false;
          if (value != label.value) {
            error = setSpan(
              spans!,
              label.index,
              value,
              label.kind == DimKind.column ? _w : _h,
            );
          }
          if (!isAuto) span.locked = lock;
      }
    });
    if (error != null) _toast(error!);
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
                      _canvas = size;
                      return RawGestureDetector(
                        key: const ValueKey('window-drawing'),
                        gestures: {
                          TapGestureRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                TapGestureRecognizer
                              >(
                                TapGestureRecognizer.new,
                                (t) => t.onTapUp = _tap,
                              ),
                          _HDrag: GestureRecognizerFactoryWithHandlers<_HDrag>(
                            () => _HDrag((p) => _canDrag(p, vertical: true)),
                            (t) => t
                              ..dragStartBehavior = DragStartBehavior.down
                              ..onStart = _dragStart
                              ..onUpdate = _dragUpdate
                              ..onEnd = _dragEnd
                              ..onCancel = _dragEnd,
                          ),
                          _VDrag: GestureRecognizerFactoryWithHandlers<_VDrag>(
                            () => _VDrag((p) => _canDrag(p, vertical: false)),
                            (t) => t
                              ..dragStartBehavior = DragStartBehavior.down
                              ..onStart = _dragStart
                              ..onUpdate = _dragUpdate
                              ..onEnd = _dragEnd
                              ..onCancel = _dragEnd,
                          ),
                        },
                        child: Semantics(
                          label:
                              'شباك بعرض ${shown.widthMm} وارتفاع ${shown.heightMm} مليمتر، ${shown.columnWidths.length} عمود',
                          child: CustomPaint(
                            size: size,
                            painter: WindowPainter(
                              shown,
                              selected: _selected,
                              flagsOf: _flags,
                              active: switch (_drag?.boundary) {
                                final b? => (b.vertical, b.column, b.index),
                                null => null,
                              },
                            ),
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
                    'اسحب القاطع لتغيير المقاس · اضغط على أي رقم لكتابته · اضغط على خانة لاختيارها',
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
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _Legend(filled: true, label: 'مقاس مُدخل'),
                _Legend(filled: false, label: 'مقاس محسوب'),
                _Legend(filled: false, locked: true, label: 'مقفل'),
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
                  span: c,
                ),
        ),
        SizedBox(
          width: 40,
          child: isLast ? null : _lockButton(c, key: ValueKey('col-lock-$i')),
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
          const SizedBox(height: 12),
          _cellInfo(layout, c, r),
          const SizedBox(height: 14),
          if (column.rows.length > 1)
            isLastRow
                ? _autoValue(
                    'ارتفاع الخانة',
                    layout.isValid ? layout.rowHeights[c][r] : null,
                    const ValueKey('row-height'),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: _numberField(
                          row.height,
                          'ارتفاع الخانة',
                          'row-height-$c-$r-$_revision',
                          maxDimensionMm,
                          span: row,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _lockButton(row),
                    ],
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

  Widget _lockButton(EditableSpan span, {Key? key}) => IconButton(
    key: key,
    tooltip: span.locked ? 'فتح القفل' : 'قفل المقاس',
    isSelected: span.locked,
    onPressed: () => setState(() => span.locked = !span.locked),
    icon: const Icon(Icons.lock_open, size: 18, color: Palette.muted),
    selectedIcon: const Icon(Icons.lock, size: 18, color: Palette.primary),
  );

  /// Real sash/glass sizes for the selected cell from the engine.
  Widget _cellInfo(ResolvedLayout layout, int c, int r) {
    if (!layout.isValid) return const SizedBox.shrink();
    GridCellResult? cell;
    String? problem;
    try {
      final calc = calculateGridWindow(
        layout.toDesign(sampleSystem),
        experimentalAtlantik750,
      );
      cell = calc.cells.firstWhere((x) => x.column == c && x.row == r);
    } on EngineRejection {
      problem = 'لا يمكن حساب هذا التصميم بهذا النظام.';
    }
    Widget line(String label, String value, {Key? key}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: Palette.muted)),
          ),
          Text(
            value,
            key: key,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Palette.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          line(
            'مقاس الخانة (للمحور)',
            '${layout.columnWidths[c]} × ${layout.rowHeights[c][r]}',
          ),
          if (cell?.sashWidthMm case final sw?)
            line(
              'الضلفة بعد التجميع',
              '$sw × ${cell!.sashHeightMm}',
              key: const ValueKey('cell-sash'),
            ),
          if (cell != null)
            line(
              'لوح الزجاج',
              '${cell.glassWidthMm} × ${cell.glassHeightMm}',
              key: const ValueKey('cell-glass'),
            ),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                problem,
                style: const TextStyle(color: Palette.danger, fontSize: 13),
              ),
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
    EditableSpan? span,
  }) => TextFormField(
    key: ValueKey(id),
    controller: controller,
    onChanged: (_) => setState(() => span?.entered = true),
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

class _Drag {
  _Drag(this.boundary, this.start, this.startA, this.pair, this.scale);
  final Boundary boundary;
  final double start;
  final int startA;
  final int pair;
  final double scale;
}

/// Horizontal drag that only joins the gesture arena on a mullion, so the
/// page still scrolls everywhere else.
class _HDrag extends HorizontalDragGestureRecognizer {
  _HDrag(this.accepts);
  final bool Function(Offset) accepts;
  @override
  bool isPointerAllowed(PointerEvent event) =>
      super.isPointerAllowed(event) && accepts(event.localPosition);
}

/// Vertical drag that only joins the gesture arena on a transom.
class _VDrag extends VerticalDragGestureRecognizer {
  _VDrag(this.accepts);
  final bool Function(Offset) accepts;
  @override
  bool isPointerAllowed(PointerEvent event) =>
      super.isPointerAllowed(event) && accepts(event.localPosition);
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.filled,
    required this.label,
    this.locked = false,
  });
  final bool filled;
  final bool locked;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 26,
        height: 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? Palette.primary : Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: filled ? null : Border.all(color: const Color(0xffb9c3c2)),
        ),
        child: locked
            ? const Icon(Icons.lock, size: 11, color: Palette.muted)
            : null,
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(color: Palette.muted, fontSize: 13)),
    ],
  );
}

/// Dialog for typing one dimension, with an optional lock switch.
class _DimensionDialog extends StatefulWidget {
  const _DimensionDialog({
    required this.title,
    required this.value,
    required this.isAuto,
    required this.canLock,
    required this.locked,
  });
  final String title;
  final int value;
  final bool isAuto;
  final bool canLock;
  final bool locked;

  @override
  State<_DimensionDialog> createState() => _DimensionDialogState();
}

class _DimensionDialogState extends State<_DimensionDialog> {
  late final _controller = TextEditingController(text: '${widget.value}')
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: '${widget.value}'.length,
    );
  late bool _locked = widget.locked;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parsePositive(_controller.text, maxDimensionMm);
    if (v != null) Navigator.pop(context, (v, _locked));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('dimension-input'),
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(5),
          ],
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(suffixText: 'مم'),
          onSubmitted: (_) => _submit(),
        ),
        if (widget.isAuto) ...[
          const SizedBox(height: 10),
          const Text(
            'هذا الجزء تلقائي: الفرق يُؤخذ من الجزء المجاور غير المقفل.',
            style: TextStyle(color: Palette.muted, fontSize: 13),
          ),
        ],
        if (widget.canLock) ...[
          const SizedBox(height: 8),
          SwitchListTile(
            key: const ValueKey('dimension-lock'),
            contentPadding: EdgeInsets.zero,
            value: _locked,
            onChanged: (v) => setState(() => _locked = v),
            title: const Text('قفل المقاس'),
            subtitle: const Text(
              'لا يتغيّر عند التوزيع أو سحب القواطع',
              style: TextStyle(fontSize: 13),
            ),
            secondary: Icon(_locked ? Icons.lock : Icons.lock_open),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(onPressed: _submit, child: const Text('حفظ')),
    ],
  );
}
