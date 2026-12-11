import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'database.dart';
import 'pricing_models.dart';

/// Money of an order (roadmap F3/F4, plan #95–#100): agreed total, receipts
/// (cash / cheque / transfer), reversals, expenses, debts, statements,
/// cheques and the cashbox.
///
/// Ledger style: rows are appended and never edited or deleted; balances are
/// computed from the rows. A wrong receipt or expense is cancelled by a
/// reversal row with a reason. Only the cheque status of a receipt changes.
/// All refusals are [FormatException]s with an Arabic message.

const receiptMethods = ['cash', 'cheque', 'transfer'];
const receiptMethodLabels = {
  'cash': 'نقدي',
  'cheque': 'شيك',
  'transfer': 'حوالة',
};
const chequeStatuses = ['pending', 'cashed', 'returned'];
const chequeStatusLabels = {
  'pending': 'لم يُصرف',
  'cashed': 'صُرف',
  'returned': 'رُدّ',
};

Currency currencyOf(String name) => Currency.values.firstWhere(
  (c) => c.name == name,
  orElse: () => throw const FormatException('عملة غير معروفة.'),
);

/// Decimal places a [Currency] is entered with (liras whole, dollars cents).
int currencyPlaces(Currency c) => c == Currency.usd ? 2 : 0;

/// Parses a positive amount typed by the user ("1500", "12.5", Arabic digits).
Money moneyInput(String text, Currency currency, String label) {
  final minor = decimalInput(text, currencyPlaces(currency), label)!;
  if (minor <= 0) throw FormatException('$label يجب أن يكون أكبر من صفر.');
  return Money(currency, minor);
}

/// Parses an exchange rate typed as liras per dollar (up to 3 decimals).
int rateInput(String text) {
  final milli = decimalInput(text, 3, 'سعر الصرف (ليرة لكل دولار)')!;
  if (milli <= 0) throw const FormatException('سعر الصرف يجب أن يكون موجباً.');
  return milli;
}

DateTime localDay(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day);
}

/// The amount the customer has to pay for an order.
class AgreedTotal {
  const AgreedTotal(this.amount, this.date, {required this.fromQuote});
  final Money amount;
  final DateTime date;

  /// True when it comes from the latest issued order quote.
  final bool fromQuote;
}

/// A receipt with its reversal (if any).
class ReceiptView {
  const ReceiptView(this.row, this.reversal);
  final OrderReceipt row;
  final OrderReceipt? reversal;
  Money get amount => Money(currencyOf(row.currency), row.amountMinor);
  Money get applied => Money(currencyOf(row.orderCurrency), row.appliedMinor);
  bool get reversed => reversal != null;
}

class ExpenseView {
  const ExpenseView(this.row, this.reversal);
  final OrderExpense row;
  final OrderExpense? reversal;
  Money get amount => Money(currencyOf(row.currency), row.amountMinor);
  Money get applied => Money(currencyOf(row.orderCurrency), row.appliedMinor);
  bool get reversed => reversal != null;
}

/// Everything the «الدفعات» section of an order shows.
class OrderFinance {
  const OrderFinance({
    required this.agreed,
    required this.paid,
    required this.receipts,
    required this.expenses,
    required this.expensesTotal,
    required this.quoteCost,
    required this.quoteProfit,
    required this.currencyConflict,
  });
  final AgreedTotal? agreed;

  /// Net receipts (receipts − reversals) in the order currency.
  final Money? paid;
  final List<ReceiptView> receipts;
  final List<ExpenseView> expenses;
  final Money? expensesTotal;

  /// Cost lines of the latest order quote (null when unknown or no quote).
  final Money? quoteCost;

  /// Quote profit (total − tax − cost) before expenses; null when unknown.
  final Money? quoteProfit;

  /// A row was recorded in another currency than the agreed total.
  final bool currencyConflict;

  Currency? get currency => agreed?.amount.currency;
  Money? get remaining => agreed == null ? null : agreed!.amount - paid!;

  /// Owner only: quote profit − expenses. Null when the cost is unknown.
  Money? get profit =>
      quoteProfit == null ? null : quoteProfit! - expensesTotal!;
}

/// One customer owing money in one currency.
class DebtRow {
  const DebtRow({
    required this.customerId,
    required this.customerName,
    required this.balance,
    required this.oldestUnpaid,
  });
  final int customerId;
  final String customerName;
  final Money balance;
  final DateTime oldestUnpaid;
}

/// A line of a customer statement; [debit] raises the balance, a credit
/// (receipt) lowers it. [balance] is the running balance in its currency.
class StatementEntry {
  const StatementEntry({
    required this.date,
    required this.description,
    required this.amount,
    required this.debit,
    required this.balance,
  });
  final DateTime date;
  final String description;
  final Money amount;
  final bool debit;
  final Money balance;
}

class CustomerStatement {
  const CustomerStatement(this.customer, this.entries, this.balances);
  final Customer customer;
  final List<StatementEntry> entries;

  /// Final balance per currency (only currencies that appear).
  final Map<Currency, Money> balances;
}

class ChequeView {
  const ChequeView(this.row, this.customerName, this.orderTitle);
  final OrderReceipt row;
  final String customerName;
  final String orderTitle;
  Money get amount => Money(currencyOf(row.currency), row.amountMinor);
}

/// A cash movement of one day: [incoming] money in, otherwise out.
class CashMovement {
  const CashMovement(this.time, this.description, this.amount, this.incoming);
  final DateTime time;
  final String description;
  final Money amount;
  final bool incoming;
}

class CashboxCurrency {
  const CashboxCurrency(this.opening, this.incoming, this.outgoing);
  final Money opening;
  final Money incoming;
  final Money outgoing;
  Money get closing => opening + incoming - outgoing;
}

class CashboxDay {
  const CashboxDay(this.day, this.movements, this.totals);
  final DateTime day;
  final List<CashMovement> movements;
  final Map<Currency, CashboxCurrency> totals;
}

/// Data a receipt document shows.
class ReceiptDocument {
  const ReceiptDocument({
    required this.row,
    required this.customer,
    required this.order,
    required this.reversal,
    required this.original,
  });
  final OrderReceipt row;
  final Customer customer;
  final Order order;

  /// The reversal that cancelled this receipt, if any.
  final OrderReceipt? reversal;

  /// For a reversal: the receipt it cancels.
  final OrderReceipt? original;
  Money get amount => Money(currencyOf(row.currency), row.amountMinor);
}

class FinanceRepository {
  FinanceRepository(this.db, {DateTime Function()? clock})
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

  Future<Order> _order(int id) async {
    final o = await (db.select(
      db.orders,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (o == null) throw const FormatException('الطلبية غير موجودة.');
    return o;
  }

  // ------------------------------------------------------------ agreed total

  /// Latest non-deleted order quote total, else the latest manual total.
  Future<AgreedTotal?> agreedTotal(int orderId) async {
    final quote =
        await (db.select(db.orderQuotes)
              ..where((t) => t.orderId.equals(orderId) & t.deletedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm.desc(t.createdAt),
                (t) => OrderingTerm.desc(t.version),
              ])
              ..limit(1))
            .getSingleOrNull();
    if (quote != null) {
      return AgreedTotal(
        quoteRead(jsonDecode(quote.resultJson)).total,
        quote.createdAt,
        fromQuote: true,
      );
    }
    final manual =
        await (db.select(db.orderAgreedTotals)
              ..where((t) => t.orderId.equals(orderId))
              ..orderBy([(t) => OrderingTerm.desc(t.id)])
              ..limit(1))
            .getSingleOrNull();
    if (manual == null) return null;
    return AgreedTotal(
      Money(currencyOf(manual.currency), manual.amountMinor),
      manual.createdAt,
      fromQuote: false,
    );
  }

  /// Refuses a total in [currency] when receipts or expenses of the order were
  /// already converted to another currency (they would no longer add up).
  static Future<void> checkOrderCurrency(
    AppDatabase db,
    int orderId,
    Currency currency,
  ) async {
    final receipts = await (db.select(
      db.orderReceipts,
    )..where((t) => t.orderId.equals(orderId))).get();
    final expenses = await (db.select(
      db.orderExpenses,
    )..where((t) => t.orderId.equals(orderId))).get();
    if (receipts.any((r) => r.orderCurrency != currency.name) ||
        expenses.any((e) => e.orderCurrency != currency.name)) {
      throw const FormatException(
        'للطلبية دفعات أو مصاريف محسوبة بعملة أخرى؛ أبقِ المبلغ بنفس العملة.',
      );
    }
  }

  /// Agreed total entered by hand; only when no order quote was issued.
  Future<void> setManualTotal(int orderId, Money amount, {String note = ''}) =>
      db.transaction(() async {
        await _order(orderId);
        final current = await agreedTotal(orderId);
        if (current != null && current.fromQuote) {
          throw const FormatException(
            'صدر للطلبية عرض سعر؛ المبلغ المتفق عليه يؤخذ منه.',
          );
        }
        if (amount.minor <= 0) {
          throw const FormatException('المبلغ يجب أن يكون أكبر من صفر.');
        }
        amountInArabicWords(amount);
        await checkOrderCurrency(db, orderId, amount.currency);
        await db
            .into(db.orderAgreedTotals)
            .insert(
              OrderAgreedTotalsCompanion.insert(
                orderId: orderId,
                currency: amount.currency.name,
                amountMinor: amount.minor,
                note: _text(note, 500, 'الملاحظة'),
                createdAt: _clock(),
              ),
            );
      });

  // ----------------------------------------------------------------- receipts

  /// Converts [amount] to [orderCurrency]; a rate is required (and only
  /// allowed) when the currencies differ. Returns (applied, rate).
  static (Money, int?) _apply(
    Money amount,
    Currency orderCurrency,
    int? rateMilli,
  ) {
    if (amount.currency == orderCurrency) return (amount, null);
    if (rateMilli == null || rateMilli <= 0) {
      throw const FormatException(
        'العملة غير عملة الطلبية: أدخل سعر الصرف يوم القبض.',
      );
    }
    final applied = ExchangeRate(
      sypPerUsdMilli: rateMilli,
    ).convert(amount, orderCurrency);
    if (applied.minor <= 0) {
      throw const FormatException('المبلغ بعد التحويل صفر؛ راجع سعر الصرف.');
    }
    return (applied, rateMilli);
  }

  Future<int> _nextSerial() async {
    final max = db.orderReceipts.serial.max();
    final r = await (db.selectOnly(
      db.orderReceipts,
    )..addColumns([max])).getSingle();
    return (r.read(max) ?? 0) + 1;
  }

  /// Records money received for [orderId]. Returns the receipt id.
  Future<int> receive(
    int orderId, {
    required Money amount,
    required String method,
    required DateTime date,
    int? rateMilli,
    String chequeNumber = '',
    String chequeBank = '',
    DateTime? chequeDue,
    String note = '',
  }) => db.transaction(() async {
    await _order(orderId);
    final agreed = await agreedTotal(orderId);
    if (agreed == null) {
      throw const FormatException(
        'حدد المبلغ المتفق عليه أولاً (عرض سعر للطلبية أو إدخال يدوي).',
      );
    }
    if (amount.minor <= 0) {
      throw const FormatException('المبلغ يجب أن يكون أكبر من صفر.');
    }
    amountInArabicWords(amount);
    if (!receiptMethods.contains(method)) {
      throw const FormatException('اختر طريقة الدفع.');
    }
    final cheque = method == 'cheque';
    if (cheque &&
        (chequeNumber.trim().isEmpty ||
            chequeBank.trim().isEmpty ||
            chequeDue == null)) {
      throw const FormatException('للشيك: أدخل الرقم والبنك وتاريخ الاستحقاق.');
    }
    final (applied, rate) = _apply(amount, agreed.amount.currency, rateMilli);
    await checkOrderCurrency(db, orderId, agreed.amount.currency);
    return db
        .into(db.orderReceipts)
        .insert(
          OrderReceiptsCompanion.insert(
            serial: await _nextSerial(),
            orderId: orderId,
            kind: 'receipt',
            date: date,
            currency: amount.currency.name,
            amountMinor: amount.minor,
            orderCurrency: applied.currency.name,
            appliedMinor: applied.minor,
            rateMilli: Value(rate),
            method: method,
            chequeNumber: cheque ? _text(chequeNumber, 60, 'رقم الشيك') : '',
            chequeBank: cheque ? _text(chequeBank, 120, 'البنك') : '',
            chequeDue: Value(cheque ? chequeDue : null),
            chequeStatus: Value(cheque ? 'pending' : null),
            note: _text(note, 500, 'الملاحظة'),
            createdAt: _clock(),
          ),
        );
  });

  Future<OrderReceipt> _receipt(int id) async {
    final r = await (db.select(
      db.orderReceipts,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (r == null) throw const FormatException('السند غير موجود.');
    return r;
  }

  Future<OrderReceipt?> _reversalOfReceipt(int id) => (db.select(
    db.orderReceipts,
  )..where((t) => t.reversesId.equals(id))).getSingleOrNull();

  /// Cancels receipt [receiptId] by a reversal row (the receipt stays, shown
  /// crossed out). A second reversal of the same receipt is refused.
  Future<int> reverseReceipt(
    int receiptId, {
    required String reason,
    DateTime? date,
  }) => db.transaction(() => _reverseReceipt(receiptId, reason, date));

  Future<int> _reverseReceipt(
    int receiptId,
    String reason,
    DateTime? date,
  ) async {
    final r = await _receipt(receiptId);
    if (r.kind != 'receipt') {
      throw const FormatException('لا يمكن عكس سند عكس.');
    }
    if (await _reversalOfReceipt(receiptId) != null) {
      throw const FormatException('هذا السند معكوس مسبقاً.');
    }
    return db
        .into(db.orderReceipts)
        .insert(
          OrderReceiptsCompanion.insert(
            serial: await _nextSerial(),
            orderId: r.orderId,
            kind: 'reversal',
            reversesId: Value(r.id),
            date: date ?? _clock(),
            currency: r.currency,
            amountMinor: r.amountMinor,
            orderCurrency: r.orderCurrency,
            appliedMinor: r.appliedMinor,
            rateMilli: Value(r.rateMilli),
            method: r.method,
            chequeNumber: '',
            chequeBank: '',
            note: _text(reason, 500, 'سبب العكس', required: true),
            createdAt: _clock(),
          ),
        );
  }

  /// Marks a pending cheque cashed («صُرف») or returned («رُدّ»). A returned
  /// cheque is reversed with [reason], so its amount is unpaid again.
  Future<void> setChequeStatus(
    int receiptId,
    String status, {
    String reason = '',
  }) => db.transaction(() async {
    final r = await _receipt(receiptId);
    if (r.kind != 'receipt' || r.method != 'cheque') {
      throw const FormatException('السند ليس شيكاً.');
    }
    if (r.chequeStatus != 'pending') {
      throw const FormatException('حالة الشيك مسجلة مسبقاً.');
    }
    if (await _reversalOfReceipt(receiptId) != null) {
      throw const FormatException('هذا السند معكوس.');
    }
    if (status != 'cashed' && status != 'returned') {
      throw const FormatException('حالة غير معروفة.');
    }
    if (status == 'returned') {
      final why = _text(reason, 400, 'سبب رد الشيك', required: true);
      await _reverseReceipt(receiptId, 'شيك مرتجع: $why', null);
    }
    await (db.update(
      db.orderReceipts,
    )..where((t) => t.id.equals(receiptId))).write(
      OrderReceiptsCompanion(
        chequeStatus: Value(status),
        chequeStatusAt: Value(_clock()),
      ),
    );
  });

  // ----------------------------------------------------------------- expenses

  Future<int> addExpense(
    int orderId, {
    required String description,
    required Money amount,
    required DateTime date,
    int? rateMilli,
    String note = '',
  }) => db.transaction(() async {
    await _order(orderId);
    final agreed = await agreedTotal(orderId);
    if (agreed == null) {
      throw const FormatException(
        'حدد المبلغ المتفق عليه أولاً لتُعرف عملة الطلبية.',
      );
    }
    if (amount.minor <= 0) {
      throw const FormatException('المبلغ يجب أن يكون أكبر من صفر.');
    }
    final (applied, rate) = _apply(amount, agreed.amount.currency, rateMilli);
    await checkOrderCurrency(db, orderId, agreed.amount.currency);
    return db
        .into(db.orderExpenses)
        .insert(
          OrderExpensesCompanion.insert(
            orderId: orderId,
            kind: 'expense',
            date: date,
            description: _text(description, 200, 'البيان', required: true),
            currency: amount.currency.name,
            amountMinor: amount.minor,
            orderCurrency: applied.currency.name,
            appliedMinor: applied.minor,
            rateMilli: Value(rate),
            note: _text(note, 500, 'الملاحظة'),
            createdAt: _clock(),
          ),
        );
  });

  Future<int> reverseExpense(int expenseId, {required String reason}) =>
      db.transaction(() async {
        final e = await (db.select(
          db.orderExpenses,
        )..where((t) => t.id.equals(expenseId))).getSingleOrNull();
        if (e == null) throw const FormatException('المصروف غير موجود.');
        if (e.kind != 'expense') {
          throw const FormatException('لا يمكن عكس حركة عكس.');
        }
        final done = await (db.select(
          db.orderExpenses,
        )..where((t) => t.reversesId.equals(expenseId))).getSingleOrNull();
        if (done != null) throw const FormatException('المصروف معكوس مسبقاً.');
        return db
            .into(db.orderExpenses)
            .insert(
              OrderExpensesCompanion.insert(
                orderId: e.orderId,
                kind: 'reversal',
                reversesId: Value(e.id),
                date: _clock(),
                description: e.description,
                currency: e.currency,
                amountMinor: e.amountMinor,
                orderCurrency: e.orderCurrency,
                appliedMinor: e.appliedMinor,
                rateMilli: Value(e.rateMilli),
                note: _text(reason, 500, 'سبب العكس', required: true),
                createdAt: _clock(),
              ),
            );
      });

  // ------------------------------------------------------------------- views

  Future<OrderFinance> orderFinance(int orderId) async {
    await _order(orderId);
    final agreed = await agreedTotal(orderId);
    final rows =
        await (db.select(db.orderReceipts)
              ..where((t) => t.orderId.equals(orderId))
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get();
    final expenseRows =
        await (db.select(db.orderExpenses)
              ..where((t) => t.orderId.equals(orderId))
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get();
    final reversals = {
      for (final r in rows)
        if (r.reversesId != null) r.reversesId!: r,
    };
    final expenseReversals = {
      for (final e in expenseRows)
        if (e.reversesId != null) e.reversesId!: e,
    };
    final receipts = [
      for (final r in rows)
        if (r.kind == 'receipt') ReceiptView(r, reversals[r.id]),
    ];
    final expenses = [
      for (final e in expenseRows)
        if (e.kind == 'expense') ExpenseView(e, expenseReversals[e.id]),
    ];
    final currency = agreed?.amount.currency;
    final conflict =
        currency != null &&
        (rows.any((r) => r.orderCurrency != currency.name) ||
            expenseRows.any((e) => e.orderCurrency != currency.name));
    Money? paid;
    Money? expensesTotal;
    Money? quoteCost;
    Money? quoteProfit;
    if (currency != null) {
      paid = Money.zero(currency);
      for (final v in receipts) {
        if (!v.reversed && v.row.orderCurrency == currency.name) {
          paid = paid! + v.applied;
        }
      }
      expensesTotal = Money.zero(currency);
      for (final v in expenses) {
        if (!v.reversed && v.row.orderCurrency == currency.name) {
          expensesTotal = expensesTotal! + v.applied;
        }
      }
      if (agreed!.fromQuote) {
        final quote =
            await (db.select(db.orderQuotes)
                  ..where(
                    (t) => t.orderId.equals(orderId) & t.deletedAt.isNull(),
                  )
                  ..orderBy([
                    (t) => OrderingTerm.desc(t.createdAt),
                    (t) => OrderingTerm.desc(t.version),
                  ])
                  ..limit(1))
                .getSingle();
        final q = quoteRead(jsonDecode(quote.resultJson));
        quoteCost = q.totalCost;
        quoteProfit = q.profit;
      }
    }
    return OrderFinance(
      agreed: agreed,
      paid: paid,
      receipts: receipts,
      expenses: expenses,
      expensesTotal: expensesTotal,
      quoteCost: quoteCost,
      quoteProfit: quoteProfit,
      currencyConflict: conflict,
    );
  }

  /// Every customer with a balance above zero, per currency, largest first
  /// (liras before dollars), with the date of their oldest unpaid order.
  Future<List<DebtRow>> debts() async {
    final customers = {
      for (final c in await db.select(db.customers).get()) c.id: c,
    };
    final byKey = <(int, Currency), (Money, DateTime?)>{};
    for (final o in await db.select(db.orders).get()) {
      final f = await orderFinance(o.id);
      final agreed = f.agreed;
      if (agreed == null) continue;
      final key = (o.customerId, agreed.amount.currency);
      final (sum, oldest) =
          byKey[key] ?? (Money.zero(agreed.amount.currency), null);
      final remaining = f.remaining!;
      final unpaidDate = remaining.minor > 0 ? agreed.date : null;
      byKey[key] = (
        sum + remaining,
        oldest == null
            ? unpaidDate
            : unpaidDate == null || oldest.isBefore(unpaidDate)
            ? oldest
            : unpaidDate,
      );
    }
    final rows = [
      for (final MapEntry(key: (id, _), value: (balance, oldest))
          in byKey.entries)
        if (balance.minor > 0 && oldest != null)
          DebtRow(
            customerId: id,
            customerName: customers[id]!.name,
            balance: balance,
            oldestUnpaid: oldest,
          ),
    ];
    rows.sort((a, b) {
      final c = a.balance.currency.index.compareTo(b.balance.currency.index);
      return c != 0 ? c : b.balance.minor.compareTo(a.balance.minor);
    });
    return rows;
  }

  /// All orders (agreed totals) and receipts of a customer, oldest first, with
  /// a running balance per currency.
  Future<CustomerStatement> statement(int customerId) async {
    final customer = await (db.select(
      db.customers,
    )..where((t) => t.id.equals(customerId))).getSingleOrNull();
    if (customer == null) throw const FormatException('الزبون غير موجود.');
    final raw = <(DateTime, int, String, Money, bool)>[];
    final orders = await (db.select(
      db.orders,
    )..where((t) => t.customerId.equals(customerId))).get();
    for (final o in orders) {
      final agreed = await agreedTotal(o.id);
      if (agreed != null) {
        raw.add((
          agreed.date,
          0,
          'الطلبية «${o.title}»: المبلغ المتفق عليه',
          agreed.amount,
          true,
        ));
      }
      final receipts = await (db.select(
        db.orderReceipts,
      )..where((t) => t.orderId.equals(o.id))).get();
      final bySerial = {for (final r in receipts) r.id: r.serial};
      for (final r in receipts) {
        final applied = Money(currencyOf(r.orderCurrency), r.appliedMinor);
        final converted = r.currency == r.orderCurrency
            ? ''
            : ' (${moneyText(Money(currencyOf(r.currency), r.amountMinor))} بسعر ${_rate(r.rateMilli!)})';
        if (r.kind == 'receipt') {
          raw.add((
            r.date,
            1,
            'سند قبض ${r.serial} · ${receiptMethodLabels[r.method]} · «${o.title}»$converted',
            applied,
            false,
          ));
        } else {
          raw.add((
            r.date,
            2,
            'عكس السند ${bySerial[r.reversesId]}: ${r.note}',
            applied,
            true,
          ));
        }
      }
    }
    raw.sort((a, b) {
      final c = a.$1.compareTo(b.$1);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });
    final balances = <Currency, Money>{};
    final entries = [
      for (final (date, _, text, amount, debit) in raw)
        (() {
          final before =
              balances[amount.currency] ?? Money.zero(amount.currency);
          final after = debit ? before + amount : before - amount;
          balances[amount.currency] = after;
          return StatementEntry(
            date: date,
            description: text,
            amount: amount,
            debit: debit,
            balance: after,
          );
        })(),
    ];
    return CustomerStatement(customer, entries, balances);
  }

  static String _rate(int milli) {
    final whole = milli ~/ 1000;
    final frac = milli % 1000;
    return frac == 0
        ? '$whole'
        : '$whole.${frac.toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '')}';
  }

  static String rateText(int milli) => _rate(milli);

  /// Cheques not yet cashed or returned (and not cancelled), by due date.
  Future<List<ChequeView>> pendingCheques() async {
    final rows =
        await (db.select(db.orderReceipts).join([
              innerJoin(
                db.orders,
                db.orders.id.equalsExp(db.orderReceipts.orderId),
              ),
              innerJoin(
                db.customers,
                db.customers.id.equalsExp(db.orders.customerId),
              ),
            ])..where(
              db.orderReceipts.method.equals('cheque') &
                  db.orderReceipts.kind.equals('receipt') &
                  db.orderReceipts.chequeStatus.equals('pending'),
            ))
            .get();
    final reversed = {
      for (final r in await (db.select(
        db.orderReceipts,
      )..where((t) => t.reversesId.isNotNull())).get())
        r.reversesId!,
    };
    final list = [
      for (final r in rows)
        if (!reversed.contains(r.readTable(db.orderReceipts).id))
          ChequeView(
            r.readTable(db.orderReceipts),
            r.readTable(db.customers).name,
            r.readTable(db.orders).title,
          ),
    ];
    list.sort((a, b) {
      final c = a.row.chequeDue!.compareTo(b.row.chequeDue!);
      return c != 0 ? c : a.row.serial.compareTo(b.row.serial);
    });
    return list;
  }

  /// Money in and out of the cashbox on the local [day], per currency.
  ///
  /// In: cash and transfer receipts on their date; cheques on the day they
  /// were marked cashed. Out: expenses, and reversals of receipts that had
  /// entered the cashbox. A pending or returned cheque never enters it.
  Future<CashboxDay> cashbox(DateTime day) async {
    final start = localDay(day);
    final end = DateTime(start.year, start.month, start.day + 1);
    final receipts = await db.select(db.orderReceipts).get();
    final byId = {for (final r in receipts) r.id: r};
    final all = <CashMovement>[];
    for (final r in receipts) {
      final amount = Money(currencyOf(r.currency), r.amountMinor);
      final original = r.kind == 'receipt' ? r : byId[r.reversesId]!;
      final DateTime? enteredAt = original.method == 'cheque'
          ? (original.chequeStatus == 'cashed' ? original.chequeStatusAt : null)
          : original.date;
      if (enteredAt == null) continue;
      if (r.kind == 'receipt') {
        all.add(
          CashMovement(
            enteredAt,
            'سند قبض ${r.serial} (${receiptMethodLabels[r.method]})',
            amount,
            true,
          ),
        );
      } else {
        all.add(
          CashMovement(
            r.date,
            'عكس السند ${original.serial}: ${r.note}',
            amount,
            false,
          ),
        );
      }
    }
    for (final e in await db.select(db.orderExpenses).get()) {
      final amount = Money(currencyOf(e.currency), e.amountMinor);
      all.add(
        CashMovement(
          e.date,
          e.kind == 'expense'
              ? 'مصروف: ${e.description}'
              : 'عكس مصروف: ${e.description} (${e.note})',
          amount,
          e.kind != 'expense',
        ),
      );
    }
    final totals = <Currency, CashboxCurrency>{};
    final today = <CashMovement>[];
    for (final m in all) {
      final c = m.amount.currency;
      final t =
          totals[c] ??
          CashboxCurrency(Money.zero(c), Money.zero(c), Money.zero(c));
      final local = m.time.toLocal();
      if (local.isBefore(start)) {
        totals[c] = CashboxCurrency(
          m.incoming ? t.opening + m.amount : t.opening - m.amount,
          t.incoming,
          t.outgoing,
        );
      } else if (local.isBefore(end)) {
        today.add(m);
        totals[c] = CashboxCurrency(
          t.opening,
          m.incoming ? t.incoming + m.amount : t.incoming,
          m.incoming ? t.outgoing : t.outgoing + m.amount,
        );
      } else {
        totals.putIfAbsent(c, () => t);
      }
    }
    today.sort((a, b) => a.time.compareTo(b.time));
    return CashboxDay(start, today, totals);
  }

  Future<ReceiptDocument> receiptDocument(int receiptId) async {
    final r = await _receipt(receiptId);
    final order = await _order(r.orderId);
    final customer = await (db.select(
      db.customers,
    )..where((t) => t.id.equals(order.customerId))).getSingle();
    return ReceiptDocument(
      row: r,
      customer: customer,
      order: order,
      reversal: r.kind == 'receipt' ? await _reversalOfReceipt(r.id) : null,
      original: r.reversesId == null ? null : await _receipt(r.reversesId!),
    );
  }

  /// True when the order has any money rows (it cannot be deleted then).
  Future<bool> hasRows(int orderId) async =>
      (await (db.select(
        db.orderReceipts,
      )..where((t) => t.orderId.equals(orderId))).get()).isNotEmpty ||
      (await (db.select(
        db.orderExpenses,
      )..where((t) => t.orderId.equals(orderId))).get()).isNotEmpty ||
      (await (db.select(
        db.orderAgreedTotals,
      )..where((t) => t.orderId.equals(orderId))).get()).isNotEmpty;

  Future<bool> isEmpty() async =>
      (await db.select(db.orderReceipts).get()).isEmpty &&
      (await db.select(db.orderExpenses).get()).isEmpty &&
      (await db.select(db.orderAgreedTotals).get()).isEmpty;

  // ------------------------------------------------------------------- backup

  static String? _iso(DateTime? d) => d?.toUtc().toIso8601String();

  Future<Map<String, Object?>> exportRows() async => {
    'agreedTotals': [
      for (final t in await (db.select(
        db.orderAgreedTotals,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get())
        {
          'id': t.id,
          'orderId': t.orderId,
          'currency': t.currency,
          'amountMinor': t.amountMinor,
          'note': t.note,
          'createdAt': _iso(t.createdAt),
        },
    ],
    'receipts': [
      for (final r in await (db.select(
        db.orderReceipts,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get())
        {
          'id': r.id,
          'serial': r.serial,
          'orderId': r.orderId,
          'kind': r.kind,
          'reversesId': r.reversesId,
          'date': _iso(r.date),
          'currency': r.currency,
          'amountMinor': r.amountMinor,
          'orderCurrency': r.orderCurrency,
          'appliedMinor': r.appliedMinor,
          'rateMilli': r.rateMilli,
          'method': r.method,
          'chequeNumber': r.chequeNumber,
          'chequeBank': r.chequeBank,
          'chequeDue': _iso(r.chequeDue),
          'chequeStatus': r.chequeStatus,
          'chequeStatusAt': _iso(r.chequeStatusAt),
          'note': r.note,
          'createdAt': _iso(r.createdAt),
        },
    ],
    'expenses': [
      for (final e in await (db.select(
        db.orderExpenses,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get())
        {
          'id': e.id,
          'orderId': e.orderId,
          'kind': e.kind,
          'reversesId': e.reversesId,
          'date': _iso(e.date),
          'description': e.description,
          'currency': e.currency,
          'amountMinor': e.amountMinor,
          'orderCurrency': e.orderCurrency,
          'appliedMinor': e.appliedMinor,
          'rateMilli': e.rateMilli,
          'note': e.note,
          'createdAt': _iso(e.createdAt),
        },
    ],
  };

  /// Strictly parses [raw] (from [exportRows]) against the backup's
  /// [orderIds]. Throws [FormatException] on anything inconsistent: unknown
  /// keys, orders, currencies, methods, amounts that do not match their
  /// stored rate, reversals that do not mirror their original, a second
  /// reversal, cheque fields on a non-cheque.
  static FinanceRows parseRows(Object? raw, Set<int> orderIds) {
    try {
      final j = raw as Map;
      if (j.length != 3) throw const FormatException('keys');
      void keys(Map m, Set<String> want) {
        if (m.length != want.length || !want.containsAll(m.keys)) {
          throw const FormatException('keys');
        }
      }

      DateTime date(Object? v) => DateTime.parse(v as String);
      DateTime? optDate(Object? v) => v == null ? null : date(v);
      String text(Object? v, int max, {bool required = false}) {
        final s = v as String;
        if (s.length > max || (required && s.trim().isEmpty)) {
          throw const FormatException('text');
        }
        return s;
      }

      int positive(Object? v) {
        final n = v as int;
        if (n <= 0 || n > 99999999999999) throw const FormatException('n');
        return n;
      }

      void order(int id) {
        if (!orderIds.contains(id)) throw const FormatException('order');
      }

      void applied(
        String currency,
        int amount,
        String orderCurrency,
        int appliedMinor,
        int? rate,
      ) {
        final (a, r) = _apply(
          Money(currencyOf(currency), amount),
          currencyOf(orderCurrency),
          rate,
        );
        if (a.minor != appliedMinor || r != rate) {
          throw const FormatException('applied');
        }
      }

      final totals = <OrderAgreedTotalsCompanion>[];
      final totalIds = <int>{};
      for (final t in j['agreedTotals'] as List) {
        keys(t as Map, {
          'id',
          'orderId',
          'currency',
          'amountMinor',
          'note',
          'createdAt',
        });
        final id = positive(t['id']);
        if (!totalIds.add(id)) throw const FormatException('id');
        order(t['orderId'] as int);
        totals.add(
          OrderAgreedTotalsCompanion.insert(
            id: Value(id),
            orderId: t['orderId'] as int,
            currency: currencyOf(t['currency'] as String).name,
            amountMinor: positive(t['amountMinor']),
            note: text(t['note'], 500),
            createdAt: date(t['createdAt']),
          ),
        );
      }

      final receipts = <OrderReceiptsCompanion>[];
      final receiptById = <int, Map>{};
      final serials = <int>{};
      final reversedIds = <int>{};
      for (final r in j['receipts'] as List) {
        keys(r as Map, {
          'id',
          'serial',
          'orderId',
          'kind',
          'reversesId',
          'date',
          'currency',
          'amountMinor',
          'orderCurrency',
          'appliedMinor',
          'rateMilli',
          'method',
          'chequeNumber',
          'chequeBank',
          'chequeDue',
          'chequeStatus',
          'chequeStatusAt',
          'note',
          'createdAt',
        });
        final id = positive(r['id']);
        if (receiptById.containsKey(id) ||
            !serials.add(positive(r['serial']))) {
          throw const FormatException('id');
        }
        order(r['orderId'] as int);
        final kind = r['kind'] as String;
        final method = r['method'] as String;
        if (!receiptMethods.contains(method)) {
          throw const FormatException('method');
        }
        applied(
          r['currency'] as String,
          positive(r['amountMinor']),
          r['orderCurrency'] as String,
          positive(r['appliedMinor']),
          r['rateMilli'] as int?,
        );
        final status = r['chequeStatus'] as String?;
        if (kind == 'receipt') {
          if (r['reversesId'] != null) throw const FormatException('rev');
          final cheque = method == 'cheque';
          if (cheque) {
            text(r['chequeNumber'], 60, required: true);
            text(r['chequeBank'], 120, required: true);
            date(r['chequeDue']);
            if (!chequeStatuses.contains(status) ||
                (status == 'pending') != (r['chequeStatusAt'] == null)) {
              throw const FormatException('cheque');
            }
          } else if (r['chequeNumber'] != '' ||
              r['chequeBank'] != '' ||
              r['chequeDue'] != null ||
              status != null ||
              r['chequeStatusAt'] != null) {
            throw const FormatException('cheque');
          }
        } else if (kind == 'reversal') {
          final target = receiptById[r['reversesId'] as int];
          if (target == null ||
              target['kind'] != 'receipt' ||
              !reversedIds.add(target['id'] as int) ||
              target['orderId'] != r['orderId'] ||
              target['currency'] != r['currency'] ||
              target['amountMinor'] != r['amountMinor'] ||
              target['orderCurrency'] != r['orderCurrency'] ||
              target['appliedMinor'] != r['appliedMinor'] ||
              target['rateMilli'] != r['rateMilli'] ||
              target['method'] != r['method'] ||
              r['chequeNumber'] != '' ||
              r['chequeBank'] != '' ||
              r['chequeDue'] != null ||
              status != null ||
              r['chequeStatusAt'] != null) {
            throw const FormatException('reversal');
          }
          text(r['note'], 500, required: true);
        } else {
          throw const FormatException('kind');
        }
        receiptById[id] = r;
        receipts.add(
          OrderReceiptsCompanion.insert(
            id: Value(id),
            serial: r['serial'] as int,
            orderId: r['orderId'] as int,
            kind: kind,
            reversesId: Value(r['reversesId'] as int?),
            date: date(r['date']),
            currency: r['currency'] as String,
            amountMinor: r['amountMinor'] as int,
            orderCurrency: r['orderCurrency'] as String,
            appliedMinor: r['appliedMinor'] as int,
            rateMilli: Value(r['rateMilli'] as int?),
            method: method,
            chequeNumber: text(r['chequeNumber'], 60),
            chequeBank: text(r['chequeBank'], 120),
            chequeDue: Value(optDate(r['chequeDue'])),
            chequeStatus: Value(status),
            chequeStatusAt: Value(optDate(r['chequeStatusAt'])),
            note: text(r['note'], 500),
            createdAt: date(r['createdAt']),
          ),
        );
      }
      // A returned cheque must have been reversed.
      for (final r in receiptById.values) {
        if (r['chequeStatus'] == 'returned' && !reversedIds.contains(r['id'])) {
          throw const FormatException('returned');
        }
      }

      final expenses = <OrderExpensesCompanion>[];
      final expenseById = <int, Map>{};
      final expenseReversed = <int>{};
      for (final e in j['expenses'] as List) {
        keys(e as Map, {
          'id',
          'orderId',
          'kind',
          'reversesId',
          'date',
          'description',
          'currency',
          'amountMinor',
          'orderCurrency',
          'appliedMinor',
          'rateMilli',
          'note',
          'createdAt',
        });
        final id = positive(e['id']);
        if (expenseById.containsKey(id)) throw const FormatException('id');
        order(e['orderId'] as int);
        applied(
          e['currency'] as String,
          positive(e['amountMinor']),
          e['orderCurrency'] as String,
          positive(e['appliedMinor']),
          e['rateMilli'] as int?,
        );
        final kind = e['kind'] as String;
        if (kind == 'expense') {
          if (e['reversesId'] != null) throw const FormatException('rev');
        } else if (kind == 'reversal') {
          final target = expenseById[e['reversesId'] as int];
          if (target == null ||
              target['kind'] != 'expense' ||
              !expenseReversed.add(target['id'] as int) ||
              target['orderId'] != e['orderId'] ||
              target['currency'] != e['currency'] ||
              target['amountMinor'] != e['amountMinor'] ||
              target['appliedMinor'] != e['appliedMinor']) {
            throw const FormatException('reversal');
          }
          text(e['note'], 500, required: true);
        } else {
          throw const FormatException('kind');
        }
        expenseById[id] = e;
        expenses.add(
          OrderExpensesCompanion.insert(
            id: Value(id),
            orderId: e['orderId'] as int,
            kind: kind,
            reversesId: Value(e['reversesId'] as int?),
            date: date(e['date']),
            description: text(e['description'], 200, required: true),
            currency: e['currency'] as String,
            amountMinor: e['amountMinor'] as int,
            orderCurrency: e['orderCurrency'] as String,
            appliedMinor: e['appliedMinor'] as int,
            rateMilli: Value(e['rateMilli'] as int?),
            note: text(e['note'], 500),
            createdAt: date(e['createdAt']),
          ),
        );
      }
      return FinanceRows(totals, receipts, expenses);
    } catch (_) {
      throw const FormatException('بيانات الدفعات والمصاريف غير صالحة.');
    }
  }

  /// Run inside the restore transaction, before orders are cleared.
  Future<void> clear() async {
    // Reversals first: they reference the rows they cancel.
    await (db.delete(
      db.orderReceipts,
    )..where((t) => t.reversesId.isNotNull())).go();
    await db.delete(db.orderReceipts).go();
    await (db.delete(
      db.orderExpenses,
    )..where((t) => t.reversesId.isNotNull())).go();
    await db.delete(db.orderExpenses).go();
    await db.delete(db.orderAgreedTotals).go();
  }

  Future<void> insertRows(FinanceRows rows) => db.batch((b) {
    b.insertAll(db.orderAgreedTotals, rows.agreedTotals);
    b.insertAll(db.orderReceipts, rows.receipts);
    b.insertAll(db.orderExpenses, rows.expenses);
  });
}

class FinanceRows {
  const FinanceRows(this.agreedTotals, this.receipts, this.expenses);
  final List<OrderAgreedTotalsCompanion> agreedTotals;
  final List<OrderReceiptsCompanion> receipts;
  final List<OrderExpensesCompanion> expenses;
}
