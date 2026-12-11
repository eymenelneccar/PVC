import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'appointments.dart';
import 'design_preview.dart';
import 'device_settings.dart';
import 'measurement_repository.dart';
import 'stock_repository.dart';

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

/// A customer of the workshop (plan #16).
class Customers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get phone => text().withLength(max: 40)();
  TextColumn get address => text().withLength(max: 200)();
  TextColumn get notes => text().withLength(max: 1000)();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

/// A customer's order (plan #18): several saved designs quoted and cut
/// together. [stage] is one of [orderStages].
class Orders extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get customerId => integer().references(Customers, #id)();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  TextColumn get stage => text()();
  TextColumn get notes => text().withLength(max: 1000)();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

/// One saved design in an order, with where it goes («صالون»).
class OrderItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get orderId =>
      integer().references(Orders, #id, onDelete: KeyAction.cascade)();
  IntColumn get designId => integer().references(SavedDesigns, #id)();
  IntColumn get position => integer()();
  TextColumn get location => text().withLength(max: 120)();
  @override
  List<Set<Column>> get uniqueKeys => [
    {orderId, designId},
  ];
}

/// Immutable issued quotes for a whole order; only soft deletion is mutable.
class OrderQuotes extends Table {
  TextColumn get id => text()();
  TextColumn get rootId => text()();
  IntColumn get version => integer()();
  IntColumn get orderId => integer()();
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

/// The amount agreed for an order when no order quote was issued (#95).
/// Append-only: the latest row is the agreed total.
class OrderAgreedTotals extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get orderId => integer().references(Orders, #id)();
  TextColumn get currency => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get note => text().withLength(max: 500)();
  DateTimeColumn get createdAt => dateTime()();
}

/// Money received for an order, or the reversal of an earlier receipt
/// (#95–#97). Append-only: a mistake is cancelled by a reversal row, never
/// edited or deleted. Only the cheque status fields change later.
///
/// [appliedMinor] is the amount in [orderCurrency], converted once at
/// [rateMilli] (liras per dollar × 1000) when the receipt was taken.
class OrderReceipts extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get serial => integer().unique()();
  IntColumn get orderId => integer().references(Orders, #id)();
  TextColumn get kind => text()();
  IntColumn get reversesId =>
      integer().nullable().unique().references(OrderReceipts, #id)();
  DateTimeColumn get date => dateTime()();
  TextColumn get currency => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get orderCurrency => text()();
  IntColumn get appliedMinor => integer()();
  IntColumn get rateMilli => integer().nullable()();
  TextColumn get method => text()();
  TextColumn get chequeNumber => text().withLength(max: 60)();
  TextColumn get chequeBank => text().withLength(max: 120)();
  DateTimeColumn get chequeDue => dateTime().nullable()();
  TextColumn get chequeStatus => text().nullable()();
  DateTimeColumn get chequeStatusAt => dateTime().nullable()();
  TextColumn get note => text().withLength(max: 500)();
  DateTimeColumn get createdAt => dateTime()();
}

/// Owner-only costs of an order (#100): transport, installation labour...
/// Append-only like [OrderReceipts]. Never shown on customer documents.
class OrderExpenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get orderId => integer().references(Orders, #id)();
  TextColumn get kind => text()();
  IntColumn get reversesId =>
      integer().nullable().unique().references(OrderExpenses, #id)();
  DateTimeColumn get date => dateTime()();
  TextColumn get description => text().withLength(min: 1, max: 200)();
  TextColumn get currency => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get orderCurrency => text()();
  IntColumn get appliedMinor => integer()();
  IntColumn get rateMilli => integer().nullable()();
  TextColumn get note => text().withLength(max: 500)();
  DateTimeColumn get createdAt => dateTime()();
}

/// Order stages in workflow order (plan #81).
const orderStages = ['quote', 'approved', 'production', 'installed', 'closed'];

@DriftDatabase(
  tables: [
    SavedDesigns,
    LayoutTemplates,
    SavedQuotes,
    Customers,
    Orders,
    OrderItems,
    OrderQuotes,
    OrderAgreedTotals,
    OrderReceipts,
    OrderExpenses,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// The on-device database (Windows, Android, iOS). Not used on web.
  factory AppDatabase.device() =>
      AppDatabase(driftDatabase(name: 'pvc_diamond'));

  /// Bump with a written migration step for every schema change.
  @override
  int get schemaVersion => 11;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(
        'CREATE TABLE workshop_catalogue (id INTEGER PRIMARY KEY CHECK(id = 1), json TEXT NOT NULL)',
      );
      await _createProductionTables();
      await StockRepository.createTables(this);
      await _createVersion8Tables();
      await _createVersion9Tables();
      await _createVersion10Tables();
      await StockRepository.createVersion11Tables(this);
    },
    onUpgrade: (m, from, to) async {
      if (from < 1 || to > 11 || from >= to) {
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
      if (from < 6 && to >= 6) {
        await m.createTable(customers);
        await m.createTable(orders);
        await m.createTable(orderItems);
        await m.createTable(orderQuotes);
      }
      if (from < 7 && to >= 7) {
        await m.createTable(orderAgreedTotals);
        await m.createTable(orderReceipts);
        await m.createTable(orderExpenses);
        await StockRepository.createTables(this);
      }
      if (from < 8 && to >= 8) await _createVersion8Tables();
      if (from < 9 && to >= 9) await _createVersion9Tables();
      if (from < 10 && to >= 10) await _createVersion10Tables();
      if (from < 11 && to >= 11) {
        await StockRepository.createVersion11Tables(this);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Schema 8 (AGENT-013) only ADDS tables: device-only settings (never in
  /// backups: owner PIN hash, unit toggle, automatic backup state).
  Future<void> _createVersion8Tables() async {
    await DeviceSettings.createTable(this);
    await MeasurementRepository.createTable(this);
  }

  /// Schema 9 (AGENT-015 part A) only ADDS a table: the coloured preview
  /// settings of each saved design (display only).
  Future<void> _createVersion9Tables() async {
    await DesignPreviewRepository.createTable(this);
  }

  /// Schema 10 (AGENT-015 part B) only ADDS a table: the measuring,
  /// delivery and installation appointments of the orders.
  Future<void> _createVersion10Tables() async {
    await AppointmentRepository.createTable(this);
  }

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
