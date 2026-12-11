import 'package:pvc_engine/pvc_engine.dart';

import 'catalogue_import.dart' show normalizeNumber;
import 'pricing_models.dart' show Fields;

/// Since 1/1/2026 one new Syrian pound is 100 old ones. Every amount the app
/// stores is in new liras; old liras are only typed and printed.
const oldLirasPerNew = 100;

/// Pricing setting: print «(تعادل … ليرة قديمة)» under SYP totals in quote
/// and receipt PDFs. Off unless set to 'true'.
const oldLiraLineKey = 'oldLiraLine';

bool showOldLiraLine(Fields f) => f[oldLiraLineKey] == 'true';

String groupDigits(int n) {
  final s = n.abs().toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return n < 0 ? '-$s' : s;
}

/// An amount typed in old liras and the new liras it is stored as.
class OldLiraAmount {
  const OldLiraAmount(this.oldLiras, this.newLiras, this.numberText);
  final int oldLiras;
  final int newLiras;

  /// What was typed before the word «قديمة» (to put back when undone).
  final String numberText;

  /// «15,000 ليرة جديدة = 1,500,000 ليرة قديمة»
  String get both =>
      '${groupDigits(newLiras)} ليرة جديدة = ${groupDigits(oldLiras)} ليرة قديمة';
}

const oldLiraMultipleError =
    'المبلغ بالليرة القديمة يجب أن يكون من مضاعفات 100، لأن كل 100 ليرة قديمة = ليرة جديدة واحدة.';

/// Converts [text] (an amount in old liras: "1,500,000", Arabic digits) to
/// new liras. Refuses fractions and amounts that are not a multiple of 100.
OldLiraAmount oldLiraInput(String text) {
  final s = normalizeNumber(text);
  if (s.isEmpty) {
    throw const FormatException('اكتب المبلغ بالليرة القديمة أولاً.');
  }
  if (!RegExp(r'^\d+$').hasMatch(s)) {
    throw const FormatException(
      'المبلغ بالليرة القديمة رقم صحيح بلا كسور، مثل 1,500,000.',
    );
  }
  if (s.length > 17) {
    throw const FormatException('المبلغ أكبر من الحد المدعوم.');
  }
  final old = int.parse(s);
  if (old <= 0) {
    throw const FormatException('المبلغ يجب أن يكون أكبر من صفر.');
  }
  if (old % oldLirasPerNew != 0) {
    throw const FormatException(oldLiraMultipleError);
  }
  return OldLiraAmount(old, old ~/ oldLirasPerNew, text.trim());
}

final _oldWord = RegExp(
  r'^(.*?)\s*(?:ل\.?\s*س\.?\s*|ليرة\s*|ليرات\s*)?(?:بال)?قديمة\s*$',
);

/// When [text] ends with the word «قديمة» ("1,500,000 قديمة",
/// "1500000 ل.س قديمة"), the amount in old liras; null for any other text.
/// Throws [FormatException] when the word is there but the amount is wrong.
OldLiraAmount? oldLiraTyped(String text) {
  final m = _oldWord.firstMatch(text.trim());
  if (m == null) return null;
  return oldLiraInput(m[1]!);
}

/// «(تعادل 1,500,000 ليرة قديمة)» for an SYP amount, null otherwise.
String? oldLiraLine(Money m) => m.currency == Currency.syp
    ? '(تعادل ${groupDigits(m.minor * oldLirasPerNew)} ليرة قديمة)'
    : null;
