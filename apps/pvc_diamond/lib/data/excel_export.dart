import 'package:drift/drift.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'csv.dart';
import 'database.dart';
import 'finance_repository.dart';
import 'order_repository.dart';
import 'pricing_models.dart';
import 'stock_repository.dart';

/// «تصدير إلى Excel» (AGENT-016 part 3): owner-only CSV files with a UTF-8
/// BOM (so Excel shows Arabic) — no spreadsheet package.
///
/// Amounts are plain numbers (dot decimal, no grouping) with the currency in
/// its own column, so Excel can sum them; a sheet never adds two currencies.
/// Text typed by people (names, notes) that starts with = + - @ is prefixed
/// with ' so Excel never runs it as a formula.

enum ExportKind { orders, debts, receipts, stockBalances, stockMovements }

const exportLabels = {
  ExportKind.orders: 'الطلبيات مع المجاميع والمدفوع والمتبقي',
  ExportKind.debts: 'الديون',
  ExportKind.receipts: 'دفعات فترة',
  ExportKind.stockBalances: 'أرصدة المخزن',
  ExportKind.stockMovements: 'حركات المخزن لفترة',
};

/// Kinds that need a period.
const periodExports = {ExportKind.receipts, ExportKind.stockMovements};

const orderColumns = [
  'رقم الطلبية',
  'الطلبية',
  'الزبون',
  'المرحلة',
  'عدد التصاميم',
  'العملة',
  'المبلغ المتفق عليه',
  'المدفوع',
  'المتبقي',
  'آخر تعديل',
];
const debtColumns = ['الزبون', 'العملة', 'المتبقي', 'أقدم مبلغ غير مدفوع منذ'];
const receiptColumns = [
  'التاريخ',
  'رقم السند',
  'النوع',
  'الطلبية',
  'الزبون',
  'الطريقة',
  'العملة',
  'المبلغ',
  'عملة الطلبية',
  'المحسوب على الطلبية',
  'رقم الشيك',
  'حالة الشيك',
  'ملاحظة',
];
const balanceColumns = [
  'المادة',
  'اللون',
  'الوحدة',
  'الرصيد',
  'الحد الأدنى',
  'تحت الحد',
];
const movementColumns = [
  'التاريخ',
  'النوع',
  'المادة',
  'اللون',
  'الوحدة',
  'الكمية',
  'المرجع',
  'ملاحظة',
  'عُكست',
];

/// Text typed by a person, safe to open in Excel.
String textCell(String value) =>
    RegExp(r'^[=+\-@\t\r]').hasMatch(value) ? "'$value" : value;

/// «1500000», «12.50»: an amount as a plain number.
String amountCell(Money m) => _decimal(m.minor, currencyPlaces(m.currency));

/// A quantity in usage units as a plain number («247.5»).
String quantityCell(int base, UsageUnit unit) =>
    _decimal(base, unitPlaces(unit), trim: true);

String _decimal(int value, int places, {bool trim = false}) {
  final sign = value < 0 ? '-' : '';
  final digits = value.abs().toString().padLeft(places + 1, '0');
  if (places == 0) return '$sign$digits';
  final whole = digits.substring(0, digits.length - places);
  var frac = digits.substring(digits.length - places);
  if (trim) frac = frac.replaceFirst(RegExp(r'0+$'), '');
  return frac.isEmpty ? '$sign$whole' : '$sign$whole.$frac';
}

String _day(DateTime d) {
  final l = d.toLocal();
  return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
}

bool _inPeriod(DateTime d, DateTime from, DateTime to) {
  final day = localDay(d);
  return !day.isBefore(localDay(from)) && !day.isAfter(localDay(to));
}

class ExcelExporter {
  ExcelExporter(this.db);
  final AppDatabase db;

  /// File name for [kind] made on [today] (period files carry the period).
  static String fileName(
    ExportKind kind,
    DateTime today, {
    DateTime? from,
    DateTime? to,
  }) {
    final base = switch (kind) {
      ExportKind.orders => 'orders',
      ExportKind.debts => 'debts',
      ExportKind.receipts => 'receipts',
      ExportKind.stockBalances => 'stock-balances',
      ExportKind.stockMovements => 'stock-movements',
    };
    return periodExports.contains(kind)
        ? '$base-${_day(from!)}-to-${_day(to!)}.csv'
        : '$base-${_day(today)}.csv';
  }

  /// The CSV text of [kind]; [from]/[to] (local days, inclusive) are needed
  /// for the period kinds.
  Future<String> csv(ExportKind kind, {DateTime? from, DateTime? to}) async {
    if (periodExports.contains(kind)) {
      if (from == null || to == null) {
        throw const FormatException('اختر بداية الفترة ونهايتها.');
      }
      if (localDay(to).isBefore(localDay(from))) {
        throw const FormatException('نهاية الفترة قبل بدايتها.');
      }
    }
    return writeCsv(switch (kind) {
      ExportKind.orders => await orders(),
      ExportKind.debts => await debts(),
      ExportKind.receipts => await receipts(from!, to!),
      ExportKind.stockBalances => await stockBalances(),
      ExportKind.stockMovements => await stockMovements(from!, to!),
    });
  }

  Future<List<List<String>>> orders() async {
    final finance = FinanceRepository(db);
    final list = await OrderRepository(db).orders();
    return [
      orderColumns,
      for (final o in list.reversed)
        await () async {
          final f = await finance.orderFinance(o.id);
          final agreed = f.agreed?.amount;
          return [
            '${o.id}',
            textCell(o.title),
            textCell(o.customerName),
            orderStageLabels[o.stage] ?? o.stage,
            '${o.itemCount}',
            agreed == null ? '' : currencyAr(agreed.currency),
            agreed == null ? '' : amountCell(agreed),
            f.paid == null ? '' : amountCell(f.paid!),
            f.remaining == null ? '' : amountCell(f.remaining!),
            _day(o.updatedAt),
          ];
        }(),
    ];
  }

  Future<List<List<String>>> debts() async => [
    debtColumns,
    for (final d in await FinanceRepository(db).debts())
      [
        textCell(d.customerName),
        currencyAr(d.balance.currency),
        amountCell(d.balance),
        _day(d.oldestUnpaid),
      ],
  ];

  Future<List<List<String>>> receipts(DateTime from, DateTime to) async {
    final orders = {for (final o in await db.select(db.orders).get()) o.id: o};
    final customers = {
      for (final c in await db.select(db.customers).get()) c.id: c,
    };
    final rows =
        await (db.select(db.orderReceipts)..orderBy([
              (t) => OrderingTerm.asc(t.date),
              (t) => OrderingTerm.asc(t.serial),
            ]))
            .get();
    final serials = {for (final r in rows) r.id: r.serial};
    return [
      receiptColumns,
      for (final r in rows)
        if (_inPeriod(r.date, from, to))
          () {
            final o = orders[r.orderId]!;
            final reversal = r.kind == 'reversal';
            final sign = reversal ? -1 : 1;
            final currency = currencyOf(r.currency);
            final orderCurrency = currencyOf(r.orderCurrency);
            return [
              _day(r.date),
              '${r.serial}',
              reversal ? 'عكس السند ${serials[r.reversesId]}' : 'قبض',
              textCell(o.title),
              textCell(customers[o.customerId]!.name),
              receiptMethodLabels[r.method] ?? r.method,
              currencyAr(currency),
              amountCell(Money(currency, sign * r.amountMinor)),
              currencyAr(orderCurrency),
              amountCell(Money(orderCurrency, sign * r.appliedMinor)),
              textCell(r.chequeNumber),
              r.chequeStatus == null
                  ? ''
                  : chequeStatusLabels[r.chequeStatus] ?? '',
              textCell(r.note),
            ];
          }(),
    ];
  }

  Future<List<List<String>>> stockBalances() async => [
    balanceColumns,
    for (final i in await StockRepository(db).items())
      [
        textCell(i.balance.key.materialCode),
        textCell(i.balance.key.colour),
        i.balance.unit.labelAr,
        quantityCell(i.balance.quantity, i.balance.unit),
        i.minimum == null ? '' : quantityCell(i.minimum!, i.balance.unit),
        i.belowMinimum ? 'نعم' : '',
      ],
  ];

  Future<List<List<String>>> stockMovements(DateTime from, DateTime to) async {
    final repo = StockRepository(db);
    final reversed = await repo.reversedIds();
    return [
      movementColumns,
      for (final r in await repo.rows())
        if (_inPeriod(r.date, from, to))
          [
            _day(r.date),
            movementKindAr(r.movement),
            textCell(r.movement.key.materialCode),
            textCell(r.movement.key.colour),
            r.movement.unit.labelAr,
            quantityCell(r.movement.quantity, r.movement.unit),
            textCell(r.movement.reference),
            textCell(r.movement.note),
            reversed.contains(r.movement.id) ? 'نعم' : '',
          ],
    ];
  }
}
