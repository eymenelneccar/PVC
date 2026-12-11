# PVC DIAMOND — shared engineering rules

## Product and scope
Arabic-first Flutter application for PVC window/door workshops, targeting Windows,
Android and iOS. Web is a preview target. Full scope is tracked in PLAN.md; do not
claim the whole product is finished when only a phase is delivered.

## Collaboration
- Owner decision (2026-12-12): Codex no longer takes part. Claude owns both
  apps/pvc_diamond and packages/pvc_engine, runs the checks (including a
  Windows build) itself and merges a branch into main once they pass.
  Supersedes the 2026-12-11 split and the Codex review step.
- Shared contracts live in packages/pvc_engine/lib/src/models.dart. Propose a
  contract change in docs/handoff.md before breaking an existing consumer.
- Use separate Git branches AND separate working directories for simultaneous
  edits. Never switch branches underneath another running agent.
- Shared remote: GitHub eymenelneccar/pvc. Work on branches; main changes
  only after review. Do not deploy.
- Keep docs/handoff.md current with changed paths, checks, limitations and next task.
- Review each other's changes and run checks before integrating. Do not invent
  evidence of the other agent's review.

## Engineering
- Engine must have no Flutter imports, filesystem, networking or UI state.
- Dimensions use millimetres; money uses integer minor units with explicit currency.
- Validate finite positive input and reject unsupported geometry rather than
  silently producing manufacturing dimensions.
- Every manufacturing formula needs a source, version, approval state and tests.
- PDF-derived sample formulas are UNVERIFIED until checked against catalogues and
  real workshop cuts. Never label generated sample dimensions production-ready.
- Do not use eval or execute user-provided formula code.
- Preserve Arabic UTF-8 and RTL. Use directional layout APIs and test narrow screens.
- Prefer offline operation. Never represent in-memory state as durable storage.
- No secrets, signing keys, generated builds or local databases in Git.
- Run dart format, flutter analyze, flutter test and engine tests for related edits.
- Device/native success requires actual device/native verification; web isn't proof.

## Read first
PLAN.md, docs/architecture.md, docs/handoff.md and your assigned task file.
