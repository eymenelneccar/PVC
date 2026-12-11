# Claude 010 — hinged doors (roadmap C9, release plan step 7)

Reference: plan PDF #39 (doors by use with their kits), #33 (split inside
the leaf: glass + panel), #41 (panels), #44 (installation: frame with or
without threshold, «eşiksiz»); release-plan.md §7 step 7.

## Scope
packages/pvc_engine only; generic and sourced like sliding (C8). The PDF has
NO door deductions, so no experimental door system is seeded.

## Deliver
1. `DoorSystemDefinition`: leaf rules (1 or 2 leaves, total width
   deduction), bottom rules (welded frame / threshold / none) with leaf
   bottom deduction, frame vertical deduction, bottom joint angle, threshold
   end deduction; top deduction; 45° corners; weld; declared rounding;
   optional leaf transom and fill deductions. Approved = all values verified.
2. `DoorDesign` (size, leaves, bottom, use, hinge, quantity, optional leaf
   transom with lower/upper fill) → `calculateDoor` → frame, leaves,
   transom, threshold (separate list), glass panes and panels.
3. Refuse undeclared leaf counts/bottoms/transom, fractional widths
   without a rounding source, sizes too small. Fills without deductions,
   steel, hardware, gaskets are listed as not calculated.
4. Tests with test-only values.
