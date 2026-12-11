import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../data/appointments.dart';
import '../../data/database.dart';
import '../../data/order_repository.dart';
import '../../documents/appointment_pdf.dart';
import '../../documents/cut_sheet_pdf.dart' show PdfFonts;
import '../finance/finance_pages.dart' show shareWithSystem;
import '../owner/worker_gate.dart';

/// Hands the customer's short text (and a small card PDF) to the system.
/// Replaceable in tests.
typedef ShareAppointment =
    Future<void> Function(AppointmentView v, String text);

/// The existing share path (as the customer statement): the text goes to
/// the clipboard and with the card through the share sheet (on Windows the
/// card opens and the text is pasted into WhatsApp).
Future<void> shareAppointmentWithSystem(AppointmentView v, String text) async {
  final pdf = await buildAppointmentPdf(v, await PdfFonts.load());
  await shareWithSystem(
    pdf,
    'موعد-${v.appointment.kind.label}.pdf',
    text,
    subject: 'موعد ${v.appointment.kind.label}',
  );
}

/// Shows the customer's text with «نسخ» and «مشاركة».
Future<void> showShareAppointment(
  BuildContext context,
  AppointmentView v,
  ShareAppointment share,
) {
  final text = appointmentShareText(v);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('مشاركة الموعد'),
      content: SelectableText(
        text,
        key: const ValueKey('appointment-share-text'),
      ),
      actions: [
        TextButton(
          key: const ValueKey('appointment-copy'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('نسخ النص'),
        ),
        FilledButton.icon(
          key: const ValueKey('appointment-send'),
          onPressed: () async {
            Navigator.pop(context);
            await share(v, text);
          },
          icon: const Icon(Icons.ios_share),
          label: const Text('مشاركة'),
        ),
      ],
    ),
  );
}

const _durations = [30, 60, 90, 120, 180, 240, 360, 480];

IconData kindIcon(AppointmentKind k) => switch (k) {
  AppointmentKind.measure => Icons.straighten,
  AppointmentKind.delivery => Icons.local_shipping_outlined,
  AppointmentKind.install => Icons.handyman_outlined,
};

/// Create or edit one appointment (#85). The order is required; the
/// address starts as the customer's (or the measurement sheet's). An
/// overlap with the same team is a warning, never a block.
class AppointmentPage extends StatefulWidget {
  const AppointmentPage({
    required this.db,
    this.appointmentId,
    this.orderId,
    this.customerId,
    this.kind = AppointmentKind.install,
    this.address,
    this.initialStart,
    this.clock = DateTime.now,
    this.share = shareAppointmentWithSystem,
    super.key,
  });
  final AppDatabase db;
  final int? appointmentId;

  /// Fixed order (opened from the order page or a linked sheet).
  final int? orderId;

  /// Offer only this customer's orders (opened from a measurement sheet).
  final int? customerId;
  final AppointmentKind kind;
  final String? address;
  final DateTime? initialStart;
  final DateTime Function() clock;
  final ShareAppointment share;
  @override
  State<AppointmentPage> createState() => _AppointmentPageState();
}

class _AppointmentPageState extends State<AppointmentPage> {
  late final repo = AppointmentRepository(widget.db, clock: widget.clock);
  OrderRepository get orders => OrderRepository(widget.db);
  bool loading = true;
  List<OrderSummary> choices = [];
  int? orderId;
  late AppointmentKind kind = widget.kind;
  late DateTime day;
  late TimeOfDay time;
  int minutes = 120;
  AppointmentStatus status = AppointmentStatus.upcoming;
  final team = TextEditingController();
  final address = TextEditingController();
  final notes = TextEditingController();
  List<AppointmentView> clashes = [];
  AppointmentView? saved;
  String? error;
  int _check = 0;

  bool get editing => widget.appointmentId != null;
  DateTime get startsAt =>
      DateTime(day.year, day.month, day.day, time.hour, time.minute);

  @override
  void initState() {
    super.initState();
    final start =
        widget.initialStart ??
        () {
          final n = widget.clock();
          return DateTime(n.year, n.month, n.day + 1, 9);
        }();
    day = dayOf(start);
    time = TimeOfDay(hour: start.hour, minute: start.minute);
    orderId = widget.orderId;
    load();
  }

  @override
  void dispose() {
    for (final c in [team, address, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    try {
      AppointmentView? v;
      if (widget.appointmentId case final id?) v = await repo.view(id);
      final list = widget.orderId == null && v == null
          ? await orders.orders(customerId: widget.customerId)
          : <OrderSummary>[];
      String? customerAddress;
      final fixed = v?.appointment.orderId ?? widget.orderId;
      if (v == null && widget.address == null && fixed != null) {
        customerAddress = await addressOfOrder(fixed);
      }
      if (!mounted) return;
      setState(() {
        choices = list;
        if (v case final s?) {
          final a = s.appointment;
          saved = s;
          orderId = a.orderId;
          kind = a.kind;
          day = dayOf(a.startsAt);
          time = TimeOfDay(hour: a.startsAt.hour, minute: a.startsAt.minute);
          minutes = a.durationMinutes;
          status = a.status;
          team.text = a.team;
          address.text = a.address;
          notes.text = a.notes;
        } else {
          address.text = widget.address ?? customerAddress ?? '';
        }
        loading = false;
      });
      if (v == null && orderId == null && list.length == 1) {
        await pickOrder(list.single.id);
      }
      await recheck();
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<String> addressOfOrder(int id) async {
    final o = await orders.order(id);
    return (await orders.customer(o.customerId)).address;
  }

  Future<void> pickOrder(int? id) async {
    setState(() => orderId = id);
    if (id == null || address.text.trim().isNotEmpty) return;
    final a = await addressOfOrder(id);
    if (mounted && address.text.trim().isEmpty) {
      setState(() => address.text = a);
    }
  }

  /// A new order for the sheet's customer when they have none yet.
  Future<void> newOrder() async {
    final c = widget.customerId;
    if (c == null) return;
    final place = (widget.address ?? '').trim();
    final title = place.isEmpty
        ? 'قياس'
        : 'قياس — ${place.length > 100 ? place.substring(0, 100) : place}';
    final id = await orders.createOrder(customerId: c, title: title);
    final list = await orders.orders(customerId: c);
    if (!mounted) return;
    setState(() => choices = list);
    await pickOrder(id);
  }

  Appointment draft() => Appointment(
    id: widget.appointmentId ?? 0,
    orderId: orderId ?? 0,
    kind: kind,
    startsAt: startsAt,
    durationMinutes: minutes,
    team: team.text,
    address: address.text,
    notes: notes.text,
    status: status,
    createdAt: DateTime(2000),
    updatedAt: DateTime(2000),
  );

  Future<void> recheck() async {
    final ticket = ++_check;
    final found = await repo.clashes(draft());
    if (mounted && ticket == _check) setState(() => clashes = found);
  }

  Future<void> save() async {
    final o = orderId;
    if (o == null) {
      setState(() => error = 'اختر الطلبية.');
      return;
    }
    try {
      if (widget.appointmentId case final id?) {
        await repo.update(
          id,
          orderId: o,
          kind: kind,
          startsAt: startsAt,
          durationMinutes: minutes,
          team: team.text,
          address: address.text,
          notes: notes.text,
          status: status,
        );
      } else {
        await repo.create(
          orderId: o,
          kind: kind,
          startsAt: startsAt,
          durationMinutes: minutes,
          team: team.text,
          address: address.text,
          notes: notes.text,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الموعد؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete-appointment'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await repo.delete(widget.appointmentId!);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> pickDay() async {
    final d = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(day.year - 1),
      lastDate: DateTime(day.year + 3),
    );
    if (d == null) return;
    setState(() => day = dayOf(d));
    await recheck();
  }

  Future<void> pickTime() async {
    final t = await showTimePicker(context: context, initialTime: time);
    if (t == null) return;
    setState(() => time = t);
    await recheck();
  }

  String orderLabel(OrderSummary o) => '${o.title} — ${o.customerName}';

  @override
  Widget build(BuildContext context) => WorkerModeBuilder(
    db: widget.db,
    builder: (context, mode) => _page(context, worker: mode != false),
  );

  /// [worker]: no new order from here (AGENT-016 part 4).
  Widget _page(BuildContext context, {required bool worker}) {
    final s = saved;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'الموعد' : 'موعد ${kind.label} جديد'),
        actions: [
          if (s != null)
            IconButton(
              key: const ValueKey('appointment-delete'),
              tooltip: 'حذف الموعد',
              icon: const Icon(Icons.delete_outline),
              onPressed: delete,
            ),
        ],
      ),
      body: loading
          ? Center(child: Text(error ?? 'جارٍ التحميل'))
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    if (s != null)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: Text(s.customerName),
                          subtitle: Text(
                            [
                              s.orderTitle,
                              s.customerPhone,
                            ].where((t) => t.isNotEmpty).join(' · '),
                          ),
                        ),
                      )
                    else if (widget.orderId == null) ...[
                      if (choices.isEmpty)
                        Text(
                          widget.customerId == null
                              ? 'لا توجد طلبيات بعد. أنشئ طلبية أولاً.'
                              : 'لا توجد طلبية لهذا الزبون بعد.',
                        )
                      else
                        DropdownButtonFormField<int>(
                          key: const ValueKey('appointment-order'),
                          initialValue: orderId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'الطلبية',
                          ),
                          items: [
                            for (final o in choices)
                              DropdownMenuItem(
                                value: o.id,
                                child: Text(
                                  orderLabel(o),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: pickOrder,
                        ),
                      if (widget.customerId != null && !worker)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            key: const ValueKey('appointment-new-order'),
                            onPressed: newOrder,
                            icon: const Icon(Icons.add),
                            label: const Text('طلبية جديدة لهذا الزبون'),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    SegmentedButton<AppointmentKind>(
                      key: const ValueKey('appointment-kind'),
                      segments: [
                        for (final k in AppointmentKind.values)
                          ButtonSegment(
                            value: k,
                            label: Text(
                              k.label,
                              key: ValueKey('kind-${k.name}'),
                            ),
                          ),
                      ],
                      selected: {kind},
                      onSelectionChanged: (v) =>
                          setState(() => kind = v.single),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: OutlinedButton.icon(
                            key: const ValueKey('appointment-date'),
                            onPressed: pickDay,
                            icon: const Icon(Icons.event_outlined),
                            label: Text(
                              dayLabel(day),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: OutlinedButton.icon(
                            key: const ValueKey('appointment-time'),
                            onPressed: pickTime,
                            icon: const Icon(Icons.schedule),
                            label: Text(
                              timeLabel(startsAt),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      key: const ValueKey('appointment-duration'),
                      initialValue: _durations.contains(minutes)
                          ? minutes
                          : null,
                      decoration: const InputDecoration(labelText: 'المدة'),
                      items: [
                        for (final m in {
                          ..._durations,
                          minutes,
                        }.toList()..sort())
                          DropdownMenuItem(
                            value: m,
                            child: Text(durationLabel(m)),
                          ),
                      ],
                      onChanged: (v) {
                        setState(() => minutes = v!);
                        recheck();
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('appointment-team'),
                      controller: team,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'الفريق أو العامل',
                        hintText: 'مثلاً: فريق أبو أحمد',
                      ),
                      onChanged: (_) => recheck(),
                    ),
                    if (clashes.isNotEmpty)
                      Container(
                        key: const ValueKey('appointment-clash'),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Palette.warningSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'تنبيه: «${team.text.trim()}» عنده موعد آخر بنفس '
                          'الوقت: ${[for (final c in clashes) '${c.appointment.kind.label} عند ${c.customerName} ${timeLabel(c.appointment.startsAt)}'].join('، ')}. '
                          'يمكنك الحفظ رغم ذلك.',
                          style: const TextStyle(color: Palette.warning),
                        ),
                      ),
                    TextField(
                      key: const ValueKey('appointment-address'),
                      controller: address,
                      maxLength: 200,
                      decoration: const InputDecoration(labelText: 'العنوان'),
                    ),
                    TextField(
                      key: const ValueKey('appointment-notes'),
                      controller: notes,
                      maxLength: 1000,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'ملاحظات للفريق',
                      ),
                    ),
                    if (editing) ...[
                      const SizedBox(height: 8),
                      const Text('الحالة'),
                      const SizedBox(height: 6),
                      SegmentedButton<AppointmentStatus>(
                        key: const ValueKey('appointment-status'),
                        segments: [
                          for (final st in AppointmentStatus.values)
                            ButtonSegment(
                              value: st,
                              label: Text(
                                st.label,
                                key: ValueKey('status-${st.name}'),
                              ),
                            ),
                        ],
                        selected: {status},
                        onSelectionChanged: (v) {
                          setState(() => status = v.single);
                          recheck();
                        },
                      ),
                    ],
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error!,
                          key: const ValueKey('appointment-error'),
                          style: const TextStyle(color: Palette.danger),
                        ),
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const ValueKey('save-appointment'),
                      onPressed: save,
                      child: const Text('حفظ الموعد'),
                    ),
                    if (s != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const ValueKey('appointment-share'),
                        onPressed: () =>
                            showShareAppointment(context, s, widget.share),
                        icon: const Icon(Icons.ios_share),
                        label: const Text('مشاركة الموعد'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}
