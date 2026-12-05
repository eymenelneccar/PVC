# PVC DIAMOND — reference implementation contract

The owner's current direction is to follow the PDF reference functionality closely.
Use actual document pages/screenshots as acceptance evidence, not a generic ERP UI.

## Next vertical slice: companies and systems (PDF #1–15)

Uptime reference: analysis PDF pages 2–11.
App flow: company list -> company systems -> selected system -> profiles/formulas.
Designer starts with the selected company/system. Historical designs retain their
own formula snapshots; choosing a new catalogue version is an explicit operation.

Desktop: company/system tree beside the working table; tabs for profiles,
deductions, accessories and provenance. Phone: the same hierarchy in successive
screens with a persistent selected-system label. Only implemented tabs are shown.

First increment: company/system/profile CRUD with durable storage, versioned
migration, search, clone and portable JSON import/export. Unknown source data is
shown as unknown. Formula editing and accessories follow as separate increments.

## Reference responsibilities

- Uptime: catalogue hierarchy, per-system deductions, formula inspection and cloning.
- PDWin Ekstra: drawing speed, dimension editing, subdivisions and opening modes.
- Klaes: customer/project/document sequence and printable commercial offers.
- LogiKal: grouped cut lists, stock-bar allocation and offcut handling.
- DoorWin: later 3D presentation, after reliable shared geometry.

Every delivery must identify the PDF feature numbers, real interactions completed,
desktop/mobile verification and remaining limitations. Do not substitute a visual
mockup for working storage or calculations. Reuse concepts and workflow; preserve
PVC DIAMOND branding and create its own drawings, icons and assets.

## Parallel work boundary

Claude: docs/tasks/CLAUDE-004.md, pure Dart catalogue contract.
Codex: SQLite migration/repository and catalogue UI consuming the reviewed contract.
Until separate checkouts exist, execute sequentially. Do not let two agents modify
the same files or switch each other's branch. No direct Claude connection is
configured in this chat; the owner passes the assignment to Claude.
