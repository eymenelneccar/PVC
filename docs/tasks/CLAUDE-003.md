# Claude 003 — versioned JSON for designs, formulas and results

Roadmap: docs/roadmap-world-class.md task A4 (enables A1/A3 persistence).

## Scope
packages/pvc_engine only. Additive: no existing API changes.

## Deliver
1. `engineContractVersion` constant; every top-level document carries it.
2. Deterministic `toJson` (fixed key order, integers only, enums by name) and
   strict `fromJson` (rejects unknown versions, missing/mistyped fields and
   unknown enum names with `FormatException`; never guesses defaults).
3. Covered types: SystemReference, Provenance, SystemDefinition (full formula
   snapshot), GridWindowDesign, GridWindowCalculation (pieces, glass, cells,
   not-calculated materials).
4. `DesignSnapshot` = design + system snapshot + optional result: what a saved
   order stores so later catalogue edits never change historical orders.
5. Tests: round trips, byte-identical re-encoding, rejection of bad input,
   recalculating from a restored snapshot reproduces the stored result.

## Acceptance
dart format/analyze/test clean; app still passes; handoff updated.
