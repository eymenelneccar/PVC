# AGENT-015 — colour preview for the customer + installation appointments

**For:** Codex or another coding agent. **Reviewer:** Claude.
**Size:** large — two parts, one commit per part.
**Start from branch:** `agent/ship-1.0` once AGENT-014 is pushed (or the
latest agent branch). Work on a NEW branch `agent/preview-appointments`.
Never push to `main`. Claude works in parallel on nested subdivision in
`packages/pvc_engine` (CLAUDE-012): do NOT touch the engine or
`GridWindowDesign`.

Read first: `AGENTS.md`, `docs/release-plan.md` (§2 release 1.5 «3D / عرض
للزبون»: «معاينة ملوّنة … داخل/خارج، صورة تُرسل مع العرض. 3D دوّار بعد التأكد
أن الـ 2D الملوّن لا يكفي»), `docs/design-tokens.md`, the last sections of
`docs/handoff.md`. Reference items from the owner's PDF: #13 and #46
(inside/outside view in two colours), #55 (coloured picture per quote
line), #69 (laminated colours per side), #85 (calendar: measurement,
delivery, installation), #104 (realistic look — 2D first).

---

## Part A — colour preview (release 1.5 item 1, 2D only)
1. A «معاينة ملوّنة» view of a saved design: frame and sashes drawn with
   real-looking profile colours, glass with a light tint and a soft
   reflection, handles and hinges on the correct side, mullions, opening
   symbols subtle. Built from the existing layout/painter data — no new
   geometry, no 3D library.
2. Colours: white, anthracite (RAL 7016), cream, brown, and two wood-grain
   laminates (golden oak, walnut) drawn as a procedural grain (no image
   assets from other brands). Separate inside and outside colour
   (laminated one side or both). The colour choice is stored with the
   design as a display setting (it does not change any calculation).
   Add/migrate storage only by adding.
3. «من الداخل / من الخارج» toggle: the outside view is the mirror image
   with the outside colour.
4. Optional background: a plain wall, or a photo the owner picks (the
   measurement-sheet photo if one exists) with the window placed and scaled
   by dragging corners. Stored per design; never sent anywhere.
5. Export: a PNG and «إضافة إلى عرض السعر»: the order-quote PDF can show
   the coloured preview instead of the line drawing per item (setting,
   default line drawing). Share the PNG via the existing share path.
6. Owner-only data never appears on the preview.

## Part B — installation appointments (#85)
1. «المواعيد»: a month and a week view (RTL, Saturday-first week, Arabic
   month names) with three kinds: قياس، تسليم، تركيب. Each appointment:
   order (required), date and time, duration, team/worker name (free
   text), address (from the customer), notes, status (قادم / تم / أُجّل).
2. Create from the order page («موعد تركيب») and from the measurement
   sheet («موعد قياس»). The order page shows its next appointment.
3. Home alerts: today's and tomorrow's appointments (extend the existing
   alerts row).
4. Conflict warning (not a block) when the same team has two appointments
   overlapping.
5. «مشاركة الموعد»: a short Arabic text for the customer («موعد تركيب
   شبابيكم يوم … الساعة …») through the existing share path.
6. Schema/backup: add tables only, strict backup parsing, migration test on
   a FILE database made by the previous code.

---

## Rules
- Arabic RTL; 390 px without overflow and desktop width (tests).
- No new package unless unavoidable (state why). No brand assets copied.
- Display settings never change manufacturing numbers (test: a design's
  cut list is identical before and after changing its colours).
- Do not touch `packages/pvc_engine` or `GridWindowDesign`.

## Done when
- [ ] Preview: inside/outside, six colours incl. two wood grains, glass,
      handles on the right side (golden image or painter tests).
- [ ] Colour change leaves cuts, glass and prices unchanged (test).
- [ ] Background photo placement stored and restored (test).
- [ ] Quote PDF with coloured previews on/off (test on extracted content
      or image presence).
- [ ] Appointments: create/edit/status, month/week views, overlap warning,
      home alerts for today/tomorrow (tests), share text.
- [ ] Migration + backup round trip tests.
- [ ] `dart format --set-exit-if-changed lib test`, `flutter analyze
      --no-pub`, `flutter test --no-pub`, engine `dart test`: literal last
      lines in the handoff; screenshots of the preview at phone and
      desktop width saved under `docs/screenshots/` (not secrets).
- [ ] Handoff section with YOUR real agent name: files, decisions, limits,
      what was NOT run (Windows/phone/printer).

## Out of scope
Rotating 3D, AR, AI, sync. Free drawing and nested splits (wait for
CLAUDE-012).
