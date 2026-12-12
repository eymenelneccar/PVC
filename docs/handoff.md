# Coordination and handoff

## Current direction — close reference workflow implementation
Owner requested faithful PDF workflows. See docs/reference-implementation.md.
Next slice: phase B company/system/profile catalogue, matching Uptime's hierarchy.
Claude assignment prepared at docs/tasks/CLAUDE-004.md; not sent or started by Codex.
Codex integrates its reviewed contract into durable catalogue storage and UI.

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

## A1/A2 persistence + CLAUDE-003 (Claude, 2026-12-05, covering Codex's A1/A2)

### Engine (CLAUDE-003)
- `packages/pvc_engine/lib/src/serialization.dart`: `engineContractVersion`,
  deterministic toJson / strict fromJson for SystemReference, SystemDefinition
  (full formula snapshot with provenance), GridWindowDesign,
  GridWindowCalculation; `DesignSnapshot` (design + formulas + optional result).
- `test/serialization_test.dart`: 13 tests (byte-identical round trips,
  recalculation from restored snapshot, rejects unknown version/type/enum,
  missing/mistyped fields, invalid geometry, smuggled approval, mismatch).

### App (A1/A2, owner asked Claude to take Codex's place)
- drift 2.35 + drift_flutter + sqlite3 3.x (bundles SQLite; `sqlite3.dll`
  ships next to the Windows exe). `lib/data/database.dart` (schema v1,
  upgrades throw until a written migration exists; `database.g.dart` is
  generated by build_runner and committed).
- `lib/data/design_repository.dart`: create/update/rename/delete/list/load;
  every load re-validates through the engine's strict decoder.
- `lib/data/backup_service.dart`: JSON backups in
  Documents/PVC DIAMOND/backups; atomic write; restore validates everything
  first, takes a `before-restore` safety backup, replaces rows in one
  transaction. NOT encrypted yet (follow-up).
- `lib/data/storage.dart`: device storage; `null` on web (UI says saving is
  unavailable in the browser preview, never pretends).
- `lib/features/library/saved_designs_page.dart`: saved designs (open,
  rename, delete with confirmation) and backups (create, restore).
- Designer: save / saved designs / new design buttons; saved, unsaved-changes
  and not-saved status; discard confirmation; system-version notice on open.
- Theme fix: chip labels had no colour on Windows (invisible); now explicit.

### Checks
- Engine: analyze clean, 62 tests. App: analyze clean, 23 tests (9 data tests
  on real SQLite in memory, 2 save-flow widget tests). Format clean.
- `flutter build windows --release` OK; `flutter build web --release` OK.
- REAL Windows run (computer use): two-sash preset, mouse drag of the mullion
  (860/340, sash 813 = 860-34-13), save, kill process, relaunch, design listed
  and reopened identically; backup created. Test data left on this PC:
  design «تجربة حفظ Windows» and one backup file (delete from the app).
- Not done: Android/iOS devices, backup encryption, restore tested only in
  unit tests (not clicked in the Windows app). Nothing committed.

## C2 units, solid elevation, A8 cut-sheet PDF (Claude, 2026-12-05)

### C2 — lengths as the workshop writes them
- `design_state.dart`: `LengthUnit` (mm/cm) with one active `lengthUnit`;
  `parseLength` accepts Arabic-Indic/Persian digits, `٫`/`,`/`.` decimals and
  `+`/`-` sums; rejects sub-millimetre values (e.g. 98.25 cm). `formatLength`.
- Designer: mm/سم switch in the size panel converts every field; drawing
  pills and dialogs follow the unit. Cut lists/glass stay in millimetres.
- Motivated by the owner's handwritten site sheet (cm with halves, Arabic
  digits). That sheet holds measured sizes only, not workshop cut lengths.

### Solid elevation (owner asked for "life" vs Klaes' line drawings)
- `designer/elevation_scene.dart`: renderer-neutral scene (flat polygons +
  lines): mitred frame/sash pieces shaded by face, rebate shadow, gaskets,
  glass with depth and reflections, lever handle on the opening side, hinges,
  butt-jointed mullion bars. Same scene paints on screen and in PDFs.

### A8 — Arabic cut sheet PDF (content per PDF item #63, our design)
- `lib/documents/cut_sheet_pdf.dart` + `cut_sheet_preview_page.dart`
  (pdf + printing packages; PdfPreview with print/share/save). Header, an
  experimental warning whenever not production-approved, the solid drawing
  with dimensions, summary, cut table with a tick column, glass, cells, and
  not-calculated materials. No prices.
- PDF font: IBM Plex Sans Arabic (OFL, assets/fonts/ibm-plex-sans-arabic,
  downloaded from google/fonts with the owner's OK). Tajawal lacks isolated
  presentation forms (FEF1, FEA9, FEED...) so the PDF printed «عمودي» as
  «عموه». Plex covers U+FE70–FEFC completely (checked from its cmap).
- Bug found on real Windows and fixed: RTL table cells flipped
  "423 × 1302" to "1302 × 423"; number-only cells are now LTR
  (`directionFor`, tested).
- Phone app bar: save + saved designs visible; PDF and new design in a
  "more" menu (the four icons overflowed at 390 px).
- Note: the `printing` plugin's Windows build fetches PDFium binaries
  (pdfium.dll ships beside the exe).

## Codex review of additional Claude work — 2026-12-05

Scope: commits since 1098b07 plus the current uncommitted persistence, JSON,
units, elevation and cut-sheet additions. Review only; application/engine source
unchanged. Existing native-run claims above were not repeated in this review.

Findings requiring correction:
- P1: designer_page.dart _load uses only snapshot.design; calculations, PDF and
  save still use experimentalAtlantik750. Opening a historical system snapshot
  changes its calculation, and saving overwrites its formula set. Keep the loaded
  SystemDefinition active; changing versions must be an explicit operation.
- P1: serialization.dart decodes result integers without domain checks and the
  DesignSnapshot constructor checks design vs system only, not result vs either.
  A read-only scratch probe accepted cutLengthMm=-123 and result width 9999 for
  a 600-mm design. Repository/backup restore trust this decoder. Validate result
  invariants and consistency before accepting a snapshot; add rejection tests.
- P2: _isDirty requires _savedId != null. A newly edited, never-saved design
  can be discarded by New or opening a saved design without confirmation.
  Track edits from the initial/new-design baseline as well as saved designs.

Verification: engine analyze clean; all 62 engine tests passed; Flutter
analyze clean; all 33 app tests passed (including PDF generation, not visual QA). The scratch
probe lives under ignored tmp/review; no production database was touched.
No fixes, commit, push, device test or visual PDF acceptance in this review.

## Codex persistence fixes — 2026-12-05
- Loaded formula snapshots now drive calculation, PDF and subsequent saves.
- New unsaved designs participate in discard confirmation.
- Snapshot results are checked against recalculation; inconsistent results are rejected.
- Engine 62 tests passed; Flutter analysis clean; app 33 tests passed.
- No device testing, database edits, commit or push.

## CLAUDE-004 executed by Codex at owner request
- Added pure Dart catalogue.dart: immutable companies, versioned formula systems, profiles, explicit micrometre thickness/mm stock length, nullable unknown dimensions, portable image asset IDs.
- Versioned deterministic JSON import/export validates duplicate identities/codes and missing company/system references.
- System clone requires new IDs and resets approval to experimental while preserving formula provenance.
- No manufacturer/profile seed data invented. No Flutter UI or database schema in this engine task.
- Engine analyze clean; 67 tests pass (5 new catalogue tests). App analysis clean; all 33 app tests passed.
- Next: SQLite catalogue migration/repository and Uptime-style company/system/profile screens. No commit or push.

## Claude review of CLAUDE-004 (catalogue, by Codex) and Codex persistence fixes — 2026-12-05

Review only; no source changed. Probes ran from a scratch package outside the
repo (path dependency on packages/pvc_engine).

### Checks (run by Claude)
- `dart format` app + engine: 0 changed. Engine `dart analyze` clean,
  `dart test` 67 passed. App `flutter analyze` clean, `flutter test` 33 passed.
- Reference: Uptime analysis PDF pages 2–11 read (text). Uptime per-profile
  fields: Arabic + English name, number, thickness, flange type/thickness,
  tracks, steel type, Shop Drawing image; categories include bars, beads,
  mullions, interlocks (مرد), boxes, flaps, threshold, panel; systems
  ("models") are cloned under a new name. Steel: name, number, length (cm),
  price/m. Codex's model covers the task minimum; the extra Uptime fields are
  not modelled yet (not required by CLAUDE-004, needed before B8 screens).

### Confirmed good
- Immutable lists; duplicate IDs (constructor and JSON import), missing
  company/system references and duplicate profile codes per system rejected.
- Clone of an APPROVED system becomes experimental and keeps formula
  provenance (probe: approval=experimental, evidence=catalogueVerified).
- Unknown dimensions stay null through JSON; image refs limited to asset IDs.
- 600-34-34=532 and 1500-39-39=1422 still hold on a clone.

### Findings
- P1 (Codex fix to DesignSnapshot): the snapshot now requires the stored
  result to equal TODAY's engine output byte-for-byte (probe: a 1 mm
  difference -> FormatException). Any future engine/formula-algorithm change
  will make every previously saved design and backup un-openable ("corrupt"),
  defeating historical snapshots. Keep the invariant checks (ranges, piece/
  cell consistency with the design), add an engine algorithm version to the
  snapshot, and only require exact equality for the same version.
- P2 (designer): `_newDesign` does not reset `_activeSystem`. After opening a
  design saved with another system version, "New design" silently keeps the
  old formulas for new work. Reset to the current default system (or make the
  system choice explicit) and add a test.
- P2 (catalogue): `CatalogueSystem` does not check that
  `definition.reference.companyName` matches the linked company's name
  (probe: "Totally Other" accepted under "Company A"). Snapshots and PDFs
  would show a different company than the catalogue.
- P2 (tests): the clone test uses an experimental source, so it does not
  prove the approved->experimental reset (the probe above does). Also untested:
  JSON duplicate-ID import, duplicate profile code, provenance retention.
- P3: IDs accept spaces/newlines/control characters (probe accepted
  "my company\n1"); restrict stable IDs to a safe charset like image IDs.
- P3: no upper bounds on dimensions (stock length 999999999 mm accepted).
- P3: `cloneSystem` with an unknown source throws StateError, not
  ArgumentError; unknown extra JSON keys are silently ignored.
- Open (owner/Codex): CLAUDE-004 asked to seed the experimental Atlantik set
  without naming a manufacturer; no seed catalogue was added. One system per
  ID means a new version needs a new ID; decide the versioning rule before
  the SQLite catalogue schema.

Nothing committed; Codex review of this review is pending.

## Catalogue UI increment (Codex)
- Added native company/system/profile catalogue screen; create company, clone experimental Atlantik template into a system, add profile code/name/role, inspect formula sources and choose system for drawing.
- Added CatalogueRepository storing validated JSON in SQLite. Schema v2 adds workshop_catalogue without replacing saved designs; explicit 1-to-2 migration.
- Added persistence/migration test. All 34 app tests passed, including catalogue persistence and migration preserving existing design rows.
- Limitations: no profile dimension editing, rename/delete, JSON UI or catalogue backup inclusion yet. Existing backups contain designs only. Browser storage unavailable. No native visual verification or production approval.

## Claude review of Codex catalogue UI increment — 2026-12-05

Review only; no source changed.

### Checks (run by Claude)
- Engine: analyze clean, 67 tests passed. App: analyze clean, 34 tests passed.
- `dart format --set-exit-if-changed`: FAILS on
  apps/pvc_diamond/test/catalogue_storage_test.dart (CI would fail).
- Real Windows release build: the owner's existing schema-v1 database
  (1 saved design, copy kept in Claude's scratchpad) opened, upgraded to
  user_version 2, the design kept; company → system-from-template creation
  persisted; "استخدام في التصميم" switched the designer's system chip.
  Test data left in the owner's catalogue: company «شركة تجربة المراجعة» and
  system «نظام تجربة» (no delete in the UI yet).

### Previous findings: NOT addressed
Re-ran the probes: P1 snapshot exact-equality, P2 `_newDesign` keeps the
old `_activeSystem`, P2 company-name mismatch, P2 missing clone/import tests,
P3 ID charset, dimension bounds, StateError — all unchanged. The handoff
does not mention them.

### New findings
- P2 (task acceptance "display formula provenance/unknown values"): the
  formula section lists raw English keys (frameCornerAngle...) with source
  and English note, but NOT the values (45°, 34 mm...), not the evidence
  level (assumption vs reference document), and unknown formulas (fixed
  glass at frame/mullion = null) are not listed at all because
  `formulaProvenance` skips nulls. Show Arabic name, value, evidence badge
  and an explicit "غير معروف" row.
- P2 (reference fidelity): docs/reference-implementation.md promises an
  Uptime-like layout (company/system tree beside a working table, tabs for
  profiles/deductions/accessories/provenance). The screen is a single
  expandable list with hard-coded styles (Colors.red, fontSize 24) instead of
  the app theme. Acceptable as a first slice, but not reference-faithful yet.
- P2: profile rows always say «السماكة وطول العود غير محددين», even when an
  imported catalogue has known values.
- P3: version text "0.1.0-pdf" renders as "pdf-0.1.0" (RTL flips it); wrap
  version/ID strings in LTR as done for PDF numbers.
- P3: `_addCompany`/`_addSystem` do not catch ArgumentError from catalogue
  constructors (only `_addProfile` does).
- P3: the chosen system is not remembered after restart; new designs start
  on the default template.
- P3: migration test calls onUpgrade by hand on an already-open v2 database;
  it does not exercise opening a real v1 file. (The real Windows run above
  did, successfully.) The v1→v2 step only handles exactly (1, 2); write
  migrations stepwise before v3.
- Open decision still pending: system versioning rule before more schema.

## Codex response to Claude review
- Snapshot algorithmVersion added: current 1; absent legacy field = 0. Same-version
  output must match computation. Older versions retain output after invariant
  validation (positive pieces, angles, quantities, design/system dimensions,
  cell identities/openings/spans, sash/glass dimensions and pane totals).
  Bump engineAlgorithmVersion on future calculation changes.
- New design resets the default system, tested after loading a historical version.
- Catalogue verifies company names, safe stable IDs, stock length <=100000 mm,
  wall thickness <=100000 micrometres (sanity bounds, not production limits).
- Unknown clone source throws ArgumentError. Tests cover approved clone reset,
  provenance, duplicate IDs on import, duplicate profile codes and bad dimensions.
- Version identity policy remains undecided. SQLite stores opaque catalogue JSON
  without system-ID/version indexes, so it does not choose a relational versioning
  rule. Catalogue JSON v1 currently allows one entry per ID; multi-version storage
  requires an explicit owner decision and contract migration before expansion.
- Existing v1-to-v2 migration test preserves saved design rows. Format applied.
- Engine analyze clean, 72 tests passed. App analyze clean; all 36 app tests passed. Final engine tests: 72 passed, including piece-count invariants.
- No commit, push, real database migration or device verification.

## Touchpad scroll fix + verification of Codex's review fixes (Claude, 2026-12-05)

### Bug reported by the owner: the page would not scroll over the drawing
- Cause: the mullion/transom drag recognisers (`_HDrag`/`_VDrag` in
  designer_page.dart) filtered pointer DOWN events to bars only, but accepted
  every two-finger touchpad pan (PointerPanZoom), winning the arena over the
  page scroll. Mouse wheel was unaffected.
- Fix: `isPointerPanZoomAllowed` returns false (bars are dragged by press).
- Tests: "page scrolls over the drawing (trackpad|mouse)"; the trackpad case
  failed before the fix (offset 0) and passes after.
- Codex edited designer_page.dart at the same time; both edits are present
  (checked `_newDesign` reset and the recognisers).

### Codex's fixes, verified by Claude with scratch probes
- P1 snapshot: engineAlgorithmVersion; same version requires exact equality,
  other/legacy versions get invariant checks. Probes: legacy sash 2 mm
  shorter opens; frame length ≠ width, negative cut, cell wider than design
  rejected. Fixed.
- P2 new design resets the system; P2 company-name mismatch rejected; P3 safe
  IDs, dimension limits, ArgumentError for unknown clone source. Fixed.
- Still open (P3): snapshots from a NEWER algorithm version open silently
  (no "made with a newer app" notice); unknown extra JSON keys ignored.
- Catalogue-screen findings from the previous review NOT yet addressed:
  formula values/evidence/unknown rows, hard-coded «غير محددين», RTL version
  text, uncaught ArgumentError in add company/system, theme styling.

### Checks
- Format clean. Engine analyze clean, 72 passed. App analyze clean, 36 passed.
- Windows and web release builds rebuilt after both agents' edits.

## Catalogue editing / backup increment
- Edit company/system names, synchronizing the company's name in linked system references.
- Edit profile code/name/role and optional wall thickness (0.001 mm precision) and stock length in mm.
- Clipboard JSON export/import with validated replacement and confirmation.
- Backup v2 includes catalogue; restore validates first and writes catalogue/designs in one SQLite transaction. Legacy v1 restores preserve current catalogue.
- Owner accepted stable system identity with separate revisions. Multi-revision catalogue contract is the next increment; no new revision schema has been imposed in this step.
- Checks: full existing app suite 37 passed; analysis clean; additional profile-dialog test run separately. No build/device/visual verification, commit or push.
- Still pending: catalogue delete workflow, file-based import/export, version history UI and profile-to-cut binding.

## System versions in the catalogue contract (Claude, 2026-12-05)

Scope: packages/pvc_engine only (catalogue.dart rewritten additively, new
test/catalogue_versions_test.dart). No Flutter/app/database file changed.
Started from the files after Codex's latest catalogue UI edits.

### Contract (catalogue format 2)
- Identity rule: a system has ONE stable ID (`SystemReference.id`); each
  `CatalogueSystem` entry is ONE VERSION (`SystemReference.version`).
  `SystemVersionKey(systemId, version)` is unique in a catalogue.
- All versions of an ID must belong to the same company. Each version keeps
  its own formula set, provenance and profiles; nothing is shared.
- `CatalogueSystem.derivedFrom` (SystemVersionKey?) records lineage.
- `CatalogueProfile.systemVersion` links a profile to one version. Codes are
  unique per version (the same code may exist in v1 and v2).
- New API: `catalogue.systemIds`, `versionsOf(id)` (creation order),
  `latestVersion(id)`, `system(id, version)`, `profilesOf(key)`,
  `createSystemVersion(id, fromVersion:, newVersion:, profileIds:)` (same ID
  and company, approval reset to experimental, provenance kept, lineage set,
  that version's profiles copied under new IDs). `cloneSystem(...,
  sourceVersion:)` now needs the version when the source has several, and
  refuses newId == sourceId (that is a new version, not a clone).
- Compatibility: existing constructors still compile. A profile built
  WITHOUT `systemVersion` is accepted only if its system has exactly one
  version; the catalogue stores the resolved version. With several versions
  it throws ArgumentError, so the UI must pass the version explicitly.
- JSON: `toJson` writes format 2. `fromJson` reads 2 strictly (unknown or
  missing keys -> FormatException) and migrates format 1 through
  `migrateCatalogueJson` (systems get derivedFrom null, profiles get their
  system's single version; companies/formulas/profiles unchanged,
  formula JSON byte-identical). Format 3+ and foreign formats refused.
- Design snapshots: format and reading unchanged; a design keeps the version
  it was saved with (tested: v1 design reopens with v1 formulas after v2's
  deduction changes).

Example (format 2, abridged):
  {"format":"pvc-diamond-catalogue","version":2,
   "companies":[{"id":"co","name":"…","country":null,"notes":null}],
   "systems":[{"companyId":"co","derivedFrom":null,"definition":{…"reference":{"id":"sys","version":"1",…}}},
              {"companyId":"co","derivedFrom":{"systemId":"sys","version":"1"},"definition":{…"version":"2"…}}],
   "profiles":[{"id":"p1","systemId":"sys","systemVersion":"1","code":"F-1",…}]}

### What Codex needs to change in the app (not done by Claude)
- List systems by `systemIds` + `versionsOf`, and show profiles with
  `profilesOf(system.key)`; filtering `p.systemId == system.id` mixes versions.
- `_renameSystem` rebuilds `CatalogueSystem` without `derivedFrom`, which
  drops lineage; pass `derivedFrom: system.derivedFrom`.
- profile_dialog / `_addProfile` construct `CatalogueProfile` without
  `systemVersion`; this throws once a system has two versions. Pass
  `systemVersion: system.version` (or `p.systemVersion`).
- Add a "new version" action calling `createSystemVersion`, and let the
  designer pick a specific version (`system(id, version)`).
- Stored catalogue rows in format 1 (including the owner's test company)
  migrate on load and are written back as format 2 on the next save.

### Checks
- Engine: format clean, analyze clean, 85 tests passed (13 new).
- App (read-only check): flutter analyze clean, 38 tests passed.
- Not done: UI for versions, real-device run. No commit or push.

## Codex integration of system versions
- Reviewed new catalogue API and integrated it into catalogue screen.
- Profiles displayed with profilesOf(system.key), added with explicit version,
  and edited without losing their version. Company/system rename retains lineage;
  system rename targets the exact key instead of every version sharing an ID.
- New version action copies the selected version using createSystemVersion and
  lets the user choose a distinct version label. Each displayed version has its
  own Use in design action returning that exact definition to the designer.
- App analysis clean; 39 tests passed including a two-version UI regression test.
- No native visual run, commit or push. Engine verification run independently.

## Formula values editor (Codex)
- Catalogue shows Arabic formula labels, numeric value/unit, evidence level,
  source/note and explicit unknown fixed-glass deductions.
- New editor changes whole-mm deductions, weld allowances and integer angles.
  Requires a change source/note; changed values become assumptions, unchanged
  values preserve provenance. Save creates a new experimental system version,
  retaining lineage and copying version-specific profiles. Original untouched.
- This is a sourced parameter editor, NOT the general visual expression language
  B2/B8. Variable/operator expressions and safe parser remain future work.
- 41 app tests passed, including changed deduction calculation, immutable source,
  preserved unknowns/provenance and invalid inputs. No device/visual run or push.

## B2 — safe formula expressions (Claude, 2026-12-05)

Scope: packages/pvc_engine only. New `lib/src/formula.dart` (exported),
new `test/formula_test.dart` (38 tests). No app, database or existing engine
contract changed. Reviewed first: Codex's formula values editor (sourced
fixed numbers, correctly NOT an expression language) and the version contract.

### Reference items covered
- Plan PDF §9.1: "visual editor with coloured pieces (like Uptime), stored as a
  text expression `H - 2*frame.t + overlap`; our own safe parser (never eval)
  accepting numbers, known variables, + − × ÷ ( ) min max round ceil only;
  every formula has a version, a linked test and a reviewer". Item #7 (visual
  formula editor per piece) — engine side only. Data model row "Formula:
  system, piece, expression, unit, version, reviewer".

### Language (syntax version 1)
- Numbers: ASCII, Arabic-Indic or Persian digits; `.` or `٫` decimal; no
  exponents/hex. Unit suffix `mm` or `deg` (e.g. `34mm`); bare number = count.
- Names: declared variables only, `[A-Za-z_][A-Za-z0-9_]*` with dotted
  segments (`frame.t`). Functions: `min(a,b,…)`, `max(…)` (≥2 args, same
  unit), `round(x)` (half away from zero), `ceil(x)`. Operators `+ - * /`
  and `− × ÷`; unary minus; parentheses; `,` or `،` between arguments.
- Units: exponents of length and angle; `+ -` and min/max require equal
  units, `* /` combine them; the result must equal the declared unit
  (`mm`, `deg` or `count`). `W - 34` is a unitMismatch, `W - 34mm` is valid.
- Exact rational arithmetic (BigInt), deterministic. Limits: 1000 chars,
  400 tokens, depth 32, |value| ≤ 1e9, denominator ≤ 1e12 -> outOfRange.
- Errors: `FormulaException(code, message, offset, length)` with
  `messageAr`; codes: tooLong, tooComplex, invalidCharacter, invalidNumber,
  unknownUnitSuffix, syntax, unknownVariable, unknownFunction,
  wrongArgumentCount, unitMismatch, wrongResultUnit, missingValue,
  divisionByZero, outOfRange, notWholeMillimetre. Offsets are UTF-16 indices
  into the original text, so the UI can underline the exact part.
- Whole millimetres: `evaluateMillimetres(values, policy:)` with
  `MillimetrePolicy.exact` (default: fractions are an error),
  `roundHalfAwayFromZero`, `ceil`, `floor`; result reports `rounded` and the
  exact value. Nothing rounds silently.

### API for the editor (examples)
```dart
final f = CompiledFormula.compile('H - 2*frame.t + overlap',
    windowPieceVocabulary);            // throws FormulaException with span
f.variables;                            // ['H', 'frame.t', 'overlap']
f.evaluateMillimetres({'H': 1500, 'frame.t': 60, 'overlap': 8}).mm; // 1388
```
Stored record (`SourcedFormula`, strict JSON, syntax re-checked on load):
```json
{"syntaxVersion":1,"id":"sash.height","expression":"H - 2*frame.t + overlap",
 "resultUnit":"mm","rounding":"exact","formulaVersion":3,"reviewedBy":null,
 "provenance":{"source":"…","evidence":"assumption","note":"…"}}
```
`FormulaVocabulary`/`FormulaVariable(name, unit, labelAr)` declare what a
formula may use; `windowPieceVocabulary` is an example set. Test shows
`span - deductStart - deductEnd` reproduces sashFinishedSpan (532, 703…, and
1422 for the mullion case) — equivalence only; existing calculations are NOT
replaced by expressions.

### Proposed (not done) contract change for later
- Attach formulas to a system version additively, e.g. an optional
  `expressions: [SourcedFormula…]` list on CatalogueSystem (catalogue format
  3 with migration), leaving SystemDefinition and design snapshots as they
  are. A calculation path that uses expressions needs its own algorithm
  version and golden tests before any approval. Proposal only; Codex/owner
  to confirm before implementation.

### Limits / not done
- No UI, no persistence of formulas, no accessory/condition rules (#8), no
  conditional expressions (if/when) — out of B2 scope.
- User-entered formulas are never manufacturing-approved; nothing consumes
  them in calculations yet.

### Checks
- Engine: format clean, analyze clean, 123 tests passed (38 new).
- App (read-only check): flutter analyze clean, 41 tests passed.
- No commit or push.

## Codex B2 review
- Read parser recursion guards, typed evaluation, range/denominator limits,
  rounding API and strict SourcedFormula decoding. Independently ran engine
  analyze (clean) and 123 tests (passed).
- Suitable for an experimental expression editor. No manufacturing integration
  approved by these checks; current numeric SystemDefinition remains active.
- UI must distinguish final-policy rounding from explicit round/ceil calls:
  MillimetreResult.rounded reports final conversion only. For round(1.5mm),
  exactValue is already 2 and rounded=false, so do not describe that field as
  evidence that no intermediate rounding occurred. Expose expression/function use.
- Next app increment: expression sandbox with declared variable chips, expression
  input, unit-aware preview and Arabic error span. Persistent attachment to a
  catalogue version requires a versioned contract/migration and review first.
- No app changes, commit, push or device checks in this review.

## Expression sandbox UI (Codex)
- New ExpressionSandbox reachable from catalogue toolbar. Uses Claude's typed
  CompiledFormula with declared vocabulary; chips insert variables/operators/
  functions at the cursor. Editable sample values, result unit and explicit
  millimetre rounding policy; evaluation refreshes live and clears stale results.
- Arabic errors show offset/length and offer selection of offending expression.
- Explicit round/ceil calls have a separate notice from final rounding policy.
- In-memory only: no formula persistence or manufacturing substitution. General
  drag/drop expression blocks and versioned formula storage remain future work.
- Widget regressions added for unit errors, live result and invalid sample input.
- Analysis clean. Existing suite cases passed; both sandbox tests passed after adjusting test viewport to include lazy-list results. No commit/push/device verification.

## Claude review of Codex's formula lab (expression_sandbox.dart) — 2026-12-05

Review only; no source changed.

### Checks (run by Claude)
- Engine: analyze clean, 123 passed. App: analyze clean, 43 passed.
- `dart format --set-exit-if-changed` FAILS again:
  apps/pvc_diamond/test/catalogue_versions_ui_test.dart (CI would fail).
- Real Windows release build: lab opens from the catalogue (Σ), default
  `span - deductStart - deductEnd` with 600/34/34; buttons, unit and policy
  dropdowns present.

### Good
- Uses the contract as documented: compile with vocabulary and result unit,
  evaluateMillimetres with an explicit policy, shows `rounded`, Arabic
  `messageAr`, offset/length selection; no persistence, no effect on
  manufacturing formulas; stale result cleared on formula errors.

### Findings
- P1 (crash path): trial values accept a leading minus (`^-?[0-9]+…`), but
  `Rational.parseDecimal` accepts unsigned decimals only, so `-5` throws a
  FormatException that `_calculate` does not catch. setState is skipped and
  the screen keeps the previous message/result. Reproduced in the Windows
  app (typed -5 in span: the stale "enter a valid number" from the
  intermediate "-" stayed). Fix: parse the sign yourself (negate the
  Rational) or reject negatives, and catch FormatException. Engine follow-up
  (Claude, if wanted): a signed `Rational.parse`.
- P2 (usability): the live result and errors render at the very bottom,
  after ten value fields; on a laptop screen they are off-screen while
  editing. Put result/error directly under the expression field.
- P3: exact values print as raw fractions (`1201/3`); show a decimal
  approximation too (e.g. 400.33…) with the exact fraction secondary.
- P3: trial values reject Arabic digits while the expression accepts them;
  reuse the app's `normalizeDigits`.
- P3: hard-coded `Colors.red` / font sizes instead of the app theme.

No commit or push.

## Formula lab fixes (Claude, 2026-12-05, owner asked Claude to fix)

- Engine (formula.dart, additive): `Rational.parse` reads user values with an
  optional sign (`-`, `+`, `−`), Arabic-Indic/Persian digits and `٫`;
  rejects exponents, separators, hex, >30 digits. `toDecimalString(places)`
  and `isApproximate()` for display only. +3 engine tests (126 total).
- expression_sandbox.dart (Codex's file, rewritten in place, same keys):
  - P1 fixed: values parsed with `Rational.parse`; FormatException and any
    other error end in setState, so the screen never keeps a stale message.
    Verified on the Windows build: span `-5` shows `-73 مم`.
  - Result/error box sits directly under the expression and buttons
    (visible without scrolling at 1280×800), styled with the app palette.
  - Fractions: whole-mm result plus "≈ 200.333 مم (601/3)" and a rounding
    note; count/degree results show decimals with the exact fraction.
  - Value labels carry the Arabic name, variable name and unit (the suffix
    used to collide with the number in RTL).
- Tests: new test/expression_sandbox_fixes_test.dart (4: negative values,
  Arabic digits, result position, fraction display); Codex's 2 lab tests
  unchanged and passing.
- `dart format` applied to Codex's catalogue_versions_ui_test.dart
  (formatting only) — the repo format check passes again.

### Checks
- Format clean (46 files). Engine analyze clean, 126 passed. App analyze
  clean, 47 passed. Windows release build run and the lab checked by hand.
- No commit or push.

## Authored formulas inside system versions — catalogue format 3 (Claude, 2026-12-05)

Scope: packages/pvc_engine only. New `lib/src/system_formulas.dart`
(exported), changes in `lib/src/catalogue.dart`, new
`test/catalogue_formulas_test.dart` (12 tests), two assertions in
`test/catalogue_versions_test.dart` updated from "format 2" to
`catalogueFormatVersion`. No app or database file changed. Reviewed first:
expression_sandbox.dart (in-session only, general vocabulary).

### Contract
- `FormulaTarget` says what a formula computes and fixes its vocabulary and
  unit (all mm today):
  - `sashSpan`, `mullionLength`, `fixedGlass`: span, deductStart, deductEnd
  - `sashGlass`: sash, glassDeduction
  - `cutLength`: finished, weld, weldedEnds (count)
  - `experiment`: `windowPieceVocabulary` (what the lab uses today)
  Each has `labelAr` and `vocabulary` for the editor.
- `SystemFormula(target:, formula: SourcedFormula)` compiles on construction
  against the target vocabulary; unknown names, unit errors or a non-mm
  result throw ArgumentError (FormatException from JSON). `.compiled` is
  ready to evaluate.
- `CatalogueSystem.formulas` (default empty): unique formula IDs per version;
  `formula(id)`; `copyWith(...)` keeps every field including formulas.
- `WorkshopCatalogue.putFormula(key, f)` adds/replaces by ID,
  `removeFormula(key, id)`; both refuse APPROVED versions (frozen — create a
  new version first). `createSystemVersion` and `cloneSystem` copy formulas
  as independent objects (same IDs, expressions, formulaVersion, provenance);
  the new version is experimental.
- JSON format 3: each system entry has `"formulas": [{"target": "...",
  "formula": {SourcedFormula}}]`, strict keys. `migrateCatalogueJson`
  chains 1 -> 2 -> 3 (formats 1/2 get empty lists; a "format 2" document
  that already has formulas is rejected as malformed).
- Design snapshots: unchanged (SystemDefinition JSON has no formulas; tests
  show snapshot round trip and that an authored "-99mm" formula does NOT
  change `calculateGridWindow`). Authored formulas are authoring/trial only.

### Example (saving from the lab into a version)
```dart
final key = system.key;                       // must be a non-approved version
final f = SystemFormula(
  target: FormulaTarget.sashSpan,
  formula: SourcedFormula(
    id: 'sash.span',
    expression: 'span - deductStart - deductEnd',
    resultUnit: FormulaUnit.mm,
    rounding: MillimetrePolicy.exact,
    formulaVersion: 1,
    provenance: Provenance(source: note, evidence: EvidenceLevel.assumption),
  ),
);                                              // throws ArgumentError if invalid
catalogue = catalogue.putFormula(key, f);       // then CatalogueRepository.save
final mm = catalogue.system(key.systemId, key.version)!
    .formula('sash.span')!.compiled
    .evaluateMillimetres({'span': 600, 'deductStart': 34, 'deductEnd': 34}).mm; // 532
```
JSON (one system entry, abridged):
```json
{"companyId":"co","derivedFrom":null,"definition":{…},
 "formulas":[{"target":"sashSpan","formula":{"syntaxVersion":1,"id":"sash.span",
   "expression":"span - deductStart - deductEnd","resultUnit":"mm","rounding":"exact",
   "formulaVersion":1,"reviewedBy":null,
   "provenance":{"source":"…","evidence":"assumption","note":""}}}]}
```

### REQUIRED app change before saving any formula (Codex)
- catalogue_page.dart rebuilds `CatalogueSystem(companyId:, derivedFrom:,
  definition:)` in three places (company rename, system rename, formula
  value edits). Those calls would silently DROP saved formulas. Replace them
  with `system.copyWith(definition: …)` / `copyWith(...)`. No data is lost
  today only because the lab does not save yet.
- The lab should pick a target, compile with `target.vocabulary`, and save
  with `putFormula` into an experimental version (offer "new version" when
  the selected one is approved).
- Stored catalogues (format 2 rows and backups) migrate on load and are
  written as format 3 on the next save.

### Checks
- Engine: format clean, analyze clean, 138 tests passed (12 new).
- App (read-only check): flutter analyze clean, 47 tests passed.
- No commit or push.

## B3 — golden examples per system version + approval gate (Claude, 2026-12-05)

Task: docs/tasks/CLAUDE-005.md. Scope: packages/pvc_engine only. New
`lib/src/golden_examples.dart` (exported), changes in `catalogue.dart`
(catalogue format 4), new `test/golden_examples_test.dart` (13 tests), two
test assertions in catalogue_formulas_test.dart moved to
`catalogueFormatVersion`. No app/database change.

### Reference items
- PDF §9.1 "every formula has a version, a linked test and a reviewer";
  §6.1 verification table (p.12); roadmap B3 (examples gate approval) and
  part of B10 (experimental vs approved, frozen approved versions).

### Contract
- `GoldenExample(id, target, expectedMm, provenance, noteAr, …inputs)`:
  sashSpan/mullionLength/fixedGlass take spanMm+start+end; sashGlass takes
  sashMm; cutLength takes finishedMm+weldedEnds (0–2). Inputs must match
  the target. Strict JSON (`inputs` holds only the target's keys).
- `checkExamples(definition, examples, formulas)` / `CatalogueSystem.verify()`
  -> `ExampleCheck(example, rule: 'deductions'|formulaId, actualMm, problem,
  passed)`. Deductions are today's engine rules; every authored formula of
  the same target is checked too (with its own rounding policy). Unknown
  deductions (e.g. fixed glass) are reported as problems, never guessed.
- `atlantik750ReferenceExamples`: the 9 PDF p.12 cases = 12 numeric checks;
  the experimental fixture passes all 12 (roadmap's "§6.1 numbers exactly").
- CatalogueSystem: `examples` (unique IDs), `approvedBy` (only on approved
  versions; null for pre-format-4 approvals), `copyWith(examples:)`.
- WorkshopCatalogue: `putExample` / `removeExample` (experimental versions
  only); `approvalBlockers(key)` -> Arabic reasons; `approveVersion(key,
  approvedBy:)` succeeds only when there are no blockers, else throws
  `ApprovalRefused(reasons)`. Blockers: any unverified value, missing
  example for sashSpan / mullionLength / sashGlass, any failing check, any
  authored formula without `reviewedBy`. New versions/clones copy examples,
  start experimental, approvedBy null.
- Catalogue format 4: system entries add `"examples": [...]` and
  `"approvedBy": null|"name"`; migration chain 1->2->3->4.
- The experimental Atlantik set is NOT approvable (9 unverified values).

### For Codex (UI)
- Show `verify()` per version as a table (example, rule, expected, actual,
  ✓/✗, problem) and `approvalBlockers` next to an "اعتماد" button that calls
  `approveVersion`; seed a version's examples with
  `atlantik750ReferenceExamples` only for the experimental template.
- IMPORTANT: catalogue_page.dart still rebuilds `CatalogueSystem(...)`
  directly in three places; besides formulas, that now also drops
  `examples` and `approvedBy`. Switch those to `copyWith`.

### Checks
- Format clean (50 files). Engine analyze clean, 151 tests passed (13 new).
- App (read-only check): flutter analyze clean, 47 tests passed.
- No commit or push.

## B4 + B5 — steel and accessory rules, materials list (Claude, 2026-12-05)

Task: docs/tasks/CLAUDE-006.md. Scope: packages/pvc_engine only. New
`lib/src/materials.dart` (exported), changes in `catalogue.dart` (catalogue
format 5), new `test/materials_test.dart` (14 tests), two migration tests
updated to strip the new keys. No app/database change.

### Reference items
- Plan PDF #4 (steel per profile, by thickness), #8 (accessory rules with
  conditions: "keep every 50 cm of perimeter", hinges by size/weight,
  espagnolette by sash height), data model "AccessoryRule: condition,
  formula, material"; Uptime analysis p.2–8 (profile chooses steel type;
  accessory = code, unit, quantity = formula + condition). The plan notes
  that complete hardware rules need the Roto/Siegenia/Winkhaus catalogue,
  so NO real hardware or steel data was added; tests use TEST-ONLY rules.

### Contract
- `SteelRule(id, profileId, steelCode, steelName, endDeduction: SourcedMm,
  minPieceLengthMm?)`: steel = finished piece length − 2 × deduction, for
  pieces of the referenced profile's role; shorter pieces than the minimum
  get none. Must reference a profile of the same version.
- `AccessoryRule(id, materialCode, nameAr, unitAr, openings, conditions:
  [RangeCondition(variable, min?, max?)], quantity: SourcedFormula(count))`.
  Variables (`accessoryVocabulary`, per cell): windowWidth/Height,
  cellWidth/Height, sashWidth/Height/Perimeter (opening cells only),
  glassWidth/Height. Example: `ceil(sashPerimeter / 500mm)`; hinges 2 when
  `sashHeight ≤ 1200`, 3 when `≥ 1201` (two rules).
- `catalogue.materialsFor(versionKey, gridCalculation)` ->
  `MaterialsCalculation(profiles: [ProfileLine code/role/pieces/total cut
  length/stock length], steel: [SteelLine], accessories: [AccessoryLine
  totals for all windows], unresolved: [Arabic reasons])`. Unresolved:
  no profile for a role, several profiles for one role, a sash variable
  on a fixed cell, a non-whole or negative quantity (that rule then reports
  NO partial total), steel longer deductions than the piece.
- CatalogueSystem: `steelRules`, `accessoryRules` (unique IDs across both),
  `copyWith(steelRules:, accessoryRules:)`. WorkshopCatalogue:
  `putSteelRule`, `putAccessoryRule`, `removeMaterialRule` (experimental
  versions only). New versions/clones copy rules; steel rules are remapped
  to the copied profile IDs.
- Approval blockers now also include unverified steel deductions and
  accessory formulas that are unverified or have no reviewer.
- Catalogue format 5 (`steelRules`, `accessoryRules` per system entry);
  migration chain 1->…->5. Manufacturing calculation and design snapshots
  unchanged; bar counts await the cutting optimiser (D3).

### For Codex (UI)
- A "مواد" view per design: `materialsFor(activeKey, calc)` with profile
  totals, steel list, accessories and the `unresolved` list shown plainly.
- Rule editors per version (steel: profile picker + deduction with source;
  accessory: openings, range conditions, count formula using the formula
  lab with `accessoryVocabulary`).
- catalogue_page.dart's direct `CatalogueSystem(...)` rebuilds now also drop
  steel/accessory rules — use `copyWith` (third reminder).

### Checks
- Format clean (52 files). Engine analyze clean, 165 tests passed (14 new).
- App (read-only check): flutter analyze clean, 47 tests passed.
- No commit or push.

## B9 + B6 — saw settings, purchase units, purchase list (Claude, 2026-12-05)

Task: docs/tasks/CLAUDE-007.md. Scope: packages/pvc_engine only. New
`lib/src/saw.dart`, `lib/src/units.dart` (both exported), new
`test/saw_units_test.dart` (8 tests). No catalogue format change, no app or
database change, no real blade/bar/package sizes seeded.

### Reference items
- Plan PDF #15 (saw settings per type: blade thickness, bar length, minimum
  offcut, weld addition, allowed angles), #11 (purchase vs usage unit:
  bar/kg -> metre, sheet -> m², roll, box), #50 (cost by full bars with
  waste, or by pieces), #10 small materials (already via B5 accessory rules).

### Contract
- `SawSettings(id, nameAr, material: CutMaterial.pvcProfile|steel,
  kerfMicrometres, trimStartMm, defaultBarLengthMm?, minReusableOffcutMm?,
  allowedAngles, provenance)`; strict JSON. Kerf is µm (3.2 mm = 3200).
  Decision: the weld allowance stays ONLY in the system version (it already
  feeds cut lengths); a saw JSON with a weld field is rejected.
  - `anglesProblems(calc)`: Arabic list of pieces with angles the saw can't cut.
  - `barsLowerBound(lengths, barLengthMm)`: each piece costs length + kerf,
    each bar loses the start trim; returns bars (a FLOOR, not a plan),
    total with kerf, usable length, and pieces too long for any bar.
- `UsageUnit` (metre, squareMetre, piece, kilogram, litre) and
  `UnitConversion(materialCode, purchaseUnitAr, usageUnit,
  usagePerPurchase: Rational, provenance)`; `purchaseFor(usage)` rounds UP
  and reports leftover + `roundedUp`. Strict JSON with exact ratio strings.
- `purchaseList(calc, materials, conversions: {code: conversion}, saws:
  {CutMaterial: SawSettings})` -> `PurchaseList(lines, unresolved)`.
  Profiles and steel: bar lower bounds (`isLowerBound: true`) using the
  saw of their material and the bar length from the conversion (must be a
  whole mm). Accessories: summed by material code, then packages. Missing
  conversion, wrong usage unit, missing saw, pieces longer than a bar ->
  Arabic `unresolved`, never a guess.

### For Codex (UI)
- Workshop settings screen: saw setups per material; per-material purchase
  conversions (with source). A "شراء" tab next to "مواد" showing
  `purchaseList` with a clear "حد أدنى — قبل تحسين القص" label on bars.

### Next (engine)
- D3 cutting optimiser (#71–#75): deterministic bar plans with kerf, trim,
  reusable offcuts first (#72), per-bar layout data for the drawing (#73),
  real waste vs kept offcuts (#74), grouping by colour (#75). It will
  replace the lower bounds above.

### Checks
- Format clean (55 files). Engine analyze clean, 173 tests passed (8 new).
- App (read-only check): flutter analyze clean, 47 tests passed.
- No commit or push.

## D3 — cutting optimiser (Claude, 2026-12-05)

Task: docs/tasks/CLAUDE-008.md. Scope: packages/pvc_engine only. New
`lib/src/cutting.dart` (exported), new `test/cutting_test.dart` (12 tests,
including 200 seeded random cases). No app/database change.

### Reference items
- Plan PDF #71 (least waste incl. blade), #72 (offcuts first; kept above a
  limit), #73 (per-bar layout with piece numbers and remainder), #74
  (summary: bars, pieces, real waste vs kept offcuts), #75 (per colour,
  high-waste warning), #64 (several orders together), §9.3.

### Contract
- `CutRequest(materialCode, colour, lengthMm, quantity, label, origin)`;
  `StockOffcut(id, materialCode, colour, lengthMm)`;
  `CuttingSetup(barLengthMm, saw: SawSettings)`.
- `planCutting(requests:, setup:, offcuts:, wasteWarningPercent: 20)` for
  one material+colour -> `CuttingPlan`:
  - `bars: [BarPlan(index, source newBar|offcut, offcutId, lengthMm,
    trimMm, cuts: [CutPlacement(number, label, origin, lengthMm,
    startMicrometres)], remainderMicrometres, remainderKind
    keptOffcut|waste|none, highWaste)]`
  - `unplaced` (longer than any bar/offcut), `newBars`, `offcutsUsed`,
    `pieceCount`, `pieceLengthMm`, `keptOffcutsMm`, `wasteMicrometres`
    (trim + kerf + discarded remainder), `efficiency`,
    `lowerBoundNewBars`, `provablyMinimal`.
- `planAll(requests, setups: {code: setup}, offcuts:)` groups by
  material+colour (sorted) and returns `(plans, missingSetupCodes)`.
- `cutRequestsFor(calc, materials, origin:, colour:)` builds requests from a
  design: PVC pieces by catalogue profile code, steel by steel code.
- Algorithm: best-fit decreasing, deterministic tie-breaks (length desc,
  label, origin; offcuts shortest first, then ID); kerf after each piece
  except when the remainder is smaller than one kerf; new bars lose the
  start trim, offcuts do not. Lower bound: B bars need at least
  Σlen + kerf·(n−B), offcuts absorb at most (length + kerf) each, so
  B ≥ ⌈(Σ(len+kerf) − Σ(offcut+kerf)) / (usable+kerf)⌉. When the plan meets
  it, `provablyMinimal` is true.
- Conservative: tip-to-tip lengths, no mitre nesting. Remainders are kept
  in whole millimetres (sub-mm goes to waste).

### For Codex (UI)
- Cutting view per order (or several selected orders): one row per bar —
  coloured pieces with their numbers and the remainder (red when waste,
  #73), badges for offcut source and high waste; summary per material
  (#74) with "مثالي مثبت" when `provablyMinimal`. Saw on tablet (#70) can
  tick `CutPlacement.number`.
- `purchaseList` bars can switch from the lower bound to `plan.newBars`.

### Not yet
- Offcut stock persistence (A1 DB / F5), colour taken from the order (no
  colour field on designs yet), comparison with PDWin waste on real orders
  (roadmap gate D — needs the owner's data).

### Checks
- Format clean (57 files). Engine analyze clean, 185 tests passed (12 new).
- App (read-only check): flutter analyze clean, 47 tests passed.
- No commit or push.

## C8 — sliding windows (Claude, 2026-12-05)

Scope: packages/pvc_engine only. New `lib/src/sliding.dart` (exported),
new `test/sliding_test.dart` (9 tests). No catalogue/app/database change.

### Reference items
- Plan PDF #38 (sliding: 2/3/4 sashes, fixed + moving, mesh, lift-and-slide,
  overlap formula) and §6.3 "Perge sliding — one example, needs a second":
  sash height = H − 94, sash width (two sashes) = (W − 12) ÷ 2; the two
  sashes together exceed the OPENING (inside the frame) because of the
  overlap. §6.2 Ultratec (one hinged example, semantics unclear) not used.

### Contract
- `SlidingSystemDefinition(reference, widthRules: [SlidingWidthRule(count,
  deduction: SourcedMm)], sashHeightDeduction, frameCornerAngle,
  sashCornerAngle, weldAllowancePerWeldedEnd, widthRounding: (policy,
  provenance), sashGlassWidthDeduction?, sashGlassHeightDeduction?)`.
  Sash width = (W − deduction for that sash count) ÷ count; height =
  H − sashHeightDeduction. Only DECLARED sash counts calculate. Rounding of
  fractional widths must be declared with a source; `exact` = unknown ->
  fractional widths are refused.
- `SlidingWindowDesign(widthMm, heightMm, sashCount, quantity, system)` ->
  `calculateSlidingWindow` -> `SlidingWindowCalculation(sashWidthMm,
  sashHeightMm, widthRounded, pieces, glass, notCalculated)`. Frame 2+2 and
  sash 2×count + 2×count pieces at 45° with the declared weld; glass only
  when both glass deductions exist. Not calculated (no source): glass for
  Perge, mesh, lift-and-slide, tracks/rollers, steel.
- `experimentalPergeSliding`: two sashes only; 12 and 94 from the PDF
  (referenceDocument); angles, weld 0 and rounding are assumptions, so odd
  outer widths (e.g. 1501) are refused and nothing is approvable.
- Sliding is a separate calculation: grid windows, design snapshots and the
  catalogue are unchanged. Storing sliding systems in the catalogue,
  snapshots and the cut sheet are follow-ups once a second Perge example
  (or catalogue data) confirms the rule.

### Needs from the owner
- A second Perge example (outer size -> sash size) and Perge glass, mesh and
  roller data; how the workshop rounds a half-millimetre sash width.

### Checks
- Format clean. Engine analyze clean, 194 tests passed (9 new).
- App (read-only check): flutter analyze clean, 47 tests passed.
- Not committed.

## Codex app integration after cdc76d1 (owner tasks 1–5)

### Data-loss fix FIRST
- catalogue_page.dart metadata/value edits now use copyWith through
  system_edits.dart instead of reconstructing CatalogueSystem. All formulas,
  examples, steel/accessory rules, lineage and approvedBy are retained.
- version_preservation_test.dart tests company/name/value edits on a populated
  version, plus approvedBy retention. packages/pvc_engine unchanged.

### Examples / approval / formulas
- version_checks_page.dart: per-example checks (rule, expected, actual, pass/fail,
  reason), example add/delete via putExample/removeExample; approveVersion with
  named approver and ApprovalRefused.reasons. Approved versions lock editing.
- expression_sandbox.dart: FormulaTarget chooser, target-specific vocabulary,
  explicit source (assumption), save SystemFormula via putFormula in the catalogue
  version. Approved versions offer creation of a new version instead of editing.
- Existing authoring-only semantics preserved: no replacement of manufacturing
  deductions by authored expressions. Numeric edits still create new versions.

### Materials / buying / rules / cutting
- material_rules_page.dart: sourced SteelRule and AccessoryRule editors via
  catalogue methods, opening selection and accessoryVocabulary insertion.
- production_page.dart: materialsFor active version, profile/steel/accessory lines
  and unresolved; purchaseList with lower-bound labels; planAll/cutRequestsFor,
  actual-position bar diagrams, numbered pieces, waste/kept remainder colours
  from theme, offcut/high-waste badges and material summaries/minimality.
- Select additional saved designs for joint cutting; their own formula snapshots
  recalculate each, material lookup stays version-specific. Current saved design
  excluded to prevent counting it twice. Missing setups/unknowns stay explicit.
- Offcuts can be entered with a source/label for THIS SESSION, not inventory.
  Piece tick marks are session-only; no production history claim.
- workshop_settings_page.dart / data/workshop_settings.dart: sourced saw setup
  per material kind and UnitConversion per material code. Atomic native JSON
  settings file in application support directory; no guessed values seeded.

### Files / checks / practical limits
- New tests: version_preservation_test.dart, production_screens_test.dart,
  version_workflow_test.dart (390 px layouts, approval refusal, formula save,
  settings round trip, bar geometry). Final full test run recorded below.
- No engine change, no schema change, no commit/push. No sliding work started.
- Not tested: actual Windows/mobile run, printer, live workshop input or
  performance on large batches. These are functional first-pass screens, not
  a claim of reference visual parity or production approval.
- Workshop settings file is NOT yet included in design/catalogue backups.
  Offcut inventory persistence and durable saw progress remain future work.
- Material-code collisions across profile/steel need a domain decision; steel
  angle metadata is absent in engine results (shown as unresolved/experimental).
- Rule editors cover end deductions, opening types and quantity expression;
  optional steel minimum length / accessory condition-range UI is not exposed yet.
- For any deeper engine contract change, propose in handoff; do not edit engine.

### Final verification / follow-up
- dart format applied; flutter analyze clean. Full app suite: 55 passed.
  Final focused rerun covers version workflows, phone screens and preservation.
- Desktop examples use a six-column verification table; phone uses cards.
- Updating an existing material rule retains optional conditions / steel minimum
  length that this first-pass editor does not expose.
- No modifications under packages/pvc_engine (git diff checked), no commit/push.
- Settings are stored as a separate atomic app-support JSON document, not SQLite;
  back up that file separately until workshop settings enter the backup contract.
- An engine follow-up is proposed: explicit steel cut-angle metadata, and a
  validated material identity spanning profile/steel/accessory codes. No engine
  change was made here. Perge/sliding UI remains deliberately untouched.

## Claude end-to-end run on real Windows — 2026-12-05 (Codex batch: catalogue, approval, materials, purchase, cutting)

Release build of the current working tree, run by Claude with computer use
on the owner's PC. The owner's database was copied first (scratchpad
`db-before-e2e`). Test data left in the real app: profiles F-TEST/S-TEST/
M-TEST (F-TEST bar 6500), example `ex.tilt600`, formula `sash.span`, saw
`saw.pvc`, conversions for F/S/M-TEST (6.5 m bars), designs «طلبية أ»
(1200×1500, 2 sashes) and «طلبية ب» (1800×1500, 3 sashes) on «نظام تجربة».

### Passed (checked by hand against the numbers)
1. Catalogue: 3 profiles added with roles; unknown thickness/bar shown as
   «غير معروفة/غير معروف»; bar length 6500 saved.
2. Example 600 frame–frame = 532 ✓; formula `sash.span` saved into the
   version with target «مقاس الضلفة», variables narrowed to the target;
   after killing and relaunching the app both persist and the formula is
   checked against the example (two ✓ rows). Approval refused with 11
   reasons (9 unverified values + no mullion/glass example).
3. Design «طلبية أ»: materials frame 5400 mm/4, sash 7940/8 (553×1432),
   mullion 1422/1 ✓; purchase without conversions lists each code as
   missing ✓; with saw + conversions: 1 / 2 / 1 bars (lower bound) ✓;
   cutting: F-TEST one bar 1500,1500,1200,1200, kept offcut 1077, waste
   23.0 mm, «مثالي مثبت» ✓.
4. «طلبية ب» + «طلبية أ» combined: 8 frame pieces numbered 1–8, each once,
   origins «الحالي»/«طلبية أ», 2 bars proven minimal, mullion 3 pieces in
   one bar; the open design is excluded from the list (no double count) ✓.

### Findings (app, for Codex)
- P2: «تصميم جديد» resets to the built-in Atlantik template instead of the
  catalogue system the user chose; the second order was saved on the wrong
  system until switched by hand (its materials would not resolve). Keep the
  user's chosen catalogue version for new designs; only drop a historical
  version that came from opening an old design.
- P2: the company tile in the catalogue collapses after every save (each
  profile/edit needs re-expanding).
- P2: raw fractions shown to users: purchase metres «3383/625 م», conversion
  «1 عمود = 13/2 م». Use `toDecimalString()` (exact value secondary).
- P2: approval asks for the approver name before showing blockers; show
  `approvalBlockers` first and only ask for a name when it is empty.
- P3: reused hint «الاسم (مثلاً: مطبخ أبو أحمد)» on profile code, approver
  and formula-ID dialogs; English labels: role `frame` in the profile edit
  dropdown, saw `pvcProfile`, rule `deductions` in the checks table; the
  «غير محسوب» heading shows with an empty list; saved formulas are not
  listed on the system card; bar diagrams read right-to-left (remainder
  first) — consider drawing the bar start on the right or labelling it.

### Fixed by Claude (engine)
- `approvalBlockers` showed code keys and evidence names (frameCornerAngle,
  referenceDocument). Added `formulaLabelAr(key)` and
  `evidenceLabelAr(level)` (system_definition.dart) and used them; test
  asserts Arabic names and no code keys. Codex can reuse both helpers.

### Checks
- Format clean. Engine 194 passed. App analyze clean; full suite 55 passed
  (one run failed «save, edit, save again…» under memory pressure — 463 MB
  free — then passed alone and in a full re-run: timing-sensitive test).
- Not committed.

## Codex — Windows findings fixes + durable production state (2026-12-05)

Read AGENTS.md and the preceding Codex/Claude real-Windows notes before edits.
Scope: apps/pvc_diamond plus this handoff. Pre-existing Claude engine changes
are untouched. No commit/push, and the owner's live database was not opened.

### Windows findings addressed
- Designer keeps a separate last catalogue-selected SystemDefinition. Opening
  a historical design changes only the active design system. New uses the last
  catalogue selection, persisted in SQLite and restored at app startup. A failed
  preference read blocks saving until the user selects a system explicitly.
- Catalogue company expansion uses a PageStorageKey per company plus an explicit
  expanded-ID set; consecutive profile saves leave the company expanded.
- DecimalAmount displays Rational.toDecimalString(places:2); exact rational is
  secondary small text only when the displayed decimal is approximate.
- Approval blockers are visible before any action; approval is disabled while
  blockers exist. Reviewer name is requested only after the blockers check passes.
- Shared dialogs use the actual heading as field label/hint; profile/saw/check
  roles are Arabic, empty unresolved headings are hidden, stored formulas are
  shown with ID/target/expression/source, and the bar start is labelled.
- Reused engine formulaLabelAr / evidenceLabelAr, removed duplicated translation
  maps (formula key ordering remains an app list, not a translation dictionary).

### SQLite schema 3 / production_repository.dart
- Explicit 1->2->3 and 2->3 migrations add workshop_records, stock_offcuts and
  cut_jobs without replacing designs or catalogue. Settings, preferred system,
  batch selections, stock sources, immutable plans, checkmarks and confirmations
  are durable. consumed_by references the cut job.
- Legacy workshop JSON is read once into SQLite at native startup; original file
  is retained. New settings edits write SQLite, not a parallel JSON settings file.
- Cutting identity uses saved design/input geometry, version/material bindings
  and physical saw settings. Cosmetic names/approval/provenance do not clear
  progress; calculation output changes alone do not rewrite a stored saw plan.
- Confirmed jobs are locked and confirmation is idempotent. One transaction
  validates/consumes available source offcuts, marks completion and inserts kept
  remainders. Cancellation or ordinary piece checkmarks do NOT add stock.
- Two jobs cannot consume the same offcut. Backups validate plan bounds,
  quantities/checkmark references, stock/job links and confirmed remainders.
- Saved designs are required before recording saw progress/confirming production;
  unsaved designs still preview a plan and display the save-first instruction.

### Backup format 3
- A transaction captures designs/catalogue and all production records consistently.
  Format 3 preserves saved-design IDs so restored cut identities still resolve.
- Restore validates first, takes a safety backup, then restores everything in one
  SQLite transaction. Formats 1/2 remain readable and preserve current production
  state when those older files contain none of it.
- Production settings/offcuts/checkmarks are now INCLUDED (previous limitation
  above is superseded). Existing plain-JSON backup encryption limitation remains.

### Tests / evidence
- production_persistence_test.dart: actual SQLite file close/reopen, v1/v2 schema
  upgrades preserving designs, legacy JSON migration, backup v1/v2/v3 compatibility,
  exact state restore, corrupt-state rejection, idempotent confirmation and
  conflicting offcut consumption.
- windows_findings_ui_test.dart: preferred catalogue version across New / opening
  an old design / restarting widgets; two consecutive profile additions; saved
  formula display; decimal formatting; blocked approval; Arabic roles; cut marks
  across route restart; cancelled/completed confirmation and 390px layout.
- widget_test.dart startup helper now allows real SQLite work to finish rather
  than relying on fake-frame timing for the new async preference initialization.
- Final format/analyze/full-suite results follow below.
- Not repeated here: real Windows process/UI run, actual mobile device, printer,
  power-loss testing, production catalogue verification or performance at scale.
  Reopening a real SQLite file and widget tests are not claimed as device tests.

### Final checks for this increment
- dart format lib test: clean after fixes.
- flutter analyze --no-pub: No issues found.
- flutter test --no-pub --concurrency=2: 70 passed (full suite).
- git diff --check: passed (line-ending advisory only for this handoff).
- Automated 390px tests and actual temporary SQLite close/reopen passed; no
  fresh real-device/Windows process run, live user DB migration or printer test.
- No commit or push. Existing Claude engine edits were preserved without changes.

## Claude review + Windows re-test of Codex's fix batch (persistence, UI) — 2026-12-05

Review and real-device run only; no source changed in this step.

### Checks
- Format clean (72 files). Engine 194 passed. App analyze clean, 70 passed.
- Owner DB copied first (scratchpad `db-before-v3`). Real upgrade v2 -> v3:
  3 designs kept; tables workshop_records, stock_offcuts, cut_jobs created;
  legacy settings imported (saw.pvc, F/S/M-TEST conversions).

### Confirmed fixed on Windows
- Catalogue company tile stays open after saving; profile role shows «ضلفة»;
  saved formulas listed on the version card.
- Approval page shows the Arabic blockers first and disables the button;
  checks table rule reads «الخصومات».
- Choosing a catalogue system then «تصميم جديد» keeps «نظام تجربة».

### P1 — cutting plans cannot be saved when the saw has a start trim
- Symptom (Windows, saw.pvc trim 10 mm): cutting tab shows «تعذّر حفظ خطة
  القص. لم يُسجَّل أي قص أو باقٍ.», tick boxes disabled; cut_jobs stays 0,
  so no cut can be confirmed and no offcut reaches stock.
- Cause: `CutPlacement.startMicrometres` is measured from the bar start
  AFTER the trim (engine cursor starts at 0 — see cutting.dart doc).
  `plansFromJson` in production_repository.dart sets `var end = trim * 1000`
  and rejects `start < end`, so the first piece (start 0) fails validation.
  Tests never used a non-zero trim.
- Fix: validate in the engine's frame of reference: `end = 0`, and
  `start + mm*1000 <= (length - trim)*1000 - remainder`. Add tests with
  trim > 0 (new bar) and trim 0 (offcut), plus a save/confirm/restart run.
  The engine contract is unchanged; Claude will add a clearer
  `absoluteStartMicrometres` helper only if Codex asks.

### Minor
- Switching the system on an untouched new design triggers the discard
  dialog («تعديلات على «تصميم جديد» لم تُحفظ»); treat a system switch on a
  pristine new design as not dirty, or reword.
- Not yet re-tested on Windows because of the P1: confirm-cut, offcut into
  stock, re-confirm without duplicates, restart persistence, backup/restore
  of production data.


## Codex fix after Claude Windows review — 2026-12-05

### P1: start-trim cutting persistence
- Fixed apps/pvc_diamond/lib/data/production_repository.dart: placements use the
  engine coordinate frame AFTER trim. Start validation at zero and bound cuts
  and remainders by (lengthMm - trimMm), preserving overlap checks.
- Fixed apps/pvc_diamond/lib/features/production/production_page.dart: diagram
  converts relative placements to physical bar positions by adding trimMm.
- production_persistence_test.dart: new 10 mm trim regression with 3.2 mm kerf,
  actual SQLite close/reopen before and after confirmation, checked cuts, saved
  offcut (5883 mm), backup/restore, and idempotent confirmation. Added invalid
  cut/remainder bounds tests; existing zero-trim source-offcut path retained.
- production_screens_test.dart: 390px diagram verifies physical trim offset.
- windows_findings_ui_test.dart: existing phone cut/check/cancel/confirm workflow
  now uses a 10 mm start trim instead of zero.

### Checks
- dart format lib test: clean.
- flutter analyze --no-pub: No issues found.
- Full Flutter suite: 73 passed, including 390px tests.
- Engine suite: 194 passed; no engine source was modified.
- git diff --check: passed (handoff line-ending advisory only).

### Limits / next review
- Actual Windows app process, owner database, and physical saw NOT exercised in
  this fix. Claude should repeat Windows confirmation, stock entry, restart and
  backup/restore against a safely copied database with saw trim 10 mm.
- Minor pristine-design discard prompt reported by Claude remains for a separate
  UI follow-up; this increment addresses the blocking cut persistence defect.
- No commit or push. Existing uncommitted work preserved.


## Codex follow-up: reuse confirmed offcut and pristine system switch — 2026-12-05
- Re-read Claude's Windows review and verified the existing P1 fix still uses
  end = 0 and (length - trim) bounds; physical diagram adds trim at display only.
- App-only change: designer_page.dart updates the clean baseline after selecting
  a catalogue system ONLY for an untouched, unsaved new design. Edited or saved
  designs keep their existing dirty-state protection.
- windows_findings_ui_test.dart now explicitly requires no discard dialog after
  choosing a system then New (previous test tolerated dismissing that dialog).
- production_persistence_test.dart extends the actual SQLite restart regression:
  the confirmed 5883mm offcut is used by the next order before any new bar, with
  trim 0 despite saw trim 10; saving/confirming consumes that exact inventory ID.
- Existing tests cover marking, confirmation, close/reopen, idempotence and backup.
- Native Windows UI attempt: both CUA and node_repl/@oai/sky failed at tool
  initialization: "failed to write kernel assets: The system cannot find the path
  specified. (os error 3)". No app UI action or owner database changes performed.
  Thus no fresh native process/restart/backup UI verification is claimed.
- No engine changes, commit or push. Check results recorded below.

### Follow-up checks
- dart format lib test: clean after formatting the extended persistence test.
- flutter analyze --no-pub: No issues found (130.1s).
- flutter test --no-pub --concurrency=2: all 73 passed, including next-order
  offcut reuse and no pristine-design discard dialog, with 390px UI coverage.
- One overlapping test invocation could not replace native_assets/windows/
  sqlite3.dll while another test run held it. That invocation did not run tests;
  the separate full run completed successfully. No production database touched.
- git diff --check: passed, handoff line-ending advisory only.


## Claude review + Windows re-test of the start-trim fix — 2026-12-05

### Code review
- production_repository.dart `plansFromJson`: validation now uses the engine
  frame (cursor from 0, bound `(lengthMm - trimMm)*1000 - remainder`). Correct.
- production_page.dart diagram adds `trimMm*1000` to the relative start. Correct.
- Engine 194 passed, app 73 passed, `flutter analyze` clean (re-run by Claude).

### Windows (release build, owner DB copied first; saw.pvc trim 10 mm, kerf 3.2)
- «طلبية أ»: plan saved (cut_jobs row 1), tick survived app restart.
- Confirm: job confirmed; stock got exactly one row each: F-TEST 1077,
  M-TEST 5064, S-TEST 4821 (6500 − 10 − 5400 − 4×3.2 = 1077.2 → 1077).
- «طلبية ب»: M-TEST cut from offcut 5064 (left 2213), S-TEST from 4821
  (left 515); F-TEST correctly did not use 1077 (no piece fits).
- Backup → restore: confirmed job, 3 offcuts and settings preserved;
  automatic before-restore backup created.
- P1 closed.

### Minor findings (Codex, UI)
1. Restore dialog says only "designs will be replaced", but restore also
   replaces the catalogue, stock offcuts and cut jobs. Say so.
2. Stock lines show internal ids (`cut_1_0_1`). Show the readable source
   («من خطة 1 · عود 1») and keep the id hidden or secondary.
3. (Still open) system switch on a pristine new design triggers the
   discard dialog.
- Addendum (Claude, Windows, same 21:15 build which already contains Codex's
  21:09 follow-up): choose «نظام تجربة» from the catalogue on a pristine new
  design, then «تصميم جديد» → no discard dialog. Minor 3 closed.
- Still open for Codex: minor 1 (restore dialog wording) and minor 2 (readable
  offcut names instead of `cut_1_0_1`). Codex's 21:09 report predates them.


## Codex: restore scope and readable inventory labels — 2026-12-05
- Read Claude's latest Windows review: previous trim/offcut/backup/pristine-new
  checks were performed by Claude, not a new Codex native run.
- apps/pvc_diamond/lib/features/library/saved_designs_page.dart: confirmation
  names catalogue, workshop settings, offcut stock, cutting plans and checked
  cuts in addition to designs. It states automatic backup of current state is
  made first. Conditional wording preserves accuracy for legacy backups without
  those sections. Backup information card also describes the complete scope.
- apps/pvc_diamond/lib/features/production/production_page.dart: inventory shows
  material code, length and persisted human-readable source (plan/bar for generated
  offcuts), hiding the internal cut_* ID. Sources refresh on load, manual addition
  and confirmation; inventory identity and cutting references remain unchanged.
- apps/pvc_diamond/test/windows_findings_ui_test.dart: 390px restore dialog test;
  existing 390px production workflow now asserts readable F-TEST / 1077mm / plan1
  bar1 source and no internal ID, and preserves stock count through confirmation.
- No engine changes, native Windows rerun, commit or push in this increment.

- dart format lib test: formatted final edits; flutter analyze --no-pub:
  No issues found (164.6s); direct dart analyze lib test also clean.

- First full run exposed a test-fixture error: addOffcut correctly rejects the
  reserved cut_* namespace. Corrected the fixture to generate its 1077mm remnant
  through planCutting -> ensureJob -> confirm, testing the real persisted source.
  Final direct Dart analysis after that correction: No issues found.
- Final full flutter test --no-pub --concurrency=2: 74 passed, including both
  390px regressions. git diff --check passed (handoff line-ending advisory).

## Claude review + Windows check of restore scope / inventory labels — 2026-12-05
- Re-ran: analyze clean, app 74 passed; release build rebuilt.
- Windows: cutting tab lists «F-TEST · 1077 مم · ناتج قص مؤكد: خطة 1، عود 1»
  (no cut_* id). Restore dialog names catalogue, workshop settings, offcut
  stock, cutting plans and checked cuts + automatic backup first (cancelled,
  nothing restored). Backup card text updated.
- All findings from the Windows E2E rounds are now closed.

## Claude — D7 glass order list + D6 saw-angle grouping (engine) — 2026-12-06

### D7 glass (new `packages/pvc_engine/lib/src/glass.dart`, exported)
- `GlassRequest` (width, height, quantity, spec, origin, location, note);
  `glassRequestsFor(calc, origin:, spec:, note:)` builds them from a grid calc.
- `glassOrder(requests, {minimumChargeableAreaMm2})` → `GlassOrder` →
  `GlassOrderGroup` per spec (unspecified '' listed last) → `GlassOrderLine`
  with identical sizes merged (origins, locations, notes unioned), largest
  pane first, never rotated (width × height kept: patterned/coated glass).
- Exact integer mm²: areaMm2PerPane, totalAreaMm2, chargeableAreaMm2 (supplier
  minimum per pane only when the caller gives it — no default). m² display is
  the app's job. `hasUnspecified` = order not ready to send.
- The designer has no glass type yet: spec is caller text (one per design).

### D6 saw angles (`cutting.dart`)
- `CutRequest` and `CutPlacement` gain optional `startAngleDegrees` /
  `endAngleDegrees` (null = unknown, never assumed 90). `cutRequestsFor` fills
  them from the calculation (steel stays null).
- Inside each bar, pieces with the same `AngleSetting` (exact pair, 45/90 ≠
  90/45) are now adjacent; starts recomputed. Which pieces share a bar, the
  remainder and the piece numbers do not change (proved in code, asserted).
- `angleSettingsFor(cuts)`, `BarPlan.angleSettings`, `CuttingPlan.angleSettings`
  = number of saw-head settings when cutting in order.
- Checks: engine 204 passed (+10), app 74 passed, analyze clean on both.

### For Codex (app)
- Persist the angles: `planJson` / `plansFromJson` should write/read
  `startAngleDegrees` / `endAngleDegrees` (optional; old saved plans without
  them must still load). Show the angle per piece on the cut list/bar drawing
  and the settings count per plan.
- Glass tab in production: glass spec field per design (stored with the
  design/order, not in the engine snapshot unless coordinated), list grouped
  by spec, m² with 2–3 decimals, «غير محدد» warning, optional supplier
  minimum in workshop settings, PDF/print for the supplier.


## Codex — D6 saw angles, D7 glass orders, C14 drawing history — 2026-12-06

### D6
- apps/pvc_diamond/lib/data/production_repository.dart serializes optional
  startAngleDegrees/endAngleDegrees; missing/null legacy fields stay unknown.
  Reads validate integer angles in the engine's 1..180 range, without assuming 90.
- features/production/production_page.dart shows each pair in the cut list and
  bar drawing, plus plan.angleSettings (saw settings in execution order).
  Cached historical plans are displayed as saved, never silently recalculated.

### D7 storage and UI
- Designer has a per-design glass specification (single line, max 200 characters).
  Saving design plus glass metadata is one SQLite transaction. Opening loads it;
  New clears it, and changes participate in dirty tracking. The engine snapshot
  contract is untouched. Metadata lives in workshop_records as glass:<designId>.
- ProductionRepository validates this new backup record type. Existing production
  backup/export/restore includes metadata automatically; old designs/records
  without it read as unspecified. No database schema change was needed.
- WorkshopSettings adds optional minimumGlassAreaMm2 and its required source;
  older settings without either still read. Workshop settings UI accepts m²,
  including Arabic digits, with exact whole-mm² precision; blank removes minimum.
  No supplier minimum is invented. Changing glass minimum does not change the
  cutting-job signature or erase saw check marks.
- Production glass tab builds glassRequestsFor for current and applied selected
  saved designs using each design's stored specification, then glassOrder with
  the optional supplier minimum. Distinct types stay separate, identical sizes
  merge through the engine. Both actual and billed area are shown at 3 decimals;
  display rounding works on integer mm², avoiding binary floating-point ties.
- Unspecified glass is explicitly flagged and PDF/export remains disabled until
  every pane has a type. Zero-pane lists also cannot be exported.
- New features/production/glass_order_panel.dart and documents/glass_order_pdf.dart
  provide PDF preview / save / share / print via the existing Printing integration.
  Embedded IBM Plex Arabic fonts, width and height columns kept separately,
  per-type quantities/areas, design origins and supplier-minimum source included.
  Document is labelled experimental; it is not manufacturing approval.

### C14
- features/designer/designer_page.dart stores bounded editor history (100 steps),
  supports Ctrl+Z / Ctrl+Y while drawing has focus, plus visible undo/redo buttons.
  Presets, structural changes, typed dimensions, opening mode, flags, glass type
  and units participate; a drag is one history step. Open/New clear history.
- Clicking a divider selects/highlights it. Arrows move it physically by 10 mm,
  preserving total dimensions, minimum spans and locks. Input-field arrows keep
  normal caret behavior; drawing shortcuts do not intercept typing there.
- Ordered focus traversal ensures Tab moves width -> height -> quantity, then
  other dimension editors on narrow and wide layouts; keyboard Next also works.

### Tests and visual evidence
- production_persistence_test.dart: angles/legacy parsing/invalid angles,
  real SQLite close/reopen retaining angle pairs, glass metadata and optional
  minimum/source, backup restore, and old settings compatibility.
- d6_d7_c14_test.dart: grouped glass/charged minimum/unspecified warning and export
  gating at 390px, supplier minimum save/source/remove using Arabic numerals,
  glass tab with two saved designs of different types, visible angle pairs,
  drawing undo/redo/arrows/Tab at 390px and 1440px, exact half-up area formatting,
  and actual Arabic PDF generation (rejects unspecified glass).
- windows_findings_ui_test.dart extends the existing durable production workflow
  to verify integrated glass tab and saw settings summary; designer save flow
  checks persisted glass metadata. production_screens_test.dart expected diagram
  label updated to include unknown angles, preserving physical-position checks.
- Generated build/test-output/glass_order.pdf; rendered with PyMuPDF and inspected
  the one-page PNG: Arabic readable, embedded regular/bold fonts confirmed, no
  clipping/overlap, width and height distinct. Generated artifacts stay ignored.

### Limits / review
- No fresh Windows process, real phone, printer or actual supplier delivery was
  tested in this increment. Widget layouts and generated PDF are not native proof.
- No engine source was changed by Codex. Existing Claude D6/D7 engine edits were
  present before this task and left intact. No commit or push.
- Next: Claude review the app integration and repeat Windows saved glass types,
  combined glass orders, PDF save/print, divider selection/shortcuts and restore.

### Final checks
- dart format lib test: 46 files, 0 changes on the final run.
- flutter analyze --no-pub: No issues found (4.5s).
- flutter test --no-pub --concurrency=2: 84 passed (full app suite).
- Engine dart test: 204 passed; source untouched by Codex.
- git diff --check: passed; existing LF/CRLF advisories only.
- Initial focused checks exposed desktop Tab ordering and an overly large test
  assumption for subset-font PDF size. Ordered traversal fixed the former; the
  PDF test now verifies embedded FontFile2 instead of arbitrary font byte size.
  The old diagram test expectation was updated for the added angle text.

## Freebuff — review of D6/D7/C14

Review only plus the two UI fixes below; no commit or push. The owner's
`Documents\pvc_diamond.sqlite` was not opened; tests used in-memory/temp SQLite.

### Engine diff since f211f85 (all authored by Claude, per the handoff above)
- `packages/pvc_engine/lib/pvc_engine.dart`: +1 line, exports `src/glass.dart`.
- `packages/pvc_engine/lib/src/cutting.dart` (+109/-1): optional
  `startAngleDegrees`/`endAngleDegrees` on `CutRequest`/`CutPlacement` (null =
  unknown, never 90), `AngleSetting`, `angleSettingsFor`, `_groupByAngle`,
  `BarPlan.angleSettings`, `CuttingPlan.angleSettings`, angles filled by
  `cutRequestsFor` (steel stays null).
- `packages/pvc_engine/test/cutting_test.dart` (+122): angle grouping, exact
  45/90 vs 90/45 pairs, unknowns separate, validation, unchanged remainders.
- New `packages/pvc_engine/lib/src/glass.dart` and `test/glass_test.dart`
  (untracked): `GlassRequest`, `glassRequestsFor`, `glassOrder`, groups by
  spec, merged sizes largest first, width × height never swapped, integer mm²,
  optional supplier minimum. No other engine change. This review changed no
  engine source.

### App batch inspected (Codex)
- `production_repository.dart` (`planJson`/`plansFromJson`) writes/reads the
  angle pair only when non-null, accepts legacy plans without both fields and
  rejects non-integer or out-of-1..180 values.
- `production_page.dart` builds glass only through
  `glassOrder([...glassRequestsFor(...)])` with each design's stored spec and
  the optional workshop minimum; shows `angleSettings`, per-piece angles and
  «غير محدد».
- `designer_page.dart` history restores editor text without touching
  `_savedJson`; arrow keys move only the selected divider within min span and
  locks; key handling is attached to the drawing focus only.
- `workshop_settings.dart` + page: optional minimum with required source, no
  default; `d6_d7_c14_test.dart` covers 390 px layouts.

### Fixed by this review
- `apps/pvc_diamond/lib/features/production/glass_order_panel.dart:9` and
  `:76`: added `glassSize()` wrapping «العرض × الارتفاع» in an LTR isolate
  (U+2066/U+2069). In RTL text the two numbers were reordered exactly like the
  earlier cut-sheet PDF defect, so the listed size could read height × width.
- `glass_order_panel.dart:26` and `glass_order_pdf.dart:43`: state explicitly
  that m² areas are rounded to 3 decimals, half up, from integer mm².
- `apps/pvc_diamond/test/d6_d7_c14_test.dart:71`: asserts the isolate form and
  the rounding note; `:289` adds a 390 px test for saved/dirty status across
  Ctrl+Z / Ctrl+Y, arrow bounds (min 200 mm, total preserved) and Ctrl+Z while
  a text field has focus.

### Checks (literal)
- Engine `dart format lib test`: `Formatted 31 files (0 changed)`.
- Engine `dart analyze`: `No issues found!`
- Engine `dart test`: `All tests passed!` — 204 tests.
- Final `dart format --set-exit-if-changed` over both trees:
  `Formatted 77 files (0 changed)`, exit 0.
- App `flutter analyze --no-pub`: `No issues found! (ran in 5.1s)`
- App `flutter test --no-pub`: `All tests passed!` — 85 tests.
- `flutter build windows --release --no-pub`: `√ Built
  build\windows\x64\runner\Release\pvc_diamond.exe` (73.4s).

### Not verified
- No real Windows run, phone/tablet or printer; the build was compiled only.
- The RTL size fix is asserted structurally (isolate string and its presence),
  not by visual inspection of a rendered RTL screen.
- Glass type/minimum persistence and backup restore were exercised by existing
  automated SQLite tests, not by clicking restore in the app.
- No generated PDF was visually inspected in this review.
- No commit, push or owner-database migration.

## Claude review + Windows check of D6/D7/C14 (after Freebuff) — 2026-12-07
- Engine diff since f211f85 is only Claude's D6/D7. App 85 passed (re-run),
  release build ok.
- Windows: arrows move the selected mullion 10 mm per press; Ctrl+Z back to
  the saved state shows «محفوظ», Ctrl+Y redoes; glass type saved with the
  design; glass tab lists «444 × 1302» (width first, not flipped), m² to 3
  decimals, totals; new plans show 45° / 45° and «ضبط المنشار 1 مرة».
- Minor (open): an unstarted plan saved before angles existed shows
  «غير محدد / غير محدد» on every piece. Rebuild unstarted, unconfirmed plans
  that have no angles (resetUnstartedJob), or hide the label for them.
- Not checked: glass PDF print, phone.

## Freebuff — legacy angleless plans and glass PDF text test (2026-12-06)

- `data/production_repository.dart`: `planPredatesAngles(job)` (no cut carries
  either angle) and `rebuildUnstartedAnglelessJob(job, plans)`, which rewrites
  the stored payload from the current calculation only when the plan is
  unconfirmed and has no checks. `production_page.dart` calls it after
  `ensureJob`, so a plan saved before angles existed shows the real saw setup
  (e.g. 45° / 45°, one setting) instead of «غير محدد / غير محدد».
- Plans already started (any cut checked) or confirmed are never rewritten.
  For them `showAngles` hides the angle text in the cut list and bar diagram,
  so history does not claim unknown angles it never recorded.
- `documents/glass_order_pdf.dart`: the two separate size columns are now one
  «المقاس مم (العرض × الارتفاع)» column written width first and laid out LTR
  (`directionFor`), so RTL cannot swap 1002 × 1302. Strings and totals unchanged.
- New `test/pdf_text.dart` (test-only): reads dart_pdf output (plain objects,
  Flate content stream, Type0 ToUnicode CMaps), reverses the visual RTL runs and
  maps Arabic presentation forms back to letters, so extracted text can be
  asserted as typed.
- `test/d6_d7_c14_test.dart` now checks the extracted glass PDF: `1002×1302`
  present and `1302×1002` absent, `273×944`, specs `4-16-4`/`شفاف`/`ملون`,
  per-type and order totals `2.609`, `1.500`, `0.773`, `3.382`, `4.109`,
  `5 لوح`, joined Arabic words (العرض، الارتفاع، المقاسات، قائمة، شروط، المصنع),
  no U+FFFD and no «غير محدد». It also covers the rebuild (rebuilt when
  unstarted and angle-less; untouched when checked or confirmed) and
  `BarDiagram(showAngles: false)`.
- Checks (literal): app `dart format --set-exit-if-changed lib test` →
  `Formatted 47 files (0 changed)`, exit 0; `flutter analyze --no-pub` →
  `No issues found! (ran in 4.6s)`; `flutter test --no-pub` →
  `All tests passed!` — 86 tests. Engine untouched: `dart analyze` →
  `No issues found!`; `dart test` → `All tests passed!` — 204 tests.
  `git diff --check` exit 0 (LF/CRLF advisories only).
- Not verified: the new glass PDF was not rendered or viewed; no real Windows
  run, phone or printer; the owner's database was not opened. No commit or push.

## Claude review + Windows check of Freebuff's follow-up — 2026-12-07
- Code: rebuild is guarded (unconfirmed, no ticks, no angles; re-checked in
  the transaction). App analyze clean, 86 passed (re-run), release build ok.
- Windows: «طلبية ب» old unstarted plan now shows 45° / 45° (rebuilt);
  glass PDF preview: Arabic intact, single size column «444 × 1302» (width
  first), areas and totals correct. Batch D6/D7/C14 closed.
- Cosmetic only: PDF writes «م2» (no superscript). Print to paper not tested.

## Freebuff — C4/C15/C13 (2026-12-06)

### Implemented
- **C4 quick grid** (`design_state.dart`, `designer_page.dart`): the «التقسيم»
  panel now has «شبكة سريعة» — column count and row count fields plus one
  «تقسيم» button. `equalSplit(total, count)` returns `total ~/ count` for every
  part except the last, which takes the mm remainder, so the parts always sum
  to the outer size. Limits are the editor's existing ones: 1–6 columns,
  1–4 rows, and no part below `minSpanMm` (200 mm); anything else is refused
  with an Arabic message naming the reason. Openings are kept by position where
  the old grid had that cell and default to `hingedRight` for new cells. One
  `_edit` = one history step, so one Ctrl+Z restores the previous split.
- **C15 mirror** (`design_state.dart`, `designer_page.dart`): «عكس يمين/يسار»
  mirrors the resolved layout — `columnWidths`/`rowHeights` reversed and
  `mirrorLayout` swaps `hingedRight`↔`hingedLeft` per cell; `fixed` and `tilt`
  are untouched. The editor rebuilds its columns from resolved mm values and
  keeps each column's/row's `entered` and `locked` flags, so no value is lost
  and the mirror does not depend on stale controller text. Mirroring twice
  reproduces the original `gridDesignToJson` output exactly (tested), and the
  calculation is unchanged: `pieces` and `glass` JSON before/after are equal
  (tested). One `_edit` = one history step.
- **C13 templates** (`template_repository.dart`, `templates_page.dart`,
  `designer_page.dart`, `database.dart`, `backup_service.dart`): new drift
  table `layout_templates` (id, name, layoutJson, createdAt, updatedAt).
  «احفظ كقالب» in the split panel asks for a name and stores the split only:
  column/row proportions, openings and the size it was saved at — no customer,
  no quantity, no system, no formulas.
  The templates page (app bar icon and phone menu) lists them with
  «تطبيق على تصميم جديد», «تغيير الاسم» and «حذف» (with confirmation).
  Applying asks for width/height and re-splits by the original proportions with
  `layoutAt`: each part is `total * part / source` rounded, the last part takes
  the rest, so the sums equal the new size exactly; a part below 200 mm is
  refused in Arabic. Applying happens on the system active at that moment; if
  the template contains an opening that system does not support, the apply is
  refused with a message naming the opening and the system, and nothing is
  substituted.
- **Migration**: `schemaVersion` 3 → 4, `onUpgrade` creates `layout_templates`
  for `from < 4` (and `onCreate` creates it with the rest). `database.g.dart`
  was regenerated with `dart run build_runner build`.
- **Backup**: `backupFormatVersion` 3 → 4, the file now carries `templates`.
  Restore validates every template row through `DesignTemplate.fromJson`
  before touching the database and replaces templates in the same transaction.
  Files of version 1, 2 and 3 still restore (the decoder now accepts the whole
  1..4 range); a version < 4 file leaves the stored templates alone instead of
  deleting them. The restore confirmation and the backup description in
  «المحفوظات» now mention the templates.

### Design decisions taken (simplest option chosen)
- Quick grid and mirror are inline buttons in the existing «التقسيم» panel, not
  dialogs; both start from the current outer width/height.
- Mirror uses the resolved layout (real mm) instead of reversing the text
  controllers, because the last column/row is an automatic remainder whose
  controller text is stale.
- Template proportions are stored as the saved integer mm (not fractions), so a
  template round-trips without floating point and the JSON stays readable.
- The template name is stored both in its column and inside `layoutJson`;
  `rename` rewrites both, and backup restore rejects rows where they differ.
- A template fit that would produce a span under 200 mm is rejected rather than
  scaled; applying a template always creates a new unsaved design.

### Files
- `apps/pvc_diamond/lib/data/database.dart`, `database.g.dart`
- `apps/pvc_diamond/lib/data/template_repository.dart` (new)
- `apps/pvc_diamond/lib/data/backup_service.dart`
- `apps/pvc_diamond/lib/features/designer/design_state.dart`
- `apps/pvc_diamond/lib/features/designer/designer_page.dart`
- `apps/pvc_diamond/lib/features/designer/templates_page.dart` (new)
- `apps/pvc_diamond/lib/features/library/saved_designs_page.dart`
- `apps/pvc_diamond/test/c4_c15_c13_test.dart` (new)
- `packages/pvc_engine` unchanged in this batch.

### Tests added (`test/c4_c15_c13_test.dart`)
- `equalSplit` remainder and lower bound.
- Mirror: hands swapped, `fixed`/`tilt` kept, JSON identical after two mirrors,
  and cut/glass JSON unchanged.
- Template: JSON round-trip, proportions at 1000×1200 / 1001×1201 / 2400×3000
  with exact sums, and rejection below 200 mm.
- Migration 3 → 4 on a file database with a saved design, catalogue and stock:
  all unchanged, templates usable afterwards.
- Backup v4 contains templates and restores them; a version 3 file still
  restores designs and leaves templates untouched.
- 390 px widget tests: quick grid + Ctrl+Z (one step, saved status returns),
  mirror twice returning «محفوظ», mirror + Ctrl+Z; save-template dialog and the
  templates list; templates page apply dialog returning a new size; a template
  with tilt refused on a no-tilt system with the reason and nothing applied.

### Checks (literal)
- `dart format --set-exit-if-changed lib test` → `Formatted 50 files (0 changed)`, exit 0.
- `flutter analyze --no-pub` → `No issues found! (ran in 5.3s)`.
- `flutter test --no-pub` → `All tests passed!` — 97 tests.
- `flutter build windows --release --no-pub` → `√ Built
  build\windows\x64\runner\Release\pvc_diamond.exe` (59.8s).

### Not verified
- No real Windows run, phone/tablet or printer; no visual inspection of the new
  panel, the mirror button or the templates page beyond the 390 px widget tests.
- The migration was exercised on temporary SQLite files, not on the owner's
  database (`Documents\pvc_diamond.sqlite`, never opened).
- Backup round-trip is automated only; no restore was clicked in the app.
- No commit or push.

## Claude review of Freebuff C4/C15/C13 — 2026-12-07
- Code: schema 3→4 only adds `layout_templates` (m.createTable); backup v4
  adds templates, v1–3 still restore. Analyze clean, app 97 passed (re-run),
  release build ok.
- Windows, owner DB (copied first): migration ran, user_version 4,
  layout_templates present; 3 designs, 3 offcuts, 2 cut jobs untouched.
  Designer shows «شبكة سريعة», «عكس يمين/يسار», «احفظ كقالب» and a
  templates icon.
- NOT clicked through on Windows (other apps kept stealing window focus from
  the automation): quick grid, mirror, save/apply template. Covered by the
  11 automated tests only; owner to try by hand.
- Addendum (Claude, Windows, after commit 74266b8): quick grid 3×2 on 1000 mm
  → 333/333/334 and 750/750; one Ctrl+Z reverts it; mirror → 334/333/333 with
  handles flipped; template «T 3x2» saved and applied at 2000 mm →
  668/666/666. All pass. Cosmetic: template subtitle reads
  «عمود · 2 صفوف · 1000 × 1500 مم 3» (the leading column count is displaced
  by bidi; isolate the numbers). Test template «T 3x2» left in the owner DB.

## Claude — E1 pricing + E9 Arabic amount in words (engine) — 2026-12-07

Owner decisions (docs/release-plan.md): market Syria; currencies new Syrian
pound + US dollar; no tax for now (optional, off); all three pricing methods.

### `pricing.dart` (exported)
- `Currency.syp` (whole liras) / `Currency.usd` (cents). `Money(currency, minor)`
  integer only; `+ - *`, `percent(basisPoints)`; mixing currencies throws.
- `ExchangeRate(sypPerUsdMilli:)` = liras per dollar ×1000, entered by the
  workshop; `convert(money, to)`. All rounding is half away from zero to the
  smallest unit.
- Methods: `AreaPricing(pricePerSquareMetre, minimumAreaMm2?)`,
  `CostPlusPricing(overheadBp, profitBp)` (profit on cost+overhead),
  `FixedPricing(unitPrice)`.
- `buildQuote(currency:, items:, extras:, discount:, taxBp:,
  roundTotalToMinor:, rate:)` → `Quote` with lines, subtotal, discount, tax,
  roundingAdjustment, total, and owner-only totalCost / profit / belowCost
  (null unless every line has a cost). `quote.rate` is the rate actually
  used (null if no conversion) — store it with the quote.
- `PricingException.messageAr` for user-facing refusals (missing rate, area,
  cost; discount above subtotal; no lines).
- No prices, rates, margins or tax defaults exist in the engine.

### `tafqeet.dart` (exported)
- `amountInArabicWords(Money)` → «فقط ألف ومئتان وخمسون ليرة سورية لا غير»;
  dollars with cents; `numberToArabicWords(n, feminine:)` up to 10¹²−1.

### Checks
- Engine: analyze clean, 220 passed (+16). App not touched.

### For the app (Freebuff/Codex)
- Persist a quote as a snapshot (inputs + rate + result), never recompute an
  issued quote from today's prices. Profit/cost visible to the owner only.


## Codex — pricing UI, quote PDF, brand, autosave
2026-12-07. App integration only; engine/Claude documents/brand originals unchanged.

### Implemented
- Pricing settings under Workshop settings: SYP (whole new liras) / USD (cents),
  separate price/cost currencies, user-entered SYP-per-USD rate to three decimals,
  visible persisted rate-modification date, area/cost-plus/fixed method, optional
  area minimum, overhead/profit, optional tax off initially, explicit total step
  or blank/no rounding, validity days, and workshop name/address/phone.
  Prices/rates/percentages/validity start empty; no financial presets were added.
- Saved-design production page gains السعر. Current batch prices ONE saved design
  with its existing quantity plus arbitrary services; customer and quote number
  are text inputs. The saved design is loaded from SQLite, not unsaved canvas
  edits. Costs are manual. All price calculations call engine buildQuote through
  QuoteInput.calculate; PricingException.messageAr is shown verbatim.
- Owner cost/profit and below-cost warnings are inside the collapsed لصاحب الورشة
  section. This is UI separation, not a user/permission system. Money formatting
  is integer-based: grouped whole SYP and two USD decimals.
- Issuing creates an immutable input+design+result snapshot. Stored results are
  decoded/checked for invariants, never repriced on read/PDF from today's settings.
  Selecting تحرير كنسخة جديدة loads its original inputs; issuing inserts v2/v3,
  preserving old versions. UUID v4 uses Random.secure (no added package).
  Each quote row has createdAt/updatedAt/deletedAt and a unique root/version pair;
  soft deletion is supported by the repository. Versions include deleted rows
  when assigning the next version number.
- Drift SavedQuotes table, explicit schema 4->5 create-table migration, regenerated
  database.g.dart. Existing designs/catalogue/stock/templates are retained.
- Backup format 5 includes quotes (including soft-deleted versions), pricing
  settings and draft. Restores versions 1..4 remain supported; older backups
  without quotes leave current quotes intact, consistent with existing template
  preservation. Restore validates all new data before the safety backup and DB
  replacement transaction. Library messages now include quote replacement.
- Quote PDF: workshop/customer/number/version/date/expiry, saved window drawing,
  width-first LTR dimensions, quantity, unit/line prices, services, discount, tax
  when enabled, rounding adjustment when requested, total, engine tafqeet and the
  actually-used exchange rate. No owner cost/profit fields are rendered in print.
  IBM Plex Arabic is embedded; supplied mono SVG header and neutral window
  drawing with violet divider follow the print brand. Existing cut-sheet drawing
  defaults stay unchanged; its renderer is reused with optional monochrome mode.
- Copied brand app_icon.ico to Windows runner; supplied 48/72/96/144/192 assets to
  Android mipmaps. App bar uses the supplied PNG logo on a light container.
  Brand source files were not modified. pubspec adds assets/brand only; NO new
  package/dependency was added.
- Autosave: separate draft in workshop_records after 650ms debounce, also flushed
  on app inactive, with serialized writes. Keeps raw editor input/flags/units,
  glass specification, full system and saved-design baseline. Startup offers
  استرجاع / تجاهل; recovering never updates the saved design. Manual Save writes
  the design and clears/rechecks the draft. Unknown/deleted design IDs recover as
  an unsaved design. Draft parser checks grid limits, types and opening indexes.
- Template subtitle uses LTR isolates for each numeric count and width-first
  dimension run, with RTL paragraph order.

### Changed paths (under apps/pvc_diamond)
- data/: database.dart/.g.dart, production_repository.dart, backup_service.dart;
  new pricing_models.dart, quote_repository.dart, draft_repository.dart and
  draft_validation.dart.
- features/pricing/: new pricing_fields.dart, pricing_settings_page.dart,
  quote_page.dart. production/{production_page,workshop_settings_page}.dart;
  designer/{designer_page,templates_page}.dart; library/saved_designs_page.dart.
- documents/: new quote_pdf.dart; cut_sheet_pdf.dart exposes shared drawing.
- assets/brand/, pubspec.yaml, windows/runner/resources/app_icon.ico,
  android/app/src/main/res/mipmap-*/ic_launcher.png.
- test/pricing_autosave_test.dart (new); c4_c15_c13_test.dart and
  production_persistence_test.dart updated to simulate historical schemas by
  dropping the newly introduced table before setting historical user_version,
  and to expect backup format 5 / isolated template count text.

### Tests and actual evidence
- Three methods vs core results, missing-rate core error, integer parsing and
  grouped currency display; no numeric financial defaults.
- Immutable v1 after exchange settings change; v2 UUID/root/version, soft delete,
  v5 backup roundtrip and restoration of v1/v2/v3/v4 fixtures, corrupt quote
  rejection without replacement.
- Temporary on-disk v4->v5 migration with existing design, catalogue, offcut,
  settings and template, all retained and quotes usable afterwards.
- 390px settings and quote forms, optional tax, persisted rate date, owner fold /
  below-cost warning, template direction isolates, supplied icon byte equality.
- Draft test uses a temporary SQLite FILE: edit a saved design, debounce, destroy
  widget state, CLOSE and REOPEN the database, recover draft, verify saved width
  is still original, then reject the draft on another startup. No owner DB used.
- Actual quote PDF generated in build/test-output/quote.pdf; extracted text checks
  amounts/tafqeet/rate/expiry/width-first size and absence of owner labels.
  Rendered with PyMuPDF and visually inspected: one page, readable Arabic, mono
  logo, neutral saved drawing, no clipping or overlaps, no owner information.

### Deliberate simple choices / limits
- Default currency starts SYP and default method area; these are choices, never
  prices. Blank total step means no rounding. Quote numbers are manually entered.
- No multi-design commercial quote editor in this batch; one saved window design
  plus services per quote. Existing combined manufacturing/glass stays intact.
- No real Windows application run, owner DB migration, printer, Android build,
  physical phone, live supplier/customer send, or real power-cut test performed.
  Windows BUILD success, when recorded below, is not device/runtime verification.
- Draft debounce leaves a short pre-write interval; lifecycle flush helps normal
  app switches but is not a guarantee against arbitrary OS/power failure.
- New schema/backup versions cannot be opened by older app versions. Older backup
  INPUT formats remain readable by this app. No encryption/sync/auth was added.
- No commit, push, package additions, owner DB access, or engine source changes.

### Final required checks (literal outputs)
All commands used C:\src\flutter\bin\dart.bat / flutter.bat, not the other Dart
on PATH. Run from apps/pvc_diamond except the final engine command.
- `dart format --set-exit-if-changed lib test`:
  `Formatted 59 files (0 changed) in 0.39 seconds.` — exit 0.
- `flutter analyze --no-pub`:
  `No issues found! (ran in 5.9s)` — exit 0.
- `flutter test --no-pub`:
  `00:33 +106: All tests passed!` — `TEST_EXIT=0`.
- `flutter build windows --release --no-pub`:
  `Building Windows application...                                    63.6s`
  `√ Built build\windows\x64\runner\Release\pvc_diamond.exe`
  `BUILD_EXIT=0`. The executable was built, NOT launched.
- In packages/pvc_engine, `dart test`:
  `00:01 +220: All tests passed!` — exit 0. Engine unchanged.
- `git diff --check`: exit 0 (generated-file LF/CRLF advisory only).
- Initial test iterations found fixture/scroll/extraction issues, not financial
  defaults: a missing test variable, raw shaped Arabic extraction needing the
  existing normalizer, late-built form controls needing centered scroll/unfocus,
  and checking a collapsed-owner assertion after intentionally expanding it.
  Those tests were corrected and the entire 106-test suite re-run successfully.

## Claude review + Windows check of Codex pricing/quote/brand/autosave — 2026-12-07
- Code: schema 4→5 only adds `saved_quotes`; quotes are immutable snapshots
  with UUID, version, soft delete. Analyze clean, app 106 passed (re-run),
  release build ok. Engine untouched.
- Windows, owner DB (copied first): migrated to user_version 5, saved_quotes
  present; 3 designs, 3 offcuts, 2 cut jobs, 1 template untouched. New logo in
  the app bar and window icon.
- Price tab on «طلبية ب»: 15000 SYP/m² × 2.7 m² = 40,500; issuing is refused
  until workshop data, customer and number are filled; quote row v1 stored;
  PDF shows logo, workshop, number/version, date + validity, drawing, totals
  and «فقط أربعون ألفاً وخمسمئة ليرة سورية لا غير».

### Findings for Codex
1. PDF drops the space after «ر»: «عرض سعررقم», «سعرالوحدة» (also
   «بالمترالمربع» in the glass PDF). Likely the Arabic shaper collapsing a
   space after a non-joining letter; fix in the shared PDF text helper and add
   an extraction/layout test.
2. Quote PDF repeats «العدد: 1» on two lines; keep one.
3. Size line prints «1800 × 1500» then «مم» on the right; unit should follow
   the numbers in reading order («1800 × 1500 مم» read RTL = numbers then مم
   to their left), as in the glass PDF header.
4. Validation message «أدخل رقم العرض واسم الزبون وبيانات الورشة» appears as
   small text above «حساب السعر», far from the empty fields: mark the fields
   and scroll to the first one.
5. Price tab is one long form; workshop name/address/phone belong in workshop
   settings (entered once), not at the top of every quote. To be reworked with
   the new visual identity.
- Not exercised on Windows: USD/exchange rate, cost-plus, discount, v2 of a
  quote, autosave recovery, backup v5 restore, Android icons.

## Claude — stock ledger engine (CLAUDE-009, roadmap F5/F6) — 2026-12-11

Task: docs/tasks/CLAUDE-009.md. Scope: packages/pvc_engine only. New
`lib/src/stock.dart` (exported), `test/stock_test.dart`. Branch
`claude/inventory-engine`; app and database untouched.

### What it provides
- `StockUnit` on `UsageUnit`: exact integer base units (m→mm, m²→mm²,
  piece→1, kg→g, l→ml), `toUsage(base)` as an exact Rational.
- `StockKey(materialCode, colour)`; `StockMovement` (receipt, consumption,
  adjustment, reversal) with sign rules and strict JSON.
- `StockLedger`: append-only; refuses duplicate ids, a unit change for an
  item, reversing a missing/reversal/already-reversed movement or a partial
  reversal. `balances()`, `quantityOf`, `historyOf` (#91), `stocktake(...)`
  returns the adjustment to a counted value (null when equal) (#91).
- `receiptFromPurchase` (#88): purchase units through `UnitConversion`;
  refuses a conversion that does not give whole base units (never rounds).
- `consumptionFromPlans` (#92): new bars per material/colour become one
  consumption each (bars × bar length, mm); used offcut IDs and newly kept
  offcuts are returned for the app's offcut store (not double-counted).
  Refuses plans with unplaced pieces. Reversal covers amendment (#87).
- `stockAlerts` (#90/#91): negative balance (missing receipt?), below
  minimum, short for given requirements; purchase suggestion rounded up via
  `UnitConversion`, otherwise the base-unit deficit with «لا تحويل معروف».

### Not included (deliberate)
- No stock value/costing (prices stay in pricing/app), no reservations
  model (requirements are passed in), no dates (app stores timestamps),
  no seeded minimums or pack sizes.

### For Codex (app)
- Persist movements as rows (JSON above); rebuild `StockLedger` on load;
  never store balances as the source of truth.
- On «تأكيد القص»: append `consumptionFromPlans(...).movements`, remove
  `usedOffcutIds` from the offcut store, add `keptOffcuts`. Amendment =
  `ledger.reversalOf(id, newId:)`.
- Purchase invoice screen → `receiptFromPurchase`; show `StockException
  .messageAr` as-is.

### Checks (Linux, Dart 3.12.2 SDK — same version as the bundled one)
- `dart format --set-exit-if-changed lib test`: 0 changed.
- `dart analyze`: No issues found!
- `dart test`: +237 All tests passed (17 new).
- Not run: flutter analyze/test (no Flutter here; app files unchanged).

## Claude — hinged doors engine (CLAUDE-010, roadmap C9) — 2026-12-11

Task: docs/tasks/CLAUDE-010.md. Branch `claude/sliding-doors` (from main;
independent of `claude/inventory-engine`). New `lib/src/door.dart`
(exported), `test/door_test.dart` (12 tests). App/database untouched.

### Contract
- `DoorSystemDefinition(reference, leafRules: [DoorLeafRule(1|2, total
  width deduction)], bottomRules: [DoorBottomRule(bottom: frame|threshold|
  none, leafBottomDeduction, frameVerticalDeduction, bottomJointAngle (45
  for frame, 90 otherwise), thresholdEndDeduction (threshold only))],
  leafTopDeduction, frameCornerAngle, leafCornerAngle (45 only),
  weldAllowancePerWeldedEnd, widthRounding, leafTransomEndDeduction?,
  fillEdgeDeduction?, fillTransomDeduction?)`.
- `DoorDesign(widthMm, heightMm, leafCount, bottom, use, hinge, quantity,
  system, upperFill, transomFromLeafBottomMm?, lowerFill?)` →
  `calculateDoor` → `DoorCalculation(leafWidthMm, leafHeightMm,
  widthRounded, pieces, thresholdPieces, glass, panels, notCalculated)`.
- Pieces reuse `CutPiece` (frame/sash/mullion roles — no change to the
  shared `PieceRole` enum). Weld is added only to 45° ends; threshold and
  leaf transom are 90° butt cuts with no weld. Threshold is a separate list
  because it is a different profile.
- Leaf width = (W − deduction) ÷ leaves; height = H − top − bottom(type).
  Fills: width = leaf − 2×edge; with a transom (centre line from leaf
  bottom), lower = t − edge − atTransom, upper = leafH − t − edge − atTransom.

### Not included / needs the owner
- No door system data exists anywhere (PDF has none): need a door catalogue
  or 2–3 doors cut by the workshop (outer size → leaf, threshold, transom,
  glass/panel sizes). Hardware kits by `DoorUse`, steel and gaskets are not
  calculated. Sliding 3/4 sashes still need a second Perge example.

### Checks (Linux, Dart 3.12.2)
- Format clean; `dart analyze`: No issues found!; `dart test`: all passed
  (220 on main + 12 new). Flutter not run (no app change).

## Claude — customers, orders, one quote per order (CLAUDE-011) — 2026-12-11

Owner: Claude works on the app while Codex is away; **Codex: please test on
Windows and review before merging to main.** Branch `claude/app-work`
(also contains CLAUDE-009 stock and CLAUDE-010 doors).

### What changed (app)
- `database.dart` schema 6: `customers`, `orders` (stage in
  `orderStages`: quote/approved/production/installed/closed), `order_items`
  (orderId → cascade, designId → saved_designs, position, location; unique
  order+design), `order_quotes` (immutable, soft delete). Migration 5→6
  creates the four tables only.
- `order_repository.dart`: customers CRUD + search; orders CRUD + search +
  item count; add designs, location, move, remove; deletion guards (customer
  with orders, order with issued quote, design used in an order — the
  library now explains this instead of failing); backup export/strict parse.
- `pricing_models.dart`: `priceItems(fields, items, extras)` is now the
  single pricing path; `QuoteInput.calculate` delegates to it unchanged
  (all existing quote tests pass).
- `order_quote_repository.dart` + `documents/order_quote_pdf.dart`: one
  quote for the whole order, per-item fixed price / cost, frozen design
  snapshots, versions; PDF has a drawing + size + qty + price per item,
  services, totals, tafqeet, no cost/profit.
- Screens `features/orders/`: الطلبيات (search, new order with new/existing
  customer), الزبائن, the order page (customer card, stage, items with
  location and order, add saved designs, «عرض سعر للطلبية كاملة»,
  «المواد والقص للطلبية كاملة» → `ProductionPage(initialSelection:)`).
  Entry: designer app bar (wide) / «المزيد» menu (phone).
- `PricingEditor(perItemPrices:)` hides the single price/cost fields.
- Backup format 6 adds `orders` and `orderQuotes`; v1–v5 files restore only
  when no orders exist (their design ids may not match), with an Arabic
  refusal. Restore clears order quotes/orders before replacing designs.

### Checks (Linux, Flutter 3.44.8 / Dart 3.12.2)
- `dart format --set-exit-if-changed lib test`: 0 changed.
- `flutter analyze --no-pub`: No issues found!
- `flutter test --no-pub`: +114 All tests passed (7 new: orders_test 5,
  orders_ui_test 2). Two existing tests now expect `backupFormatVersion`
  / `db.schemaVersion` instead of the literal 5.
- Engine `dart test`: +249 passed.
- NOT done: Windows build/run, owner DB migration, printer, Android.

### For Codex (Windows review)
1. Copy the owner DB, run the app: migration to user_version 6; designs,
   catalogue, offcuts, quotes intact.
2. Orders flow: new customer + order, add 2–3 saved designs, location,
   stage, order quote PDF (check Arabic shaping per item), production for
   the whole order (all designs pre-selected), backup + restore.
3. Phone width: orders reachable from «المزيد».

## Claude — order money and stock (AGENT-012) — 2026-12-11

Branch `agent/finance-stock` from `claude/app-work` (pushed, **not merged**;
waiting for review). Two commits: part A `366d2cf` (order money), part B
`11912fb` (stock). No new package.

### Schema and backup
- Schema **7** (one step 6→7 that only ADDS tables). Part B is folded into
  7 because part A is not merged yet.
  - Part A (drift tables): `order_agreed_totals`, `order_receipts`
    (receipts and reversals; only the cheque status fields are ever
    updated), `order_expenses`.
  - Part B (raw SQL, like the production tables): `purchase_invoices`,
    `stock_movements` (engine `StockMovement` as JSON, `seq` order, date),
    `stock_minimums` (the only mutable stock rows: an owner setting).
- Backup format **7** adds `finance` and `stock`, both parsed strictly
  before anything is written (exact keys, ids, references, converted
  amounts recomputed from the stored rate, one reversal per row, returned
  cheque must be reversed, ledger rebuilt through `StockLedger`, each cut
  job's net consumption = its plans when confirmed, 0 otherwise or for jobs
  confirmed before the ledger existed). Files of versions 1–6 are refused
  with an Arabic message when money or stock rows exist.

### Files
- Data: `finance_repository.dart`, `stock_repository.dart` (new);
  `database.dart`, `backup_service.dart`, `production_repository.dart`
  (`confirm` appends `consumptionFromPlans` in the same transaction; new
  `unconfirm`), `order_repository.dart` (an order with money rows cannot be
  deleted), `order_quote_repository.dart` (a quote in another currency is
  refused once receipts/expenses exist).
- Documents: `documents/finance_pdf.dart` (receipt voucher, statement).
- Screens: `features/finance/` (order page «الدفعات» section, dialogs,
  الديون، كشف الحساب، الشيكات، الخزنة), `features/stock/stock_pages.dart`
  (المخزن، صفحة المادة، فاتورة شراء، جرد، الحد الأدنى). Entry: the new menu
  (wallet icon) on «الطلبيات»; «كشف حساب الزبون» on the order page;
  «إلغاء تأكيد القص (تعديل)» on the cut tab after confirmation.
- Tests: `finance_test.dart` (8), `finance_ui_test.dart` (3),
  `stock_test.dart` (7), `stock_ui_test.dart` (1); `orders_test.dart` now
  expects `backupFormatVersion` / `db.schemaVersion`; the cut confirmation
  UI test also checks the ledger deduction and the undo.

### Decisions (and why)
- The order currency is the agreed total's currency. Receipts and expenses
  need an agreed total first; a USD receipt on a SYP order (or the
  reverse) needs the day's rate, and the converted amount is stored with
  it and never recomputed. A later quote or manual total in another
  currency is refused once rows exist, so stored conversions stay valid.
- Agreed total = latest issued (not deleted) order quote; manual total only
  when there is no quote (latest manual row wins, history kept).
- Profit = quote total − tax − item costs (engine `Quote.profit`) −
  expenses; shown as unknown when the quote has no costs.
- «للمالك فقط» is a separate collapsible section on the order page. There
  are no user roles yet (out of scope), so anyone holding the device can
  open it; no customer document or share text contains cost, expenses or
  profit (tested on the PDF text).
- Cashbox: cash and transfer receipts on their date; cheques only on the
  day they are marked «صُرف»; reversals leave the cashbox only when the
  original entered it; every expense is assumed paid from the cashbox.
  One block per currency, never added together; days are local.
- Share: `printing`'s `Printing.sharePdf` (already a dependency) instead
  of adding `share_plus`. On Android/iOS this opens the system share sheet
  (the owner picks WhatsApp). On **Windows it only saves the PDF and opens
  it**, so the short balance text is also copied to the clipboard.
- Cut deduction uses only new bars (`consumptionFromPlans`); offcuts stay
  in their own store. Confirming twice returns early, so nothing is
  deducted twice. «إلغاء تأكيد القص» appends exact reversals, returns used
  offcuts, removes produced offcuts and clears the marks so the plan can be
  rebuilt; it is refused when another plan already uses a produced offcut.
- Purchase lines are entered in purchase units (عمود، علبة، لوح) through
  `receiptFromPurchase`; a material without a conversion is refused with
  «لا يوجد تحويل وحدات للمادة … أضفه في إعدادات الورشة».

### Limits
- Material codes are typed (no picker from the catalogue yet).
- No user roles; no edit of a purchase invoice (a mistake is fixed with a
  stocktake adjustment for now, not with an invoice reversal screen).
- Cheque «صُرف» date is the day it is marked, not a typed date.
- Statement and receipt PDFs were checked as extracted text only, not
  visually or on a printer.

### Checks (Linux, Flutter 3.44.8 / Dart 3.12.2) — literal last lines
- `dart format --set-exit-if-changed lib test`:
  `Formatted 79 files (0 changed) in 0.65 seconds.`
- `flutter analyze --no-pub`: `No issues found! (ran in 1.2s)`
- `flutter test --no-pub`: `00:43 +133: All tests passed!`
  (114 before this branch; part A alone: `00:43 +125: All tests passed!`)
- Engine `dart test` (packages/pvc_engine, untouched):
  `00:01 +249: All tests passed!`
- Upgrade trial on a **file database made by the previous code** (schema 6,
  built at `9ff8b4c` with designs, a saved quote, a customer, an order with
  two designs and an order quote, settings, an offcut and a confirmed cut
  job), opened as a copy with this branch:
  ```
  user_version: 7
  section designs unchanged: true
  section catalogue unchanged: true
  section production unchanged: true
  section templates unchanged: true
  section quotes unchanged: true
  section orders unchanged: true
  section orderQuotes unchanged: true
  finance empty: true, stock empty: true
  agreed from old quote: 46500
  remaining after receipt: 36500
  legacy confirmed job re-confirmed, stock rows: 0
  F balance after 2 bars: 13000
  original file untouched size: 106496
  ```
  (temporary test files, not committed).

### NOT run
- **Windows**: no build, no run, and no trial on a copy of the owner's real
  database (this was done in a Linux cloud container without Windows or the
  owner's files). Android/iOS: not run. Printer: not used. The share sheet
  and the PDF preview were not opened on any device.

### For the reviewer / owner on Windows
1. Copy the owner database, run the app: it should open as schema 7 with
   designs, orders, quotes, offcuts and cut plans unchanged.
2. Order page: «قبض دفعة» in SYP and in USD (asks the rate), cheque with
   number/bank/due date, «سند القبض PDF» (Arabic shaping, amount in
   words), reversal with a reason (receipt crossed out, remaining back).
3. الديون → كشف الحساب → PDF and «مشاركة»: on Windows the PDF opens and the
   balance text is in the clipboard; check that this is acceptable.
4. الشيكات (صُرف / رُدّ) and الخزنة for today.
5. المخزن: فاتورة شراء (one material with a conversion, one without),
   confirm a cut for an order, check the bars are deducted once, then
   «إلغاء تأكيد القص» and check the balance returns; جرد and الحد الأدنى.
6. Backup then restore; and phone width (390 px) for these screens.

## Claude Code agent (thread) — release usability (AGENT-013) — 2026-12-11

Branch `agent/release-usability` from `claude/app-work` (pushed, **not
merged**; waiting for review). One commit per part:
1. `b218ad4` home screen and owner PIN
2. `995a9b8` site measurement sheet
3. `b35626b` saw mode
4. `beba057` daily automatic backup
(plus this handoff commit), then, on the owner's yes, a fifth commit that
adds the camera for measurement photos and a sixth that keeps the saw
screen on. `packages/pvc_engine` untouched. **Two new packages, both asked
for by the owner: `image_picker` and `wakelock_plus`** (see Camera and
Saw screen stays on below).

### Versions
- Schema **8** (one step 7→8 that only ADDS two raw-SQL tables):
  `device_settings` (key → JSON: owner PIN hash, measurement unit,
  automatic backup state; **never in a backup**) and `measurement_sheets`.
  Migration tested on a FILE database at version 7 (tables dropped,
  `user_version=7`, reopened → 8, data kept).
- Backup format **8** adds `measurements: {sheets, photos}`, parsed
  strictly (exact keys, customer/order/design/receipt references, photo
  names = SHA-256 of their bytes, ≤2 MB, ≤3 per line). Files of versions
  1–7 restore only when no measurement sheet exists (same rule as before).
  Part 4 does not change the format.

### Files
- Part 1: `lib/data/device_settings.dart` (DeviceSettings, a SHA-256 written
  here and checked against the FIPS test vectors, OwnerLock),
  `lib/data/home_alerts.dart`, `lib/features/home/home_page.dart`,
  `lib/features/owner/owner_pin.dart`, `lib/features/settings/settings_page.dart`,
  `lib/features/production/cut_jobs_page.dart`; PIN checks added in the
  catalogue, workshop settings, order money section, stocktake and backup
  restore; the designer gains an "add to this order" mode (order page
  «رسم بند جديد»); `main.dart` opens HomePage.
- Part 2: `lib/data/measurement_repository.dart`,
  `lib/documents/measurement_pdf.dart`,
  `lib/features/measurements/measurement_pages.dart`; `design_state.dart`
  (per-term `mm`/`cm`/`مم`/`سم` suffixes in the length expression),
  `workshop_settings.dart` + `workshop_settings_page.dart` (installation
  gap, 0–100 mm), `order_repository.dart` (a customer with sheets cannot be
  deleted; deleting an order unlinks its sheets), `backup_service.dart`,
  `finance_pdf.dart` (`workshopPdfHeader` made public), `database.dart`.
- Part 3: `lib/features/production/saw_mode_page.dart`; opened from
  «خطط القص» (tap a plan) and from the production cut tab («وضع المنشار»).
- Part 4: `lib/data/auto_backup.dart`,
  `lib/features/settings/backup_card.dart`; `backup_service.dart`
  (`create(background:)` encodes the JSON on another isolate),
  `storage.dart`, `main.dart`, `home_page.dart` (banner),
  `settings_page.dart`.
- Camera: `pubspec.yaml`/`pubspec.lock` (`image_picker` ^1.2.4 and its
  platform packages), Windows plugin registrant (regenerated by `flutter pub
  add`), `ios/Runner/Info.plist` (camera and photo library reasons, Arabic),
  `measurement_pages.dart` (`photoPicker`).
- Screen on: `pubspec.yaml`/`pubspec.lock` (`wakelock_plus` ^1.8.2; it
  also brings `package_info_plus`, `win32`, `dbus`), `saw_mode_page.dart`.
- Tests: `home_owner_test.dart` (8), `measurement_test.dart` (9),
  `saw_mode_test.dart` (4), `auto_backup_test.dart` (6),
  `photo_picker_test.dart` (3), new cases in
  `units_test.dart`; existing migration/backup tests now expect
  `db.schemaVersion` / `backupFormatVersion` instead of a literal 7.

### Decisions
- Home: three big buttons (طلبية جديدة، طلبياتي، الكتالوج), small links,
  and counts for cheques due within 7 days, stock below minimum and cut
  plans not confirmed.
- PIN: 4–8 digits, salted SHA-256 (20000 rounds) in `device_settings`;
  asked once per app session. A restored backup never brings a PIN; the
  only reset is a fresh install (by design). The cashbox screen is not
  behind the PIN.
- Measurement: a line is measured either as the frame or as the wall
  opening; an opening needs the installation gap (workshop default,
  editable per line) and the frame is opening − 2 × gap. The unit toggle
  (mm/cm) is remembered on the device; any term may carry its own unit
  (`120cm+35`). أولي is editable; نهائي is read-only and needs «نسخة جديدة»
  to change. «تحويل لطلبية» needs a final sheet that has no newer version;
  it creates the order (or uses the linked one), a design per line from the
  layout presets in the preferred system, and lists the lines it skipped
  (no template for the type, opening type unsupported by the system, size
  not buildable). A newer version converts only lines not converted yet.
- Deposit: entered on the sheet, recorded as an order receipt only on
  conversion. When the order has no agreed total yet it stays pending and
  «تسجيل العربون» retries (finance refuses a receipt without a total).
- Measurement PDF: sizes (measured and frame), type, quantity, notes; no
  price or money (tested on the PDF text).
- Saw mode: pieces in plan → bar → cut order; «قُصّت» and «تراجع عن آخر
  قطعة» write the existing cut marks, so it works offline and a restart
  resumes at the first piece not cut. A confirmed plan is read-only. No
  customer, price or money on screen (tested). Full screen hides the
  system bars where the platform allows it; on a phone on its side the
  piece panel scales down instead of overflowing.
- Daily backup: started after the first frame and never awaited by the
  UI. Due when there is no automatic backup yet, the last one is ≥24 h
  old, or the clock now reads earlier than the last one. Files
  `auto-<UTC>.json`; only these are pruned, the newest 14 kept; manual
  (`backup-…`) and `before-restore-…` files are never deleted. A failure is
  retried at every start, shown once as a home banner with its reason, and
  kept in «الإعدادات» until a backup succeeds.
- «مشاركة النسخة» shares the newest backup with `printing`'s
  `Printing.sharePdf` (the share AGENT-012 uses, so no `share_plus`). On a
  desktop (Windows) it opens the backups folder in Explorer with
  `Process.start` (dart:io) instead, because `printing` there only opens
  the file. Settings show the last backup, the last automatic backup and
  the folder path (selectable).

### Camera (owner approved the package)
- Why a package: Flutter has no camera or gallery access without a
  plugin; `image_picker` is the official flutter.dev plugin and covers
  Android, iOS and the Windows file dialog in one dependency.
- «إرفاق صورة» on a measurement line: where a camera exists (Android/iOS)
  it asks «التقاط صورة بالكاميرا» or «اختيار من المعرض»; on Windows it opens
  the file dialog straight away. Images are resized to at most 2000 px at
  quality 80 so they stay under the 2 MB limit (desktop files are not
  resized; a bigger file is refused with the usual message).
- A refused permission shows an Arabic reason under the line; cancelling
  attaches nothing. The typed-path dialog is removed.
- Android needs no manifest change (the plugin uses the system camera
  app). iOS gets `NSCameraUsageDescription` and
  `NSPhotoLibraryUsageDescription`.
- Not handled: Android killing the app while the camera is open
  (`retrieveLostData`); the photo is then lost and must be taken again.

### Saw screen stays on (owner's request)
- `wakelock_plus` (Android, iOS and Windows with no native setup) turns the
  screen-on lock on when «وضع المنشار» opens and off when it closes, so the
  worker's screen does not sleep between cuts and the rest of the app keeps
  the device's normal sleep. Injected as `keepScreenOn`; a platform error is
  ignored and the saw keeps working (tested both ways).
- On Android and iOS the lock only matters while the app is in front; it
  does not keep the phone on behind another app.

### Limits
- On Android, `printing` shares any file with the type `application/pdf`,
  so the receiving app may label the backup as a PDF; the bytes and the
  `.json` name are unchanged. Not tried on a device.
- Restoring a shared backup on another device needs the file to be put in
  its backups folder by hand (no import button).
- The automatic backup includes photos as base64, so it grows with them;
  14 copies are kept.
- `xdg-open`/`open` are used on Linux/macOS desktops (not targets).

### Engine needs
- None new. `experimentalAtlantik750` has no fixed opening, so «ثابت» lines
  are skipped on conversion with a clear reason.

### Checks (literal last lines)
```
$ dart format --set-exit-if-changed lib test
Formatted 96 files (0 changed) in 1.17 seconds.
$ flutter analyze --no-pub
No issues found! (ran in 1.6s)
$ flutter test --no-pub
01:26 +164: All tests passed!
$ (packages/pvc_engine) dart test
00:02 +249: All tests passed!
```
Flutter 3.44.8 / Dart 3.12.2, Linux container.

### NOT run
- **Windows**: no build or run, no trial on a copy of the owner's database,
  Explorer opening not seen.
- **Android/iOS**: not run; full screen, landscape, the share sheet and
  the screen staying on during saw mode not seen (the plugin was never run;
  tests replace it).
- **Camera**: the plugin was never run (tests replace it); no device opened
  the camera, the gallery or the Windows file dialog. **Printer**: not used;
  the measurement PDF was checked as text only.

### For the reviewer / owner
1. Open a copy of the owner database: it should become schema 8 with
   everything unchanged; «الإعدادات» → set a PIN, then check the guarded
   screens ask once.
2. القياسات: a sheet with a frame line and a wall-opening line in cm, a
   photo from the camera on the phone and from a file on Windows,
   نهائي, PDF, «تحويل لطلبية» with a deposit; check the skipped lines.
3. خطط القص → a plan → وضع المنشار on the phone, portrait and landscape;
   cut a few pieces, close the app, reopen.
4. Change the date forward a day, open the app, check a new `auto-` file
   and the settings card; «مشاركة النسخة» on the phone and on Windows.

## Claude Code agent (thread) — ship 1.0 (AGENT-014) — 2026-12-11

Branch `agent/ship-1.0` from `agent/release-usability` (1b67629), four
commits in order, pushed, **not merged**:

| Part | Commit | What |
|---|---|---|
| 1 | c2aea69 | Windows installer script, Android release signing, one version |
| 2 | 263dcf0 | «استيراد من Excel» (CSV) in the catalogue |
| 3 | 82f6f35 | Old/new Syrian pound helper and optional PDF line |
| 4 | ed148f2 | «?» help pages, first-run tour, empty states |

No keys, keystores or passwords were added. `packages/pvc_engine` is
untouched. No new packages (msix was allowed but not used, see below).

### Part 1 — installable builds
- **Inno Setup, not MSIX.** `installer/windows/pvc-diamond.iss`. An MSIX
  needs a trusted signing certificate; a self-signed one must be installed
  by hand on every workshop PC before the app installs, and none exists
  yet. Inno Setup needs no signature (Windows SmartScreen will warn once;
  `docs/install.md` says what to press). Per-user install (no admin),
  Start-menu shortcut, optional desktop icon, Arabic wizard text that says
  the data in Documents stays on uninstall; there is no `[UninstallDelete]`,
  so the database, backups and photos are never removed.
- **Android:** `android/app/build.gradle.kts` signs release builds from the
  git-ignored `android/key.properties` (template:
  `android/key.properties.example`); without it the release APK is signed
  with the debug key and Gradle prints a warning. App label «بي في سي
  دايموند». Window title and file description «PVC DIAMOND».
- **One version:** `pubspec.yaml` `version: 1.0.0+1` is the only source.
  The pubspec is bundled as an asset and read by `lib/app/app_version.dart`
  (no package_info_plus). Settings shows «الإصدار 1.0.0 (بناء 1)»; every
  backup carries `appVersion`. `analysis_options.yaml` excludes `build/**`
  (copied pubspecs made a warning).
- `scripts/build-release.ps1`: checks (engine + app format/analyze/tests),
  `flutter build windows --release` + ISCC, `flutter build apk --release`,
  files into git-ignored `dist/` named with version and build (and
  `-debug-signed` when no key), SHA-256 of each printed.
- `docs/install.md` (Arabic): install, data locations, backup before
  update, update, restore, developer notes.

### Part 2 — catalogue import from Excel
- Files: `lib/data/csv.dart` (own parser: BOM, quotes, `""`, commas and
  line breaks inside quotes, CRLF, `,`/`;`/tab detected from the header),
  `lib/data/catalogue_import.dart` (templates, plan, importer),
  `lib/features/catalogue/catalogue_import_page.dart`.
- Catalogue → «استيراد من Excel» asks for the owner PIN. «حفظ القالبين»
  writes `قالب-القطاعات.csv` and `قالب-المواد.csv` (Arabic headers, one
  example row marked «مثال — احذفه») into `Documents\PVC DIAMOND\import`
  and opens that folder (desktop) or shares the files (phone). No file
  picker package: the page lists CSV files in that folder, or takes a
  typed full path.
- Preview: counts and lists of adds, updates (same code) and refused rows
  with line number and Arabic reason (example row, formula cell starting
  with `=`, empty required cell, unknown company or system, unknown role or
  unit or currency, code repeated in the file, unit that clashes with an
  existing conversion or stock movements, material code equal to a
  profile code). Columns the template does not have are listed as ignored;
  a deduction/formula-looking header says it must be entered in the
  formula editor. «إلغاء» writes nothing; «استيراد» runs in one
  transaction and refuses if the data changed since the preview.
- Never imported: formulas, deductions, examples, rules (system JSON is
  compared before/after in a test). Profiles: name, role, bar length and a
  purchase conversion (bar length in metres per «عمود» unless another unit
  is given). Materials: usage unit, purchase conversion, minimum stock.
  Every imported conversion's source reads «استيراد Excel: <file> —
  <date>».
- Prices go into a workshop record `price_list` (shown in «قائمة
  الأسعار» with file and date). They are **not yet used** by pricing or
  costs. Backup format **9** carries it; restoring a version 8 backup keeps
  the price list already on the device; a broken price list in a backup is
  refused before anything changes. No schema change (the record table
  existed). Migration test runs on a FILE database made like the previous
  release.

### Part 3 — old and new liras
- `lib/data/lira.dart`: 100 old = 1 new; old amounts must be whole and a
  multiple of 100, refused otherwise in Arabic. `lib/features/finance/
  amount_field.dart`: a field that, for liras, converts «1,500,000 قديمة»
  in place to 15000 and shows «15,000 ليرة جديدة = 1,500,000 ليرة قديمة»;
  the «بالقديمة» chip converts what is typed (and pressing it again puts the
  old number back). Otherwise the line shows the old equivalent of the
  typed new amount. Dollars get a plain field.
- Used in: pricing settings and quote (m² price, fixed price, cost,
  discount amount, rounding step), single-design and order quote services
  and per-item price/cost, receipts, order expenses, manual agreed total,
  measurement-sheet deposit. Stored amounts are always new liras: the
  field only ever hands new liras to the existing save code.
- Pricing setting «سطر الليرة القديمة في PDF» (key `oldLiraLine`, off by
  default) prints «(تعادل … ليرة قديمة)» under lira totals in the design
  quote, the order quote and the receipt PDF. A quote keeps the setting it
  was issued with.
- Not converted: the exchange-rate field (liras per dollar) — it is a rate,
  not an amount; the owner should decide whether it needs the helper.

### Part 4 — help, tour, empty states
- `lib/features/help/help_texts.dart` holds every help text and the three
  tour cards; `help_widgets.dart` has `HelpButton`, `HelpPage`,
  `FirstRunTour`, `EmptyState`.
- «?» in the app bar of home, the order, the order quote, the measurement
  sheet and saw mode; on the designer at phone width the app bar is full,
  so «مساعدة: شاشة الرسم» is the first entry of «المزيد» (app-bar «?» on
  wider screens). The single-design quote tab inside «مواد وشراء وقص» has
  no «?» (the order quote has it).
- The tour is a card at the top of home (not a blocking dialog): 3 cards,
  «تخطي الجولة» at any time, remembered in `device_settings`
  (`first_run_tour`), so never in backups and shown again on a new device.
- Empty states rewritten to say what to do next: orders (and «no match»
  for a search), customers (same), measurement sheets, cut plans (and the
  unconfirmed-only view), debts, cheques, cashbox, statement, order
  receipts and expenses, stock (and «no match» for the search/filter),
  stock item history, catalogue, material rules. Already fine and left:
  saved designs, templates, order lines, version examples, price list,
  import folder.
- Changed existing tests: `home_owner_test` marks the tour as seen (it
  checks the home buttons, not the tour); `measurement_test` expects the
  current backup version instead of 8.

### Checks (literal last lines)
```
$ dart format --set-exit-if-changed lib test
Formatted 108 files (0 changed) in 0.95 seconds.
$ flutter analyze --no-pub
No issues found! (ran in 1.4s)
$ flutter test --no-pub
01:29 +199: All tests passed!
$ (packages/pvc_engine) dart test
00:01 +249: All tests passed!
```
Flutter 3.44.8 / Dart 3.12.2, Linux cloud container. 164 tests before,
199 after.

### NOT run
- **No Windows machine.** The installer was never compiled or installed,
  `build-release.ps1` was never run (no PowerShell either), the uninstall
  was never tried, and nothing confirms data survives an update or an
  uninstall on a real PC. The `.iss` and the script are untested text.
- **No APK.** The owner chose not to accept the Android SDK licence on
  this machine, so no APK (debug- or release-signed) was built and the
  Gradle signing change was never run.
- No phone or tablet; Excel's own «CSV UTF-8» and «CSV» exports were not
  tried (the parser was tested with written files, BOM, `;` and Arabic).
- PDFs checked as extracted text only; no printer.

### For the reviewer / owner
1. On Windows: run `scripts\build-release.ps1`, install the setup file,
   open the app, check «الإصدار 1.0.0 (بناء 1)» in settings, uninstall, and
   check `Documents\pvc_diamond.sqlite` and `Documents\PVC DIAMOND` are
   still there; reinstall and see the same data.
2. Android: build with and without `key.properties`; check the label.
3. Catalogue → «استيراد من Excel»: save the templates, fill the profiles
   one in Excel, «حفظ باسم» CSV UTF-8, preview, cancel, import; then try
   Excel's plain «CSV» (may not be UTF-8: the page should say so).
4. Type «1,500,000 قديمة» in a receipt and in pricing; turn on «سطر الليرة
   القديمة في PDF» and issue a quote.
5. A fresh install: the tour on home, «?» on each screen, empty lists.

## Claude Code agent (thread, Claude Opus 5.5) — colour preview + appointments (AGENT-015) — 2026-12-11

Branch `agent/preview-appointments` from the tip of `agent/ship-1.0`
(617e767, after AGENT-014's handoff). Two commits in order, pushed, **not
merged**:

| Part | Commit | What |
|---|---|---|
| 1 | fbc78d1 | Coloured customer preview (#84) |
| 2 | 595b9e4 | Installation appointments (#85) |

`packages/pvc_engine` and `GridWindowDesign` are untouched (`git diff
origin/agent/ship-1.0 -- packages` is empty). No new packages. No keys or
generated builds added.

### Part 1 — coloured customer preview
- Files: `lib/data/design_preview.dart` (colours, background, placement,
  table `design_previews`, backup rows), `lib/features/preview/
  preview_page.dart` and `preview_painter.dart`, small changes in
  `elevation_scene.dart`, `window_painter.dart`, `cut_sheet_pdf.dart`,
  `order_quote_pdf.dart`, `order_quote_page.dart`, `order_page.dart`,
  `saved_designs_page.dart`, `measurement_repository.dart`,
  `backup_service.dart`, `database.dart`.
- «معاينة ملوّنة» from a saved design (library menu) and from an order
  line. Six colours: أبيض، أنثراسيت RAL 7016، كريمي، بني، بلوط ذهبي، جوز;
  inside and outside separately. The two woods are a drawn (vector) grain,
  no foil pictures. Glass gets a soft sheen. Background: none, a plain
  wall, or a house photo (picked, or one of the measurement-sheet photos of
  the lines that became this design); on the photo the window is dragged
  and its corner resized, and the place is saved per design.
- **Inside vs outside:** the designer's elevation is the inside view. The
  outside is the same drawing mirrored, without handles and hinges, with
  the outside colour.
- «مشاركة صورة» renders a PNG, writes it to `Documents/PVC DIAMOND/
  previews` and opens the share sheet on a phone (the folder on desktop).
  The picture has no prices.
- Order quote: switch «إضافة المعاينة الملوّنة إلى عرض السعر» (off by
  default) adds a coloured drawing per item to the PDF with its colours and
  «توضيحية». The colours are frozen into the quote's fields when it is
  issued, so a later colour change does not change an issued quote.
  **Colours never touch cuts, glass or prices** (tests compare the
  snapshot JSON and the quote totals before/after a colour change).
- Data: separate table (schema 9), so `DesignSnapshot` JSON is unchanged.
  Backup format 10 carries `previews` and the photos they use (base64,
  same 2 MB limit as measurement photos), strict parsing; a version 9 file
  restores with no previews.
- Phone fix found by a test: dragging the window on the photo scrolled the
  page instead; the canvas now claims the drag when the finger is on the
  window (`_WindowDragRecognizer`).

### Part 2 — appointments
- Files: `lib/data/appointments.dart` (model, Arabic date helpers, clash
  rule, share text, repository, backup rows), `lib/features/appointments/
  appointments_page.dart` (calendar) and `appointment_page.dart` (editor
  and share), `lib/documents/appointment_pdf.dart` (A6 card); small
  changes in `database.dart` (schema 10), `backup_service.dart` (format
  11), `home_alerts.dart`, `home_page.dart`, `order_page.dart`,
  `measurement_pages.dart`, `finance_pages.dart` (`shareWithSystem` takes
  a `subject`).
- «المواعيد» on home. Month view (grid, Saturday first, Levantine month
  names «شباط»، «كانون الأول», dots per kind, red when a day has a clash)
  with the selected day's list under it; week view lists the 7 days. Each
  appointment: order (required), kind قياس/تسليم/تركيب, date, time,
  duration, team (free text), address (filled from the customer or the
  measurement sheet), notes, status قادم/تم/أُجّل.
- Created from the order page («موعد تركيب»; the page shows «الموعد
  القادم») and from a saved measurement sheet («موعد قياس»; if the
  customer has no order yet, one button makes «قياس — <address>»). Order
  delete now says it deletes its appointments (FK cascade).
- **Clash:** same team (spaces and case ignored, empty team never
  clashes), both «قادم», times overlap (back to back is not an overlap).
  The editor shows a warning and still saves; the calendar marks both.
- Home alerts: «مواعيد اليوم» and «مواعيد الغد» (upcoming only), both open
  the calendar.
- «مشاركة الموعد»: dialog with the text, e.g. «مرحباً أبو محمد، موعد تركيب
  شبابيكم يوم السبت 13 شباط 2027 الساعة 9:30 صباحاً. العنوان: …», a copy
  button, and «إرسال» which makes the card PDF and goes through the
  existing `shareWithSystem` (share sheet on phone, opens the file on
  desktop). Team and notes are not in the text or the card.
- Times are stored as wall-clock text `YYYY-MM-DDTHH:MM` (the workshop's
  local time), not UTC, so a phone set to another zone or a DST change does
  not move a visit.
- Backup format 11 adds `appointments` (strict: unknown keys, an order not
  in the file, bad date, duration outside 15 min–24 h, unknown kind or
  status, repeated id → refused, nothing changes). A file older than 11 is
  **refused while appointments exist** on the device (it would delete
  them), with an Arabic message; on a device with none it restores.

### Checks (literal last lines, run on 595b9e4)
```
dart format --set-exit-if-changed lib test
Formatted 120 files (0 changed) in 1.67 seconds.
flutter analyze --no-pub
No issues found! (ran in 3.5s)
flutter test --no-pub
02:07 +224 ~4: All tests passed!
packages/pvc_engine: dart test
00:02 +249: All tests passed!
```
The 4 skipped are the screenshot tests (off unless asked). New tests:
`test/preview_test.dart` (12) and `test/appointments_test.dart` (13),
including migration 8→9 and 9→10 on a FILE database built by the previous
code, and backup round trips for formats 10 and 11.

### Screenshots
`docs/screenshots/preview-phone-390.png`, `preview-desktop-1280.png`,
`appointments-phone-390.png`, `appointments-desktop-1280.png`. Made by
widget tests that render the real pages with the app theme and the real
Arabic fonts and save the frame as PNG (no device): `flutter test --no-pub
--dart-define=SCREENSHOTS=true test/preview_screenshots_test.dart
test/appointments_screenshots_test.dart`. The desktop preview uses a
synthetic facade picture made in the test, not a real house photo.

### Limits and not tried
- Not run on Windows, an Android phone or a printer; the share sheet, the
  photo picker and the date/time pickers were not used on a real device
  (tests inject the share and the picker and start from a chosen day).
- Appointments have no reminders/notifications on the phone; the alert is
  only on home. No repeat appointments. Team is free text, not a list.
- The colour list is fixed in code; real foil colours of a supplier are
  not modelled. The outside view has no hardware by design.
- Old backups (before 11) cannot be restored on a device that has
  appointments; the owner has to delete the appointments first or use a
  newer backup.

## Claude (Claude Code) — gaps and control (AGENT-016) — 2026-12-11

Branch `agent/gaps-control`, made from `agent/preview-appointments`
(d228c7f). One commit per part, pushed, **not merged**:

| Part | Commit | What |
|---|---|---|
| 1 | 1ae0480 | pick materials from the catalogue |
| 2 | ffbe835 | cancel a purchase invoice |
| 3 | 099e884 | planned vs actual per order, CSV exports |
| 4 | f3b66ad | worker mode |

`packages/pvc_engine` and `lib/features/designer/` are untouched
(`git diff d228c7f -- packages/pvc_engine apps/pvc_diamond/lib/features/designer`
is empty). The layout model is untouched. No new package.

### Part 1 — material picker
- `lib/data/material_catalogue.dart` (new): `materialChoices(db)` merges
  catalogue profiles (unit م), system steel rules (م), accessory rules (their
  own unit), price-list items (profiles م; glass and other items with their
  unit; colours from the price colour), unit conversions and the codes the
  stock ledger already has (with their colours). One line per code+colour;
  unit priority ledger > conversion > catalogue. `searchMaterials` matches
  every typed word in code, Arabic name or colour.
- `lib/features/stock/material_picker.dart` (new): `MaterialCodeField` (typing
  stays possible; a search button opens `MaterialPickerDialog`; under the
  field the Arabic name, or «مادة غير موجودة في الكتالوج» for an unknown
  code) and `confirmUnknownMaterials` (before saving: «رجوع» or «متابعة»).
- `stock_pages.dart`: purchase lines, the stocktake and the minimum dialogs
  use the field. The stock page menu now has «جرد مادة» (owner PIN) and
  «حد أدنى لمادة» for items that have no movement yet (`PickedItemDialog`;
  unit fixed by the ledger when the item has movements, otherwise suggested
  from the catalogue).
- Glass has no code in the catalogue itself: it appears in the picker only
  through the imported price list (and conversions). Noted, not invented.

### Part 2 — cancel a purchase invoice
- `stock_repository.dart`: `cancelInvoice(id, reason)` appends one exact
  reversal (`rev-<movement>`) per receipt line with the note «إلغاء فاتورة
  <number> من <supplier>: <reason>», and a row in the new table
  `purchase_invoice_cancellations (invoice_id PK, reason, cancelled_at)`.
  Nothing is deleted. Reason required (≤500). Twice → «الفاتورة ملغاة
  مسبقاً.». Refused when a reversal would make a balance negative, naming
  each item: «لا يمكن إلغاء الفاتورة لأن بعض بضاعتها استُعملت: F · أبيض:
  الرصيد …، الفاتورة …» and «إذا كان الرصيد خاطئاً صحّحه بالجرد أولاً.».
- Schema 11 (only adds the table; `onUpgrade` `from < 11`). Backup format
  12 adds `stock.cancellations`; strict: unknown keys, unknown invoice,
  duplicate, empty reason, a reversed receipt without a cancellation or the
  reverse → refused, nothing changes. Files 11 and older restore without
  the key; an 11 file that carries it is refused.
- UI: stock menu «فواتير الشراء» → `PurchaseInvoicesPage` (title crossed
  out and «ملغاة <day>: <reason>» when cancelled); «إلغاء الفاتورة» asks the
  owner PIN, then the reason (`CancelInvoiceDialog`). The item history shows
  the purchase crossed out and «عكس · -20 قطعة».
- Five older tests that fake an old backup by changing only `version` now
  also drop `stock.cancellations` (one line each, commented «added in 12»);
  one `schemaVersion == 10` literal became `>= 10`.

### Part 3 — planned vs actual, exports
- `lib/data/order_control.dart` (new), `order_control_section.dart` (new,
  on the order page under the payments): owner only (PIN, like expenses
  and profit), and absent in worker mode.
  - Planned: total and cost lines of the **latest** order quote; bars per
    profile and colour = new bars × bar length of the **confirmed** cut
    plans whose signature design ids are all in this order.
  - Actual: net ledger quantity of `cut-job:<id>` rows of those plans (so a
    reversal cancels its consumption), expenses and receipts from the
    order's payments.
  - Highlighted: a profile with more deducted than planned (with the extra
    metres) and expenses above X % of the quote total. X is one owner
    setting for all orders (`workshop_records` key `order_control`,
    `{version:1, expenseWarnPercent: 1..1000 | null}`, strict, travels with
    the backup); empty = no warning. The limit is rounded down.
  - «غير متوفر: <why>» for: no quote; a quote line without cost; no agreed
    total; no designs; no confirmed plan; quote currency ≠ order currency;
    a plan confirmed before the ledger existed (its deducted bars are
    unknown, never assumed equal to the plan). Plans left out are named:
    a plan mixing designs of another order, a design used by two orders,
    plans not confirmed yet.
  - `jobDesignIds` (cut plans page) now calls the same
    `designIdsOfSignature`.
- `lib/data/excel_export.dart` (new) and `features/finance/export_page.dart`
  (new): «تصدير إلى Excel» in the orders money menu, behind the owner PIN.
  Five CSV files (UTF-8 with BOM, CRLF, through the existing `writeCsv`):
  orders with agreed/paid/remaining, debts, receipts of a period (receipt
  and reversal rows, reversal negative), stock balances, stock movements of
  a period. Amounts are plain numbers with a currency column (never summed
  across currencies); quantities in usage units. Text typed by people that
  starts with = + - @ gets a leading ' (formula injection). Saved in
  `Documents/PVC DIAMOND/exports` (`AppStorage.exportFolder`), then the
  folder opens on desktop / the share sheet on a phone (as backups do).

### Part 4 — worker mode
- `lib/data/worker_mode.dart` (new): device setting `worker_mode`
  (`device_settings`, never in a backup). On needs an owner PIN set, and
  locks the owner screens at once; a damaged row reads as **on**.
- `lib/features/owner/worker_gate.dart` (new): the one helper —
  `WorkerModeBuilder` (the mode) and `NotForWorker` / `NotForWorker.page`
  built on it. Every money screen and section goes through it: debts,
  cheques, cashbox, statement, export, settings, catalogue, catalogue import,
  price list, pricing settings, the design quote, the order quote, the
  order money section and planned vs actual. In worker mode they show only
  «هذه الشاشة لصاحب الورشة فقط» — even if the owner PIN was typed this
  session.
- Settings: «وضع العامل على هذا الجهاز» → «تشغيل» (owner PIN). Worker home:
  الطلبيات, ورقة القياس, ورقة القص / وضع المنشار, المواعيد and «خروج» (owner
  PIN, typed again even if unlocked before).
- Worker views: orders list without the money menu, customers and new
  order; order page read only (no edit/delete, statement, stage change,
  drawing/adding designs, line edits, quote, production, money, new
  appointment; the colour preview stays); measurement sheet without the
  deposit, conversion and «تسجيل العربون» (measuring, saving, the PDF —
  which has no money — stay); appointment page without «طلبية جديدة».
  The preview hint about the quote is hidden.
- The only «سعر» a worker sees is the stage name «عرض سعر»; the route-walk
  test allows it and refuses «السعر»، «أسعار»، amounts and currency names.

### Tests
New: `material_picker_test.dart` (2), `invoice_cancel_test.dart` (5),
`order_control_test.dart` (7), `worker_mode_test.dart` (5). They cover:
the picker in purchase, stocktake and minimum at 390 px; cancellation
exactly once, refused when used (naming the items), backup v12 round trip
and 7 corruptions, v11 file restore; migration 10→11 on a FILE database;
planned vs actual on a fixture order end to end (quote 1,000,000 / cost
700,000, both designs' confirmed plan, receipt, expense, X 10 % → warned,
20 % → not, one extra bar deducted → flagged), every «غير متوفر» reason;
the setting strict in backups; CSV BOM bytes, column headers, values,
periods, formula quoting; the order section and export page at 390 and
1280; worker mode: every worker route walked at 390 and 1280 asserting no
money text and no money widgets, every money screen opened in worker mode,
the PIN to leave (wrong PIN stays), turning on from settings.

Also tried by hand (not committed): a schema 10 **file** made by the code
of d228c7f (a git worktree, purchase invoice OLD-1) opened by this branch →
`user_version: 11`, the invoice listed, cancelled with a reason, balances
back to `F=0, H=0`.

### Checks (literal last lines, run on f3b66ad)
```
dart format --set-exit-if-changed lib test
Formatted 132 files (0 changed) in 1.14 seconds.
flutter analyze --no-pub
No issues found! (ran in 1.8s)
flutter test --no-pub
02:14 +243 ~4: All tests passed!
packages/pvc_engine: dart test
00:01 +249: All tests passed!
```
The 4 skipped are the screenshot tests (off unless asked).

### Limits and not tried
- Not run on Windows, an Android phone or a printer. The CSV files were
  not opened in Excel itself (only their bytes and columns were tested);
  the share sheet and opening the exports folder were not used on a
  device (tests inject them). On a phone the CSV goes through the same
  `printing` share as the import templates, which labels it as a document
  to share.
- Planned bars come only from confirmed cut plans saved for the order's
  own designs; there is no planned material cost per profile (the quote
  keeps one cost per line, not per material), so «تكلفة البنود في العرض» is
  the whole quote cost. Offcuts used by a plan are not bars and are not
  counted.
- Worker mode is per device and has no users or log of who did what
  (out of scope: multi-user). A worker can still confirm a cut and edit
  measurement sheets and appointments. The stock page is not reachable
  from the worker home but is not gated (it has no money).
- Glass appears in the picker only when it is in the imported price list or
  has a unit conversion.
## Claude — CLAUDE-012 golden cases tool (engine) — 2026-12-11
Branch `claude/golden-cases` from `main` (a41f57d), worked in a cloud clone,
not on the owner's Windows machine. Committed locally; NOT pushed, NOT merged.
apps/pvc_diamond untouched. models.dart and existing functions unchanged.

### What it does
- `lib/src/golden_cases.dart` (exported): strict versioned JSON
  (`pvc-diamond-golden-case`, formatVersion 1) for one real window as cut:
  system id/version, source (workshop/catalogue/referenceDocument + name +
  page), evidence (experimental/catalogueVerified/workshopVerified), design
  (width, height, columns → rows with opening per cell), expected pieces
  (role, CUT length mm, two angles, quantity per window), expected glass
  (width × height, quantity), optional note.
- `parseGoldenCase` / `GoldenCase.fromJson`: refuses unknown keys, missing
  keys, wrong types, fractional mm, zero/negative values, angles outside
  1..90, unknown enum names, other format/version, column/row sums that do
  not equal the outer size, empty lists, a bad id, and verified evidence whose
  source kind does not match. Always `FormatException` with an Arabic message
  naming the field path (package style for JSON input).
- `compareGoldenCase`: runs `calculateGridWindow` (quantity 1) and returns a
  `GoldenCaseReport` (match / mismatch / unsupported) with per-row expected,
  engine and difference (engine − expected) for pieces, missing and extra
  pieces, angle differences, and per-pane glass differences. Exact matches
  are removed first, the rest paired longest-with-longest per role.
  `toArabicText()` renders it.
- Unsupported, never guessed: `product: door` (main has no door path), an
  unknown system/version, and any `EngineRejection` (e.g. fixed cell on
  Atlantik 750, sizes below the deductions) → «غير مدعوم» with the reason;
  no pieces or glass are reported.
- `bin/golden.dart`: file(s) or folder (recursive *.json, sorted) → Arabic
  report and summary. Exit 0 only if all match, 1 otherwise, 64 usage.
  File reading is in bin/ only.
- `test/golden/`: 3 Atlantik 750 cases, all `evidence: experimental`,
  `source.kind: referenceDocument` (PDF §6.1 p.12): tilt 600×600 (532),
  two sashes 1500×1500 (703, 1422), middle sash 1700×1450 (1074×403,
  944×273, 1064). Expected values were written by hand from the PDF figures
  and its deductions, not copied from engine output. None is workshop data.
- `docs/golden-cases.md` (Arabic): how a workshop enters a real case.
- `docs/tasks/CLAUDE-012.md` (009–011 already exist on other branches).

### Files
- new: packages/pvc_engine/lib/src/golden_cases.dart,
  packages/pvc_engine/bin/golden.dart,
  packages/pvc_engine/test/golden_cases_test.dart,
  packages/pvc_engine/test/golden/atlantik750_tilt_600x600.json,
  packages/pvc_engine/test/golden/atlantik750_two_sashes_1500x1500.json,
  packages/pvc_engine/test/golden/atlantik750_middle_sash_1700x1450.json,
  docs/golden-cases.md, docs/tasks/CLAUDE-012.md
- changed: packages/pvc_engine/lib/pvc_engine.dart (one export line),
  docs/handoff.md

### Checks (literal; Dart from Flutter 3.44.8 linux, the CI version:
`/opt/flutter/bin/cache/dart-sdk/bin/dart`, `Dart SDK version: 3.12.2
(stable)`; the Windows path C:\src\flutter\bin\dart.bat does not exist here)
Run in packages/pvc_engine.
- Baseline on main before any change: `00:01 +220: All tests passed!`
  (220, not 249: the 249 count is on agent/gaps-control, not main).
- `dart format --set-exit-if-changed lib test bin` →
  `Formatted 37 files (0 changed) in 0.19 seconds.` exit 0.
- `dart analyze` → `No issues found!` exit 0.
- `dart test` → `00:01 +253: All tests passed!` exit 0 (220 + 33 new).
- `dart run bin/golden.dart test/golden` →
  ```
  atlantik750.exp.middle-sash1700x1450: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
  atlantik750.exp.tilt600x600: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
  atlantik750.exp.two-sashes1500x1500: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
  الملخص: عدد الحالات 3 — طابقت 3، اختلفت 0، غير مدعومة 0، غير صالحة 0.
  ```
  exit 0.
- Sensitivity check (temporary, reverted with `git checkout`, not
  committed): `sashDeductionAtMullion` 13 → 14 made the tool report
  `اختلفت 2` with lines such as
  `فرق: ضلفة متوقع 703 مم (45°/45°)، المحرك 702 مم (45°/45°)، الفرق -1 مم × 4`
  and exit 1; the tilt case (no mullion) still matched.

### Assumptions
- A case describes ONE window; quantities are per window.
- Piece lengths are saw CUT lengths (`CutPiece.cutLengthMm`); axis is not
  recorded and not compared. Angles are an unordered pair.
- Glass is width × height as drawn; a swapped pane shows as a difference.
- Only `bin/golden.dart` resolves systems through `builtInGoldenSystem`,
  which knows only `experimentalAtlantik750`; `compareGoldenCase` accepts any
  resolver (e.g. one backed by the app catalogue).

### Not done
- No real workshop case exists; nothing here verifies or approves a formula.
- Doors: main has no door calculation (agent/gaps-control has
  `calculateDoor`); door cases report «غير مدعوم» until that is merged and
  wired in. Sliding windows (`calculateSlidingWindow`) are not wired either.
- Steel, beads, gaskets, hardware: not in the format (the engine does not
  calculate them).
- Not run on Windows; Arabic output in a Windows console may need UTF-8
  (`chcp 65001`). No push, no merge, no other agent's review.
## Claude — CLAUDE-013 roller-shutter engine (plan W2.1) — 2026-12-11
Branch `claude/shutter-engine` from `origin/main` (ad1f047), worked in a
cloud clone, not on the owner's Windows machine. Pushed to the branch only;
NOT merged into main. apps/pvc_diamond untouched. models.dart and every
existing calculation function unchanged.

### What main held at the start
- `ad1f047` (plan W0–W8) on top of `d439bec` (merge of claude/golden-cases,
  CLAUDE-012). So main already has `bin/golden.dart`, `docs/golden-cases.md`,
  `door.dart` (`calculateDoor`) and `sliding.dart` (`calculateSlidingWindow`).
- Baseline before any change: `00:01 +282: All tests passed!` (282, as the
  owner said).
- The reference PDF («خطة تطبيق ورش PVC») is NOT in the repository. The
  formulas below are taken from the owner's task text; the two examples the
  owner says they match were not available, so they could not be used.

### What it does
- `lib/src/shutter.dart` (exported):
  - `ShutterSystemDefinition`: `boxHeight` 195, `slatWidthDeduction` 70,
    `slatPitch` 37, `extraSlats` 1 (`SourcedCount`, new small type),
    `boxProfileDeduction` 20, `axleRule`, `bottomSlatRule`, `cutAngle`,
    `supportedKinds`, `minimumSlatLength`, `minimumRailLength`; each with a
    `Provenance`; `formulaProvenance`; an approved system with unverified
    values is refused (same rule as the other systems).
  - `experimentalShutter195` (`shutter-195-experimental@0.1.0-pdf`,
    experimental): 70/37/195/20/+1 and the axle and bottom-slat rules are
    `referenceDocument` (§6.4, as transcribed by the owner); the 90° square
    cut, both kinds using the same formulas, and the 1 mm minimum lengths
    are `assumption`.
  - `ShutterDesign(widthMm, heightMm = total height with the box, quantity,
    kind: integrated|external, operationSide: left|right, system)` →
    `calculateShutter` → `ShutterCalculation(slatLengthMm, railLengthMm,
    boxProfileLengthMm, slatCount, windowHeightBelowMm, pieces,
    notCalculated)`. Pieces: guide rail ×2, box profile ×1, axle ×1,
    slat ×N, bottom slat ×1, all 90°/90°, per shutter and total.
    Slat count = ⌈rail ÷ 37⌉ + 1 in integers (no floating point).
    `windowHeightBelowMm` = H − 195 for integrated, null for external.
    `notCalculated` = motor, strap, end caps (Arabic labels موتور، شريط،
    أغطية). `isProductionApproved` is false.
  - Rejections (`EngineRejection`, Arabic message): width < 70 + minimum
    (71 now), height < 195 + minimum (196 now), another system, an
    undeclared kind, a non-90° cut angle.
  - `calculateWindowWithShutter(shutter, shutterSystem, windowColumns,
    windowSystem)`: integrated only; the columns must sum to the shutter
    width and each column's rows to H − 195 (nothing scaled); then the
    window is calculated by the unchanged `calculateGridWindow` with the
    shutter's quantity. Arabic rejections for external, wrong sums, no
    columns.
- `lib/src/golden_cases.dart` (format stays `pvc-diamond-golden-case` v1,
  additive):
  - `product`: `window`, `door`, `sliding`, `rollerShutter` (the word
    `shutter` is still refused). Design keys depend on the product (see
    docs/golden-cases.md). Parts: new `GoldenPart` (frame, sash, mullion,
    threshold, guideRail, boxProfile, axle, slat, bottomSlat); each product
    accepts only its own parts. `GoldenCasePiece.role` / `GoldenPieceDiff.role`
    are now getters returning the `PieceRole` (null for threshold and
    shutter parts); the stored field is `part`.
  - New optional keys: `expectedPanels` (doors only, compared like glass),
    `expectedWindowHeightMm` (required for an integrated shutter, refused
    otherwise). A shutter case must have `expectedGlass: []`.
  - `compareGoldenCase` gained `resolveDoorSystem`, `resolveSlidingSystem`,
    `resolveShutterSystem` (built-in: no door system, Perge sliding,
    shutter 195). Door → `calculateDoor` (threshold pieces as part
    `threshold`, panels), sliding → `calculateSlidingWindow`, shutter →
    `calculateShutter` (+ window height). An `ArgumentError` from a design
    constructor (e.g. a 7000 mm door) is «غير مدعوم», not a crash.
  - A door case written with `columns` (the only shape before) still loads
    and stays «غير مدعوم» (a door is not calculated from a window grid).
- `test/golden/`: 3 new cases, all `experimental`, `referenceDocument`:
  `shutter195_integrated_1270x1305.json` (rail 1110 = 30 × 37 exactly →
  31 slats; slat/axle/bottom 1200; box 1250; window 1110),
  `shutter195_external_1000x1400.json` (rail 1205 → ⌈32.57⌉ = 33 → 34 slats;
  930; box 980), `perge_sliding_two_sashes_1500x1200.json` (744 × 1106).
  Sizes chosen by me and values hand-computed from the formulas, NOT the
  reference's own examples (not available).

### Files
- new: packages/pvc_engine/lib/src/shutter.dart,
  packages/pvc_engine/test/shutter_test.dart (18 tests),
  packages/pvc_engine/test/golden_products_test.dart (19 tests),
  packages/pvc_engine/test/golden/shutter195_integrated_1270x1305.json,
  packages/pvc_engine/test/golden/shutter195_external_1000x1400.json,
  packages/pvc_engine/test/golden/perge_sliding_two_sashes_1500x1200.json,
  docs/tasks/CLAUDE-013.md
- changed: packages/pvc_engine/lib/pvc_engine.dart (one export line),
  packages/pvc_engine/lib/src/golden_cases.dart,
  packages/pvc_engine/test/golden_cases_test.dart (ONE existing test
  updated: the sample-folder summary now expects 6 cases instead of 3 and
  lists the new files, because the new cases were asked to go in
  test/golden; no assertion removed), docs/golden-cases.md, docs/handoff.md

### Checks (literal; Dart from Flutter 3.44.8 linux,
`flutter/bin/cache/dart-sdk/bin/dart`, `Dart SDK version: 3.12.2 (stable)
(Tue Jun 9 01:11:39 2026 -0700) on "linux_x64"`). Run in packages/pvc_engine.
- `dart format --set-exit-if-changed lib test bin` →
  `Formatted 44 files (0 changed) in 0.21 seconds.` exit 0.
- `dart analyze` → `No issues found!` exit 0.
- `dart test` → `00:01 +319: All tests passed!` exit 0 (282 + 37 new).
- `dart run bin/golden.dart test/golden` →
  ```
  atlantik750.exp.middle-sash1700x1450: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
  atlantik750.exp.tilt600x600: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
  atlantik750.exp.two-sashes1500x1500: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
  perge.exp.two-sashes1500x1200: مطابقة (تجريبي، perge-sliding-experimental@0.1.0-pdf)
  shutter195.exp.external1000x1400: مطابقة (تجريبي، shutter-195-experimental@0.1.0-pdf)
  shutter195.exp.integrated1270x1305: مطابقة (تجريبي، shutter-195-experimental@0.1.0-pdf)
  الملخص: عدد الحالات 6 — طابقت 6، اختلفت 0، غير مدعومة 0، غير صالحة 0.
  ```
  exit 0.
- Sensitivity check (temporary, reverted, not committed): `slatPitch` 37 →
  38 made the tool report `اختلفت 1` with
  `قطعة ناقصة: شفرة 930 مم (90°/90°) × 1 — المحرك لا ينتجها` and exit 1
  (the integrated case still matched: 1110 ÷ 38 also rounds up to 30).

### Assumptions
- W and H are the outer width and the TOTAL height including the box; a
  rail is H − 195 for both kinds.
- The same formulas apply to an external box (marked `assumption`); the
  window height under an external shutter is not defined (null), and
  `calculateWindowWithShutter` refuses external shutters.
- All shutter cuts are square (90°), with no weld allowance.
- Minimum slat and rail length 1 mm (= "positive"); a workshop minimum
  must replace them.
- The operation side does not change any cut length.

### Not done
- The reference examples were not available: the two shutter golden cases
  are hand-computed from the formulas with sizes I chose. Replace or add the
  reference's two examples (outer size → each piece) when the owner sends
  them.
- Shutter not added to the workshop catalogue (sliding and doors are not in
  it either), so no catalogue JSON serialization; no app drawing, pricing
  per m² or cut sheet (W2.2, app side).
- Motor, strap/tape, end caps, slat end locks, box lids: not calculated.
- No door golden case in test/golden: the engine ships no door system, so
  the built-in tool reports doors «غير مدعوم»; doors are tested with a
  test-only system through `resolveDoorSystem`.
- Not run on Windows; no other agent's review.

## Claude — CLAUDE-014 special shapes (plan W2.3) — 2026-12-11
Branch `claude/special-shapes` from `origin/main` (4ea2c34), worked in a
cloud clone, not on the owner's Windows machine. Pushed to the branch only;
NOT merged into main. apps/pvc_diamond untouched. models.dart and every
existing calculation function unchanged.

### What main held at the start
- `4ea2c34` (CLAUDE-013 roller-shutter engine, W2.1). Baseline before any
  change: `00:01 +319: All tests passed!`; golden tool 6/6 matched.
- The reference PDF («خطة تطبيق ورش PVC») is NOT in the repository. The
  §6.5 formulas and the two examples are taken from the owner's task text as
  written. The examples give only h and w of the slant, so the outer sizes of
  both golden cases (1200 × 1500, gable side 1250) were chosen by me.

### What it does
- `lib/src/shapes.dart` (new, exported):
  - `TenthDegreeAngle`: an angle in whole tenths of a degree, with the exact
    value kept (`exactDegrees`) and `isRounded`. Shapes only; `SourcedAngle`
    and `CutPiece` are untouched.
  - `ShapedLength`: exact length as √(integer mm²) plus whole mm by an
    explicit `MillimetrePolicy` (from formula.dart), decided with integer
    square roots (no floating-point tie). `exact` refuses a length that is
    not whole.
  - `FrameShape` (sealed): `CutCornersShape` (any of the four corners, each
    `CornerCut(horizontalMm, verticalMm)`), `OctagonShape`, `GableShape`
    (centred or offset apex), `TrapezoidShape`, `TriangleShape`.
  - `ShapedFrameDesign` builds an integer counter-clockwise outline and
    validates it: sizes and cuts 1..10000, no zero side, strictly convex
    (collinear or concave → `unsupportedGeometry`), turning = 360°, bounding
    box = W × H, cuts not larger than the size (`tooSmall`), odd width with a
    centred gable refused (the apex would be at half a millimetre).
  - `ShapedFrameSystemDefinition` and `experimentalShapedFrame`
    (`shaped-frame-experimental@0.1.0-plan`, experimental): geometry and
    corner join from the reference (§6.5); length reference, angle rounding
    and the 1 mm minimum side are assumptions; no weld allowance. An approved
    system with unverified values is refused, as for the other systems.
  - `calculateShapedFrame`: per side the outer-edge length, the two cut
    angles (half the interior angle at each end), an Arabic position label
    (e.g. «حلق علوي مائل يسار») and the hand; pieces grouped by length and
    ORDERED angles and sorted longest first; interior angles, outer area and
    perimeter; weld allowance, reinforcement and sashes listed as not
    calculated. Any opening other than fixed → `unsupportedGeometry`
    «الضلفات داخل الأشكال الخاصة غير مدعومة بعد…».
  - `shapedFrameCutOrder`: cut steps grouped by saw setting, sorted by angle
    (#65), longest piece first inside a step.
  - `shapedGlassTemplate(calc, deductionPerSide: SourcedMm?)`: the outline
    inset by the given deduction (offset of every side, exact intersection);
    real area, perimeter and bounding rectangle (#79). With null it returns
    «غير محسوب: لم يُعطَ خصم الزجاج عن الحلق للأشكال الخاصة.» and no
    number. A deduction too large for the shape → `tooSmall`.
- `lib/src/golden_cases.dart` (additive): product `shapedFrame`,
  `GoldenShapedDesign`, `GoldenShapedPiece` (tenth-degree ordered angles),
  JSON read/write, comparison with the built-in shaped system, and report
  notes («ملاحظة:») for every rounded length with its exact value and policy,
  for the missing weld allowance, the angle convention and the glass not
  calculated. Format version stays 1; existing products unchanged.
- `test/golden/shaped_octagon_1200x1500.json`, `shaped_gable_1200x1500.json`:
  experimental, source §6.5.
- `test/shapes_test.dart` (29 tests) and `test/golden_shapes_test.dart`
  (16 tests). One existing assertion in `test/golden_cases_test.dart` was
  updated: the sample-case summary is now 8 cases (was 6) and lists the two
  new files (CLAUDE-013 made the same kind of change).
- `docs/golden-cases.md`: new section for `shapedFrame`; `docs/tasks/CLAUDE-014.md`.

### Reference numbers reproduced
- Octagon h = 400, w = 350: θ 48.8°, cuts 69.4° (vertical/slant) and 65.6°
  (horizontal/slant), slant √282500 = 531.51 mm → 532 with
  `roundHalfAwayFromZero`; interior sum 1080°.
- Gable h = 250, w = 600: θ 22.6°, 56.3° at the side, 67.4° at the apex,
  slant exactly 650 (policy `exact`); interior sum 540°.

### Checks (packages/pvc_engine, Dart 3.12.2 from Flutter 3.44.8)
```
$ dart format --set-exit-if-changed lib test bin
Formatted 47 files (0 changed) in 0.32 seconds.
exit 0
$ dart analyze
Analyzing pvc_engine...
No issues found!
exit 0
$ dart test
00:02 +364: All tests passed!
exit 0
$ dart run bin/golden.dart test/golden
atlantik750.exp.middle-sash1700x1450: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
atlantik750.exp.tilt600x600: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
atlantik750.exp.two-sashes1500x1500: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
perge.exp.two-sashes1500x1200: مطابقة (تجريبي، perge-sliding-experimental@0.1.0-pdf)
shaped.exp.gable1200x1500: مطابقة (تجريبي، shaped-frame-experimental@0.1.0-plan)
  ملاحظة: الأطوال على الحافة الخارجية بلا سماحية لحام (غير معروفة للنظام).
  ملاحظة: الزوايا بعُشر الدرجة ومرتّبة: البداية هي الطرف الأيسر والقطعة على حافتها الخارجية ووجهها الخارجي نحوك.
  ملاحظة: الزجاج المشكّل: غير محسوب (لا يوجد خصم زجاج للأشكال الخاصة).
shaped.exp.octagon1200x1500: مطابقة (تجريبي، shaped-frame-experimental@0.1.0-plan)
  ملاحظة: طول مقرّب: حلق سفلي مائل يمين، حلق علوي مائل يسار 532 مم (الدقيق √282500 ≈ 531.51 مم، التقريب: لأقرب مليمتر (النصف للأعلى)) × 2
  ملاحظة: طول مقرّب: حلق سفلي مائل يسار، حلق علوي مائل يمين 532 مم (الدقيق √282500 ≈ 531.51 مم، التقريب: لأقرب مليمتر (النصف للأعلى)) × 2
  ملاحظة: الأطوال على الحافة الخارجية بلا سماحية لحام (غير معروفة للنظام).
  ملاحظة: الزوايا بعُشر الدرجة ومرتّبة: البداية هي الطرف الأيسر والقطعة على حافتها الخارجية ووجهها الخارجي نحوك.
  ملاحظة: الزجاج المشكّل: غير محسوب (لا يوجد خصم زجاج للأشكال الخاصة).
shutter195.exp.external1000x1400: مطابقة (تجريبي، shutter-195-experimental@0.1.0-pdf)
shutter195.exp.integrated1270x1305: مطابقة (تجريبي، shutter-195-experimental@0.1.0-pdf)
الملخص: عدد الحالات 8 — طابقت 8، اختلفت 0، غير مدعومة 0، غير صالحة 0.
```
exit 0. 364 = 319 existing + 29 + 16 new; none of the 319 broke.

### Assumptions
- Length = the OUTER edge of the frame (stated in the system as an
  assumption), with no weld allowance; the cut length adds 2 × allowance only
  when a system gives one.
- Every corner is a mitre on the bisector: each cut is half the interior
  angle. This reproduces all §6.5 formulas.
- Angles are rounded once, half away from zero, to 0.1° from the exact
  value; the exact value is kept.
- Lengths: the design must name a `MillimetrePolicy`; there is no default.
  The exact value is kept as √(integer); the report names every rounded
  length.
- The drawing is the outside view, origin bottom left. Ordered angles: lay
  the piece on its outer edge, outer face toward you; start = left end. The
  same ordered pair is the same piece; a reversed pair is its mirror twin.
- Minimum side 1 mm; a workshop minimum must replace it.

### Contract proposal (not done)
`CutRequest`/`CutPiece` and the golden `expectedPieces` angles are whole
degrees. Shaped pieces therefore cannot feed the existing cutting optimiser
yet. Proposal: an optional `angleTenths` beside the integer angle (or a
shared tenth-degree type) in a later reviewed change. Until then
`shapedFrameCutOrder` gives the cut order for shapes only.

### Not done
- Part 2 (arc over a rectangle, full circle, bent profile): not started.
- Sashes inside shapes: rejected, not calculated.
- No glass deduction value for shapes; the template stays «غير محسوب» until a
  sourced deduction is passed in.
- No app drawing, 1:1 printed template or pricing (W2.4, app side).
- Not run on Windows; no other agent's review.

## Claude — CLAUDE-015 formulas drive the grid calculation (plan W1.4) — 2026-12-11

Branch `claude/formulas-drive-calc` from origin/main 7b015d2 (pushed, not
merged). Task file: `docs/tasks/CLAUDE-015.md`. Engine only;
`apps/pvc_diamond` and `models.dart` are not touched. Nothing here is
approved or production-ready: every formula used in the tests and the new
golden case is an assumption that copies the fixed numbers.

### What changed
- `lib/src/formula_calculation.dart` (new, exported):
  - `FormulaSet`: one formula per target among `calculationFormulaTargets`
    (`sashSpan`, `mullionLength`, `sashGlass`, `fixedGlass`, `cutLength`).
    Two formulas for one target, or an `experiment` formula, throw
    `FormulaSetException` (an `ArgumentError` with `messageAr` and
    `target`). `FormulaSet.fromSystemFormulas(catalogueSystem.formulas)`
    skips `experiment` formulas. `toJson`/strict `fromJson` (list of
    `SystemFormula`; any error is a `FormatException`).
  - `fixedNumberEquivalentFormulas({provenance})`: the five formulas that
    reproduce the fixed numbers (`span - deductStart - deductEnd`,
    `sash - 2*glassDeduction`, `finished + weld*weldedEnds`), evidence
    `assumption` by default.
  - `FormulaRejection` (an `Exception`, not an `EngineRejection`):
    `kind` (`formulaError`, `notPositive`, `exceedsLimit`,
    `shorterThanFinished`), `target`, `formulaId`, `formulaVersion`,
    `location`/`locationAr`, `formulaError` (the original
    `FormulaException`), `resultMm`, `limitMm`, `message`, `messageAr`.
  - `FormulaTrace` on the result: one `FormulaTargetTrace` per target in a
    fixed order (formula or null = fixed numbers, evaluation count), every
    `FormulaRounding` (target, formula id, location, exact `Rational`,
    rounded mm, policy, Arabic note), `allFormulasVerified`, `notesAr`.
    Strict JSON (exact value as the string `"n"` or `"n/d"`).
- `lib/src/grid.dart`: `calculateGridWindow(design, system, {FormulaSet?
  formulas})`. A private `_Rules` object holds the five rules. With
  `formulas == null` each rule runs the previous code unchanged, in the
  same order. With formulas, a target that has one is evaluated with
  `CompiledFormula.evaluateMillimetres` and the formula's own rounding;
  the rest keep the fixed numbers. `GridWindowCalculation.formulaTrace`
  (null without formulas). `isProductionApproved` now also requires
  `formulaTrace?.allFormulasVerified ?? true`.
- `lib/src/serialization.dart`: `formulaTrace` is written in the result
  JSON only when present. `DesignSnapshot.formulas` (optional), written
  between `system` and `result` only when present;
  `DesignSnapshot.calculate(design, system, {formulas})`; the recompute on
  read uses the stored formulas. A snapshot whose result has a trace but no
  formulas (or the reverse), or whose stored result differs from the
  recompute, is a `FormatException`. Formulas with `algorithmVersion` 0
  are refused.
- `lib/src/golden_cases.dart`, `bin/golden.dart`: optional `formulas`
  field in a window golden case (refused for other products);
  `compareGoldenCase(c, {formulas})`; CLI option `--formulas <file>`. A
  `FormulaRejection` makes the case «غير مدعومة» with its Arabic message.
  The golden `formatVersion` stays 1 (the key is optional).
- Tests and data: `test/formula_calculation_test.dart` (37 tests),
  `test/formulas/fixed_equivalent.json`,
  `test/formulas/snapshot_7b015d2_atlantik_1700x1450.json` (written by
  7b015d2 before this change), golden case
  `test/golden/atlantik750_middle_sash_formulas_1700x1450.json` (copy of
  the middle-sash case calculated with the equivalent formulas).
- `docs/golden-cases.md`: the `formulas` field and `--formulas`.

### Old test edited
`test/golden_cases_test.dart` line 522: the expected summary changed from 8
cases to 9, and line 530 adds the new case to the list of files that must be
experimental. Reason: the new golden case in `test/golden`. No other old
test changed.

### Commands (packages/pvc_engine, Dart 3.12.2)
```
$ dart --version
Dart SDK version: 3.12.2 (stable) (Tue Jun 9 01:11:39 2026 -0700) on "linux_x64"
$ dart format --set-exit-if-changed lib test bin
Formatted 49 files (0 changed) in 0.29 seconds.
exit 0
$ dart analyze
Analyzing pvc_engine...
No issues found!
exit 0
$ dart test
00:02 +401: All tests passed!
exit 0
$ dart run bin/golden.dart test/golden
atlantik750.exp.middle-sash1700x1450: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
atlantik750.exp.middle-sash1700x1450.formulas: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
  ملاحظة: «مقاس الضلفة عبر المسافة»: بالمعادلة equivalent.sashSpan (الإصدار 1، افتراض: معادلات تعادل الأرقام الثابتة (W1.4)).
  ملاحظة: «طول القاطع»: بالمعادلة equivalent.mullionLength (الإصدار 1، افتراض: معادلات تعادل الأرقام الثابتة (W1.4)).
  ملاحظة: «زجاج الضلفة»: بالمعادلة equivalent.sashGlass (الإصدار 1، افتراض: معادلات تعادل الأرقام الثابتة (W1.4)).
  ملاحظة: «الزجاج الثابت»: بالمعادلة equivalent.fixedGlass (الإصدار 1، افتراض: معادلات تعادل الأرقام الثابتة (W1.4))، لم يحتجها هذا التصميم.
  ملاحظة: «طول القص»: بالمعادلة equivalent.cutLength (الإصدار 1، افتراض: معادلات تعادل الأرقام الثابتة (W1.4)).
atlantik750.exp.tilt600x600: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
atlantik750.exp.two-sashes1500x1500: مطابقة (تجريبي، atlantik-750-experimental@0.1.0-pdf)
perge.exp.two-sashes1500x1200: مطابقة (تجريبي، perge-sliding-experimental@0.1.0-pdf)
shaped.exp.gable1200x1500: مطابقة (تجريبي، shaped-frame-experimental@0.1.0-plan)
  ملاحظة: الأطوال على الحافة الخارجية بلا سماحية لحام (غير معروفة للنظام).
  ملاحظة: الزوايا بعُشر الدرجة ومرتّبة: البداية هي الطرف الأيسر والقطعة على حافتها الخارجية ووجهها الخارجي نحوك.
  ملاحظة: الزجاج المشكّل: غير محسوب (لا يوجد خصم زجاج للأشكال الخاصة).
shaped.exp.octagon1200x1500: مطابقة (تجريبي، shaped-frame-experimental@0.1.0-plan)
  ملاحظة: طول مقرّب: حلق سفلي مائل يمين، حلق علوي مائل يسار 532 مم (الدقيق √282500 ≈ 531.51 مم، التقريب: لأقرب مليمتر (النصف للأعلى)) × 2
  ملاحظة: طول مقرّب: حلق سفلي مائل يسار، حلق علوي مائل يمين 532 مم (الدقيق √282500 ≈ 531.51 مم، التقريب: لأقرب مليمتر (النصف للأعلى)) × 2
  ملاحظة: الأطوال على الحافة الخارجية بلا سماحية لحام (غير معروفة للنظام).
  ملاحظة: الزوايا بعُشر الدرجة ومرتّبة: البداية هي الطرف الأيسر والقطعة على حافتها الخارجية ووجهها الخارجي نحوك.
  ملاحظة: الزجاج المشكّل: غير محسوب (لا يوجد خصم زجاج للأشكال الخاصة).
shutter195.exp.external1000x1400: مطابقة (تجريبي، shutter-195-experimental@0.1.0-pdf)
shutter195.exp.integrated1270x1305: مطابقة (تجريبي، shutter-195-experimental@0.1.0-pdf)
الملخص: عدد الحالات 9 — طابقت 9، اختلفت 0، غير مدعومة 0، غير صالحة 0.
exit 0
$ dart run bin/golden.dart --formulas test/formulas/fixed_equivalent.json test/golden
المعادلات من test/formulas/fixed_equivalent.json: equivalent.sashSpan (مقاس الضلفة عبر المسافة)، equivalent.mullionLength (طول القاطع)، equivalent.sashGlass (زجاج الضلفة)، equivalent.fixedGlass (الزجاج الثابت)، equivalent.cutLength (طول القص)
... (each case: مطابقة, with the five formula notes)
الملخص: عدد الحالات 9 — طابقت 9، اختلفت 0، غير مدعومة 0، غير صالحة 0.
exit 0
```
401 = 364 existing + 37 new. Before the change, on 7b015d2: `dart test`
gave `00:02 +364: All tests passed!` and the golden tool 8 of 8.

### How "not a single byte" was checked
- A seeded sweep of 600 grid designs (three systems, 1 to 4 columns, 1 to 3
  rows, random openings and quantities) run on 7b015d2 and on this branch
  without formulas gives the same text: `bytes=821582
  fnv=-72ae2934584f7d1b` (298 of the 600 are engine rejections, compared
  by reason and message). The test «600 seeded designs give byte for byte
  what 7b015d2 gave» keeps that digest.
- The same 600 designs with the equivalent formulas give the same result
  JSON (trace removed), or a rejection on both paths. The only difference
  in rejections: where the fixed path says `tooSmall`, the formula path
  says `FormulaRejection(notPositive)` for the same cell.
- Every golden window case and every design from `grid_test.dart` (plus a
  1×1 window for each opening) gives the same JSON on both paths.
- A snapshot written by 7b015d2 reads, recalculates and re-encodes to the
  same bytes.

### engineAlgorithmVersion: not bumped (stays 1)
The rule from the owner: no bump while the default path is byte-identical,
and it is (above). A snapshot calculated with formulas is marked by its
optional `formulas` key, and its recompute uses those formulas, so version
1 is enough to read both kinds. The plan text for W1.4 says «بإصدار خوارزمية
جديد»; the owner's rule for this task replaces that.
Known gap (forward compatibility): an engine older than this branch ignores
an unknown `formulas` key. When the formulas change the result it refuses
the snapshot (its recompute differs), which is safe. With formulas that
equal the fixed numbers it would accept the snapshot and drop the formulas
on the next save. If that matters, the fix is to bump the version only for
snapshots that carry formulas; that is a contract decision for review.

### Assumptions
- Variables are whole mm from the system: `deductStart`/`deductEnd` are the
  frame or mullion deductions at each end of the span, `glassDeduction` is
  the per-side sash glass deduction, `weld` is the weld allowance per
  welded end and `weldedEnds` is 0, 1 or 2 (mitred ends of the piece).
- Extra checks on the formula path only, so a snapshot stays
  self-consistent: sash, mullion and fixed glass must be positive and not
  longer than their span; sash glass not larger than the sash; a cut not
  shorter than its finished length. Each failure is a `FormulaRejection`
  with an Arabic message.
- `isProductionApproved` looks at every formula in the set, not only the
  ones the design used (a fixed-only design with an assumption
  `fixedGlass` formula is still not production-approved). Stricter, by
  choice.
- A rounding that gives the same exact value at the same place is listed
  once; the trace keeps per-target evaluation counts.
- Engine rejections (unsupported opening, missing fixed-glass deduction at
  a mullion, sizes) are checked as before, also on the formula path.

### Not done
- `calculateRectangularWindow` has no `formulas` parameter: the grid path
  covers a single opening through `GridWindowDesign.single`, and the app
  calculates through the grid. Adding it later is additive.
- No app change (W1.5, below). No formula editor.
- No new targets for doors, shutters, shapes or sliding. How they extend:
  add a `FormulaTarget` with its own variable vocabulary in
  `system_formulas.dart`, add it to `calculationFormulaTargets`, and give
  the product's calculator the same pattern as `_Rules` in `grid.dart`:
  one method per number that keeps the old code when no formula is given
  and otherwise evaluates, checks bounds and records the trace. Example:
  door panel width (`span`, `deductStart`, `deductEnd`), shutter slat
  length (`boxWidth`, `guideDeduction`), sliding sash width (`opening`,
  `overlap`, `sashCount`), shaped glass inset (`deduction`), each with its
  own golden case calculated both ways.
- Not run on Windows; no other agent's review.

### What the app needs in W1.5
- Build the set: `FormulaSet.fromSystemFormulas(catalogueSystem.formulas)`;
  catch `FormulaSetException` and show `messageAr` (for example
  «معادلتان لـ «مقاس الضلفة عبر المسافة»: a وb. اختر معادلة واحدة لكل هدف.»).
- Calculate: `calculateGridWindow(design, system, formulas: set)` and
  `DesignSnapshot.calculate(design, system, formulas: set)`; store the
  snapshot JSON as today (the `formulas` key comes with it).
- Catch `FormulaRejection` beside `EngineRejection` and show `messageAr`.
  Do not add it to the `RejectionReason` switch in
  `calculation_panel.dart`; it is a separate type on purpose. Sample
  messages:
  - «المعادلة x.sashGlass («زجاج الضلفة»، الإصدار 1) في العمود 1، الصف 1: عرض زجاج الضلفة: النتيجة ليست مليمتراً كاملاً، والتقريب غير مسموح لهذه المعادلة.»
  - «المعادلة x.sashSpan («مقاس الضلفة عبر المسافة»، الإصدار 1) في العمود 1، الصف 1: عرض الضلفة أعطت 0 مم، والمقاس يجب أن يكون موجباً.»
  - «... أعطت 1501 مم، وهذا أكبر من 1500 مم.»
  - «المعادلة x.cutLength («طول القص»، الإصدار 1) في قص حلق أفقي بطول 1500 مم أعطت 1499 مم، وهذا أقصر من الطول بعد التجميع 1500 مم.»
- Show `result.formulaTrace?.notesAr` on the calculation panel and the PDF
  cut sheet (which targets used which formula and which used the fixed
  numbers, and every rounding with its exact value).
- Keep using `isProductionApproved`; it now also reflects the formulas.
- The editor (W1.5) can run `compareGoldenCase(case, formulas: set)` for
  each golden case of the system before saving, and refuse to save when
  any case does not match.

## W1.5 visual formula editor — 2026-12-12 (Claude, branch claude/formula-editor)

Status: merged into main 2026-12-12 (owner decision 2026-12-12: Codex is
out of the loop; Claude verifies on Windows and merges).

### What it does
- New screen `FormulaEditorPage` (catalogue → system card → «محرر المعادلات»,
  owner PIN as before). A two-cell window drawing with one colour per
  calculation target: fixed glass (green), mullion (orange), sash (blue),
  sash glass (cyan), and a cut-length chip (purple). Tap a piece or its
  legend row to edit that target's formula; the same colour marks its
  variable chips.
- Each keystroke checks the formula against every example of that target in
  the version (`GoldenExample`), row by row: inputs, expected, result, ✓/✗.
- **No save when an example fails** (the W1.5 «done when»). The save button
  is disabled, and the data layer refuses again on a fresh load
  (`putCheckedFormula` throws `FormulaSaveRefused`).
- One formula per target: saving replaces the target's previous formula and
  bumps `formulaVersion`. «حذف المعادلة» returns the target to fixed numbers.
- Approved versions are read-only here (existing frozen-version rule).
- The catalogue button no longer opens `ExpressionSandbox(onSave:)`, which
  saved without checks. The sandbox itself (lab, no save) is unchanged.

### Files
- Added `packages/pvc_engine/lib/src/formula_editing.dart`: `checkFormulaSave`,
  `FormulaSaveCheck`, `FormulaSaveRefused`, extension
  `WorkshopCatalogue.putCheckedFormula`. Exported from `pvc_engine.dart`.
- Added `packages/pvc_engine/test/formula_editing_test.dart` (7 tests).
- Added `apps/pvc_diamond/lib/features/catalogue/formula_editor_page.dart`.
- Added `apps/pvc_diamond/test/formula_editor_page_test.dart` (5 tests,
  including a 360 px wide screen without overflow).
- Changed `apps/pvc_diamond/lib/features/catalogue/catalogue_page.dart`
  (button target and label).
- Contract `models.dart` unchanged; catalogue JSON format unchanged.

### Checks (Flutter 3.44.8 bundled Dart)
- Engine: format clean, analyze no issues, 408 tests passed.
- App: format clean, flutter analyze no issues, 248 passed, 4 skipped.
- Not run on Windows/Android devices. Not reviewed by Codex.

### Assumptions / limits
- A target with no examples can still be saved, with a warning
  (the reference table has no cut-length or fixed-glass examples). Approval
  already requires examples for sash, mullion and sash glass.
- Formulas saved here are evidence «assumption»; the source text the owner
  types goes into provenance.
- Examples are `GoldenExample` rows stored in the version. The file-based
  `GoldenCase` (CLAUDE-012) is not stored in the catalogue, so it is not run
  on save.
- Editing the fixed deductions (`FormulaEditor`, «تعديل المعادلات») is still
  not checked against examples on save.

### Formulas now drive the calculation (same branch, second commit)
- `CatalogueRepository.formulasFor(ref)` gives the `FormulaSet` of the
  catalogue version behind a system (null = fixed numbers; lab
  experiments ignored).
- Designer: keeps `_activeFormulas` beside `_activeSystem`. Read on start
  (preferred system), after every return from the catalogue (even with no
  new choice, because formulas may have been edited), from a saved snapshot
  (`snapshot.formulas`) and from the draft (`formulas` key, only when set).
  Used by the calculation panel, the cell info, the cut sheet, production
  and save (`DesignSnapshot.calculate(..., formulas:)`).
- `CalculationPanel(formulas:)`: `FormulaRejection` shows its `messageAr`;
  the assumptions card lists `formulaTrace.notesAr`.
- Orders and production recalculate saved designs with `snapshot.formulas`.
- Measurement conversion looks up the chosen system's formulas; a line a
  formula rejects is skipped with the formula's Arabic message.
- A broken set (two formulas for one target, possible only from data saved
  before this branch) shows a toast and falls back to fixed numbers in the
  designer; conversion refuses with the message.
- Saved designs keep the formulas they were calculated with. Editing a
  formula later does not change saved designs until they are opened and
  saved again (the snapshot rule from CLAUDE-015).

### Checks (final)
- Engine: 408 passed. App: analyze clean, 253 passed, 4 skipped.
- `flutter build windows --release` succeeded; the exe started, showed the
  «PVC DIAMOND» window and responded (process-level check only; screens
  were not clicked through by hand). No Android/iOS device run.
- Added `apps/pvc_diamond/test/formulas_drive_designer_test.dart` (5 tests).

### Next
- W1.4 version compatibility on sync (W4.14) before devices share
  snapshots with formulas.
- W1.6 conditional accessory rules.

## W1.6 conditional accessory rules — 2026-12-12 (Claude, merged to main)

Branch `claude/accessory-rules`, merged into main after the checks below.

### What it does
- **Sash weight for hinges:** new accessory variable `sashWeightKg` = sash
  profile g/m × sash perimeter + glass g/m² × glass area, rounded UP to whole
  kg. Needs the sash profile's weight (new profile field, g/m) and the
  version's standard glazing weight (new system field, g/m², entered in
  kg/m²). If either is missing, a rule using the weight (in a condition OR
  in its quantity formula) is unresolved with the exact reason, never
  guessed.
- **Conditions in the app:** the accessory rule dialog now edits conditions
  (variable, from, to), so tiers like 2 hinges up to 40 kg / 3 from 41 kg, or
  an espagnolette per sash-height band, are entered in the UI. Tapping a rule
  opens it with its conditions; before this, the dialog could not add any
  and only kept old ones.
- **Accessory colour (#9):** a rule can follow the profile colour. The
  production screen passes the design's saved INSIDE colour (from the colour
  preview). A design with no saved colours leaves such rules unresolved
  («لون القطاع غير محدد»); the preview's white default is not used for
  buying.
- **Source of each rule in the material list:** each accessory line shows
  rule ID, formula, openings and conditions in Arabic, colour and source
  (marked «غير موثّق» when not verified); steel lines show their source.
- Purchase list keeps colours apart («مقبض (بني)» and «مقبض (أبيض)»);
  conversions stay per material code.

### Contract / format
- Catalogue format 6. Migration 5 → 6 adds `glassGramsPerSquareMetre: null`
  per system version, `weightGramsPerMetre: null` per profile and
  `colour: fixed` per accessory rule. Older formats chain through it.
- New engine API: `AccessoryColour`, `AccessoryRule.colour`,
  `MaterialProfile.weightGramsPerMetre`, `calculateMaterials(...,
  glassGramsPerSquareMetre:, profileColour:)`, `AccessoryLine.provenance /
  expression / conditionsAr / colour`, `SteelLine.provenance`,
  `accessoryConditionsAr`, `WorkshopCatalogue.setGlassWeight`,
  `materialsFor(..., profileColour:)`, app `DesignPreviewRepository.saved`.
- `models.dart` unchanged. Design snapshots unchanged.

### Files
- Engine: `materials.dart`, `catalogue.dart`, `units.dart`; tests
  `accessory_conditions_test.dart` (13 new) and old-format builders in
  `catalogue_formulas_test`, `golden_examples_test`, `materials_test`.
- App: `material_rules_page.dart`, `profile_dialog.dart`,
  `production_page.dart`, `design_preview.dart`, `catalogue_import.dart`
  (keeps an existing profile weight on import); test
  `accessory_rules_ui_test.dart` (3).

### Checks
- Engine: format clean, analyze clean, 421 passed.
- App: format clean, analyze clean, 256 passed, 4 skipped.
- `flutter build windows --release` succeeded; exe started and responded
  (process-level check only). No phone run.

### Limits
- Glass weight is one value per system version (its standard glazing), not
  per design: a design with heavier glass than the version's standard gets
  the standard weight. Per-design glass weight needs a glass type with a
  weight (W3 glass work).
- Only the inside colour is used for accessories; two-colour windows (W2.7)
  will need a rule side.
- Tiers are separate rules; nothing checks that tiers overlap or leave
  gaps. Catalogue CSV import does not read profile weight yet.
- All test rule values are test-only, not hardware catalogue data.

## W1.7 steel per piece, consumables and material cost — 2026-12-12 (Claude, branch claude/consumables, NOT merged)

Branch `claude/consumables`, based on main `8c3de36` (W1.6). Every other
`agent/*` and `claude/*` branch was already merged into main, except
`claude/app-work` and `claude/inventory-engine`, which are older, far behind
main and hold nothing W1.7 needs, so main was the base.

**Not merged into main.** This work was done on a Linux cloud machine.
`flutter build windows --release` cannot run here, and the exe was not
started. The owner's rule (2026-12-12) is to merge only after the Windows
check passes, so the branch waits for that check.

### What it does
- **Consumable rules (#10, #11):** new rule type `ConsumableRule` next to
  steel and accessory rules: material code, name, usage unit (metre, piece,
  kg or litre), scope (per window, or per cell with its openings),
  conditions (same `RangeCondition` as accessories), a whole-number waste
  percent 0..100, colour (fixed or follows the profile) and a sourced
  formula. A metre rule's formula gives mm and the line shows metres; the
  other units give a count. Quantity = formula × (100 + waste) / 100, kept as
  an exact `Rational` in the material list. It is rounded up only in the
  purchase list, to whole purchase units of that material's conversion.
  - Gasket: e.g. `sashPerimeter` per hinged cell, a frame rule from
    `framePerimeter`, a glass bead rule from `glassPerimeter`.
  - Screws: e.g. `ceil(framePerimeter / 300mm)`, or `steelPieces * 4` for
    screws per steel piece.
  - Silicone: metres from `framePerimeter`; the metres per tube come from
    the material's purchase conversion (1 tube = N m), not from the rule.
  - A line carries rule ID, formula, scope/openings/waste/conditions in
    Arabic, colour and source, like an accessory line.
- **New variables** (added to the end of the accessory vocabulary, so old
  rules are unchanged): `framePerimeter` (2 × measured W+H), `frameLength`,
  `mullionLength` (sum of finished lengths × quantity), `glassPerimeter`
  (the cell's glass), `totalGlassPerimeter`, `sashCount`, `steelPieces`. A
  window-scope rule may only use window variables; this is checked when the
  rule is made.
- **Steel per piece (#4):** steel already worked for any profile role. Steel
  lines now also carry the piece's role and axis, and the app shows them
  («ضلفة · أفقي · …»). **No "needs steel" warning was added:** the catalogue
  has no field that says a profile needs steel, and the task said not to
  assume one. That field is a decision for the owner.
- **Purchase prices and material cost:** `UnitConversion.pricePerPurchase`
  (optional `Money`: integer minor units with a currency; negative refused).
  Purchase lines carry `unitPrice` and `cost`. `purchaseCost(list)` gives
  priced lines, per-currency totals (no exchange rate), the unpriced lines
  («بلا سعر», never counted as zero), the not-costed messages and whether the
  total is a lower bound (bars before cut optimisation).
- **App:**
  - «قواعد المواد»: new button «إضافة مادة استهلاكية» and dialog (ID, code,
    name, unit, formula, waste, scope and openings, conditions, colour,
    source). Saved rules have evidence «افتراض»; the list shows unit, waste,
    formula, conditions, source and evidence; tapping a rule edits it.
  - Production, «مواد» tab: consumable lines with quantity, unit, rule,
    conditions and source; steel shows role and axis.
  - Production, «شراء» tab: consumable lines with name, exact usage, source
    and whole purchase units, then the material cost panel: each priced
    line, the total per currency, the «بلا سعر» list by name, and how many
    items have no conversion. The panel goes through `NotForWorker`, so it
    is hidden in worker mode.
  - Workshop settings: a conversion has an optional price and currency;
    the list shows the price or «بلا سعر شراء»; tapping a conversion edits
    it with its price.
  - Catalogue import keeps a price the workshop entered when it replaces a
    conversion with the same purchase unit, usage unit and ratio; if any of
    those changed, the price is dropped (the material shows as unpriced).

### The 1200×1500 example (test values only)
Engine test `consumables_test.dart`, one hinged window 1200×1500 with a test
system (sash 1132×1432). Rules: gasket per hinged cell `sashPerimeter`,
waste 5%; screws per window `ceil(framePerimeter / 300mm)`, waste 0;
silicone per window `framePerimeter`, waste 10%. Conversions: roll = 5 m at
15,000 SYP, box = 100 pieces at 25,000 SYP, tube = 12 m with no price.
- Material list: gasket 5.3844 m (5.128 m + 5%), screws 18 pieces, silicone
  5.94 m (5.4 m + 10%), each with its source.
- Purchase list: gasket 2 rolls, screws 1 box, silicone 1 tube.
- Cost: 55,000 SYP; «بلا سعر»: silicone (test).
The app test `consumables_ui_test.dart` checks the same three rules on the
experimental Atlantik 750 system at 360 px, right to left, against the
engine's numbers.

### Contract / format
- Catalogue format 7. Migration 6 → 7 adds `consumableRules: []` per system
  version and nothing else; a format 6 document that already has the key is
  refused. Formats 1 to 6 chain through it.
- Workshop settings JSON stays version 1: `pricePerPurchase` is an optional
  key in a conversion (`{"currency": "syp", "minor": 15000}`), written only
  when set. Old settings read with no price.
- New engine API: `ConsumableRule`, `ConsumableLine`, `ConsumableScope`,
  `consumableUnits`, `consumableVocabulary`, `windowVariables`,
  `consumableConditionsAr`, `calculateMaterials(..., consumableRules:)`,
  `MaterialsCalculation.consumables`, `SteelLine.role / axis`,
  `CatalogueSystem.consumableRules`, `WorkshopCatalogue.putConsumableRule`
  (`removeMaterialRule` also removes consumables), `UnitConversion
  .pricePerPurchase / withPrice`, `PurchaseKind.consumable`,
  `PurchaseLine.unitPrice / cost`, `PurchaseCost`, `purchaseCost`.
- Rule IDs are unique across steel, accessory and consumable rules of a
  version. `models.dart` and design snapshots are unchanged.

### Files
- Engine: `materials.dart`, `units.dart`, `catalogue.dart`; new test
  `consumables_test.dart` (21); old-format builders updated in
  `catalogue_formulas_test`, `golden_examples_test`, `materials_test`,
  `accessory_conditions_test`.
- App: `material_rules_page.dart`, `production_page.dart`,
  `workshop_settings_page.dart`, `catalogue_import.dart`; new test
  `consumables_ui_test.dart` (5).

### Checks (Linux, Flutter 3.44.8 / Dart 3.12.2)
- Engine: `dart format` clean (0 changed), `dart analyze` "No issues
  found!", `dart test` 442 passed (421 before).
- App: `dart format` clean (0 changed), `flutter analyze` "No issues
  found!", `flutter test` 261 passed, 4 skipped (256 and 4 before).
- **Not done:** `flutter build windows --release` and running the exe
  (impossible on this machine). No phone run. These must pass on Windows
  before merging into main.

### Assumptions and limits
- Every rule, code and price in tests is a test value only, not catalogue
  data. Every rule entered in the app is «افتراض» until its source is
  reviewed.
- Prices live in the workshop's purchase conversions, not in the catalogue.
  The imported price list (`PriceList` / `PriceItem`) is not used for
  material cost yet; whether cost should read it is a decision for the
  owner.
- Totals are per currency; no exchange rate is applied in material cost.
- One material code must use one usage unit across its rules; mixed units
  are reported, not converted.
- Steel lines are not costed per metre beyond their bar purchase lines
  (bars are a lower bound until cut optimisation, and the total says so).
- No "profile needs steel" warning until the catalogue has such a field.

## W6.14 tile start screen — 2026-12-12 (Claude, merged to main)

- `apps/pvc_diamond/lib/features/home/home_tiles.dart` (new): `HomeTile`,
  `TileGrid` (6/4/2 units by width), `TileColours` (logo purple/orange,
  app teal; white text ≥ 4.5:1), `showComingSoon`.
- `home_page.dart` owner home rebuilt: menu bar on desktop (≥1000 px),
  «ابدأ / السابق» side panel with the last 5 orders, big «PVC DIAMOND»
  title + version, today's alerts, then tiles with counts (appointments,
  cut plans, stock, cheques). «قريباً» tiles explain their plan task:
  updates W4.11, news W6.12, remote support W6.13, structural W8.7.
  All old keys kept; worker home unchanged.
- Test `home_tiles_test.dart` (4). App: analyze clean, 260 passed, 4 skipped.
  Windows release build OK. Looked at in the browser at 1366×900 and 375×812.
- Plan rows added: W6.12, W6.13, W6.14 (done), W8.7.

## Customer journey steps 1–2 — 2026-12-12 (Claude, merged to main)

Idea from Windowmaker's customer → quote → item flow, made simpler.
- **Step 1, customer** (`orders_page.dart` `NewOrderDialog`): one search box
  by name or phone (Arabic-Indic digits and spaces ignored), up to 6
  matches; «إضافة «الاسم» كزبون جديد» turns the typed text into a new
  customer (name + optional phone). The order name is optional and defaults
  to «طلبية <الزبون>». The old dropdown and segmented switch are gone
  (`order-customer` key removed; tests updated).
- **Step 2, order as cards** (`order_cards.dart`, `order_page.dart`): each
  item is a card with number, place, the design drawn by the designer's
  `WindowPainter`, size, quantity and (owner only) its estimated price.
  A total bar above the items shows «المجموع التقديري» from the saved
  pricing settings (same `OrderQuoteInput.calculate` as the quote; not an
  issued quote) or the reason it cannot be priced. «بند جديد» (button and
  last card) opens a product picker: window and saved design work; door
  W2.10, sliding W2.5, shutter W2.2, shaped W2.4 say «قريباً».
- Worker mode: no prices, no add buttons (worker tests unchanged and pass).
- Tests: `customer_journey_test.dart` (4); `orders_ui_test` and
  `home_owner_test` updated to the new dialog and cards.
- Checks: app analyze clean, 264 passed, 4 skipped; Windows build OK, exe
  started. Not looked at by eye in the running app (the web preview has no
  storage, so the order screen cannot be shown there).
- Next (steps 3–4): one item editor with the drawing in the middle and side
  panels (size → system and colour → glass → accessories) with a live price;
  Arabic quote PDF with each item's drawing, sent by WhatsApp.

### W1.7 Windows verification — 2026-12-12 (Claude on Windows)
- Merged latest main (home tiles, customer journey) into
  `claude/consumables`; only `docs/handoff.md` conflicted (both sections
  kept).
- Engine: format clean, analyze clean, 442 passed.
- App: format clean, analyze clean; full suite 269 passed, 4 skipped on two
  of three runs. On the first run `catalogue_import_test` (390 px screen)
  and `photo_picker_test` (refused camera) failed once each; both passed 4
  times out of 4 alone and in the two later full runs: timing flakiness
  under load, not a W1.7 change. Worth hardening later.
- `flutter build windows --release` OK; exe started and responded
  (process-level check; catalogue format 6 → 7 migration covered by tests,
  not run against the owner's real database here).
- Merged into main.

## W1.10 calibration from one cut window — 2026-12-12 (Claude, merged to main)

Why: Syrian workshops cut from memory; their profiles (e.g. REY PEN, made in
Syria) have no catalogue, and ENDERPEN's public technical catalogue has
profile codes and steel but no cutting deductions. So the workshop's own
cut window is the source.
- Engine `calibration.dart`: `calibrateFromWindow(WindowCalibrationInput)`
  works back: weld = (frame cut − frame outer) ÷ 2 (or given); sash finished
  = sash cut − 2 × weld; sash at frame = (frame − sash) ÷ 2; glass per side =
  (sash − glass) ÷ 2; mullion at frame = (height − mullion cut) ÷ 2. Odd or
  negative differences are refused (`CalibrationException.messageAr`),
  never rounded; width/height disagreement → warning, width used.
  `WorkshopCatalogue.applyCalibration` makes a NEW experimental version:
  calibrated values with evidence `workshopVerified` and the working in the
  note; unmeasured values (sash/mullion at mullion, fixed glass, angles)
  kept from the base; the base version's examples NOT copied (they were
  evidence for the old numbers); the measured window becomes the examples
  (sash width/height, glass width/height, mullion, frame cut).
- App `calibration_wizard_page.dart`: 6 steps (before, frame + weld or frame
  cut, sash cuts, glass, optional mullion, result with workings and
  warnings, version name + source) with a drawing that highlights the part
  being measured. Opened from the system card «معايرة من شباك مقصوص»
  (owner PIN). Arabic-Indic digits accepted.
- Tests: engine `calibration_test.dart` (10), app
  `calibration_wizard_test.dart` (2, 390 px). Engine 452 passed; app 271
  passed, 4 skipped; Windows build OK and exe started. Wizard not looked at
  by eye in the running app.
- Plan: W1.10 added (done). Owner's question sheet for the master:
  Claude Docs «أسئلة المعلّم: خصومات القص».
- Next: a shared library where calibrated systems from several workshops
  agree (needs W4 server and consent); list of common Turkish systems with
  public profile codes as starting points «تحتاج معايرة».

## Customer journey step 3: item editor panels — 2026-12-12 (Claude, merged to main)

Built into the existing designer (no second editor), idea from Windowmaker.
- Panels in order: size (existing) → division (existing) → **النظام واللون**
  (active system + «تغيير» → catalogue; outside/inside colour from
  `ProfileColour`) → **الزجاج** (the glass field moved here + quick chips)
  → cell editor → **الإكسسوار والمواد** (accessories and consumables of
  the version's rules for the design as drawn; follows-profile accessories
  use the inside colour; unresolved reasons listed).
- The drawing takes the OUTSIDE colour: `WindowPainter(palette:)` →
  `buildElevation(palette:)`.
- Colours are saved with the design into `design_previews` (keeping the
  preview's background/photo) and count as an unsaved change (in
  `_designJson`). Loading a design restores its saved colours. Not in the
  draft (a recovered draft starts white).
- Live price under the title: «السعر التقديري» from the saved pricing
  settings via `OrderQuoteInput.calculate` (one item), or the reason it
  cannot be priced. Hidden in worker mode and in the web preview.
- `_chooseSystem` extracted from the app-bar button and reused by the panel.
- Test `item_editor_test.dart` (2). App: analyze clean, 273 passed, 4
  skipped; Windows build OK, exe started. Looked at in the browser at 800 px:
  panels and golden-oak drawing render.
- Next (step 4): Arabic quote PDF with each item's drawing, sent by WhatsApp.

## W3.9 quote with drawings and details, sent by WhatsApp (customer journey step 4) — 2026-12-12 (Claude, branch claude/quote-whatsapp, NOT merged, NOT RUN)

Branch `claude/quote-whatsapp` from main `a3f2ff3`. `claude/consumables`
(W1.7) was already merged into main (`8c0844a`), so main was the base.

**Nothing in this section has been compiled or run.** The work was done on a
Linux cloud machine with no Flutter or Dart SDK, and the owner chose not to
install them there (2026-12-12). So `dart format`, `flutter analyze`,
`flutter test`, `flutter build windows --release` and the real click on
Windows were not done. Expect small fixes (formatting at least). Not merged.

### What it does
- **Item details in the order quote PDF** (W3.4 part, Windowmaker style):
  under size and place, each item now prints `itemDetailLines(item)`:
  - «النظام: <company> <system> · الإصدار <version>» from the design
    snapshot's `system.reference` (the version the quote was priced with);
  - «الفتح: مفصلي يمين» for one cell; for several, «الفتح من اليسار:» with
    columns left to right separated by « | » and each column's cells top to
    bottom by « / » (labels from `openingLabel`: ثابت، مفصلي يمين/يسار،
    قلّاب);
  - «الزجاج: …» when the design has a glass spec.
- **`OrderQuoteItem.glassSpec`** (optional, default empty): read from
  `ProductionRepository.glassSpec(designId)` when the quote screen opens and
  frozen into the quote when it is issued. Written to JSON only when not
  empty, so an item without glass has exactly the 5 old keys. Reading: 5
  keys = no glass; 6 keys only with a non-empty, trimmed, single-line
  `glassSpec` of at most 200 characters; anything else is refused. Old
  issued quotes and backups read and re-encode byte for byte. Never priced.
- **Colours by default:** the quote screen turns «إضافة المعاينة الملوّنة»
  on when any item's design has colours saved in `design_previews`
  (`DesignPreviewRepository.saved`); the owner can switch it off. Items with
  no saved colours freeze white. No price reads a colour.
- **«إرسال بالواتساب»** (`lib/features/share/whatsapp.dart`):
  - `syrianWhatsAppNumber`: drops spaces, dashes and direction marks,
    converts Arabic/Persian digits, then `09XXXXXXXX` → `9639XXXXXXXX`,
    `+963XXXXXXXXX` / `00963XXXXXXXXX` → `963XXXXXXXXX`. Anything else is
    refused (no guessing); a bare `963…` is refused too.
  - `WhatsAppSender.send`: phone (Android/iOS) → system share sheet with
    the PDF and the text (the owner picks WhatsApp and the chat; the stored
    phone is not needed there). Desktop → number check; if bad, an Arabic
    SnackBar and nothing else (nothing saved, copied or opened); if good,
    save the PDF to `Documents/PVC DIAMOND/exports` (the «تصدير» folder),
    copy the text to the clipboard, open that folder, then open
    `https://wa.me/<number>?text=<encoded text>`; a dialog tells the owner
    the link does not attach files, to drag the named PDF from the open
    folder, and that nothing is sent until they press «إرسال» in WhatsApp.
    Every step is a replaceable function (tests use fakes).
  - Quote text `quoteWhatsAppText`: «مرحباً <الزبون>، هذا عرض السعر رقم
    Q-7[ (النسخة 2)] لطلبية <الطلبية>: المجموع <moneyText>، صالح 15
    يوماً. — <الورشة>», all from the issued quote.
  - Buttons: app bar of `OrderQuotePdfPage` (`whatsapp-quote`, shown only
    when the page gets a `db`, which `OrderQuotePage` now passes with the
    customer's phone and order name) and each issued-quote card
    (`whatsapp-quote-<id>`). Statement: `StatementPage` app bar
    (`statement-whatsapp`), same sender, text «مرحباً <الزبون>، هذا كشف
    حسابك لدى <الورشة>.» + the existing balance line + «— <الورشة>»; the old
    «مشاركة» button stays.
  - Worker mode: the button is inside `NotForWorker`, and both screens are
    already owner-only.

### Package
**No package added.** `url_launcher` was not needed: on Windows the link is
opened with `rundll32 url.dll,FileProtocolHandler <url>` (the shell's own
URL handler: WhatsApp Desktop if installed, else the browser) and the folder
with `explorer`, the same `Process.start` pattern as the backup and export
folders. macOS/Linux use `open` / `xdg-open`.

### Files
- `lib/data/order_quote_repository.dart` (glassSpec), `lib/documents/
  order_quote_pdf.dart` (details, WhatsApp text, `QuoteWhatsAppButton`,
  `OrderQuotePdfPage` params), `lib/documents/finance_pdf.dart`
  (`statementWhatsAppText`), `lib/features/orders/order_quote_page.dart`
  (glass, colours default, phone/order name, buttons),
  `lib/features/finance/finance_pages.dart` (statement button),
  new `lib/features/share/whatsapp.dart`.
- New test `test/quote_whatsapp_test.dart`: number forms; two-item quote
  details (exact lines + PDF text: system, version, openings, glass, place,
  colours); old quote without glassSpec reads, re-encodes byte for byte,
  survives a backup parse and prints; WhatsApp text; phone share; Windows
  wa.me link for 0933 111 222 → 963933111222 with text copied, PDF saved,
  folder opened; bad number → Arabic message, nothing opened; statement
  button; worker sees no button; colours on by default and switchable.
  **Not run.**
- `models.dart` unchanged.

### To do on Windows before merging
1. `C:/src/flutter/bin/cache/dart-sdk/bin/dart format .`, `analyze`, `test`
   in `packages/pvc_engine` (engine unchanged; should stay 452 passed).
2. In `apps/pvc_diamond`: `dart format .` (commit any changes),
   `flutter analyze`, `flutter test` (fix what fails).
3. `flutter build windows --release`, start the exe, open an order with a
   test customer whose phone is a test number, issue a quote, press
   «إرسال بالواتساب»: WhatsApp or the browser opens on that number with the
   text, the exports folder opens with the PDF. Do not press «إرسال».
4. Then merge into main and push.

### Limits
- wa.me cannot attach a file: on Windows the owner drags the PDF in.
- No real phone share sheet was tried; the share text and file go through
  `Printing.sharePdf` as the statement share already did.
- Only Syrian numbers are accepted on desktop.
- If WhatsApp Desktop is not installed, wa.me opens in the browser
  (WhatsApp Web then asks to sign in).
- «من اليسار» is the design's column order (left to right in its
  drawing). Check on a real quote that this reads right to the customer.
