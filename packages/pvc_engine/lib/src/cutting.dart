/// Cutting optimiser (roadmap D3, D6; plan PDF #71–#75, #64, #65).
///
/// Deterministic best-fit-decreasing on straight (tip-to-tip) cut lengths:
/// - every piece consumes its length plus one kerf, except a piece that
///   ends at the bar end (remainder smaller than one kerf);
/// - new bars lose the saw's start trim; stock offcuts are used as-is;
/// - stock offcuts are open from the start, so they are filled before any
///   new bar is opened (#72);
/// - each bar's remainder is a kept offcut (>= the saw's minimum) or waste.
/// Mitre nesting is not used, so plans are conservative.
/// Within each bar, pieces needing the same saw-head angles are cut one
/// after another (D6), without changing which pieces share a bar.
library;

import 'calculation.dart';
import 'grid.dart';
import 'materials.dart';
import 'saw.dart';

/// Pieces to cut of one material/colour.
final class CutRequest {
  CutRequest({
    required this.materialCode,
    required this.lengthMm,
    required this.quantity,
    required this.label,
    this.colour = '',
    this.origin = '',
    this.startAngleDegrees,
    this.endAngleDegrees,
  }) {
    if (materialCode.trim().isEmpty) throw ArgumentError('materialCode');
    _checkAngle(startAngleDegrees, 'startAngleDegrees');
    _checkAngle(endAngleDegrees, 'endAngleDegrees');
    if (lengthMm <= 0 || lengthMm > 20000) {
      throw ArgumentError.value(lengthMm, 'lengthMm');
    }
    if (quantity <= 0 || quantity > 100000) {
      throw ArgumentError.value(quantity, 'quantity');
    }
  }
  final String materialCode;
  final String colour;
  final int lengthMm;
  final int quantity;

  /// What the piece is (e.g. "حلق · أفقي").
  final String label;

  /// Which order/design it belongs to (for lists over several orders, #64).
  final String origin;

  /// Saw angles at each end (degrees, from the calculation). `null` means
  /// unknown (e.g. steel): such pieces are never assumed to be 90°.
  final int? startAngleDegrees;
  final int? endAngleDegrees;
}

void _checkAngle(int? a, String name) {
  if (a != null && (a <= 0 || a > 180)) throw ArgumentError.value(a, name);
}

/// The saw-head setting a piece needs: both end angles, as calculated.
/// Two pieces need the same setting only if both angles match exactly in
/// order (a piece is never assumed to be reversible).
typedef AngleSetting = (int?, int?);

/// A reusable offcut already in stock.
final class StockOffcut {
  StockOffcut({
    required this.id,
    required this.materialCode,
    required this.lengthMm,
    this.colour = '',
  }) {
    if (id.trim().isEmpty) throw ArgumentError('id');
    if (lengthMm <= 0 || lengthMm > 20000) {
      throw ArgumentError.value(lengthMm, 'lengthMm');
    }
  }
  final String id;
  final String materialCode;
  final String colour;
  final int lengthMm;
}

/// Bar length and saw for one material code.
final class CuttingSetup {
  const CuttingSetup({required this.barLengthMm, required this.saw});
  final int barLengthMm;
  final SawSettings saw;
}

final class CutPlacement {
  const CutPlacement({
    required this.number,
    required this.label,
    required this.origin,
    required this.lengthMm,
    required this.startMicrometres,
    this.startAngleDegrees,
    this.endAngleDegrees,
  });

  /// 1-based piece number within the plan (printed on the bar drawing, #73).
  final int number;
  final String label;
  final String origin;
  final int lengthMm;

  /// Where the piece starts, measured from the bar's start (after the trim
  /// on new bars), in micrometres because kerf is fractional.
  final int startMicrometres;

  /// Saw angles carried from the request (`null` = unknown).
  final int? startAngleDegrees;
  final int? endAngleDegrees;

  AngleSetting get angleSetting => (startAngleDegrees, endAngleDegrees);
}

/// Number of saw-head settings needed to cut [cuts] in order: 1 for the
/// first piece plus 1 for every change of [AngleSetting] (roadmap D6, #65).
int angleSettingsFor(Iterable<CutPlacement> cuts) {
  var count = 0;
  AngleSetting? last;
  var first = true;
  for (final c in cuts) {
    if (first || c.angleSetting != last) count++;
    first = false;
    last = c.angleSetting;
  }
  return count;
}

enum BarSource { newBar, offcut }

enum RemainderKind { keptOffcut, waste, none }

final class BarPlan {
  const BarPlan({
    required this.index,
    required this.source,
    required this.offcutId,
    required this.lengthMm,
    required this.trimMm,
    required this.cuts,
    required this.remainderMicrometres,
    required this.remainderKind,
    required this.highWaste,
  });

  /// 1-based bar number.
  final int index;
  final BarSource source;
  final String? offcutId;
  final int lengthMm;
  final int trimMm;
  final List<CutPlacement> cuts;
  final int remainderMicrometres;
  final RemainderKind remainderKind;

  /// Waste (trim + kerf + discarded remainder) above the warning threshold.
  final bool highWaste;

  /// Whole millimetres of the remainder (what can be measured and kept).
  int get remainderMm => remainderMicrometres ~/ 1000;

  /// Saw-head settings needed for this bar (see [angleSettingsFor]).
  int get angleSettings => angleSettingsFor(cuts);
}

final class CuttingPlan {
  const CuttingPlan({
    required this.materialCode,
    required this.colour,
    required this.barLengthMm,
    required this.bars,
    required this.unplaced,
    required this.lowerBoundNewBars,
  });
  final String materialCode;
  final String colour;
  final int barLengthMm;
  final List<BarPlan> bars;

  /// Pieces longer than any bar or offcut (need a longer bar or a joint).
  final List<CutRequest> unplaced;

  /// No plan can use fewer new bars than this (given the offcuts).
  final int lowerBoundNewBars;

  int get newBars => bars.where((b) => b.source == BarSource.newBar).length;
  int get offcutsUsed => bars.where((b) => b.source == BarSource.offcut).length;
  bool get provablyMinimal => newBars == lowerBoundNewBars;
  int get pieceCount => bars.fold(0, (s, b) => s + b.cuts.length);
  int get pieceLengthMm =>
      bars.fold(0, (s, b) => s + b.cuts.fold(0, (t, c) => t + c.lengthMm));

  /// Kept offcut lengths (whole mm) produced by this plan.
  List<int> get keptOffcutsMm => [
    for (final b in bars)
      if (b.remainderKind == RemainderKind.keptOffcut) b.remainderMm,
  ];

  /// Everything bought or taken from stock that does not end up in a piece
  /// or a kept offcut: trims, kerf, discarded remainders (micrometres).
  int get wasteMicrometres => bars.fold(0, (s, b) {
    final used = b.cuts.fold(0, (t, c) => t + c.lengthMm * 1000);
    final kept = b.remainderKind == RemainderKind.keptOffcut
        ? b.remainderMm * 1000
        : 0;
    return s + b.lengthMm * 1000 - used - kept;
  });

  /// Saw-head settings for the whole plan, cutting bar after bar in order
  /// (a change between the last piece of one bar and the first of the next
  /// counts too).
  int get angleSettings => angleSettingsFor([for (final b in bars) ...b.cuts]);

  /// Piece length / material consumed (bars and offcuts), 0..1.
  double get efficiency {
    final total = bars.fold(0, (s, b) => s + b.lengthMm);
    return total == 0 ? 1 : pieceLengthMm / total;
  }
}

final class _Bin {
  _Bin(this.source, this.offcutId, this.lengthMm, this.trimMm)
    : remaining = (lengthMm - trimMm) * 1000;
  final BarSource source;
  final String? offcutId;
  final int lengthMm;
  final int trimMm;
  int remaining;
  int cursor = 0;
  final cuts = <CutPlacement>[];
}

/// Reorders a filled bin so pieces needing the same [AngleSetting] are
/// adjacent (groups in order of first appearance, pieces stable within a
/// group), then recomputes start positions. Which pieces share the bar does
/// not change, and neither does the remainder: every piece but the last
/// consumes its length plus one kerf, and the last one takes the rest when
/// that is below one kerf, whatever the order.
void _groupByAngle(_Bin b, int kerf) {
  final order = <AngleSetting>[];
  final groups = <AngleSetting, List<CutPlacement>>{};
  for (final c in b.cuts) {
    groups
        .putIfAbsent(c.angleSetting, () {
          order.add(c.angleSetting);
          return [];
        })
        .add(c);
  }
  if (order.length < 2) return;
  var remaining = (b.lengthMm - b.trimMm) * 1000;
  var cursor = 0;
  final out = <CutPlacement>[];
  for (final key in order) {
    for (final c in groups[key]!) {
      final len = c.lengthMm * 1000;
      final rest = remaining - len;
      final used = len + (rest < kerf ? rest : kerf);
      out.add(
        CutPlacement(
          number: c.number,
          label: c.label,
          origin: c.origin,
          lengthMm: c.lengthMm,
          startMicrometres: cursor,
          startAngleDegrees: c.startAngleDegrees,
          endAngleDegrees: c.endAngleDegrees,
        ),
      );
      cursor += used;
      remaining -= used;
    }
  }
  if (remaining != b.remaining) {
    throw StateError('Angle grouping changed the remainder');
  }
  b.cuts
    ..clear()
    ..addAll(out);
}

/// Plans one material/colour. [requests] must all share [materialCode] and
/// colour; [offcuts] of other materials/colours are ignored.
CuttingPlan planCutting({
  required List<CutRequest> requests,
  required CuttingSetup setup,
  List<StockOffcut> offcuts = const [],
  int wasteWarningPercent = 20,
}) {
  if (requests.isEmpty) throw ArgumentError('No requests');
  final code = requests.first.materialCode;
  final colour = requests.first.colour;
  if (requests.any((r) => r.materialCode != code || r.colour != colour)) {
    throw ArgumentError('Plan one material and colour at a time');
  }
  final saw = setup.saw;
  if (setup.barLengthMm <= saw.trimStartMm) {
    throw ArgumentError.value(setup.barLengthMm, 'barLengthMm');
  }
  final kerf = saw.kerfMicrometres;

  // Expand and order pieces: longest first, then label/origin (stable).
  final pieces =
      <CutRequest>[
        for (final r in requests)
          for (var i = 0; i < r.quantity; i++) r,
      ]..sort((a, b) {
        final byLength = b.lengthMm.compareTo(a.lengthMm);
        if (byLength != 0) return byLength;
        final byLabel = a.label.compareTo(b.label);
        return byLabel != 0 ? byLabel : a.origin.compareTo(b.origin);
      });

  // Offcuts first: shortest first so long offcuts stay for long pieces.
  final usable =
      [
        for (final o in offcuts)
          if (o.materialCode == code && o.colour == colour) o,
      ]..sort((a, b) {
        final c = a.lengthMm.compareTo(b.lengthMm);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
  final bins = <_Bin>[
    for (final o in usable) _Bin(BarSource.offcut, o.id, o.lengthMm, 0),
  ];
  final maxCapacity = [
    (setup.barLengthMm - saw.trimStartMm) * 1000,
    for (final o in usable) o.lengthMm * 1000,
  ].reduce((a, b) => a > b ? a : b);

  final unplaced = <CutRequest>[];
  var number = 0;
  for (final piece in pieces) {
    final len = piece.lengthMm * 1000;
    if (len > maxCapacity) {
      unplaced.add(piece);
      continue;
    }
    int consumption(_Bin b) {
      final rest = b.remaining - len;
      return len + (rest < kerf ? rest : kerf);
    }

    _Bin? best;
    for (final b in bins) {
      if (b.remaining < len) continue;
      final left = b.remaining - consumption(b);
      if (best == null || left < best.remaining - consumption(best)) {
        best = b;
      }
    }
    if (best == null) {
      best = _Bin(BarSource.newBar, null, setup.barLengthMm, saw.trimStartMm);
      if (best.remaining < len) {
        unplaced.add(piece);
        continue;
      }
      bins.add(best);
    }
    final used = consumption(best);
    best.cuts.add(
      CutPlacement(
        number: ++number,
        label: piece.label,
        origin: piece.origin,
        lengthMm: piece.lengthMm,
        startMicrometres: best.cursor,
        startAngleDegrees: piece.startAngleDegrees,
        endAngleDegrees: piece.endAngleDegrees,
      ),
    );
    best.cursor += used;
    best.remaining -= used;
  }

  for (final b in bins) {
    _groupByAngle(b, kerf);
  }

  final minKeep = saw.minReusableOffcutMm;
  var index = 0;
  final bars = <BarPlan>[
    for (final b in bins)
      if (b.cuts.isNotEmpty)
        (() {
          final remainderMm = b.remaining ~/ 1000;
          final kind = b.remaining == 0
              ? RemainderKind.none
              : (minKeep != null && remainderMm >= minKeep)
              ? RemainderKind.keptOffcut
              : RemainderKind.waste;
          final pieceUm = b.cuts.fold(0, (s, c) => s + c.lengthMm * 1000);
          final keptUm = kind == RemainderKind.keptOffcut
              ? remainderMm * 1000
              : 0;
          final wasteUm = b.lengthMm * 1000 - pieceUm - keptUm;
          return BarPlan(
            index: ++index,
            source: b.source,
            offcutId: b.offcutId,
            lengthMm: b.lengthMm,
            trimMm: b.trimMm,
            cuts: List.unmodifiable(b.cuts),
            remainderMicrometres: b.remaining,
            remainderKind: kind,
            highWaste: wasteUm * 100 > b.lengthMm * 1000 * wasteWarningPercent,
          );
        })(),
  ];

  // Lower bound on NEW bars: a bin holding k pieces needs at least
  // sum(len) + (k - 1) * kerf, so B bins need sum(len) + kerf * (n - B).
  // Offcuts can absorb at most (length + kerf) each.
  var demand = 0;
  for (final b in bins) {
    for (final c in b.cuts) {
      demand += c.lengthMm * 1000 + kerf;
    }
  }
  for (final o in usable) {
    demand -= o.lengthMm * 1000 + kerf;
  }
  final perBar = (setup.barLengthMm - saw.trimStartMm) * 1000 + kerf;
  final bound = demand <= 0 ? 0 : (demand + perBar - 1) ~/ perBar;

  return CuttingPlan(
    materialCode: code,
    colour: colour,
    barLengthMm: setup.barLengthMm,
    bars: List.unmodifiable(bars),
    unplaced: List.unmodifiable(unplaced),
    lowerBoundNewBars: bound,
  );
}

/// Plans every material/colour group in [requests]. Groups without a setup
/// are listed in the second value (material codes), never guessed.
(List<CuttingPlan>, List<String>) planAll(
  List<CutRequest> requests, {
  required Map<String, CuttingSetup> setups,
  List<StockOffcut> offcuts = const [],
  int wasteWarningPercent = 20,
}) {
  final groups = <(String, String), List<CutRequest>>{};
  for (final r in requests) {
    groups.putIfAbsent((r.materialCode, r.colour), () => []).add(r);
  }
  final keys = groups.keys.toList()
    ..sort((a, b) {
      final c = a.$1.compareTo(b.$1);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });
  final plans = <CuttingPlan>[];
  final missing = <String>[];
  for (final k in keys) {
    final setup = setups[k.$1];
    if (setup == null) {
      missing.add(k.$1);
      continue;
    }
    plans.add(
      planCutting(
        requests: groups[k]!,
        setup: setup,
        offcuts: offcuts,
        wasteWarningPercent: wasteWarningPercent,
      ),
    );
  }
  return (
    List<CuttingPlan>.unmodifiable(plans),
    List<String>.unmodifiable(missing),
  );
}

String _pieceLabel(CutPiece p) => switch ((p.role, p.axis)) {
  (PieceRole.frame, PieceAxis.horizontal) => 'حلق أفقي',
  (PieceRole.frame, PieceAxis.vertical) => 'حلق عمودي',
  (PieceRole.sash, PieceAxis.horizontal) => 'ضلفة أفقي',
  (PieceRole.sash, PieceAxis.vertical) => 'ضلفة عمودي',
  (PieceRole.mullion, PieceAxis.horizontal) => 'قاطع أفقي',
  (PieceRole.mullion, PieceAxis.vertical) => 'قاطع عمودي',
};

/// Cut requests for one design: PVC pieces by catalogue profile code (from
/// [materials]) and steel pieces by steel code. Roles without a resolved
/// profile are skipped (they are already in `materials.unresolved`).
List<CutRequest> cutRequestsFor(
  GridWindowCalculation calc,
  MaterialsCalculation materials, {
  String origin = '',
  String colour = '',
}) => [
  for (final line in materials.profiles)
    for (final p in calc.pieces.where((x) => x.role == line.role))
      CutRequest(
        materialCode: line.code,
        colour: colour,
        lengthMm: p.cutLengthMm,
        quantity: p.totalQuantity,
        label: _pieceLabel(p),
        origin: origin,
        startAngleDegrees: p.startAngleDegrees,
        endAngleDegrees: p.endAngleDegrees,
      ),
  for (final s in materials.steel)
    CutRequest(
      materialCode: s.steelCode,
      lengthMm: s.lengthMm,
      quantity: s.quantity,
      label: 'حديد ${s.profileCode}',
      origin: origin,
    ),
];
