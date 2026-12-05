# Claude 007 — saw settings and purchase units (roadmap B9 + B6)

Reference: plan PDF #15 ("saw settings per type: blade thickness, bar
length, minimum offcut, weld addition, allowed angles"), #11 ("purchase unit
and usage unit with conversion: bar/kg -> metre, sheet -> m², roll, box"),
#10 (small materials by rule — covered by B5 accessory rules), #50 (cost by
full bars with waste, or by pieces only), §5.7 (cutting optimisation, D3).

## Scope
packages/pvc_engine only; no app/database change; nothing invented (no real
blade, bar or pack sizes are seeded).

## Deliver
1. `SawSettings` per material kind (PVC profile, steel): kerf in
   micrometres (blades are often 3.2 mm), start trim, default bar length,
   minimum reusable offcut, allowed angles; sourced; strict JSON.
   Weld allowance stays in the system version (single source of truth).
2. Checks: cut pieces whose angles the saw cannot cut; pieces longer than a
   usable bar. A kerf-aware LOWER BOUND of bars per profile, clearly labelled
   as a bound until the optimiser (D3) exists.
3. Units: `MaterialUnit` (length, area, count, mass, volume) and
   `UnitConversion(purchaseUnit, usageUnit, usagePerPurchase, provenance)`
   with exact rationals; purchase quantity rounds UP and reports leftover.
4. A purchase list from a `MaterialsCalculation` (accessories by material
   code, profiles by bar) with explicit "no conversion known" entries.
5. Tests with test-only values.
