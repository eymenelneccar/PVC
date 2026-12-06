import 'dart:math';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// TEST-ONLY saw and bar values.
const _p = Provenance(source: 'test', evidence: EvidenceLevel.assumption);

SawSettings _saw({int? minOffcut = 300, int kerf = 3200, int trim = 10}) =>
    SawSettings(
      id: 'saw',
      nameAr: 'منشار اختبار',
      material: CutMaterial.pvcProfile,
      kerfMicrometres: kerf,
      trimStartMm: trim,
      minReusableOffcutMm: minOffcut,
      allowedAngles: {45, 90},
      provenance: _p,
    );

CuttingSetup _setup({int bar = 6500, int? minOffcut = 300, int kerf = 3200}) =>
    CuttingSetup(
      barLengthMm: bar,
      saw: _saw(minOffcut: minOffcut, kerf: kerf),
    );

CutRequest _req(
  int length,
  int qty, {
  String label = 'قطعة',
  String origin = '',
}) => CutRequest(
  materialCode: 'F-TEST',
  lengthMm: length,
  quantity: qty,
  label: label,
  origin: origin,
);

/// Checks the physical invariants of a plan and returns placed lengths.
List<int> _assertValid(CuttingPlan plan, CuttingSetup setup) {
  final kerf = setup.saw.kerfMicrometres;
  final numbers = <int>{};
  final lengths = <int>[];
  for (final bar in plan.bars) {
    final usable = (bar.lengthMm - bar.trimMm) * 1000;
    var cursor = 0;
    for (final (i, c) in bar.cuts.indexed) {
      expect(c.startMicrometres, cursor, reason: 'pieces are contiguous');
      expect(numbers.add(c.number), isTrue, reason: 'numbers unique');
      lengths.add(c.lengthMm);
      final end = c.startMicrometres + c.lengthMm * 1000;
      expect(end, lessThanOrEqualTo(usable), reason: 'bar not overfilled');
      final last = i == bar.cuts.length - 1;
      final rest = usable - end;
      cursor = end + (last && rest < kerf ? rest : kerf);
    }
    expect(bar.remainderMicrometres, usable - cursor);
    expect(bar.remainderMicrometres, greaterThanOrEqualTo(0));
  }
  expect(numbers, {for (var i = 1; i <= numbers.length; i++) i});
  expect(plan.newBars, greaterThanOrEqualTo(plan.lowerBoundNewBars));
  return lengths;
}

void main() {
  group('single material', () {
    test('four frame pieces in one bar, remainder kept as offcut', () {
      final setup = _setup();
      final plan = planCutting(requests: [_req(1506, 4)], setup: setup);
      _assertValid(plan, setup);
      expect(plan.newBars, 1);
      final bar = plan.bars.single;
      // 6490 usable - 4 x (1506 + 3.2) = 453.2 mm
      expect(bar.remainderMicrometres, 453200);
      expect(bar.remainderKind, RemainderKind.keptOffcut);
      expect(plan.keptOffcutsMm, [453]);
      // Waste = trim 10 + kerf 12.8 + the 0.2 mm below the kept 453.
      expect(plan.wasteMicrometres, 10000 + 12800 + 200);
      expect(plan.provablyMinimal, isTrue);
      expect(bar.highWaste, isFalse);
    });

    test('a piece ending exactly at the bar end needs no trailing kerf', () {
      final plan = planCutting(requests: [_req(6490, 1)], setup: _setup());
      expect(plan.bars.single.remainderKind, RemainderKind.none);
      expect(plan.unplaced, isEmpty);
    });

    test('pieces longer than any bar are listed, not forced', () {
      final plan = planCutting(
        requests: [_req(7000, 1), _req(1000, 2)],
        setup: _setup(),
      );
      expect(plan.unplaced.single.lengthMm, 7000);
      expect(plan.pieceCount, 2);
    });

    test('mixed lengths: every piece exactly once, deterministic order', () {
      final reqs = [
        _req(1506, 6, label: 'حلق'),
        _req(1432, 8, label: 'ضلفة عمودي'),
        _req(709, 8, label: 'ضلفة أفقي'),
        _req(1422, 2, label: 'قاطع'),
        _req(2400, 3, label: 'باب'),
      ];
      final setup = _setup();
      final plan = planCutting(requests: reqs, setup: setup);
      final placed = _assertValid(plan, setup)..sort();
      final expected = [
        for (final r in reqs)
          for (var i = 0; i < r.quantity; i++) r.lengthMm,
      ]..sort();
      expect(placed, expected);

      String fingerprint(CuttingPlan p) => [
        for (final b in p.bars)
          '${b.source.name}:${b.cuts.map((c) => '${c.number}/${c.lengthMm}').join(',')}',
      ].join('|');
      final again = planCutting(requests: reqs.reversed.toList(), setup: setup);
      expect(fingerprint(again), fingerprint(plan));
      expect(plan.efficiency, greaterThan(0.9));
    });

    test('lower bound accounts for kerf between pieces', () {
      // 3 x 2163 = 6489 fits 6490 only without kerf; with 3.2 mm kerf it
      // cannot (needs 6495.4), so two bars are genuinely required.
      final plan = planCutting(requests: [_req(2163, 3)], setup: _setup());
      expect(plan.newBars, 2);
      expect(plan.lowerBoundNewBars, 2);
      expect(plan.provablyMinimal, isTrue);
      // With a zero-kerf saw they fit one bar.
      final noKerf = planCutting(
        requests: [_req(2163, 3)],
        setup: _setup(kerf: 0),
      );
      expect(noKerf.newBars, 1);
    });

    test('large waste is flagged when the remainder is not kept', () {
      final plan = planCutting(
        requests: [_req(3000, 1)],
        setup: _setup(minOffcut: null),
      );
      final bar = plan.bars.single;
      expect(bar.remainderKind, RemainderKind.waste);
      expect(bar.highWaste, isTrue);
    });
  });

  group('offcuts from stock (#72)', () {
    test('offcuts are used before new bars, best fit first', () {
      final setup = _setup();
      final plan = planCutting(
        requests: [_req(1506, 5)],
        setup: setup,
        offcuts: [
          StockOffcut(id: 'off-A', materialCode: 'F-TEST', lengthMm: 1600),
          StockOffcut(id: 'off-B', materialCode: 'F-TEST', lengthMm: 900),
          StockOffcut(id: 'other', materialCode: 'S-TEST', lengthMm: 6000),
          StockOffcut(
            id: 'white',
            materialCode: 'F-TEST',
            colour: 'أبيض',
            lengthMm: 6000,
          ),
        ],
      );
      _assertValid(plan, setup);
      final fromOffcut = plan.bars
          .where((b) => b.source == BarSource.offcut)
          .toList();
      expect(fromOffcut.map((b) => b.offcutId), ['off-A']);
      expect(fromOffcut.single.cuts.length, 1);
      // 4 remaining pieces fit one new bar.
      expect(plan.newBars, 1);
      expect(plan.offcutsUsed, 1);
      expect(plan.lowerBoundNewBars, 1);
    });
  });

  group('several materials, colours and orders (#64, #75)', () {
    test('groups by material and colour; missing setups are reported', () {
      final (plans, missing) = planAll(
        [
          _req(1506, 2),
          CutRequest(
            materialCode: 'F-TEST',
            colour: 'بني',
            lengthMm: 1506,
            quantity: 2,
            label: 'حلق',
          ),
          CutRequest(
            materialCode: 'ST-TEST',
            lengthMm: 1460,
            quantity: 4,
            label: 'حديد',
          ),
        ],
        setups: {'F-TEST': _setup()},
      );
      expect(plans.map((p) => (p.materialCode, p.colour)), [
        ('F-TEST', ''),
        ('F-TEST', 'بني'),
      ]);
      expect(missing, ['ST-TEST']);
    });

    test('a plan refuses mixed materials', () {
      expect(
        () => planCutting(
          requests: [
            _req(1000, 1),
            CutRequest(
              materialCode: 'X',
              lengthMm: 1000,
              quantity: 1,
              label: 'x',
            ),
          ],
          setup: _setup(),
        ),
        throwsArgumentError,
      );
    });

    test('requests from two designs keep their origin', () {
      SystemDefinition def() => SystemDefinition(
        reference: const SystemReference(
          id: 'sys',
          companyName: 'A',
          systemName: 'S',
          version: '1',
          approval: FormulaApproval.experimental,
        ),
        supportedOpenings: {OpeningMode.hingedLeft},
        frameCornerAngle: SourcedAngle(45, _p),
        sashCornerAngle: SourcedAngle(45, _p),
        mullionEndAngle: SourcedAngle(90, _p),
        sashDeductionAtFrame: SourcedMm(34, _p),
        sashDeductionAtMullion: SourcedMm(13, _p),
        mullionDeductionAtFrame: SourcedMm(39, _p),
        mullionDeductionAtMullion: SourcedMm(18, _p),
        sashGlassDeductionPerSide: SourcedMm(65, _p),
        fixedGlassDeductionAtFrame: null,
        weldAllowancePerWeldedEnd: SourcedMm(3, _p),
      );
      GridWindowCalculation calc(int w, int h) => calculateGridWindow(
        GridWindowDesign(
          widthMm: w,
          heightMm: h,
          quantity: 1,
          system: def().reference,
          columns: [
            GridColumn(
              widthMm: w,
              rows: [GridRow(heightMm: h, opening: OpeningMode.hingedLeft)],
            ),
          ],
        ),
        def(),
      );
      const profiles = [
        MaterialProfile(
          id: 'pF',
          code: 'F-TEST',
          name: 'حلق',
          role: PieceRole.frame,
          stockLengthMm: 6500,
        ),
        MaterialProfile(
          id: 'pS',
          code: 'S-TEST',
          name: 'ضلفة',
          role: PieceRole.sash,
          stockLengthMm: 6500,
        ),
      ];
      final a = calc(1200, 1500);
      final b = calc(600, 600);
      final requests = [
        ...cutRequestsFor(
          a,
          calculateMaterials(a, profiles: profiles),
          origin: 'مطبخ',
        ),
        ...cutRequestsFor(
          b,
          calculateMaterials(b, profiles: profiles),
          origin: 'حمام',
        ),
      ];
      final (plans, missing) = planAll(
        requests,
        setups: {'F-TEST': _setup(), 'S-TEST': _setup()},
      );
      expect(missing, isEmpty);
      final frame = plans.firstWhere((p) => p.materialCode == 'F-TEST');
      expect(frame.pieceCount, 8);
      final origins = {
        for (final bar in frame.bars)
          for (final c in bar.cuts) c.origin,
      };
      expect(origins, {'مطبخ', 'حمام'});
      // 1206, 1506 (x2 each) and 606 (x4) = 7848 mm + kerf -> 2 bars.
      expect(frame.newBars, 2);
      expect(frame.provablyMinimal, isTrue);
      // D6: angles from the calculation reach every placement.
      for (final bar in frame.bars) {
        for (final c in bar.cuts) {
          expect(c.angleSetting, (45, 45));
        }
      }
      expect(frame.angleSettings, 1);
    });
  });

  group('saw angles (D6)', () {
    CutRequest angled(int length, int? a, int? b) => CutRequest(
      materialCode: 'F-TEST',
      lengthMm: length,
      quantity: 1,
      label: 'قطعة $length',
      startAngleDegrees: a,
      endAngleDegrees: b,
    );

    test('pieces with the same angles are cut together inside a bar', () {
      final setup = _setup();
      final plan = planCutting(
        requests: [
          angled(2000, 45, 45),
          angled(1500, 90, 90),
          angled(1000, 45, 45),
          angled(800, 90, 90),
        ],
        setup: setup,
      );
      _assertValid(plan, setup);
      final bar = plan.bars.single;
      expect([for (final c in bar.cuts) c.lengthMm], [2000, 1000, 1500, 800]);
      expect(bar.angleSettings, 2, reason: 'longest-first alone needs 4');
      // Same pieces without angles: identical remainder.
      final plain = planCutting(
        requests: [_req(2000, 1), _req(1500, 1), _req(1000, 1), _req(800, 1)],
        setup: setup,
      );
      expect(bar.remainderMicrometres, plain.bars.single.remainderMicrometres);
      // Piece numbers are kept (they are printed on the bar drawing).
      expect([for (final c in bar.cuts) c.number], [1, 3, 2, 4]);
    });

    test(
      'a piece that ends at the bar end can move without changing waste',
      () {
        final setup = _setup();
        // 6490 usable: 3000 + 2000 + 1483 + 2 kerf leaves 0.6 mm (< kerf).
        final plan = planCutting(
          requests: [
            angled(3000, 45, 45),
            angled(2000, 90, 90),
            angled(1483, 45, 45),
          ],
          setup: setup,
        );
        _assertValid(plan, setup);
        final bar = plan.bars.single;
        expect([for (final c in bar.cuts) c.lengthMm], [3000, 1483, 2000]);
        expect(bar.remainderMicrometres, 0);
        expect(bar.remainderKind, RemainderKind.none);
      },
    );

    test('unknown angles are a separate setting, never taken as 90', () {
      final setup = _setup();
      final plan = planCutting(
        requests: [
          angled(2000, 90, 90),
          angled(1500, null, null),
          angled(1000, 90, 90),
        ],
        setup: setup,
      );
      _assertValid(plan, setup);
      final cuts = plan.bars.single.cuts;
      expect(
        [for (final c in cuts) c.angleSetting],
        [(90, 90), (90, 90), (null, null)],
      );
      expect(plan.angleSettings, 2);
    });

    test('angles are exact pairs: 45/90 is not 90/45', () {
      expect(
        angleSettingsFor([
          const CutPlacement(
            number: 1,
            label: 'a',
            origin: '',
            lengthMm: 10,
            startMicrometres: 0,
            startAngleDegrees: 45,
            endAngleDegrees: 90,
          ),
          const CutPlacement(
            number: 2,
            label: 'b',
            origin: '',
            lengthMm: 10,
            startMicrometres: 13200,
            startAngleDegrees: 90,
            endAngleDegrees: 45,
          ),
        ]),
        2,
      );
      expect(angleSettingsFor(const []), 0);
    });

    test('plans without angles are unchanged', () {
      final setup = _setup();
      final plan = planCutting(requests: [_req(1506, 4)], setup: setup);
      expect(plan.angleSettings, 1);
      expect(plan.bars.single.cuts[1].startMicrometres, 1509200);
    });

    test('angle validation', () {
      expect(() => angled(100, 0, 90), throwsArgumentError);
      expect(() => angled(100, 45, 181), throwsArgumentError);
    });
  });

  test('request validation', () {
    expect(() => _req(0, 1), throwsArgumentError);
    expect(() => _req(100, 0), throwsArgumentError);
    expect(
      () => StockOffcut(id: '', materialCode: 'F', lengthMm: 100),
      throwsArgumentError,
    );
  });

  test('200 seeded random cases keep every invariant', () {
    final rng = Random(20261205);
    for (var round = 0; round < 200; round++) {
      final setup = _setup(
        bar: 3000 + rng.nextInt(4000),
        minOffcut: rng.nextBool() ? 200 + rng.nextInt(400) : null,
        kerf: rng.nextInt(5000),
      );
      final reqs = [
        for (var i = 0; i < 1 + rng.nextInt(8); i++)
          _req(100 + rng.nextInt(3200), 1 + rng.nextInt(6), label: 'r$i'),
      ];
      final offcuts = [
        for (var i = 0; i < rng.nextInt(3); i++)
          StockOffcut(
            id: 'o$i',
            materialCode: 'F-TEST',
            lengthMm: 300 + rng.nextInt(2500),
          ),
      ];
      final plan = planCutting(requests: reqs, setup: setup, offcuts: offcuts);
      final placed = _assertValid(plan, setup);
      final total = reqs.fold(0, (s, r) => s + r.quantity);
      expect(
        placed.length + plan.unplaced.length,
        total,
        reason: 'round $round',
      );
      expect(plan.offcutsUsed, lessThanOrEqualTo(offcuts.length));
    }
  });
}
