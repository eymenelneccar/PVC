# Coordination and handoff

## Ownership and current state
- Owner: user. Product name: PVC DIAMOND.
- Codex: initial foundation and Flutter app.
- Claude: not started; assignment is docs/tasks/CLAUDE-001.md.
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
- No durable storage, company CRUD, manufacturing formulas, BOM, optimizer, prices,
  PDFs, stock, payments, users, sync or production deployment yet.
- No actual Windows runtime or Android/iPhone device run; Windows compilation only.
  iOS requires macOS/Xcode.
- No reviewed catalogue or real order supplied. Sample values are experimental.
- No Claude review has taken place.

## Next work
1. Claude reads the task and implements the first tested engine increment.
2. Codex reviews that output before integrating it, then owns company/system screens
   and versioned local persistence; no concurrent edits to the engine.
3. Arabic print proof and actual device testing remain foundation gates.

## Safe collaboration start
Use this working copy sequentially until an independent checkout/worktree is set up.
Do not run two agents editing this directory simultaneously. Each completion note
must list files changed, command results and unresolved assumptions.
