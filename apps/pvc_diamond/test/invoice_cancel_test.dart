import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/stock_repository.dart';
import 'package:pvc_diamond/features/stock/stock_pages.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'finance_ui_test.dart' show app, enter, inside;
import 'orders_ui_test.dart' show k, tapK;
import 'stock_test.dart'
    show balance, setup, stockSettings, twoDesignPlans, white;
import 'windows_findings_ui_test.dart' show phone, settle;

final day = DateTime(2026, 12, 3, 10);

Future<int> buy(StockRepository repo, String number, List<InvoiceLine> lines) =>
    repo.purchase(supplier: 'مورد', number: number, date: day, lines: lines);

String reason(Object? e) => (e as FormatException).message;

void main() {
  test('cancelling reverses every line exactly once, keeps the invoice, '
      'needs a reason and cannot be repeated', () async {
    final (db, repo, _) = await setup();
    final keep = await buy(repo, 'K-1', [InvoiceLine('F', 'أبيض', 4)]);
    final wrong = await buy(repo, 'W-2', [
      InvoiceLine('F', 'أبيض', 20),
      InvoiceLine('H', '', 3),
    ]);
    expect(await balance(repo, white), 24 * 6500);
    final rowsBefore = (await repo.rows()).length;

    await expectLater(
      repo.cancelInvoice(wrong, '  '),
      throwsA(predicate((e) => reason(e) == 'اكتب سبب إلغاء الفاتورة.')),
    );
    await repo.cancelInvoice(wrong, 'كمية خاطئة');
    expect(await balance(repo, white), 4 * 6500);
    expect(await balance(repo, StockKey('H')), 0);
    final rows = await repo.rows();
    expect(rows.length, rowsBefore + 2, reason: 'appended, nothing deleted');
    final reversals = rows
        .where((r) => r.movement.kind == StockMovementKind.reversal)
        .map((r) => (r.movement.reversesId, r.movement.reference))
        .toList();
    expect(reversals, [
      ('inv$wrong-1', 'invoice:$wrong'),
      ('inv$wrong-2', 'invoice:$wrong'),
    ]);
    expect(rows.last.movement.note, 'إلغاء فاتورة W-2 من مورد: كمية خاطئة');

    final views = {for (final v in await repo.invoiceViews()) v.id: v};
    expect(views[wrong]!.cancelled, isTrue);
    expect(views[wrong]!.cancelReason, 'كمية خاطئة');
    expect(views[wrong]!.lines, hasLength(2), reason: 'the invoice is kept');
    expect(views[keep]!.cancelled, isFalse);

    await expectLater(
      repo.cancelInvoice(wrong, 'مرة ثانية'),
      throwsA(predicate((e) => reason(e) == 'الفاتورة ملغاة مسبقاً.')),
    );
    expect((await repo.rows()).length, rowsBefore + 2);
    await db.close();
  });

  test('refused when the goods were already used; the items are named and '
      'nothing changes', () async {
    final (db, repo, production) = await setup();
    // 2 bars of F (13 m) and 30 m of S; a confirmed cut then uses F and S.
    final id = await buy(repo, 'P-9', [
      InvoiceLine('F', 'أبيض', 2),
      InvoiceLine('S', 'أبيض', 30),
      InvoiceLine('H', '', 1),
    ]);
    await production.confirm(
      await production.ensureJob('o', twoDesignPlans(const [])),
    );
    final f = await balance(repo, white);
    final before = jsonEncode(await repo.exportRows());
    Object? error;
    try {
      await repo.cancelInvoice(id, 'خطأ');
    } on FormatException catch (e) {
      error = e;
    }
    final message = reason(error!);
    expect(message, startsWith('لا يمكن إلغاء الفاتورة لأن بعض بضاعتها'));
    expect(message, contains('S · أبيض'));
    expect(message, contains('F · أبيض'));
    expect(message, isNot(contains('H')), reason: 'H was not used');
    expect(message, contains('الفاتورة 13 م'));
    expect(jsonEncode(await repo.exportRows()), before);
    expect(await balance(repo, white), f);
    expect((await repo.invoiceViews()).single.cancelled, isFalse);
    await db.close();
  });

  test('backup v12 carries the cancellation; a broken one is refused; '
      'a version 11 file still restores', () async {
    final dir = await Directory.systemTemp.createTemp('pvc_inv_cancel');
    final (db, repo, _) = await setup();
    final a = await buy(repo, 'A', [InvoiceLine('F', 'أبيض', 3)]);
    final b = await buy(repo, 'B', [InvoiceLine('H', '', 2)]);
    await repo.cancelInvoice(a, 'مكررة');
    final backups = BackupService(DesignRepository(db), dir);
    final file = await backups.create();
    final doc =
        jsonDecode(await File(file.path).readAsString())
            as Map<String, dynamic>;
    expect(doc['version'], 12);
    expect(doc['stock']['cancellations'], [
      {'invoiceId': a, 'reason': 'مكررة', 'cancelledAt': isA<String>()},
    ]);
    final before = jsonEncode(await repo.exportRows());

    final db2 = AppDatabase(NativeDatabase.memory());
    final b2 = BackupService(DesignRepository(db2), Directory('${dir.path}/2'));
    await b2.restore(file.path);
    final repo2 = StockRepository(db2);
    expect(jsonEncode(await repo2.exportRows()), before);
    expect(
      [for (final v in await repo2.invoiceViews()) (v.number, v.cancelled)],
      [('B', false), ('A', true)],
    );
    await expectLater(
      repo2.cancelInvoice(a, 'مرة أخرى'),
      throwsFormatException,
      reason: 'still cancelled after the round trip',
    );

    Future<void> refused(void Function(Map<String, dynamic>) corrupt) async {
      final bad = jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;
      corrupt(bad);
      final f = File('${dir.path}/bad.json')
        ..writeAsStringSync(jsonEncode(bad));
      await expectLater(b2.restore(f.path), throwsFormatException);
      expect(jsonEncode(await repo2.exportRows()), before, reason: 'untouched');
    }

    List cancels(Map<String, dynamic> d) => d['stock']['cancellations'] as List;
    // Cancellation without its reversal, reversal without cancellation.
    await refused((d) => cancels(d).clear());
    await refused(
      (d) => cancels(d).add({...cancels(d).single, 'invoiceId': b}),
    );
    await refused(
      (d) => cancels(d).add({...cancels(d).single, 'invoiceId': 404}),
    );
    await refused((d) => cancels(d).single['reason'] = ' ');
    await refused((d) => cancels(d).single['x'] = 1);
    await refused((d) => (d['stock'] as Map).remove('cancellations'));
    await refused(
      (d) => (d['stock']['movements'] as List).removeWhere(
        (m) => m['movement']['kind'] == 'reversal',
      ),
    );

    // A version 11 file (before cancellations) restores; one that carries
    // the key is refused (strict).
    final old = jsonDecode(jsonEncode(doc)) as Map<String, dynamic>;
    old['version'] = 11;
    (old['stock'] as Map).remove('cancellations');
    (old['stock']['movements'] as List).removeWhere(
      (m) => m['movement']['kind'] == 'reversal',
    );
    final oldFile = File('${dir.path}/v11.json')
      ..writeAsStringSync(jsonEncode(old));
    await b2.restore(oldFile.path);
    expect((await repo2.invoiceViews()).any((v) => v.cancelled), isFalse);
    expect(await balance(repo2, white), 3 * 6500);
    (old['stock'] as Map)['cancellations'] = [];
    oldFile.writeAsStringSync(jsonEncode(old));
    await expectLater(b2.restore(oldFile.path), throwsFormatException);

    await db.close();
    await db2.close();
    await dir.delete(recursive: true);
  });

  test('migration 10 to 11 on a file keeps invoices and stock', () async {
    final dir = await Directory.systemTemp.createTemp('pvc_10to11');
    final file = File('${dir.path}/db.sqlite');
    var db = AppDatabase(NativeDatabase(file));
    await ProductionRepository(db).saveSettings(stockSettings());
    final id = await buy(StockRepository(db), 'M-1', [
      InvoiceLine('F', 'أبيض', 5),
    ]);
    await db.customStatement('DROP TABLE purchase_invoice_cancellations');
    await db.customStatement('PRAGMA user_version=10');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    final repo = StockRepository(db);
    expect(await balance(repo, white), 5 * 6500);
    expect((await repo.invoiceViews()).single.number, 'M-1');
    await repo.cancelInvoice(id, 'تجربة');
    expect(await balance(repo, white), 0);
    expect(
      (await db.customSelect('PRAGMA user_version').getSingle())
          .data
          .values
          .single,
      11,
    );
    expect(db.schemaVersion, 11);
    await db.close();
    await dir.delete(recursive: true);
  });

  testWidgets('«فواتير الشراء»: cancel with a reason, shown crossed out; '
      'refusal shown in Arabic (390 wide)', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    late int used, wrong;
    await t.runAsync(() async {
      final production = ProductionRepository(db);
      await production.saveSettings(stockSettings());
      final repo = StockRepository(db);
      used = await buy(repo, 'U-1', [InvoiceLine('F', 'أبيض', 2)]);
      wrong = await buy(repo, 'W-1', [InvoiceLine('H', '', 2)]);
      await production.confirm(
        await production.ensureJob('o', twoDesignPlans(const [])),
      );
    });
    await t.pumpWidget(app(StockPage(db: db)));
    await settle(t);
    await tapK(t, 'stock-menu');
    await tapK(t, 'open-invoices');
    expect(k('invoice-$wrong'), findsOneWidget);

    await tapK(t, 'cancel-invoice-$used');
    await enter(t, 'cancel-reason', 'خطأ');
    await tapK(t, 'confirm-cancel-invoice');
    expect(inside('money-error', 'F · أبيض'), findsOneWidget);
    await t.tap(find.text('إلغاء').last);
    await settle(t);

    await tapK(t, 'cancel-invoice-$wrong');
    await tapK(t, 'confirm-cancel-invoice');
    expect(inside('money-error', 'اكتب سبب'), findsOneWidget);
    await enter(t, 'cancel-reason', 'وصلت ناقصة');
    await tapK(t, 'confirm-cancel-invoice');
    expect(inside('invoice-$wrong-cancelled', 'وصلت ناقصة'), findsOneWidget);
    expect(k('cancel-invoice-$wrong'), findsNothing);
    final title = t.widget<Text>(find.text('فاتورة W-1 · مورد'));
    expect(title.style?.decoration, TextDecoration.lineThrough);

    // Item history: the purchase is crossed out and the reversal listed.
    await t.tap(find.byType(BackButton));
    await settle(t);
    await tapK(t, 'stock-H-');
    expect(find.textContaining('عكس · -20 قطعة'), findsOneWidget);
    expect(find.textContaining('وصلت ناقصة'), findsOneWidget);
    final bought = t.widget<Text>(find.text('شراء · +20 قطعة'));
    expect(bought.style?.decoration, TextDecoration.lineThrough);
    expect(inside('item-balance', '0 قطعة'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });
}
