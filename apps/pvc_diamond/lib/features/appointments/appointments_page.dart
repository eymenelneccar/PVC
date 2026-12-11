import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/appointments.dart';
import '../../data/database.dart';
import 'appointment_page.dart';

enum CalendarView {
  month('شهر'),
  week('أسبوع');

  const CalendarView(this.label);
  final String label;
}

String _key(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

Color kindColour(AppointmentKind k) => switch (k) {
  AppointmentKind.measure => Palette.primary,
  AppointmentKind.delivery => Palette.warning,
  AppointmentKind.install => const Color(0xff6a4fc9),
};

/// «المواعيد» (#85): a month and a week view, Saturday first, with the
/// day's measuring, delivery and installation appointments.
class AppointmentsPage extends StatefulWidget {
  const AppointmentsPage({
    required this.db,
    this.clock = DateTime.now,
    this.share = shareAppointmentWithSystem,
    super.key,
  });
  final AppDatabase db;
  final DateTime Function() clock;
  final ShareAppointment share;
  @override
  State<AppointmentsPage> createState() => _AppointmentsPageState();
}

class _AppointmentsPageState extends State<AppointmentsPage> {
  late final repo = AppointmentRepository(widget.db, clock: widget.clock);
  CalendarView view = CalendarView.month;
  late DateTime selected = dayOf(widget.clock());
  List<AppointmentView> items = [];
  Set<int> clashing = {};
  String? error;

  DateTime get today => dayOf(widget.clock());

  /// First and last+1 day shown.
  (DateTime, DateTime) get range {
    if (view == CalendarView.week) {
      final s = weekStart(selected);
      return (s, DateTime(s.year, s.month, s.day + 7));
    }
    final s = weekStart(DateTime(selected.year, selected.month));
    return (s, DateTime(s.year, s.month, s.day + 42));
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final (from, to) = range;
      final list = await repo.between(from, to);
      // Clashes can cross the edge of the range: look one day around.
      final around = await repo.between(
        from.subtract(const Duration(days: 1)),
        to.add(const Duration(days: 1)),
      );
      if (!mounted) return;
      setState(() {
        items = list;
        clashing = AppointmentRepository.clashing(around);
        error = null;
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  List<AppointmentView> on(DateTime day) => [
    for (final v in items)
      if (dayOf(v.appointment.startsAt) == day) v,
  ];

  void move(int step) {
    setState(() {
      selected = view == CalendarView.week
          ? DateTime(selected.year, selected.month, selected.day + 7 * step)
          : DateTime(selected.year, selected.month + step);
    });
    load();
  }

  String get title {
    if (view == CalendarView.month) {
      return '${arabicMonths[selected.month - 1]} ${selected.year}';
    }
    final s = weekStart(selected);
    final e = DateTime(s.year, s.month, s.day + 6);
    return s.month == e.month
        ? '${s.day} – ${e.day} ${arabicMonths[e.month - 1]} ${e.year}'
        : '${s.day} ${arabicMonths[s.month - 1]} – '
              '${e.day} ${arabicMonths[e.month - 1]} ${e.year}';
  }

  Future<void> open(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute<bool>(builder: (_) => page),
    );
    await load();
  }

  Future<void> create() => open(
    AppointmentPage(
      db: widget.db,
      initialStart: DateTime(selected.year, selected.month, selected.day, 9),
      clock: widget.clock,
      share: widget.share,
    ),
  );

  Widget tile(AppointmentView v) {
    final a = v.appointment;
    final faded = a.status != AppointmentStatus.upcoming;
    return Card(
      key: ValueKey('appointment-${v.id}'),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kindColour(a.kind).withValues(alpha: 0.14),
          foregroundColor: kindColour(a.kind),
          child: Icon(kindIcon(a.kind), size: 20),
        ),
        title: Text(
          '${a.kind.label} · ${v.customerName}',
          style: faded ? TextStyle(color: Theme.of(context).hintColor) : null,
        ),
        subtitle: Text(
          [
            '${timeLabel(a.startsAt)} · ${durationLabel(a.durationMinutes)}',
            v.orderTitle,
            if (a.team.isNotEmpty) a.team,
            if (a.status != AppointmentStatus.upcoming) a.status.label,
          ].join(' · '),
        ),
        trailing: clashing.contains(v.id)
            ? Tooltip(
                message: 'الفريق نفسه عنده موعد آخر بنفس الوقت',
                child: Icon(
                  Icons.warning_amber_rounded,
                  key: ValueKey('clash-${v.id}'),
                  color: Palette.warning,
                ),
              )
            : null,
        onTap: () => open(
          AppointmentPage(
            db: widget.db,
            appointmentId: v.id,
            clock: widget.clock,
            share: widget.share,
          ),
        ),
      ),
    );
  }

  Widget dayList(DateTime day) {
    final list = on(day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(
            day == today ? 'اليوم · ${dayLabel(day)}' : dayLabel(day),
            key: ValueKey('day-title-${_key(day)}'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (list.isEmpty)
          Text(
            'لا مواعيد.',
            style: TextStyle(color: Theme.of(context).hintColor),
          ),
        for (final v in list) tile(v),
      ],
    );
  }

  Widget monthGrid() {
    final (start, _) = range;
    final days = [
      for (var i = 0; i < 42; i++)
        DateTime(start.year, start.month, start.day + i),
    ];
    // Drop a sixth row that is all next month.
    final rows = days[35].month != selected.month ? 5 : 6;
    return Column(
      children: [
        Row(
          children: [
            for (final w in arabicWeekdays)
              Expanded(
                child: Center(
                  child: FittedBox(
                    child: Text(
                      w,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).hintColor,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (final d in days.sublist(r * 7, r * 7 + 7))
                Expanded(child: dayCell(d)),
            ],
          ),
      ],
    );
  }

  Widget dayCell(DateTime d) {
    final list = on(d);
    final inMonth = d.month == selected.month;
    final isSelected = d == selected;
    return InkWell(
      key: ValueKey('day-${_key(d)}'),
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        setState(() => selected = d);
        if (!inMonth) load();
      },
      child: Container(
        height: 52,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: isSelected ? Palette.primarySoft : null,
          borderRadius: BorderRadius.circular(10),
          border: d == today
              ? Border.all(color: Palette.primary, width: 1.5)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${d.day}',
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.w700 : null,
                color: inMonth ? null : Theme.of(context).disabledColor,
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final v in list.take(3))
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: clashing.contains(v.id)
                            ? Palette.danger
                            : kindColour(v.appointment.kind),
                      ),
                    ),
                  if (list.length > 3)
                    const Text('+', style: TextStyle(fontSize: 8)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (start, _) = range;
    return Scaffold(
      appBar: AppBar(title: const Text('المواعيد')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('new-appointment'),
        onPressed: create,
        icon: const Icon(Icons.add),
        label: const Text('موعد جديد'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            children: [
              SegmentedButton<CalendarView>(
                key: const ValueKey('appointments-view'),
                segments: [
                  for (final v in CalendarView.values)
                    ButtonSegment(
                      value: v,
                      label: Text(v.label, key: ValueKey('view-${v.name}')),
                    ),
                ],
                selected: {view},
                onSelectionChanged: (v) {
                  setState(() => view = v.single);
                  load();
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('appointments-prev'),
                    tooltip: view == CalendarView.month
                        ? 'الشهر السابق'
                        : 'الأسبوع السابق',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => move(-1),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      key: const ValueKey('appointments-title'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('appointments-next'),
                    tooltip: view == CalendarView.month
                        ? 'الشهر التالي'
                        : 'الأسبوع التالي',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => move(1),
                  ),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const ValueKey('appointments-today'),
                  onPressed: () {
                    setState(() => selected = today);
                    load();
                  },
                  child: const Text('اليوم'),
                ),
              ),
              if (error != null) Text(error!),
              if (view == CalendarView.month) ...[
                monthGrid(),
                dayList(selected),
              ] else
                for (var i = 0; i < 7; i++)
                  dayList(DateTime(start.year, start.month, start.day + i)),
            ],
          ),
        ),
      ),
    );
  }
}
