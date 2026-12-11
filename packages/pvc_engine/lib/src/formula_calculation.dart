/// Authored formulas driving a calculation (plan W1.4).
///
/// A [FormulaSet] picks at most one [SystemFormula] per calculation target.
/// `calculateGridWindow(..., formulas: set)` then computes each target the
/// set covers with its formula and every other target with the fixed numbers
/// of the [SystemDefinition], exactly as without a set. The result carries a
/// [FormulaTrace]: which target used which formula (ID, version, source,
/// evidence), which used the fixed numbers, and every rounding with its exact
/// value. A formula that fails, or gives an impossible size, ends the
/// calculation with a [FormulaRejection] that has an Arabic message; no
/// number is invented.
///
/// Using formulas never approves anything: a calculation is production
/// approved only when every formula in its set is catalogue or workshop
/// verified (see `GridWindowCalculation.isProductionApproved`).
library;

import 'formula.dart';
import 'shapes.dart' show millimetrePolicyLabelAr;
import 'system_definition.dart';
import 'system_formulas.dart';

/// Targets a calculation can use, in their fixed order.
/// [FormulaTarget.experiment] is never one of them.
const calculationFormulaTargets = [
  FormulaTarget.sashSpan,
  FormulaTarget.mullionLength,
  FormulaTarget.sashGlass,
  FormulaTarget.fixedGlass,
  FormulaTarget.cutLength,
];

/// A [FormulaSet] that cannot be built. It is an [ArgumentError], so code
/// that already catches ArgumentError keeps working; [messageAr] is for the
/// editor.
final class FormulaSetException extends ArgumentError {
  FormulaSetException(super.message, this.messageAr, {this.target});

  final String messageAr;

  /// The target in conflict, when there is one.
  final FormulaTarget? target;
}

/// At most one formula per calculation target. Targets without a formula
/// keep the system's fixed numbers.
final class FormulaSet {
  /// Refuses two formulas for one target and any [FormulaTarget.experiment]
  /// formula ([FormulaSetException]). Order does not matter: the set keeps
  /// [calculationFormulaTargets] order.
  factory FormulaSet(Iterable<SystemFormula> formulas) {
    final byTarget = <FormulaTarget, SystemFormula>{};
    for (final f in formulas) {
      if (f.target == FormulaTarget.experiment) {
        throw FormulaSetException(
          'Formula ${f.id} is an experiment and cannot drive a calculation',
          'المعادلة ${f.id} تجربة حرة ولا تدخل في الحساب.',
          target: f.target,
        );
      }
      final other = byTarget[f.target];
      if (other != null) {
        throw FormulaSetException(
          'Two formulas for ${f.target.name}: ${other.id} and ${f.id}',
          'معادلتان لـ «${f.target.labelAr}»: ${other.id} و${f.id}. '
              'اختر معادلة واحدة لكل هدف.',
          target: f.target,
        );
      }
      byTarget[f.target] = f;
    }
    return FormulaSet._({
      for (final t in calculationFormulaTargets)
        if (byTarget.containsKey(t)) t: byTarget[t]!,
    });
  }

  /// The set of one catalogue system version: its authored formulas except
  /// [FormulaTarget.experiment] ones (lab trials, never calculated). Two
  /// formulas for one target throw [FormulaSetException].
  factory FormulaSet.fromSystemFormulas(List<SystemFormula> formulas) =>
      FormulaSet(formulas.where((f) => f.target != FormulaTarget.experiment));

  const FormulaSet._(this._byTarget);

  final Map<FormulaTarget, SystemFormula> _byTarget;

  /// The formula for [target], or null (fixed numbers).
  SystemFormula? operator [](FormulaTarget target) => _byTarget[target];

  /// Formulas in [calculationFormulaTargets] order.
  List<SystemFormula> get formulas => List.unmodifiable(_byTarget.values);

  bool get isEmpty => _byTarget.isEmpty;

  /// True when every formula is catalogue or workshop verified (true for an
  /// empty set).
  bool get allVerified =>
      _byTarget.values.every((f) => f.formula.provenance.isVerified);

  /// JSON list of [SystemFormula] objects, in target order.
  List<Object?> toJson() => [for (final f in _byTarget.values) f.toJson()];

  /// Strict: a list of [SystemFormula] JSON objects. Bad entries, an
  /// experiment formula or two formulas for one target throw
  /// [FormatException].
  static FormulaSet fromJson(Object? json) {
    if (json is! List<Object?>) {
      throw const FormatException('Formula set must be a list');
    }
    final formulas = <SystemFormula>[];
    for (final e in json) {
      if (e is! Map<String, Object?>) {
        throw const FormatException('Formula set entry must be an object');
      }
      formulas.add(SystemFormula.fromJson(e));
    }
    try {
      return FormulaSet(formulas);
    } on FormulaSetException catch (e) {
      throw FormatException('Invalid formula set: ${e.message}');
    }
  }
}

/// Formulas that give exactly the fixed-number results (W1.4 equivalence):
/// `span - deductStart - deductEnd` for sash, mullion and fixed glass,
/// `sash - 2*glassDeduction` for sash glass and
/// `finished + weld*weldedEnds` for the cut. They prove the formula path;
/// they are not a source of manufacturing numbers, and [provenance] should
/// say so (an assumption by default).
FormulaSet fixedNumberEquivalentFormulas({
  Provenance provenance = const Provenance(
    source: 'Engine equivalence formulas (W1.4)',
    evidence: EvidenceLevel.assumption,
    note: 'Same arithmetic as the fixed SystemDefinition numbers.',
  ),
}) {
  SystemFormula f(FormulaTarget target, String id, String expression) =>
      SystemFormula(
        target: target,
        formula: SourcedFormula(
          id: id,
          expression: expression,
          resultUnit: FormulaUnit.mm,
          provenance: provenance,
        ),
      );
  const span = 'span - deductStart - deductEnd';
  return FormulaSet([
    f(FormulaTarget.sashSpan, 'equivalent.sashSpan', span),
    f(FormulaTarget.mullionLength, 'equivalent.mullionLength', span),
    f(
      FormulaTarget.sashGlass,
      'equivalent.sashGlass',
      'sash - 2*glassDeduction',
    ),
    f(FormulaTarget.fixedGlass, 'equivalent.fixedGlass', span),
    f(
      FormulaTarget.cutLength,
      'equivalent.cutLength',
      'finished + weld*weldedEnds',
    ),
  ]);
}

// ------------------------------------------------------------- rejection

/// Why a formula result was refused.
enum FormulaRejectionKind {
  /// The formula itself failed ([FormulaRejection.formulaError] says how:
  /// division by zero, a fraction under `exact`, out of range...).
  formulaError,

  /// The whole-mm result is zero or negative.
  notPositive,

  /// The result is larger than what it is cut from (sash, mullion or fixed
  /// glass larger than its span, sash glass larger than its sash).
  exceedsLimit,

  /// The cut length is shorter than the finished length.
  shorterThanFinished,
}

/// A formula could not produce a usable size for one cell or piece. The
/// calculation stops; nothing is guessed.
final class FormulaRejection implements Exception {
  const FormulaRejection({
    required this.kind,
    required this.target,
    required this.formulaId,
    required this.formulaVersion,
    required this.location,
    required this.locationAr,
    this.formulaError,
    this.resultMm,
    this.limitMm,
  });

  final FormulaRejectionKind kind;
  final FormulaTarget target;
  final String formulaId;
  final int formulaVersion;

  /// Where, in English (e.g. `cell (1, 0) sash width`) and Arabic.
  final String location;
  final String locationAr;

  /// The formula's own error, for [FormulaRejectionKind.formulaError].
  final FormulaException? formulaError;

  /// The whole-mm result, when the formula produced one.
  final int? resultMm;

  /// The bound it broke, for [FormulaRejectionKind.exceedsLimit] (the span
  /// or sash) and [FormulaRejectionKind.shorterThanFinished] (the finished
  /// length).
  final int? limitMm;

  String get message => switch (kind) {
    FormulaRejectionKind.formulaError =>
      'Formula $formulaId (${target.name}) at $location: '
          '${formulaError?.message}',
    FormulaRejectionKind.notPositive =>
      'Formula $formulaId (${target.name}) at $location gives $resultMm mm',
    FormulaRejectionKind.exceedsLimit =>
      'Formula $formulaId (${target.name}) at $location gives $resultMm mm, '
          'more than $limitMm mm',
    FormulaRejectionKind.shorterThanFinished =>
      'Formula $formulaId (${target.name}) at $location gives $resultMm mm, '
          'shorter than the finished $limitMm mm',
  };

  /// Arabic message for the designer and the formula editor.
  String get messageAr {
    final head =
        'المعادلة $formulaId («${target.labelAr}»، الإصدار '
        '$formulaVersion) في $locationAr';
    return switch (kind) {
      FormulaRejectionKind.formulaError => '$head: ${formulaError?.messageAr}',
      FormulaRejectionKind.notPositive =>
        '$head أعطت $resultMm مم، والمقاس يجب أن يكون موجباً.',
      FormulaRejectionKind.exceedsLimit =>
        '$head أعطت $resultMm مم، وهذا أكبر من $limitMm مم.',
      FormulaRejectionKind.shorterThanFinished =>
        '$head أعطت $resultMm مم، وهذا أقصر من الطول بعد التجميع '
            '$limitMm مم.',
    };
  }

  @override
  String toString() => 'FormulaRejection(${kind.name}): $message';
}

// ------------------------------------------------------------------ trace

/// How one calculation target was computed.
final class FormulaTargetTrace {
  const FormulaTargetTrace({
    required this.target,
    required this.formula,
    required this.evaluations,
  });

  final FormulaTarget target;

  /// The formula used (ID, expression, version, provenance), or null when
  /// the system's fixed numbers were used.
  final SourcedFormula? formula;

  /// How many sizes of this target the design needed (0 = none).
  final int evaluations;

  bool get usesFormula => formula != null;
}

/// One whole-mm rounding made by a formula's declared policy.
final class FormulaRounding {
  const FormulaRounding({
    required this.target,
    required this.formulaId,
    required this.location,
    required this.locationAr,
    required this.exactMm,
    required this.mm,
    required this.policy,
  });

  final FormulaTarget target;
  final String formulaId;
  final String location;
  final String locationAr;

  /// The exact result before rounding.
  final Rational exactMm;
  final int mm;
  final MillimetrePolicy policy;

  /// Arabic line for the cut sheet.
  String get noteAr =>
      '$locationAr: ${exactMm.toDecimalString()} مم '
      '(${exactMm.isInteger ? '' : 'الدقيق $exactMm، '}'
      'المعادلة $formulaId) قُرّب إلى $mm مم '
      '(${millimetrePolicyLabelAr(policy)}).';
}

/// What a formula-path calculation used, for the cut sheet and the
/// snapshot. Present only on results computed with a [FormulaSet].
final class FormulaTrace {
  FormulaTrace({
    required List<FormulaTargetTrace> targets,
    required List<FormulaRounding> roundings,
  }) : targets = List.unmodifiable(targets),
       roundings = List.unmodifiable(roundings) {
    final seen = [for (final t in targets) t.target];
    if (seen.length != calculationFormulaTargets.length ||
        !seen.indexed.every((e) => e.$2 == calculationFormulaTargets[e.$1])) {
      throw ArgumentError('A trace lists every calculation target in order');
    }
  }

  /// One entry per [calculationFormulaTargets], in that order.
  final List<FormulaTargetTrace> targets;

  /// Every rounding, in calculation order (repeats of the same size at the
  /// same place are listed once).
  final List<FormulaRounding> roundings;

  FormulaTargetTrace operator [](FormulaTarget target) =>
      targets.firstWhere((t) => t.target == target);

  /// True when every formula in the set is catalogue or workshop verified.
  bool get allFormulasVerified => targets.every(
    (t) => t.formula == null || t.formula!.provenance.isVerified,
  );

  /// Arabic lines: per target, formula or fixed numbers, then roundings.
  List<String> get notesAr => [
    for (final t in targets)
      if (t.formula case final f?)
        '«${t.target.labelAr}»: بالمعادلة ${f.id} (الإصدار '
            '${f.formulaVersion}، ${evidenceLabelAr(f.provenance.evidence)}: '
            '${f.provenance.source})'
            '${t.evaluations == 0 ? '، لم يحتجها هذا التصميم' : ''}.'
      else
        '«${t.target.labelAr}»: بالأرقام الثابتة للنظام'
            '${t.evaluations == 0 ? '، لم يحتجها هذا التصميم' : ''}.',
    for (final r in roundings) 'تقريب: ${r.noteAr}',
  ];

  Map<String, Object?> toJson() => {
    'targets': [
      for (final t in targets)
        {
          'target': t.target.name,
          'formula': t.formula?.toJson(),
          'evaluations': t.evaluations,
        },
    ],
    'roundings': [
      for (final r in roundings)
        {
          'target': r.target.name,
          'formulaId': r.formulaId,
          'location': r.location,
          'locationAr': r.locationAr,
          'exactMm': r.exactMm.toString(),
          'mm': r.mm,
          'policy': r.policy.name,
        },
    ],
  };

  /// Strict reader; throws [FormatException].
  static FormulaTrace fromJson(Object? json) {
    Never bad(String what) =>
        throw FormatException('Invalid formula trace: $what');
    Map<String, Object?> obj(Object? v, Set<String> keys, String what) {
      if (v is! Map<String, Object?> ||
          v.length != keys.length ||
          !v.keys.toSet().containsAll(keys)) {
        bad(what);
      }
      return v;
    }

    T field<T>(Map<String, Object?> o, String k) =>
        o[k] is T ? o[k] as T : bad(k);
    FormulaTarget target(Map<String, Object?> o) => FormulaTarget.values
        .firstWhere((t) => t.name == o['target'], orElse: () => bad('target'));

    final root = obj(json, {'targets', 'roundings'}, 'root');
    try {
      return FormulaTrace(
        targets: [
          for (final e in field<List<Object?>>(root, 'targets'))
            (() {
              final o = obj(e, {'target', 'formula', 'evaluations'}, 'target');
              final f = o['formula'];
              final evaluations = field<int>(o, 'evaluations');
              if (evaluations < 0) bad('evaluations');
              return FormulaTargetTrace(
                target: target(o),
                formula: f == null
                    ? null
                    : SourcedFormula.fromJson(
                        field<Map<String, Object?>>(o, 'formula'),
                      ),
                evaluations: evaluations,
              );
            })(),
        ],
        roundings: [
          for (final e in field<List<Object?>>(root, 'roundings'))
            (() {
              final o = obj(e, {
                'target',
                'formulaId',
                'location',
                'locationAr',
                'exactMm',
                'mm',
                'policy',
              }, 'rounding');
              final parts = field<String>(o, 'exactMm').split('/');
              final Rational exact;
              try {
                exact = parts.length == 1
                    ? Rational(BigInt.parse(parts[0]))
                    : parts.length == 2
                    ? Rational(BigInt.parse(parts[0]), BigInt.parse(parts[1]))
                    : bad('exactMm');
              } on FormatException {
                bad('exactMm');
              } on ArgumentError {
                bad('exactMm');
              }
              return FormulaRounding(
                target: target(o),
                formulaId: field<String>(o, 'formulaId'),
                location: field<String>(o, 'location'),
                locationAr: field<String>(o, 'locationAr'),
                exactMm: exact,
                mm: field<int>(o, 'mm'),
                policy: MillimetrePolicy.values.firstWhere(
                  (p) => p.name == o['policy'],
                  orElse: () => bad('policy'),
                ),
              );
            })(),
        ],
      );
    } on ArgumentError catch (e) {
      bad('${e.message}');
    }
  }
}
