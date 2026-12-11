import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/stock_repository.dart';
import 'package:pvc_diamond/features/stock/stock_pages.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'finance_ui_test.dart' show app, enter, inside;
import 'orders_ui_test.dart' show k, tapK;
import 'stock_test.dart' show stockSettings, twoDesignPlans, white;
import 'windows_findings_ui_test.dart' show phone, settle;

void main() {
  testWidgets('stock: purchase, alerts, filters, stocktake at 390 wide', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    await t.runAsync(() async {
      final production = ProductionRepository(db);
      await production.saveSettings(stockSettings());
      final repo = StockRepository(db);
      await repo.setMinimum(white, UsageUnit.metre, 60000);
      // Sash consumed without a purchase → negative.
      final job = await production.ensureJob('o', twoDesignPlans(const []));
      await production.confirm(job);
    });
    await t.pumpWidget(app(StockPage(db: db)));
    await settle(t);
    expect(k('stock-alerts'), findsOneWidget);

    // Purchase invoice: a material with no conversion is refused in Arabic.
    await tapK(t, 'new-purchase');
    await enter(t, 'purchase-supplier', 'شركة الماس للبروفيلات');
    await enter(t, 'purchase-number', 'F-101');
    await enter(t, 'line-0-material', 'X9');
    await enter(t, 'line-0-count', '3');
    // AGENT-016: X9 is not in the catalogue, so it is warned first.
    expect(k('line-0-material-unknown'), findsOneWidget);
    await tapK(t, 'save-purchase');
    await tapK(t, 'unknown-continue');
    expect(
      inside('purchase-error', 'لا يوجد تحويل وحدات للمادة X9'),
      findsOneWidget,
    );
    await enter(t, 'line-0-material', 'F');
    await enter(t, 'line-0-colour', 'أبيض');
    await enter(t, 'line-0-count', '20');
    await tapK(t, 'add-line');
    await enter(t, 'line-1-material', 'H');
    await enter(t, 'line-1-count', '2');
    await tapK(t, 'save-purchase');
    expect(k('save-purchase'), findsNothing, reason: 'saved and closed');

    final balance = (await t.runAsync(
      () async => (await StockRepository(db).ledger()).quantityOf(white),
    ))!;
    expect(
      inside(
        'stock-F-أبيض',
        balanceText(balance, UsageUnit.metre, stockSettings().conversions['F']),
      ),
      findsOneWidget,
    );
    expect(inside('stock-H-', '20 قطعة'), findsOneWidget);

    // Filters and search.
    await tapK(t, 'filter-negative');
    expect(k('stock-S-أبيض'), findsOneWidget);
    expect(k('stock-H-'), findsNothing);
    await tapK(t, 'filter-all');
    await enter(t, 'stock-search', 'H');
    expect(k('stock-H-'), findsOneWidget);
    expect(k('stock-F-أبيض'), findsNothing);
    await enter(t, 'stock-search', '');

    // Stocktake from the item page; the history shows the adjustment.
    await tapK(t, 'stock-H-');
    expect(inside('item-balance', '20 قطعة'), findsOneWidget);
    await tapK(t, 'stocktake');
    await enter(t, 'stocktake-count', '18');
    await tapK(t, 'save-stocktake');
    expect(inside('item-balance', '18 قطعة'), findsOneWidget);
    expect(find.textContaining('جرد · -2 قطعة'), findsOneWidget);
    expect(
      find.textContaining('فاتورة F-101 · شركة الماس للبروفيلات'),
      findsOneWidget,
    );
    await tapK(t, 'set-minimum');
    await enter(t, 'minimum-value', '25');
    await tapK(t, 'save-minimum');
    expect(inside('item-minimum', '25 قطعة'), findsOneWidget);

    await t.tap(find.byType(BackButton));
    await settle(t);
    await tapK(t, 'filter-below');
    expect(k('stock-H-'), findsOneWidget);
    expect(find.textContaining('اشترِ 1 علبة'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });
}
