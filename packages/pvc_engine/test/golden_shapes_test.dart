import 'dart:convert';
import 'dart:io';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

Map<String, Object?> _load(String name) =>
    jsonDecode(File('test/golden/$name').readAsStringSync())
        as Map<String, Object?>;

Map<String, Object?> _octagon() => _load('shaped_octagon_1200x1500.json');
Map<String, Object?> _gable() => _load('shaped_gable_1200x1500.json');

Map<String, Object?> _design(Map<String, Object?> c) =>
    c['design']! as Map<String, Object?>;
List<Map<String, Object?>> _pieces(Map<String, Object?> c) =>
    (c['expectedPieces']! as List).cast<Map<String, Object?>>();

GoldenCaseReport _compare(Map<String, Object?> json) =>
    compareGoldenCase(GoldenCase.fromJson(json));

Matcher _refused(String containing) => throwsA(
  isA<FormatException>().having(
    (e) => e.message,
    'message',
    contains(containing),
  ),
);

void main() {
  group('sample shaped cases (§6.5, experimental)', () {
    test('octagon and gable load, round-trip and match', () {
      for (final json in [_octagon(), _gable()]) {
        final c = GoldenCase.fromJson(json);
        expect(c.product, GoldenProduct.shapedFrame);
        expect(c.evidence, GoldenEvidence.experimental);
        expect(c.source.kind, GoldenSourceKind.referenceDocument);
        expect(c.source.name, contains('6.5'));
        expect(c.expectedPieces, isEmpty);
        expect(c.expectedShapedPieces, isNotEmpty);
        final again = GoldenCase.fromJson(
          jsonDecode(jsonEncode(c.toJson())) as Map<String, Object?>,
        );
        expect(jsonEncode(again.toJson()), jsonEncode(c.toJson()));
        final r = compareGoldenCase(c);
        expect(r.status, GoldenStatus.match, reason: r.toArabicText());
      }
    });

    test(
      'the report says which lengths are rounded and what is not calculated',
      () {
        final octagon = _compare(_octagon()).toArabicText();
        expect(octagon, contains('مطابقة'));
        expect(octagon, contains('طول مقرّب'));
        expect(octagon, contains('√282500 ≈ 531.51 مم'));
        expect(octagon, contains('لأقرب مليمتر'));
        expect(octagon, contains('بلا سماحية لحام'));
        expect(octagon, contains('الزجاج المشكّل: غير محسوب'));
        final gable = _compare(_gable()).toArabicText();
        expect(gable, isNot(contains('طول مقرّب')));
        expect(gable, contains('الزجاج المشكّل: غير محسوب'));
      },
    );
  });

  group('comparison', () {
    test('a 1 mm difference on a rounded slanted piece', () {
      final json = _octagon();
      _pieces(json)[1]['lengthMm'] = 531;
      final r = _compare(json);
      expect(r.status, GoldenStatus.mismatch);
      final d = r.shapedPieceProblems.single;
      expect(d.kind, PieceDiffKind.length);
      expect(d.differenceMm, 1);
      expect(d.quantity, 2);
      expect(r.toArabicText(), contains('الفرق +1 مم × 2'));
      expect(r.toArabicText(), contains('(65.6°/69.4°)'));
    });

    test('angles are ordered: a mirror twin is a different piece', () {
      final json = _gable();
      // Write both jambs as 45/56.3: the left jamb is really 56.3/45.
      _pieces(json)[1]
        ..['startAngle'] = 45
        ..['endAngle'] = 56.3;
      final r = _compare(json);
      expect(r.status, GoldenStatus.mismatch);
      final d = r.shapedPieceProblems.single;
      expect(d.kind, PieceDiffKind.angle);
      expect(d.expectedAnglesTenths, (450, 563));
      expect(d.actualAnglesTenths, (563, 450));
    });

    test('a 0.1° difference is reported', () {
      final json = _octagon();
      _pieces(json)[0]
        ..['startAngle'] = 69.5
        ..['endAngle'] = 69.5;
      final r = _compare(json);
      expect(r.status, GoldenStatus.mismatch);
      expect(r.shapedPieceProblems.single.kind, PieceDiffKind.angle);
      expect(r.toArabicText(), contains('(69.5°/69.5°)'));
    });

    test('missing and extra pieces', () {
      final json = _gable();
      _pieces(json).removeAt(2);
      final r = _compare(json);
      expect(r.status, GoldenStatus.mismatch);
      expect(r.shapedPieceProblems.single.kind, PieceDiffKind.extra);
      expect(
        r.toArabicText(),
        contains('قطعة زائدة: حلق 1200 مم (45.0°/45.0°)'),
      );
    });
  });

  group('unsupported instead of guessing', () {
    test('sashes inside a special shape', () {
      final json = _octagon();
      _design(json)['opening'] = 'hingedLeft';
      final r = _compare(json);
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('الضلفات'));
    });

    test('policy exact on a length that is not whole', () {
      final json = _octagon();
      _design(json)['lengthRounding'] = 'exact';
      final r = _compare(json);
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('ليس عدداً صحيحاً'));
    });

    test('cuts too large for the size', () {
      final json = _octagon();
      _design(json)['widthMm'] = 700;
      final r = _compare(json);
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('مقاس أصغر من الخصومات'));
    });

    test('an unknown system', () {
      final json = _gable();
      json['system'] = {'id': 'shaped-frame-experimental', 'version': '9'};
      expect(_compare(json).status, GoldenStatus.unsupported);
    });
  });

  group('loading refuses', () {
    test('angles with more than one decimal, or outside 0.1..90', () {
      for (final bad in [69.45, 0, 90.1, '69.4']) {
        final json = _octagon();
        _pieces(json)[0]['startAngle'] = bad;
        expect(
          () => GoldenCase.fromJson(json),
          throwsFormatException,
          reason: '$bad',
        );
      }
    });

    test('keys of another shape, or a missing shape key', () {
      final json = _octagon();
      _design(json)['sideHeightMm'] = 1000;
      expect(() => GoldenCase.fromJson(json), _refused('لا يخص الشكل'));
      final missing = _gable();
      _design(missing).remove('apexFromLeftMm');
      expect(() => GoldenCase.fromJson(missing), _refused('حقل مطلوب مفقود'));
      final noCorner = _octagon();
      _design(noCorner).remove('corner');
      expect(() => GoldenCase.fromJson(noCorner), _refused('design.corner'));
    });

    test('an unknown shape, rounding or opening', () {
      for (final (key, value) in [
        ('shape', 'circle'),
        ('lengthRounding', 'nearest'),
        ('opening', 'door'),
      ]) {
        final json = _octagon();
        _design(json)[key] = value;
        expect(() => GoldenCase.fromJson(json), _refused('design.$key'));
      }
    });

    test('a missing rounding policy (never implicit)', () {
      final json = _octagon();
      _design(json).remove('lengthRounding');
      expect(
        () => GoldenCase.fromJson(json),
        _refused('design.lengthRounding'),
      );
    });

    test('invalid shape values, glass, and parts other than frame', () {
      final json = _octagon();
      (_design(json)['corner']! as Map<String, Object?>)['verticalMm'] = 0;
      expect(() => GoldenCase.fromJson(json), throwsFormatException);
      final glass = _gable();
      glass['expectedGlass'] = [
        {'widthMm': 1000, 'heightMm': 1000, 'quantity': 1},
      ];
      expect(() => GoldenCase.fromJson(glass), _refused('expectedGlass'));
      final sash = _gable();
      _pieces(sash)[0]['role'] = 'sash';
      expect(() => GoldenCase.fromJson(sash), _refused('غير مسموح'));
      final cutCorners = _octagon();
      _design(cutCorners)
        ..remove('corner')
        ..['shape'] = 'cutCorners';
      expect(() => GoldenCase.fromJson(cutCorners), _refused('design'));
    });

    test('a design with a shape key for another product', () {
      final json = _octagon();
      json['product'] = 'window';
      expect(() => GoldenCase.fromJson(json), throwsFormatException);
    });
  });
}
