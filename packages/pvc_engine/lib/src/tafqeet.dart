/// Arabic amount in words for invoices (roadmap E9; plan PDF #60).
///
/// Follows the usual invoice convention: nominative number words
/// ("ألفان"، "مئتان"), the counted noun chosen by the last two digits
/// (3–10 plural, 11–99 singular accusative, otherwise singular), and the
/// units agreeing with the currency's gender (ليرة is feminine, دولار and
/// سنت are masculine).
library;

import 'pricing.dart';

const _unitsMasc = [
  '',
  'واحد',
  'اثنان',
  'ثلاثة',
  'أربعة',
  'خمسة',
  'ستة',
  'سبعة',
  'ثمانية',
  'تسعة',
  'عشرة',
];
const _unitsFem = [
  '',
  'واحدة',
  'اثنتان',
  'ثلاث',
  'أربع',
  'خمس',
  'ست',
  'سبع',
  'ثمان',
  'تسع',
  'عشر',
];
const _tens = [
  '',
  '',
  'عشرون',
  'ثلاثون',
  'أربعون',
  'خمسون',
  'ستون',
  'سبعون',
  'ثمانون',
  'تسعون',
];
const _hundreds = [
  '',
  'مئة',
  'مئتان',
  'ثلاثمئة',
  'أربعمئة',
  'خمسمئة',
  'ستمئة',
  'سبعمئة',
  'ثمانمئة',
  'تسعمئة',
];

/// 1..99 for a masculine or feminine counted noun.
String _below100(int n, bool feminine) {
  final units = feminine ? _unitsFem : _unitsMasc;
  if (n <= 10) return units[n];
  if (n == 11) return feminine ? 'إحدى عشرة' : 'أحد عشر';
  if (n == 12) return feminine ? 'اثنتا عشرة' : 'اثنا عشر';
  if (n < 20) {
    final u = n - 10;
    return feminine
        ? '${u == 8 ? 'ثماني' : _unitsFem[u]} عشرة'
        : '${_unitsMasc[u]} عشر';
  }
  final t = _tens[n ~/ 10];
  final u = n % 10;
  if (u == 0) return t;
  if (u == 1) return '${feminine ? 'إحدى' : 'واحد'} و$t';
  return '${units[u]} و$t';
}

/// 1..999.
String _below1000(int n, bool feminine) {
  final h = n ~/ 100;
  final r = n % 100;
  return [
    if (h > 0) _hundreds[h],
    if (r > 0) _below100(r, feminine),
  ].join(' و');
}

String _group(
  int g, {
  required String one,
  required String two,
  required String plural,
  required String accusative,
}) {
  if (g == 1) return one;
  if (g == 2) return two;
  final r = g % 100;
  final noun = r >= 3 && r <= 10
      ? plural
      : r >= 11
      ? accusative
      : one;
  return '${_below1000(g, false)} $noun';
}

/// [n] in Arabic words (0 ≤ n < 10¹²). [feminine] is the gender of the
/// thing counted, which decides the form of the last three digits.
String numberToArabicWords(int n, {bool feminine = false}) {
  if (n < 0 || n >= 1000000000000) throw ArgumentError.value(n, 'n');
  if (n == 0) return 'صفر';
  final billions = n ~/ 1000000000;
  final millions = n ~/ 1000000 % 1000;
  final thousands = n ~/ 1000 % 1000;
  final rest = n % 1000;
  return [
    if (billions > 0)
      _group(
        billions,
        one: 'مليار',
        two: 'ملياران',
        plural: 'مليارات',
        accusative: 'ملياراً',
      ),
    if (millions > 0)
      _group(
        millions,
        one: 'مليون',
        two: 'مليونان',
        plural: 'ملايين',
        accusative: 'مليوناً',
      ),
    if (thousands > 0)
      _group(
        thousands,
        one: 'ألف',
        two: 'ألفان',
        plural: 'آلاف',
        accusative: 'ألفاً',
      ),
    if (rest > 0) _below1000(rest, feminine),
  ].join(' و');
}

/// Counted amount: words plus the noun in the right form.
String _counted(
  int n, {
  required bool feminine,
  required String one,
  required String two,
  required String plural,
  required String accusative,
  required String singular,
}) {
  if (n == 0) return 'صفر $singular';
  if (n == 1) return one;
  if (n == 2) return two;
  final r = n % 100;
  final noun = r >= 3 && r <= 10
      ? plural
      : r >= 11
      ? accusative
      : singular;
  return '${numberToArabicWords(n, feminine: feminine)} $noun';
}

/// The amount as written on an invoice, e.g.
/// "فقط ألف ومئتان وخمسون ليرة سورية لا غير".
String amountInArabicWords(Money amount) {
  if (amount.isNegative) throw ArgumentError('Negative amount');
  final String words;
  switch (amount.currency) {
    case Currency.syp:
      words = _counted(
        amount.minor,
        feminine: true,
        one: 'ليرة سورية واحدة',
        two: 'ليرتان سوريتان',
        plural: 'ليرات سورية',
        accusative: 'ليرة سورية',
        singular: 'ليرة سورية',
      );
    case Currency.usd:
      final dollars = amount.minor ~/ 100;
      final cents = amount.minor % 100;
      final d = _counted(
        dollars,
        feminine: false,
        one: 'دولار أميركي واحد',
        two: 'دولاران أميركيان',
        plural: 'دولارات أميركية',
        accusative: 'دولاراً أميركياً',
        singular: 'دولار أميركي',
      );
      final c = _counted(
        cents,
        feminine: false,
        one: 'سنت واحد',
        two: 'سنتان',
        plural: 'سنتات',
        accusative: 'سنتاً',
        singular: 'سنت',
      );
      words = cents == 0
          ? d
          : dollars == 0
          ? c
          : '$d و$c';
  }
  return 'فقط $words لا غير';
}
