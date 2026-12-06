import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

// TEST-ONLY prices and rates.
Money usd(int cents) => Money(Currency.usd, cents);
Money syp(int liras) => Money(Currency.syp, liras);
final _rate = ExchangeRate(sypPerUsdMilli: 110500); // 110.5 liras per dollar

PricingItem _area({int qty = 1, int w = 1200, int h = 1500, int? min}) =>
    PricingItem(
      description: 'شباك',
      quantity: qty,
      areaMm2: w * h,
      method: AreaPricing(pricePerSquareMetre: usd(15000), minimumAreaMm2: min),
    );

void main() {
  group('money', () {
    test('percent rounds half away from zero', () {
      expect(usd(5).percent(1000), usd(1)); // 0.5 -> 1
      expect(usd(-5).percent(1000), usd(-1));
      expect(usd(4).percent(1000), usd(0));
      expect(syp(1000).percent(250), syp(25));
    });

    test('currencies never mix silently', () {
      expect(() => usd(1) + syp(1), throwsArgumentError);
      expect(() => usd(1).compareTo(syp(1)), throwsArgumentError);
    });

    test('conversion rounds to the smallest unit', () {
      expect(_rate.convert(usd(27000), Currency.syp), syp(29835));
      expect(_rate.convert(usd(1), Currency.syp), syp(1)); // 1.105
      expect(_rate.convert(syp(12345), Currency.usd), usd(11172));
      expect(_rate.convert(syp(7), Currency.syp), syp(7));
      expect(() => ExchangeRate(sypPerUsdMilli: 0), throwsArgumentError);
    });
  });

  group('three pricing methods', () {
    test('per square metre', () {
      final q = buildQuote(currency: Currency.usd, items: [_area(qty: 2)]);
      final line = q.lines.single;
      expect(line.unitPrice, usd(27000)); // 1.8 m2 x $150
      expect(line.chargedAreaMm2, 1800000);
      expect(q.total, usd(54000));
      expect(q.rate, isNull, reason: 'no conversion was needed');
      expect(q.totalCost, isNull, reason: 'cost unknown');
      expect(q.profit, isNull);
      expect(q.belowCost, isFalse);
    });

    test('per square metre with a minimum charged area', () {
      final q = buildQuote(
        currency: Currency.usd,
        items: [_area(w: 400, h: 500, min: 1000000)],
      );
      expect(q.lines.single.chargedAreaMm2, 1000000);
      expect(q.total, usd(15000));
    });

    test('cost + overhead + profit', () {
      final q = buildQuote(
        currency: Currency.usd,
        items: [
          PricingItem(
            description: 'شباك',
            quantity: 3,
            unitCost: usd(10000),
            method: CostPlusPricing(overheadBp: 1000, profitBp: 2500),
          ),
        ],
      );
      final line = q.lines.single;
      expect(line.unitPrice, usd(13750)); // 100 -> 110 -> 137.50
      expect(q.total, usd(41250));
      expect(q.totalCost, usd(30000));
      expect(q.profit, usd(11250));
    });

    test('fixed price below cost raises the owner warning', () {
      final q = buildQuote(
        currency: Currency.usd,
        items: [
          PricingItem(
            description: 'شباك',
            quantity: 1,
            unitCost: usd(10000),
            method: FixedPricing(unitPrice: usd(9000)),
          ),
        ],
      );
      expect(q.lines.single.belowCost, isTrue);
      expect(q.profit, usd(-1000));
      expect(q.belowCost, isTrue);
    });
  });

  group('quote', () {
    test('dollar prices quoted in liras keep the rate used', () {
      final q = buildQuote(
        currency: Currency.syp,
        items: [_area()],
        extras: [
          ExtraLine(description: 'تركيب', quantity: 1, unitPrice: syp(500)),
        ],
        rate: _rate,
        roundTotalToMinor: 100,
      );
      expect(q.rate, _rate);
      expect(q.lines.first.unitPrice, syp(29835));
      expect(q.lines.last.isExtra, isTrue);
      expect(q.subtotal, syp(30335));
      expect(q.tax, syp(0));
      expect(q.taxBp, isNull, reason: 'tax is off unless turned on');
      expect(q.total, syp(30300));
      expect(q.roundingAdjustment, syp(-35));
      expect(q.total, q.subtotal - q.discount + q.tax + q.roundingAdjustment);
    });

    test('discount then optional tax', () {
      final q = buildQuote(
        currency: Currency.usd,
        items: [_area()],
        discount: PercentDiscount(500),
        taxBp: 1000,
      );
      expect(q.subtotal, usd(27000));
      expect(q.discount, usd(1350));
      expect(q.tax, usd(2565));
      expect(q.total, usd(28215));
    });

    test('amount discount in the other currency is converted', () {
      final q = buildQuote(
        currency: Currency.syp,
        items: [
          PricingItem(
            description: 'شباك',
            quantity: 1,
            method: FixedPricing(unitPrice: syp(50000)),
          ),
        ],
        discount: AmountDiscount(usd(1000)),
        rate: _rate,
      );
      expect(q.discount, syp(1105));
      expect(q.total, syp(48895));
    });

    test('profit is known only when every line has a cost', () {
      final item = PricingItem(
        description: 'شباك',
        quantity: 1,
        unitCost: usd(10000),
        method: FixedPricing(unitPrice: usd(15000)),
      );
      final unknown = buildQuote(
        currency: Currency.usd,
        items: [item],
        extras: [
          ExtraLine(description: 'نقل', quantity: 1, unitPrice: usd(2000)),
        ],
      );
      expect(unknown.totalCost, isNull);
      final known = buildQuote(
        currency: Currency.usd,
        items: [item],
        extras: [
          ExtraLine(
            description: 'نقل',
            quantity: 1,
            unitPrice: usd(2000),
            unitCost: usd(1500),
          ),
        ],
        taxBp: 1000,
      );
      expect(known.totalCost, usd(11500));
      expect(known.profit, usd(5500), reason: 'tax is not profit');
    });

    test('refusals carry an Arabic reason', () {
      PricingException error(void Function() f) {
        try {
          f();
        } on PricingException catch (e) {
          return e;
        }
        fail('expected a PricingException');
      }

      expect(
        error(
          () => buildQuote(currency: Currency.syp, items: [_area()]),
        ).messageAr,
        contains('سعر الصرف'),
      );
      expect(
        error(
          () => buildQuote(
            currency: Currency.usd,
            items: [
              PricingItem(
                description: 'باب',
                quantity: 1,
                method: AreaPricing(pricePerSquareMetre: usd(100)),
              ),
            ],
          ),
        ).messageAr,
        contains('مساحة'),
      );
      expect(
        error(
          () => buildQuote(
            currency: Currency.usd,
            items: [
              PricingItem(
                description: 'باب',
                quantity: 1,
                method: CostPlusPricing(overheadBp: 0, profitBp: 0),
              ),
            ],
          ),
        ).messageAr,
        contains('تكلفة'),
      );
      expect(
        error(
          () => buildQuote(
            currency: Currency.usd,
            items: [_area()],
            discount: AmountDiscount(usd(99999999)),
          ),
        ).messageAr,
        contains('الخصم'),
      );
      expect(
        error(
          () => buildQuote(currency: Currency.usd, items: const []),
        ).messageAr,
        contains('بنود'),
      );
    });

    test('input validation', () {
      expect(
        () => PricingItem(
          description: 'x',
          quantity: 0,
          method: FixedPricing(unitPrice: usd(1)),
        ),
        throwsArgumentError,
      );
      expect(() => FixedPricing(unitPrice: usd(-1)), throwsArgumentError);
      expect(() => PercentDiscount(10001), throwsArgumentError);
      expect(
        () => buildQuote(
          currency: Currency.usd,
          items: [_area()],
          roundTotalToMinor: 0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('amount in Arabic words', () {
    String s(int liras) => amountInArabicWords(syp(liras));
    String d(int cents) => amountInArabicWords(usd(cents));
    String wrap(String w) => 'فقط $w لا غير';

    test('Syrian pound (feminine noun)', () {
      expect(s(0), wrap('صفر ليرة سورية'));
      expect(s(1), wrap('ليرة سورية واحدة'));
      expect(s(2), wrap('ليرتان سوريتان'));
      expect(s(3), wrap('ثلاث ليرات سورية'));
      expect(s(10), wrap('عشر ليرات سورية'));
      expect(s(11), wrap('إحدى عشرة ليرة سورية'));
      expect(s(12), wrap('اثنتا عشرة ليرة سورية'));
      expect(s(18), wrap('ثماني عشرة ليرة سورية'));
      expect(s(21), wrap('إحدى وعشرون ليرة سورية'));
      expect(s(99), wrap('تسع وتسعون ليرة سورية'));
      expect(s(100), wrap('مئة ليرة سورية'));
      expect(s(1250), wrap('ألف ومئتان وخمسون ليرة سورية'));
      expect(s(2005), wrap('ألفان وخمس ليرات سورية'));
      expect(s(3000), wrap('ثلاثة آلاف ليرة سورية'));
      expect(s(15000), wrap('خمسة عشر ألفاً ليرة سورية'));
      expect(
        s(29835),
        wrap('تسعة وعشرون ألفاً وثمانمئة وخمس وثلاثون ليرة سورية'),
      );
      expect(s(1000000), wrap('مليون ليرة سورية'));
      expect(s(2500000), wrap('مليونان وخمسمئة ألف ليرة سورية'));
    });

    test('US dollar and cents (masculine nouns)', () {
      expect(d(1), wrap('سنت واحد'));
      expect(d(99), wrap('تسعة وتسعون سنتاً'));
      expect(d(100), wrap('دولار أميركي واحد'));
      expect(d(250), wrap('دولاران أميركيان وخمسون سنتاً'));
      expect(d(300), wrap('ثلاثة دولارات أميركية'));
      expect(d(1500), wrap('خمسة عشر دولاراً أميركياً'));
      expect(d(10005), wrap('مئة دولار أميركي وخمسة سنتات'));
      expect(d(27000), wrap('مئتان وسبعون دولاراً أميركياً'));
      expect(
        d(12345678900),
        wrap(
          'مئة وثلاثة وعشرون مليوناً وأربعمئة وستة وخمسون ألفاً '
          'وسبعمئة وتسعة وثمانون دولاراً أميركياً',
        ),
      );
    });

    test('limits', () {
      expect(numberToArabicWords(1000000000), 'مليار');
      expect(() => numberToArabicWords(-1), throwsArgumentError);
      expect(() => numberToArabicWords(1000000000000), throwsArgumentError);
      expect(() => amountInArabicWords(usd(-1)), throwsArgumentError);
    });
  });
}
