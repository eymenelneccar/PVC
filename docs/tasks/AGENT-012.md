# AGENT-012 — money of an order + stock screens (roadmap F3, F4, F5, F6, F7)

**For:** Codex (or another coding agent). **Reviewer:** Claude, before merge.
**Size:** large — two parts, deliver Part A first as its own commit, then B.
**Start from branch:** `claude/app-work` (has orders, CLAUDE-011, and the
stock engine CLAUDE-009). Work on a NEW branch `agent/finance-stock`.
Never push to `main`.

Read first: `AGENTS.md`, `docs/handoff.md` (last three sections),
`docs/tasks/CLAUDE-009.md`, `docs/tasks/CLAUDE-011.md`,
`apps/pvc_diamond/lib/data/order_repository.dart`,
`apps/pvc_diamond/lib/data/order_quote_repository.dart`,
`packages/pvc_engine/lib/src/pricing.dart` (Money, Currency, ExchangeRate),
`packages/pvc_engine/lib/src/tafqeet.dart`,
`packages/pvc_engine/lib/src/stock.dart`.

Reference items from «خطة تطبيق ورش PVC» (owner's PDF): #95 deposit,
payments and debts · #96 receipt/payment vouchers (cash, cheque, transfer,
deferred) · #97 cheques with due dates · #98 cashbox and daily balance ·
#99 statement + reminder on WhatsApp · #100 expenses on an order ·
#88 purchase invoice adds stock · #89 stock by bar and metre per colour ·
#90 minimum level + "order now" · #91 negative stock, history, stocktake ·
#92 deduct on cut confirmation · #87 amendment after cutting.

---

## Part A — money of an order (F3/F4)

### Behaviour the workshop expects
1. In the order page, a «الدفعات» section: the agreed total (from the
   latest issued order quote, or entered manually when no quote exists),
   what was paid, **what is left**, and a list of receipts.
2. «قبض دفعة»: amount, currency (SYP/USD), method (نقدي / شيك / حوالة),
   date, note. A **cheque** also needs number, bank and **due date**.
   A USD receipt on an SYP order (or the reverse) asks for the exchange
   rate and stores it with the receipt — never converted later at a new
   rate.
3. A receipt is a document: number, date, customer, order, amount, amount
   in words (`amountInArabicWords`), method. Printable/shareable as PDF.
4. **No deletion.** A wrong receipt is cancelled by a reversal (amount and
   reason), shown crossed out with the reversal under it.
5. Order expenses (#100): transport, installation labour… (owner only,
   never on customer documents). Order profit = quote total − cost lines −
   expenses, owner-only.
6. «الديون» screen: every customer with a balance > 0, sorted by amount,
   with the oldest unpaid date; tap → customer statement.
7. Customer statement (#99): all orders and receipts of a customer, running
   balance, PDF, and a «مشاركة» button that shares the PDF (and a short
   Arabic text: «رصيدك المتبقي … فقط … لا غير») through the platform share
   sheet (WhatsApp is chosen by the user there; do not call WhatsApp APIs).
8. Cheques (#97): list of cheques not yet cashed with due date, sorted by
   due date; mark «صُرف» or «رُدّ» (returned → the amount becomes unpaid
   again through a reversal, with the reason).
9. Cashbox (#98): today's movements (receipts in, expenses out) and the
   balance per currency. A day is shown in local time; amounts never mix
   currencies.

### Rules (non-negotiable)
- Money is `Money` (integer minor units, explicit currency). No doubles.
- Ledger style: append-only rows, balances computed from rows (same idea as
  `StockLedger`). Soft fields only for "cheque status".
- Schema 7 with a written migration 6→7 that only ADDS tables; test it on a
  temporary FILE database (copy the pattern of `orders_test.dart`).
- Backup format 7 includes the new tables with a strict parser; older files
  follow the existing rule (refused if they would orphan rows).
- Customer documents never show cost, expenses or profit (test the PDF text
  like `orders_ui_test.dart` does).
- Arabic RTL, works at 390 px wide without overflow (test it).
- No new package unless unavoidable; if `share_plus` is needed, write why in
  the handoff and keep it the only new dependency.

### Done when (Part A)
- [ ] Order page shows total / paid / remaining correctly with mixed
      currencies (test: SYP order, one SYP receipt, one USD receipt at a
      stored rate).
- [ ] Reversal restores the remaining amount; a second reversal of the same
      receipt is refused.
- [ ] Returned cheque makes the amount unpaid again.
- [ ] Debts list and statement balances match the receipts (test).
- [ ] Receipt and statement PDFs: amount in words present; no cost/profit
      text (test).
- [ ] Migration 6→7 on a file DB keeps orders, quotes, designs (test).
- [ ] Backup 7 round trip + corrupt receipt refused, DB untouched (test).

---

## Part B — stock screens on the CLAUDE-009 engine (F5/F6/F7)

### Behaviour
1. «المخزن» screen: balances per material code + colour, shown as bars and
   metres for profiles (e.g. «38 عمود = 247 م»), pieces for accessories,
   m² for glass; search; filter «تحت الحد الأدنى» / «سالب».
2. «فاتورة شراء» (#88): supplier name, invoice number, date, lines
   (material, colour, purchase quantity in purchase units). Uses
   `receiptFromPurchase` with the material's `UnitConversion`; if a line has
   no conversion, refuse it with the Arabic message (never guess).
3. Cut confirmation (#92): where the app already confirms a cut job, append
   `consumptionFromPlans(...).movements` in the SAME transaction that marks
   the job confirmed, remove `usedOffcutIds`, add `keptOffcuts` to the
   offcut store. Confirming twice must not deduct twice (test).
4. Amendment (#87): un-confirming / amending a confirmed job appends
   `ledger.reversalOf(...)` for its movements.
5. Stocktake (#91): enter the counted quantity → `ledger.stocktake(...)`
   adjustment; per-item history screen (date, kind, quantity, reference).
6. Minimums (#90): owner sets a minimum per item; alerts from
   `stockAlerts(...)` shown on the stock screen with the suggested purchase
   («اشترِ 3 عمود»).

### Rules
- Persist `StockMovement` rows (JSON or columns) and rebuild `StockLedger`
  on load; never store a balance as truth.
- Units come from the engine (`StockUnit`); do not re-implement conversions.
- Same schema/backup/RTL/390 px/test rules as Part A (schema 8 or fold into
  7 if Part A is not merged yet — say which in the handoff).

### Done when (Part B)
- [ ] Purchase invoice → balance increases by exactly the converted amount.
- [ ] Confirm a real cut job from two designs → bars deducted once,
      offcuts moved; confirm again → no second deduction.
- [ ] Amend → balance restored by reversal.
- [ ] Stocktake → adjustment equals the difference; history shows it.
- [ ] Alerts: below-minimum with a purchase suggestion; negative balance.
- [ ] Migration + backup round trip tests as in Part A.

---

## Delivery (both parts)
1. `dart format --set-exit-if-changed lib test`, `flutter analyze --no-pub`,
   `flutter test --no-pub` in `apps/pvc_diamond`; `dart test` in the engine.
   Paste the literal last lines in the handoff.
2. A section in `docs/handoff.md`: files changed, schema/backup versions,
   decisions and why, limits, and exactly what was NOT run (device, printer,
   owner DB).
3. On Windows (Codex has it): run the app on a COPY of the owner database,
   go through Part A items 1–9 and Part B items 1–6, write what you saw.
4. Push `agent/finance-stock`. Do not merge. Claude reviews against this
   file and `docs/review-checklist.md`.

## Out of scope
Sync/server, user roles, e-invoicing, CNC, AI, 3D. Do not touch the engine
except to report a bug in the handoff (Claude fixes engine bugs).
