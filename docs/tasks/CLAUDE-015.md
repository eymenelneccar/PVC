# Claude 015 — authored formulas drive the grid calculation (plan task W1.4)

Owner request (2026-12-11), plan `docs/plan-world-class-2027.md` task W1.4.
Numbered 015 because CLAUDE-001..014 are used.

## Goal
`CatalogueSystem.formulas` (targets `sashSpan`, `mullionLength`, `sashGlass`,
`fixedGlass`, `cutLength`) were stored and validated but ignored by
`calculateGridWindow`. Make them drive the calculation, without changing any
existing calculation by a single byte.

## Scope
packages/pvc_engine only, plus this file, docs/golden-cases.md and a note in
docs/handoff.md. apps/pvc_diamond is not touched (its W1.5 needs are listed
in the handoff). No change to the meaning of an existing function and no
change to models.dart. No new targets for doors, shutters, shapes or
sliding. Branch claude/formulas-drive-calc from origin/main (7b015d2); push
the branch only, no merge into main.

## Deliver
1. `FormulaSet`: at most one formula per target; a missing target keeps the
   fixed numbers; two formulas for one target are refused (Arabic message).
2. An optional named parameter `formulas:` on `calculateGridWindow`. Without
   it the output is identical. With it each target evaluates its formula
   (`CompiledFormula.evaluateMillimetres` with the formula's own rounding
   policy) on the variables:
   - `sashSpan`, `mullionLength`, `fixedGlass`: `span`, `deductStart`,
     `deductEnd`
   - `sashGlass`: `sash`, `glassDeduction`
   - `cutLength`: `finished`, `weld`, `weldedEnds`
   Any `FormulaException` becomes a structured rejection for the cell or
   piece with an Arabic `messageAr`. No uncaught exception, no invented
   number.
3. The result says which targets used a formula (id, formulaVersion, source,
   evidence level) and which used the fixed numbers, and lists every
   rounding with its exact value.
4. `isProductionApproved` stays false while any formula in use is not
   `catalogueVerified` or `workshopVerified`.
5. `DesignSnapshot` gets an optional additive `formulas` field; old
   snapshots read as before; formula snapshots recalculate with their
   formulas. Decide whether `engineAlgorithmVersion` needs a bump (rule: no
   bump if the default path stays byte-identical).
6. Prove equivalence: formulas equal to the fixed numbers give the same
   result for every golden case and every existing grid test; golden tool
   support for formulas (case field and `--formulas`); at least one golden
   case calculated with formulas.
7. Extra tests: a formula that changes the result, a fraction under the
   exact policy, division by zero, unknown variable at build time,
   negative or zero result, determinism, snapshot round trip with formulas,
   an old snapshot without formulas.

## Acceptance
- `dart format --set-exit-if-changed lib test bin`, `dart analyze`,
  `dart test` pass; none of the 364 existing tests breaks (any edited old
  test is named with its line and reason).
- `dart run bin/golden.dart test/golden` matches every current and new case.
- Handoff note: files, commands with literal output, the
  `engineAlgorithmVersion` decision and reason, assumptions, what was not
  done, and what the app needs in W1.5.

## Rules
Pure Dart, no eval, whole millimetres, no silent rounding. No system or
formula is described as approved or production-ready. Dart 3.12.2 from
Flutter 3.44.8.
