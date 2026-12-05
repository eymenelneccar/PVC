# Claude 004 — company/system catalogue, following Uptime's workflow

Owner instruction: continue the full PDF plan and closely follow the reference
programs' useful workflows and interactions. Build PVC DIAMOND's own assets.

Read AGENTS.md, PLAN.md, docs/handoff.md and roadmap phase B first.
Reference: Downloads/خطة-تطبيق-ورش-PVC.pdf pages 6–8 (#1–15), and
Downloads/تحليل برنامج Uptime ERP لورش PVC.pdf pages 2–11.
Inspect actual PDF pages before deciding layout or claiming reference fidelity.

## Your scope — pure Dart engine
Implement B1 catalogue domain in packages/pvc_engine only. Codex owns storage/UI.
Do not modify apps/pvc_diamond concurrently with Codex.

Deliver immutable company, system catalogue entry and profile records:
- Company stable ID, Arabic/display name, country and optional notes.
- System stable ID, owning company ID, name, version and formula definition.
- Profile stable ID, system ID, catalogue code, role (frame/sash/mullion/bead/
  threshold/extension), name, wall thickness and stock-bar length with explicit units.
- Unknown dimensions remain null/unknown; do not manufacture catalogue data.
- Keep commercial material/profile definitions separate from geometry deductions.
- Profile image references must be optional and portable, never arbitrary file reads.
- Import/export versioned JSON with strict validation, duplicate-ID checks and
  company/system/profile referential integrity. No eval or code execution.
- Cloning a system generates new identities, retains provenance, and starts
  experimental. Do not let a copy silently inherit production approval.
- Preserve existing design snapshots and APIs; propose changes before breaking them.
- Seed only the existing clearly experimental Atlantik formula set; do not name
  a manufacturer or invent profile codes from incomplete evidence.

## Reference acceptance
The app consumer must be able to implement company -> system -> profiles, choose
the system BEFORE drawing, and display formula provenance/unknown values.
Test JSON round trips, duplicate/missing references, invalid dimensions, cloning
identity separation and existing 600-34-34 / 1500-39-39 calculations.

Run formatting, engine analysis/tests and app compatibility checks. Update handoff
with changed files, contract examples and exact results. Do not claim Codex review.
No commit/push/deploy unless separately authorized.
