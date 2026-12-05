import 'formula.dart';

/// What an authored formula computes. Each target fixes the variables the
/// formula may use and its result unit, so a formula is always checked
/// against the right vocabulary. AUTHORING ONLY: no target is wired into the
/// manufacturing calculation; existing deductions remain the source of truth.
enum FormulaTarget {
  /// Finished sash size across one span (today: span - deductStart - deductEnd).
  sashSpan,

  /// Finished mullion/transom length across one span.
  mullionLength,

  /// Sash glass size from the finished sash size.
  sashGlass,

  /// Fixed glass size across one span.
  fixedGlass,

  /// Saw cut length from a finished length.
  cutLength,

  /// Free experiment with the general window-piece vocabulary.
  experiment;

  FormulaUnit get resultUnit => FormulaUnit.mm;

  String get labelAr => switch (this) {
    FormulaTarget.sashSpan => 'مقاس الضلفة عبر المسافة',
    FormulaTarget.mullionLength => 'طول القاطع',
    FormulaTarget.sashGlass => 'زجاج الضلفة',
    FormulaTarget.fixedGlass => 'الزجاج الثابت',
    FormulaTarget.cutLength => 'طول القص',
    FormulaTarget.experiment => 'تجربة حرة',
  };

  FormulaVocabulary get vocabulary => switch (this) {
    FormulaTarget.sashSpan ||
    FormulaTarget.mullionLength ||
    FormulaTarget.fixedGlass => _spanVocabulary,
    FormulaTarget.sashGlass => _sashGlassVocabulary,
    FormulaTarget.cutLength => _cutVocabulary,
    FormulaTarget.experiment => windowPieceVocabulary,
  };
}

final _spanVocabulary = FormulaVocabulary([
  FormulaVariable('span', FormulaUnit.mm, 'المقاس بين الحدين'),
  FormulaVariable('deductStart', FormulaUnit.mm, 'الخصم عند البداية'),
  FormulaVariable('deductEnd', FormulaUnit.mm, 'الخصم عند النهاية'),
]);

final _sashGlassVocabulary = FormulaVocabulary([
  FormulaVariable('sash', FormulaUnit.mm, 'مقاس الضلفة بعد التجميع'),
  FormulaVariable('glassDeduction', FormulaUnit.mm, 'خصم الزجاج لكل جهة'),
]);

final _cutVocabulary = FormulaVocabulary([
  FormulaVariable('finished', FormulaUnit.mm, 'الطول بعد التجميع'),
  FormulaVariable('weld', FormulaUnit.mm, 'سماحية اللحام لكل طرف'),
  FormulaVariable('weldedEnds', FormulaUnit.count, 'عدد الأطراف الملحومة'),
]);

/// An authored formula stored inside one system version: a [target] plus the
/// [SourcedFormula] (ID, expression, unit, rounding, version, provenance).
/// Construction compiles the expression against the target's vocabulary, so
/// unknown names or wrong units can never be stored.
final class SystemFormula {
  SystemFormula({required this.target, required this.formula}) {
    if (formula.resultUnit != target.resultUnit) {
      throw ArgumentError(
        'Formula ${formula.id} must produce ${target.resultUnit} '
        'for ${target.name}',
      );
    }
    try {
      compiled = formula.compile(target.vocabulary);
    } on FormulaException catch (e) {
      throw ArgumentError('Formula ${formula.id}: $e');
    }
  }

  final FormulaTarget target;
  final SourcedFormula formula;

  /// Ready to evaluate with the target's variables.
  late final CompiledFormula compiled;

  String get id => formula.id;

  Map<String, Object?> toJson() => {
    'target': target.name,
    'formula': formula.toJson(),
  };

  /// Strict: exactly `target` and `formula`; formula decoded strictly.
  static SystemFormula fromJson(Map<String, Object?> json) {
    if (json.length != 2 ||
        json['target'] is! String ||
        json['formula'] is! Map<String, Object?>) {
      throw const FormatException('Invalid system formula');
    }
    final target = FormulaTarget.values.firstWhere(
      (t) => t.name == json['target'],
      orElse: () => throw const FormatException('Unknown formula target'),
    );
    try {
      return SystemFormula(
        target: target,
        formula: SourcedFormula.fromJson(
          json['formula']! as Map<String, Object?>,
        ),
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid system formula: ${e.message}');
    }
  }
}
