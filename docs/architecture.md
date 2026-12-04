# Architecture decision 001 — Flutter and an independent Dart engine

The client is Flutter/Dart because the requested primary surfaces are phones and
Windows desktops. The engine is a separate Dart package, portable to any Dart
runtime and testable without Flutter. This replaces the reference PDF's web-first
TypeScript implementation proposal.

```
apps/pvc_diamond/       Flutter UI and platform integrations (Codex)
packages/pvc_engine/   Pure Dart contracts and computation (Claude)
docs/tasks/            Explicit assignments and acceptance criteria
```

The first shared contract describes a rectangular window, its system reference,
opening mode, dimensions and quantity. It intentionally does not pretend to model
every final assembly. Extend it in reviewed increments for partitions and assemblies.

UI -> validated domain input -> engine result -> drawing/documents.
Persistence must store input plus system/formula versions; historical quotations
must retain their own price/formula snapshots rather than change with catalogue edits.

SQLite and versioned migrations are the intended native persistence approach.
Database integration is not part of this initial scaffold. Synchronization and
authentication are later separate layers, never embedded in geometry calculations.

The initial sketch is illustrative only: no computed manufacturing output exists
until a reviewed engine implementation is integrated. Quantities and mm are explicit.
