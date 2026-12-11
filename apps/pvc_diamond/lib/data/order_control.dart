import 'dart:convert';

import 'package:pvc_engine/pvc_engine.dart';

import 'database.dart';
import 'finance_repository.dart';
import 'order_quote_repository.dart';
import 'order_repository.dart';
import 'production_repository.dart';
import 'stock_repository.dart';

/// «المخطط والفعلي» of one order (AGENT-016 part 3): what the latest order
/// quote and the confirmed cut plans planned, against what the stock ledger,
/// the expenses and the receipts show. Owner-only; never on a customer
/// document and never in worker mode.
///
/// Nothing is guessed: a value that cannot be read from saved data is null
/// and carries the reason it is missing («غير متوفر» on screen).

const notAvailableText = 'غير متوفر';

/// Saved design ids a cut plan was made for, read from its signature
/// (current design first, then the ones added with it). Empty when the plan
/// was made for an unsaved draft or the signature cannot be read.
List<int> designIdsOfSignature(String signature) {
  try {
    final j = jsonDecode(signature);
    if (j is! Map) return const [];
    return [
      if (j['design'] case final int id) id,
      if (j['additional'] case final List more)
        for (final v in more)
          if (v is int) v,
    ];
  } on FormatException {
    return const [];
  }
}

/// Owner setting: warn when an order's expenses pass this percentage of
/// its quote total. Null = no warning. Kept as the workshop record
/// [recordKey] (so it travels with backups).
class OrderControlSettings {
  const OrderControlSettings({this.expenseWarnPercent});
  static const recordKey = 'order_control';
  static const maxPercent = 1000;
  final int? expenseWarnPercent;

  Map<String, Object?> toJson() => {
    'version': 1,
    'expenseWarnPercent': expenseWarnPercent,
  };

  /// Strict: exactly the two keys, a whole percentage 1..[maxPercent] or
  /// null.
  factory OrderControlSettings.fromJson(Map<String, Object?> j) {
    if (j.length != 2 ||
        j['version'] != 1 ||
        !j.containsKey('expenseWarnPercent')) {
      throw const FormatException('Invalid order control settings');
    }
    final p = j['expenseWarnPercent'];
    if (p != null && (p is! int || p < 1 || p > maxPercent)) {
      throw const FormatException('Invalid expense warning percent');
    }
    return OrderControlSettings(expenseWarnPercent: p as int?);
  }

  static Future<OrderControlSettings> read(AppDatabase db) async {
    final j = await ProductionRepository(db).record(recordKey);
    return j == null
        ? const OrderControlSettings()
        : OrderControlSettings.fromJson(j);
  }

  /// [text] empty clears the warning.
  static Future<void> save(AppDatabase db, String text) async {
    final s = text.trim();
    final int? percent;
    if (s.isEmpty) {
      percent = null;
    } else {
      final v = decimalPercent(s);
      if (v == null || v < 1 || v > maxPercent) {
        throw const FormatException(
          'نسبة التنبيه عدد صحيح من 1 إلى 1000، أو اتركها فارغة بلا تنبيه.',
        );
      }
      percent = v;
    }
    await ProductionRepository(db).putRecord(
      recordKey,
      OrderControlSettings(expenseWarnPercent: percent).toJson(),
    );
  }
}

/// A whole number typed with Latin or Arabic digits; null otherwise.
int? decimalPercent(String text) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final s = [
    for (final c in text.trim().split(''))
      arabic.contains(c) ? '${arabic.indexOf(c)}' : c,
  ].join();
  if (!RegExp(r'^[0-9]{1,4}$').hasMatch(s)) return null;
  return int.parse(s);
}

/// Planned and deducted bars of one profile in one colour.
class BarControlRow {
  const BarControlRow({
    required this.key,
    required this.barLengthMm,
    required this.plannedBars,
    required this.plannedMm,
    required this.actualMm,
  });
  final StockKey key;

  /// Bar length of the plans (null when only the ledger knows the item).
  final int? barLengthMm;
  final int plannedBars;
  final int plannedMm;

  /// Net length taken out of the ledger for the order's confirmed plans;
  /// null when a plan was confirmed before the ledger existed (unknown).
  final int? actualMm;

  /// More was deducted than the plans need (highlighted).
  bool get overPlan => actualMm != null && actualMm! > plannedMm;

  /// Whole bars deducted, when the length is a whole number of bars.
  int? get actualBars {
    final a = actualMm;
    final len = barLengthMm;
    if (a == null || len == null || len == 0 || a % len != 0) return null;
    return a ~/ len;
  }
}

/// Everything the section shows. A null value comes with the reason in the
/// matching `…Missing` field.
class OrderControl {
  const OrderControl({
    required this.quoteTotal,
    required this.quoteMissing,
    required this.plannedCost,
    required this.plannedCostMissing,
    required this.bars,
    required this.barsMissing,
    required this.notes,
    required this.expenses,
    required this.paid,
    required this.moneyMissing,
    required this.expenseWarnPercent,
    required this.expenseLimit,
    required this.expenseLimitMissing,
  });
  final Money? quoteTotal;
  final String? quoteMissing;

  /// Cost lines of the latest order quote.
  final Money? plannedCost;
  final String? plannedCostMissing;
  final List<BarControlRow> bars;
  final String? barsMissing;

  /// Plans left out and why (shared with another order, not confirmed …).
  final List<String> notes;
  final Money? expenses;
  final Money? paid;
  final String? moneyMissing;
  final int? expenseWarnPercent;

  /// Quote total × percent; null when no warning is set or it cannot be
  /// computed ([expenseLimitMissing] says why).
  final Money? expenseLimit;
  final String? expenseLimitMissing;

  bool get expensesOver =>
      expenseLimit != null &&
      expenses != null &&
      expenses!.currency == expenseLimit!.currency &&
      expenses!.minor > expenseLimit!.minor;

  bool get anyBarsOver => bars.any((b) => b.overPlan);
}

class OrderControlRepository {
  OrderControlRepository(this.db);
  final AppDatabase db;

  Future<OrderControl> load(int orderId) async {
    final orders = OrderRepository(db);
    final finance = await FinanceRepository(db).orderFinance(orderId);
    final settings = await OrderControlSettings.read(db);

    // Quote side.
    final quotes = await OrderQuoteRepository(db).list(orderId);
    final latest = quotes.isEmpty ? null : quotes.first.result;
    final quoteMissing = latest == null
        ? 'لا يوجد عرض سعر لهذه الطلبية.'
        : null;
    final plannedCostMissing = latest == null
        ? quoteMissing
        : latest.totalCost == null
        ? 'بعض بنود آخر عرض سعر بلا تكلفة معروفة.'
        : null;

    // Bars: confirmed cut plans made only for this order's designs.
    final designIds = {for (final l in await orders.lines(orderId)) l.designId};
    final notes = <String>[];
    final planned = <StockKey, (int bars, int mm, int length)>{};
    final jobIds = <int>[];
    var unconfirmed = 0;
    for (final job in (await ProductionRepository(db).jobs()).reversed) {
      final ids = designIdsOfSignature(job.signature);
      if (ids.isEmpty || !ids.any(designIds.contains)) continue;
      if (!ids.every(designIds.contains)) {
        notes.add('خطة القص ${job.id} فيها تصاميم من خارج الطلبية؛ لم تُحسب.');
        continue;
      }
      var shared = false;
      for (final id in ids) {
        if ((await orders.ordersUsingDesign(id)).toSet().length > 1) {
          shared = true;
        }
      }
      if (shared) {
        notes.add(
          'خطة القص ${job.id} لتصميم مستعمل في طلبية أخرى أيضاً؛ لم تُحسب.',
        );
        continue;
      }
      if (!job.confirmed) {
        unconfirmed++;
        continue;
      }
      jobIds.add(job.id);
      for (final p in job.plans) {
        final key = StockKey(p.materialCode, p.colour);
        final (b, mm, _) = planned[key] ?? (0, 0, p.barLengthMm);
        planned[key] = (
          b + p.newBars,
          mm + p.newBars * p.barLengthMm,
          p.barLengthMm,
        );
      }
    }
    if (unconfirmed > 0) {
      notes.add(
        unconfirmed == 1
            ? 'خطة قص واحدة لهذه الطلبية لم يُؤكَّد قصها بعد؛ لا تدخل في الحساب.'
            : '$unconfirmed خطط قص لهذه الطلبية لم يُؤكَّد قصها بعد؛ لا تدخل في الحساب.',
      );
    }

    final ledger = await StockRepository(db).ledger();
    final actual = <StockKey, int>{};
    final deducted = <int>{};
    for (final m in ledger.movements) {
      final match = RegExp(r'^cut-job:([0-9]+)$').firstMatch(m.reference);
      if (match == null) continue;
      final id = int.parse(match[1]!);
      if (!jobIds.contains(id)) continue;
      deducted.add(id);
      actual[m.key] = (actual[m.key] ?? 0) - m.quantity;
    }
    final legacy = [
      for (final id in jobIds)
        if (!deducted.contains(id)) id,
    ];
    String? barsMissing;
    if (designIds.isEmpty) {
      barsMissing = 'لا تصاميم في هذه الطلبية.';
    } else if (jobIds.isEmpty) {
      barsMissing = 'لا توجد خطة قص مؤكدة لتصاميم هذه الطلبية.';
    } else if (legacy.isNotEmpty) {
      barsMissing =
          'خطط القص ${legacy.join('، ')} أُكّدت قبل أن يخصم البرنامج القص من '
          'المخزن؛ الأعواد المخصومة فعلاً غير مسجلة.';
    }
    final keys = {...planned.keys, ...actual.keys}.toList()..sort();
    final bars = [
      for (final k in keys)
        BarControlRow(
          key: k,
          barLengthMm: planned[k]?.$3,
          plannedBars: planned[k]?.$1 ?? 0,
          plannedMm: planned[k]?.$2 ?? 0,
          actualMm: legacy.isEmpty ? actual[k] ?? 0 : null,
        ),
    ];

    // Money side.
    String? moneyMissing;
    if (finance.agreed == null) {
      moneyMissing = 'لا يوجد مبلغ متفق عليه لهذه الطلبية بعد.';
    } else if (finance.currencyConflict) {
      notes.add('بعض الدفعات أو المصاريف مسجلة بعملة غير عملة الطلبية.');
    }

    final percent = settings.expenseWarnPercent;
    Money? limit;
    String? limitMissing;
    if (percent == null) {
      limitMissing = 'لم تُحدَّد نسبة تنبيه للمصاريف.';
    } else if (latest == null) {
      limitMissing = quoteMissing;
    } else if (finance.currency != null &&
        finance.currency != latest.total.currency) {
      limitMissing = 'عملة عرض السعر غير عملة الطلبية.';
    } else {
      // Rounded down: a warning never starts below the owner's percentage.
      limit = Money(latest.total.currency, latest.total.minor * percent ~/ 100);
    }

    return OrderControl(
      quoteTotal: latest?.total,
      quoteMissing: quoteMissing,
      plannedCost: latest?.totalCost,
      plannedCostMissing: plannedCostMissing,
      bars: bars,
      barsMissing: barsMissing,
      notes: notes,
      expenses: finance.expensesTotal,
      paid: finance.paid,
      moneyMissing: moneyMissing,
      expenseWarnPercent: percent,
      expenseLimit: limit,
      expenseLimitMissing: limitMissing,
    );
  }
}
