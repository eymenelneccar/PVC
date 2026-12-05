# Coordination and handoff

## Ownership and current state
- Owner: user. Product name: PVC DIAMOND.
- Codex: initial foundation and Flutter app.
- Claude: CLAUDE-001 delivered; Codex reviewed, corrected and integrated it (2026-12-05).
- Shared contract: packages/pvc_engine/lib/src/models.dart.
- This is a foundation milestone, not the completed ERP.

## Completed foundation
- Generated Windows, Android, iOS and web Flutter targets.
- Arabic RTL responsive designer with width/height/quantity validation and four
  opening previews. Computes OUTER rectangle area only, not glass/cut dimensions.
- Pure Dart domain package with validation and explicit system approval state.
- Shared agent rules, full roadmap, architecture decision, review checklist.
- Local Git initialized on main; no remote configured or push performed.
- CI workflow prepared (not run on GitHub).

## Verification
- Flutter 3.44.8 / bundled Dart 3.12.2.
- Flutter analyze: no issues.
- Flutter widget tests: 2 passed (RTL, dimension update/rejection, mobile overflow).
- Engine analyze: no issues. Engine tests: 2 passed.
- Final release web build succeeded (including Cupertino icon font).
- Windows release build succeeded: apps/pvc_diamond/build/windows/x64/runner/Release/pvc_diamond.exe.
- Browser: Arabic RTL layout visually inspected; console reported 0 errors/0 warnings.
- Browser interaction: width changed to 1800 mm and displayed 1800 x 1500 mm / 2.70 m².
- Fresh mobile viewport (390 x 844) visually inspected without horizontal clipping.
- Local preview: http://127.0.0.1:5187/ (while its server remains running).
- Flutter doctor: Android and Windows build toolchains available, no phone connected.
- PATH points to a separate Dart install. Use Dart bundled with Flutter for this repo.

## Not implemented / not verified
- Experimental rectangular profile/glass calculations exist in the engine only.
- No durable storage, company CRUD, complete BOM, optimizer, prices,
  PDFs, stock, payments, users, sync or production deployment yet.
- No actual Windows runtime or Android/iPhone device run; Windows compilation only.
  iOS requires macOS/Xcode.
- No reviewed catalogue or real order supplied. Sample values are experimental.
- No Claude review has taken place.

## Next work
1. Done: experimental calculation integrated in the designer (see UI integration).
2. Codex owns company/system screens
   and versioned local persistence; no concurrent edits to the engine.
3. Arabic print proof and actual device testing remain foundation gates.

## Safe collaboration start
Use this working copy sequentially until an independent checkout/worktree is set up.
Do not run two agents editing this directory simultaneously. Each completion note
must list files changed, command results and unresolved assumptions.

## CLAUDE-001 completion note (Claude, 2026-12-05)

Historical delivery note below; the subsequent Codex review supersedes its status
and corrects its PDF page/weld statements. Kept to preserve the review trail.

Status: implemented and tested in this working copy on `main`, UNCOMMITTED.
Codex review: NOT done. Nothing integrated into the Flutter app.

### Files
- Added `packages/pvc_engine/lib/src/system_definition.dart`: `SystemDefinition`
  (versioned via `SystemReference`), `SourcedMm`/`SourcedAngle`, `Provenance`,
  `EvidenceLevel`, `BoundaryKind`. An approved system is refused unless every
  formula is `catalogueVerified` or `workshopVerified`.
- Added `packages/pvc_engine/lib/src/calculation.dart`: `calculateRectangularWindow`,
  `sashFinishedSpan`, `mullionFinishedLength`, `WindowCalculation`, `CutPiece`
  (role, axis, finished length, cut length, two angles, qty per window/total),
  `GlassPane`, `EngineRejection`/`RejectionReason`, `UncalculatedMaterial`.
- Added `packages/pvc_engine/lib/src/experimental_fixtures.dart`:
  `experimentalAtlantik750` (approval experimental, provenance = PDF p.12).
- Added `packages/pvc_engine/test/calculation_test.dart` (26 tests).
- Changed `packages/pvc_engine/lib/pvc_engine.dart` (exports only).
- Contract `models.dart` UNCHANGED; no breaking change for the app.

### Semantics
- Measured = outer frame size (mm). Deductions apply per side/end to a span.
- Sash finished = span - deduction(start boundary) - deduction(end boundary),
  boundary = frame | mullion. Mullion likewise with its own deductions.
- Sash glass = sash FINISHED size - per-side deduction (not cut length).
- Fixed glass = measured size - per-side `fixedGlassDeductionAtFrame`.
- Cut length = finished + weld allowance x number of mitred (non-90 deg) ends.
- Frame pieces: full measured size, mitred. 2 horizontal + 2 vertical per window.
- Supported: rectangle without mullions; fixed, hingedLeft/Right, tilt (single
  sash). Hinge side does not change cuts. Mullion formulas exist at span level
  only; no multi-cell layout yet.
- Material quantities: total cut length per role, glass area (exact mm^2), pane
  count. Steel, beads, gaskets, hardware, accessories are listed as NOT calculated.

### Atlantik 750 fixture (experimental, from PDF section 6.1 p.12)
- Sash -34 at frame, -13 at mullion; mullion -39 at frame, -18 at mullion;
  sash glass -65 per side; frame 45 deg; mullion 90 deg. All 8 PDF verification
  examples reproduced as golden tests (532, 703, 1422, 693, 1074x403, 944x273,
  574, 1064, 953x474).
- ASSUMPTIONS (evidence = assumption): sash corner 45 deg; weld allowance 0 mm
  (PDF p.14 raises 2–3 mm as an open question; 0 is a placeholder).
- Fixed glazing NOT supported for this system: the PDF gives no fixed-glass
  deduction, so the engine rejects it instead of inventing one.
- Tilt included because the PDF's 600x600 example is a tilt sash.
- The PDF itself says these figures come from PDWin screenshots and are for
  initial tests only. Not production-ready; no catalogue or workshop evidence.

### Checks run (Dart 3.12.2 bundled with Flutter 3.44.8)
- `dart format` on app + engine lib/test: 0 changed.
- `packages/pvc_engine`: `dart analyze` no issues; `dart test` 28 passed.
- `apps/pvc_diamond`: `flutter analyze` no issues; `flutter test` 2 passed.
- Builds and devices not re-run (no app code changed).

### Open questions for owner/Codex
- Confirm weld allowance and fixed-glass deduction for Atlantik 750 from the
  catalogue or real cuts; confirm sash corner angle.
- Integer millimetres only; if catalogues need 0.5 mm values the contract must
  move to tenths of a millimetre (proposal, not done).
- `WindowDesign` must carry the same system id/version/approval as the supplied
  `SystemDefinition`; mismatches are rejected.
- Suggested next engine task: multi-cell layouts (mullions/transoms) and steel
  rules once sourced data exists.

## Codex review — 2026-12-05

Reviewed source, tests, and PDF pages 12–14 directly. Core deductions match the
reference. No catalogue/workshop approval was inferred. models.dart and UI unchanged.

Corrections before integration:
1. `isProductionApproved` previously returned true for approved systems despite
   missing steel/beads/hardware. Added `isSystemApproved`; production approval now
   also requires no uncalculated materials. Current partial results remain false.
2. Rectangle calculation previously accepted 30/60/90-degree corner cuts while
   using full-span mitre formulas. It now rejects non-45-degree frame/sash corners
   with `unsupportedGeometry`; an unused sash angle does not block fixed glazing.
3. Atlantik equations are on PDF page 12, not 13. Page 14 explicitly mentions
   2–3 mm weld allowance as an unresolved question. Zero remains an experimental
   placeholder, not a claim that the source gives no discussion of weld allowance.

Verification: engine analysis clean; 32 tests passed, including regression cases
for incomplete production approval and unsupported corner geometry.
App compatibility checks: Flutter analysis clean; both widget tests passed.
No app integration, production data approval, build, device run, commit or push in
this review step. Next: experimental results UI; catalogue evidence still required.

## UI integration — 2026-12-05 (Codex, completed and checked by Claude)

Codex integrated the engine into the designer and then hit its usage limit
before writing this note. Claude reviewed the diff, made one UI text fix, and
re-ran checks at the owner's request.

### Files
- Added `apps/pvc_diamond/lib/features/designer/calculation_panel.dart` (Codex):
  experimental cut pieces (cut/finished length, angles, qty per window/total),
  glass size/count/area, profile totals per role, not-calculated materials,
  Arabic rejection messages, source note (PDF p.12/p.14).
- Changed `designer_page.dart` (Codex): uses `experimentalAtlantik750`; hides
  results while inputs are edited until "تحديث المعاينة" is pressed.
- Changed `apps/pvc_diamond/test/widget_test.dart` (Codex): 2 new widget tests.
- Claude fix: the unsupported-opening message no longer says "fixed window" for
  every unsupported mode; it is specific only when the opening is fixed.

### Checks (Claude)
- `dart format` app + engine: 0 changed.
- Engine: `dart analyze` clean; `dart test` 32 passed.
- App: `flutter analyze` clean; `flutter test` 4 passed.
- `flutter build web --release` succeeded; preview at http://127.0.0.1:5187
  (python http.server over build/web) shows the default 1200x1500 hinged
  result: sash 1132/1432 mm, glass 1002 x 1302 mm, Arabic RTL, narrow width.
- Not re-run: Windows build, Android/iOS devices. Nothing committed.

## CLAUDE-002 completion note (Claude, 2026-12-05)

Task: docs/tasks/CLAUDE-002.md (multi-cell windows). Status: implemented and
tested, UNCOMMITTED. Codex review: NOT done. App not changed.

### Files
- Added `packages/pvc_engine/lib/src/grid.dart`: `GridWindowDesign`
  (columns -> rows), `GridColumn`, `GridRow`, `GridWindowDesign.single`,
  `calculateGridWindow`, `GridWindowCalculation`, `GridCellResult`.
- Changed `system_definition.dart`: optional `fixedGlassDeductionAtMullion`
  (nullable, defaults to null). Additive; existing constructors still compile.
- Changed `lib/pvc_engine.dart`: exports grid.dart.
- Added `packages/pvc_engine/test/grid_test.dart` (17 tests).
- Added `docs/tasks/CLAUDE-002.md`.
- No change to `models.dart`, `RejectionReason` values or the rectangular API.

### Semantics
- Column widths / row heights are measured to frame outer edge or mullion
  centre line and must sum EXACTLY to the outer size (no rounding/scaling).
- Vertical mullions run full height between frames (H - 2 x at-frame deduction).
- Transoms run inside one column between its side boundaries (frame or mullion).
- Sash per cell = span - sash deduction for each side's boundary kind.
- Fixed glass per cell = span - fixed deduction at frame or at mullion per side;
  a missing formula rejects that cell with `unsupportedOpening`.
- Mullion/transom ends must be 90 degrees (butt, no weld allowance); frame and
  sash corners must be 45 degrees; otherwise `unsupportedGeometry`.
- Pieces and glass are grouped and sorted (role, axis, longest first).
  `cells` gives per-cell span, sash and glass sizes for drawing.
- A 1 x 1 grid matches `calculateRectangularWindow` (tested for all openings).

### Golden checks (Atlantik 750 experimental, PDF p.12)
703 sash frame-to-mullion, 1422 mullion between frames, 693 transom
frame-to-mullion, 1064 transom between mullions, 1074 x 403 sash and
944 x 273 glass between mullions. Fixed cells for Atlantik stay rejected.

### Assumptions / not done
- Mullion connector cut allowances, steel, beads, gaskets, hardware: not
  sourced, not calculated.
- Deeper nesting (rows split again into columns), sliding, doors, shapes: no.
- The app does not use the grid yet; integrating it is UI work (Codex).

### Checks
- `dart format` app + engine: 0 changed.
- Engine: `dart analyze` clean; `dart test` 49 passed.
- App: `flutter analyze` clean; `flutter test` 4 passed.

## UI redesign + grid integration (Claude, 2026-12-05, at the owner's request)

The owner asked Claude to continue Codex's UI work while Codex is out of usage.
Codex should review this before building further on the designer.

### What changed (apps/pvc_diamond)
- Font: Tajawal (Regular/Medium/Bold) bundled offline in `assets/fonts/tajawal/`
  with its OFL licence; downloaded by Claude from google/fonts on the owner's OK.
- `lib/app/theme.dart` (new): palette, Tajawal typography, flat bordered cards,
  inputs, buttons, segmented buttons. `main.dart` uses `buildAppTheme()`.
- `designer/design_state.dart` (new): editable columns/rows, presets, and
  `resolveLayout` (last column / last row take the remainder, so splits always
  sum to the outer size; errors returned as Arabic text, never thrown).
- `designer/window_painter.dart` (new): elevation drawing with frame, mullions,
  sashes, glass, opening symbols, dimension lines, per-cell sizes, selection;
  `WindowGeometry.hit` for tap-to-select. Profile widths are visual only.
- `designer/designer_page.dart` (rewritten): live recalculation (no update
  button), presets (single, two, three sashes, tilt over sash, fixed), column
  editor, selected-cell editor (opening, height, split, delete). Desktop >= 1040
  px: side panel + content; narrower: single column.
- `designer/calculation_panel.dart` (rewritten): uses `calculateGridWindow`;
  summary tiles, cut table (list form under 640 px), glass list, collapsible
  assumptions/not-calculated card, Arabic rejection notices.
- `test/widget_test.dart` (rewritten): 7 tests (RTL, default values, live
  update, two-sash 1422/703, tap-to-select + transom 693, fixed refused,
  invalid/too small, phone 390x844 without overflow).

### Bugs found by the new tests and fixed
- App bar overflowed on phones (system chip squeezed the title).
- Painter crashed on very small cells (invalid clamp range).

### Checks
- `dart format`: clean. `flutter analyze`: no issues. `flutter test`: 7 passed.
- Engine unchanged in this step (49 tests pass).
- `flutter build web --release` OK; viewed at http://127.0.0.1:5187 at desktop
  and pane widths: Tajawal renders, RTL correct, tables readable.
- Not done: Windows build/run, Android/iOS devices, persistence. Nothing committed.

## Drawing interactions (Claude, 2026-12-05) — PDF items 29, 34, 35

Adapted from the reference PDF's PDWin Ekstra feature list (section 5.4), in
PVC DIAMOND's own visual style (no copied screens, icons or branding).

### Behaviour
- Item 29: drag a mullion (vertical) or transom (horizontal) on the drawing.
  Snaps to 10 mm, magnet to the equal split within 20 mm, minimum span 200 mm,
  live dimension update; dragged bar highlights. Drag recognisers only join
  the gesture arena when the pointer goes down on a bar, so scrolling still
  works elsewhere; `DragStartBehavior.down` so thin bars are not missed.
- Item 34: tap any dimension pill (overall width/height, column widths, row
  heights of the selected column) to type a value; teal pill = entered,
  white pill = computed; lock switch keeps a span fixed during distribution
  and dragging. Editing the automatic last span takes the difference from the
  nearest unlocked neighbour. Lock buttons also next to the editor fields.
- Item 35: the selected-cell panel shows the engine's finished sash size and
  glass size (not drawing sizes).

### Files
- `designer/design_state.dart`: `EditableSpan` (entered/locked), `spanValue`,
  `distributeEqual`, `setSpan`, `moveBoundary`, `minSpanMm`, `snapStepMm`.
- `designer/window_painter.dart`: `WindowGeometry` boundaries, labels and hit
  tests; dimension pills with padlock; drag highlight.
- `designer/designer_page.dart`: gesture wiring, `_DimensionDialog`, lock
  buttons, cell info, legend.
- `test/widget_test.dart`: 12 tests (5 new).

### Bugs found by tests and fixed
- Dialog TextEditingController was disposed while the dialog was closing.
- Drag start used the post-slop position and could miss the mullion.

### Checks
- `dart format` clean; engine 49 tests pass; `flutter analyze` clean;
  `flutter test` 12 passed; `flutter build web --release` OK.
- Browser: new pills, legend and cell sizes visible. A manual drag in the
  browser was not completed (the owner was using the pane at the same time).
- Not done: touch test on a real phone, Windows run. Nothing committed.

## Roadmap (Claude, 2026-12-05)
- Added `docs/roadmap-world-class.md` (Arabic): measurable world-class targets,
  reference comparison per area, phases A–H with task IDs, owners and exit
  gates mapped to the PDF's feature numbers (#1–#112), owner data needs, and
  the next ten tasks. PLAN.md links to it. Codex: please review phases A/B/C
  ownership before starting A1.
