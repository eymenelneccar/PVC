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

/// A saved split (C13). [layoutJson] holds the proportions and openings of
/// one design: no system, no customer and no quantity. Applied on whichever
/// system is active when the template is used.
class LayoutTemplates extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get layoutJson => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

/// Immutable issued quote versions; only soft deletion is mutable.
class SavedQuotes extends Table {
  TextColumn get id => text()();
  TextColumn get rootId => text()();
  IntColumn get version => integer()();
  IntColumn get designId => integer()();
  TextColumn get inputJson => text()();
  TextColumn get resultJson => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
  @override
  List<Set<Column>> get uniqueKeys => [
    {rootId, version},
  ];
}

@DriftDatabase(tables: [SavedDesigns, LayoutTemplates, SavedQuotes])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// The on-device database (Windows, Android, iOS). Not used on web.
  factory AppDatabase.device() =>
      AppDatabase(driftDatabase(name: 'pvc_diamond'));

  /// Bump with a written migration step for every schema change.
  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(
        'CREATE TABLE workshop_catalogue (id INTEGER PRIMARY KEY CHECK(id = 1), json TEXT NOT NULL)',
      );
      await _createProductionTables();
    },
    onUpgrade: (m, from, to) async {
      if (from < 1 || to > 5 || from >= to) {
        throw UnsupportedError('No migration from schema $from to $to.');
      }
      if (from < 2 && to >= 2) {
        await customStatement(
          'CREATE TABLE workshop_catalogue (id INTEGER PRIMARY KEY CHECK(id = 1), json TEXT NOT NULL)',
        );
      }
      if (from < 3 && to >= 3) await _createProductionTables();
      if (from < 4 && to >= 4) await m.createTable(layoutTemplates);
      if (from < 5 && to >= 5) await m.createTable(savedQuotes);
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
  Future<void> _createProductionTables() async {
    await customStatement(
      'CREATE TABLE workshop_records (key TEXT PRIMARY KEY, json TEXT NOT NULL)',
    );
    await customStatement(
      'CREATE TABLE stock_offcuts (id TEXT PRIMARY KEY, json TEXT NOT NULL, source TEXT NOT NULL, consumed_by INTEGER REFERENCES cut_jobs(id))',
    );
    await customStatement(
      "CREATE TABLE cut_jobs (id INTEGER PRIMARY KEY AUTOINCREMENT, signature TEXT NOT NULL UNIQUE, payload TEXT NOT NULL, checked TEXT NOT NULL DEFAULT '[]', confirmed INTEGER NOT NULL DEFAULT 0 CHECK(confirmed IN (0,1)))",
    );
  }
}
