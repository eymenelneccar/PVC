import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable;
import 'package:path/path.dart' as p;
import 'package:pvc_engine/pvc_engine.dart';

import '../features/designer/design_state.dart'
    show
        LengthUnit,
        layoutPresets,
        maxDimensionMm,
        maxQuantity,
        splitByFractions;
import 'catalogue_repository.dart';
import 'database.dart';
import 'design_repository.dart';
import 'device_settings.dart';
import 'finance_repository.dart';
import 'order_repository.dart';

/// Opening types offered on a measurement line. The first ones are the
/// built-in layouts and can be turned into designs; the last two cannot.
final measurementOpeningTypes = [
  for (final preset in layoutPresets) preset.label,
  'باب',
  'أخرى',
];

/// What the measurer measured: the window frame itself, or the opening in
/// the wall (then the installation gap per side is subtracted).
enum MeasuredAs {
  frame('الإطار'),
  opening('فتحة الجدار');

  const MeasuredAs(this.label);
  final String label;
}

/// Photos: up to 3 per line, each at most [maxPhotoBytes]. They live as
/// files in the photos folder, named by the SHA-256 of their bytes, and are
/// carried in backups as base64.
const maxPhotosPerLine = 3;
const maxPhotoBytes = 2 * 1024 * 1024;
const photoExtensions = ['jpg', 'jpeg', 'png', 'webp', 'heic'];
final _photoName = RegExp(r'^[0-9a-f]{64}\.(jpg|jpeg|png|webp|heic)$');

/// A content-addressed photo file name (SHA-256 of the bytes + extension).
bool isPhotoName(String name) => _photoName.hasMatch(name);

/// Decodes a photo carried in a backup and checks that its name is the
/// SHA-256 of its bytes and that it is at most [maxPhotoBytes].
Uint8List checkedPhoto(String name, String base64) {
  if (!_photoName.hasMatch(name)) throw const FormatException('name');
  final bytes = base64Decode(base64);
  final hash = sha256(
    bytes,
  ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  if (bytes.length > maxPhotoBytes || !name.startsWith('$hash.')) {
    throw const FormatException('photo');
  }
  return bytes;
}

class MeasurementLine {
  MeasurementLine({
    required this.location,
    required this.openingType,
    required this.widthMm,
    required this.heightMm,
    this.measured = MeasuredAs.frame,
    this.gapMm,
    this.quantity = 1,
    this.notes = '',
    List<String> photos = const [],
    this.designId,
  }) : photos = List.unmodifiable(photos) {
    if (location.trim().length > 120) {
      throw const FormatException('المكان: الحد 120 حرفاً.');
    }
    if (!measurementOpeningTypes.contains(openingType)) {
      throw const FormatException('اختر نوع الفتحة.');
    }
    if (widthMm <= 0 ||
        heightMm <= 0 ||
        widthMm > maxDimensionMm ||
        heightMm > maxDimensionMm) {
      throw const FormatException('أدخل العرض والارتفاع.');
    }
    if (quantity <= 0 || quantity > maxQuantity) {
      throw const FormatException('أدخل الكمية.');
    }
    if (notes.length > 500) {
      throw const FormatException('الملاحظات: الحد 500 حرف.');
    }
    if (measured == MeasuredAs.opening) {
      if (gapMm == null) {
        throw const FormatException(
          'حدد فراغ التركيب من كل جهة في إعدادات الورشة أولاً.',
        );
      }
      if (frameWidthMm <= 0 || frameHeightMm <= 0) {
        throw const FormatException('فتحة الجدار أصغر من فراغ التركيب.');
      }
    } else if (gapMm != null) {
      throw const FormatException('Gap given for a frame measurement');
    }
    if (photos.length > maxPhotosPerLine ||
        photos.any((n) => !_photoName.hasMatch(n)) ||
        photos.toSet().length != photos.length) {
      throw const FormatException('حتى 3 صور لكل بند.');
    }
  }

  final String location;
  final String openingType;

  /// As measured (frame, or wall opening).
  final int widthMm;
  final int heightMm;
  final MeasuredAs measured;

  /// Installation gap per side used for a wall opening (copied from the
  /// workshop settings when the line was entered).
  final int? gapMm;
  final int quantity;
  final String notes;
  final List<String> photos;

  /// The design created for this line by a conversion (kept across versions
  /// while the size and type stay the same).
  final int? designId;

  int get frameWidthMm =>
      measured == MeasuredAs.opening ? widthMm - 2 * gapMm! : widthMm;
  int get frameHeightMm =>
      measured == MeasuredAs.opening ? heightMm - 2 * gapMm! : heightMm;

  bool get designable =>
      layoutPresets.any((preset) => preset.label == openingType);

  bool sameShape(MeasurementLine o) =>
      openingType == o.openingType &&
      widthMm == o.widthMm &&
      heightMm == o.heightMm &&
      measured == o.measured &&
      gapMm == o.gapMm &&
      quantity == o.quantity;

  MeasurementLine withDesign(int? id) => MeasurementLine(
    location: location,
    openingType: openingType,
    widthMm: widthMm,
    heightMm: heightMm,
    measured: measured,
    gapMm: gapMm,
    quantity: quantity,
    notes: notes,
    photos: photos,
    designId: id,
  );

  Map<String, Object?> toJson() => {
    'location': location,
    'openingType': openingType,
    'widthMm': widthMm,
    'heightMm': heightMm,
    'measured': measured.name,
    if (gapMm != null) 'gapMm': gapMm,
    'quantity': quantity,
    'notes': notes,
    'photos': photos,
    if (designId != null) 'designId': designId,
  };

  static const _keys = {
    'location',
    'openingType',
    'widthMm',
    'heightMm',
    'measured',
    'gapMm',
    'quantity',
    'notes',
    'photos',
    'designId',
  };

  factory MeasurementLine.fromJson(Object? raw) {
    final j = raw! as Map<String, Object?>;
    if (j.keys.any((k) => !_keys.contains(k))) {
      throw const FormatException('Unknown line field');
    }
    return MeasurementLine(
      location: j['location']! as String,
      openingType: j['openingType']! as String,
      widthMm: j['widthMm']! as int,
      heightMm: j['heightMm']! as int,
      measured: MeasuredAs.values.byName(j['measured']! as String),
      gapMm: j['gapMm'] as int?,
      quantity: j['quantity']! as int,
      notes: j['notes']! as String,
      photos: [for (final n in j['photos']! as List) n as String],
      designId: j['designId'] as int?,
    );
  }
}

/// A deposit taken on site. It becomes an order receipt only when the sheet
/// is converted to an order (through [FinanceRepository.receive]).
class MeasurementDeposit {
  MeasurementDeposit(this.amount, this.method) {
    if (amount.minor <= 0) {
      throw const FormatException('العربون يجب أن يكون أكبر من صفر.');
    }
    if (!const ['cash', 'transfer'].contains(method)) {
      throw const FormatException('طريقة دفع العربون: نقدي أو حوالة.');
    }
  }
  final Money amount;
  final String method;

  Map<String, Object?> toJson() => {
    'currency': amount.currency.name,
    'minor': amount.minor,
    'method': method,
  };

  factory MeasurementDeposit.fromJson(Object? raw) {
    final j = raw! as Map<String, Object?>;
    if (j.length != 3) throw const FormatException('deposit');
    return MeasurementDeposit(
      Money(currencyOf(j['currency']! as String), j['minor']! as int),
      j['method']! as String,
    );
  }
}

class MeasurementSheet {
  const MeasurementSheet({
    required this.id,
    required this.customerId,
    required this.orderId,
    required this.previousId,
    required this.version,
    required this.isFinal,
    required this.address,
    required this.date,
    required this.measuredBy,
    required this.lines,
    required this.finalizedBy,
    required this.finalizedAt,
    required this.deposit,
    required this.depositReceiptId,
    required this.createdAt,
    required this.updatedAt,
  });
  final int id;
  final int customerId;
  final int? orderId;
  final int? previousId;
  final int version;
  final bool isFinal;
  final String address;
  final DateTime date;
  final String measuredBy;
  final List<MeasurementLine> lines;
  final String finalizedBy;
  final DateTime? finalizedAt;
  final MeasurementDeposit? deposit;
  final int? depositReceiptId;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get statusLabel => isFinal ? 'نهائي' : 'أولي';
  bool get depositPending => deposit != null && depositReceiptId == null;
}

/// Result of turning a sheet into an order.
class MeasurementConversion {
  const MeasurementConversion({
    required this.orderId,
    required this.created,
    required this.alreadyConverted,
    required this.skipped,
    this.depositReceiptId,
    this.depositProblem,
  });
  final int orderId;
  final int created;
  final int alreadyConverted;

  /// (1-based line number, location, reason) of lines left out.
  final List<(int, String, String)> skipped;
  final int? depositReceiptId;
  final String? depositProblem;
}

/// Site measurement sheets (AGENT-013 part 2). Raw SQL like the production
/// and stock tables. A final sheet is read-only; a change is a new version.
class MeasurementRepository {
  MeasurementRepository(this.db, {this.photos, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final AppDatabase db;

  /// Folder of the photo files (null where photos are not available).
  final Directory? photos;
  final DateTime Function() _clock;

  static Future<void> createTable(AppDatabase db) => db.customStatement(
    'CREATE TABLE IF NOT EXISTS measurement_sheets ('
    'id INTEGER PRIMARY KEY AUTOINCREMENT, '
    'customer_id INTEGER NOT NULL, '
    'order_id INTEGER, '
    'previous_id INTEGER, '
    'version INTEGER NOT NULL CHECK(version >= 1), '
    "status TEXT NOT NULL CHECK(status IN ('draft','final')), "
    'json TEXT NOT NULL, '
    'created_at INTEGER NOT NULL, '
    'updated_at INTEGER NOT NULL)',
  );

  Directory get photoFolder {
    final d = photos;
    if (d == null) throw StateError('No photo folder');
    return d;
  }

  // ------------------------------------------------------------------ photos

  /// Copies [source] into the photo folder (named by its SHA-256) and returns
  /// the name to store on a line. Refuses files over [maxPhotoBytes].
  Future<String> addPhoto(File source) async {
    final ext = p.extension(source.path).replaceFirst('.', '').toLowerCase();
    if (!photoExtensions.contains(ext)) {
      throw const FormatException('الصورة: JPG أو PNG أو WEBP أو HEIC.');
    }
    if (!await source.exists()) {
      throw const FormatException('ملف الصورة غير موجود.');
    }
    if (await source.length() > maxPhotoBytes) {
      throw const FormatException('الصورة أكبر من 2 ميغابايت.');
    }
    return _writePhoto(await source.readAsBytes(), ext);
  }

  Future<String> _writePhoto(Uint8List bytes, String ext) async {
    final name =
        '${sha256(bytes).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}.$ext';
    final folder = photoFolder;
    await folder.create(recursive: true);
    final file = File(p.join(folder.path, name));
    if (!await file.exists()) {
      final temp = File('${file.path}.tmp');
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(file.path);
    }
    return name;
  }

  /// Writes bytes already checked with [checkedPhoto] under [name].
  Future<void> writePhotoBytes(String name, Uint8List bytes) async {
    await _writePhoto(bytes, p.extension(name).replaceFirst('.', ''));
  }

  File? photoFile(String name) {
    final d = photos;
    if (d == null || !_photoName.hasMatch(name)) return null;
    return File(p.join(d.path, name));
  }

  // ------------------------------------------------------------------ sheets

  static String _text(String v, int max, String label) {
    final t = v.trim();
    if (t.length > max) throw FormatException('$label: الحد $max حرفاً.');
    return t;
  }

  Future<void> _checkCustomerAndOrder(int customerId, int? orderId) async {
    await OrderRepository(db).customer(customerId);
    if (orderId != null) {
      final o = await OrderRepository(db).order(orderId);
      if (o.customerId != customerId) {
        throw const FormatException('الطلبية لزبون آخر.');
      }
    }
  }

  String _json({
    required String address,
    required DateTime date,
    required String measuredBy,
    required List<MeasurementLine> lines,
    String finalizedBy = '',
    DateTime? finalizedAt,
    MeasurementDeposit? deposit,
    int? depositReceiptId,
  }) => jsonEncode({
    'address': _text(address, 200, 'العنوان'),
    'date': DateTime.utc(date.year, date.month, date.day).toIso8601String(),
    'measuredBy': _text(measuredBy, 120, 'القائم بالقياس'),
    'lines': [for (final l in lines) l.toJson()],
    if (finalizedBy.isNotEmpty) 'finalizedBy': finalizedBy,
    if (finalizedAt != null)
      'finalizedAt': finalizedAt.toUtc().toIso8601String(),
    if (deposit != null) 'deposit': deposit.toJson(),
    'depositReceiptId': ?depositReceiptId,
  });

  Future<int> create({
    required int customerId,
    int? orderId,
    String address = '',
    required DateTime date,
    String measuredBy = '',
    List<MeasurementLine> lines = const [],
    MeasurementDeposit? deposit,
  }) => db.transaction(() async {
    await _checkCustomerAndOrder(customerId, orderId);
    final now = _clock().millisecondsSinceEpoch;
    return db.customInsert(
      'INSERT INTO measurement_sheets (customer_id, order_id, previous_id, '
      "version, status, json, created_at, updated_at) VALUES (?, ?, NULL, 1, 'draft', ?, ?, ?)",
      variables: [
        Variable.withInt(customerId),
        Variable<int>(orderId),
        Variable.withString(
          _json(
            address: address,
            date: date,
            measuredBy: measuredBy,
            lines: [for (final l in lines) l.withDesign(null)],
            deposit: deposit,
          ),
        ),
        Variable.withInt(now),
        Variable.withInt(now),
      ],
    );
  });

  /// Edits a draft. A line whose type or size changed loses its design link.
  Future<void> update(
    int id, {
    required int customerId,
    int? orderId,
    required String address,
    required DateTime date,
    required String measuredBy,
    required List<MeasurementLine> lines,
    MeasurementDeposit? deposit,
  }) => db.transaction(() async {
    final old = await sheet(id);
    if (old.isFinal) {
      throw const FormatException('الورقة نهائية؛ أنشئ نسخة جديدة للتعديل.');
    }
    if (old.orderId != null && orderId != old.orderId) {
      throw const FormatException('الورقة مرتبطة بطلبية.');
    }
    if (old.depositReceiptId != null &&
        (deposit?.amount != old.deposit?.amount ||
            deposit?.method != old.deposit?.method)) {
      throw const FormatException('سُجّل العربون في سند؛ لا يمكن تغييره.');
    }
    await _checkCustomerAndOrder(customerId, orderId);
    final kept = <MeasurementLine>[];
    final usedDesigns = <int>{};
    for (final l in lines) {
      final match = l.designId == null
          ? null
          : old.lines
                .where((o) => o.designId == l.designId && o.sameShape(l))
                .firstOrNull;
      final id = match?.designId;
      kept.add(l.withDesign(id != null && usedDesigns.add(id) ? id : null));
    }
    await db.customUpdate(
      'UPDATE measurement_sheets SET customer_id = ?, order_id = ?, json = ?, '
      'updated_at = ? WHERE id = ?',
      variables: [
        Variable.withInt(customerId),
        Variable<int>(orderId),
        Variable.withString(
          _json(
            address: address,
            date: date,
            measuredBy: measuredBy,
            lines: kept,
            deposit: deposit,
            depositReceiptId: old.depositReceiptId,
          ),
        ),
        Variable.withInt(_clock().millisecondsSinceEpoch),
        Variable.withInt(id),
      ],
    );
  });

  /// Marks a draft final, recording who and when. A final sheet is read-only.
  Future<void> finalize(
    int id, {
    required String by,
  }) => db.transaction(() async {
    final s = await sheet(id);
    if (s.isFinal) throw const FormatException('الورقة نهائية أصلاً.');
    if (s.lines.isEmpty) {
      throw const FormatException('أضف بنداً واحداً على الأقل.');
    }
    final who = _text(by, 120, 'اسم المعتمِد');
    if (who.isEmpty) throw const FormatException('أدخل اسم من يعتمد الورقة.');
    await db.customUpdate(
      "UPDATE measurement_sheets SET status = 'final', json = ?, updated_at = ? "
      'WHERE id = ?',
      variables: [
        Variable.withString(
          _json(
            address: s.address,
            date: s.date,
            measuredBy: s.measuredBy,
            lines: s.lines,
            finalizedBy: who,
            finalizedAt: _clock(),
            deposit: s.deposit,
            depositReceiptId: s.depositReceiptId,
          ),
        ),
        Variable.withInt(_clock().millisecondsSinceEpoch),
        Variable.withInt(id),
      ],
    );
  });

  /// A new draft version of a final sheet (same customer, order, lines and
  /// deposit). Only the latest version can be copied.
  Future<int> newVersion(int id) => db.transaction(() async {
    final s = await sheet(id);
    if (!s.isFinal) throw const FormatException('الورقة أولية؛ عدّلها مباشرة.');
    if (await nextVersionOf(id) != null) {
      throw const FormatException('لهذه الورقة نسخة أحدث.');
    }
    final now = _clock().millisecondsSinceEpoch;
    return db.customInsert(
      'INSERT INTO measurement_sheets (customer_id, order_id, previous_id, '
      "version, status, json, created_at, updated_at) VALUES (?, ?, ?, ?, 'draft', ?, ?, ?)",
      variables: [
        Variable.withInt(s.customerId),
        Variable<int>(s.orderId),
        Variable.withInt(s.id),
        Variable.withInt(s.version + 1),
        Variable.withString(
          _json(
            address: s.address,
            date: s.date,
            measuredBy: s.measuredBy,
            lines: s.lines,
            deposit: s.deposit,
            depositReceiptId: s.depositReceiptId,
          ),
        ),
        Variable.withInt(now),
        Variable.withInt(now),
      ],
    );
  });

  Future<int?> nextVersionOf(int id) async {
    final r = await db
        .customSelect(
          'SELECT id FROM measurement_sheets WHERE previous_id = ?',
          variables: [Variable.withInt(id)],
        )
        .getSingleOrNull();
    return r?.read<int>('id');
  }

  /// Deletes a draft that was never converted and has no recorded deposit.
  Future<void> delete(int id) => db.transaction(() async {
    final s = await sheet(id);
    if (s.isFinal || s.lines.any((l) => l.designId != null)) {
      throw const FormatException('لا تُحذف ورقة نهائية أو محوّلة.');
    }
    if (s.depositReceiptId != null) {
      throw const FormatException('سُجّل عربون هذه الورقة؛ لا يمكن حذفها.');
    }
    await db.customStatement('DELETE FROM measurement_sheets WHERE id = ?', [
      id,
    ]);
  });

  static MeasurementSheet _fromRow(Map<String, Object?> r) {
    final j = jsonDecode(r['json']! as String) as Map<String, Object?>;
    DateTime? at(Object? v) => v == null ? null : DateTime.parse(v as String);
    final d = DateTime.parse(j['date']! as String);
    return MeasurementSheet(
      id: r['id']! as int,
      customerId: r['customer_id']! as int,
      orderId: r['order_id'] as int?,
      previousId: r['previous_id'] as int?,
      version: r['version']! as int,
      isFinal: r['status'] == 'final',
      address: j['address']! as String,
      date: DateTime(d.year, d.month, d.day),
      measuredBy: j['measuredBy']! as String,
      lines: [for (final l in j['lines']! as List) MeasurementLine.fromJson(l)],
      finalizedBy: j['finalizedBy'] as String? ?? '',
      finalizedAt: at(j['finalizedAt'])?.toLocal(),
      deposit: j['deposit'] == null
          ? null
          : MeasurementDeposit.fromJson(j['deposit']),
      depositReceiptId: j['depositReceiptId'] as int?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at']! as int),
    );
  }

  Future<MeasurementSheet> sheet(int id) async {
    final r = await db
        .customSelect(
          'SELECT * FROM measurement_sheets WHERE id = ?',
          variables: [Variable.withInt(id)],
        )
        .getSingleOrNull();
    if (r == null) throw const FormatException('ورقة القياس غير موجودة.');
    return _fromRow(r.data);
  }

  /// Sheets, newest first; optionally of one customer or one order.
  Future<List<MeasurementSheet>> sheets({int? customerId, int? orderId}) async {
    final where = [
      if (customerId != null) 'customer_id = $customerId',
      if (orderId != null) 'order_id = $orderId',
    ];
    return [
      for (final r
          in await db
              .customSelect(
                'SELECT * FROM measurement_sheets'
                '${where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}'}'
                ' ORDER BY updated_at DESC, id DESC',
              )
              .get())
        _fromRow(r.data),
    ];
  }

  Future<bool> hasSheetsForCustomer(int customerId) async =>
      (await sheets(customerId: customerId)).isNotEmpty;

  /// Called when an order is deleted: its sheets are kept and unlinked.
  Future<void> unlinkOrder(int orderId) => db.customStatement(
    'UPDATE measurement_sheets SET order_id = NULL WHERE order_id = ?',
    [orderId],
  );

  // -------------------------------------------------------------- conversion

  /// The design of one line at its frame size, from the layout matching its
  /// opening type, in [system]. Throws [EngineRejection] when the engine
  /// cannot build it.
  static DesignSnapshot designFor(
    MeasurementLine l,
    SystemDefinition system, {
    FormulaSet? formulas,
  }) {
    final preset = layoutPresets.firstWhere((p) => p.label == l.openingType);
    final widths = splitByFractions(l.frameWidthMm, [
      for (final c in preset.columns) c.$1,
    ]);
    final design = GridWindowDesign(
      widthMm: l.frameWidthMm,
      heightMm: l.frameHeightMm,
      quantity: l.quantity,
      system: system.reference,
      columns: [
        for (final (i, (_, rows)) in preset.columns.indexed)
          GridColumn(
            widthMm: widths[i],
            rows: [
              for (final (j, h) in splitByFractions(l.frameHeightMm, [
                for (final r in rows) r.$1,
              ]).indexed)
                GridRow(heightMm: h, opening: rows[j].$2),
            ],
          ),
      ],
    );
    return DesignSnapshot.calculate(design, system, formulas: formulas);
  }

  /// Creates the order (or uses the linked one) and one saved design per
  /// designable line not converted before, in [system]. A deposit becomes an
  /// order receipt here; if the order has no agreed amount yet it stays
  /// pending on the sheet and [MeasurementConversion.depositProblem] says why.
  Future<MeasurementConversion> convert(
    int id, {
    required SystemDefinition system,
    String orderTitle = '',
  }) async {
    final FormulaSet? formulas;
    try {
      formulas = await CatalogueRepository(db).formulasFor(system.reference);
    } on FormulaSetException catch (e) {
      throw FormatException(e.messageAr);
    }
    final (orderId, created, already, skipped) = await db.transaction(() async {
      final s = await sheet(id);
      if (!s.isFinal) {
        throw const FormatException('اعتمد الورقة نهائية قبل تحويلها.');
      }
      if (await nextVersionOf(id) != null) {
        throw const FormatException('لهذه الورقة نسخة أحدث؛ حوّل الأحدث.');
      }
      final orders = OrderRepository(db, clock: _clock);
      final orderId =
          s.orderId ??
          await orders.createOrder(
            customerId: s.customerId,
            title: orderTitle.trim().isEmpty
                ? 'قياس ${s.address.isEmpty ? 'رقم ${s.id}' : s.address}'
                : orderTitle,
          );
      final designs = DesignRepository(db);
      final inOrder = {for (final l in await orders.lines(orderId)) l.designId};
      final lines = <MeasurementLine>[];
      final skipped = <(int, String, String)>[];
      var created = 0, already = 0;
      for (final (i, l) in s.lines.indexed) {
        if (l.designId != null && inOrder.contains(l.designId)) {
          already++;
          lines.add(l);
          continue;
        }
        if (!l.designable) {
          skipped.add((
            i + 1,
            l.location,
            'لا يوجد قالب لنوع «${l.openingType}»',
          ));
          lines.add(l.withDesign(null));
          continue;
        }
        try {
          final snapshot = designFor(l, system, formulas: formulas);
          final title = [
            if (l.location.isNotEmpty) l.location,
            l.openingType,
          ].join(' · ');
          final designId = await designs.create(title, snapshot);
          await orders.addDesign(orderId, designId, location: l.location);
          lines.add(l.withDesign(designId));
          created++;
        } on EngineRejection catch (e) {
          skipped.add((
            i + 1,
            l.location,
            e.reason == RejectionReason.unsupportedOpening
                ? 'نوع الفتح غير مدعوم في النظام المختار'
                : 'المقاس لا يُبنى في النظام المختار',
          ));
          lines.add(l.withDesign(null));
        } on FormulaRejection catch (e) {
          skipped.add((i + 1, l.location, e.messageAr));
          lines.add(l.withDesign(null));
        }
      }
      await db.customUpdate(
        'UPDATE measurement_sheets SET order_id = ?, json = ?, updated_at = ? '
        'WHERE id = ?',
        variables: [
          Variable.withInt(orderId),
          Variable.withString(
            _json(
              address: s.address,
              date: s.date,
              measuredBy: s.measuredBy,
              lines: lines,
              finalizedBy: s.finalizedBy,
              finalizedAt: s.finalizedAt,
              deposit: s.deposit,
              depositReceiptId: s.depositReceiptId,
            ),
          ),
          Variable.withInt(_clock().millisecondsSinceEpoch),
          Variable.withInt(id),
        ],
      );
      return (orderId, created, already, skipped);
    });
    final (receipt, problem) = await recordDeposit(id);
    return MeasurementConversion(
      orderId: orderId,
      created: created,
      alreadyConverted: already,
      skipped: skipped,
      depositReceiptId: receipt,
      depositProblem: problem,
    );
  }

  /// Records a pending deposit of a converted sheet as an order receipt.
  /// Returns (receipt id, null) or (null, reason it is still pending).
  Future<(int?, String?)> recordDeposit(int id) async {
    final s = await sheet(id);
    final deposit = s.deposit;
    if (deposit == null || s.depositReceiptId != null) {
      return (s.depositReceiptId, null);
    }
    if (s.orderId == null) {
      return (null, 'يُسجَّل العربون عند تحويل الورقة إلى طلبية.');
    }
    try {
      return await db.transaction(() async {
        final receipt = await FinanceRepository(db, clock: _clock).receive(
          s.orderId!,
          amount: deposit.amount,
          method: deposit.method,
          date: s.date,
          note: 'عربون من ورقة القياس رقم ${s.id}',
        );
        final j =
            jsonDecode(
                  (await db
                          .customSelect(
                            'SELECT json FROM measurement_sheets WHERE id = ?',
                            variables: [Variable.withInt(id)],
                          )
                          .getSingle())
                      .read<String>('json'),
                )
                as Map<String, Object?>;
        j['depositReceiptId'] = receipt;
        await db.customUpdate(
          'UPDATE measurement_sheets SET json = ? WHERE id = ?',
          variables: [Variable.withString(jsonEncode(j)), Variable.withInt(id)],
        );
        return (receipt, null);
      });
    } on FormatException catch (e) {
      return (null, 'العربون لم يُسجَّل بعد: ${e.message}');
    }
  }

  // ------------------------------------------------------------------ backup

  /// Sheets and the photos they reference (base64). A referenced photo whose
  /// file is gone is left out (the line shows it as missing).
  Future<Map<String, Object?>> exportRows() async {
    final rows = await db
        .customSelect('SELECT * FROM measurement_sheets ORDER BY id')
        .get();
    final photos = <String, String>{};
    for (final r in rows) {
      final s = _fromRow(r.data);
      for (final l in s.lines) {
        for (final n in l.photos) {
          final f = photoFile(n);
          if (f != null && !photos.containsKey(n) && await f.exists()) {
            photos[n] = base64Encode(await f.readAsBytes());
          }
        }
      }
    }
    return {
      'sheets': [
        for (final r in rows)
          {
            'id': r.read<int>('id'),
            'customerId': r.read<int>('customer_id'),
            'orderId': r.read<int?>('order_id'),
            'previousId': r.read<int?>('previous_id'),
            'version': r.read<int>('version'),
            'status': r.read<String>('status'),
            'data': jsonDecode(r.read<String>('json')),
            'createdAt': r.read<int>('created_at'),
            'updatedAt': r.read<int>('updated_at'),
          },
      ],
      'photos': photos,
    };
  }

  /// Strictly parses [raw] from [exportRows]. Throws [FormatException].
  static MeasurementRows parseRows(
    Object? raw, {
    required Set<int> customerIds,
    required Set<int> orderIds,
    required Set<int> designIds,
    required Set<int> receiptIds,
  }) {
    try {
      final j = raw! as Map<String, Object?>;
      if (j.length != 2) throw const FormatException('keys');
      final photos = <String, Uint8List>{};
      for (final MapEntry(:key, :value)
          in (j['photos']! as Map<String, Object?>).entries) {
        photos[key] = checkedPhoto(key, value! as String);
      }
      final ids = <int>{};
      final rows = <Map<String, Object?>>[];
      final referenced = <String>{};
      const keys = {
        'id',
        'customerId',
        'orderId',
        'previousId',
        'version',
        'status',
        'data',
        'createdAt',
        'updatedAt',
      };
      final raws = j['sheets']! as List;
      for (final s in raws) {
        final m = s! as Map<String, Object?>;
        if (m.keys.toSet().length != keys.length ||
            !m.keys.every(keys.contains)) {
          throw const FormatException('sheet keys');
        }
        final id = m['id']! as int;
        if (id <= 0 || !ids.add(id)) throw const FormatException('id');
      }
      final previous = <int>{};
      for (final s in raws) {
        final m = s! as Map<String, Object?>;
        final customerId = m['customerId']! as int;
        final orderId = m['orderId'] as int?;
        final previousId = m['previousId'] as int?;
        final version = m['version']! as int;
        final status = m['status']! as String;
        final data = m['data']! as Map<String, Object?>;
        const dataKeys = {
          'address',
          'date',
          'measuredBy',
          'lines',
          'finalizedBy',
          'finalizedAt',
          'deposit',
          'depositReceiptId',
        };
        if (!customerIds.contains(customerId) ||
            (orderId != null && !orderIds.contains(orderId)) ||
            (previousId != null &&
                (!ids.contains(previousId) || !previous.add(previousId))) ||
            version < 1 ||
            (previousId == null) != (version == 1) ||
            !const ['draft', 'final'].contains(status) ||
            data.keys.any((k) => !dataKeys.contains(k))) {
          throw const FormatException('sheet');
        }
        // Validates every field through the same constructors as the app.
        final sheet = _fromRow({
          'id': m['id'],
          'customer_id': customerId,
          'order_id': orderId,
          'previous_id': previousId,
          'version': version,
          'status': status,
          'json': jsonEncode(data),
          'created_at': m['createdAt']! as int,
          'updated_at': m['updatedAt']! as int,
        });
        if ((status == 'final') != (sheet.finalizedAt != null) ||
            (status == 'final') == sheet.finalizedBy.isEmpty ||
            sheet.address.length > 200 ||
            sheet.measuredBy.length > 120 ||
            (sheet.depositReceiptId != null &&
                (sheet.deposit == null ||
                    !receiptIds.contains(sheet.depositReceiptId))) ||
            sheet.lines.any(
              (l) => l.designId != null && !designIds.contains(l.designId),
            )) {
          throw const FormatException('sheet data');
        }
        for (final l in sheet.lines) {
          referenced.addAll(l.photos);
        }
        rows.add({...m, 'data': jsonEncode(data)});
      }
      if (photos.keys.any((k) => !referenced.contains(k))) {
        throw const FormatException('unreferenced photo');
      }
      return MeasurementRows(rows, photos);
    } catch (_) {
      throw const FormatException('بيانات أوراق القياس غير صالحة.');
    }
  }

  /// Writes photo files first (content-addressed, so harmless if the restore
  /// is then refused). Call before the restore transaction.
  Future<void> writePhotos(MeasurementRows rows) async {
    for (final MapEntry(:key, :value) in rows.photos.entries) {
      await _writePhoto(value, p.extension(key).replaceFirst('.', ''));
    }
  }

  Future<void> clear() => db.customStatement('DELETE FROM measurement_sheets');

  Future<void> insertRows(MeasurementRows rows) async {
    for (final r in rows.sheets) {
      await db.customInsert(
        'INSERT INTO measurement_sheets (id, customer_id, order_id, '
        'previous_id, version, status, json, created_at, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        variables: [
          Variable.withInt(r['id']! as int),
          Variable.withInt(r['customerId']! as int),
          Variable<int>(r['orderId'] as int?),
          Variable<int>(r['previousId'] as int?),
          Variable.withInt(r['version']! as int),
          Variable.withString(r['status']! as String),
          Variable.withString(r['data']! as String),
          Variable.withInt(r['createdAt']! as int),
          Variable.withInt(r['updatedAt']! as int),
        ],
      );
    }
  }

  Future<bool> isEmpty() async =>
      (await db
              .customSelect('SELECT COUNT(*) AS n FROM measurement_sheets')
              .getSingle())
          .read<int>('n') ==
      0;
}

class MeasurementRows {
  const MeasurementRows(this.sheets, this.photos);
  final List<Map<String, Object?>> sheets;
  final Map<String, Uint8List> photos;
}

/// The unit the measurement sheet is typed in, remembered on this device.
Future<LengthUnit> measurementUnit(AppDatabase db) async {
  final j = await DeviceSettings(db).read('measure_unit');
  return j?['unit'] == 'cm' ? LengthUnit.cm : LengthUnit.mm;
}

Future<void> rememberMeasurementUnit(AppDatabase db, LengthUnit unit) =>
    DeviceSettings(db).write('measure_unit', {'unit': unit.name});
