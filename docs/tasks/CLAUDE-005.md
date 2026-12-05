# Claude 005 — golden examples per system version (roadmap B3)

Reference: plan PDF §9.1 ("every formula has a version, a linked test and a
reviewer"), §6.1 verification table (Atlantik 750, p.12), roadmap B3 ("every
system carries its golden examples; not approved unless they pass") and B10
(separate experimental from approved).

## Scope
packages/pvc_engine only. Additive; existing designs and calculations
unchanged.

## Deliver
1. `GoldenExample`: a measured case with its source — target (sash span,
   mullion length, sash glass, fixed glass, cut length), inputs in whole mm,
   expected whole-mm result.
2. Verification of one system version: every example against the version's
   deductions AND against each authored formula of the same target, with a
   per-example report (expected, actual, pass/fail, why).
3. Examples stored per version (catalogue format 4, migration 1/2/3 -> 4),
   copied to new versions and clones.
4. Approval gate: a version can be approved only when all formula values are
   verified, it has examples covering sash span, mullion length and sash
   glass, and every example passes (deductions and authored formulas).
   Approval records who approved; nothing else becomes approved implicitly.
5. The nine PDF p.12 verification examples as a reference set; the
   experimental Atlantik fixture must pass all of them (and still is not
   approvable, since its values are unverified).

## Acceptance
Format/analyze/tests clean; app analyze/tests still pass; handoff documents
the contract and what Codex needs for the UI.
