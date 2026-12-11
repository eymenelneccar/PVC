import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

import '../bin/golden.dart' as cli;

Map<String, Object?> _piece(
  String role,
  int length,
  int quantity, {
  int start = 90,
  int end = 90,
}) => {
  'role': role,
  'lengthMm': length,
  'startAngle': start,
  'endAngle': end,
  'quantity': quantity,
};

Map<String, Object?> _header(String product, String id, String version) => {
  'format': 'pvc-diamond-golden-case',
  'formatVersion': 1,
  'id': 'test.$product',
  'product': product,
  'system': {'id': id, 'version': version},
  'source': {'kind': 'referenceDocument', 'name': 'unit test'},
  'evidence': 'experimental',
};

/// Integrated 1270 × 1305 on the experimental 195 shutter (hand-computed).
Map<String, Object?> _shutter() => {
  ..._header('rollerShutter', 'shutter-195-experimental', '0.1.0-pdf'),
  'design': {
    'widthMm': 1270,
    'heightMm': 1305,
    'kind': 'integrated',
    'operationSide': 'right',
  },
  'expectedPieces': [
    _piece('guideRail', 1110, 2),
    _piece('boxProfile', 1250, 1),
    _piece('axle', 1200, 1),
    _piece('slat', 1200, 31),
    _piece('bottomSlat', 1200, 1),
  ],
  'expectedGlass': <Object?>[],
  'expectedWindowHeightMm': 1110,
};

/// Perge two sashes 1500 × 1200 (hand-computed: 744 × 1106).
Map<String, Object?> _sliding() => {
  ..._header('sliding', 'perge-sliding-experimental', '0.1.0-pdf'),
  'design': {'widthMm': 1500, 'heightMm': 1200, 'sashCount': 2},
  'expectedPieces': [
    _piece('frame', 1500, 2, start: 45, end: 45),
    _piece('frame', 1200, 2, start: 45, end: 45),
    _piece('sash', 744, 4, start: 45, end: 45),
    _piece('sash', 1106, 4, start: 45, end: 45),
  ],
  'expectedGlass': <Object?>[],
};

// TEST-ONLY door system: every value is invented for the test.
const _t = Provenance(source: 'test', evidence: EvidenceLevel.assumption);
final _doorSystem = DoorSystemDefinition(
  reference: const SystemReference(
    id: 'door-test',
    companyName: 'Test',
    systemName: 'Door',
    version: '1',
    approval: FormulaApproval.experimental,
  ),
  leafRules: [DoorLeafRule(1, SourcedMm(70, _t))],
  bottomRules: [
    DoorBottomRule(
      bottom: DoorBottom.threshold,
      leafBottomDeduction: SourcedMm(20, _t),
      frameVerticalDeduction: SourcedMm(25, _t),
      bottomJointAngle: SourcedAngle(90, _t),
      thresholdEndDeduction: SourcedMm(58, _t),
    ),
  ],
  leafTopDeduction: SourcedMm(35, _t),
  frameCornerAngle: SourcedAngle(45, _t),
  leafCornerAngle: SourcedAngle(45, _t),
  weldAllowancePerWeldedEnd: SourcedMm(3, _t),
  widthRounding: (MillimetrePolicy.exact, _t),
  leafTransomEndDeduction: SourcedMm(40, _t),
  fillEdgeDeduction: SourcedMm(60, _t),
  fillTransomDeduction: SourcedMm(30, _t),
);

DoorSystemDefinition? _doors(String id, String version) =>
    id == 'door-test' && version == '1' ? _doorSystem : null;

/// One-leaf door 1000 × 2200 with threshold, transom at 900 mm from the
/// leaf bottom, panel below and glass above. Hand-computed from the test
/// values: leaf 930 × 2145 (+3 weld per mitred end), frame vertical 2175,
/// threshold 1000 − 2 × 58 = 884, transom 930 − 2 × 40 = 850, fills 810 wide,
/// panel 900 − 60 − 30 = 810, glass 2145 − 900 − 60 − 30 = 1155.
Map<String, Object?> _door() => {
  ..._header('door', 'door-test', '1'),
  'design': {
    'widthMm': 1000,
    'heightMm': 2200,
    'leafCount': 1,
    'bottom': 'threshold',
    'use': 'entrance',
    'hinge': 'left',
    'upperFill': 'glass',
    'transomFromLeafBottomMm': 900,
    'lowerFill': 'panel',
  },
  'expectedPieces': [
    _piece('frame', 1006, 1, start: 45, end: 45),
    _piece('frame', 2178, 2, start: 45, end: 90),
    _piece('sash', 936, 2, start: 45, end: 45),
    _piece('sash', 2151, 2, start: 45, end: 45),
    _piece('mullion', 850, 1),
    _piece('threshold', 884, 1),
  ],
  'expectedGlass': [
    {'widthMm': 810, 'heightMm': 1155, 'quantity': 1},
  ],
  'expectedPanels': [
    {'widthMm': 810, 'heightMm': 810, 'quantity': 1},
  ],
};

GoldenCase _load(
  Map<String, Object?> Function() base, [
  void Function(Map<String, dynamic> j)? edit,
]) {
  final j = jsonDecode(jsonEncode(base())) as Map<String, dynamic>;
  edit?.call(j);
  return parseGoldenCase(jsonEncode(j));
}

Map<String, dynamic> _design(Map<String, dynamic> j) =>
    j['design'] as Map<String, dynamic>;

Map<String, dynamic> _pieceAt(Map<String, dynamic> j, int i) =>
    (j['expectedPieces'] as List<dynamic>)[i] as Map<String, dynamic>;

Matcher _rejects(String field) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'message',
    allOf(contains('حالة ذهبية غير صالحة'), contains(field)),
  ),
);

void main() {
  group('roller shutter cases', () {
    test('load, round-trip and match the engine', () {
      final c = _load(_shutter);
      expect(c.product, GoldenProduct.rollerShutter);
      expect(c.shutter!.kind, ShutterKind.integrated);
      expect(c.shutter!.operationSide, ShutterOperationSide.right);
      expect(c.columns, isEmpty);
      expect(c.expectedWindowHeightMm, 1110);
      expect(c.expectedPieces.first.part, GoldenPart.guideRail);
      expect(c.expectedPieces.first.role, isNull);
      expect(jsonEncode(c.toJson()), jsonEncode(_shutter()));

      final r = compareGoldenCase(c);
      expect(r.status, GoldenStatus.match, reason: r.toArabicText());
      expect(r.actualWindowHeightMm, 1110);
      expect(r.pieces.map((d) => (d.part, d.actualLengthMm, d.quantity)), [
        (GoldenPart.guideRail, 1110, 2),
        (GoldenPart.boxProfile, 1250, 1),
        (GoldenPart.axle, 1200, 1),
        (GoldenPart.slat, 1200, 31),
        (GoldenPart.bottomSlat, 1200, 1),
      ]);
    });

    test('a wrong slat count is reported as a missing slat', () {
      final r = compareGoldenCase(
        _load(_shutter, (j) => _pieceAt(j, 3)['quantity'] = 32),
      );
      expect(r.status, GoldenStatus.mismatch);
      expect(r.toArabicText(), contains('قطعة ناقصة: شفرة 1200 مم'));
    });

    test('a wrong window height under the box is reported', () {
      final r = compareGoldenCase(
        _load(_shutter, (j) => j['expectedWindowHeightMm'] = 1105),
      );
      expect(r.status, GoldenStatus.mismatch);
      expect(r.pieceProblems, isEmpty);
      expect(
        r.toArabicText(),
        contains(
          'فرق ارتفاع الشباك تحت الأباجور: متوقع 1105 مم، المحرك 1110 مم'
          '، الفرق +5 مم',
        ),
      );
    });

    test('an external shutter has no window height', () {
      final r = compareGoldenCase(
        _load(_shutter, (j) {
          _design(j)['kind'] = 'external';
          j.remove('expectedWindowHeightMm');
        }),
      );
      expect(r.status, GoldenStatus.match, reason: r.toArabicText());
      expect(r.actualWindowHeightMm, isNull);
    });

    test('loading refuses inconsistent shutter cases', () {
      expect(
        () => _load(_shutter, (j) => j.remove('expectedWindowHeightMm')),
        _rejects('expectedWindowHeightMm'),
      );
      expect(
        () => _load(_shutter, (j) => _design(j)['kind'] = 'external'),
        _rejects('expectedWindowHeightMm'),
      );
      expect(
        () => _load(
          _shutter,
          (j) => j['expectedGlass'] = [
            {'widthMm': 1, 'heightMm': 1, 'quantity': 1},
          ],
        ),
        _rejects('expectedGlass'),
      );
      expect(
        () => _load(_shutter, (j) => _pieceAt(j, 0)['role'] = 'frame'),
        _rejects('expectedPieces[0].role'),
      );
      expect(
        () => _load(_shutter, (j) => _design(j)['kind'] = 'inside'),
        _rejects('design.kind'),
      );
      expect(
        () => _load(_shutter, (j) => _design(j).remove('operationSide')),
        _rejects('design.operationSide'),
      );
      expect(
        () => _load(_shutter, (j) => _design(j)['columns'] = <Object?>[]),
        _rejects('design.columns'),
      );
    });

    test('a shutter below the minimum is unsupported, nothing invented', () {
      final r = compareGoldenCase(
        _load(_shutter, (j) => _design(j)['heightMm'] = 195),
      );
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('أصغر من الخصومات'));
      expect(r.unsupportedReasonAr, contains('ارتفاع الأباجور 195 مم'));
      expect(r.pieces, isEmpty);
    });

    test('a shutter design is not accepted as a window', () {
      expect(
        () => _load(_shutter, (j) => j['product'] = 'window'),
        _rejects('design.kind'),
      );
    });
  });

  group('sliding cases', () {
    test('match the Perge experimental system', () {
      final c = _load(_sliding);
      expect(c.slidingSashCount, 2);
      expect(jsonEncode(c.toJson()), jsonEncode(_sliding()));
      final r = compareGoldenCase(c);
      expect(r.status, GoldenStatus.match, reason: r.toArabicText());
    });

    test('a sash 1 mm off is a difference', () {
      final r = compareGoldenCase(
        _load(_sliding, (j) => _pieceAt(j, 2)['lengthMm'] = 745),
      );
      expect(r.status, GoldenStatus.mismatch);
      expect(
        r.toArabicText(),
        contains('فرق: ضلفة متوقع 745 مم (45°/45°)، المحرك 744 مم'),
      );
    });

    test('undeclared sash counts and odd widths are unsupported', () {
      final three = compareGoldenCase(
        _load(_sliding, (j) => _design(j)['sashCount'] = 3),
      );
      expect(three.status, GoldenStatus.unsupported);
      expect(three.unsupportedReasonAr, contains('غير معرّف'));
      final odd = compareGoldenCase(
        _load(_sliding, (j) => _design(j)['widthMm'] = 1501),
      );
      expect(odd.status, GoldenStatus.unsupported);
      expect(odd.unsupportedReasonAr, contains('744.5'));
    });

    test('loading refuses a mullion or one sash', () {
      expect(
        () => _load(_sliding, (j) => _pieceAt(j, 0)['role'] = 'mullion'),
        _rejects('expectedPieces[0].role'),
      );
      expect(
        () => _load(_sliding, (j) => _design(j)['sashCount'] = 1),
        _rejects('design.sashCount'),
      );
    });
  });

  group('door cases', () {
    test('match calculateDoor through a door resolver', () {
      final c = _load(_door);
      expect(c.door!.leafCount, 1);
      expect(c.door!.lowerFill, DoorFill.panel);
      expect(c.expectedPanels.single.heightMm, 810);
      expect(jsonEncode(c.toJson()), jsonEncode(_door()));
      final r = compareGoldenCase(c, resolveDoorSystem: _doors);
      expect(r.status, GoldenStatus.match, reason: r.toArabicText());
      expect(
        r.pieces.where((d) => d.part == GoldenPart.threshold).single.role,
        isNull,
      );
    });

    test('a wrong panel and threshold are reported', () {
      final r = compareGoldenCase(
        _load(_door, (j) {
          (j['expectedPanels'] as List<dynamic>)[0] = {
            'widthMm': 810,
            'heightMm': 800,
            'quantity': 1,
          };
          _pieceAt(j, 5)['lengthMm'] = 880;
        }),
        resolveDoorSystem: _doors,
      );
      expect(r.status, GoldenStatus.mismatch);
      final text = r.toArabicText();
      expect(text, contains('فرق حشوة: متوقع 810 × 800، المحرك 810 × 810'));
      expect(text, contains('فرق: عتبة متوقع 880 مم'));
    });

    test('the built-in tool knows no door system', () {
      final r = compareGoldenCase(_load(_door));
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('door-test@1 غير معروف'));
    });

    test('sizes the door design refuses are unsupported', () {
      final r = compareGoldenCase(
        _load(_door, (j) => _design(j)['widthMm'] = 7000),
        resolveDoorSystem: _doors,
      );
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('مدخلات يرفضها المحرك'));
    });

    test('loading refuses inconsistent door cases', () {
      expect(
        () => _load(_door, (j) => _design(j).remove('lowerFill')),
        _rejects('design.lowerFill'),
      );
      expect(
        () => _load(_door, (j) => _design(j)['bottom'] = 'sill'),
        _rejects('design.bottom'),
      );
      expect(
        () => _load(_door, (j) => _design(j).remove('hinge')),
        _rejects('design.hinge'),
      );
      expect(
        () => _load(_door, (j) => _pieceAt(j, 0)['role'] = 'slat'),
        _rejects('expectedPieces[0].role'),
      );
    });

    test('a door written as a window grid stays unsupported', () {
      final c = _load(_door, (j) {
        j['design'] = {
          'widthMm': 1000,
          'heightMm': 2200,
          'columns': [
            {
              'widthMm': 1000,
              'rows': [
                {'heightMm': 2200, 'opening': 'hingedLeft'},
              ],
            },
          ],
        };
      });
      expect(c.door, isNull);
      final r = compareGoldenCase(c, resolveDoorSystem: _doors);
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('شبكة'));
    });
  });

  group('fields that belong to one product', () {
    test('panels only for doors, window height only for shutters', () {
      expect(
        () => _load(_sliding, (j) => j['expectedPanels'] = <Object?>[]),
        _rejects('expectedPanels'),
      );
      expect(
        () => _load(_sliding, (j) => j['expectedWindowHeightMm'] = 1000),
        _rejects('expectedWindowHeightMm'),
      );
    });
  });

  group('command line', () {
    test('shutter and sliding sample files load as experimental', () async {
      for (final name in [
        'shutter195_integrated_1270x1305.json',
        'shutter195_external_1000x1400.json',
        'perge_sliding_two_sashes_1500x1200.json',
      ]) {
        final c = await cli.loadGoldenCaseFile('test/golden/$name');
        expect(c.evidence, GoldenEvidence.experimental, reason: name);
        expect(c.source.kind, GoldenSourceKind.referenceDocument, reason: name);
        expect(compareGoldenCase(c).matched, isTrue, reason: name);
      }
    });
  });
}
