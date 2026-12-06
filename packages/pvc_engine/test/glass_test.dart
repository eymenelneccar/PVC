import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// TEST-ONLY system values.
const _p = Provenance(source: 'test', evidence: EvidenceLevel.assumption);

SystemDefinition _def() => SystemDefinition(
  reference: const SystemReference(
    id: 'sys',
    companyName: 'A',
    systemName: 'S',
    version: '1',
    approval: FormulaApproval.experimental,
  ),
  supportedOpenings: {OpeningMode.hingedLeft, OpeningMode.fixed},
  frameCornerAngle: SourcedAngle(45, _p),
  sashCornerAngle: SourcedAngle(45, _p),
  mullionEndAngle: SourcedAngle(90, _p),
  sashDeductionAtFrame: SourcedMm(34, _p),
  sashDeductionAtMullion: SourcedMm(13, _p),
  mullionDeductionAtFrame: SourcedMm(39, _p),
  mullionDeductionAtMullion: SourcedMm(18, _p),
  sashGlassDeductionPerSide: SourcedMm(65, _p),
  fixedGlassDeductionAtFrame: SourcedMm(60, _p),
  fixedGlassDeductionAtMullion: SourcedMm(40, _p),
  weldAllowancePerWeldedEnd: SourcedMm(3, _p),
);

GridWindowCalculation _calc(int quantity) => calculateGridWindow(
  GridWindowDesign(
    widthMm: 1800,
    heightMm: 1500,
    quantity: quantity,
    system: _def().reference,
    columns: [
      GridColumn(
        widthMm: 600,
        rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedLeft)],
      ),
      GridColumn(
        widthMm: 600,
        rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedLeft)],
      ),
      GridColumn(
        widthMm: 600,
        rows: [GridRow(heightMm: 1500, opening: OpeningMode.fixed)],
      ),
    ],
  ),
  _def(),
);

GlassRequest _r(
  int w,
  int h,
  int q, {
  String spec = '4-16-4',
  String origin = '',
  String note = '',
  GlassLocation? location,
}) => GlassRequest(
  widthMm: w,
  heightMm: h,
  quantity: q,
  spec: spec,
  origin: origin,
  note: note,
  location: location,
);

void main() {
  test('groups by spec, merges sizes, largest pane first', () {
    final order = glassOrder([
      _r(500, 400, 2, origin: 'مطبخ'),
      _r(1000, 1200, 1, origin: 'صالون'),
      _r(500, 400, 3, origin: 'حمام', note: 'مصنفر'),
      _r(400, 500, 1, origin: 'حمام'),
      _r(700, 700, 1, spec: '6 سيكوريت'),
      _r(300, 300, 1, spec: ''),
    ]);
    expect(
      [for (final g in order.groups) g.spec],
      ['4-16-4', '6 سيكوريت', ''],
      reason: 'unspecified glass is listed last',
    );
    final main = order.groups.first;
    expect(
      [for (final l in main.lines) (l.widthMm, l.heightMm, l.quantity)],
      [(1000, 1200, 1), (500, 400, 5), (400, 500, 1)],
      reason: 'sizes are never rotated; equal area -> wider first',
    );
    final merged = main.lines[1];
    expect(merged.origins, ['حمام', 'مطبخ']);
    expect(merged.notes, ['مصنفر']);
    expect(merged.totalAreaMm2, 5 * 200000);
    expect(main.panes, 7);
    expect(main.totalAreaMm2, 1200000 + 1000000 + 200000);
    expect(order.panes, 9);
    expect(order.totalAreaMm2, 2400000 + 490000 + 90000);
    expect(order.hasUnspecified, isTrue);
    expect(order.chargeableAreaMm2, order.totalAreaMm2);
  });

  test('supplier minimum raises only small panes', () {
    final order = glassOrder([
      _r(1000, 1000, 1),
      _r(300, 300, 4),
    ], minimumChargeableAreaMm2: 250000);
    final lines = order.groups.single.lines;
    expect(lines[0].belowMinimum, isFalse);
    expect(lines[0].chargeableAreaMm2, 1000000);
    expect(lines[1].belowMinimum, isTrue);
    expect(lines[1].chargeableAreaMm2PerPane, 250000);
    expect(lines[1].chargeableAreaMm2, 1000000);
    expect(order.totalAreaMm2, 1000000 + 360000);
    expect(order.chargeableAreaMm2, 2000000);
    expect(order.minimumChargeableAreaMm2, 250000);
    expect(order.hasUnspecified, isFalse);
  });

  test('glass from calculated designs keeps location and quantity', () {
    final requests = [
      ...glassRequestsFor(_calc(2), origin: 'طلبية 1', spec: '4-16-4'),
      ...glassRequestsFor(_calc(1), origin: 'طلبية 2', spec: '4-16-4'),
    ];
    final order = glassOrder(requests);
    final group = order.groups.single;
    final fromCalc = _calc(3).glass;
    expect(group.panes, fromCalc.fold(0, (s, g) => s + g.totalQuantity));
    expect(group.totalAreaMm2, _calc(3).totalGlassAreaMm2);
    for (final line in group.lines) {
      expect(line.origins, ['طلبية 1', 'طلبية 2']);
    }
    expect(
      {for (final l in group.lines) ...l.locations},
      {GlassLocation.sash, GlassLocation.fixed},
    );
    // Sorted largest first.
    for (var i = 1; i < group.lines.length; i++) {
      expect(
        group.lines[i - 1].areaMm2PerPane,
        greaterThanOrEqualTo(group.lines[i].areaMm2PerPane),
      );
    }
  });

  test('empty order and validation', () {
    final empty = glassOrder(const []);
    expect(empty.groups, isEmpty);
    expect(empty.panes, 0);
    expect(empty.hasUnspecified, isFalse);
    expect(() => _r(0, 100, 1), throwsArgumentError);
    expect(() => _r(100, 100, 0), throwsArgumentError);
    expect(() => _r(10001, 100, 1), throwsArgumentError);
    expect(
      () => glassOrder([_r(100, 100, 1)], minimumChargeableAreaMm2: 0),
      throwsArgumentError,
    );
  });
}
