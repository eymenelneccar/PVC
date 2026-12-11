import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'database.dart';
import 'pricing_models.dart' show decimalInput;
import 'production_repository.dart';

/// Stock (roadmap F5/F6/F7, plan #87–#92): an append-only ledger of
/// [StockMovement]s stored as JSON rows, purchase invoices, stocktakes,
/// per-item minimums and alerts. Balances are never stored: the
/// [StockLedger] is rebuilt from the rows on every read.
///
/// Movement ids: `inv<invoice>-<n>` purchase lines, `cut<job>-s<seq>-<n>`
/// cut consumption, `take-s<seq>` stocktake, `rev-<target>` reversals.
/// References: `invoice:<id>`, `cut-job:<id>`, `stocktake`.

/// Decimal places a quantity is entered with, per usage unit (whole base
/// units: mm, mm², pieces, g, ml).
int unitPlaces(UsageUnit u) => switch (u) {
  UsageUnit.metre => 3,
  UsageUnit.squareMetre => 6,
  UsageUnit.piece => 0,
  UsageUnit.kilogram => 3,
  UsageUnit.litre => 3,
};

/// «247 م», «12.5 م²», «120 قطعة» for [base] base units.
String usageText(int base, UsageUnit unit) {
  final per = unit.basePerUnit;
  final sign = base < 0 ? '-' : '';
  final whole = base.abs() ~/ per;
  final rest = base.abs() % per;
  final frac = rest == 0
      ? ''
      : '.${rest.toString().padLeft(unitPlaces(unit), '0').replaceFirst(RegExp(r'0+$'), '')}';
  return '$sign$whole$frac ${unit.labelAr}';
}

/// A balance in purchase units too, when a conversion is known:
/// «38 عمود = 247 م», «38 عمود + 1.2 م = 248.2 م».
String balanceText(int base, UsageUnit unit, UnitConversion? conversion) {
  final total = usageText(base, unit);
  if (conversion == null || conversion.usageUnit != unit || base <= 0) {
    return total;
  }
  final perPurchase =
      conversion.usagePerPurchase * Rational.fromInt(unit.basePerUnit);
  if (!perPurchase.isInteger) return total;
  final size = perPurchase.numerator.toInt();
  final count = base ~/ size;
  if (count == 0) return total;
  final rest = base % size;
  final head = '$count ${conversion.purchaseUnitAr}';
  return rest == 0
      ? '$head = $total'
      : '$head + ${usageText(rest, unit)} = $total';
}

/// Quantity typed in usage units → base units.
int quantityInput(String text, UsageUnit unit, String label) =>
    decimalInput(text, unitPlaces(unit), label)!;

class StockRow {
  const StockRow(this.seq, this.movement, this.date);
  final int seq;
  final StockMovement movement;
  final DateTime date;
}

class InvoiceLine {
  const InvoiceLine(this.materialCode, this.colour, this.count);
  final String materialCode;
  final String colour;
  final int count;
}

class PurchaseInvoiceView {
  const PurchaseInvoiceView({
    required this.id,
    required this.supplier,
    required this.number,
    required this.date,
    required this.lines,
    this.cancelReason,
    this.cancelledAt,
  });
  final int id;
  final String supplier, number;
  final DateTime date;
  final List<StockMovement> lines;
  final String? cancelReason;
  final DateTime? cancelledAt;
  bool get cancelled => cancelReason != null;
}

class StockItem {
  const StockItem(this.balance, this.conversion, this.minimum);
  final StockBalance balance;
  final UnitConversion? conversion;
  final int? minimum;
  bool get belowMinimum => minimum != null && balance.quantity < minimum!;
}

String movementKindAr(StockMovement m) => switch (m.kind) {
  StockMovementKind.receipt => 'شراء',
  StockMovementKind.consumption => 'قص',
  StockMovementKind.adjustment => 'جرد',
  StockMovementKind.reversal => 'عكس',
};

/// Parsed, validated stock rows of a backup.
class StockRows {
  const StockRows(
    this.invoices,
    this.movements,
    this.minimums, [
    this.cancellations = const [],
  ]);
  final List<Map<String, Object?>> invoices;

  /// Cancelled purchase invoices (backup format 12 and later).
  final List<Map<String, Object?>> cancellations;
  final List<Map<String, Object?>> movements;
  final List<Map<String, Object?>> minimums;
}

class StockRepository {
  StockRepository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _clock;

  /// Created with the production tables (schema 7).
  static Future<void> createTables(AppDatabase db) async {
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS purchase_invoices (id INTEGER PRIMARY KEY AUTOINCREMENT, supplier TEXT NOT NULL, number TEXT NOT NULL, date INTEGER NOT NULL, created_at INTEGER NOT NULL)',
    );
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS stock_movements (seq INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT NOT NULL UNIQUE, json TEXT NOT NULL, date INTEGER NOT NULL)',
    );
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS stock_minimums (material_code TEXT NOT NULL, colour TEXT NOT NULL, unit TEXT NOT NULL, minimum INTEGER NOT NULL CHECK(minimum >= 0), PRIMARY KEY(material_code, colour))',
    );
  }

  /// Schema 11 (AGENT-016 part 2) only ADDS this table: one row per
  /// cancelled purchase invoice. The invoice row itself never changes.
  static Future<void> createVersion11Tables(
    AppDatabase db,
  ) => db.customStatement(
    'CREATE TABLE IF NOT EXISTS purchase_invoice_cancellations (invoice_id INTEGER PRIMARY KEY REFERENCES purchase_invoices(id), reason TEXT NOT NULL, cancelled_at INTEGER NOT NULL)',
  );

  static const maxReasonLength = 500;

  static int _ms(DateTime d) => d.millisecondsSinceEpoch;
  static DateTime _date(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

  Future<List<StockRow>> rows() async => [
    for (final r
        in await db
            .customSelect('SELECT * FROM stock_movements ORDER BY seq')
            .get())
      StockRow(
        r.read<int>('seq'),
        StockMovement.fromJson(
          jsonDecode(r.read<String>('json')) as Map<String, Object?>,
        ),
        _date(r.read<int>('date')),
      ),
  ];

  Future<StockLedger> ledger() async => _ledger(await rows());

  static StockLedger _ledger(List<StockRow> rows) {
    try {
      return StockLedger(rows.map((r) => r.movement));
    } on StockException catch (e) {
      throw FormatException('سجل المخزن تالف: ${e.messageAr}');
    }
  }

  Future<int> nextSeq() async =>
      (await db
              .customSelect(
                'SELECT COALESCE(MAX(seq),0)+1 AS n FROM stock_movements',
              )
              .getSingle())
          .read<int>('n');

  /// Validates [movements] against the stored ledger and appends them. Call
  /// inside the caller's transaction when other rows change with them.
  Future<void> append(List<StockMovement> movements, DateTime date) async {
    final ledger = await this.ledger();
    try {
      for (final m in movements) {
        ledger.append(m);
      }
    } on StockException catch (e) {
      throw FormatException(e.messageAr);
    }
    for (final m in movements) {
      await db.customStatement(
        'INSERT INTO stock_movements(id,json,date) VALUES(?,?,?)',
        [m.id, jsonEncode(m.toJson()), _ms(date)],
      );
    }
  }

  // -------------------------------------------------------------- purchases

  /// A purchase invoice (#88): each line in purchase units through the
  /// material's [UnitConversion]. Refused when a material has none.
  Future<int> purchase({
    required String supplier,
    required String number,
    required DateTime date,
    required List<InvoiceLine> lines,
  }) => db.transaction(() async {
    if (supplier.trim().isEmpty || supplier.length > 200) {
      throw const FormatException('أدخل اسم المورد.');
    }
    if (number.trim().isEmpty || number.length > 60) {
      throw const FormatException('أدخل رقم الفاتورة.');
    }
    if (lines.isEmpty) {
      throw const FormatException('أضف مادة واحدة على الأقل.');
    }
    final conversions = (await ProductionRepository(db).settings()).conversions;
    for (final l in lines) {
      if (l.materialCode.trim().isEmpty) {
        throw const FormatException('أدخل كود المادة.');
      }
      if (conversions[l.materialCode.trim()] == null) {
        throw FormatException(
          'لا يوجد تحويل وحدات للمادة ${l.materialCode.trim()} (مثل: عمود = 6.5 م). أضفه في إعدادات الورشة ثم أعد إدخال الفاتورة.',
        );
      }
      if (l.count <= 0) {
        throw FormatException('كمية ${l.materialCode} يجب أن تكون موجبة.');
      }
    }
    final id = await db.customInsert(
      'INSERT INTO purchase_invoices(supplier,number,date,created_at) VALUES(?,?,?,?)',
      variables: [
        Variable.withString(supplier.trim()),
        Variable.withString(number.trim()),
        Variable.withInt(_ms(date)),
        Variable.withInt(_ms(_clock())),
      ],
    );
    final movements = <StockMovement>[];
    for (final (i, l) in lines.indexed) {
      final code = l.materialCode.trim();
      try {
        movements.add(
          receiptFromPurchase(
            id: 'inv$id-${i + 1}',
            key: StockKey(code, l.colour.trim()),
            conversion: conversions[code]!,
            purchaseCount: l.count,
            reference: 'invoice:$id',
            note: 'فاتورة ${number.trim()} من ${supplier.trim()}',
          ),
        );
      } on StockException catch (e) {
        throw FormatException(e.messageAr);
      } on ArgumentError {
        throw FormatException('بيانات المادة $code غير صالحة.');
      }
    }
    await append(movements, date);
    return id;
  });

  Future<List<Map<String, Object?>>> invoices() async => [
    for (final r
        in await db
            .customSelect(
              'SELECT i.*, c.reason AS cancel_reason, c.cancelled_at FROM purchase_invoices i LEFT JOIN purchase_invoice_cancellations c ON c.invoice_id = i.id ORDER BY i.id',
            )
            .get())
      {
        'id': r.read<int>('id'),
        'supplier': r.read<String>('supplier'),
        'number': r.read<String>('number'),
        'date': _date(r.read<int>('date')),
        'cancelReason': r.readNullable<String>('cancel_reason'),
        'cancelledAt': switch (r.readNullable<int>('cancelled_at')) {
          final int ms => _date(ms),
          null => null,
        },
      },
  ];

  /// Purchase invoices with their lines (newest first), for «فواتير الشراء».
  Future<List<PurchaseInvoiceView>> invoiceViews() async {
    final ledger = await this.ledger();
    return [
      for (final i in (await invoices()).reversed)
        PurchaseInvoiceView(
          id: i['id']! as int,
          supplier: i['supplier']! as String,
          number: i['number']! as String,
          date: i['date']! as DateTime,
          cancelReason: i['cancelReason'] as String?,
          cancelledAt: i['cancelledAt'] as DateTime?,
          lines: [
            for (final m in ledger.movements)
              if (m.kind == StockMovementKind.receipt &&
                  m.reference == 'invoice:${i['id']}')
                m,
          ],
        ),
    ];
  }

  /// «إلغاء الفاتورة» (AGENT-016 part 2): appends the exact reversal of
  /// every stock movement of invoice [id] and records the cancellation with
  /// [reason]. Nothing is deleted or edited. Refused when the invoice is
  /// already cancelled, or when reversing would leave a balance below zero
  /// because the goods were already used (the message names those items).
  Future<void> cancelInvoice(int id, String reason) => db.transaction(() async {
    final why = reason.trim();
    if (why.isEmpty) throw const FormatException('اكتب سبب إلغاء الفاتورة.');
    if (why.length > maxReasonLength) {
      throw const FormatException('سبب الإلغاء طويل جداً.');
    }
    final invoice = (await invoices()).where((i) => i['id'] == id).firstOrNull;
    if (invoice == null) throw const FormatException('الفاتورة غير موجودة.');
    if (invoice['cancelReason'] != null) {
      throw const FormatException('الفاتورة ملغاة مسبقاً.');
    }
    final ledger = await this.ledger();
    final lines = [
      for (final m in ledger.movements)
        if (m.kind == StockMovementKind.receipt &&
            m.reference == 'invoice:$id' &&
            !ledger.isReversed(m.id))
          m,
    ];
    final byKey = <StockKey, (UsageUnit, int)>{};
    for (final m in lines) {
      final (_, q) = byKey[m.key] ?? (m.unit, 0);
      byKey[m.key] = (m.unit, q + m.quantity);
    }
    final used = [
      for (final MapEntry(key: key, value: (unit, q)) in byKey.entries)
        if (ledger.quantityOf(key) - q < 0)
          '${key.colour.isEmpty ? key.materialCode : '${key.materialCode} · ${key.colour}'}: '
              'الرصيد ${usageText(ledger.quantityOf(key), unit)}، '
              'الفاتورة ${usageText(q, unit)}',
    ];
    if (used.isNotEmpty) {
      throw FormatException(
        'لا يمكن إلغاء الفاتورة لأن بعض بضاعتها استُعملت:\n'
        '${used.join('\n')}\n'
        'إذا كان الرصيد خاطئاً صحّحه بالجرد أولاً.',
      );
    }
    final note =
        'إلغاء فاتورة ${invoice['number']} من ${invoice['supplier']}: $why';
    await append([
      for (final m in lines)
        ledger.reversalOf(m.id, newId: 'rev-${m.id}', note: note),
    ], _clock());
    await db.customStatement(
      'INSERT INTO purchase_invoice_cancellations(invoice_id,reason,cancelled_at) VALUES(?,?,?)',
      [id, why, _ms(_clock())],
    );
  });

  // ------------------------------------------------------------- stocktake

  /// Stocktake (#91): the adjustment that brings [key] to [counted] base
  /// units, or null when the count matches.
  Future<StockMovement?> stocktake(
    StockKey key,
    UsageUnit unit,
    int counted, {
    DateTime? date,
  }) => db.transaction(() async {
    if (counted < 0) throw const FormatException('العدد لا يكون سالباً.');
    final ledger = await this.ledger();
    final known = ledger.unitOf(key);
    if (known != null && known != unit) {
      throw FormatException('وحدة $key هي ${known.labelAr}.');
    }
    final m = ledger.stocktake(
      id: 'take-s${await nextSeq()}',
      key: key,
      unit: unit,
      counted: counted,
      reference: 'stocktake',
    );
    if (m != null) await append([m], date ?? _clock());
    return m;
  });

  // -------------------------------------------------------------- minimums

  Future<void> setMinimum(
    StockKey key,
    UsageUnit unit,
    int? minimum,
  ) => db.transaction(() async {
    if (minimum == null) {
      await db.customStatement(
        'DELETE FROM stock_minimums WHERE material_code=? AND colour=?',
        [key.materialCode, key.colour],
      );
      return;
    }
    if (minimum < 0) throw const FormatException('الحد الأدنى لا يكون سالباً.');
    final known = (await ledger()).unitOf(key);
    if (known != null && known != unit) {
      throw FormatException('وحدة $key هي ${known.labelAr}.');
    }
    await db.customStatement(
      'INSERT INTO stock_minimums(material_code,colour,unit,minimum) VALUES(?,?,?,?) ON CONFLICT(material_code,colour) DO UPDATE SET unit=excluded.unit, minimum=excluded.minimum',
      [key.materialCode, key.colour, unit.name, minimum],
    );
  });

  Future<List<StockMinimum>> minimums() async => [
    for (final r
        in await db
            .customSelect(
              'SELECT * FROM stock_minimums ORDER BY material_code, colour',
            )
            .get())
      StockMinimum(
        StockKey(r.read<String>('material_code'), r.read<String>('colour')),
        UsageUnit.values.byName(r.read<String>('unit')),
        r.read<int>('minimum'),
      ),
  ];

  // ------------------------------------------------------------ read views

  /// Every item with movements or a minimum, sorted by key.
  Future<List<StockItem>> items() async {
    final ledger = await this.ledger();
    final mins = {for (final m in await minimums()) m.key: m};
    final conversions = (await ProductionRepository(db).settings()).conversions;
    final balances = {for (final b in ledger.balances()) b.key: b};
    for (final m in mins.values) {
      balances.putIfAbsent(m.key, () => StockBalance(m.key, m.unit, 0));
    }
    final keys = balances.keys.toList()..sort();
    return [
      for (final k in keys)
        StockItem(balances[k]!, conversions[k.materialCode], mins[k]?.minimum),
    ];
  }

  /// Alerts (#90): negative balances and items below the minimum, with a
  /// purchase suggestion in purchase units when a conversion is known.
  Future<List<StockAlert>> alerts() async {
    final ledger = await this.ledger();
    try {
      return stockAlerts(
        ledger,
        minimums: await minimums(),
        conversions: (await ProductionRepository(db).settings()).conversions,
      );
    } on StockException catch (e) {
      throw FormatException(e.messageAr);
    }
  }

  /// Movement history of one item (#91), oldest first.
  Future<List<StockRow>> history(StockKey key) async => [
    for (final r in await rows())
      if (r.movement.key == key) r,
  ];

  /// Ids of movements that were reversed.
  Future<Set<String>> reversedIds() async => {
    for (final r in await rows()) ?r.movement.reversesId,
  };

  // ---------------------------------------------------------------- backup

  Future<bool> isEmpty() async {
    for (final t in [
      'stock_movements',
      'purchase_invoices',
      'purchase_invoice_cancellations',
      'stock_minimums',
    ]) {
      final n =
          (await db.customSelect('SELECT COUNT(*) AS n FROM $t').getSingle())
              .read<int>('n');
      if (n > 0) return false;
    }
    return true;
  }

  static String _iso(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

  Future<Map<String, Object?>> exportRows() async => {
    'invoices': [
      for (final r
          in await db
              .customSelect('SELECT * FROM purchase_invoices ORDER BY id')
              .get())
        {
          'id': r.read<int>('id'),
          'supplier': r.read<String>('supplier'),
          'number': r.read<String>('number'),
          'date': _iso(r.read<int>('date')),
          'createdAt': _iso(r.read<int>('created_at')),
        },
    ],
    'movements': [
      for (final r
          in await db
              .customSelect('SELECT * FROM stock_movements ORDER BY seq')
              .get())
        {
          'seq': r.read<int>('seq'),
          'date': _iso(r.read<int>('date')),
          'movement': jsonDecode(r.read<String>('json')),
        },
    ],
    'minimums': [
      for (final m in await minimums())
        {
          'materialCode': m.key.materialCode,
          'colour': m.key.colour,
          'unit': m.unit.name,
          'minimum': m.minimum,
        },
    ],
    'cancellations': [
      for (final r
          in await db
              .customSelect(
                'SELECT * FROM purchase_invoice_cancellations ORDER BY invoice_id',
              )
              .get())
        {
          'invoiceId': r.read<int>('invoice_id'),
          'reason': r.read<String>('reason'),
          'cancelledAt': _iso(r.read<int>('cancelled_at')),
        },
    ],
  };

  /// Strict parse of a backup's stock section. [jobs] are the cut jobs of
  /// the same backup (id → confirmed, plans): cut consumption must belong to
  /// a job, an unconfirmed job holds no net consumption, and a confirmed one
  /// holds exactly what its plans take (or nothing, for jobs confirmed
  /// before the stock ledger existed).
  ///
  /// [withCancellations]: the file is of backup format 12 or later and must
  /// carry `cancellations` (cancelled purchase invoices). Every receipt of a
  /// cancelled invoice must be reversed exactly once, and no receipt of
  /// another invoice may be reversed.
  static StockRows parseRows(
    Object? raw,
    Map<int, (bool, List<CuttingPlan>)> jobs, {
    bool withCancellations = true,
  }) {
    try {
      return _parse(raw, jobs, withCancellations);
    } on FormatException {
      rethrow;
    } on StockException catch (e) {
      throw FormatException('سجل المخزن في النسخة تالف: ${e.messageAr}');
    } catch (_) {
      throw const FormatException('بيانات المخزن في النسخة غير صالحة.');
    }
  }

  static StockRows _parse(
    Object? raw,
    Map<int, (bool, List<CuttingPlan>)> jobs,
    bool withCancellations,
  ) {
    Map<String, Object?> obj(Object? v, Set<String> keys) {
      if (v is! Map<String, Object?> ||
          v.length != keys.length ||
          !v.keys.toSet().containsAll(keys)) {
        throw const FormatException('بيانات المخزن في النسخة غير صالحة.');
      }
      return v;
    }

    T f<T>(Map<String, Object?> j, String k) => j[k] is T
        ? j[k] as T
        : throw const FormatException('بيانات المخزن في النسخة غير صالحة.');
    int date(Map<String, Object?> j, String k) {
      final d = DateTime.parse(f<String>(j, k));
      if (!d.isUtc) throw const FormatException('تاريخ غير صالح.');
      return d.millisecondsSinceEpoch;
    }

    final root = obj(raw, {
      'invoices',
      'movements',
      'minimums',
      if (withCancellations) 'cancellations',
    });
    final invoices = <Map<String, Object?>>[];
    final invoiceIds = <int>{};
    for (final v in f<List>(root, 'invoices')) {
      final j = obj(v, {'id', 'supplier', 'number', 'date', 'createdAt'});
      final id = f<int>(j, 'id');
      final supplier = f<String>(j, 'supplier');
      final number = f<String>(j, 'number');
      if (id <= 0 ||
          !invoiceIds.add(id) ||
          supplier.trim().isEmpty ||
          supplier.length > 200 ||
          number.trim().isEmpty ||
          number.length > 60) {
        throw const FormatException('فاتورة شراء غير صالحة في النسخة.');
      }
      invoices.add({
        'id': id,
        'supplier': supplier,
        'number': number,
        'date': date(j, 'date'),
        'createdAt': date(j, 'createdAt'),
      });
    }

    final ledger = StockLedger();
    final movements = <Map<String, Object?>>[];
    var lastSeq = 0;
    final invoiced = <int>{};
    for (final v in f<List>(root, 'movements')) {
      final j = obj(v, {'seq', 'date', 'movement'});
      final seq = f<int>(j, 'seq');
      if (seq <= lastSeq) {
        throw const FormatException('ترتيب حركات المخزن غير صالح.');
      }
      lastSeq = seq;
      final m = StockMovement.fromJson(f<Map<String, Object?>>(j, 'movement'));
      ledger.append(m);
      final ref = m.reference;
      int? refId(String pattern) {
        final x = RegExp(pattern).firstMatch(ref);
        return x == null ? null : int.parse(x[1]!);
      }

      var ok = true;
      switch (m.kind) {
        case StockMovementKind.receipt:
          final id = refId(r'^invoice:([1-9][0-9]*)$');
          ok = id != null && invoiceIds.contains(id);
          if (ok) invoiced.add(id);
        case StockMovementKind.consumption:
          final id = refId(r'^cut-job:([1-9][0-9]*)$');
          ok = id != null && jobs.containsKey(id);
        case StockMovementKind.adjustment:
          ok = ref == 'stocktake';
        case StockMovementKind.reversal:
          ok = true;
      }
      if (!ok) {
        throw FormatException('حركة مخزن بمرجع غير معروف: ${m.id}');
      }
      movements.add({'seq': seq, 'date': date(j, 'date'), 'movement': m});
    }
    if (!invoiced.containsAll(invoiceIds)) {
      throw const FormatException('فاتورة شراء بلا مواد في النسخة.');
    }

    final cancellations = <Map<String, Object?>>[];
    final cancelled = <int>{};
    for (final v in withCancellations ? f<List>(root, 'cancellations') : []) {
      final j = obj(v, {'invoiceId', 'reason', 'cancelledAt'});
      final id = f<int>(j, 'invoiceId');
      final reason = f<String>(j, 'reason');
      if (!invoiceIds.contains(id) ||
          !cancelled.add(id) ||
          reason.trim().isEmpty ||
          reason.length > maxReasonLength) {
        throw const FormatException('إلغاء فاتورة غير صالح في النسخة.');
      }
      cancellations.add({
        'invoiceId': id,
        'reason': reason,
        'cancelledAt': date(j, 'cancelledAt'),
      });
    }
    // A cancelled invoice has every receipt reversed; any other has none.
    for (final m in ledger.movements) {
      if (m.kind != StockMovementKind.receipt) continue;
      final id = int.parse(m.reference.substring('invoice:'.length));
      if (ledger.isReversed(m.id) != cancelled.contains(id)) {
        throw FormatException('عكس فاتورة الشراء $id لا يطابق حالتها.');
      }
    }

    // Net consumption of every cut job against its plans.
    for (final MapEntry(key: id, value: (confirmed, plans)) in jobs.entries) {
      final net = <StockKey, int>{};
      for (final m in ledger.movements) {
        if (m.reference == 'cut-job:$id') {
          net[m.key] = (net[m.key] ?? 0) + m.quantity;
        }
      }
      net.removeWhere((_, q) => q == 0);
      if (net.isEmpty) continue;
      final expected = {
        for (final m in consumptionFromPlans(
          plans: plans,
          idPrefix: 'check',
          reference: 'cut-job:$id',
        ).movements)
          m.key: m.quantity,
      };
      if (!confirmed ||
          net.length != expected.length ||
          net.entries.any((e) => expected[e.key] != e.value)) {
        throw FormatException('استهلاك خطة القص $id لا يطابق حالتها.');
      }
    }

    final minimums = <Map<String, Object?>>[];
    final minKeys = <StockKey>{};
    for (final v in f<List>(root, 'minimums')) {
      final j = obj(v, {'materialCode', 'colour', 'unit', 'minimum'});
      final key = StockKey(
        f<String>(j, 'materialCode'),
        f<String>(j, 'colour'),
      );
      final unit = UsageUnit.values.byName(f<String>(j, 'unit'));
      final min = StockMinimum(key, unit, f<int>(j, 'minimum'));
      final known = ledger.unitOf(key);
      if (!minKeys.add(key) || (known != null && known != unit)) {
        throw const FormatException('حد أدنى غير صالح في النسخة.');
      }
      minimums.add({
        'materialCode': key.materialCode,
        'colour': key.colour,
        'unit': unit.name,
        'minimum': min.minimum,
      });
    }
    return StockRows(invoices, movements, minimums, cancellations);
  }

  Future<void> clear() async {
    await db.customStatement('DELETE FROM purchase_invoice_cancellations');
    await db.customStatement('DELETE FROM stock_movements');
    await db.customStatement('DELETE FROM purchase_invoices');
    await db.customStatement('DELETE FROM stock_minimums');
  }

  Future<void> insertRows(StockRows rows) async {
    for (final i in rows.invoices) {
      await db.customStatement(
        'INSERT INTO purchase_invoices(id,supplier,number,date,created_at) VALUES(?,?,?,?,?)',
        [i['id'], i['supplier'], i['number'], i['date'], i['createdAt']],
      );
    }
    for (final m in rows.movements) {
      final movement = m['movement']! as StockMovement;
      await db.customStatement(
        'INSERT INTO stock_movements(seq,id,json,date) VALUES(?,?,?,?)',
        [m['seq'], movement.id, jsonEncode(movement.toJson()), m['date']],
      );
    }
    for (final n in rows.minimums) {
      await db.customStatement(
        'INSERT INTO stock_minimums(material_code,colour,unit,minimum) VALUES(?,?,?,?)',
        [n['materialCode'], n['colour'], n['unit'], n['minimum']],
      );
    }
    for (final c in rows.cancellations) {
      await db.customStatement(
        'INSERT INTO purchase_invoice_cancellations(invoice_id,reason,cancelled_at) VALUES(?,?,?)',
        [c['invoiceId'], c['reason'], c['cancelledAt']],
      );
    }
  }
}
