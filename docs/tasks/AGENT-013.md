# AGENT-013 — release 1.0 usability: home, measurement sheet, saw mode, daily backup

**For:** Codex (or another coding agent). **Reviewer:** Claude, before merge.
**Size:** large — four parts, one commit per part, in this order.
**Start from branch:** `claude/app-work` (orders, money, stock merged).
Work on a NEW branch `agent/release-usability`. Never push to `main`.

Read first: `AGENTS.md`, `docs/release-plan.md` (§2 release 1.0, §4
usability rules, §7 order), `docs/market-research.md` §2–3, the last three
sections of `docs/handoff.md`, `docs/tasks/CLAUDE-011.md`,
`docs/tasks/AGENT-012.md`.

Reference items (owner's PDF «خطة تطبيق ورش PVC»): #21 measurement sheet on
the phone (customer, items, photos, deposit, amount in words) · #22 «what was
measured?» wall opening or frame, minus the installation gap · #23
preliminary and final measurement, who and when · #24 convert to an order in
one tap · #25 cm or mm, calculator in the field · #70 «on the saw» mode on a
tablet, worker ticks pieces · release-plan §4: three main buttons, advanced
behind owner settings, a new worker prints a cut sheet in < 5 minutes.

---

## Part 1 — home screen and owner mode (release-plan §4)
1. New home screen (replaces `DesignerPage` as `home:`) with THREE large
   buttons: «طلبية جديدة» · «طلبياتي» · «الكتالوج». Under them, small
   links: الزبائن، الديون، المخزن، الإعدادات. Today's alerts row: cheques
   due within 7 days, stock below minimum, unconfirmed cut jobs (counts only,
   tap → the screen).
2. «طلبية جديدة» = the existing new-order dialog, then the order page.
   From the order page, «رسم بند جديد» opens the designer for a NEW design
   and, when saved, adds it to the order (location asked once).
3. Owner mode: a 4–8 digit PIN set in settings (stored as a salted hash, not
   the PIN). When set, these need the PIN once per app session: catalogue
   editing and formulas, pricing settings, the owner-only money section
   (costs, expenses, profit), stocktake, backup restore. Without a PIN set,
   behaviour is as today. «نسيت الرمز» → explain that a backup restore on a
   fresh install is the only reset (no back door).
4. Do not remove any existing screen; only move entry points.

## Part 2 — measurement sheet on the phone (#21–#25)
1. «ورقة قياس» from the home screen and from an order: customer (pick or
   new), address, date, measured by (free text), and lines.
2. Each line: location, opening type (from the existing opening list),
   width and height, quantity, notes, up to 3 photos (camera or gallery via
   the existing platform; if a new package is required, write why; photos
   are stored as files in the app documents folder, referenced by path, and
   INCLUDED in backups as base64 with a size limit you state).
3. «ماذا قِست؟»: frame size, or wall opening. For wall opening, subtract an
   installation gap per side set in workshop settings (no default value:
   empty = ask). Show both numbers.
4. Input in mm or cm (toggle remembered); fields accept simple arithmetic
   («1200+35», «150cm»), Arabic-Indic digits too. Reuse/extend the existing
   `normalizeDigits`; never `eval`.
5. Preliminary vs final: a sheet is «أولي» until marked «نهائي» (who/when
   stored). A final sheet is read-only; a change makes a new version.
6. Optional deposit on the sheet → creates an order receipt through
   `FinanceRepository` once the sheet is converted (not before).
7. «تحويل لطلبية» (one tap): creates the order (or uses the linked one) and
   one saved design per line from a template matching the opening type and
   the CONVERTED size, with the system chosen once for the sheet. Lines that
   cannot be designed automatically are listed, not guessed.
8. Measurement sheet PDF (for the customer to sign): lines, sizes with unit,
   photos thumbnails optional, no prices.

## Part 3 — «on the saw» mode (#70)
1. From a confirmed cut job: full-screen, landscape-friendly, very large
   text: current bar, next piece length, angles, label/position, and a big
   «قُصّت» button that ticks the piece (reuse the existing checked marks).
2. Works offline, keeps the screen awake if the existing platform allows
   without a new package (otherwise state the limit), survives app restart
   (marks are already durable — verify).
3. Owner-only data (prices, costs) never appears here.

## Part 4 — daily automatic backup and one-tap copy
1. On app start (and at most once per day), if the last automatic backup
   is older than 24 h, create one silently; keep the last 14 automatic files
   plus all manual ones. Never block the UI; failures are shown once as a
   banner with the reason.
2. «نسخة احتياطية الآن» + «مشاركة النسخة» (same share path as AGENT-012:
   `Printing`/platform share; on Windows reveal/open the folder) so the owner
   can send it to WhatsApp or copy to a USB stick.
3. Settings show the last backup time and the folder path.

---

## Rules
- Arabic RTL, 390 px without overflow (test), desktop width too.
- Schema change only by adding (new version + migration test on a FILE
  database made by the previous code). Backup format bump with strict
  parsing; older files follow the existing refusal rule.
- No new package unless unavoidable, each one justified in the handoff.
- Money stays `Money`; lengths in mm internally.
- Do not touch `packages/pvc_engine`; report engine needs in the handoff.

## Done when
- [ ] Home: three buttons + alerts with correct counts (test).
- [ ] PIN: guarded screens refuse without PIN, accept once per session;
      stored value is not the PIN (test).
- [ ] Measurement: cm/mm, arithmetic, Arabic digits, wall-opening gap
      (tests); final sheet read-only; conversion creates the order and
      designs with converted sizes (test); unsupported lines listed.
- [ ] Measurement PDF text has sizes and no prices (test).
- [ ] Saw mode: ticking persists across a restart (test); no money text.
- [ ] Daily backup: created once per day, retention 14, failure banner
      (tests with an injected clock).
- [ ] `dart format --set-exit-if-changed lib test`, `flutter analyze
      --no-pub`, `flutter test --no-pub`, engine `dart test`: literal last
      lines in the handoff.
- [ ] Handoff section: files, versions, decisions, limits, and what was
      NOT run (Windows/Android/camera/printer). Title it with YOUR agent
      name, not «Claude».

## Out of scope
Sync/server, roles beyond the owner PIN, 3D, AI, e-invoicing, CNC, sliding
3/4 sashes and door UI (engine data still missing).
