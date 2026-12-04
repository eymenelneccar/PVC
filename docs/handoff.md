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
