import 'package:flutter/services.dart';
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

/// Largest grid the editor builds (same limits as the per-column buttons).
const maxColumns = 6;
const maxRowsPerColumn = 4;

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
    : height = TextEditingController(text: formatLength(heightMm));
  final TextEditingController height;
  OpeningMode opening;
  @override
  TextEditingController get size => height;
}

/// A column being edited. The LAST column's width is the remainder.
class EditableColumn extends EditableSpan {
  EditableColumn(int widthMm, this.rows)
    : width = TextEditingController(text: formatLength(widthMm));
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
    return parseLength(spans[i].size.text);
  }
  var sum = 0;
  for (final s in spans.take(spans.length - 1)) {
    final v = parseLength(s.size.text);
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
      lockedSum += parseLength(s.size.text) ?? 0;
    } else {
      free++;
    }
  }
  final each = (total - lockedSum) ~/ free;
  for (final (i, s) in spans.indexed) {
    if (i == last || s.locked) continue;
    s.size.text = formatLength(each);
    s.entered = false;
  }
  spans[last].entered = false;
}

/// Sets span [i] to [value]. For the last (automatic) span the difference is
/// taken from the nearest unlocked span before it. Returns an Arabic error
/// instead of producing a span below [minSpanMm].
String? setSpan(List<EditableSpan> spans, int i, int value, int total) {
  if (value < minSpanMm) {
    return 'أقل مقاس مسموح ${formatLength(minSpanMm)} ${unitLabel()}.';
  }
  final last = spans.length - 1;
  if (i < last) {
    final rest = spanValue(spans, last, total);
    final current = spanValue(spans, i, total);
    if (rest != null &&
        current != null &&
        rest - (value - current) < minSpanMm) {
      return 'لا يبقى للجزء الأخير مقاس كافٍ (أقل من ${formatLength(minSpanMm)} ${unitLabel()}).';
    }
    spans[i].size.text = formatLength(value);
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
    spans[j].size.text = formatLength(next);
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
  spans[i].size.text = formatLength(next);
  spans[i].entered = true;
  if (b != last) {
    spans[b].size.text = formatLength(pairTotal - next);
    spans[b].entered = true;
  }
  return true;
}

/// Splits [total] into [count] equal parts; the remainder (0..count-1 mm)
/// goes to the LAST part, so the parts always sum to [total] exactly.
/// Returns null when a part would be below [minSpanMm].
List<int>? equalSplit(int total, int count) {
  if (count < 1) return null;
  final each = total ~/ count;
  if (each < minSpanMm) return null;
  return [for (var i = 0; i < count - 1; i++) each, total - each * (count - 1)];
}

/// The opposite hand of [mode]. Fixed and tilt panes are not handed, so they
/// stay exactly as they are.
OpeningMode mirrorOpening(OpeningMode mode) => switch (mode) {
  OpeningMode.hingedRight => OpeningMode.hingedLeft,
  OpeningMode.hingedLeft => OpeningMode.hingedRight,
  OpeningMode.fixed => OpeningMode.fixed,
  OpeningMode.tilt => OpeningMode.tilt,
};

/// Mirrors a resolved layout left↔right: the columns trade places and every
/// cell swaps its hand. Sizes stay attached to their position from the left,
/// so no cut length or glass size changes, and mirroring twice returns the
/// original design exactly.
ResolvedLayout mirrorLayout(ResolvedLayout layout) => ResolvedLayout(
  widthMm: layout.widthMm,
  heightMm: layout.heightMm,
  quantity: layout.quantity,
  columnWidths: layout.columnWidths.reversed.toList(),
  rowHeights: layout.rowHeights.reversed.toList(),
  openings: [
    for (final c in layout.openings.reversed)
      [for (final o in c) mirrorOpening(o)],
  ],
  error: layout.error,
);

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

/// Unit used for TYPING and SHOWING lengths in the editor. Manufacturing
/// output (cut lists, glass) is always millimetres. Internal values are mm.
enum LengthUnit {
  mm(1, 'مم'),
  cm(10, 'سم');

  const LengthUnit(this.factor, this.label);
  final int factor;
  final String label;
}

/// The editor's active unit. Kept in one place so every field, dialog and
/// drawing label agrees; tests reset it in setUp.
final lengthUnit = ValueNotifier<LengthUnit>(LengthUnit.mm);

String unitLabel([LengthUnit? unit]) => (unit ?? lengthUnit.value).label;

/// Arabic-Indic (٠-٩) and Persian (۰-۹) digits to ASCII; Arabic decimal
/// separator (٫) and comma to a dot.
String normalizeDigits(String text) {
  final out = StringBuffer();
  for (final c in text.runes) {
    if (c >= 0x0660 && c <= 0x0669) {
      out.writeCharCode(0x30 + c - 0x0660);
    } else if (c >= 0x06F0 && c <= 0x06F9) {
      out.writeCharCode(0x30 + c - 0x06F0);
    } else if (c == 0x066B || c == 0x2C) {
      out.write('.');
    } else {
      out.writeCharCode(c);
    }
  }
  return out.toString();
}

const _unitSuffix = r'(mm|cm|مم|سم)?';
final _expression = RegExp(
  '^[+-]?\\d+(\\.\\d+)?$_unitSuffix([+-]\\d+(\\.\\d+)?$_unitSuffix)*\$',
);
final _term = RegExp('([+-]?)(\\d+(?:\\.\\d+)?)$_unitSuffix');

/// Parses a length typed in [unit] (default: the active unit) into whole
/// millimetres. Accepts Arabic digits, decimals, simple sums such as
/// `1200+35` or `٩٨٫٥`, and a unit after any term (`150cm`, `1200mm+3.5سم`)
/// that overrides [unit] for that term. Never evaluates anything else.
/// Returns null for anything else, for values that are not a whole
/// millimetre (e.g. 98.25 cm), or outside 1..[max] mm.
int? parseLength(String text, {LengthUnit? unit, int max = maxDimensionMm}) {
  final s = normalizeDigits(text).replaceAll(RegExp(r'\s'), '').toLowerCase();
  if (s.isEmpty || !_expression.hasMatch(s)) return null;
  final fallback = (unit ?? lengthUnit.value).factor;
  var mm = 0.0;
  for (final m in _term.allMatches(s)) {
    final factor = switch (m[3]) {
      'mm' || 'مم' => 1,
      'cm' || 'سم' => 10,
      _ => fallback,
    };
    final v = double.parse(m[2]!) * factor;
    mm += m[1] == '-' ? -v : v;
  }
  final rounded = mm.round();
  if ((mm - rounded).abs() > 1e-6) return null;
  return rounded <= 0 || rounded > max ? null : rounded;
}

/// Formats whole millimetres in [unit] (default: the active unit):
/// 985 -> `98.5` in cm, `985` in mm.
String formatLength(int mm, [LengthUnit? unit]) {
  final u = unit ?? lengthUnit.value;
  if (u == LengthUnit.mm) return '$mm';
  final whole = mm ~/ u.factor;
  final rest = (mm % u.factor).abs();
  return rest == 0 ? '$whole' : '$whole.$rest';
}

/// Digits (incl. Arabic-Indic), decimal separators, + and -, and the
/// letters of a unit suffix (mm, cm, مم, سم) for lengths.
final lengthInputFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'[0-9\u0660-\u0669\u06F0-\u06F9.,\u066B+\-cmCMمس]'),
);

/// Whole numbers only (incl. Arabic-Indic digits).
final quantityInputFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'[0-9\u0660-\u0669\u06F0-\u06F9]'),
);

/// Positive whole number (quantities). Accepts Arabic digits.
int? parsePositive(String text, int max) {
  final v = int.tryParse(normalizeDigits(text).trim());
  return v == null || v <= 0 || v > max ? null : v;
}

/// Resolves the editor into concrete sizes; never throws.
ResolvedLayout resolveLayout({
  required String width,
  required String height,
  required String quantity,
  required List<EditableColumn> columns,
}) {
  final w = parseLength(width);
  final h = parseLength(height);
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
    return fail(
      'أدخل العرض والارتفاع بالـ${unitLabel()} (حتى ${formatLength(maxDimensionMm)}).',
    );
  }
  if (q == null) return fail('أدخل العدد بين 1 و$maxQuantity.');

  final widths = <int>[];
  for (final (i, c) in columns.indexed) {
    if (i == columns.length - 1) break;
    final v = parseLength(c.width.text);
    if (v == null) return fail('عرض العمود ${i + 1} غير صالح.');
    widths.add(v);
  }
  final lastWidth = w - widths.fold<int>(0, (s, v) => s + v);
  if (lastWidth <= 0) {
    return fail(
      'مجموع عروض الأعمدة أكبر من عرض الشباك (${formatLength(w)} ${unitLabel()}).',
    );
  }
  widths.add(lastWidth);

  final heights = <List<int>>[];
  for (final (ci, c) in columns.indexed) {
    final col = <int>[];
    for (final (ri, r) in c.rows.indexed) {
      if (ri == c.rows.length - 1) break;
      final v = parseLength(r.height.text);
      if (v == null) {
        return fail('ارتفاع الخانة ${ri + 1} في العمود ${ci + 1} غير صالح.');
      }
      col.add(v);
    }
    final last = h - col.fold<int>(0, (s, v) => s + v);
    if (last <= 0) {
      return fail(
        'مجموع ارتفاعات العمود ${ci + 1} أكبر من ارتفاع الشباك (${formatLength(h)} ${unitLabel()}).',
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
