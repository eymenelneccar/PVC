# Claude 014 — special shapes (plan task W2.3)

Owner request (2026-12-11), plan `docs/plan-world-class-2027.md` task W2.3
(reference «خطة تطبيق ورش PVC» §6.5). Numbered 014 because CLAUDE-001..013
are used.

## Scope
packages/pvc_engine only, plus this file, docs/golden-cases.md and a note in
docs/handoff.md. apps/pvc_diamond is not touched. Branch
claude/special-shapes from origin/main (4ea2c34); push the branch only, no
merge into main.

## Formulas (§6.5, geometry confirmed by the owner; manufacturing experimental)
- θ = arctan(h ÷ w)
- vertical / slanted cut = (90 + θ) ÷ 2
- horizontal / slanted cut = (180 − θ) ÷ 2
- gable apex = (180 − 2θ) ÷ 2
- slanted side = √(w² + h²)

Examples that must pass (experimental golden cases):
- octagon h = 400, w = 350: θ 48.8°, cuts 69.4° and 65.6°, side 531.5
- gable h = 250, w = 600: θ 22.6°, cuts 56.3° and 67.4°, side 650

## Contract decisions (additive only)
1. A new tenth-of-a-degree angle type for shapes only; `SourcedAngle` and
   `CutPiece` are not changed. A shared-contract change is proposed in
   docs/handoff.md, not made.
2. Lengths are not whole: return the exact value plus the length rounded
   by an explicit `MillimetrePolicy`; no silent rounding; the report says
   which lengths are rounded.

## Deliver
1. Outer-frame polygon model: rectangle with cut corner(s), octagon, gable
   (centred or offset apex), trapezoid, triangle. Whole-mm inputs; reject
   negative/zero sides and self-intersection.
2. `calculateShapedFrame`: frame pieces per side with outer-edge length
   (stated assumption), two tenth-degree angles, hand (left/right) and an
   Arabic position label; grouped and sorted like the rest of the engine.
3. Cut order by angle (#65).
4. Shaped glass template: frame polygon inset by a deduction passed in as a
   sourced value (no invented number); real area, bounding rectangle and
   perimeter (#79); «غير محسوب» without a deduction.
5. Sashes inside shapes: explicit `unsupportedGeometry` rejection in Arabic.
6. Part 2 only if time remains: arc over a rectangle, full circle (bent
   profile, arc length on the outer edge, experimental).
7. Golden tool: new product `shapedFrame`, two experimental cases citing
   §6.5.
8. Tests: both examples, symmetry, left vs right single corner mirrored,
   interior angle sum, invalid input, determinism, declared rounding with
   the exact value kept.

## Rules
Pure Dart, no eval, no change to existing functions or models.dart; nothing
described as approved or production-ready. Dart 3.12.2 from Flutter 3.44.8.
