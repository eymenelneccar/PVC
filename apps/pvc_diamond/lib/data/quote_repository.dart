import 'dart:convert';
import 'dart:math';
import 'package:drift/drift.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'database.dart';
import 'production_repository.dart';
import 'pricing_models.dart';

String newUuid() {
  final r = Random.secure();
  final b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 15) | 64;
  b[8] = (b[8] & 63) | 128;
  final s = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

class IssuedQuote {
  IssuedQuote(this.row)
    : input = QuoteInput.fromJson(
        Map<String, Object?>.from(jsonDecode(row.inputJson) as Map),
      ),
      result = quoteRead(jsonDecode(row.resultJson));
  final SavedQuote row;
  final QuoteInput input;
  final Quote result;
  DateTime get expiresAt => row.createdAt.add(
    Duration(days: decimalInput(input.fields['validDays'], 0, 'مدة الصلاحية')!),
  );
}

class QuoteRepository {
  QuoteRepository(this.db, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() clock;
  Future<Fields> settings() async {
    final value = await ProductionRepository(db).record('pricing_settings');
    return {...pricingDefaults(), if (value != null) ...readFields(value)};
  }

  Future<void> saveSettings(Fields fields) async {
    validatePricingSettings(fields);
    final old = await settings();
    final f = {...fields};
    final rate = decimalInput(f['rate'], 3, 'سعر الصرف', optional: true);
    final oldRate = decimalInput(old['rate'], 3, 'سعر الصرف', optional: true);
    if (rate == null) {
      f.remove('rateUpdatedAt');
    } else {
      f['rate'] = '${rate ~/ 1000}.${(rate % 1000).toString().padLeft(3, '0')}';
      f['rateUpdatedAt'] = oldRate == rate && old['rateUpdatedAt'] != null
          ? old['rateUpdatedAt']!
          : clock().toUtc().toIso8601String();
    }
    await ProductionRepository(db).putRecord('pricing_settings', f);
  }

  Future<List<IssuedQuote>> list(int designId) async => [
    for (final row
        in await (db.select(db.savedQuotes)
              ..where((t) => t.designId.equals(designId) & t.deletedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm.desc(t.createdAt),
                (t) => OrderingTerm.desc(t.version),
              ]))
            .get())
      IssuedQuote(row),
  ];
  Future<IssuedQuote> issue(
    int designId,
    QuoteInput input, {
    String? rootId,
  }) async {
    if ((input.fields['number'] ?? '').trim().isEmpty ||
        (input.fields['customer'] ?? '').trim().isEmpty ||
        (input.fields['workshop'] ?? '').trim().isEmpty) {
      throw const FormatException('أدخل رقم العرض واسم الزبون وبيانات الورشة.');
    }
    final days = decimalInput(input.fields['validDays'], 0, 'مدة الصلاحية')!;
    if (days <= 0 || days > 3650) {
      throw const FormatException('أدخل مدة صلاحية صحيحة.');
    }
    final result = input
        .calculate(); // The only pricing calculation, never on read.
    amountInArabicWords(
      result.total,
    ); // Refuse amounts outside tafqeet's supported range.
    return db.transaction(() async {
      final previous = rootId == null
          ? <SavedQuote>[]
          : await (db.select(
              db.savedQuotes,
            )..where((t) => t.rootId.equals(rootId))).get();
      if (rootId != null &&
          (previous.isEmpty || previous.any((q) => q.designId != designId))) {
        throw const FormatException('سلسلة نسخ العرض غير موجودة لهذا التصميم.');
      }
      final id = newUuid();
      final root = rootId ?? id;
      final version = previous.isEmpty
          ? 1
          : previous.map((q) => q.version).reduce(max) + 1;
      final now = clock().toUtc();
      final row = SavedQuotesCompanion.insert(
        id: id,
        rootId: root,
        version: version,
        designId: designId,
        inputJson: jsonEncode(input.toJson()),
        resultJson: jsonEncode(quoteJson(result)),
        createdAt: now,
        updatedAt: now,
      );
      await db.into(db.savedQuotes).insert(row);
      return IssuedQuote(
        await (db.select(
          db.savedQuotes,
        )..where((t) => t.id.equals(id))).getSingle(),
      );
    });
  }

  Future<void> softDelete(String id) =>
      (db.update(db.savedQuotes)..where((t) => t.id.equals(id))).write(
        SavedQuotesCompanion(
          deletedAt: Value(clock().toUtc()),
          updatedAt: Value(clock().toUtc()),
        ),
      );
  Future<List<Map<String, Object?>>> exportRows() async => [
    for (final r in await db.select(db.savedQuotes).get())
      {
        'id': r.id,
        'rootId': r.rootId,
        'version': r.version,
        'designId': r.designId,
        'input': jsonDecode(r.inputJson),
        'result': jsonDecode(r.resultJson),
        'createdAt': r.createdAt.toUtc().toIso8601String(),
        'updatedAt': r.updatedAt.toUtc().toIso8601String(),
        'deletedAt': r.deletedAt?.toUtc().toIso8601String(),
      },
  ];
  static List<SavedQuotesCompanion> parseRows(Object? raw) {
    try {
      if (raw is! List) throw const FormatException('Missing quotes');
      final ids = <String>{};
      final versions = <String>{};
      final uuid = RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$');
      return [
        for (final v in raw)
          (() {
            final j = v as Map;
            final id = j['id'] as String;
            final root = j['rootId'] as String;
            final version = j['version'] as int;
            final design = j['designId'] as int;
            if (!uuid.hasMatch(id) ||
                !uuid.hasMatch(root) ||
                !ids.add(id) ||
                version <= 0 ||
                design <= 0 ||
                !versions.add('$root:$version')) {
              throw const FormatException('Invalid quote identity');
            }
            final input = QuoteInput.fromJson(
              Map<String, Object?>.from(j['input'] as Map),
            );
            final result = quoteRead(j['result']);
            if (input.fields['currency'] != result.currency.name ||
                (input.fields['number'] ?? '').trim().isEmpty ||
                (input.fields['customer'] ?? '').trim().isEmpty ||
                (input.fields['workshop'] ?? '').trim().isEmpty) {
              throw const FormatException('Invalid quote envelope');
            }
            final created = DateTime.parse(j['createdAt'] as String);
            final updated = DateTime.parse(j['updatedAt'] as String);
            final days = decimalInput(
              input.fields['validDays'],
              0,
              'مدة الصلاحية',
            )!;
            if (days <= 0 || days > 3650 || updated.isBefore(created)) {
              throw const FormatException('Invalid quote dates');
            }
            amountInArabicWords(result.total);
            return SavedQuotesCompanion.insert(
              id: id,
              rootId: root,
              version: version,
              designId: design,
              inputJson: jsonEncode(input.toJson()),
              resultJson: jsonEncode(quoteJson(result)),
              createdAt: created,
              updatedAt: updated,
              deletedAt: Value(
                j['deletedAt'] == null
                    ? null
                    : DateTime.parse(j['deletedAt'] as String),
              ),
            );
          })(),
      ];
    } catch (_) {
      throw const FormatException('بيانات عروض الأسعار غير صالحة.');
    }
  }

  Future<void> restoreRows(List<SavedQuotesCompanion> rows) async {
    await db.delete(db.savedQuotes).go();
    await db.batch((b) => b.insertAll(db.savedQuotes, rows));
  }
}
