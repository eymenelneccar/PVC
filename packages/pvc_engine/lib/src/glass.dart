/// Glass order list for the glass supplier (roadmap D7; plan PDF #77–#79).
///
/// Panes from one or several designs are grouped by glass specification,
/// identical sizes are merged, and each group is listed largest pane first.
/// Areas are exact integer square millimetres; converting to m² for display
/// is the caller's job. The engine does not know glass types: the
/// specification text (e.g. "4-16-4 شفاف") comes from the caller, and an
/// empty specification is listed as unspecified, never guessed.
///
/// Sizes are kept as width × height and never swapped, because patterned
/// or coated glass has a direction.
library;

import 'calculation.dart';
import 'grid.dart';

/// Panes to order: one size of one specification from one design.
final class GlassRequest {
  GlassRequest({
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
    this.spec = '',
    this.origin = '',
    this.location,
    this.note = '',
  }) {
    if (widthMm <= 0 || widthMm > 10000) {
      throw ArgumentError.value(widthMm, 'widthMm');
    }
    if (heightMm <= 0 || heightMm > 10000) {
      throw ArgumentError.value(heightMm, 'heightMm');
    }
    if (quantity <= 0 || quantity > 100000) {
      throw ArgumentError.value(quantity, 'quantity');
    }
  }

  final int widthMm;
  final int heightMm;
  final int quantity;

  /// Glass specification as the workshop writes it; '' = not specified.
  final String spec;

  /// Which order/design the panes belong to.
  final String origin;

  /// Fixed or sash glazing, when known.
  final GlassLocation? location;

  /// Note for the supplier (e.g. "حواف مصقولة").
  final String note;
}

/// One size in the order, merged across designs.
final class GlassOrderLine {
  const GlassOrderLine({
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
    required this.origins,
    required this.locations,
    required this.notes,
    required this.chargeableAreaMm2PerPane,
  });

  final int widthMm;
  final int heightMm;
  final int quantity;

  /// Designs the panes come from, sorted, without repeats ('' omitted).
  final List<String> origins;

  /// Fixed/sash, sorted by enum order.
  final List<GlassLocation> locations;

  /// Supplier notes, sorted, without repeats ('' omitted).
  final List<String> notes;

  /// Area the supplier charges per pane: the real area, or the supplier's
  /// minimum when one was given and the pane is smaller.
  final int chargeableAreaMm2PerPane;

  int get areaMm2PerPane => widthMm * heightMm;
  int get totalAreaMm2 => areaMm2PerPane * quantity;
  int get chargeableAreaMm2 => chargeableAreaMm2PerPane * quantity;

  /// True when the supplier minimum raised the charged area.
  bool get belowMinimum => chargeableAreaMm2PerPane > areaMm2PerPane;
}

/// All panes of one specification, largest first.
final class GlassOrderGroup {
  const GlassOrderGroup({required this.spec, required this.lines});

  /// '' = not specified (listed last).
  final String spec;
  final List<GlassOrderLine> lines;

  int get panes => lines.fold(0, (s, l) => s + l.quantity);
  int get totalAreaMm2 => lines.fold(0, (s, l) => s + l.totalAreaMm2);
  int get chargeableAreaMm2 => lines.fold(0, (s, l) => s + l.chargeableAreaMm2);
}

final class GlassOrder {
  const GlassOrder({required this.groups, this.minimumChargeableAreaMm2});

  final List<GlassOrderGroup> groups;

  /// The supplier minimum used, if any (as given, never assumed).
  final int? minimumChargeableAreaMm2;

  int get panes => groups.fold(0, (s, g) => s + g.panes);
  int get totalAreaMm2 => groups.fold(0, (s, g) => s + g.totalAreaMm2);
  int get chargeableAreaMm2 =>
      groups.fold(0, (s, g) => s + g.chargeableAreaMm2);

  /// True when some panes have no specification yet: the order is not
  /// ready to send.
  bool get hasUnspecified => groups.any((g) => g.spec.isEmpty);
}

/// Builds the glass order. [minimumChargeableAreaMm2] is the supplier's
/// minimum billed area per pane (from the supplier, never a default).
GlassOrder glassOrder(
  List<GlassRequest> requests, {
  int? minimumChargeableAreaMm2,
}) {
  final minimum = minimumChargeableAreaMm2;
  if (minimum != null && minimum <= 0) {
    throw ArgumentError.value(minimum, 'minimumChargeableAreaMm2');
  }
  final bySpec = <String, Map<(int, int), List<GlassRequest>>>{};
  for (final r in requests) {
    bySpec
        .putIfAbsent(r.spec.trim(), () => {})
        .putIfAbsent((r.widthMm, r.heightMm), () => [])
        .add(r);
  }
  final specs = bySpec.keys.toList()
    ..sort((a, b) {
      if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
      return a.compareTo(b);
    });

  List<T> sortedUnique<T extends Comparable<Object>>(Iterable<T> v) =>
      v.toSet().toList()..sort();

  return GlassOrder(
    minimumChargeableAreaMm2: minimum,
    groups: List.unmodifiable([
      for (final spec in specs)
        GlassOrderGroup(
          spec: spec,
          lines: List.unmodifiable(
            <GlassOrderLine>[
              for (final MapEntry(key: (w, h), value: rs)
                  in bySpec[spec]!.entries)
                GlassOrderLine(
                  widthMm: w,
                  heightMm: h,
                  quantity: rs.fold(0, (s, r) => s + r.quantity),
                  origins: List.unmodifiable(
                    sortedUnique([
                      for (final r in rs)
                        if (r.origin.trim().isNotEmpty) r.origin.trim(),
                    ]),
                  ),
                  locations: List.unmodifiable(
                    {
                      for (final r in rs)
                        if (r.location != null) r.location!,
                    }.toList()..sort((a, b) => a.index.compareTo(b.index)),
                  ),
                  notes: List.unmodifiable(
                    sortedUnique([
                      for (final r in rs)
                        if (r.note.trim().isNotEmpty) r.note.trim(),
                    ]),
                  ),
                  chargeableAreaMm2PerPane: minimum != null && w * h < minimum
                      ? minimum
                      : w * h,
                ),
            ]..sort((a, b) {
              final byArea = b.areaMm2PerPane.compareTo(a.areaMm2PerPane);
              if (byArea != 0) return byArea;
              final byWidth = b.widthMm.compareTo(a.widthMm);
              return byWidth != 0 ? byWidth : b.heightMm.compareTo(a.heightMm);
            }),
          ),
        ),
    ]),
  );
}

/// Glass requests for one calculated design. [spec] applies to every pane
/// of the design (the designer has no per-pane glass type yet).
List<GlassRequest> glassRequestsFor(
  GridWindowCalculation calc, {
  String origin = '',
  String spec = '',
  String note = '',
}) => [
  for (final g in calc.glass)
    GlassRequest(
      widthMm: g.widthMm,
      heightMm: g.heightMm,
      quantity: g.totalQuantity,
      spec: spec,
      origin: origin,
      location: g.location,
      note: note,
    ),
];
