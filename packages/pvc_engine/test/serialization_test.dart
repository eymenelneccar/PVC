import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

GridWindowDesign _design() => GridWindowDesign(
  widthMm: 1700,
  heightMm: 1450,
  quantity: 2,
  system: experimentalAtlantik750.reference,
  columns: [
    GridColumn(
      widthMm: 300,
      rows: [GridRow(heightMm: 1450, opening: OpeningMode.hingedLeft)],
    ),
    GridColumn(
      widthMm: 1100,
      rows: [
        GridRow(heightMm: 450, opening: OpeningMode.tilt),
        GridRow(heightMm: 1000, opening: OpeningMode.hingedRight),
      ],
    ),
    GridColumn(
      widthMm: 300,
      rows: [GridRow(heightMm: 1450, opening: OpeningMode.hingedRight)],
    ),
  ],
);

/// Encodes, decodes and re-encodes; returns both encodings.
(String, String) _twice(Json Function() encode, Json Function(Json) roundTrip) {
  final first = jsonEncode(encode());
  final decoded = jsonDecode(first) as Map<String, Object?>;
  return (first, jsonEncode(roundTrip(decoded)));
}

void main() {
  test(
    'old algorithm preserves valid historical difference, current rejects it',
    () {
      final j = DesignSnapshot.calculate(
        _design(),
        experimentalAtlantik750,
      ).toJson();
      final pieces = (j['result'] as Map)['pieces'] as List;
      final piece = pieces.first as Map;
      piece['cutLengthMm'] = (piece['cutLengthMm'] as int) + 1;
      expect(() => DesignSnapshot.fromJson(j), throwsFormatException);
      j['algorithmVersion'] = 0;
      expect(DesignSnapshot.fromJson(j).algorithmVersion, 0);
      piece['cutLengthMm'] = -1;
      expect(() => DesignSnapshot.fromJson(j), throwsFormatException);
    },
  );
  test('legacy missing algorithm version loads; mismatched result refuses', () {
    final j = DesignSnapshot.calculate(
      _design(),
      experimentalAtlantik750,
    ).toJson()..remove('algorithmVersion');
    expect(DesignSnapshot.fromJson(j).algorithmVersion, 0);
    (j['result'] as Map)['measuredWidthMm'] = 9999;
    expect(() => DesignSnapshot.fromJson(j), throwsFormatException);
  });

  final system = experimentalAtlantik750;

  group('round trips are byte-identical', () {
    test('system definition (formula snapshot)', () {
      final (a, b) = _twice(
        () => systemDefinitionToJson(system),
        (j) => systemDefinitionToJson(systemDefinitionFromJson(j)),
      );
      expect(b, a);
      expect(a, contains('"contract":$engineContractVersion'));
      expect(a, contains('"evidence":"assumption"'));
    });

    test('grid design', () {
      final (a, b) = _twice(
        () => gridDesignToJson(_design()),
        (j) => gridDesignToJson(gridDesignFromJson(j)),
      );
      expect(b, a);
    });

    test('calculation result', () {
      final calc = calculateGridWindow(_design(), system);
      final (a, b) = _twice(
        () => gridCalculationToJson(calc),
        (j) => gridCalculationToJson(gridCalculationFromJson(j)),
      );
      expect(b, a);
      expect(a, contains('"sashWidthMm":1074'));
    });

    test('snapshot with and without result', () {
      final full = DesignSnapshot.calculate(_design(), system);
      final (a, b) = _twice(
        full.toJson,
        (j) => DesignSnapshot.fromJson(j).toJson(),
      );
      expect(b, a);
      final bare = DesignSnapshot(design: _design(), system: system);
      final (c, d) = _twice(
        bare.toJson,
        (j) => DesignSnapshot.fromJson(j).toJson(),
      );
      expect(d, c);
      expect(c, contains('"result":null'));
    });

    test('encoding is deterministic', () {
      String enc() =>
          jsonEncode(DesignSnapshot.calculate(_design(), system).toJson());
      expect(enc(), enc());
    });
  });

  test('restored snapshot recalculates to the stored result', () {
    final stored =
        jsonDecode(
              jsonEncode(DesignSnapshot.calculate(_design(), system).toJson()),
            )
            as Map<String, Object?>;
    final restored = DesignSnapshot.fromJson(stored);
    final again = calculateGridWindow(restored.design, restored.system);
    expect(
      jsonEncode(gridCalculationToJson(again)),
      jsonEncode(gridCalculationToJson(restored.result!)),
    );
  });

  group('strict decoding', () {
    Json snapshot() =>
        jsonDecode(
              jsonEncode(DesignSnapshot.calculate(_design(), system).toJson()),
            )
            as Map<String, Object?>;

    Matcher bad() => throwsA(isA<FormatException>());

    test('unknown contract version', () {
      final j = snapshot()..['contract'] = engineContractVersion + 1;
      expect(() => DesignSnapshot.fromJson(j), bad());
    });

    test('wrong document type', () {
      expect(
        () => gridDesignFromJson(snapshot()),
        bad(),
        reason: 'a snapshot is not a design',
      );
    });

    test('missing field and wrong type', () {
      final j = snapshot();
      (j['design']! as Map<String, Object?>).remove('widthMm');
      expect(() => DesignSnapshot.fromJson(j), bad());
      final k = snapshot();
      (k['design']! as Map<String, Object?>)['heightMm'] = '1450';
      expect(() => DesignSnapshot.fromJson(k), bad());
    });

    test('unknown enum name', () {
      final j = snapshot();
      final design = j['design']! as Map<String, Object?>;
      final col = (design['columns']! as List<Object?>).first! as Map;
      ((col['rows']! as List<Object?>).first! as Map)['opening'] = 'sliding';
      expect(() => DesignSnapshot.fromJson(j), bad());
    });

    test('invalid geometry is rejected, not repaired', () {
      final j = snapshot();
      (j['design']! as Map<String, Object?>)['widthMm'] = 1699;
      expect(() => DesignSnapshot.fromJson(j), bad());
    });

    test('approved system with unverified formulas cannot be smuggled in', () {
      final j = snapshot();
      final ref = (j['system']! as Map)['reference']! as Map;
      ref['approval'] = 'approved';
      final dref = (j['design']! as Map)['system']! as Map;
      dref['approval'] = 'approved';
      expect(() => DesignSnapshot.fromJson(j), bad());
    });

    test('design and system snapshot must match', () {
      final j = snapshot();
      ((j['design']! as Map)['system']! as Map)['version'] = '9.9';
      expect(() => DesignSnapshot.fromJson(j), bad());
    });
  });
}
