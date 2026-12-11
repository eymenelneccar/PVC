import 'package:pvc_engine/pvc_engine.dart';

import 'appointments.dart';
import 'database.dart';
import 'finance_repository.dart';
import 'production_repository.dart';
import 'stock_repository.dart';

/// Today's counts on the home screen (release-plan §4). Counts only; each
/// opens its own screen.
class HomeAlerts {
  const HomeAlerts({
    required this.chequesDue,
    required this.stockBelowMinimum,
    required this.unconfirmedCutJobs,
    this.appointmentsToday = 0,
    this.appointmentsTomorrow = 0,
  });

  /// Pending cheques due within 7 days of today (overdue included).
  final int chequesDue;

  /// Stock items whose balance is below the owner's minimum.
  final int stockBelowMinimum;

  /// Saved cut plans whose cut is not confirmed yet.
  final int unconfirmedCutJobs;

  /// Upcoming measuring, delivery and installation appointments.
  final int appointmentsToday;
  final int appointmentsTomorrow;

  static const chequeWindowDays = 7;

  static Future<HomeAlerts> load(AppDatabase db, DateTime now) async {
    final today = DateTime(now.year, now.month, now.day);
    final limit = today.add(const Duration(days: chequeWindowDays + 1));
    final cheques = await FinanceRepository(db).pendingCheques();
    final alerts = await StockRepository(db).alerts();
    final soon = await AppointmentRepository(db).soon(now);
    return HomeAlerts(
      chequesDue: cheques
          .where((c) => c.row.chequeDue!.toLocal().isBefore(limit))
          .length,
      stockBelowMinimum: {
        for (final a in alerts)
          if (a.kind == StockAlertKind.belowMinimum) a.key,
      }.length,
      unconfirmedCutJobs: await ProductionRepository(db).unconfirmedJobCount(),
      appointmentsToday: soon.today,
      appointmentsTomorrow: soon.tomorrow,
    );
  }
}
