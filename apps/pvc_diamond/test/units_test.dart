import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/features/designer/design_state.dart';

void main() {
  setUp(() => lengthUnit.value = LengthUnit.mm);

  group('parseLength', () {
    test('millimetres, Arabic-Indic and Persian digits', () {
      expect(parseLength('1200'), 1200);
      expect(parseLength('١٢٠٠'), 1200);
      expect(parseLength('۱۲۰۰'), 1200);
      expect(parseLength(' 1 200 '), 1200);
    });

    test('centimetres with halves, as on a site measurement sheet', () {
      const cm = LengthUnit.cm;
      expect(parseLength('164', unit: cm), 1640);
      expect(parseLength('98.5', unit: cm), 985);
      expect(parseLength('٩٨٫٥', unit: cm), 985);
      expect(parseLength('98,5', unit: cm), 985);
      expect(parseLength('110.5', unit: cm), 1105);
    });

    test('sums and differences', () {
      expect(parseLength('1200+35'), 1235);
      expect(parseLength('1500-2*0'), isNull, reason: 'only + and -');
      expect(parseLength('1500-20-20'), 1460);
      expect(parseLength('100+4.5', unit: LengthUnit.cm), 1045);
    });

    test('rejects garbage, sub-millimetre, zero and too large', () {
      for (final bad in ['', 'abc', '12..5', '+', '5-', '98.25cm']) {
        expect(parseLength(bad), isNull, reason: bad);
      }
      expect(parseLength('98.25', unit: LengthUnit.cm), isNull);
      expect(parseLength('0'), isNull);
      expect(parseLength('10-20'), isNull);
      expect(parseLength('10001'), isNull);
      expect(parseLength('1000', unit: LengthUnit.cm), 10000);
      expect(parseLength('1000.1', unit: LengthUnit.cm), isNull);
    });

    test('unit suffixes override the field unit, per term (AGENT-013)', () {
      expect(parseLength('150cm'), 1500);
      expect(parseLength('150 CM'), 1500);
      expect(parseLength('١٥٠سم'), 1500);
      expect(parseLength('1500mm', unit: LengthUnit.cm), 1500);
      expect(parseLength('1200+35'), 1235);
      expect(parseLength('120cm+35'), 1235, reason: 'bare term in mm');
      expect(parseLength('120+3.5', unit: LengthUnit.cm), 1235);
      expect(parseLength('1200مم-2سم'), 1180);
      for (final bad in ['150m', 'cm150', '150cmcm', '1e3', '2*600', '(1)']) {
        expect(parseLength(bad), isNull, reason: bad);
      }
    });

    test('uses the active unit by default', () {
      lengthUnit.value = LengthUnit.cm;
      expect(parseLength('120'), 1200);
    });
  });

  test('formatLength round trips through parseLength', () {
    for (final mm in [1, 9, 10, 985, 1200, 1235, 9999, 10000]) {
      for (final u in LengthUnit.values) {
        expect(parseLength(formatLength(mm, u), unit: u), mm, reason: '$mm $u');
      }
    }
    expect(formatLength(985, LengthUnit.cm), '98.5');
    expect(formatLength(1200, LengthUnit.cm), '120');
  });

  test('quantities accept Arabic digits', () {
    expect(parsePositive('٧', 1000), 7);
    expect(parsePositive('7.5', 1000), isNull);
  });
}
