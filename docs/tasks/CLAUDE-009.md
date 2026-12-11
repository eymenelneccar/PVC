# Claude 009 — stock ledger engine (roadmap F5/F6, release plan step 5)

Reference: plan PDF #88 (purchase receipt adds stock), #89 (stock by bar and
metre, per colour), #90 (minimum level, "order now" alert, suggested
quantity), #91 (negative stock, movement history, stocktake), #92 (deduct on
production), #87 (amendment after cutting returns stock); release-plan.md §7
step 5 ("Claude: محرّك المخزن").

## Scope
packages/pvc_engine only; pure Dart; no app/database change. Nothing invented:
no stock levels, minimums, pack sizes or prices are seeded.

## Deliver
1. Quantities as exact integers in a base unit per usage unit
   (metre→mm, m²→mm², piece→1, kg→g, litre→ml). Item key = material code +
   colour (colour may be empty for colourless items).
2. An append-only movement ledger: receipt, consumption, adjustment,
   stocktake (counted value → adjustment), reversal of an earlier movement.
   Balances are computed by folding movements, never stored as truth.
   Strict JSON for movements.
3. Receipt in purchase units through `UnitConversion`; refuse a conversion
   that does not give whole base units rather than rounding silently.
4. Consumption from cutting plans: new bars per material/colour become
   consumption; used offcut IDs and newly kept offcuts are reported for the
   app's offcut store (offcuts are not double-counted in the bar ledger).
5. Alerts: negative balance; below minimum; short for a given requirement.
   Suggested purchase in purchase units, rounded up, when a conversion is
   known; otherwise the base-unit deficit with "no conversion known".
6. Tests: folding, reversal, double reversal refused, stocktake, unit
   mismatch refused, plan consumption, alerts, JSON round trip and refusal.
