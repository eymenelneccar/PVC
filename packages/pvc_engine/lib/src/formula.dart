/// Safe formula expressions (roadmap B2, reference PDF §9.1 and item #7).
///
/// A small, closed language — numbers, DECLARED variables, `+ - * /`
/// (also `− × ÷`), parentheses and `min max round ceil` — parsed by a
/// hand-written recursive-descent parser and evaluated with exact rational
/// arithmetic. Nothing is ever executed as code; there is no `eval`.
///
/// Units are checked statically: lengths are millimetres (`mm`), angles are
/// degrees (`deg`), plain numbers are counts. A literal length must carry its
/// unit (`34mm`), so `W - 34` is a unit error instead of a silent guess.
///
/// Results are exact rationals. Turning one into whole millimetres follows the
/// formula's declared [MillimetrePolicy]; the default refuses fractions, and
/// any rounding that happens is reported, never silent.
///
/// Formulas entered here are NOT approved for manufacturing: they are not
/// wired into the existing calculations, and their provenance says so.
library;

import 'system_definition.dart';

// ------------------------------------------------------------------ limits

const formulaSyntaxVersion = 1;
const maxFormulaLength = 1000;
const maxFormulaDepth = 32;
const maxFormulaTokens = 400;

/// Largest magnitude any intermediate value may reach (in base units).
final _maxMagnitude = BigInt.from(1000000000);

/// Largest denominator kept exactly (finer than a nanometre is nonsense).
final _maxDenominator = BigInt.from(1000000000000);

// ------------------------------------------------------------------ errors

enum FormulaErrorCode {
  tooLong,
  tooComplex,
  invalidCharacter,
  invalidNumber,
  unknownUnitSuffix,
  syntax,
  unknownVariable,
  unknownFunction,
  wrongArgumentCount,
  unitMismatch,
  wrongResultUnit,
  missingValue,
  divisionByZero,
  outOfRange,
  notWholeMillimetre,
}

/// Every rejection names its code and the exact span in the source text.
final class FormulaException implements Exception {
  const FormulaException(this.code, this.message, this.offset, this.length);
  final FormulaErrorCode code;
  final String message;

  /// UTF-16 offset of the problem in the original expression text.
  final int offset;
  final int length;

  /// Arabic message for the formula editor.
  String get messageAr => switch (code) {
    FormulaErrorCode.tooLong => 'المعادلة أطول من $maxFormulaLength حرف.',
    FormulaErrorCode.tooComplex => 'المعادلة معقدة أكثر من المسموح.',
    FormulaErrorCode.invalidCharacter => 'رمز غير مسموح في المعادلة.',
    FormulaErrorCode.invalidNumber => 'رقم غير صالح.',
    FormulaErrorCode.unknownUnitSuffix =>
      'وحدة غير معروفة بعد الرقم؛ المسموح mm أو deg.',
    FormulaErrorCode.syntax => 'صياغة غير صحيحة.',
    FormulaErrorCode.unknownVariable => 'متغير غير معرّف.',
    FormulaErrorCode.unknownFunction =>
      'دالة غير معروفة؛ المسموح min و max و round و ceil.',
    FormulaErrorCode.wrongArgumentCount => 'عدد مدخلات الدالة غير صحيح.',
    FormulaErrorCode.unitMismatch =>
      'وحدات غير متوافقة؛ اكتب الطول بوحدته مثل 34mm.',
    FormulaErrorCode.wrongResultUnit => 'وحدة النتيجة لا تطابق المطلوب.',
    FormulaErrorCode.missingValue => 'لا توجد قيمة لهذا المتغير.',
    FormulaErrorCode.divisionByZero => 'قسمة على صفر.',
    FormulaErrorCode.outOfRange => 'النتيجة خارج الحدود المسموحة.',
    FormulaErrorCode.notWholeMillimetre =>
      'النتيجة ليست مليمتراً كاملاً، والتقريب غير مسموح لهذه المعادلة.',
  };

  @override
  String toString() =>
      'FormulaException(${code.name} at $offset+$length): $message';
}

Never _fail(FormulaErrorCode code, String message, int offset, int length) =>
    throw FormulaException(code, message, offset, length);

// ---------------------------------------------------------------- rational

/// Exact rational number with bounded size.
final class Rational implements Comparable<Rational> {
  factory Rational(BigInt numerator, [BigInt? denominator]) {
    var n = numerator;
    var d = denominator ?? BigInt.one;
    if (d == BigInt.zero) throw ArgumentError('Zero denominator');
    if (d.isNegative) {
      n = -n;
      d = -d;
    }
    final g = n.gcd(d);
    if (g > BigInt.one) {
      n = n ~/ g;
      d = d ~/ g;
    }
    return Rational._(n, d);
  }
  const Rational._(this.numerator, this.denominator);

  factory Rational.fromInt(int v) => Rational(BigInt.from(v));

  /// Parses `123`, `98.5` (ASCII digits and dot only).
  factory Rational.parseDecimal(String text) {
    final m = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch(text);
    if (m == null) throw FormatException('Not a decimal: $text');
    final whole = m[1]!;
    final frac = m[2] ?? '';
    return Rational(
      BigInt.parse('$whole$frac'),
      BigInt.from(10).pow(frac.length),
    );
  }

  /// Parses a user-typed value: optional sign, ASCII/Arabic-Indic/Persian
  /// digits, `.` or `٫` decimal separator, surrounding spaces. Rejects
  /// exponents, thousands separators and anything else (FormatException).
  /// At most 30 digits.
  factory Rational.parse(String text) {
    final t = text.trim();
    final out = StringBuffer();
    for (final c in t.runes) {
      final d = _asciiDigit(c);
      if (d >= 0) {
        out.write(d);
      } else if (c == 0x066B) {
        out.write('.');
      } else if (c == 0x2212) {
        out.write('-');
      } else {
        out.writeCharCode(c);
      }
    }
    final m = RegExp(r'^([+-]?)(\d+(?:\.\d+)?)$').firstMatch(out.toString());
    if (m == null || m[2]!.length > 31) {
      throw FormatException('Not a number: $text');
    }
    final value = Rational.parseDecimal(m[2]!);
    return m[1] == '-' ? -value : value;
  }

  final BigInt numerator;
  final BigInt denominator;

  /// Decimal text with at most [places] digits after the point, rounded half
  /// away from zero, for DISPLAY only. [isApproximate] tells whether the
  /// shown text differs from the exact value.
  String toDecimalString({int places = 3}) {
    if (isInteger) return '$numerator';
    final scale = BigInt.from(10).pow(places);
    final scaled = (this * Rational(scale)).roundHalfAwayFromZero();
    final negative = scaled.isNegative;
    final digits = scaled.abs().toString().padLeft(places + 1, '0');
    final whole = digits.substring(0, digits.length - places);
    final frac = digits
        .substring(digits.length - places)
        .replaceAll(RegExp(r'0+$'), '');
    final body = frac.isEmpty ? whole : '$whole.$frac';
    return negative && body != '0' ? '-$body' : body;
  }

  /// True when [toDecimalString] with [places] is not exact.
  bool isApproximate({int places = 3}) =>
      !(this * Rational(BigInt.from(10).pow(places))).isInteger;

  bool get isZero => numerator == BigInt.zero;
  bool get isInteger => denominator == BigInt.one;

  Rational operator +(Rational o) => Rational(
    numerator * o.denominator + o.numerator * denominator,
    denominator * o.denominator,
  );
  Rational operator -(Rational o) => Rational(
    numerator * o.denominator - o.numerator * denominator,
    denominator * o.denominator,
  );
  Rational operator *(Rational o) =>
      Rational(numerator * o.numerator, denominator * o.denominator);
  Rational operator /(Rational o) =>
      Rational(numerator * o.denominator, denominator * o.numerator);
  Rational operator -() => Rational._(-numerator, denominator);

  BigInt floor() {
    final q = numerator ~/ denominator;
    return (numerator.isNegative && q * denominator != numerator)
        ? q - BigInt.one
        : q;
  }

  BigInt ceil() => -(-this).floor();

  /// Half away from zero: 2.5 -> 3, -2.5 -> -3.
  BigInt roundHalfAwayFromZero() {
    final twice = Rational(
      numerator.abs() * BigInt.two + denominator,
      denominator * BigInt.two,
    );
    final r = twice.floor();
    return numerator.isNegative ? -r : r;
  }

  @override
  int compareTo(Rational o) =>
      (numerator * o.denominator).compareTo(o.numerator * denominator);

  @override
  bool operator ==(Object other) =>
      other is Rational &&
      other.numerator == numerator &&
      other.denominator == denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  @override
  String toString() => isInteger ? '$numerator' : '$numerator/$denominator';
}

// ------------------------------------------------------------------- units

/// Dimension as exponents of length (mm) and angle (degrees).
final class FormulaUnit {
  const FormulaUnit(this.lengthExponent, this.angleExponent);
  static const count = FormulaUnit(0, 0);
  static const mm = FormulaUnit(1, 0);
  static const degrees = FormulaUnit(0, 1);

  final int lengthExponent;
  final int angleExponent;

  FormulaUnit operator *(FormulaUnit o) => FormulaUnit(
    lengthExponent + o.lengthExponent,
    angleExponent + o.angleExponent,
  );
  FormulaUnit operator /(FormulaUnit o) => FormulaUnit(
    lengthExponent - o.lengthExponent,
    angleExponent - o.angleExponent,
  );

  /// Stable JSON / display name. Only the three storable units are named.
  String get name => switch ((lengthExponent, angleExponent)) {
    (0, 0) => 'count',
    (1, 0) => 'mm',
    (0, 1) => 'deg',
    _ => 'mm^$lengthExponent·deg^$angleExponent',
  };

  static FormulaUnit parse(String name) => switch (name) {
    'count' => count,
    'mm' => mm,
    'deg' => degrees,
    _ => throw FormatException('Unknown formula unit "$name"'),
  };

  @override
  bool operator ==(Object other) =>
      other is FormulaUnit &&
      other.lengthExponent == lengthExponent &&
      other.angleExponent == angleExponent;

  @override
  int get hashCode => Object.hash(lengthExponent, angleExponent);

  @override
  String toString() => name;
}

// --------------------------------------------------------------- variables

final _identifier = RegExp(
  r'^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$',
);
const _functions = {'min', 'max', 'round', 'ceil'};

/// A variable a formula may use, with its unit and Arabic label.
final class FormulaVariable {
  FormulaVariable(this.name, this.unit, this.labelAr) {
    if (!_identifier.hasMatch(name) || name.length > 64) {
      throw ArgumentError.value(name, 'name', 'Invalid variable name');
    }
    if (_functions.contains(name) || name == 'mm' || name == 'deg') {
      throw ArgumentError.value(name, 'name', 'Reserved word');
    }
    if (labelAr.trim().isEmpty) throw ArgumentError('Label required');
  }
  final String name;
  final FormulaUnit unit;
  final String labelAr;
}

/// The declared variables a formula may reference. Nothing else resolves.
final class FormulaVocabulary {
  FormulaVocabulary(List<FormulaVariable> variables)
    : variables = List.unmodifiable(variables) {
    final seen = <String>{};
    for (final v in variables) {
      if (!seen.add(v.name)) {
        throw ArgumentError('Duplicate variable ${v.name}');
      }
    }
  }
  final List<FormulaVariable> variables;

  FormulaVariable? operator [](String name) {
    for (final v in variables) {
      if (v.name == name) return v;
    }
    return null;
  }
}

/// Example vocabulary for one piece across one span, matching the engine's
/// current rules (sash/mullion = span - deduction at each end).
final windowPieceVocabulary = FormulaVocabulary([
  FormulaVariable('span', FormulaUnit.mm, 'المقاس بين الحدين'),
  FormulaVariable('deductStart', FormulaUnit.mm, 'الخصم عند البداية'),
  FormulaVariable('deductEnd', FormulaUnit.mm, 'الخصم عند النهاية'),
  FormulaVariable('glassDeduction', FormulaUnit.mm, 'خصم الزجاج لكل جهة'),
  FormulaVariable('weld', FormulaUnit.mm, 'سماحية اللحام لكل طرف'),
  FormulaVariable('frame.t', FormulaUnit.mm, 'سماكة الحلق'),
  FormulaVariable('overlap', FormulaUnit.mm, 'الركوب'),
  FormulaVariable('H', FormulaUnit.mm, 'ارتفاع النموذج'),
  FormulaVariable('W', FormulaUnit.mm, 'عرض النموذج'),
  FormulaVariable('sashes', FormulaUnit.count, 'عدد الضلف'),
]);

// ------------------------------------------------------------------ tokens

enum _T { number, ident, plus, minus, star, slash, lparen, rparen, comma, end }

final class _Token {
  const _Token(
    this.type,
    this.offset,
    this.length, [
    this.text = '',
    this.unit,
  ]);
  final _T type;
  final int offset;
  final int length;
  final String text;
  final FormulaUnit? unit;
}

int _asciiDigit(int c) {
  if (c >= 0x30 && c <= 0x39) return c - 0x30;
  if (c >= 0x0660 && c <= 0x0669) return c - 0x0660; // Arabic-Indic
  if (c >= 0x06F0 && c <= 0x06F9) return c - 0x06F0; // Persian
  return -1;
}

bool _letter(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F;

List<_Token> _tokenize(String src) {
  if (src.length > maxFormulaLength) {
    _fail(
      FormulaErrorCode.tooLong,
      'Formula too long',
      maxFormulaLength,
      src.length - maxFormulaLength,
    );
  }
  final out = <_Token>[];
  var i = 0;
  while (i < src.length) {
    final c = src.codeUnitAt(i);
    if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D) {
      i++;
      continue;
    }
    if (out.length >= maxFormulaTokens) {
      _fail(FormulaErrorCode.tooComplex, 'Too many tokens', i, 1);
    }
    final single = switch (c) {
      0x2B => _T.plus,
      0x2D || 0x2212 => _T.minus, // - and − (minus sign)
      0x2A || 0xD7 => _T.star, // * and ×
      0x2F || 0xF7 => _T.slash, // / and ÷
      0x28 => _T.lparen,
      0x29 => _T.rparen,
      0x2C || 0x060C => _T.comma, // , and Arabic comma
      _ => null,
    };
    if (single != null) {
      out.add(_Token(single, i, 1));
      i++;
      continue;
    }
    if (_asciiDigit(c) >= 0) {
      final start = i;
      final digits = StringBuffer();
      var dot = false;
      while (i < src.length) {
        final d = src.codeUnitAt(i);
        final v = _asciiDigit(d);
        if (v >= 0) {
          digits.write(v);
        } else if ((d == 0x2E || d == 0x066B) && !dot) {
          dot = true;
          digits.write('.');
        } else {
          break;
        }
        i++;
      }
      final text = digits.toString();
      if (text.endsWith('.') || text.length > 30) {
        _fail(
          FormulaErrorCode.invalidNumber,
          'Invalid number',
          start,
          i - start,
        );
      }
      FormulaUnit? unit;
      if (i < src.length && _letter(src.codeUnitAt(i))) {
        final s = i;
        while (i < src.length &&
            (_letter(src.codeUnitAt(i)) ||
                _asciiDigit(src.codeUnitAt(i)) >= 0)) {
          i++;
        }
        unit = switch (src.substring(s, i)) {
          'mm' => FormulaUnit.mm,
          'deg' => FormulaUnit.degrees,
          final other => _fail(
            FormulaErrorCode.unknownUnitSuffix,
            'Unknown unit suffix "$other"',
            s,
            i - s,
          ),
        };
      }
      out.add(_Token(_T.number, start, i - start, text, unit));
      continue;
    }
    if (_letter(c)) {
      final start = i;
      while (i < src.length) {
        final d = src.codeUnitAt(i);
        if (_letter(d) ||
            (d >= 0x30 && d <= 0x39) ||
            (d == 0x2E &&
                i + 1 < src.length &&
                _letter(src.codeUnitAt(i + 1)))) {
          i++;
        } else {
          break;
        }
      }
      out.add(_Token(_T.ident, start, i - start, src.substring(start, i)));
      continue;
    }
    _fail(
      FormulaErrorCode.invalidCharacter,
      'Character U+${c.toRadixString(16).padLeft(4, '0')} not allowed',
      i,
      1,
    );
  }
  out.add(_Token(_T.end, src.length, 0));
  return out;
}

// --------------------------------------------------------------------- AST

sealed class FormulaNode {
  const FormulaNode(this.offset, this.length);
  final int offset;
  final int length;
}

final class NumberNode extends FormulaNode {
  const NumberNode(this.value, this.unit, super.offset, super.length);
  final Rational value;
  final FormulaUnit unit;
}

final class VariableNode extends FormulaNode {
  const VariableNode(this.name, super.offset, super.length);
  final String name;
}

final class NegateNode extends FormulaNode {
  const NegateNode(this.operand, super.offset, super.length);
  final FormulaNode operand;
}

enum BinaryOp { add, subtract, multiply, divide }

final class BinaryNode extends FormulaNode {
  const BinaryNode(this.op, this.left, this.right, super.offset, super.length);
  final BinaryOp op;
  final FormulaNode left;
  final FormulaNode right;
}

final class CallNode extends FormulaNode {
  const CallNode(this.function, this.args, super.offset, super.length);
  final String function;
  final List<FormulaNode> args;
}

// ------------------------------------------------------------------ parser

final class _Parser {
  _Parser(this.tokens);
  final List<_Token> tokens;
  var _i = 0;
  var _depth = 0;

  _Token get _peek => tokens[_i];
  _Token _next() => tokens[_i++];

  void _enter(_Token at) {
    if (++_depth > maxFormulaDepth) {
      _fail(
        FormulaErrorCode.tooComplex,
        'Nested too deeply',
        at.offset,
        at.length,
      );
    }
  }

  FormulaNode parse() {
    final node = _expression();
    if (_peek.type != _T.end) {
      _fail(
        FormulaErrorCode.syntax,
        'Unexpected token',
        _peek.offset,
        _peek.length,
      );
    }
    return node;
  }

  FormulaNode _expression() {
    var left = _term();
    while (_peek.type == _T.plus || _peek.type == _T.minus) {
      final op = _next().type == _T.plus ? BinaryOp.add : BinaryOp.subtract;
      final right = _term();
      left = BinaryNode(
        op,
        left,
        right,
        left.offset,
        right.offset + right.length - left.offset,
      );
    }
    return left;
  }

  FormulaNode _term() {
    var left = _unary();
    while (_peek.type == _T.star || _peek.type == _T.slash) {
      final op = _next().type == _T.star ? BinaryOp.multiply : BinaryOp.divide;
      final right = _unary();
      left = BinaryNode(
        op,
        left,
        right,
        left.offset,
        right.offset + right.length - left.offset,
      );
    }
    return left;
  }

  FormulaNode _unary() {
    final t = _peek;
    if (t.type == _T.minus || t.type == _T.plus) {
      _next();
      _enter(t);
      final operand = _unary();
      _depth--;
      final len = operand.offset + operand.length - t.offset;
      return t.type == _T.minus ? NegateNode(operand, t.offset, len) : operand;
    }
    return _primary();
  }

  FormulaNode _primary() {
    final t = _next();
    switch (t.type) {
      case _T.number:
        return NumberNode(
          Rational.parseDecimal(t.text),
          t.unit ?? FormulaUnit.count,
          t.offset,
          t.length,
        );
      case _T.ident:
        if (_peek.type != _T.lparen) {
          return VariableNode(t.text, t.offset, t.length);
        }
        if (!_functions.contains(t.text)) {
          _fail(
            FormulaErrorCode.unknownFunction,
            'Unknown function "${t.text}"',
            t.offset,
            t.length,
          );
        }
        _next(); // (
        _enter(t);
        final args = <FormulaNode>[];
        if (_peek.type != _T.rparen) {
          args.add(_expression());
          while (_peek.type == _T.comma) {
            _next();
            args.add(_expression());
          }
        }
        final close = _next();
        if (close.type != _T.rparen) {
          _fail(
            FormulaErrorCode.syntax,
            'Expected ")"',
            close.offset,
            close.length,
          );
        }
        _depth--;
        final arity = t.text == 'round' || t.text == 'ceil'
            ? args.length == 1
            : args.length >= 2;
        if (!arity) {
          _fail(
            FormulaErrorCode.wrongArgumentCount,
            '${t.text} got ${args.length} argument(s)',
            t.offset,
            close.offset + 1 - t.offset,
          );
        }
        return CallNode(
          t.text,
          List.unmodifiable(args),
          t.offset,
          close.offset + 1 - t.offset,
        );
      case _T.lparen:
        _enter(t);
        final inner = _expression();
        final close = _next();
        if (close.type != _T.rparen) {
          _fail(
            FormulaErrorCode.syntax,
            'Expected ")"',
            close.offset,
            close.length,
          );
        }
        _depth--;
        return inner;
      case _T.end:
        _fail(
          FormulaErrorCode.syntax,
          'Unexpected end of formula',
          t.offset,
          0,
        );
      default:
        _fail(FormulaErrorCode.syntax, 'Unexpected token', t.offset, t.length);
    }
  }
}

// ---------------------------------------------------------------- compiled

/// Rounding to whole millimetres. Declared per formula; never implicit.
enum MillimetrePolicy {
  /// Fractions are an error (default).
  exact,
  roundHalfAwayFromZero,
  ceil,
  floor,
}

/// A value with its unit, from evaluating a formula.
final class FormulaValue {
  const FormulaValue(this.value, this.unit);
  final Rational value;
  final FormulaUnit unit;
}

/// Whole-millimetre result plus how it was obtained.
final class MillimetreResult {
  const MillimetreResult(this.mm, this.exactValue, this.rounded);
  final int mm;
  final Rational exactValue;

  /// True when [mm] differs from [exactValue] because of the policy.
  final bool rounded;
}

/// A parsed, unit-checked formula, bound to a vocabulary.
final class CompiledFormula {
  CompiledFormula._(this.source, this.root, this.vocabulary, this.resultUnit);

  /// Parses [source], resolves every name against [vocabulary] and checks
  /// units so the result is [resultUnit]. Throws [FormulaException].
  factory CompiledFormula.compile(
    String source,
    FormulaVocabulary vocabulary, {
    FormulaUnit resultUnit = FormulaUnit.mm,
  }) {
    final root = _Parser(_tokenize(source)).parse();
    final unit = _unitOf(root, vocabulary);
    if (unit != resultUnit) {
      _fail(
        FormulaErrorCode.wrongResultUnit,
        'Result is $unit, expected $resultUnit',
        0,
        source.length,
      );
    }
    return CompiledFormula._(source, root, vocabulary, resultUnit);
  }

  final String source;
  final FormulaNode root;
  final FormulaVocabulary vocabulary;
  final FormulaUnit resultUnit;

  /// Variable names used, in order of first use.
  List<String> get variables {
    final out = <String>[];
    void walk(FormulaNode n) {
      switch (n) {
        case VariableNode(:final name):
          if (!out.contains(name)) out.add(name);
        case NegateNode(:final operand):
          walk(operand);
        case BinaryNode(:final left, :final right):
          walk(left);
          walk(right);
        case CallNode(:final args):
          args.forEach(walk);
        case NumberNode():
          break;
      }
    }

    walk(root);
    return List.unmodifiable(out);
  }

  /// Evaluates exactly. [values] are in each variable's unit (mm, deg, count)
  /// and may be ints or [Rational]s.
  FormulaValue evaluate(Map<String, Object> values) =>
      FormulaValue(_eval(root, values), resultUnit);

  /// Evaluates a length formula to whole millimetres using [policy].
  MillimetreResult evaluateMillimetres(
    Map<String, Object> values, {
    MillimetrePolicy policy = MillimetrePolicy.exact,
  }) {
    if (resultUnit != FormulaUnit.mm) {
      throw StateError('Not a length formula');
    }
    final exact = _eval(root, values);
    final BigInt whole = switch (policy) {
      MillimetrePolicy.exact =>
        exact.isInteger
            ? exact.numerator
            : _fail(
                FormulaErrorCode.notWholeMillimetre,
                'Result $exact mm is not a whole millimetre',
                0,
                source.length,
              ),
      MillimetrePolicy.roundHalfAwayFromZero => exact.roundHalfAwayFromZero(),
      MillimetrePolicy.ceil => exact.ceil(),
      MillimetrePolicy.floor => exact.floor(),
    };
    return MillimetreResult(whole.toInt(), exact, Rational(whole) != exact);
  }

  Rational _eval(FormulaNode n, Map<String, Object> values) {
    Rational checked(Rational r) {
      if (r.numerator.abs() > _maxMagnitude * r.denominator ||
          r.denominator > _maxDenominator) {
        _fail(
          FormulaErrorCode.outOfRange,
          'Value out of range',
          n.offset,
          n.length,
        );
      }
      return r;
    }

    switch (n) {
      case NumberNode(:final value):
        return checked(value);
      case VariableNode(:final name):
        final v = values[name];
        final Rational r = switch (v) {
          final int i => Rational.fromInt(i),
          final Rational q => q,
          null => _fail(
            FormulaErrorCode.missingValue,
            'No value for "$name"',
            n.offset,
            n.length,
          ),
          _ => _fail(
            FormulaErrorCode.missingValue,
            'Value for "$name" must be int or Rational',
            n.offset,
            n.length,
          ),
        };
        return checked(r);
      case NegateNode(:final operand):
        return checked(-_eval(operand, values));
      case BinaryNode(:final op, :final left, :final right):
        final a = _eval(left, values);
        final b = _eval(right, values);
        return checked(switch (op) {
          BinaryOp.add => a + b,
          BinaryOp.subtract => a - b,
          BinaryOp.multiply => a * b,
          BinaryOp.divide =>
            b.isZero
                ? _fail(
                    FormulaErrorCode.divisionByZero,
                    'Division by zero',
                    right.offset,
                    right.length,
                  )
                : a / b,
        });
      case CallNode(:final function, :final args):
        final vals = [for (final a in args) _eval(a, values)];
        return checked(switch (function) {
          'min' => vals.reduce((x, y) => x.compareTo(y) <= 0 ? x : y),
          'max' => vals.reduce((x, y) => x.compareTo(y) >= 0 ? x : y),
          'round' => Rational(vals.single.roundHalfAwayFromZero()),
          'ceil' => Rational(vals.single.ceil()),
          _ => throw StateError('unreachable'),
        });
    }
  }
}

FormulaUnit _unitOf(FormulaNode n, FormulaVocabulary vocabulary) {
  switch (n) {
    case NumberNode(:final unit):
      return unit;
    case VariableNode(:final name):
      final v = vocabulary[name];
      if (v == null) {
        _fail(
          FormulaErrorCode.unknownVariable,
          'Unknown variable "$name"',
          n.offset,
          n.length,
        );
      }
      return v.unit;
    case NegateNode(:final operand):
      return _unitOf(operand, vocabulary);
    case BinaryNode(:final op, :final left, :final right):
      final a = _unitOf(left, vocabulary);
      final b = _unitOf(right, vocabulary);
      switch (op) {
        case BinaryOp.add || BinaryOp.subtract:
          if (a != b) {
            _fail(
              FormulaErrorCode.unitMismatch,
              'Cannot combine $a and $b',
              n.offset,
              n.length,
            );
          }
          return a;
        case BinaryOp.multiply:
          return a * b;
        case BinaryOp.divide:
          return a / b;
      }
    case CallNode(:final function, :final args):
      final units = [for (final a in args) _unitOf(a, vocabulary)];
      if ((function == 'min' || function == 'max') &&
          units.any((u) => u != units.first)) {
        _fail(
          FormulaErrorCode.unitMismatch,
          '$function arguments must share one unit',
          n.offset,
          n.length,
        );
      }
      return units.first;
  }
}

// ------------------------------------------------------------ stored record

/// A formula as stored in a catalogue: expression text plus what it computes,
/// its unit and rounding, where it came from, and its own version.
/// Storing a formula never approves it; [CompiledFormula] is rebuilt on load.
final class SourcedFormula {
  SourcedFormula({
    required this.id,
    required this.expression,
    required this.resultUnit,
    required this.provenance,
    this.rounding = MillimetrePolicy.exact,
    this.formulaVersion = 1,
    this.reviewedBy,
  }) {
    if (!RegExp(r'^[A-Za-z0-9_.-]{1,100}$').hasMatch(id)) {
      throw ArgumentError.value(id, 'id', 'Invalid formula ID');
    }
    if (formulaVersion < 1) throw ArgumentError('formulaVersion must be >= 1');
    if (rounding != MillimetrePolicy.exact && resultUnit != FormulaUnit.mm) {
      throw ArgumentError('Rounding applies to millimetre results only');
    }
    if (resultUnit != FormulaUnit.mm &&
        resultUnit != FormulaUnit.degrees &&
        resultUnit != FormulaUnit.count) {
      throw ArgumentError('Result unit must be mm, deg or count');
    }
    // Syntax is always checked; names are checked against a vocabulary later.
    _Parser(_tokenize(expression)).parse();
  }

  final String id;
  final String expression;
  final FormulaUnit resultUnit;
  final MillimetrePolicy rounding;
  final Provenance provenance;
  final int formulaVersion;
  final String? reviewedBy;

  CompiledFormula compile(FormulaVocabulary vocabulary) =>
      CompiledFormula.compile(expression, vocabulary, resultUnit: resultUnit);

  Map<String, Object?> toJson() => {
    'syntaxVersion': formulaSyntaxVersion,
    'id': id,
    'expression': expression,
    'resultUnit': resultUnit.name,
    'rounding': rounding.name,
    'formulaVersion': formulaVersion,
    'reviewedBy': reviewedBy,
    'provenance': {
      'source': provenance.source,
      'evidence': provenance.evidence.name,
      'note': provenance.note,
    },
  };

  /// Strict: unknown/missing keys, unknown syntax versions and invalid
  /// expressions throw [FormatException] (expression errors keep their span
  /// in the message).
  static SourcedFormula fromJson(Map<String, Object?> json) {
    const keys = {
      'syntaxVersion',
      'id',
      'expression',
      'resultUnit',
      'rounding',
      'formulaVersion',
      'reviewedBy',
      'provenance',
    };
    if (!json.keys.toSet().containsAll(keys) || json.length != keys.length) {
      throw const FormatException('Invalid formula keys');
    }
    if (json['syntaxVersion'] != formulaSyntaxVersion) {
      throw FormatException(
        'Unsupported formula syntax version ${json['syntaxVersion']}',
      );
    }
    T f<T>(Map<String, Object?> o, String k) =>
        o[k] is T ? o[k] as T : throw FormatException('Invalid $k');
    final p = f<Map<String, Object?>>(json, 'provenance');
    if (p.length != 3) throw const FormatException('Invalid provenance keys');
    try {
      return SourcedFormula(
        id: f<String>(json, 'id'),
        expression: f<String>(json, 'expression'),
        resultUnit: FormulaUnit.parse(f<String>(json, 'resultUnit')),
        rounding: MillimetrePolicy.values.firstWhere(
          (v) => v.name == f<String>(json, 'rounding'),
          orElse: () => throw const FormatException('Invalid rounding'),
        ),
        formulaVersion: f<int>(json, 'formulaVersion'),
        reviewedBy: f<String?>(json, 'reviewedBy'),
        provenance: Provenance(
          source: f<String>(p, 'source'),
          evidence: EvidenceLevel.values.firstWhere(
            (v) => v.name == f<String>(p, 'evidence'),
            orElse: () => throw const FormatException('Invalid evidence'),
          ),
          note: f<String>(p, 'note'),
        ),
      );
    } on FormulaException catch (e) {
      throw FormatException('Invalid expression: $e');
    } on ArgumentError catch (e) {
      throw FormatException('Invalid formula: ${e.message}');
    }
  }
}
