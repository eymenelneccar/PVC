import 'calculation.dart';
import 'formula.dart';
import 'system_definition.dart';
import 'system_formulas.dart';

/// A measured case a system version must reproduce (roadmap B3; PDF §9.1
/// "every formula has a linked test"). Inputs and the expected result are
/// whole millimetres. Which inputs exist depends on [target]:
/// - sashSpan, mullionLength, fixedGlass: [spanMm], [start], [end]
/// - sashGlass: [sashMm]
/// - cutLength: [finishedMm], [weldedEnds] (0, 1 or 2)
final class GoldenExample {
  GoldenExample({
    required this.id,
    required this.target,
    required this.expectedMm,
    required this.provenance,
    this.spanMm,
    this.start,
    this.end,
    this.sashMm,
    this.finishedMm,
    this.weldedEnds,
    this.noteAr = '',
  }) {
    if (!RegExp(r'^[A-Za-z0-9_.-]{1,100}$').hasMatch(id)) {
      throw ArgumentError.value(id, 'id', 'Invalid example ID');
    }
    void mm(int? v, String name) {
      if (v != null && (v <= 0 || v > 100000)) {
        throw ArgumentError.value(v, name, 'Must be 1..100000 mm');
      }
    }

    mm(expectedMm, 'expectedMm');
    mm(spanMm, 'spanMm');
    mm(sashMm, 'sashMm');
    mm(finishedMm, 'finishedMm');
    final spanShape = spanMm != null && start != null && end != null;
    final ok = switch (target) {
      FormulaTarget.sashSpan ||
      FormulaTarget.mullionLength ||
      FormulaTarget.fixedGlass =>
        spanShape && sashMm == null && finishedMm == null && weldedEnds == null,
      FormulaTarget.sashGlass =>
        sashMm != null &&
            spanMm == null &&
            start == null &&
            end == null &&
            finishedMm == null &&
            weldedEnds == null,
      FormulaTarget.cutLength =>
        finishedMm != null &&
            weldedEnds != null &&
            weldedEnds! >= 0 &&
            weldedEnds! <= 2 &&
            spanMm == null &&
            start == null &&
            end == null &&
            sashMm == null,
      FormulaTarget.experiment => false,
    };
    if (!ok) {
      throw ArgumentError('Inputs do not match target ${target.name}');
    }
  }

  final String id;
  final FormulaTarget target;
  final int expectedMm;
  final Provenance provenance;
  final int? spanMm;
  final BoundaryKind? start;
  final BoundaryKind? end;
  final int? sashMm;
  final int? finishedMm;
  final int? weldedEnds;
  final String noteAr;

  /// Values for an authored formula of [target], taken from [system].
  /// Throws [StateError] when the system lacks a needed deduction.
  Map<String, Object> variablesFor(SystemDefinition system) {
    int fixed(BoundaryKind b) {
      final d = b == BoundaryKind.frame
          ? system.fixedGlassDeductionAtFrame
          : system.fixedGlassDeductionAtMullion;
      if (d == null) throw StateError('fixed-glass deduction is unknown');
      return d.mm;
    }

    return switch (target) {
      FormulaTarget.sashSpan => {
        'span': spanMm!,
        'deductStart': system.sashDeduction(start!),
        'deductEnd': system.sashDeduction(end!),
      },
      FormulaTarget.mullionLength => {
        'span': spanMm!,
        'deductStart': system.mullionDeduction(start!),
        'deductEnd': system.mullionDeduction(end!),
      },
      FormulaTarget.fixedGlass => {
        'span': spanMm!,
        'deductStart': fixed(start!),
        'deductEnd': fixed(end!),
      },
      FormulaTarget.sashGlass => {
        'sash': sashMm!,
        'glassDeduction': system.sashGlassDeductionPerSide.mm,
      },
      FormulaTarget.cutLength => {
        'finished': finishedMm!,
        'weld': system.weldAllowancePerWeldedEnd.mm,
        'weldedEnds': weldedEnds!,
      },
      FormulaTarget.experiment => throw StateError('No experiment examples'),
    };
  }

  /// The result of the version's deductions (today's manufacturing rules).
  int deductionResult(SystemDefinition system) {
    final v = variablesFor(system);
    int i(String k) => v[k]! as int;
    return switch (target) {
      FormulaTarget.sashSpan => sashFinishedSpan(
        system,
        spanMm: spanMm!,
        start: start!,
        end: end!,
      ),
      FormulaTarget.mullionLength => mullionFinishedLength(
        system,
        spanMm: spanMm!,
        start: start!,
        end: end!,
      ),
      FormulaTarget.fixedGlass => i('span') - i('deductStart') - i('deductEnd'),
      FormulaTarget.sashGlass => i('sash') - 2 * i('glassDeduction'),
      FormulaTarget.cutLength => i('finished') + i('weld') * i('weldedEnds'),
      FormulaTarget.experiment => throw StateError('No experiment examples'),
    };
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'target': target.name,
    'inputs': {
      'spanMm': ?spanMm,
      'start': ?start?.name,
      'end': ?end?.name,
      'sashMm': ?sashMm,
      'finishedMm': ?finishedMm,
      'weldedEnds': ?weldedEnds,
    },
    'expectedMm': expectedMm,
    'noteAr': noteAr,
    'provenance': {
      'source': provenance.source,
      'evidence': provenance.evidence.name,
      'note': provenance.note,
    },
  };

  /// Strict: exact keys; inputs must match the target.
  static GoldenExample fromJson(Map<String, Object?> json) {
    const keys = {
      'id',
      'target',
      'inputs',
      'expectedMm',
      'noteAr',
      'provenance',
    };
    if (json.length != keys.length || !json.keys.toSet().containsAll(keys)) {
      throw const FormatException('Invalid example keys');
    }
    T f<T>(Map<String, Object?> o, String k) =>
        o[k] is T ? o[k] as T : throw FormatException('Invalid $k');
    final inputs = f<Map<String, Object?>>(json, 'inputs');
    const inputKeys = {
      'spanMm',
      'start',
      'end',
      'sashMm',
      'finishedMm',
      'weldedEnds',
    };
    if (!inputKeys.containsAll(inputs.keys)) {
      throw const FormatException('Unknown example input');
    }
    BoundaryKind? boundary(String k) => inputs[k] == null
        ? null
        : BoundaryKind.values.firstWhere(
            (b) => b.name == inputs[k],
            orElse: () => throw FormatException('Invalid $k'),
          );
    final p = f<Map<String, Object?>>(json, 'provenance');
    if (p.length != 3) throw const FormatException('Invalid provenance');
    try {
      return GoldenExample(
        id: f<String>(json, 'id'),
        target: FormulaTarget.values.firstWhere(
          (t) => t.name == json['target'],
          orElse: () => throw const FormatException('Invalid target'),
        ),
        expectedMm: f<int>(json, 'expectedMm'),
        noteAr: f<String>(json, 'noteAr'),
        spanMm: f<int?>(inputs, 'spanMm'),
        start: boundary('start'),
        end: boundary('end'),
        sashMm: f<int?>(inputs, 'sashMm'),
        finishedMm: f<int?>(inputs, 'finishedMm'),
        weldedEnds: f<int?>(inputs, 'weldedEnds'),
        provenance: Provenance(
          source: f<String>(p, 'source'),
          evidence: EvidenceLevel.values.firstWhere(
            (e) => e.name == p['evidence'],
            orElse: () => throw const FormatException('Invalid evidence'),
          ),
          note: f<String>(p, 'note'),
        ),
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid example: ${e.message}');
    }
  }
}

/// One example checked against one rule (the deductions or one formula).
final class ExampleCheck {
  const ExampleCheck({
    required this.example,
    required this.rule,
    required this.actualMm,
    required this.problem,
  });
  final GoldenExample example;

  /// `deductions` or the authored formula ID.
  final String rule;
  final int? actualMm;

  /// Why it could not be computed (e.g. unknown deduction), if so.
  final String? problem;

  bool get passed => problem == null && actualMm == example.expectedMm;
}

/// The targets an approvable system must cover with examples.
const requiredExampleTargets = {
  FormulaTarget.sashSpan,
  FormulaTarget.mullionLength,
  FormulaTarget.sashGlass,
};

/// Runs every example against [system]'s deductions and against every
/// authored formula with the same target.
List<ExampleCheck> checkExamples(
  SystemDefinition system,
  List<GoldenExample> examples,
  List<SystemFormula> formulas,
) {
  final out = <ExampleCheck>[];
  for (final ex in examples) {
    try {
      out.add(
        ExampleCheck(
          example: ex,
          rule: 'deductions',
          actualMm: ex.deductionResult(system),
          problem: null,
        ),
      );
    } on Object catch (e) {
      out.add(
        ExampleCheck(
          example: ex,
          rule: 'deductions',
          actualMm: null,
          problem: e is EngineRejection ? e.message : '$e',
        ),
      );
    }
    for (final f in formulas.where((f) => f.target == ex.target)) {
      try {
        final r = f.compiled.evaluateMillimetres(
          ex.variablesFor(system),
          policy: f.formula.rounding,
        );
        out.add(
          ExampleCheck(example: ex, rule: f.id, actualMm: r.mm, problem: null),
        );
      } on Object catch (e) {
        out.add(
          ExampleCheck(
            example: ex,
            rule: f.id,
            actualMm: null,
            problem: e is FormulaException ? e.messageAr : '$e',
          ),
        );
      }
    }
  }
  return List.unmodifiable(out);
}

// ------------------------------------------------------- reference examples

const _pdfP12 = Provenance(
  source: 'خطة-تطبيق-ورش-PVC.pdf, section 6.1 (page 12 of 74)',
  evidence: EvidenceLevel.referenceDocument,
  note: 'PDWin Ekstra figures; not checked against workshop cuts.',
);

const _f = BoundaryKind.frame;
const _m = BoundaryKind.mullion;

GoldenExample _span(
  String id,
  FormulaTarget t,
  int span,
  BoundaryKind a,
  BoundaryKind b,
  int expected,
  String note,
) => GoldenExample(
  id: id,
  target: t,
  spanMm: span,
  start: a,
  end: b,
  expectedMm: expected,
  provenance: _pdfP12,
  noteAr: note,
);

/// The verification table of the reference PDF (§6.1, p.12) for the
/// Atlantik 750 sample: nine published cases, eleven numeric checks.
final atlantik750ReferenceExamples = List<GoldenExample>.unmodifiable([
  _span(
    'pdf12.tilt600',
    FormulaTarget.sashSpan,
    600,
    _f,
    _f,
    532,
    'قلاب 600 × 600',
  ),
  _span(
    'pdf12.sash750',
    FormulaTarget.sashSpan,
    750,
    _f,
    _m,
    703,
    'ضلفة 750 بين حلق وقاطع',
  ),
  _span(
    'pdf12.mullion1500',
    FormulaTarget.mullionLength,
    1500,
    _f,
    _f,
    1422,
    'قاطع 1500 بين حلقين',
  ),
  _span(
    'pdf12.mullion750',
    FormulaTarget.mullionLength,
    750,
    _f,
    _m,
    693,
    'قاطع 750 بين حلق وقاطع',
  ),
  _span(
    'pdf12.sash1100w',
    FormulaTarget.sashSpan,
    1100,
    _m,
    _m,
    1074,
    'ضلفة 1100 × 450 (العرض)',
  ),
  _span(
    'pdf12.sash450h',
    FormulaTarget.sashSpan,
    450,
    _f,
    _m,
    403,
    'ضلفة 1100 × 450 (الارتفاع)',
  ),
  GoldenExample(
    id: 'pdf12.glass1074',
    target: FormulaTarget.sashGlass,
    sashMm: 1074,
    expectedMm: 944,
    provenance: _pdfP12,
    noteAr: 'زجاج الضلفة السابقة (العرض)',
  ),
  GoldenExample(
    id: 'pdf12.glass403',
    target: FormulaTarget.sashGlass,
    sashMm: 403,
    expectedMm: 273,
    provenance: _pdfP12,
    noteAr: 'زجاج الضلفة السابقة (الارتفاع)',
  ),
  _span(
    'pdf12.sash600mm',
    FormulaTarget.sashSpan,
    600,
    _m,
    _m,
    574,
    'ضلفة 600 بين قاطعين',
  ),
  _span(
    'pdf12.mullion1100',
    FormulaTarget.mullionLength,
    1100,
    _m,
    _m,
    1064,
    'قاطع 1100 بين قاطعين',
  ),
  _span(
    'pdf12.sash1000w',
    FormulaTarget.sashSpan,
    1000,
    _f,
    _m,
    953,
    'ضلفة 1000 × 500 (العرض)',
  ),
  _span(
    'pdf12.sash500h',
    FormulaTarget.sashSpan,
    500,
    _m,
    _m,
    474,
    'ضلفة 1000 × 500 (الارتفاع)',
  ),
]);
