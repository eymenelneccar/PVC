# Claude 008 — cutting optimiser (roadmap D3)

Reference: plan PDF #71 (distribute pieces on bars with least waste,
including blade and weld), #72 (offcuts used first; kept automatically when
longer than the limit), #73 (per-bar drawing: pieces, numbers, remainder in
red), #74 (summary: metres, pieces, bars, real waste vs kept offcuts), #75
(optimise per colour, warn on large waste), #64 (grouped list for several
orders), §9.3; roadmap gate D: waste no worse than PDWin on the same orders.

## Scope
packages/pvc_engine only; deterministic; no app/database change.

## Deliver
1. Input: cut requests (material code, colour, length, quantity, label/
   origin), stock bar length, saw settings (kerf, start trim, minimum
   reusable offcut), and available offcuts from stock (IDs + lengths).
2. Best-fit-decreasing with deterministic tie-breaks; offcuts are open bins
   from the start, so they are used before new bars; a new bar opens only
   when nothing fits. Kerf after each piece unless the piece ends exactly at
   the bar end (remainder smaller than one kerf).
3. Per bar: source (new bar or offcut ID), cuts with position and label,
   remainder classified as kept offcut (>= minimum) or waste; warnings for
   high-waste bars.
4. Summary per material/colour: bars, offcuts used, piece metres, kerf loss,
   waste, kept offcuts, efficiency, the bar lower bound and whether the plan
   provably meets it.
5. Requests from one or more designs (profiles by catalogue code, steel by
   steel code) so several orders can be cut together.
6. Tests: every piece placed exactly once, no bar overfilled, offcuts first,
   determinism, lower-bound optimality on known cases, pieces too long.
   Mitre nesting is NOT used (conservative tip-to-tip lengths).
