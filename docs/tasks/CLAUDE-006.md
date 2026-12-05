# Claude 006 — steel and accessory rules, materials list (roadmap B4 + B5)

Reference: plan PDF #4 (steel per profile), #8 (accessory rules with
conditions, e.g. "a keep every 50 cm of perimeter", hinges by size),
data model "AccessoryRule: condition, formula, material"; Uptime analysis
p.2–8 (profile chooses its steel; accessory = code, unit, quantity =
formula + condition). Plan PDF line on accessories: complete rules need the
hardware catalogue (Roto/Siegenia/Winkhaus) — so NO hardware data is seeded.

## Scope
packages/pvc_engine only. The manufacturing calculation and design
snapshots stay unchanged; materials are a separate layer on top.

## Deliver
1. `SteelRule` per version: which profile it reinforces, steel code/name,
   sourced end deduction, optional minimum piece length.
2. `AccessoryRule` per version: material code/name/unit, opening modes,
   range conditions on declared variables, and a count formula (B2
   language) — e.g. `ceil(sashPerimeter / 500mm)`.
3. `calculateMaterials(calculation, version, profiles)`: profile lengths by
   profile code, steel pieces, accessory quantities, and an explicit list of
   what could not be resolved (no profile for a role, ambiguous profiles,
   non-whole quantities). Nothing is guessed.
4. Catalogue format 5 (migration 1–4), rules copied (with profile IDs
   remapped) to new versions and clones; approval blockers for unverified
   steel deductions and unreviewed/unverified accessory formulas.
5. Tests with clearly test-only rules; no real hardware data.
