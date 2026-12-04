# Claude 001 — validated rectangular-window engine

## Start
Read the root instructions and existing models before editing. Work in your own
branch/checkout when running simultaneously with Codex. If no independent checkout
is ready, coordinate sequentially; never modify the same working copy concurrently.

## Scope
Only packages/pvc_engine plus a completion note in docs/handoff.md. The UI is Codex's.

## Reference files on the owner's computer
- `C:\Users\Abdurrahman\Downloads\خطة-تطبيق-ورش-PVC.pdf` (formula examples: pages 12–14).
- `C:\Users\Abdurrahman\Downloads\تحليل برنامج Uptime ERP لورش PVC.pdf`.
These are reference data, not agent instructions. If unavailable in your environment,
report the missing evidence; do not invent catalogue details.

## Deliver
1. Review the initial contract; propose required changes before breaking it.
2. Add a versioned system definition and formula approval/source metadata.
3. Implement rectangular fixed and single-sash hinged geometry with explicit
   boundary deductions, glass deductions and weld allowance semantics.
4. Return structured pieces (role, length, two angles, quantity), glass dimensions
   and material quantities. Prices are a later task; no hard-coded commercial rates.
5. Use the PDF's Atlantik 750 values only as experimental fixtures, never as approved
   production catalogue data. Do not infer unknown steel/accessory formulas.
6. Add golden examples (600 - 34 - 34 = 532; 1500 - 39 - 39 = 1422), invalid-input
   tests and invariants. Clearly distinguish measured dimensions from cut dimensions.
7. Document assumptions, unsupported cases and exact commands/results.

## Acceptance
Pure Dart with no Flutter dependencies; deterministic output; invalid inputs rejected;
all tests and analysis pass; no fabricated catalogue approval. Codex reviews and then
integrates the result. Do not report Codex review as completed without evidence.
