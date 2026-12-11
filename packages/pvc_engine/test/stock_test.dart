import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// TEST-ONLY quantities, bar lengths and conversions; nothing here is real
// workshop data.
const _p = Provenance(source: 'test', evidence: EvidenceLevel.assumption);
final _frame = StockKey('F-TEST', 'أبيض');
final _screws = StockKey('SCREW');

StockMovement _mv(
  String id,
  StockMovementKind kind,
  int qty, {
  StockKey? key,
  UsageUnit unit = UsageUnit.metre,
  String? reverses,
}) => StockMovement(
  id: id,
  kind: kind,
  key: key ?? _frame,
  unit: unit,
  quantity: qty,
  reversesId: reverses,
);

UnitConversion _bar(String code, String metres) => UnitConversion(
  materialCode: code,
  purchaseUnitAr: 'عمود',
  usageUnit: UsageUnit.metre,
  usagePerPurchase: Rational.parseDecimal(metres),
  provenance: _p,
);

void main() {
  group('movement', () {
    test('sign must match the kind', () {
      expect(
        () => _mv('a', StockMovementKind.receipt, -1),
        throwsArgumentError,
      );
      expect(
        () => _mv('a', StockMovementKind.consumption, 5),
        throwsArgumentError,
      );
      expect(
        () => _mv('a', StockMovementKind.adjustment, 0),
        throwsArgumentError,
      );
    });

    test('only a reversal references another movement', () {
      expect(
        () => _mv('a', StockMovementKind.receipt, 5, reverses: 'x'),
        throwsArgumentError,
      );
      expect(
        () => _mv('a', StockMovementKind.reversal, 5),
        throwsArgumentError,
      );
    });

    test('JSON round trip and strict refusal', () {
      final m = StockMovement(
        id: 'r1',
        kind: StockMovementKind.receipt,
        key: _frame,
        unit: UsageUnit.metre,
        quantity: 13000,
        reference: 'فاتورة 7',
        note: 'ملاحظة',
      );
      final back = StockMovement.fromJson(m.toJson());
      expect(back.toJson(), m.toJson());
      expect(back.key, _frame);

      final extra = {...m.toJson(), 'x': 1};
      expect(() => StockMovement.fromJson(extra), throwsFormatException);
      final badKind = {...m.toJson(), 'kind': 'theft'};
      expect(() => StockMovement.fromJson(badKind), throwsFormatException);
      final badSign = {...m.toJson(), 'quantity': -5};
      expect(() => StockMovement.fromJson(badSign), throwsFormatException);
      final badType = {...m.toJson(), 'quantity': '5'};
      expect(() => StockMovement.fromJson(badType), throwsFormatException);
    });
  });

  group('ledger', () {
    test('balance is the sum of movements, per key', () {
      final l = StockLedger([
        _mv('r1', StockMovementKind.receipt, 13000),
        _mv('c1', StockMovementKind.consumption, -6500),
        _mv(
          's1',
          StockMovementKind.receipt,
          500,
          key: _screws,
          unit: UsageUnit.piece,
        ),
      ]);
      expect(l.quantityOf(_frame), 6500);
      expect(l.quantityOf(_screws), 500);
      final b = l.balances();
      expect(b.map((x) => x.key), [_frame, _screws]);
      expect(b.first.usage, Rational.parseDecimal('6.5'));
      expect(l.historyOf(_frame).map((m) => m.id), ['r1', 'c1']);
    });

    test('duplicate id and unit change are refused', () {
      final l = StockLedger([_mv('r1', StockMovementKind.receipt, 1000)]);
      expect(
        () => l.append(_mv('r1', StockMovementKind.receipt, 1000)),
        throwsA(isA<StockException>()),
      );
      expect(
        () => l.append(
          _mv('r2', StockMovementKind.receipt, 3, unit: UsageUnit.piece),
        ),
        throwsA(isA<StockException>()),
      );
      expect(l.movements, hasLength(1));
    });

    test('reversal cancels exactly once; reversing a reversal is refused', () {
      final l = StockLedger([
        _mv('r1', StockMovementKind.receipt, 13000),
        _mv('c1', StockMovementKind.consumption, -6500),
      ]);
      l.append(l.reversalOf('c1', newId: 'x1', note: 'تعديل بعد القص'));
      expect(l.quantityOf(_frame), 13000);
      expect(l.isReversed('c1'), isTrue);
      expect(
        () => l.append(l.reversalOf('c1', newId: 'x2')),
        throwsA(isA<StockException>()),
      );
      expect(
        () => l.append(l.reversalOf('x1', newId: 'x3')),
        throwsA(isA<StockException>()),
      );
      expect(
        () => l.append(
          _mv('x4', StockMovementKind.reversal, 100, reverses: 'r1'),
        ),
        throwsA(isA<StockException>()),
        reason: 'a partial reversal is refused',
      );
      expect(
        () => l.append(
          _mv('x5', StockMovementKind.reversal, -1, reverses: 'nope'),
        ),
        throwsA(isA<StockException>()),
      );
      expect(l.quantityOf(_frame), 13000);
    });

    test('stocktake gives the difference, or nothing when it matches', () {
      final l = StockLedger([_mv('r1', StockMovementKind.receipt, 13000)]);
      final adj = l.stocktake(
        id: 't1',
        key: _frame,
        unit: UsageUnit.metre,
        counted: 12400,
        reference: 'جرد 1',
      )!;
      expect(adj.kind, StockMovementKind.adjustment);
      expect(adj.quantity, -600);
      l.append(adj);
      expect(l.quantityOf(_frame), 12400);
      expect(
        l.stocktake(
          id: 't2',
          key: _frame,
          unit: UsageUnit.metre,
          counted: 12400,
        ),
        isNull,
      );
    });
  });

  group('receipt from purchase units', () {
    test('bars become exact millimetres', () {
      final m = receiptFromPurchase(
        id: 'r1',
        key: _frame,
        conversion: _bar('F-TEST', '6.5'),
        purchaseCount: 20,
        reference: 'فاتورة 7',
      );
      expect(m.quantity, 130000);
      expect(m.unit, UsageUnit.metre);
    });

    test('a conversion for another material is refused', () {
      expect(
        () => receiptFromPurchase(
          id: 'r1',
          key: _frame,
          conversion: _bar('OTHER', '6'),
          purchaseCount: 1,
        ),
        throwsA(isA<StockException>()),
      );
    });

    test('a non-whole base quantity is refused, not rounded', () {
      expect(
        () => receiptFromPurchase(
          id: 'r1',
          key: _frame,
          conversion: _bar('F-TEST', '6.0005'),
          purchaseCount: 1,
        ),
        throwsA(isA<StockException>()),
      );
    });
  });

  group('consumption from cutting plans', () {
    final setup = CuttingSetup(
      barLengthMm: 6000,
      saw: SawSettings(
        id: 'saw',
        nameAr: 'منشار اختبار',
        material: CutMaterial.pvcProfile,
        kerfMicrometres: 3000,
        minReusableOffcutMm: 500,
        allowedAngles: {45, 90},
        provenance: _p,
      ),
    );
    CutRequest req(int len, int qty) => CutRequest(
      materialCode: 'F-TEST',
      colour: 'أبيض',
      lengthMm: len,
      quantity: qty,
      label: 'حلق',
    );

    test('new bars are deducted; offcuts are reported, not deducted', () {
      final plan = planCutting(
        requests: [req(2000, 4), req(1500, 1)],
        setup: setup,
        offcuts: [
          StockOffcut(
            id: 'off-1',
            materialCode: 'F-TEST',
            colour: 'أبيض',
            lengthMm: 1600,
          ),
        ],
      );
      final c = consumptionFromPlans(
        plans: [plan],
        idPrefix: 'job7',
        reference: 'طلبية 7',
      );
      expect(c.usedOffcutIds, ['off-1']);
      expect(c.movements, hasLength(1));
      final m = c.movements.single;
      expect(m.id, 'job7-1');
      expect(m.kind, StockMovementKind.consumption);
      expect(m.key, _frame);
      expect(m.quantity, -plan.newBars * 6000);
      expect(c.keptOffcuts.map((o) => o.lengthMm), plan.keptOffcutsMm);
      final l = StockLedger([
        _mv('r1', StockMovementKind.receipt, 30000),
        ...c.movements,
      ]);
      expect(l.quantityOf(_frame), 30000 - plan.newBars * 6000);
    });

    test('a plan with unplaced pieces is refused', () {
      final plan = planCutting(requests: [req(7000, 1)], setup: setup);
      expect(plan.unplaced, isNotEmpty);
      expect(
        () => consumptionFromPlans(plans: [plan], idPrefix: 'j', reference: ''),
        throwsA(isA<StockException>()),
      );
    });
  });

  group('alerts', () {
    test(
      'negative balance, below minimum and short, with purchase suggestion',
      () {
        final l = StockLedger([
          _mv('r1', StockMovementKind.receipt, 13000),
          _mv(
            's1',
            StockMovementKind.consumption,
            -40,
            key: _screws,
            unit: UsageUnit.piece,
          ),
        ]);
        final alerts = stockAlerts(
          l,
          minimums: [StockMinimum(_frame, UsageUnit.metre, 20000)],
          requirements: {_frame: 30000},
          conversions: {'F-TEST': _bar('F-TEST', '6.5')},
        );
        expect(alerts.map((a) => (a.key, a.kind)), [
          (_frame, StockAlertKind.belowMinimum),
          (_frame, StockAlertKind.short),
          (_screws, StockAlertKind.negative),
        ]);
        final below = alerts[0];
        expect(below.deficit, 7000);
        expect(
          below.suggestedPurchase!.count,
          2,
          reason: '7 m → 2 bars of 6.5 m',
        );
        expect(alerts[1].deficit, 17000);
        expect(alerts[1].suggestedPurchase!.count, 3);
        expect(alerts[2].deficit, 0);
        expect(alerts[2].suggestedPurchase, isNull);
        expect(alerts[2].messageAr, contains('رصيد سالب'));
      },
    );

    test('without a conversion the deficit is stated, not guessed', () {
      final l = StockLedger([
        _mv(
          's1',
          StockMovementKind.receipt,
          10,
          key: _screws,
          unit: UsageUnit.piece,
        ),
      ]);
      final a = stockAlerts(
        l,
        minimums: [StockMinimum(_screws, UsageUnit.piece, 100)],
      ).single;
      expect(a.deficit, 90);
      expect(a.suggestedPurchase, isNull);
      expect(a.messageAr, contains('لا تحويل معروف'));
    });

    test('an item with only a minimum (never received) is alerted', () {
      final a = stockAlerts(
        StockLedger(),
        minimums: [StockMinimum(_screws, UsageUnit.piece, 50)],
      ).single;
      expect(a.kind, StockAlertKind.belowMinimum);
      expect(a.deficit, 50);
    });

    test('a minimum in the wrong unit is refused', () {
      final l = StockLedger([_mv('r1', StockMovementKind.receipt, 1000)]);
      expect(
        () => stockAlerts(
          l,
          minimums: [StockMinimum(_frame, UsageUnit.piece, 1)],
        ),
        throwsA(isA<StockException>()),
      );
    });

    test('no alerts when stock is sufficient', () {
      final l = StockLedger([_mv('r1', StockMovementKind.receipt, 30000)]);
      expect(
        stockAlerts(
          l,
          minimums: [StockMinimum(_frame, UsageUnit.metre, 20000)],
          requirements: {_frame: 30000},
        ),
        isEmpty,
      );
    });
  });
}
