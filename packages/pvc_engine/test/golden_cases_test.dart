import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

import '../bin/golden.dart' as cli;

/// Two 750 hinged sashes on Atlantik 750 (experimental), hand-computed from
/// the reference deductions: frame 1500, mullion 1422, sash 703 × 1432.
Map<String, Object?> _base() => {
  'format': 'pvc-diamond-golden-case',
  'formatVersion': 1,
  'id': 'test.two-sashes',
  'product': 'window',
  'system': {'id': 'atlantik-750-experimental', 'version': '0.1.0-pdf'},
  'source': {'kind': 'referenceDocument', 'name': 'unit test', 'page': '12'},
  'evidence': 'experimental',
  'design': {
    'widthMm': 1500,
    'heightMm': 1500,
    'columns': [
      {
        'widthMm': 750,
        'rows': [
          {'heightMm': 1500, 'opening': 'hingedLeft'},
        ],
      },
      {
        'widthMm': 750,
        'rows': [
          {'heightMm': 1500, 'opening': 'hingedRight'},
        ],
      },
    ],
  },
  'expectedPieces': [
    _piece('frame', 1500, 4),
    _piece('mullion', 1422, 1, angle: 90),
    _piece('sash', 1432, 4),
    _piece('sash', 703, 4),
  ],
  'expectedGlass': [
    {'widthMm': 573, 'heightMm': 1302, 'quantity': 2},
  ],
  'note': 'قاسه أحمد في 2026-12-01',
};

Map<String, Object?> _piece(
  String role,
  int length,
  int quantity, {
  int angle = 45,
}) => {
  'role': role,
  'lengthMm': length,
  'startAngle': angle,
  'endAngle': angle,
  'quantity': quantity,
};

/// A deep, mutable copy of [_base] changed by [edit].
GoldenCase _load(void Function(Map<String, dynamic> j) edit) {
  final j = jsonDecode(jsonEncode(_base())) as Map<String, dynamic>;
  edit(j);
  return parseGoldenCase(jsonEncode(j));
}

Map<String, dynamic> _col(Map<String, dynamic> j, int i) =>
    ((j['design'] as Map<String, dynamic>)['columns'] as List<dynamic>)[i]
        as Map<String, dynamic>;

Map<String, dynamic> _pieceAt(Map<String, dynamic> j, int i) =>
    (j['expectedPieces'] as List<dynamic>)[i] as Map<String, dynamic>;

Map<String, dynamic> _glassAt(Map<String, dynamic> j, int i) =>
    (j['expectedGlass'] as List<dynamic>)[i] as Map<String, dynamic>;

/// Expects a FormatException whose Arabic message names [field].
Matcher _rejects(String field) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'message',
    allOf(contains('حالة ذهبية غير صالحة'), contains(field)),
  ),
);

void main() {
  group('loading', () {
    test('valid case loads with every field', () {
      final c = _load((_) {});
      expect(c.id, 'test.two-sashes');
      expect(c.product, GoldenProduct.window);
      expect(
        (c.systemId, c.systemVersion),
        ('atlantik-750-experimental', '0.1.0-pdf'),
      );
      expect(c.source.kind, GoldenSourceKind.referenceDocument);
      expect(c.source.page, '12');
      expect(c.evidence, GoldenEvidence.experimental);
      expect((c.widthMm, c.heightMm), (1500, 1500));
      expect(c.columns.map((x) => x.widthMm), [750, 750]);
      expect(c.columns.first.rows.single.opening, OpeningMode.hingedLeft);
      expect(c.expectedPieces, hasLength(4));
      expect(c.expectedPieces[1].role, PieceRole.mullion);
      expect(c.expectedGlass.single.quantity, 2);
      expect(c.note, 'قاسه أحمد في 2026-12-01');
    });

    test('toJson round-trips exactly', () {
      final c = _load((_) {});
      expect(jsonEncode(c.toJson()), jsonEncode(_base()));
      final again = GoldenCase.fromJson(c.toJson());
      expect(jsonEncode(again.toJson()), jsonEncode(_base()));
    });

    test('note and source.page are optional', () {
      final c = _load((j) {
        j.remove('note');
        (j['source'] as Map<String, dynamic>).remove('page');
      });
      expect(c.note, isNull);
      expect(c.source.page, isNull);
      expect(c.toJson().containsKey('note'), isFalse);
    });
  });

  group('loading refuses', () {
    test('text that is not JSON', () {
      expect(
        () => parseGoldenCase('{not json'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('ليس JSON صالحاً'),
          ),
        ),
      );
    });

    test('a root that is not an object', () {
      expect(() => parseGoldenCase('[]'), _rejects('كائناً'));
    });

    test('unknown keys at every level', () {
      expect(() => _load((j) => j['extra'] = 1), _rejects('«extra»'));
      expect(
        () => _load((j) => (j['system'] as Map)['name'] = 'x'),
        _rejects('«system.name»'),
      );
      expect(
        () => _load((j) => _col(j, 0)['steel'] = true),
        _rejects('«design.columns[0].steel»'),
      );
      expect(
        () => _load((j) => _pieceAt(j, 2)['axis'] = 'horizontal'),
        _rejects('«expectedPieces[2].axis»'),
      );
      expect(
        () => _load((j) => _glassAt(j, 0)['location'] = 'sash'),
        _rejects('«expectedGlass[0].location»'),
      );
    });

    test('missing required keys', () {
      expect(() => _load((j) => j.remove('evidence')), _rejects('evidence'));
      expect(
        () => _load((j) => _pieceAt(j, 0).remove('endAngle')),
        _rejects('expectedPieces[0].endAngle'),
      );
      expect(
        () => _load((j) => (j['design'] as Map).remove('heightMm')),
        _rejects('design.heightMm'),
      );
    });

    test('wrong types', () {
      expect(
        () => _load((j) => (j['design'] as Map)['widthMm'] = '1500'),
        _rejects('design.widthMm'),
      );
      expect(
        () => _load((j) => _pieceAt(j, 0)['quantity'] = true),
        _rejects('expectedPieces[0].quantity'),
      );
      expect(() => _load((j) => j['id'] = 7), _rejects('«id»'));
      expect(
        () => _load((j) => j['expectedPieces'] = <String, Object>{}),
        _rejects('expectedPieces'),
      );
      expect(() => _load((j) => j['note'] = 5), _rejects('«note»'));
    });

    test('fractional millimetres instead of rounding them', () {
      expect(
        () => _load((j) => _pieceAt(j, 3)['lengthMm'] = 703.5),
        _rejects('بلا كسور'),
      );
      expect(
        () => _load((j) => _glassAt(j, 0)['widthMm'] = 573.0),
        _rejects('expectedGlass[0].widthMm'),
      );
    });

    test('zero and negative values', () {
      expect(
        () => _load((j) => (j['design'] as Map)['heightMm'] = 0),
        _rejects('موجباً'),
      );
      expect(
        () => _load((j) => _pieceAt(j, 0)['lengthMm'] = -1500),
        _rejects('expectedPieces[0].lengthMm'),
      );
      expect(
        () => _load((j) => _glassAt(j, 0)['quantity'] = 0),
        _rejects('expectedGlass[0].quantity'),
      );
    });

    test('angles outside 1..90 degrees', () {
      expect(
        () => _load((j) => _pieceAt(j, 0)['startAngle'] = 0),
        _rejects('startAngle'),
      );
      expect(
        () => _load((j) => _pieceAt(j, 0)['endAngle'] = 135),
        _rejects('endAngle'),
      );
    });

    test('unknown enum values', () {
      expect(
        () => _load(
          (j) => ((_col(j, 0)['rows'] as List)[0] as Map)['opening'] = 'slide',
        ),
        _rejects('design.columns[0].rows[0].opening'),
      );
      expect(
        () => _load((j) => _pieceAt(j, 0)['role'] = 'bead'),
        _rejects('expectedPieces[0].role'),
      );
      expect(() => _load((j) => j['product'] = 'shutter'), _rejects('product'));
    });

    test('another format or format version', () {
      expect(() => _load((j) => j['format'] = 'other'), _rejects('format'));
      expect(() => _load((j) => j['formatVersion'] = 2), _rejects('غير مدعوم'));
    });

    test('sizes that do not add up (nothing is scaled)', () {
      expect(
        () => _load((j) => _col(j, 1)['widthMm'] = 751),
        _rejects('مجموع عروض الأعمدة 1501'),
      );
      expect(
        () => _load(
          (j) => ((_col(j, 0)['rows'] as List)[0] as Map)['heightMm'] = 1499,
        ),
        _rejects('مجموع ارتفاعات الصفوف 1499'),
      );
    });

    test('empty columns, rows or pieces', () {
      expect(
        () => _load((j) => (j['design'] as Map)['columns'] = <Object>[]),
        _rejects('design.columns'),
      );
      expect(
        () => _load((j) => _col(j, 0)['rows'] = <Object>[]),
        _rejects('design.columns[0].rows'),
      );
      expect(
        () => _load((j) => j['expectedPieces'] = <Object>[]),
        _rejects('expectedPieces'),
      );
    });

    test('an invalid id', () {
      expect(() => _load((j) => j['id'] = 'حالة 1'), _rejects('«id»'));
    });

    test('verified evidence that does not match its source', () {
      expect(
        () => _load((j) => j['evidence'] = 'workshopVerified'),
        _rejects('workshopVerified'),
      );
      expect(
        () => _load((j) => j['evidence'] = 'catalogueVerified'),
        _rejects('catalogueVerified'),
      );
      final ok = _load((j) {
        j['evidence'] = 'workshopVerified';
        (j['source'] as Map)['kind'] = 'workshop';
      });
      expect(ok.evidence, GoldenEvidence.workshopVerified);
    });
  });

  group('comparison', () {
    test('exact match', () {
      final r = compareGoldenCase(_load((_) {}));
      expect(r.status, GoldenStatus.match);
      expect(r.matched, isTrue);
      expect(r.pieceProblems, isEmpty);
      expect(r.glassProblems, isEmpty);
      expect(r.pieces.map((d) => (d.role, d.actualLengthMm, d.quantity)), [
        (PieceRole.frame, 1500, 4),
        (PieceRole.sash, 1432, 4),
        (PieceRole.sash, 703, 4),
        (PieceRole.mullion, 1422, 1),
      ]);
      expect(r.toArabicText(), startsWith('test.two-sashes: مطابقة'));
    });

    test('piece order and grouping in the case do not matter', () {
      final r = compareGoldenCase(
        _load((j) {
          j['expectedPieces'] = [
            _piece('sash', 703, 2),
            _piece('mullion', 1422, 1, angle: 90),
            _piece('sash', 1432, 4),
            _piece('frame', 1500, 4),
            _piece('sash', 703, 2),
          ];
        }),
      );
      expect(r.status, GoldenStatus.match);
    });

    test('a 1 mm difference is reported with expected, actual and sign', () {
      final r = compareGoldenCase(
        _load((j) => _pieceAt(j, 3)['lengthMm'] = 704),
      );
      expect(r.status, GoldenStatus.mismatch);
      final d = r.pieceProblems.single;
      expect(d.kind, PieceDiffKind.length);
      expect(d.role, PieceRole.sash);
      expect((d.expectedLengthMm, d.actualLengthMm), (704, 703));
      expect(d.differenceMm, -1);
      expect(d.quantity, 4);
      expect(r.glassProblems, isEmpty);
      expect(
        r.toArabicText(),
        contains('فرق: ضلفة متوقع 704 مم (45°/45°)، المحرك 703 مم'),
      );
      expect(r.toArabicText(), contains('الفرق -1 مم × 4'));
    });

    test('a 1 mm difference on only some of a group', () {
      final r = compareGoldenCase(
        _load((j) {
          _pieceAt(j, 2)['quantity'] = 3;
          (j['expectedPieces'] as List).add(_piece('sash', 1433, 1));
        }),
      );
      final d = r.pieceProblems.single;
      expect(
        (d.expectedLengthMm, d.actualLengthMm, d.quantity),
        (1433, 1432, 1),
      );
      expect(d.differenceMm, -1);
    });

    test('missing and extra pieces', () {
      final missing = compareGoldenCase(
        _load((j) => (j['expectedPieces'] as List).add(_piece('sash', 400, 2))),
      );
      expect(missing.status, GoldenStatus.mismatch);
      final m = missing.pieceProblems.single;
      expect(m.kind, PieceDiffKind.missing);
      expect(
        (m.expectedLengthMm, m.actualLengthMm, m.quantity),
        (400, null, 2),
      );
      expect(missing.toArabicText(), contains('قطعة ناقصة: ضلفة 400 مم'));

      final extra = compareGoldenCase(
        _load((j) => (j['expectedPieces'] as List).removeAt(1)),
      );
      final x = extra.pieceProblems.single;
      expect(x.kind, PieceDiffKind.extra);
      expect(
        (x.role, x.actualLengthMm, x.quantity),
        (PieceRole.mullion, 1422, 1),
      );
      expect(extra.toArabicText(), contains('قطعة زائدة: قاطع 1422 مم'));
    });

    test('a different cut angle is reported as an angle difference', () {
      final r = compareGoldenCase(
        _load((j) {
          _pieceAt(j, 1)['startAngle'] = 45;
          _pieceAt(j, 1)['endAngle'] = 45;
        }),
      );
      final d = r.pieceProblems.single;
      expect(d.kind, PieceDiffKind.angle);
      expect((d.expectedAngles, d.actualAngles), ((45, 45), (90, 90)));
      expect(d.differenceMm, 0);
    });

    test('angles are an unordered pair', () {
      final r = compareGoldenCase(
        _load((j) {
          _pieceAt(j, 1)['startAngle'] = 90;
          _pieceAt(j, 1)['endAngle'] = 90;
        }),
      );
      expect(r.matched, isTrue);
    });

    test('glass difference is located per pane', () {
      final r = compareGoldenCase(
        _load((j) {
          j['expectedGlass'] = [
            {'widthMm': 573, 'heightMm': 1302, 'quantity': 1},
            {'widthMm': 574, 'heightMm': 1300, 'quantity': 1},
          ];
        }),
      );
      expect(r.status, GoldenStatus.mismatch);
      expect(r.pieceProblems, isEmpty);
      final g = r.glassProblems.single;
      expect(g.kind, GlassDiffKind.size);
      expect(g.quantity, 1);
      expect((g.expectedWidthMm, g.expectedHeightMm), (574, 1300));
      expect((g.actualWidthMm, g.actualHeightMm), (573, 1302));
      expect((g.widthDifferenceMm, g.heightDifferenceMm), (-1, 2));
      expect(
        r.toArabicText(),
        contains(
          'فرق زجاج: متوقع 574 × 1300، المحرك 573 × 1302، '
          'الفرق -1 × +2 مم × 1',
        ),
      );
    });

    test('missing and extra glass panes', () {
      final extra = compareGoldenCase(
        _load((j) => _glassAt(j, 0)['quantity'] = 1),
      );
      final x = extra.glassProblems.single;
      expect((x.kind, x.quantity), (GlassDiffKind.extra, 1));
      expect((x.actualWidthMm, x.actualHeightMm), (573, 1302));

      final missing = compareGoldenCase(
        _load(
          (j) => (j['expectedGlass'] as List).add({
            'widthMm': 400,
            'heightMm': 400,
            'quantity': 1,
          }),
        ),
      );
      final m = missing.glassProblems.single;
      expect(
        (m.kind, m.expectedWidthMm, m.actualWidthMm),
        (GlassDiffKind.missing, 400, null),
      );
    });
  });

  group('unsupported instead of guessing', () {
    test('fixed glass with no fixed-glass deduction', () {
      final r = compareGoldenCase(
        _load((j) {
          ((_col(j, 0)['rows'] as List)[0] as Map)['opening'] = 'fixed';
        }),
      );
      expect(r.status, GoldenStatus.unsupported);
      expect(r.matched, isFalse);
      expect(r.pieces, isEmpty);
      expect(r.glass, isEmpty);
      expect(r.unsupportedReasonAr, contains('زجاج ثابت'));
      expect(r.toArabicText(), contains('غير مدعوم'));
      expect(r.toArabicText(), isNot(contains(' مم ×')));
    });

    test('doors have no calculation path yet', () {
      final r = compareGoldenCase(_load((j) => j['product'] = 'door'));
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('للأبواب'));
    });

    test('an unknown system or version', () {
      final r = compareGoldenCase(
        _load((j) => (j['system'] as Map)['version'] = '9.9.9'),
      );
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('غير معروف'));
    });

    test('sizes smaller than the deductions', () {
      final r = compareGoldenCase(
        _load((j) {
          (j['design'] as Map)['widthMm'] = 1500;
          _col(j, 0)['widthMm'] = 40;
          _col(j, 1)['widthMm'] = 1460;
        }),
      );
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('أصغر من الخصومات'));
    });

    test('a resolver that knows no system', () {
      final r = compareGoldenCase(
        _load((_) {}),
        resolveSystem: (id, version) => null,
      );
      expect(r.status, GoldenStatus.unsupported);
    });
  });

  group('command line and sample cases', () {
    test('the sample cases are experimental and all match', () async {
      final out = StringBuffer();
      final code = await cli.runGolden(['test/golden'], out);
      expect(code, 0, reason: out.toString());
      expect(
        out.toString(),
        contains(
          'الملخص: عدد الحالات 9 — طابقت 9، اختلفت 0، غير مدعومة 0، '
          'غير صالحة 0.',
        ),
      );
      for (final name in [
        'atlantik750_tilt_600x600.json',
        'atlantik750_two_sashes_1500x1500.json',
        'atlantik750_middle_sash_1700x1450.json',
        'atlantik750_middle_sash_formulas_1700x1450.json',
        'perge_sliding_two_sashes_1500x1200.json',
        'shutter195_integrated_1270x1305.json',
        'shutter195_external_1000x1400.json',
        'shaped_octagon_1200x1500.json',
        'shaped_gable_1200x1500.json',
      ]) {
        final c = await cli.loadGoldenCaseFile('test/golden/$name');
        expect(c.evidence, GoldenEvidence.experimental, reason: name);
        expect(c.source.kind, isNot(GoldenSourceKind.workshop), reason: name);
      }
    });

    test('usage errors', () async {
      final out = StringBuffer();
      expect(await cli.runGolden([], out), 64);
      expect(out.toString(), contains('الاستعمال'));
      expect(await cli.runGolden(['test/no-such-folder'], out), 64);
      expect(out.toString(), contains('المسار غير موجود'));
    });
  });
}
