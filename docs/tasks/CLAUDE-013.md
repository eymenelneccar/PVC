# Claude 013 — roller-shutter engine (plan task W2.1)

Owner request (2026-12-11), plan `docs/plan-world-class-2027.md` task W2.1
(reference «خطة تطبيق ورش PVC» §6.4, #43, #68). Numbered 013 because
CLAUDE-001..012 are used (main and other branches).

## Scope
packages/pvc_engine only, plus this file, docs/golden-cases.md and a note in
docs/handoff.md. apps/pvc_diamond is not touched. Branch
claude/shutter-engine from origin/main (ad1f047); push the branch only, no
merge into main.

## Formulas (box 195, slat 37), experimental
- slat length = W − 70
- slat count = ⌈rail ÷ 37⌉ + 1
- side guide rail = H − 195 (two per shutter)
- box profile = W − 20
- axle: one per shutter, slat length
- bottom (last) slat: one per shutter, slat length
- window below an integrated shutter = H − 195

## Deliver
1. `ShutterSystemDefinition` with version, source and approval for every
   number (70, 37, 195, 20, the +1, the axle and bottom-slat rules), and the
   fixture `experimentalShutter195`.
2. `ShutterDesign` (width, total height, quantity, kind integrated/external,
   operation side) → `calculateShutter` → pieces (2 rails, box profile, axle,
   N slats, bottom slat), the window height left under an integrated box,
   and motor / strap / end caps listed as not calculated.
3. `calculateWindowWithShutter`: an integrated shutter plus the window's
   columns at the remaining height, calculated by the unchanged
   `calculateGridWindow`.
4. Arabic rejection of widths ≤ 70 + minimum and heights ≤ 195 + minimum.
5. Golden-cases tool: roller shutters, plus doors (`calculateDoor`) and
   sliding windows (`calculateSlidingWindow`); two experimental shutter
   cases (and one sliding case) in test/golden.
6. Tests: both examples, slat count rounding (exact and not exact),
   rejections, determinism.

## Rules
Pure Dart, whole millimetres, no silent rounding, no eval, no change to
existing functions or models.dart; nothing described as approved or
production-ready. Dart 3.12.2 from Flutter 3.44.8.
