import 'package:drift/drift.dart';

import 'database.dart';
import 'finance_repository.dart';
import 'measurement_repository.dart';

/// Arabic labels for [orderStages] (plan #81).
const orderStageLabels = {
  'quote': 'عرض سعر',
  'approved': 'موافَق عليها',
  'production': 'في التصنيع',
  'installed': 'رُكّبت',
  'closed': 'مغلقة',
};

class OrderSummary {
  const OrderSummary({
    required this.id,
    required this.title,
    required this.customerId,
    required this.customerName,
    required this.stage,
    required this.itemCount,
    required this.updatedAt,
  });
  final int id;
  final String title;
  final int customerId;
  final String customerName;
  final String stage;
  final int itemCount;
  final DateTime updatedAt;
}

/// One design in an order, with the listing columns of the saved design.
class OrderLine {
  const OrderLine({
    required this.itemId,
    required this.designId,
    required this.title,
    required this.location,
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
    required this.hasResult,
  });
  final int itemId;
  final int designId;
  final String title;
  final String location;
  final int widthMm;
  final int heightMm;
  final int quantity;
  final bool hasResult;
}

/// Customers, orders and the designs in each order. Refusals are
/// [FormatException]s with an Arabic message for the screen.
class OrderRepository {
  OrderRepository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _clock;

  static String _text(
    String v,
    int max,
    String label, {
    bool required = false,
  }) {
    final t = v.trim();
    if (required && t.isEmpty) throw FormatException('أدخل $label.');
    if (t.length > max) throw FormatException('$label: الحد $max حرفاً.');
    return t;
  }

  // ---------------------------------------------------------------- customers

  Future<int> createCustomer({
    required String name,
    String phone = '',
    String address = '',
    String notes = '',
  }) {
    final now = _clock();
    return db
        .into(db.customers)
        .insert(
          CustomersCompanion.insert(
            name: _text(name, 120, 'اسم الزبون', required: true),
            phone: _text(phone, 40, 'الهاتف'),
            address: _text(address, 200, 'العنوان'),
            notes: _text(notes, 1000, 'الملاحظات'),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> updateCustomer(
    int id, {
    required String name,
    required String phone,
    required String address,
    required String notes,
  }) async {
    final count = await (db.update(db.customers)..where((t) => t.id.equals(id)))
        .write(
          CustomersCompanion(
            name: Value(_text(name, 120, 'اسم الزبون', required: true)),
            phone: Value(_text(phone, 40, 'الهاتف')),
            address: Value(_text(address, 200, 'العنوان')),
            notes: Value(_text(notes, 1000, 'الملاحظات')),
            updatedAt: Value(_clock()),
          ),
        );
    if (count != 1) throw const FormatException('الزبون غير موجود.');
  }

  /// Customers by name; [search] matches name or phone.
  Future<List<Customer>> customers({String search = ''}) {
    final q = db.select(db.customers)
      ..orderBy([
        (t) => OrderingTerm.asc(t.name),
        (t) => OrderingTerm.asc(t.id),
      ]);
    final s = search.trim();
    if (s.isNotEmpty) {
      q.where((t) => t.name.contains(s) | t.phone.contains(s));
    }
    return q.get();
  }

  Future<Customer> customer(int id) async {
    final c = await (db.select(
      db.customers,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (c == null) throw const FormatException('الزبون غير موجود.');
    return c;
  }

  /// Refused while the customer still has orders.
  Future<void> deleteCustomer(int id) async {
    final orders = await (db.select(
      db.orders,
    )..where((t) => t.customerId.equals(id))).get();
    if (orders.isNotEmpty) {
      throw const FormatException('للزبون طلبيات؛ احذفها أولاً.');
    }
    if (await MeasurementRepository(db).hasSheetsForCustomer(id)) {
      throw const FormatException('للزبون أوراق قياس؛ لا يمكن حذفه.');
    }
    await (db.delete(db.customers)..where((t) => t.id.equals(id))).go();
  }

  // ------------------------------------------------------------------- orders

  Future<int> createOrder({
    required int customerId,
    required String title,
  }) async {
    await customer(customerId);
    final now = _clock();
    return db
        .into(db.orders)
        .insert(
          OrdersCompanion.insert(
            customerId: customerId,
            title: _text(title, 120, 'اسم الطلبية', required: true),
            stage: orderStages.first,
            notes: '',
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<Order> order(int id) async {
    final o = await (db.select(
      db.orders,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (o == null) throw const FormatException('الطلبية غير موجودة.');
    return o;
  }

  Future<void> updateOrder(
    int id, {
    required String title,
    required String stage,
    required String notes,
  }) async {
    if (!orderStages.contains(stage)) {
      throw const FormatException('مرحلة غير معروفة.');
    }
    final count = await (db.update(db.orders)..where((t) => t.id.equals(id)))
        .write(
          OrdersCompanion(
            title: Value(_text(title, 120, 'اسم الطلبية', required: true)),
            stage: Value(stage),
            notes: Value(_text(notes, 1000, 'الملاحظات')),
            updatedAt: Value(_clock()),
          ),
        );
    if (count != 1) throw const FormatException('الطلبية غير موجودة.');
  }

  /// Refused once a quote was issued for the order (quotes are records).
  Future<void> deleteOrder(int id) async {
    final quotes = await (db.select(
      db.orderQuotes,
    )..where((t) => t.orderId.equals(id) & t.deletedAt.isNull())).get();
    if (quotes.isNotEmpty) {
      throw const FormatException('صدر للطلبية عرض سعر؛ لا يمكن حذفها.');
    }
    if (await FinanceRepository(db).hasRows(id)) {
      throw const FormatException(
        'للطلبية مبلغ أو دفعات أو مصاريف؛ لا يمكن حذفها.',
      );
    }
    await MeasurementRepository(db).unlinkOrder(id);
    await (db.delete(db.orders)..where((t) => t.id.equals(id))).go();
  }

  /// Orders, most recently changed first; optionally of one customer or
  /// matching [search] in the order title or customer name.
  Future<List<OrderSummary>> orders({
    int? customerId,
    String search = '',
  }) async {
    final count = db.orderItems.id.count();
    final q =
        db.select(db.orders).join([
            innerJoin(
              db.customers,
              db.customers.id.equalsExp(db.orders.customerId),
            ),
            leftOuterJoin(
              db.orderItems,
              db.orderItems.orderId.equalsExp(db.orders.id),
            ),
          ])
          ..addColumns([count])
          ..groupBy([db.orders.id])
          ..orderBy([
            OrderingTerm.desc(db.orders.updatedAt),
            OrderingTerm.desc(db.orders.id),
          ]);
    if (customerId != null) q.where(db.orders.customerId.equals(customerId));
    final s = search.trim();
    if (s.isNotEmpty) {
      q.where(db.orders.title.contains(s) | db.customers.name.contains(s));
    }
    return [
      for (final r in await q.get())
        OrderSummary(
          id: r.readTable(db.orders).id,
          title: r.readTable(db.orders).title,
          customerId: r.readTable(db.customers).id,
          customerName: r.readTable(db.customers).name,
          stage: r.readTable(db.orders).stage,
          itemCount: r.read(count) ?? 0,
          updatedAt: r.readTable(db.orders).updatedAt,
        ),
    ];
  }

  // -------------------------------------------------------------------- items

  Future<List<OrderLine>> lines(int orderId) async {
    final rows =
        await (db.select(db.orderItems).join([
                innerJoin(
                  db.savedDesigns,
                  db.savedDesigns.id.equalsExp(db.orderItems.designId),
                ),
              ])
              ..where(db.orderItems.orderId.equals(orderId))
              ..orderBy([
                OrderingTerm.asc(db.orderItems.position),
                OrderingTerm.asc(db.orderItems.id),
              ]))
            .get();
    return [
      for (final r in rows)
        OrderLine(
          itemId: r.readTable(db.orderItems).id,
          designId: r.readTable(db.savedDesigns).id,
          title: r.readTable(db.savedDesigns).title,
          location: r.readTable(db.orderItems).location,
          widthMm: r.readTable(db.savedDesigns).widthMm,
          heightMm: r.readTable(db.savedDesigns).heightMm,
          quantity: r.readTable(db.savedDesigns).quantity,
          hasResult: r.readTable(db.savedDesigns).hasResult,
        ),
    ];
  }

  Future<void> addDesign(int orderId, int designId, {String location = ''}) =>
      db.transaction(() async {
        await order(orderId);
        final design = await (db.select(
          db.savedDesigns,
        )..where((t) => t.id.equals(designId))).getSingleOrNull();
        if (design == null) throw const FormatException('التصميم غير موجود.');
        final existing = await (db.select(
          db.orderItems,
        )..where((t) => t.orderId.equals(orderId))).get();
        if (existing.any((e) => e.designId == designId)) {
          throw const FormatException('التصميم موجود في الطلبية.');
        }
        final next = existing.isEmpty
            ? 1
            : existing.map((e) => e.position).reduce((a, b) => a > b ? a : b) +
                  1;
        await db
            .into(db.orderItems)
            .insert(
              OrderItemsCompanion.insert(
                orderId: orderId,
                designId: designId,
                position: next,
                location: _text(location, 120, 'المكان'),
              ),
            );
        await _touch(orderId);
      });

  Future<void> setLocation(int itemId, String location) async {
    final item = await _item(itemId);
    await (db.update(db.orderItems)..where((t) => t.id.equals(itemId))).write(
      OrderItemsCompanion(location: Value(_text(location, 120, 'المكان'))),
    );
    await _touch(item.orderId);
  }

  Future<void> removeItem(int itemId) async {
    final item = await _item(itemId);
    await (db.delete(db.orderItems)..where((t) => t.id.equals(itemId))).go();
    await _touch(item.orderId);
  }

  /// Moves an item one place up (-1) or down (+1); no-op at the ends.
  Future<void> move(int itemId, int direction) => db.transaction(() async {
    final item = await _item(itemId);
    final list =
        await (db.select(db.orderItems)
              ..where((t) => t.orderId.equals(item.orderId))
              ..orderBy([
                (t) => OrderingTerm.asc(t.position),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();
    final i = list.indexWhere((e) => e.id == itemId);
    final j = i + direction.sign;
    if (j < 0 || j >= list.length) return;
    final reordered = [...list]
      ..removeAt(i)
      ..insert(j, list[i]);
    for (final (k, e) in reordered.indexed) {
      await (db.update(db.orderItems)..where((t) => t.id.equals(e.id))).write(
        OrderItemsCompanion(position: Value(k + 1)),
      );
    }
    await _touch(item.orderId);
  });

  /// Order ids that contain [designId] (a design in an order is not deleted).
  Future<List<int>> ordersUsingDesign(int designId) async => [
    for (final r in await (db.select(
      db.orderItems,
    )..where((t) => t.designId.equals(designId))).get())
      r.orderId,
  ];

  Future<OrderItem> _item(int id) async {
    final item = await (db.select(
      db.orderItems,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (item == null) throw const FormatException('البند غير موجود.');
    return item;
  }

  Future<void> _touch(int orderId) =>
      (db.update(db.orders)..where((t) => t.id.equals(orderId))).write(
        OrdersCompanion(updatedAt: Value(_clock())),
      );

  // ------------------------------------------------------------------- backup

  Future<Map<String, Object?>> exportRows() async => {
    'customers': [
      for (final c in await (db.select(
        db.customers,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get())
        {
          'id': c.id,
          'name': c.name,
          'phone': c.phone,
          'address': c.address,
          'notes': c.notes,
          'createdAt': c.createdAt.toUtc().toIso8601String(),
          'updatedAt': c.updatedAt.toUtc().toIso8601String(),
        },
    ],
    'orders': [
      for (final o in await (db.select(
        db.orders,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get())
        {
          'id': o.id,
          'customerId': o.customerId,
          'title': o.title,
          'stage': o.stage,
          'notes': o.notes,
          'createdAt': o.createdAt.toUtc().toIso8601String(),
          'updatedAt': o.updatedAt.toUtc().toIso8601String(),
        },
    ],
    'items': [
      for (final i in await (db.select(
        db.orderItems,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get())
        {
          'id': i.id,
          'orderId': i.orderId,
          'designId': i.designId,
          'position': i.position,
          'location': i.location,
        },
    ],
  };

  /// Strictly parses [raw] (from [exportRows]); [designIds] are the designs in
  /// the same backup. Throws [FormatException] on anything inconsistent.
  static OrderRows parseRows(Object? raw, Set<int> designIds) {
    try {
      final j = raw as Map;
      DateTime date(Object? v) => DateTime.parse(v as String);
      String text(Object? v, int max, {bool required = false}) {
        final s = v as String;
        if (s.length > max || (required && s.trim().isEmpty)) {
          throw const FormatException('text');
        }
        return s;
      }

      final customerIds = <int>{};
      final customers = [
        for (final c in j['customers'] as List)
          (() {
            final id = c['id'] as int;
            if (id <= 0 || !customerIds.add(id)) {
              throw const FormatException('id');
            }
            return CustomersCompanion.insert(
              id: Value(id),
              name: text(c['name'], 120, required: true),
              phone: text(c['phone'], 40),
              address: text(c['address'], 200),
              notes: text(c['notes'], 1000),
              createdAt: date(c['createdAt']),
              updatedAt: date(c['updatedAt']),
            );
          })(),
      ];
      final orderIds = <int>{};
      final orders = [
        for (final o in j['orders'] as List)
          (() {
            final id = o['id'] as int;
            final customerId = o['customerId'] as int;
            final stage = o['stage'] as String;
            if (id <= 0 ||
                !orderIds.add(id) ||
                !customerIds.contains(customerId) ||
                !orderStages.contains(stage)) {
              throw const FormatException('order');
            }
            return OrdersCompanion.insert(
              id: Value(id),
              customerId: customerId,
              title: text(o['title'], 120, required: true),
              stage: stage,
              notes: text(o['notes'], 1000),
              createdAt: date(o['createdAt']),
              updatedAt: date(o['updatedAt']),
            );
          })(),
      ];
      final itemIds = <int>{};
      final pairs = <String>{};
      final items = [
        for (final i in j['items'] as List)
          (() {
            final id = i['id'] as int;
            final orderId = i['orderId'] as int;
            final designId = i['designId'] as int;
            if (id <= 0 ||
                !itemIds.add(id) ||
                !orderIds.contains(orderId) ||
                !designIds.contains(designId) ||
                !pairs.add('$orderId:$designId')) {
              throw const FormatException('item');
            }
            return OrderItemsCompanion.insert(
              id: Value(id),
              orderId: orderId,
              designId: designId,
              position: i['position'] as int,
              location: text(i['location'], 120),
            );
          })(),
      ];
      return OrderRows(customers, orders, items, orderIds);
    } catch (_) {
      throw const FormatException('بيانات الزبائن والطلبيات غير صالحة.');
    }
  }

  /// Replaces customers, orders and items. Run inside the restore transaction,
  /// after order quotes were cleared and before designs are replaced.
  Future<void> clear() async {
    await db.delete(db.orderItems).go();
    await db.delete(db.orders).go();
    await db.delete(db.customers).go();
  }

  Future<void> insertRows(OrderRows rows) => db.batch((b) {
    b.insertAll(db.customers, rows.customers);
    b.insertAll(db.orders, rows.orders);
    b.insertAll(db.orderItems, rows.items);
  });
}

class OrderRows {
  const OrderRows(this.customers, this.orders, this.items, this.orderIds);
  Set<int> get customerIds => {for (final c in customers) c.id.value};
  final List<CustomersCompanion> customers;
  final List<OrdersCompanion> orders;
  final List<OrderItemsCompanion> items;
  final Set<int> orderIds;
}
