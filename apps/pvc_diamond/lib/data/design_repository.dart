import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'database.dart';

/// Summary row for lists; open the full snapshot with [DesignRepository.load].
class DesignSummary {
  const DesignSummary({
    required this.id,
    required this.title,
    required this.systemName,
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
    required this.hasResult,
    required this.updatedAt,
  });

  final int id;
  final String title;
  final String systemName;
  final int widthMm;
  final int heightMm;
  final int quantity;
  final bool hasResult;
  final DateTime updatedAt;
}

/// Durable storage of design snapshots. Everything goes through the engine's
/// strict JSON contract, so a stored row can always be validated on read.
class DesignRepository {
  DesignRepository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final DateTime Function() _clock;

  static String encode(DesignSnapshot s) => jsonEncode(s.toJson());

  static DesignSnapshot decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Stored design is not valid JSON.');
    }
    if (json is! Map<String, Object?>) {
      throw const FormatException('Stored design is not a JSON object.');
    }
    return DesignSnapshot.fromJson(json);
  }

  SavedDesignsCompanion _row(String title, DesignSnapshot s, DateTime now) =>
      SavedDesignsCompanion(
        title: Value(title.trim()),
        snapshotJson: Value(encode(s)),
        contractVersion: const Value(engineContractVersion),
        systemId: Value(s.system.reference.id),
        systemVersion: Value(s.system.reference.version),
        widthMm: Value(s.design.widthMm),
        heightMm: Value(s.design.heightMm),
        quantity: Value(s.design.quantity),
        hasResult: Value(s.result != null),
        updatedAt: Value(now),
      );

  /// Creates a new saved design and returns its id.
  Future<int> create(String title, DesignSnapshot snapshot) {
    _checkTitle(title);
    final now = _clock();
    return db
        .into(db.savedDesigns)
        .insert(_row(title, snapshot, now).copyWith(createdAt: Value(now)));
  }

  /// Overwrites an existing design. Throws [StateError] if it no longer exists.
  Future<void> update(int id, String title, DesignSnapshot snapshot) async {
    _checkTitle(title);
    final count = await (db.update(
      db.savedDesigns,
    )..where((t) => t.id.equals(id))).write(_row(title, snapshot, _clock()));
    if (count != 1) throw StateError('Design $id not found.');
  }

  Future<void> rename(int id, String title) async {
    _checkTitle(title);
    final count =
        await (db.update(db.savedDesigns)..where((t) => t.id.equals(id))).write(
          SavedDesignsCompanion(
            title: Value(title.trim()),
            updatedAt: Value(_clock()),
          ),
        );
    if (count != 1) throw StateError('Design $id not found.');
  }

  Future<void> delete(int id) =>
      (db.delete(db.savedDesigns)..where((t) => t.id.equals(id))).go();

  Future<List<DesignSummary>> list() async {
    final rows =
        await (db.select(db.savedDesigns)..orderBy([
              (t) => OrderingTerm.desc(t.updatedAt),
              (t) => OrderingTerm.desc(t.id),
            ]))
            .get();
    return [
      for (final r in rows)
        DesignSummary(
          id: r.id,
          title: r.title,
          systemName: '${r.systemId}@${r.systemVersion}',
          widthMm: r.widthMm,
          heightMm: r.heightMm,
          quantity: r.quantity,
          hasResult: r.hasResult,
          updatedAt: r.updatedAt,
        ),
    ];
  }

  /// Loads and strictly validates a stored snapshot.
  Future<(String, DesignSnapshot)> load(int id) async {
    final row = await (db.select(
      db.savedDesigns,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) throw StateError('Design $id not found.');
    return (row.title, decode(row.snapshotJson));
  }

  /// All rows for backup, oldest first, as raw stored values.
  Future<List<SavedDesign>> allRows() => (db.select(
    db.savedDesigns,
  )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();

  static void _checkTitle(String title) {
    final t = title.trim();
    if (t.isEmpty || t.length > 120) {
      throw ArgumentError.value(title, 'title', 'Must be 1–120 characters.');
    }
  }
}
