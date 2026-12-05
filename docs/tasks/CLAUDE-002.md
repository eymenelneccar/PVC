# Claude 002 — multi-cell windows (mullions and transoms)

Roadmap: PLAN.md phase 2 (dimension constraints) and phase 3 (piece dimensions).
Prerequisite: CLAUDE-001 committed (9e80668).

## Scope
Only packages/pvc_engine plus a completion note in docs/handoff.md. Additive
API only: `WindowDesign`, `calculateRectangularWindow` and the existing
`RejectionReason` values must keep working for the app unchanged.

## Deliver
1. A grid design: the outer frame is split into columns by full-height
   vertical mullions; each column may be split into rows by transoms that run
   between that column's side boundaries. Column widths and row heights are
   measured to frame outer edges / mullion centre lines and must sum exactly
   to the outer size.
2. Each cell is fixed or a single sash (hinged left/right, tilt).
3. Use the existing per-boundary deductions (sash and mullion, at frame or at
   mullion). Fixed glass at a mullion needs its own sourced deduction; if it is
   missing the design is rejected, never estimated.
4. Output grouped, deterministically ordered cut pieces (frame, mullion, sash),
   grouped glass panes, and per-cell results for drawing.
5. Golden tests from the reference PDF (p.12): 750 frame-to-mullion sash = 703,
   1500 mullion between frames = 1422, 750 transom frame-to-mullion = 693,
   1100 x 450 sash between mullions = 1074 x 403, glass 944 x 273.
6. Invariants: a 1 x 1 grid equals calculateRectangularWindow; totals equal the
   sum of groups; rejections for bad splits and too-small cells.

## Out of scope
Steel, beads, gaskets, hardware, sliding systems, doors, non-rectangular shapes,
and nested splits deeper than column -> rows. Mullion connectors and their cut
allowances are not stated by the source and are not inferred.

## Acceptance
Pure Dart; dart format/analyze/test clean; app analyze/test still pass with no
app edits; no fabricated catalogue approval; handoff lists assumptions.
