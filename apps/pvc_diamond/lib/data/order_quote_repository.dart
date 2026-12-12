import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'database.dart';
import 'finance_repository.dart';
import 'pricing_models.dart';
import 'quote_repository.dart' show newUuid;

/// One design in an order quote: a frozen snapshot, never re-read later.
class OrderQuoteItem {
  OrderQuoteItem({
    required this.title,
    required this.location,
    required this.design,
    this.cost = '',
    this.fixedPrice = '',
    this.glassSpec = '',
  });
  final String title;
  final String location;
  final DesignSnapshot design;

  /// Per-item unit cost / final unit price, used by the cost and fixed
  /// methods (empty when not needed).
  final String cost;
  final String fixedPrice;

  /// The design's glass specification (e.g. «دبل 4+16+4»), frozen when the
  /// quote is issued; empty when none was set. Display only: never priced.
  /// Written to JSON only when set, so quotes issued before this field
  /// existed read and re-encode unchanged.
  final String glassSpec;

  String get description =>
      location.trim().isEmpty ? title : '$title — ${location.trim()}';

  Map<String, Object?> toJson() => {
    'title': title,
    'location': location,
    'design': design.toJson(),
    'cost': cost,
    'fixedPrice': fixedPrice,
    if (glassSpec.isNotEmpty) 'glassSpec': glassSpec,
  };

  factory OrderQuoteItem.fromJson(Map<String, Object?> j) {
    final glass = j['glassSpec'];
    final hasGlass = j.containsKey('glassSpec');
    if (j.length != (hasGlass ? 6 : 5) ||
        (hasGlass &&
            (glass is! String ||
                glass.isEmpty ||
                glass != glass.trim() ||
                glass.length > 200 ||
                glass.contains(RegExp(r'[\r\n]'))))) {
      throw const FormatException('Invalid order quote item');
    }
    return OrderQuoteItem(
      title: j['title'] as String,
      location: j['location'] as String,
      design: DesignSnapshot.fromJson(
        Map<String, Object?>.from(j['design'] as Map),
      ),
      cost: j['cost'] as String,
      fixedPrice: j['fixedPrice'] as String,
      glassSpec: hasGlass ? glass as String : '',
    );
  }
}

/// Everything an order quote is computed from; stored with the result.
class OrderQuoteInput {
  OrderQuoteInput({
    required this.fields,
    required this.items,
    required this.extras,
  });
  final Fields fields;
  final List<OrderQuoteItem> items;
  final List<Fields> extras;

  Map<String, Object?> toJson() => {
    'fields': fields,
    'items': [for (final i in items) i.toJson()],
    'extras': extras,
  };

  factory OrderQuoteInput.fromJson(Map<String, Object?> j) => OrderQuoteInput(
    fields: readFields(j['fields']),
    items: [
      for (final i in j['items'] as List)
        OrderQuoteItem.fromJson(Map<String, Object?>.from(i as Map)),
    ],
    extras: [for (final e in j['extras'] as List) readFields(e)],
  );

  Quote calculate() {
    if (items.isEmpty) {
      throw const FormatException('أضف بنداً واحداً على الأقل.');
    }
    return priceItems(fields, [
      for (final i in items)
        PriceableItem(
          description: i.description,
          quantity: i.design.design.quantity,
          areaMm2: i.design.design.widthMm * i.design.design.heightMm,
          cost: i.cost,
          fixedPrice: i.fixedPrice,
        ),
    ], extras);
  }
}

class IssuedOrderQuote {
  IssuedOrderQuote(this.row)
    : input = OrderQuoteInput.fromJson(
        Map<String, Object?>.from(jsonDecode(row.inputJson) as Map),
      ),
      result = quoteRead(jsonDecode(row.resultJson));
  final OrderQuote row;
  final OrderQuoteInput input;
  final Quote result;
  DateTime get expiresAt => row.createdAt.add(
    Duration(days: decimalInput(input.fields['validDays'], 0, 'مدة الصلاحية')!),
  );
}

void _checkEnvelope(Fields f) {
  if ((f['number'] ?? '').trim().isEmpty ||
      (f['customer'] ?? '').trim().isEmpty ||
      (f['workshop'] ?? '').trim().isEmpty) {
    throw const FormatException('أدخل رقم العرض واسم الزبون وبيانات الورشة.');
  }
  final days = decimalInput(f['validDays'], 0, 'مدة الصلاحية')!;
  if (days <= 0 || days > 3650) {
    throw const FormatException('أدخل مدة صلاحية صحيحة.');
  }
}

/// Issued order quotes: immutable versions, soft deletion only.
class OrderQuoteRepository {
  OrderQuoteRepository(this.db, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() clock;

  Future<List<IssuedOrderQuote>> list(int orderId) async => [
    for (final row
        in await (db.select(db.orderQuotes)
              ..where((t) => t.orderId.equals(orderId) & t.deletedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm.desc(t.createdAt),
                (t) => OrderingTerm.desc(t.version),
              ]))
            .get())
      IssuedOrderQuote(row),
  ];

  /// Prices [input] (the only calculation; never recomputed on read) and
  /// stores it as version 1, or the next version of [rootId].
  Future<IssuedOrderQuote> issue(
    int orderId,
    OrderQuoteInput input, {
    String? rootId,
  }) async {
    _checkEnvelope(input.fields);
    final result = input.calculate();
    amountInArabicWords(result.total);
    return db.transaction(() async {
      final order = await (db.select(
        db.orders,
      )..where((t) => t.id.equals(orderId))).getSingleOrNull();
      if (order == null) throw const FormatException('الطلبية غير موجودة.');
      final previous = rootId == null
          ? <OrderQuote>[]
          : await (db.select(
              db.orderQuotes,
            )..where((t) => t.rootId.equals(rootId))).get();
      if (rootId != null &&
          (previous.isEmpty || previous.any((q) => q.orderId != orderId))) {
        throw const FormatException('سلسلة نسخ العرض غير موجودة لهذه الطلبية.');
      }
      await FinanceRepository.checkOrderCurrency(db, orderId, result.currency);
      final id = newUuid();
      final version = previous.isEmpty
          ? 1
          : previous.map((q) => q.version).reduce(max) + 1;
      final now = clock().toUtc();
      await db
          .into(db.orderQuotes)
          .insert(
            OrderQuotesCompanion.insert(
              id: id,
              rootId: rootId ?? id,
              version: version,
              orderId: orderId,
              inputJson: jsonEncode(input.toJson()),
              resultJson: jsonEncode(quoteJson(result)),
              createdAt: now,
              updatedAt: now,
            ),
          );
      return IssuedOrderQuote(
        await (db.select(
          db.orderQuotes,
        )..where((t) => t.id.equals(id))).getSingle(),
      );
    });
  }

  Future<void> softDelete(String id) =>
      (db.update(db.orderQuotes)..where((t) => t.id.equals(id))).write(
        OrderQuotesCompanion(
          deletedAt: Value(clock().toUtc()),
          updatedAt: Value(clock().toUtc()),
        ),
      );

  Future<List<Map<String, Object?>>> exportRows() async => [
    for (final r in await (db.select(
      db.orderQuotes,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get())
      {
        'id': r.id,
        'rootId': r.rootId,
        'version': r.version,
        'orderId': r.orderId,
        'input': jsonDecode(r.inputJson),
        'result': jsonDecode(r.resultJson),
        'createdAt': r.createdAt.toUtc().toIso8601String(),
        'updatedAt': r.updatedAt.toUtc().toIso8601String(),
        'deletedAt': r.deletedAt?.toUtc().toIso8601String(),
      },
  ];

  static List<OrderQuotesCompanion> parseRows(Object? raw, Set<int> orderIds) {
    try {
      final ids = <String>{};
      final versions = <String>{};
      final uuid = RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$');
      return [
        for (final j in raw as List)
          (() {
            final id = j['id'] as String;
            final root = j['rootId'] as String;
            final version = j['version'] as int;
            final orderId = j['orderId'] as int;
            if (!uuid.hasMatch(id) ||
                !uuid.hasMatch(root) ||
                !ids.add(id) ||
                version <= 0 ||
                !orderIds.contains(orderId) ||
                !versions.add('$root:$version')) {
              throw const FormatException('identity');
            }
            final input = OrderQuoteInput.fromJson(
              Map<String, Object?>.from(j['input'] as Map),
            );
            final result = quoteRead(j['result']);
            _checkEnvelope(input.fields);
            if (input.fields['currency'] != result.currency.name ||
                input.items.isEmpty) {
              throw const FormatException('envelope');
            }
            final created = DateTime.parse(j['createdAt'] as String);
            final updated = DateTime.parse(j['updatedAt'] as String);
            if (updated.isBefore(created)) throw const FormatException('dates');
            amountInArabicWords(result.total);
            return OrderQuotesCompanion.insert(
              id: id,
              rootId: root,
              version: version,
              orderId: orderId,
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
      throw const FormatException('بيانات عروض أسعار الطلبيات غير صالحة.');
    }
  }

  Future<void> clear() => db.delete(db.orderQuotes).go();

  Future<void> insertRows(List<OrderQuotesCompanion> rows) =>
      db.batch((b) => b.insertAll(db.orderQuotes, rows));
}
