# AGENT-014 — ship it: installers, catalogue import, currency helper, in-app help

**For:** Codex (Windows) or another coding agent. **Reviewer:** Claude.
**Size:** large — four parts, one commit per part, in this order.
**Start from branch:** `agent/release-usability` (has everything up to
AGENT-013 and the camera follow-up). Work on a NEW branch
`agent/ship-1.0`. Never push to `main`.

Read first: `AGENTS.md`, `docs/release-plan.md` (§2 release 1.0 «تشغيل»,
§2 market additions, §4 usability), `docs/market-research.md` §2–3, the
last four sections of `docs/handoff.md`.

Why: release 1.0 needs three friend workshops to install and use the app
for two weeks without us. Today it only runs from a developer machine, the
catalogue is typed by hand, and nobody explains the screens.

---

## Part 1 — installable builds (release-plan «تشغيل»)
1. **Windows installer**: an `.msix` (preferred, via `msix` dev dependency)
   or an Inno Setup script in `installer/windows/` if MSIX signing is a
   blocker — explain the choice. App name «PVC DIAMOND», the existing icon
   (`brand/app-icon.ico`), Start-menu shortcut, uninstall keeps the user's
   database and backups (they live in Documents; say so in the installer).
2. **Android APK**: release build config with a signing setup that reads
   the keystore from a local, git-ignored `key.properties` (never commit
   keys). Without the file, the build falls back to debug signing and says
   so. App label Arabic «بي في سي دايموند», existing icons.
3. **Version**: one source of truth (`pubspec.yaml`), shown in settings
   («الإصدار 1.0.0 (بناء N)») and written into backups.
4. `scripts/build-release.ps1` (Windows) that runs format/analyze/tests,
   then builds the installer and the APK into `dist/` (git-ignored), and
   prints SHA-256 of each file.
5. `docs/install.md` in Arabic: how a workshop installs, where data lives,
   how to back up before updating, how to update without losing data.

## Part 2 — catalogue import from Excel (CSV) (market addition 1.0)
1. «استيراد من Excel» in the catalogue: the owner saves the sheet as CSV
   (UTF-8) and picks it. No Excel package; parse CSV yourself (quotes,
   commas inside quotes, Arabic text, BOM).
2. Two templates, downloadable from the app as CSV with Arabic headers and
   one example row marked «مثال — احذفه»:
   - **profiles**: company, system, role (حلق/ضلفة/قاطع/كشاف/عتبة/...),
     code, name, bar length mm, purchase unit, price, currency, colour.
   - **materials**: code, name, usage unit, purchase unit, usage per
     purchase, price, currency, minimum stock.
3. Preview before import: rows to add, rows to update (same code), rows
   refused with the line number and Arabic reason. Import is one
   transaction; nothing is written if the owner cancels.
4. **Never import formulas/deductions** from a sheet: those stay in the
   formula editor with provenance. Imported prices/units are marked with
   the file name and date as their source.
5. Guarded by the owner PIN (AGENT-013).

## Part 3 — old/new Syrian pound helper (market addition 1.0)
1. Since 1/1/2026 the new lira = 100 old. Add a small converter next to
   every SYP amount field in pricing, receipts and expenses: typing
   «1,500,000 قديمة» (or toggling «بالقديمة») converts to 15,000 new and
   shows both. Stored amounts are ALWAYS new liras; the old figure is only
   shown, never stored.
2. Optional line on the customer quote/receipt PDF: «(تعادل 1,500,000 ليرة
   قديمة)» — a setting, off by default.
3. Tests: conversion exactness (no rounding loss: old must be a multiple of
   100, otherwise refuse with an Arabic message), PDF line on/off.

## Part 4 — in-app help (release-plan §4: «شرح قصير داخل البرنامج»)
1. A «?» on the home screen and on the five main screens (designer, order,
   quote, measurement sheet, saw mode) opening a short Arabic page: what the
   screen is for, 3–6 steps, and one common mistake. Text lives in one
   Dart file so it can be edited without touching screens.
2. First-run tour on the home screen (3 cards, skippable, shown once,
   remembered in device settings).
3. Empty states everywhere say what to do next («لا توجد طلبيات — اضغط
   طلبية جديدة»). Check every list screen.

---

## Rules
- Arabic RTL, 390 px without overflow (tests), desktop width too.
- New packages only where stated (`msix` is allowed); justify each in the
  handoff. No keys, keystores or passwords in Git (add to `.gitignore`).
- Schema/backup changes only if needed, by adding, with a migration test on
  a FILE database made by the previous code.
- Do not touch `packages/pvc_engine`.

## Done when
- [ ] On Windows: installer built, installed on a clean user, app opens,
      data folder survives uninstall/reinstall — written down with what you
      saw. APK built (debug-signed is acceptable if no keystore) — say which.
- [ ] `scripts/build-release.ps1` runs end to end; hashes printed.
- [ ] CSV import: quotes/BOM/Arabic parsed (tests); preview counts right;
      cancel writes nothing; formulas never imported (tests).
- [ ] Old/new lira: exact conversion, refusal for non-multiples of 100,
      stored value new only (tests).
- [ ] Help pages and first-run tour exist and are skippable (tests);
      no overflow at 390 px.
- [ ] `dart format --set-exit-if-changed lib test`, `flutter analyze
      --no-pub`, `flutter test --no-pub`, engine `dart test`: literal last
      lines in the handoff.
- [ ] Handoff section titled with YOUR real agent name: files, decisions,
      limits, and what was NOT run.

## Out of scope
Store publishing, licence/activation and subscription billing (decision
pending with the owner), sync/server, 3D, AI.
