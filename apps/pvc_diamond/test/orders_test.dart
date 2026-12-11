import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/order_quote_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/pricing_models.dart';
import 'package:pvc_engine/pvc_engine.dart';

DesignSnapshot snapshot(int w, int h, {int quantity = 1}) =>
    DesignSnapshot.calculate(
      GridWindowDesign.single(
        WindowDesign(
          widthMm: w,
          heightMm: h,
          quantity: quantity,
          opening: OpeningMode.hingedRight,
          system: experimentalAtlantik750.reference,
        ),
      ),
      experimentalAtlantik750,
    );

/// TEST-ONLY pricing: 10,000 SYP per m², no tax, no discount.
Fields pricing() => {
  ...pricingDefaults(),
  'areaPrice': '10000',
  'workshop': 'ورشة الاختبار',
  'customer': 'أبو محمد',
  'number': 'Q-1',
  'validDays': '15',
};

Future<(AppDatabase, OrderRepository, int, int, int)> fixture() async {
  final db = AppDatabase(NativeDatabase.memory());
  final designs = DesignRepository(db);
  final a = await designs.create('شباك صالون', snapshot(1500, 1500));
  final b = await designs.create(
    'شباك غرفة',
    snapshot(1000, 1200, quantity: 2),
  );
  return (db, OrderRepository(db), a, b, 0);
}

void main() {
  test('customers: create, search, update, validation', () async {
    final (db, repo, _, _, _) = await fixture();
    final id = await repo.createCustomer(name: ' أبو محمد ', phone: '0933');
    await repo.createCustomer(name: 'سامر');
    expect((await repo.customer(id)).name, 'أبو محمد');
    expect((await repo.customers(search: '0933')).single.id, id);
    expect((await repo.customers()).map((c) => c.name), ['أبو محمد', 'سامر']);
    await repo.updateCustomer(
      id,
      name: 'أبو محمد الحلبي',
      phone: '0933',
      address: 'حلب',
      notes: '',
    );
    expect((await repo.customer(id)).address, 'حلب');
    expect(() => repo.createCustomer(name: '  '), throwsFormatException);
    expect(
      () => repo.createCustomer(name: 'x', phone: '1' * 41),
      throwsFormatException,
    );
    await db.close();
  });

  test(
    'orders: add designs, location, order, duplicates, deletion rules',
    () async {
      final (db, repo, a, b, _) = await fixture();
      final c = await repo.createCustomer(name: 'أبو محمد');
      final o = await repo.createOrder(customerId: c, title: 'بيت المزة');
      await repo.addDesign(o, a, location: 'صالون');
      await repo.addDesign(o, b);
      await expectLater(repo.addDesign(o, a), throwsFormatException);
      var lines = await repo.lines(o);
      expect(lines.map((l) => l.title), ['شباك صالون', 'شباك غرفة']);
      expect(lines.first.location, 'صالون');
      await repo.move(lines.last.itemId, -1);
      lines = await repo.lines(o);
      expect(lines.map((l) => l.designId), [b, a]);
      await repo.move(lines.first.itemId, -1); // already first: no-op
      expect((await repo.lines(o)).map((l) => l.designId), [b, a]);
      await repo.setLocation(lines.first.itemId, 'غرفة النوم');
      expect((await repo.lines(o)).first.location, 'غرفة النوم');

      final summary = (await repo.orders()).single;
      expect(
        (summary.customerName, summary.itemCount, summary.stage),
        ('أبو محمد', 2, 'quote'),
      );
      expect((await repo.orders(search: 'المزة')).length, 1);
      expect((await repo.orders(search: 'لا يوجد')).length, 0);

      await repo.updateOrder(
        o,
        title: 'بيت المزة',
        stage: 'production',
        notes: '',
      );
      expect((await repo.order(o)).stage, 'production');
      await expectLater(
        repo.updateOrder(o, title: 'x', stage: 'lost', notes: ''),
        throwsFormatException,
      );

      // A design in an order cannot be deleted; a customer with orders neither.
      expect(await repo.ordersUsingDesign(a), [o]);
      await expectLater(DesignRepository(db).delete(a), throwsA(anything));
      await expectLater(repo.deleteCustomer(c), throwsFormatException);

      await repo.removeItem(lines.first.itemId);
      expect((await repo.lines(o)).length, 1);
      await repo.deleteOrder(o);
      expect(await repo.orders(), isEmpty);
      await repo.deleteCustomer(c);
      expect(await repo.customers(), isEmpty);
      await db.close();
    },
  );

  test(
    'order quote prices every design, versions, freezes and refuses',
    () async {
      final (db, repo, a, b, _) = await fixture();
      final c = await repo.createCustomer(name: 'أبو محمد');
      final o = await repo.createOrder(customerId: c, title: 'بيت المزة');
      final designs = DesignRepository(db);
      OrderQuoteInput input(Fields f) => OrderQuoteInput(
        fields: f,
        items: [
          OrderQuoteItem(
            title: 'شباك صالون',
            location: 'صالون',
            design: snapshot(1500, 1500),
          ),
          OrderQuoteItem(
            title: 'شباك غرفة',
            location: '',
            design: snapshot(1000, 1200, quantity: 2),
          ),
        ],
        extras: [
          {'description': 'تركيب', 'quantity': '3', 'price': '5000'},
        ],
      );
      final quotes = OrderQuoteRepository(
        db,
        clock: () => DateTime.utc(2026, 12, 11),
      );
      final q1 = await quotes.issue(o, input(pricing()));
      // 2.25 m² × 10,000 = 22,500; 1.2 m² × 10,000 = 12,000 × 2; 3 × 5,000.
      expect(q1.result.lines.map((l) => l.total.minor), [22500, 24000, 15000]);
      expect(q1.result.total, const Money(Currency.syp, 61500));
      expect(q1.result.lines.first.description, 'شباك صالون — صالون');
      expect(q1.row.version, 1);
      expect(q1.expiresAt.toUtc(), DateTime.utc(2026, 12, 26));

      final q2 = await quotes.issue(
        o,
        input({...pricing(), 'areaPrice': '12000'}),
        rootId: q1.row.rootId,
      );
      expect(q2.row.version, 2);
      expect((await quotes.list(o)).length, 2);
      // Later design edits never change an issued quote.
      await designs.update(a, 'شباك صالون', snapshot(2000, 1500));
      expect((await quotes.list(o)).last.result.total.minor, 61500);

      await expectLater(
        quotes.issue(o, input({...pricing(), 'number': ''})),
        throwsFormatException,
      );
      await expectLater(
        quotes.issue(
          o,
          OrderQuoteInput(fields: pricing(), items: const [], extras: const []),
        ),
        throwsFormatException,
      );
      await expectLater(
        quotes.issue(o, input(pricing()), rootId: 'missing'),
        throwsFormatException,
      );
      // An order with an issued quote is a record: it cannot be deleted.
      await expectLater(repo.deleteOrder(o), throwsFormatException);
      expect(b, isPositive);
      await db.close();
    },
  );

  test(
    'backup v6 round trip; corrupt orders refused; old files guarded',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_orders');
      final (db, repo, a, b, _) = await fixture();
      final c = await repo.createCustomer(name: 'أبو محمد', phone: '0933');
      final o = await repo.createOrder(customerId: c, title: 'بيت المزة');
      await repo.addDesign(o, a, location: 'صالون');
      await repo.addDesign(o, b);
      final quotes = OrderQuoteRepository(db);
      await quotes.issue(
        o,
        OrderQuoteInput(
          fields: pricing(),
          items: [
            OrderQuoteItem(
              title: 'شباك',
              location: '',
              design: snapshot(1500, 1500),
            ),
          ],
          extras: const [],
        ),
      );
      final backups = BackupService(DesignRepository(db), dir);
      final file = await backups.create();
      final doc =
          jsonDecode(await File(file.path).readAsString())
              as Map<String, dynamic>;
      expect(doc['version'], backupFormatVersion);

      await repo.removeItem((await repo.lines(o)).first.itemId);
      await repo.createCustomer(name: 'زبون بعد النسخ');
      await backups.restore(file.path);
      expect((await repo.customers()).map((x) => x.name), ['أبو محمد']);
      expect((await repo.lines(o)).map((l) => l.location), ['صالون', '']);
      expect((await quotes.list(o)).single.result.total.minor, 22500);

      // An item pointing at a design that is not in the file is refused.
      final bad = jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;
      (bad['orders']['items'] as List).first['designId'] = 999;
      final badFile = File('${dir.path}/bad.json')
        ..writeAsStringSync(jsonEncode(bad));
      await expectLater(backups.restore(badFile.path), throwsFormatException);
      expect((await repo.lines(o)).length, 2, reason: 'database untouched');

      // A version-5 file (no orders) is refused while orders exist.
      final old = {...doc, 'version': 5}
        ..remove('orders')
        ..remove('orderQuotes');
      final oldFile = File('${dir.path}/v5.json')
        ..writeAsStringSync(jsonEncode(old));
      await expectLater(backups.restore(oldFile.path), throwsFormatException);
      expect((await repo.orders()).length, 1);
      await db.close();
      await dir.delete(recursive: true);
    },
  );

  test('migration 5 to 6 keeps designs and adds empty order tables', () async {
    final dir = await Directory.systemTemp.createTemp('pvc_5to6');
    final file = File('${dir.path}/db.sqlite');
    var db = AppDatabase(NativeDatabase(file));
    final id = await DesignRepository(db).create('محفوظ', snapshot(1500, 1500));
    for (final t in [
      'order_expenses',
      'order_receipts',
      'order_agreed_totals',
      'order_quotes',
      'order_items',
      'orders',
      'customers',
    ]) {
      await db.customStatement('DROP TABLE $t');
    }
    await db.customStatement('PRAGMA user_version=5');
    await db.close();
    db = AppDatabase(NativeDatabase(file));
    expect((await DesignRepository(db).load(id)).$1, 'محفوظ');
    final repo = OrderRepository(db);
    expect(await repo.orders(), isEmpty);
    final c = await repo.createCustomer(name: 'زبون');
    final o = await repo.createOrder(customerId: c, title: 'طلبية');
    await repo.addDesign(o, id);
    expect((await repo.lines(o)).single.title, 'محفوظ');
    expect(
      (await db.customSelect('PRAGMA user_version').getSingle())
          .data
          .values
          .single,
      db.schemaVersion,
    );
    await db.close();
    await dir.delete(recursive: true);
  });
}
