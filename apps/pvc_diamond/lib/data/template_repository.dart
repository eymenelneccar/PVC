import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../features/designer/design_state.dart';
import 'database.dart';

/// One saved split (C13): the column/row proportions and openings of a design,
/// without its system, customer or quantity. It is applied on the system that
/// is active at that moment, never on the one it was saved from.
class DesignTemplate {
  DesignTemplate({
    required this.name,
    required this.widthMm,
    required this.heightMm,
    required List<TemplateColumn> columns,
  }) : columns = List.unmodifiable(columns) {
    _check(this);
  }

  /// The split of [design] as a template, at the design's own size.
  factory DesignTemplate.fromDesign(String name, GridWindowDesign design) =>
      DesignTemplate(
        name: name,
        widthMm: design.widthMm,
        heightMm: design.heightMm,
        columns: [
          for (final c in design.columns)
            TemplateColumn(
              widthMm: c.widthMm,
              rows: [
                for (final r in c.rows)
                  TemplateRow(heightMm: r.heightMm, opening: r.opening),
              ],
            ),
        ],
      );

  final String name;

  /// Size the proportions were saved at; only used as the default when the
  /// template is applied to a new window.
  final int widthMm;
  final int heightMm;
  final List<TemplateColumn> columns;

  int get columnCount => columns.length;

  /// Row counts per column, top to bottom.
  List<int> get rowCounts => [for (final c in columns) c.rows.length];

  int get maxRows => rowCounts.fold(0, (m, n) => n > m ? n : m);

  Set<OpeningMode> get openings => {
    for (final c in columns)
      for (final r in c.rows) r.opening,
  };

  Map<String, Object?> toJson() => {
    'version': 1,
    'name': name,
    'widthMm': widthMm,
    'heightMm': heightMm,
    'columns': [
      for (final c in columns)
        {
          'widthMm': c.widthMm,
          'rows': [
            for (final r in c.rows)
              {'heightMm': r.heightMm, 'opening': r.opening.name},
          ],
        },
    ],
  };

  /// Strict decoder: a stored or restored template is either fully valid or
  /// rejected, so a broken row can never reach the editor.
  static DesignTemplate fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('Template is not a JSON object.');
    }
    if (json['version'] != 1) {
      throw const FormatException('Unknown template version.');
    }
    Object? field(String key) {
      if (!json.containsKey(key)) {
        throw FormatException('Template is missing "$key".');
      }
      return json[key];
    }

    int positive(String key) {
      final v = field(key);
      if (v is! int || v <= 0) {
        throw FormatException('Template "$key" must be a positive integer.');
      }
      return v;
    }

    final rawName = field('name');
    if (rawName is! String) {
      throw const FormatException('Template "name" must be text.');
    }
    final name = rawName;
    final rawColumns = field('columns');
    if (rawColumns is! List) {
      throw const FormatException('Template "columns" must be a list.');
    }
    final columns = <TemplateColumn>[];
    for (final c in rawColumns) {
      if (c is! Map<String, Object?>) {
        throw const FormatException('Template column must be an object.');
      }
      final rowsJson = c['rows'];
      if (rowsJson is! List) {
        throw const FormatException('Template column "rows" must be a list.');
      }
      final rows = <TemplateRow>[];
      for (final r in rowsJson) {
        if (r is! Map<String, Object?>) {
          throw const FormatException('Template row must be an object.');
        }
        final height = r['heightMm'];
        final opening = r['opening'];
        final mode = OpeningMode.values
            .where((m) => m.name == opening)
            .firstOrNull;
        if (height is! int || height <= 0 || mode == null) {
          throw const FormatException('Template row is invalid.');
        }
        rows.add(TemplateRow(heightMm: height, opening: mode));
      }
      final width = c['widthMm'];
      if (width is! int || width <= 0) {
        throw const FormatException('Template column width is invalid.');
      }
      columns.add(TemplateColumn(widthMm: width, rows: rows));
    }
    return DesignTemplate(
      name: name,
      widthMm: positive('widthMm'),
      heightMm: positive('heightMm'),
      columns: columns,
    );
  }

  /// Splits [widthMm] × [heightMm] by this template's proportions. The last
  /// column and the last row of each column take the rounding remainder, so
  /// the sums always equal the requested size exactly. Returns an Arabic error
  /// instead of producing a cell below [minSpanMm].
  (ResolvedLayout?, String?) layoutAt({
    required int widthMm,
    required int heightMm,
    required int quantity,
  }) {
    final widths = _proportionalSplit(widthMm, [
      for (final c in columns) c.widthMm,
    ]);
    final heights = [
      for (final c in columns)
        _proportionalSplit(heightMm, [for (final r in c.rows) r.heightMm]),
    ];
    for (final w in widths) {
      if (w < minSpanMm) {
        return (
          null,
          'القالب لا يناسب العرض ${formatLength(widthMm)} ${unitLabel()}: '
              'أقل عرض للعمود ${formatLength(minSpanMm)} ${unitLabel()}.',
        );
      }
    }
    for (final (i, col) in heights.indexed) {
      for (final h in col) {
        if (h < minSpanMm) {
          return (
            null,
            'القالب لا يناسب الارتفاع ${formatLength(heightMm)} ${unitLabel()}: '
                'أقل ارتفاع للخانة ${formatLength(minSpanMm)} '
                '${unitLabel()} (العمود ${i + 1}).',
          );
        }
      }
    }
    if (widths.length > maxColumns) {
      return (null, 'القالب فيه أكثر من $maxColumns أعمدة.');
    }
    for (final col in heights) {
      if (col.length > maxRowsPerColumn) {
        return (null, 'القالب فيه أكثر من $maxRowsPerColumn صفوف في العمود.');
      }
    }
    return (
      ResolvedLayout(
        widthMm: widthMm,
        heightMm: heightMm,
        quantity: quantity,
        columnWidths: widths,
        rowHeights: heights,
        openings: [
          for (final c in columns) [for (final r in c.rows) r.opening],
        ],
      ),
      null,
    );
  }

  static List<int> _proportionalSplit(int total, List<int> parts) {
    final source = parts.fold(0, (s, v) => s + v);
    if (source <= 0) return const [];
    final out = <int>[];
    for (final (i, v) in parts.indexed) {
      if (i == parts.length - 1) {
        out.add(total - out.fold(0, (s, p) => s + p));
      } else {
        out.add((total * v / source).round());
      }
    }
    return out;
  }

  static void _check(DesignTemplate t) {
    if (t.name.trim().isEmpty || t.name.trim().length > 120) {
      throw ArgumentError.value(t.name, 'name', 'Must be 1–120 characters.');
    }
    if (t.widthMm <= 0 || t.heightMm <= 0) {
      throw ArgumentError('Template size must be positive millimetres.');
    }
    if (t.columns.isEmpty) {
      throw ArgumentError('A template needs at least one column.');
    }
    if (t.columns.length > maxColumns) {
      throw ArgumentError('A template has at most $maxColumns columns.');
    }
    final widthSum = t.columns.fold(0, (s, c) => s + c.widthMm);
    if (widthSum != t.widthMm) {
      throw ArgumentError('Template column widths do not sum to its width.');
    }
    for (final c in t.columns) {
      if (c.widthMm <= 0 || c.rows.isEmpty) {
        throw ArgumentError('Template column is empty or not positive.');
      }
      if (c.rows.length > maxRowsPerColumn) {
        throw ArgumentError(
          'A template column has at most $maxRowsPerColumn rows.',
        );
      }
      final heightSum = c.rows.fold(0, (s, r) => s + r.heightMm);
      if (heightSum != t.heightMm) {
        throw ArgumentError('Template row heights do not sum to its height.');
      }
    }
  }
}

class TemplateColumn {
  TemplateColumn({required this.widthMm, required List<TemplateRow> rows})
    : rows = List.unmodifiable(rows);
  final int widthMm;
  final List<TemplateRow> rows;
}

class TemplateRow {
  const TemplateRow({required this.heightMm, required this.opening});
  final int heightMm;
  final OpeningMode opening;
}

/// One stored template row.
class StoredTemplate {
  const StoredTemplate({
    required this.id,
    required this.template,
    required this.createdAt,
    required this.updatedAt,
  });
  final int id;
  final DesignTemplate template;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Durable templates. Every read is validated through [DesignTemplate].
class TemplateRepository {
  TemplateRepository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final DateTime Function() _clock;

  Future<int> create(DesignTemplate template) => db
      .into(db.layoutTemplates)
      .insert(
        LayoutTemplatesCompanion.insert(
          name: template.name.trim(),
          layoutJson: jsonEncode(template.toJson()),
          createdAt: _clock(),
          updatedAt: _clock(),
        ),
      );

  Future<void> rename(int id, String name) async {
    final t = name.trim();
    if (t.isEmpty || t.length > 120) {
      throw ArgumentError.value(name, 'name', 'Must be 1–120 characters.');
    }
    final row = await (db.select(
      db.layoutTemplates,
    )..where((x) => x.id.equals(id))).getSingleOrNull();
    if (row == null) throw StateError('Template $id not found.');
    // The name lives in the column and in the stored JSON; keep both equal.
    final old = DesignTemplate.fromJson(jsonDecode(row.layoutJson));
    final next = DesignTemplate(
      name: t,
      widthMm: old.widthMm,
      heightMm: old.heightMm,
      columns: old.columns,
    );
    await (db.update(db.layoutTemplates)..where((x) => x.id.equals(id))).write(
      LayoutTemplatesCompanion(
        name: Value(t),
        layoutJson: Value(jsonEncode(next.toJson())),
        updatedAt: Value(_clock()),
      ),
    );
  }

  Future<void> delete(int id) =>
      (db.delete(db.layoutTemplates)..where((x) => x.id.equals(id))).go();

  Future<List<StoredTemplate>> list() async {
    final rows =
        await (db.select(db.layoutTemplates)..orderBy([
              (x) => OrderingTerm.desc(x.updatedAt),
              (x) => OrderingTerm.desc(x.id),
            ]))
            .get();
    return [
      for (final r in rows)
        StoredTemplate(
          id: r.id,
          template: DesignTemplate.fromJson(jsonDecode(r.layoutJson)),
          createdAt: r.createdAt,
          updatedAt: r.updatedAt,
        ),
    ];
  }

  /// Rows for the backup file, oldest first.
  Future<List<Map<String, Object?>>> exportRows() async {
    final rows = await (db.select(
      db.layoutTemplates,
    )..orderBy([(x) => OrderingTerm.asc(x.id)])).get();
    return [
      for (final r in rows)
        {
          'id': r.id,
          'name': r.name,
          'template': jsonDecode(r.layoutJson),
          'createdAt': r.createdAt.toUtc().toIso8601String(),
          'updatedAt': r.updatedAt.toUtc().toIso8601String(),
        },
    ];
  }

  /// Replaces every template with [rows] (already validated by the caller).
  /// Runs inside the caller's transaction.
  Future<void> restoreRows(List<Map<String, Object?>> rows) async {
    await db.delete(db.layoutTemplates).go();
    await db.batch(
      (b) => b.insertAll(db.layoutTemplates, [
        for (final r in rows)
          LayoutTemplatesCompanion.insert(
            id: Value(r['id']! as int),
            name: r['name']! as String,
            layoutJson: jsonEncode(r['template']),
            createdAt: r['createdAt']! as DateTime,
            updatedAt: r['updatedAt']! as DateTime,
          ),
      ]),
    );
  }

  /// Validates one backup row; throws [FormatException] naming the row.
  static ({
    int id,
    String name,
    DesignTemplate template,
    DateTime createdAt,
    DateTime updatedAt,
  })
  parseRow(Object? raw, int index) {
    if (raw is! Map<String, Object?>) {
      throw FormatException('Backup template #$index is not an object.');
    }
    final id = raw['id'];
    final name = raw['name'];
    final created = raw['createdAt'];
    final updated = raw['updatedAt'];
    if (id is! int ||
        id <= 0 ||
        name is! String ||
        name.trim().isEmpty ||
        name.trim().length > 120 ||
        created is! String ||
        updated is! String) {
      throw FormatException('Backup template #$index is incomplete.');
    }
    final template = DesignTemplate.fromJson(raw['template']);
    if (template.name != name.trim()) {
      throw FormatException('Backup template #$index name differs.');
    }
    return (
      id: id,
      name: name.trim(),
      template: template,
      createdAt: DateTime.parse(created),
      updatedAt: DateTime.parse(updated),
    );
  }
}
