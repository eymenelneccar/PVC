# AGENT-016 — close the known gaps: material picker, invoice reversal, real vs planned, worker mode

**For:** a coding agent. **Reviewer:** Claude.
**Size:** large — four parts, one commit per part.
**Start from branch:** `agent/preview-appointments` (everything so far).
Work on a NEW branch `agent/gaps-control`. Never push to `main`.

**In parallel:** Claude works on nested subdivision in `packages/pvc_engine`
and will then change the designer; Codex tests on Windows. So: do NOT touch
`packages/pvc_engine`, `features/designer/`, or the layout model.

Read first: `AGENTS.md`, the AGENT-012…015 sections of `docs/handoff.md`
(their «Limits» lists are this task's source), `docs/release-plan.md`.
Owner's PDF items: #89–#91 (stock by colour, history), #88 (purchase
invoice), #102 (theoretical vs actual per order), #103 (Excel export),
release-plan «لاحقاً: صلاحيات موظفين» (here only a simple worker mode).

---

## Part 1 — pick materials instead of typing codes
Today purchase lines, stocktake and minimums need a typed material code
(AGENT-012 limit). Add a searchable picker fed by the catalogue (profiles,
steel, accessories, glass, imported materials from AGENT-014) showing
code, Arabic name, colour and usage unit. Typing a code stays possible but
an unknown code shows «مادة غير موجودة في الكتالوج» before saving.

## Part 2 — reverse a purchase invoice
Today a wrong purchase invoice can only be fixed by a stocktake. Add
«إلغاء الفاتورة» with a required reason: appends exact reversals of its
stock movements (engine `StockLedger.reversalOf`), marks the invoice
cancelled (shown crossed out), never deletes. Refused (Arabic message) if
reversing would make a balance negative because the goods were already
used — show which items. Backup parsing must accept and verify it.

## Part 3 — planned vs actual per order (#102) and export (#103)
1. Order page, owner-only section «المخطط والفعلي»:
   - planned: material cost from the latest order quote's costs (when
     present) and planned bars per profile/colour from the confirmed cut
     plan(s) of the order's designs;
   - actual: bars actually deducted for the order's confirmed cut jobs
     (ledger rows), expenses, receipts;
   - differences highlighted (more bars than planned, expenses above X%
     of the quote — X set by the owner, empty = no warning).
   Never guess: missing data is shown as «غير متوفر» with why.
2. «تصدير إلى Excel» (CSV, UTF-8 with BOM so Excel shows Arabic) for:
   orders list with totals/paid/remaining, debts, receipts of a period,
   stock balances, stock movements of a period. Owner-only.

## Part 4 — worker mode (simple roles)
1. In settings (owner PIN): «وضع العامل» on/off for this device.
2. In worker mode the home screen shows only: الطلبيات (read-only list),
   ورقة القياس, ورقة القص / وضع المنشار, المواعيد. Hidden: prices,
   costs, profit, debts, cashbox, cheques, catalogue editing, settings,
   backup restore. Leaving worker mode needs the owner PIN.
3. Every screen that shows money checks the mode (one helper, not copies);
   a test walks every route and asserts no money text in worker mode.

---

## Rules
- Arabic RTL; 390 px without overflow and desktop width (tests).
- Schema/backup changes only by adding, strict parsing, migration test on
  a FILE database made by the previous code.
- No new package unless unavoidable (state why).
- Owner-only data never reaches customer documents or worker mode (tests).

## Done when
- [ ] Picker used in purchase, stocktake and minimums; unknown code warned.
- [ ] Invoice cancellation reverses exactly once, refused when goods were
      used, survives backup round trip (tests).
- [ ] Planned vs actual numbers match a fixture order end to end (test);
      missing data shown as unavailable.
- [ ] CSV exports open as Arabic in Excel (BOM test), correct columns.
- [ ] Worker mode hides every money screen and text (route walk test);
      leaving needs the PIN.
- [ ] `dart format --set-exit-if-changed lib test`, `flutter analyze
      --no-pub`, `flutter test --no-pub`, engine `dart test`: literal last
      lines in the handoff.
- [ ] Handoff section with YOUR real agent name: files, decisions, limits,
      what was NOT run (Windows/phone/Excel itself).

## Out of scope
Multi-user accounts, server, designer/engine changes, 3D.
