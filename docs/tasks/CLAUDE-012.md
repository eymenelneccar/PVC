# Claude 012 — golden cases tool (engine)

Owner request (2026-12-11): make entering a real workshop example and
comparing it with the engine a one-step job, so any millimetre error is found
before a formula is relied on.

Numbered 012 because CLAUDE-009..011 already exist on other branches.

## Scope
packages/pvc_engine only, plus this file, docs/golden-cases.md and a note in
docs/handoff.md. apps/pvc_diamond is not touched. Branch claude/golden-cases
from main; no push, no merge.

## Deliver
1. Strict, versioned JSON format (`pvc-diamond-golden-case`, version 1):
   system id/version, source (workshop/catalogue/referenceDocument, name,
   page), evidence (experimental/catalogueVerified/workshopVerified), design
   (width, height, columns → rows with opening per cell), expected cut pieces
   (role, cut length mm, two angles, quantity per window), expected glass
   (width, height, quantity), optional note.
2. Strict loader: unknown keys, wrong types, fractional or non-positive mm,
   sums that do not add up → FormatException with an Arabic message naming
   the field.
3. Comparer: runs calculateGridWindow; reports per piece expected / engine /
   difference in mm, missing and extra pieces, and glass differences.
4. Unsupported instead of guessing: doors (no path on main), unknown system,
   any EngineRejection (e.g. fixed glass with no deduction) → «غير مدعوم».
5. bin/golden.dart: file or folder → Arabic summary; exit 0 only when every
   case matches.
6. test/golden/: three Atlantik 750 cases, all `experimental`.
7. Tests: load, every corruption, exact match, 1 mm difference, unsupported,
   glass difference.

## Rules
Pure Dart engine (file reading only in bin/). Integer millimetres, no silent
rounding, no eval. models.dart and existing behaviour unchanged. Nothing is
labelled production-ready or workshop-verified.
