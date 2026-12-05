import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

final _v = FormulaVocabulary([
  FormulaVariable('W', FormulaUnit.mm, 'العرض'),
  FormulaVariable('H', FormulaUnit.mm, 'الارتفاع'),
  FormulaVariable('frame.t', FormulaUnit.mm, 'سماكة الحلق'),
  FormulaVariable('overlap', FormulaUnit.mm, 'الركوب'),
  FormulaVariable('n', FormulaUnit.count, 'العدد'),
  FormulaVariable('angle', FormulaUnit.degrees, 'الزاوية'),
]);

final _values = <String, Object>{
  'W': 1200,
  'H': 1500,
  'frame.t': 60,
  'overlap': 8,
  'n': 3,
  'angle': 45,
};

Rational _r(int n, [int d = 1]) => Rational(BigInt.from(n), BigInt.from(d));

Rational _eval(String text, {FormulaUnit unit = FormulaUnit.mm}) =>
    CompiledFormula.compile(text, _v, resultUnit: unit).evaluate(_values).value;

Matcher _error(FormulaErrorCode code, {int? offset, int? length}) => throwsA(
  isA<FormulaException>()
      .having((e) => e.code, 'code', code)
      .having((e) => offset == null || e.offset == offset, 'offset', isTrue)
      .having((e) => length == null || e.length == length, 'length', isTrue),
);

void main() {
  group('arithmetic', () {
    test('PDF §9.1 example: H - 2*frame.t + overlap', () {
      expect(_eval('H - 2*frame.t + overlap'), _r(1388));
    });

    test('precedence and left associativity', () {
      expect(_eval('W - 100mm - 100mm'), _r(1000));
      expect(_eval('W - 2 * 100mm'), _r(1000));
      expect(_eval('W / 2 / 2'), _r(300));
      expect(_eval('(W - 100mm) * 2'), _r(2200));
      expect(_eval('W - (100mm - 50mm)'), _r(1150));
    });

    test('negative signs', () {
      expect(_eval('-W + 1300mm'), _r(100));
      expect(_eval('W - -5mm'), _r(1205));
      expect(_eval('--W'), _r(1200));
      expect(_eval('W * -1 + 2400mm'), _r(1200));
    });

    test('exact fractions, no floating point drift', () {
      expect(_eval('W / 3', unit: FormulaUnit.mm), _r(400));
      expect(_eval('(W + 1mm) / 3'), _r(1201, 3));
      expect(_eval('0.1mm + 0.2mm'), _r(3, 10));
    });

    test('alternate symbols and Arabic digits', () {
      expect(_eval('W − ٣٤mm × 2'), _r(1132));
      expect(_eval('W ÷ 4'), _r(300));
      expect(_eval('٩٨٫٥mm + 0.5mm'), _r(99));
      expect(_eval('max(W، H)'), _r(1500));
    });

    test('functions', () {
      expect(_eval('min(W, H, 1000mm)'), _r(1000));
      expect(_eval('max(W, H)'), _r(1500));
      expect(_eval('round(W / 7)'), _r(171)); // 171.43
      expect(_eval('round(5mm / 2)'), _r(3)); // 2.5 half away from zero
      expect(_eval('round(-5mm / 2)'), _r(-3));
      expect(_eval('ceil(W / 7)'), _r(172));
      expect(_eval('ceil(-W / 7)'), _r(-171));
      expect(_eval('n * 2', unit: FormulaUnit.count), _r(6));
      expect(_eval('angle / 2', unit: FormulaUnit.degrees), _r(45, 2));
    });

    test('engine equivalence: sash = span - deductStart - deductEnd', () {
      final f = CompiledFormula.compile(
        'span - deductStart - deductEnd',
        windowPieceVocabulary,
      );
      final s = experimentalAtlantik750;
      for (final (span, a, b) in [
        (600, BoundaryKind.frame, BoundaryKind.frame),
        (750, BoundaryKind.frame, BoundaryKind.mullion),
        (1100, BoundaryKind.mullion, BoundaryKind.mullion),
      ]) {
        final viaFormula = f.evaluateMillimetres({
          'span': span,
          'deductStart': s.sashDeduction(a),
          'deductEnd': s.sashDeduction(b),
        });
        expect(
          viaFormula.mm,
          sashFinishedSpan(s, spanMm: span, start: a, end: b),
        );
      }
      expect(
        f.evaluateMillimetres({
          'span': 600,
          'deductStart': 34,
          'deductEnd': 34,
        }).mm,
        532,
      );
      final mullion = f.evaluateMillimetres({
        'span': 1500,
        'deductStart': 39,
        'deductEnd': 39,
      });
      expect(mullion.mm, 1422);
      expect(f.variables, ['span', 'deductStart', 'deductEnd']);
    });
  });

  group('units', () {
    test('mixing a length with a bare number is refused with position', () {
      expect(
        () => CompiledFormula.compile('W - 34', _v),
        _error(FormulaErrorCode.unitMismatch, offset: 0, length: 6),
      );
      expect(_eval('W - 34mm'), _r(1166));
    });

    test('result unit must match', () {
      expect(
        () => CompiledFormula.compile('W * H', _v),
        _error(FormulaErrorCode.wrongResultUnit),
      );
      expect(
        () => CompiledFormula.compile('W / H', _v),
        _error(FormulaErrorCode.wrongResultUnit),
      );
      expect(_eval('W / H', unit: FormulaUnit.count), _r(4, 5));
      expect(_eval('W * H / H'), _r(1200));
      expect(
        () => CompiledFormula.compile('W + angle', _v),
        _error(FormulaErrorCode.unitMismatch),
      );
      expect(
        () => CompiledFormula.compile('min(W, n)', _v),
        _error(FormulaErrorCode.unitMismatch),
      );
      expect(
        () => CompiledFormula.compile('45deg', _v),
        _error(FormulaErrorCode.wrongResultUnit),
      );
    });
  });

  group('millimetre policy (no silent rounding)', () {
    final third = CompiledFormula.compile('W / 7', _v);

    test('exact policy refuses fractions', () {
      expect(
        () => third.evaluateMillimetres(_values),
        _error(FormulaErrorCode.notWholeMillimetre),
      );
      final whole = CompiledFormula.compile('W / 4', _v);
      final r = whole.evaluateMillimetres(_values);
      expect((r.mm, r.rounded), (300, false));
    });

    test('explicit policies report that they rounded', () {
      final half = third.evaluateMillimetres(
        _values,
        policy: MillimetrePolicy.roundHalfAwayFromZero,
      );
      expect(
        (half.mm, half.rounded, half.exactValue),
        (171, true, _r(1200, 7)),
      );
      expect(
        third.evaluateMillimetres(_values, policy: MillimetrePolicy.ceil).mm,
        172,
      );
      expect(
        third.evaluateMillimetres(_values, policy: MillimetrePolicy.floor).mm,
        171,
      );
    });
  });

  group('errors carry their position', () {
    test('unknown variable and function', () {
      expect(
        () => CompiledFormula.compile('W - glass', _v),
        _error(FormulaErrorCode.unknownVariable, offset: 4, length: 5),
      );
      expect(
        () => CompiledFormula.compile('W - sqrt(H)', _v),
        _error(FormulaErrorCode.unknownFunction, offset: 4, length: 4),
      );
      expect(
        () => CompiledFormula.compile('round(W, H)', _v),
        _error(FormulaErrorCode.wrongArgumentCount),
      );
      expect(
        () => CompiledFormula.compile('min(W)', _v),
        _error(FormulaErrorCode.wrongArgumentCount),
      );
    });

    test('division by zero points at the divisor', () {
      final f = CompiledFormula.compile('W / (n - n)', _v);
      expect(
        () => f.evaluate(_values),
        _error(FormulaErrorCode.divisionByZero, offset: 5, length: 5),
      );
    });

    test('missing value and out-of-range results', () {
      final f = CompiledFormula.compile('W - H', _v);
      expect(
        () => f.evaluate({'W': 1}),
        _error(FormulaErrorCode.missingValue, offset: 4, length: 1),
      );
      final big = CompiledFormula.compile('W * W * W / H / H', _v);
      expect(
        () => big.evaluate({'W': 999999999, 'H': 1}),
        _error(FormulaErrorCode.outOfRange),
      );
      final tiny = CompiledFormula.compile('W / n / n / n / n / n', _v);
      expect(
        () => tiny.evaluate({'W': 1, 'n': 997}),
        _error(FormulaErrorCode.outOfRange),
      );
    });

    test('syntax errors', () {
      for (final (text, offset) in [
        ('W -', 3),
        ('(W - H', 6),
        ('W H', 2),
        ('W - * H', 4),
        ('', 0),
        ('W - ()', 5),
      ]) {
        expect(
          () => CompiledFormula.compile(text, _v),
          _error(FormulaErrorCode.syntax, offset: offset),
          reason: text,
        );
      }
    });

    test('number problems', () {
      expect(
        () => CompiledFormula.compile('W - 34cm', _v),
        _error(FormulaErrorCode.unknownUnitSuffix, offset: 6, length: 2),
      );
      expect(
        () => CompiledFormula.compile('2W', _v),
        _error(FormulaErrorCode.unknownUnitSuffix),
        reason: 'no implicit multiplication',
      );
      expect(
        () => CompiledFormula.compile('1e5mm', _v),
        _error(FormulaErrorCode.unknownUnitSuffix),
      );
      expect(
        () => CompiledFormula.compile('W - 34.mm', _v),
        _error(FormulaErrorCode.invalidNumber),
      );
    });
  });

  group('code injection is impossible', () {
    for (final text in [
      "eval('1')",
      'W; print(1)',
      'W\nimport dart:io',
      r'${W}',
      'W.toString()',
      '__proto__',
      'process.exit(0)',
      'W = 5mm',
      'W | H',
      'W ** 2',
      'W[0]',
      '"W"',
      'W\u0000',
      'W \u202e- H',
      '0x10',
      r'\u0057',
    ]) {
      test('rejects ${jsonEncode(text)}', () {
        expect(
          () => CompiledFormula.compile(text, _v),
          throwsA(isA<FormulaException>()),
        );
      });
    }

    test('length, token and nesting limits', () {
      expect(
        () => CompiledFormula.compile('W${' + 1mm' * 300}', _v),
        _error(FormulaErrorCode.tooLong),
      );
      expect(
        () => CompiledFormula.compile('W${'+W' * 210}', _v),
        _error(FormulaErrorCode.tooComplex),
      );
      expect(
        () => CompiledFormula.compile('${'(' * 40}W${')' * 40}', _v),
        _error(FormulaErrorCode.tooComplex),
      );
      expect(
        () => CompiledFormula.compile('${'-' * 40}W', _v),
        _error(FormulaErrorCode.tooComplex),
      );
    });

    test('vocabulary refuses reserved and malformed names', () {
      expect(
        () => FormulaVariable('round', FormulaUnit.mm, 'x'),
        throwsArgumentError,
      );
      expect(
        () => FormulaVariable('a b', FormulaUnit.mm, 'x'),
        throwsArgumentError,
      );
      expect(
        () => FormulaVocabulary([
          FormulaVariable('a', FormulaUnit.mm, 'x'),
          FormulaVariable('a', FormulaUnit.count, 'y'),
        ]),
        throwsArgumentError,
      );
    });
  });

  group('stored formula record', () {
    const p = Provenance(
      source: 'ورشة - تجربة',
      evidence: EvidenceLevel.assumption,
      note: 'غير معتمد',
    );

    SourcedFormula record() => SourcedFormula(
      id: 'sash.height',
      expression: 'H - 2*frame.t + overlap',
      resultUnit: FormulaUnit.mm,
      provenance: p,
      formulaVersion: 3,
    );

    test('JSON round trip is byte-identical and recompiles', () {
      final text = jsonEncode(record().toJson());
      final back = SourcedFormula.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(jsonEncode(back.toJson()), text);
      expect(back.formulaVersion, 3);
      expect(back.provenance.evidence, EvidenceLevel.assumption);
      expect(back.compile(_v).evaluateMillimetres(_values).mm, 1388);
    });

    test('strict decoding', () {
      Map<String, Object?> j() =>
          jsonDecode(jsonEncode(record().toJson())) as Map<String, Object?>;
      expect(
        () => SourcedFormula.fromJson(j()..['syntaxVersion'] = 2),
        throwsFormatException,
      );
      expect(
        () => SourcedFormula.fromJson(j()..['extra'] = 1),
        throwsFormatException,
      );
      expect(
        () => SourcedFormula.fromJson(j()..remove('reviewedBy')),
        throwsFormatException,
      );
      expect(
        () => SourcedFormula.fromJson(j()..['expression'] = "eval('x')"),
        throwsFormatException,
      );
      expect(
        () => SourcedFormula.fromJson(j()..['resultUnit'] = 'cm'),
        throwsFormatException,
      );
      expect(
        () => SourcedFormula.fromJson(j()..['formulaVersion'] = 0),
        throwsFormatException,
      );
    });

    test(
      'rounding only for length results; unknown names caught on compile',
      () {
        expect(
          () => SourcedFormula(
            id: 'x',
            expression: 'n * 2',
            resultUnit: FormulaUnit.count,
            provenance: p,
            rounding: MillimetrePolicy.ceil,
          ),
          throwsArgumentError,
        );
        final unknown = SourcedFormula(
          id: 'x',
          expression: 'W - glazing',
          resultUnit: FormulaUnit.mm,
          provenance: p,
        );
        expect(
          () => unknown.compile(_v),
          _error(FormulaErrorCode.unknownVariable, offset: 4, length: 7),
        );
      },
    );

    test('existing systems and designs are not affected', () {
      // Formulas are separate records; SystemDefinition JSON is unchanged.
      final json = systemDefinitionToJson(experimentalAtlantik750);
      expect(json.containsKey('expressions'), isFalse);
      expect(
        jsonEncode(systemDefinitionToJson(systemDefinitionFromJson(json))),
        jsonEncode(json),
      );
    });
  });

  group('Rational.parse and display', () {
    test('signed values, Arabic digits and separators', () {
      expect(Rational.parse('-5'), _r(-5));
      expect(Rational.parse(' +12.5 '), _r(25, 2));
      expect(Rational.parse('٣٤'), _r(34));
      expect(Rational.parse('٩٨٫٥'), _r(197, 2));
      expect(Rational.parse('−5'), _r(-5));
      expect(Rational.parse('-0'), _r(0));
    });

    test('rejects anything that is not a plain number', () {
      for (final bad in [
        '',
        '-',
        '5-',
        '1e5',
        '1,000',
        '0x10',
        '--5',
        '.5',
        '5.',
        'W',
        '9' * 32,
      ]) {
        expect(() => Rational.parse(bad), throwsFormatException, reason: bad);
      }
    });

    test(
      'decimal display is for reading only and says when it is approximate',
      () {
        expect(_r(1201, 3).toDecimalString(), '400.333');
        expect(_r(1201, 3).isApproximate(), isTrue);
        expect(_r(197, 2).toDecimalString(), '98.5');
        expect(_r(197, 2).isApproximate(), isFalse);
        expect(_r(-2, 3).toDecimalString(), '-0.667');
        expect(_r(-1, 3000).toDecimalString(), '0');
        expect(_r(1200).toDecimalString(), '1200');
        expect(_r(5, 2).toDecimalString(places: 0), '3');
      },
    );
  });
}
