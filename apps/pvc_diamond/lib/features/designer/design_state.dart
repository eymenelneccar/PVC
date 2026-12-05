import 'package:flutter/widgets.dart';
import 'package:pvc_engine/pvc_engine.dart';

const maxDimensionMm = 10000;
const maxQuantity = 1000;

String openingLabel(OpeningMode mode) => switch (mode) {
  OpeningMode.fixed => 'ثابت',
  OpeningMode.hingedRight => 'مفصلي يمين',
  OpeningMode.hingedLeft => 'مفصلي يسار',
  OpeningMode.tilt => 'قلّاب',
};

String openingShortLabel(OpeningMode mode) => switch (mode) {
  OpeningMode.fixed => 'ثابت',
  OpeningMode.hingedRight => 'يمين',
  OpeningMode.hingedLeft => 'يسار',
  OpeningMode.tilt => 'قلّاب',
};

/// Smallest span the editor lets a drag or distribution produce.
const minSpanMm = 200;

/// Drag positions snap to this step.
const snapStepMm = 10;

/// One editable span (a column width or a row height).
///
/// [entered] = typed/dragged by the user (shown in the "entered" colour);
/// otherwise the value was computed (preset, distribution, remainder).
/// [locked] spans are never changed by distribution or dragging.
/// The LAST span of a list is always the automatic remainder.
abstract class EditableSpan {
  TextEditingController get size;
  bool entered = false;
  bool locked = false;
}

/// A cell being edited. The LAST row of each column takes the remainder.
class EditableRow extends EditableSpan {
  EditableRow(int heightMm, this.opening)
    : height = TextEditingController(text: '$heightMm');
  final TextEditingController height;
  OpeningMode opening;
  @override
  TextEditingController get size => height;
}

/// A column being edited. The LAST column's width is the remainder.
class EditableColumn extends EditableSpan {
  EditableColumn(int widthMm, this.rows)
    : width = TextEditingController(text: '$widthMm');
  final TextEditingController width;
  final List<EditableRow> rows;
  @override
  TextEditingController get size => width;

  void dispose() {
    width.dispose();
    for (final r in rows) {
      r.height.dispose();
    }
  }
}

/// Current value of span [i]; the last span is `total - others`.
int? spanValue(List<EditableSpan> spans, int i, int total) {
  if (i < spans.length - 1) {
    return parsePositive(spans[i].size.text, maxDimensionMm);
  }
  var sum = 0;
  for (final s in spans.take(spans.length - 1)) {
    final v = parsePositive(s.size.text, maxDimensionMm);
    if (v == null) return null;
    sum += v;
  }
  return total - sum;
}

/// Equal split of what is left after locked spans. Locked spans keep their
/// value; the others become computed (not entered).
void distributeEqual(List<EditableSpan> spans, int total) {
  final last = spans.length - 1;
  var lockedSum = 0;
  var free = 0;
  for (final (i, s) in spans.indexed) {
    if (i != last && s.locked) {
      lockedSum += parsePositive(s.size.text, maxDimensionMm) ?? 0;
    } else {
      free++;
    }
  }
  final each = (total - lockedSum) ~/ free;
  for (final (i, s) in spans.indexed) {
    if (i == last || s.locked) continue;
    s.size.text = '$each';
    s.entered = false;
  }
  spans[last].entered = false;
}

/// Sets span [i] to [value]. For the last (automatic) span the difference is
/// taken from the nearest unlocked span before it. Returns an Arabic error
/// instead of producing a span below [minSpanMm].
String? setSpan(List<EditableSpan> spans, int i, int value, int total) {
  if (value < minSpanMm) return 'أقل مقاس مسموح $minSpanMm مم.';
  final last = spans.length - 1;
  if (i < last) {
    final rest = spanValue(spans, last, total);
    final current = spanValue(spans, i, total);
    if (rest != null &&
        current != null &&
        rest - (value - current) < minSpanMm) {
      return 'لا يبقى للجزء الأخير مقاس كافٍ (أقل من $minSpanMm مم).';
    }
    spans[i].size.text = '$value';
    spans[i].entered = true;
    return null;
  }
  final current = spanValue(spans, last, total);
  if (current == null) return 'أكمل المقاسات الأخرى أولاً.';
  for (var j = last - 1; j >= 0; j--) {
    if (spans[j].locked) continue;
    final other = spanValue(spans, j, total)!;
    final next = other + (current - value);
    if (next < minSpanMm) return 'لا يبقى للجزء المجاور مقاس كافٍ.';
    spans[j].size.text = '$next';
    spans[j].entered = false;
    spans[last].entered = true;
    return null;
  }
  return 'كل الأجزاء الأخرى مقفلة.';
}

/// Moves the boundary after span [i] so span [i] becomes [a] and span i+1
/// becomes `pairTotal - a`. Snaps to [snapStepMm] and to the equal split
/// ("magnet") within 20 mm; clamps so neither side is below [minSpanMm].
/// Returns false if either side is locked.
bool moveBoundary(List<EditableSpan> spans, int i, int a, int pairTotal) {
  final b = i + 1;
  final last = spans.length - 1;
  if (spans[i].locked || (b != last && spans[b].locked)) return false;
  if (pairTotal < 2 * minSpanMm) return false;
  var next = (a / snapStepMm).round() * snapStepMm;
  final half = pairTotal ~/ 2;
  if ((a - half).abs() <= 20) next = half;
  next = next.clamp(minSpanMm, pairTotal - minSpanMm);
  spans[i].size.text = '$next';
  spans[i].entered = true;
  if (b != last) {
    spans[b].size.text = '${pairTotal - next}';
    spans[b].entered = true;
  }
  return true;
}

/// A named starting layout. Fractions are of the outer size.
class LayoutPreset {
  const LayoutPreset(this.label, this.columns);
  final String label;

  /// Each column: (width fraction, rows as (height fraction, opening)).
  final List<(double, List<(double, OpeningMode)>)> columns;
}

const layoutPresets = [
  LayoutPreset('ضلفة واحدة', [
    (1, [(1, OpeningMode.hingedRight)]),
  ]),
  LayoutPreset('ضلفتان', [
    (0.5, [(1, OpeningMode.hingedLeft)]),
    (0.5, [(1, OpeningMode.hingedRight)]),
  ]),
  LayoutPreset('ثلاث ضلف', [
    (1 / 3, [(1, OpeningMode.hingedLeft)]),
    (1 / 3, [(1, OpeningMode.tilt)]),
    (1 / 3, [(1, OpeningMode.hingedRight)]),
  ]),
  LayoutPreset('قلّاب فوق ضلفة', [
    (1, [(0.3, OpeningMode.tilt), (0.7, OpeningMode.hingedRight)]),
  ]),
  LayoutPreset('ثابت', [
    (1, [(1, OpeningMode.fixed)]),
  ]),
];

/// Sizes resolved from the editor, including auto remainders.
/// [error] is set when the input cannot form a valid design.
class ResolvedLayout {
  const ResolvedLayout({
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
    required this.columnWidths,
    required this.rowHeights,
    required this.openings,
    this.error,
  });

  final int widthMm;
  final int heightMm;
  final int quantity;
  final List<int> columnWidths;
  final List<List<int>> rowHeights;
  final List<List<OpeningMode>> openings;
  final String? error;

  bool get isValid => error == null;

  GridWindowDesign toDesign(SystemReference system) => GridWindowDesign(
    widthMm: widthMm,
    heightMm: heightMm,
    quantity: quantity,
    system: system,
    columns: [
      for (final (c, w) in columnWidths.indexed)
        GridColumn(
          widthMm: w,
          rows: [
            for (final (r, h) in rowHeights[c].indexed)
              GridRow(heightMm: h, opening: openings[c][r]),
          ],
        ),
    ],
  );
}

int? parsePositive(String text, int max) {
  final v = int.tryParse(text.trim());
  return v == null || v <= 0 || v > max ? null : v;
}

/// Resolves the editor into concrete sizes; never throws.
ResolvedLayout resolveLayout({
  required String width,
  required String height,
  required String quantity,
  required List<EditableColumn> columns,
}) {
  final w = parsePositive(width, maxDimensionMm);
  final h = parsePositive(height, maxDimensionMm);
  final q = parsePositive(quantity, maxQuantity);
  final openings = [
    for (final c in columns) [for (final r in c.rows) r.opening],
  ];
  ResolvedLayout fail(String error) => ResolvedLayout(
    widthMm: w ?? 1,
    heightMm: h ?? 1,
    quantity: q ?? 1,
    columnWidths: const [],
    rowHeights: const [],
    openings: openings,
    error: error,
  );

  if (w == null || h == null) {
    return fail('أدخل العرض والارتفاع بين 1 و$maxDimensionMm مم.');
  }
  if (q == null) return fail('أدخل العدد بين 1 و$maxQuantity.');

  final widths = <int>[];
  for (final (i, c) in columns.indexed) {
    if (i == columns.length - 1) break;
    final v = parsePositive(c.width.text, maxDimensionMm);
    if (v == null) return fail('عرض العمود ${i + 1} غير صالح.');
    widths.add(v);
  }
  final lastWidth = w - widths.fold<int>(0, (s, v) => s + v);
  if (lastWidth <= 0) {
    return fail('مجموع عروض الأعمدة أكبر من عرض الشباك ($w مم).');
  }
  widths.add(lastWidth);

  final heights = <List<int>>[];
  for (final (ci, c) in columns.indexed) {
    final col = <int>[];
    for (final (ri, r) in c.rows.indexed) {
      if (ri == c.rows.length - 1) break;
      final v = parsePositive(r.height.text, maxDimensionMm);
      if (v == null) {
        return fail('ارتفاع الخانة ${ri + 1} في العمود ${ci + 1} غير صالح.');
      }
      col.add(v);
    }
    final last = h - col.fold<int>(0, (s, v) => s + v);
    if (last <= 0) {
      return fail(
        'مجموع ارتفاعات العمود ${ci + 1} أكبر من ارتفاع الشباك ($h مم).',
      );
    }
    col.add(last);
    heights.add(col);
  }

  return ResolvedLayout(
    widthMm: w,
    heightMm: h,
    quantity: q,
    columnWidths: widths,
    rowHeights: heights,
    openings: openings,
  );
}

/// Splits [total] into parts by [fractions]; the last part takes the rest.
List<int> splitByFractions(int total, List<double> fractions) {
  final parts = <int>[];
  for (final (i, f) in fractions.indexed) {
    if (i == fractions.length - 1) {
      parts.add(total - parts.fold<int>(0, (s, v) => s + v));
    } else {
      parts.add((total * f).round());
    }
  }
  return parts;
}
