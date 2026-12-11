import 'quote_repository.dart';
import 'order_repository.dart';
import 'order_quote_repository.dart';
import 'finance_repository.dart';
import 'production_repository.dart';
import 'stock_repository.dart';
import 'measurement_repository.dart';
import 'appointments.dart';
import 'design_preview.dart';
import 'template_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:pvc_engine/pvc_engine.dart';
import 'catalogue_repository.dart';
import 'catalogue_import.dart' show PriceList;
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import 'database.dart';
import 'design_repository.dart';

const backupFormat = 'pvc-diamond-backup';

/// 5 adds immutable issued quotes; 6 adds customers, orders and order
/// quotes; 7 adds order money (agreed totals, receipts, expenses) and stock
/// (purchase invoices, ledger movements, minimums). Files of versions 1–5
/// still restore only when no orders exist (their design ids may not match
/// the orders); files of versions 1–6 only when no order money and no stock
/// rows exist (they would be orphaned or wiped). 8 adds site measurement
/// sheets with their photos (base64, each at most 2 MB, 3 per line); files
/// of versions 1–7 restore only when no measurement sheet exists. 9 may
/// hold the imported price list (workshop record `price_list`, AGENT-014),
/// which older apps would refuse as an unknown record; restoring a file of
/// versions 1–8 keeps the price list already on the device. 10 adds the
/// coloured preview settings of the designs (`previews`: settings and the
/// background photos they use, base64, same limits as measurement photos);
/// a file of versions 1–9 restores with no preview settings (display only:
/// the designs fall back to white on a plain wall). 11 adds the order
/// appointments (`appointments`); files of versions 1–10 restore only when
/// no appointment exists (restoring them would delete the appointments).
/// 12 adds cancelled purchase invoices (`stock.cancellations`, AGENT-016);
/// a file of versions 7–11 has none (its stock replaces the device's).
const backupFormatVersion = 12;

/// One backup file on disk.
class BackupFile {
  const BackupFile(this.path, this.createdAt, this.designCount);
  final String path;
  final DateTime createdAt;
  final int designCount;
  String get name => p.basename(path);
}

/// JSON backups of all saved designs.
///
/// Writing is atomic (temp file, flush, rename). Restoring validates EVERY
/// design through the engine's strict decoder before touching the database,
/// takes an automatic safety backup first, and replaces all rows in one
/// transaction, so a bad file never leaves a half-restored database.
///
/// Not yet: encryption (roadmap A2 follow-up). Files are plain JSON.
class BackupService {
  BackupService(
    this.repository,
    this.directory, {
    DateTime Function()? clock,
    Directory? photos,
    this.appVersion,
  }) : _clock = clock ?? DateTime.now,
       photos =
           photos ?? Directory(p.join(p.dirname(directory.path), 'photos'));

  final DesignRepository repository;
  final Directory directory;

  /// Where measurement photos live (next to the backups folder by default).
  final Directory photos;
  final DateTime Function() _clock;

  /// `1.0.0+1`, written into every backup as `appVersion` so a file tells
  /// which app made it. Informational only: restoring never reads it.
  final String? appVersion;

  AppDatabase get _db => repository.db;
  MeasurementRepository get measurements =>
      MeasurementRepository(_db, photos: photos);
  DesignPreviewRepository get previews =>
      DesignPreviewRepository(_db, photos: photos);

  /// Writes a backup named `<label>-<UTC stamp>.json`. With [background],
  /// the JSON is encoded on another isolate so a large file (photos) does
  /// not stall the screen; the automatic backup uses it.
  Future<BackupFile> create({
    String label = 'backup',
    bool background = false,
  }) async {
    final now = _clock().toUtc();
    final doc = await _db.transaction(() async {
      final rows = await repository.allRows();
      return {
        'format': backupFormat,
        'version': backupFormatVersion,
        'createdAt': now.toIso8601String(),
        'appVersion': ?appVersion,
        'catalogue': (await CatalogueRepository(_db).load()).toJson(),
        'production': await ProductionRepository(_db).exportState(),
        'templates': await TemplateRepository(_db).exportRows(),
        'quotes': await QuoteRepository(_db).exportRows(),
        'orders': await OrderRepository(_db).exportRows(),
        'orderQuotes': await OrderQuoteRepository(_db).exportRows(),
        'finance': await FinanceRepository(_db).exportRows(),
        'stock': await StockRepository(_db).exportRows(),
        'measurements': await measurements.exportRows(),
        'previews': await previews.exportRows(),
        'appointments': await AppointmentRepository(_db).exportRows(),
        'designs': [
          for (final r in rows)
            {
              'id': r.id,
              'title': r.title,
              'createdAt': r.createdAt.toUtc().toIso8601String(),
              'updatedAt': r.updatedAt.toUtc().toIso8601String(),
              'snapshot': jsonDecode(r.snapshotJson),
            },
        ],
      };
    });
    await directory.create(recursive: true);
    final stamp = now
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    var target = File(p.join(directory.path, '$label-$stamp.json'));
    for (var i = 2; await target.exists(); i++) {
      target = File(p.join(directory.path, '$label-$stamp-$i.json'));
    }
    final temp = File('${target.path}.tmp');
    final text = background ? await _encodeOnIsolate(doc) : _encode(doc);
    await temp.writeAsString(text, flush: true);
    await temp.rename(target.path);
    return BackupFile(target.path, now, (doc['designs'] as List).length);
  }

  static String _encode(Object doc) =>
      const JsonEncoder.withIndent(' ').convert(doc);

  // Static so the closure sent to the isolate holds only the document.
  static Future<String> _encodeOnIsolate(Object doc) =>
      Isolate.run(() => _encode(doc));

  Future<List<BackupFile>> list() async {
    if (!await directory.exists()) return [];
    final out = <BackupFile>[];
    await for (final e in directory.list()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      try {
        final doc = _parse(await e.readAsString());
        out.add(BackupFile(e.path, DateTime.parse(doc.$1), doc.$2.length));
      } on FormatException {
        // Not a readable backup; skip it in the list.
      }
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  /// Replaces all saved designs with the backup's. Returns the number of
  /// designs restored. Throws [FormatException] (database untouched) if any
  /// part of the file is invalid.
  Future<int> restore(String path) async {
    final text = await File(path).readAsString();
    final (_, designs) = _parse(text);
    final header = jsonDecode(text) as Map<String, Object?>;
    final version = header['version']! as int;
    if (version != 1 && header['catalogue'] is! Map<String, Object?>) {
      throw const FormatException('Missing catalogue');
    }
    final catalogue = version == 1
        ? null
        : WorkshopCatalogue.fromJson(
            header['catalogue'] as Map<String, Object?>,
          );
    Map<String, Object?>? production;
    if (version >= 3) {
      if (header['production'] is! Map<String, Object?>) {
        throw const FormatException('Missing production state');
      }
      production = header['production'] as Map<String, Object?>;
      ProductionRepository.validateState(production);
    }
    // Version 4 adds templates. Older files leave the stored templates alone.
    List<Map<String, Object?>>? templates;
    if (version >= 4) {
      final raw = header['templates'];
      if (raw is! List) throw const FormatException('Missing templates');
      final templateIds = <int>{};
      templates = [];
      for (final (i, r) in raw.indexed) {
        final parsed = TemplateRepository.parseRow(r, i);
        if (!templateIds.add(parsed.id)) {
          throw const FormatException('Invalid template id');
        }
        templates.add({
          'id': parsed.id,
          'name': parsed.name,
          'template': parsed.template.toJson(),
          'createdAt': parsed.createdAt,
          'updatedAt': parsed.updatedAt,
        });
      }
    }
    final quotes = version >= 5
        ? QuoteRepository.parseRows(header['quotes'])
        : null;
    final ids = <int>{};
    final rows = <SavedDesignsCompanion>[];
    for (final (i, d) in designs.indexed) {
      final title = d['title'];
      final created = d['createdAt'];
      final updated = d['updatedAt'];
      final snapshotJson = d['snapshot'];
      if (title is! String ||
          title.trim().isEmpty ||
          title.trim().length > 120 ||
          created is! String ||
          updated is! String ||
          snapshotJson is! Map<String, Object?>) {
        throw FormatException('Backup design #$i is incomplete.');
      }
      final snapshot = DesignRepository.decode(jsonEncode(snapshotJson));
      int? id;
      if (version >= 3) {
        final value = d['id'];
        if (value is! int || value <= 0 || !ids.add(value)) {
          throw const FormatException('Invalid design id');
        }
        id = value;
      }
      rows.add(
        SavedDesignsCompanion.insert(
          id: id == null ? const Value.absent() : Value(id),
          title: title.trim(),
          snapshotJson: DesignRepository.encode(snapshot),
          contractVersion: snapshotJson['contract']! as int,
          systemId: snapshot.system.reference.id,
          systemVersion: snapshot.system.reference.version,
          widthMm: snapshot.design.widthMm,
          heightMm: snapshot.design.heightMm,
          quantity: snapshot.design.quantity,
          hasResult: snapshot.result != null,
          createdAt: DateTime.parse(created),
          updatedAt: DateTime.parse(updated),
        ),
      );
    }
    OrderRows? orderRows;
    List<OrderQuotesCompanion>? orderQuotes;
    if (version >= 6) {
      orderRows = OrderRepository.parseRows(header['orders'], ids);
      orderQuotes = OrderQuoteRepository.parseRows(
        header['orderQuotes'],
        orderRows.orderIds,
      );
    } else if ((await OrderRepository(_db).orders()).isNotEmpty) {
      throw const FormatException(
        'هذه النسخة أقدم من الطلبيات ولا تحتويها؛ استعادتها تحذف ربط الطلبيات بالتصاميم.',
      );
    }
    FinanceRows? financeRows;
    if (version >= 7) {
      financeRows = FinanceRepository.parseRows(
        header['finance'],
        orderRows!.orderIds,
      );
    } else if (!await FinanceRepository(_db).isEmpty()) {
      throw const FormatException(
        'هذه النسخة أقدم من الدفعات ولا تحتويها؛ استعادتها تحذف دفعات الطلبيات.',
      );
    }
    StockRows? stockRows;
    if (version >= 7) {
      stockRows = StockRepository.parseRows(header['stock'], {
        for (final v in production!['jobs']! as List)
          (v as Map<String, Object?>)['id']! as int: (
            v['confirmed'] == true,
            plansFromJson(v['plans']),
          ),
      }, withCancellations: version >= 12);
    } else if (!await StockRepository(_db).isEmpty()) {
      throw const FormatException(
        'هذه النسخة أقدم من المخزن ولا تحتويه؛ استعادتها تحذف حركات المخزن.',
      );
    }
    MeasurementRows? measurementRows;
    if (version >= 8) {
      measurementRows = MeasurementRepository.parseRows(
        header['measurements'],
        customerIds: orderRows!.customerIds,
        orderIds: orderRows.orderIds,
        designIds: ids,
        receiptIds: {
          for (final r in financeRows!.receipts)
            if (r.id.present) r.id.value,
        },
      );
    } else if (!await measurements.isEmpty()) {
      throw const FormatException(
        'هذه النسخة أقدم من أوراق القياس ولا تحتويها؛ استعادتها تحذف أوراق القياس.',
      );
    }
    final previewRows = version >= 10
        ? DesignPreviewRepository.parseRows(
            header['previews'],
            designIds: {
              for (final r in rows)
                if (r.id.present) r.id.value,
            },
          )
        : null;
    List<Map<String, Object?>>? appointmentRows;
    if (version >= 11) {
      appointmentRows = AppointmentRepository.parseRows(
        header['appointments'],
        orderIds: orderRows!.orderIds,
      );
    } else if (!await AppointmentRepository(_db).isEmpty()) {
      throw const FormatException(
        'هذه النسخة أقدم من المواعيد ولا تحتويها؛ استعادتها تحذف مواعيد القياس والتسليم والتركيب.',
      );
    }
    // Files older than 9 cannot hold a price list: keep the current one.
    final keptPrices = version < 9 && production != null
        ? await ProductionRepository(_db).record(PriceList.recordKey)
        : null;
    await create(label: 'before-restore');
    if (measurementRows != null) {
      await measurements.writePhotos(measurementRows);
    }
    if (previewRows != null) await previews.writePhotos(previewRows);
    await _db.transaction(() async {
      await AppointmentRepository(_db).clear();
      await previews.clear();
      await measurements.clear();
      await StockRepository(_db).clear();
      await FinanceRepository(_db).clear();
      await OrderQuoteRepository(_db).clear();
      await OrderRepository(_db).clear();
      await _db.delete(_db.savedDesigns).go();
      await _db.batch((b) => b.insertAll(_db.savedDesigns, rows));
      if (catalogue != null) await CatalogueRepository(_db).save(catalogue);
      if (quotes != null) await QuoteRepository(_db).restoreRows(quotes);
      if (production != null) {
        await ProductionRepository(_db).restoreState(production);
        if (keptPrices != null) {
          await ProductionRepository(
            _db,
          ).putRecord(PriceList.recordKey, keptPrices);
        }
      }
      if (templates != null) {
        await TemplateRepository(_db).restoreRows(templates);
      }
      if (orderRows != null) await OrderRepository(_db).insertRows(orderRows);
      if (orderQuotes != null) {
        await OrderQuoteRepository(_db).insertRows(orderQuotes);
      }
      if (financeRows != null) {
        await FinanceRepository(_db).insertRows(financeRows);
      }
      if (stockRows != null) await StockRepository(_db).insertRows(stockRows);
      if (measurementRows != null) {
        await measurements.insertRows(measurementRows);
      }
      if (previewRows != null) await previews.insertRows(previewRows);
      if (appointmentRows != null) {
        await AppointmentRepository(_db).insertRows(appointmentRows);
      }
    });
    return rows.length;
  }

  static (String, List<Map<String, Object?>>) _parse(String text) {
    final Object? doc;
    try {
      doc = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Backup is not valid JSON.');
    }
    final version = doc is Map<String, Object?> ? doc['version'] : null;
    if (doc is! Map<String, Object?> ||
        doc['format'] != backupFormat ||
        version is! int ||
        version < 1 ||
        version > backupFormatVersion) {
      throw const FormatException(
        'Not a PVC DIAMOND backup (or newer version).',
      );
    }
    final created = doc['createdAt'];
    final designs = doc['designs'];
    if (created is! String || designs is! List<Object?>) {
      throw const FormatException('Backup header is incomplete.');
    }
    try {
      DateTime.parse(created);
    } on FormatException {
      throw const FormatException('Backup date is invalid.');
    }
    return (
      created,
      [
        for (final d in designs)
          if (d is Map<String, Object?>)
            d
          else
            throw const FormatException('Backup design is not an object.'),
      ],
    );
  }
}
