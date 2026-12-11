import 'catalogue.dart';
import 'formula_calculation.dart';
import 'golden_examples.dart';
import 'models.dart';
import 'system_formulas.dart';

/// What saving one authored formula into a system version would do, and
/// whether it is allowed (W1.5: a formula whose examples fail is never
/// saved).
///
/// Saving keeps at most one formula per calculation target: a candidate for
/// a calculation target replaces the formula already there (and any formula
/// with the same ID). Experiment formulas only replace the same ID.
final class FormulaSaveCheck {
  const FormulaSaveCheck._({
    required this.candidate,
    required this.proposed,
    required this.replaced,
    required this.checks,
    required this.blockedAr,
    required this.warningAr,
  });

  final SystemFormula candidate;

  /// The version's full formula list after the save.
  final List<SystemFormula> proposed;

  /// Formulas the save removes (same ID or same calculation target).
  final List<SystemFormula> replaced;

  /// The candidate run against every example of its target.
  final List<ExampleCheck> checks;

  /// Why the save is refused, in Arabic; null when it is allowed.
  final String? blockedAr;

  /// Allowed, but worth saying (for example: no examples for this target).
  final String? warningAr;

  bool get canSave => blockedAr == null;
  int get passedCount => checks.where((c) => c.passed).length;
  int get failedCount => checks.length - passedCount;
}

/// Checks [candidate] against [system] without changing anything.
FormulaSaveCheck checkFormulaSave(
  CatalogueSystem system,
  SystemFormula candidate,
) {
  final replaced = [
    for (final f in system.formulas)
      if (f.id == candidate.id ||
          (candidate.target != FormulaTarget.experiment &&
              f.target == candidate.target))
        f,
  ];
  final proposed = [
    for (final f in system.formulas)
      if (!replaced.contains(f)) f,
    candidate,
  ];
  final checks = [
    for (final c in checkExamples(system.definition, system.examples, [
      candidate,
    ]))
      if (c.rule == candidate.id) c,
  ];

  String? blocked;
  String? warning;
  if (system.definition.reference.approval == FormulaApproval.approved) {
    blocked =
        'الإصدار ${system.version} معتمد ومجمّد. أنشئ إصداراً جديداً للتعديل.';
  } else {
    try {
      FormulaSet.fromSystemFormulas(proposed);
    } on FormulaSetException catch (e) {
      blocked = e.messageAr;
    }
  }
  final failed = checks.where((c) => !c.passed).length;
  if (blocked == null && failed > 0) {
    blocked =
        'لا تُحفظ المعادلة: $failed من ${checks.length} '
        '${checks.length == 1 ? 'مثال لا يطابق' : 'أمثلة لا تطابق'} '
        'النتيجة المتوقعة.';
  }
  if (blocked == null &&
      checks.isEmpty &&
      candidate.target != FormulaTarget.experiment) {
    warning =
        'لا توجد أمثلة لـ «${candidate.target.labelAr}» في هذا الإصدار؛ '
        'المعادلة تُحفظ دون فحص. أضف أمثلة قبل الاعتماد.';
  }
  return FormulaSaveCheck._(
    candidate: candidate,
    proposed: List.unmodifiable(proposed),
    replaced: List.unmodifiable(replaced),
    checks: List.unmodifiable(checks),
    blockedAr: blocked,
    warningAr: warning,
  );
}

/// Thrown by [WorkshopCatalogueFormulaEditing.putCheckedFormula] when the
/// check refuses the save.
final class FormulaSaveRefused implements Exception {
  const FormulaSaveRefused(this.check);
  final FormulaSaveCheck check;
  String get messageAr => check.blockedAr!;
  @override
  String toString() => 'FormulaSaveRefused: ${check.blockedAr}';
}

extension WorkshopCatalogueFormulaEditing on WorkshopCatalogue {
  /// Saves [formula] into version [key] only when [checkFormulaSave]
  /// allows it, replacing the formula of the same target. Throws
  /// [FormulaSaveRefused] otherwise, and [ArgumentError] for an unknown
  /// version.
  WorkshopCatalogue putCheckedFormula(
    SystemVersionKey key,
    SystemFormula formula,
  ) {
    final target = system(key.systemId, key.version);
    if (target == null) throw ArgumentError('Unknown system version $key');
    final check = checkFormulaSave(target, formula);
    if (!check.canSave) throw FormulaSaveRefused(check);
    var next = this;
    for (final f in check.replaced) {
      next = next.removeFormula(key, f.id);
    }
    return next.putFormula(key, formula);
  }
}
