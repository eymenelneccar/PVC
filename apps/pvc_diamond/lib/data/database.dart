import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// A saved window design. [snapshotJson] is the engine's `DesignSnapshot`:
/// input + exact formula set + result at save time. The other columns are
/// copies for listing and searching only; the snapshot is the source of truth.
class SavedDesigns extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  TextColumn get snapshotJson => text()();
  IntColumn get contractVersion => integer()();
  TextColumn get systemId => text()();
  TextColumn get systemVersion => text()();
  IntColumn get widthMm => integer()();
  IntColumn get heightMm => integer()();
  IntColumn get quantity => integer()();
  BoolColumn get hasResult => boolean()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@DriftDatabase(tables: [SavedDesigns])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// The on-device database (Windows, Android, iOS). Not used on web.
  factory AppDatabase.device() =>
      AppDatabase(driftDatabase(name: 'pvc_diamond'));

  /// Bump with a written migration step for every schema change.
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(
        'CREATE TABLE workshop_catalogue (id INTEGER PRIMARY KEY CHECK(id = 1), json TEXT NOT NULL)',
      );
    },
    onUpgrade: (m, from, to) async {
      if (from == 1 && to == 2) {
        await customStatement(
          'CREATE TABLE workshop_catalogue (id INTEGER PRIMARY KEY CHECK(id = 1), json TEXT NOT NULL)',
        );
      } else {
        throw UnsupportedError('No migration from schema $from to $to.');
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
