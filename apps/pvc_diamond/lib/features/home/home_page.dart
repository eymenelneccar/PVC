import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../appointments/appointments_page.dart';
import '../../app/theme.dart';
import '../../data/auto_backup.dart';
import '../../data/catalogue_repository.dart';
import '../../data/draft_repository.dart';
import '../../data/home_alerts.dart';
import '../../data/order_repository.dart';
import '../../data/storage.dart';
import '../catalogue/catalogue_page.dart';
import '../designer/designer_page.dart';
import '../finance/finance_pages.dart';
import '../measurements/measurement_pages.dart';
import '../orders/order_page.dart';
import '../orders/orders_page.dart';
import '../production/cut_jobs_page.dart';
import '../settings/settings_page.dart';
import '../stock/stock_pages.dart';
import '../help/help_widgets.dart';
import '../help/help_texts.dart';
import '../owner/owner_pin.dart';
import '../owner/worker_gate.dart';
import '../../data/device_settings.dart';
import '../../data/worker_mode.dart';

/// The start screen (release-plan §4): three large buttons, a few small
/// links, and today's alerts. Everything else is one step deeper.
class HomePage extends StatefulWidget {
  const HomePage({
    this.storage,
    this.clock = DateTime.now,
    this.autoBackup,
    super.key,
  });

  /// `null` on the web preview (no durable storage).
  final AppStorage? storage;
  final DateTime Function() clock;

  /// The automatic backup running since the app opened; a failure is shown
  /// once as a banner.
  final Future<AutoBackupResult>? autoBackup;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  HomeAlerts? alerts;
  bool hasDraft = false;
  String? alertError;
  String? backupFailure;

  @override
  void initState() {
    super.initState();
    load();
    watchAutoBackup();
  }

  Future<void> watchAutoBackup() async {
    final run = widget.autoBackup;
    final storage = widget.storage;
    if (run == null || storage == null) return;
    final result = await run;
    if (!result.showFailure || !mounted) return;
    setState(() => backupFailure = result.failure);
    try {
      await storage.autoBackup.markFailureShown();
    } on Object {
      // Shown again next time; nothing else to do.
    }
  }

  Future<void> load() async {
    final storage = widget.storage;
    if (storage == null) return;
    final db = storage.repository.db;
    try {
      final a = await HomeAlerts.load(db, widget.clock());
      final draft = await DraftRepository(db).read();
      if (mounted) {
        setState(() {
          alerts = a;
          hasDraft = draft != null;
          alertError = null;
        });
      }
    } on Object {
      if (mounted) setState(() => alertError = 'تعذّر حساب تنبيهات اليوم.');
    }
  }

  void toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Pushes [page] when storage exists, then refreshes the alerts.
  Future<void> open(Widget Function(AppStorage storage) page) async {
    final storage = widget.storage;
    if (storage == null) {
      toast('هذه الشاشة تحتاج نسخة الجهاز (Windows أو الهاتف).');
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => page(storage)),
    );
    await load();
  }

  Future<void> newOrder() async {
    final storage = widget.storage;
    if (storage == null) {
      toast('الطلبيات تحتاج نسخة الجهاز (Windows أو الهاتف).');
      return;
    }
    final id = await showDialog<int>(
      context: context,
      builder: (_) =>
          NewOrderDialog(repo: OrderRepository(storage.repository.db)),
    );
    if (id == null || !mounted) return;
    await open((s) => OrderPage(storage: s, orderId: id));
  }

  Future<void> openCatalogue() async {
    final storage = widget.storage;
    if (storage == null) {
      toast('الكتالوج المحلي متاح في نسخة الجهاز.');
      return;
    }
    final selected = await Navigator.push<SystemDefinition>(
      context,
      MaterialPageRoute(
        builder: (_) => CataloguePage(
          repository: CatalogueRepository(storage.repository.db),
          importFolder: storage.importFolder,
        ),
      ),
    );
    if (selected == null || !mounted) return;
    try {
      await storage.production.chooseSystem(selected);
      toast('صار «${selected.reference.systemName}» النظام المفضّل للرسم.');
    } on Object {
      toast('تعذّر حفظ اختيار النظام. أعد المحاولة.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = widget.storage;
    if (storage == null) return ownerHome(context);
    return WorkerModeBuilder(
      db: storage.repository.db,
      builder: (context, worker) => switch (worker) {
        false => ownerHome(context),
        true => workerHome(context, storage),
        null => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      },
    );
  }

  /// Leaving worker mode needs the owner PIN typed now.
  Future<void> leaveWorkerMode(AppStorage storage) async {
    final db = storage.repository.db;
    OwnerLock.of(db).lock();
    if (!await requireOwner(context, db)) return;
    try {
      await WorkerMode.of(db).disable();
      await load();
    } on FormatException catch (e) {
      toast(e.message);
    }
  }

  /// «وضع العامل» (AGENT-016 part 4): the four screens a worker needs and
  /// nothing with money.
  Widget workerHome(BuildContext context, AppStorage storage) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final buttons = [
      _BigButton(
        key: const ValueKey('worker-orders'),
        icon: Icons.assignment_outlined,
        label: 'الطلبيات',
        onPressed: () => open((s) => OrdersPage(storage: s)),
      ),
      _BigButton(
        key: const ValueKey('worker-measurements'),
        icon: Icons.straighten,
        label: 'ورقة القياس',
        onPressed: () => open((s) => MeasurementsPage(storage: s)),
      ),
      _BigButton(
        key: const ValueKey('worker-cuts'),
        icon: Icons.content_cut,
        label: 'ورقة القص / وضع المنشار',
        onPressed: () => open(
          (s) => CutJobsPage(production: s.production, designs: s.repository),
        ),
      ),
      _BigButton(
        key: const ValueKey('worker-appointments'),
        icon: Icons.event_available_outlined,
        label: 'المواعيد',
        onPressed: () => open(
          (s) => AppointmentsPage(db: s.repository.db, clock: widget.clock),
        ),
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('وضع العامل'),
        actions: [
          TextButton.icon(
            key: const ValueKey('worker-exit'),
            onPressed: () => leaveWorkerMode(storage),
            icon: const Icon(Icons.lock_open_outlined),
            label: const Text('خروج'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'هذا الجهاز في وضع العامل. الخروج يحتاج رمز صاحب الورشة.',
                key: ValueKey('worker-home'),
              ),
              const SizedBox(height: 12),
              if (wide)
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 4,
                  children: buttons,
                )
              else
                for (final b in buttons)
                  Padding(padding: const EdgeInsets.only(bottom: 12), child: b),
            ],
          ),
        ),
      ),
    );
  }

  Widget ownerHome(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final big = [
      _BigButton(
        key: const ValueKey('home-new-order'),
        icon: Icons.add_circle_outline,
        label: 'طلبية جديدة',
        onPressed: newOrder,
      ),
      _BigButton(
        key: const ValueKey('home-orders'),
        icon: Icons.assignment_outlined,
        label: 'طلبياتي',
        onPressed: () => open((s) => OrdersPage(storage: s)),
      ),
      _BigButton(
        key: const ValueKey('home-catalogue'),
        icon: Icons.account_tree_outlined,
        label: 'الكتالوج',
        onPressed: openCatalogue,
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset(
              'assets/brand/logo-1024.png',
              width: 28,
              height: 28,
              semanticLabel: 'شعار PVC DIAMOND',
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'PVC DIAMOND',
                textDirection: TextDirection.ltr,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: const [HelpButton(HelpTopic.home)],
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.storage case final s?)
                  FirstRunTour(db: s.repository.db, clock: widget.clock),
                if (widget.storage == null)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'معاينة المتصفح: لا حفظ ولا طلبيات. استعمل نسخة Windows أو الهاتف.',
                      style: TextStyle(color: Palette.warning),
                    ),
                  ),
                if (backupFailure != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: MaterialBanner(
                      key: const ValueKey('auto-backup-failed'),
                      backgroundColor: Palette.warningSoft,
                      leading: const Icon(
                        Icons.warning_amber_rounded,
                        color: Palette.warning,
                      ),
                      content: Text(
                        'لم تُنشأ النسخة الاحتياطية التلقائية: $backupFailure',
                      ),
                      actions: [
                        TextButton(
                          key: const ValueKey('auto-backup-settings'),
                          onPressed: () {
                            setState(() => backupFailure = null);
                            open((s) => SettingsPage(storage: s));
                          },
                          child: const Text('الإعدادات'),
                        ),
                        TextButton(
                          key: const ValueKey('auto-backup-dismiss'),
                          onPressed: () => setState(() => backupFailure = null),
                          child: const Text('حسناً'),
                        ),
                      ],
                    ),
                  ),
                if (wide)
                  Row(
                    children: [
                      for (final (i, b) in big.indexed) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Expanded(child: b),
                      ],
                    ],
                  )
                else
                  for (final b in big)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: b,
                    ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    _Link(
                      'home-customers',
                      Icons.people_outline,
                      'الزبائن',
                      () => open(
                        (s) => CustomersPage(
                          repo: OrderRepository(s.repository.db),
                        ),
                      ),
                    ),
                    _Link(
                      'home-appointments',
                      Icons.event_available_outlined,
                      'المواعيد',
                      () => open(
                        (s) => AppointmentsPage(
                          db: s.repository.db,
                          clock: widget.clock,
                        ),
                      ),
                    ),
                    _Link(
                      'home-measurements',
                      Icons.straighten,
                      'القياسات',
                      () => open((s) => MeasurementsPage(storage: s)),
                    ),
                    _Link(
                      'home-debts',
                      Icons.account_balance_wallet_outlined,
                      'الديون',
                      () => open((s) => DebtsPage(db: s.repository.db)),
                    ),
                    _Link(
                      'home-stock',
                      Icons.inventory_2_outlined,
                      'المخزن',
                      () => open((s) => StockPage(db: s.repository.db)),
                    ),
                    _Link(
                      'home-settings',
                      Icons.settings_outlined,
                      'الإعدادات',
                      () => open((s) => SettingsPage(storage: s)),
                    ),
                    _Link(
                      'home-designer',
                      Icons.draw_outlined,
                      'رسم بدون طلبية',
                      () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                DesignerPage(storage: widget.storage),
                          ),
                        );
                        await load();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'تنبيهات اليوم',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (alertError != null) Text(alertError!),
                if (alerts case final a?)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Alert(
                        'alert-appointments',
                        Icons.event_available_outlined,
                        'مواعيد اليوم',
                        a.appointmentsToday,
                        () => open(
                          (s) => AppointmentsPage(
                            db: s.repository.db,
                            clock: widget.clock,
                          ),
                        ),
                      ),
                      _Alert(
                        'alert-appointments-tomorrow',
                        Icons.event_outlined,
                        'مواعيد الغد',
                        a.appointmentsTomorrow,
                        () => open(
                          (s) => AppointmentsPage(
                            db: s.repository.db,
                            clock: widget.clock,
                          ),
                        ),
                      ),
                      _Alert(
                        'alert-cheques',
                        Icons.event_note_outlined,
                        'شيكات تستحق خلال 7 أيام',
                        a.chequesDue,
                        () => open((s) => ChequesPage(db: s.repository.db)),
                      ),
                      _Alert(
                        'alert-stock',
                        Icons.warning_amber_outlined,
                        'مواد تحت الحد الأدنى',
                        a.stockBelowMinimum,
                        () => open((s) => StockPage(db: s.repository.db)),
                      ),
                      _Alert(
                        'alert-cuts',
                        Icons.content_cut,
                        'خطط قص غير مؤكدة',
                        a.unconfirmedCutJobs,
                        () => open(
                          (s) => CutJobsPage(
                            production: s.production,
                            designs: s.repository,
                            unconfirmedOnly: true,
                          ),
                        ),
                      ),
                      if (hasDraft)
                        ActionChip(
                          key: const ValueKey('alert-draft'),
                          avatar: const Icon(Icons.edit_note, size: 18),
                          label: const Text('رسم غير محفوظ: افتحه'),
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    DesignerPage(storage: widget.storage),
                              ),
                            );
                            await load();
                          },
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    super.key,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 88,
    child: FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      icon: Icon(icon, size: 32),
      label: Text(label),
    ),
  );
}

class _Link extends StatelessWidget {
  const _Link(this.id, this.icon, this.label, this.onPressed);
  final String id;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: ValueKey(id),
    onPressed: onPressed,
    icon: Icon(icon, size: 20),
    label: Text(label),
  );
}

class _Alert extends StatelessWidget {
  const _Alert(this.id, this.icon, this.label, this.count, this.onPressed);
  final String id;
  final IconData icon;
  final String label;
  final int count;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => ActionChip(
    key: ValueKey(id),
    avatar: Icon(
      icon,
      size: 18,
      color: count > 0 ? Palette.warning : Palette.muted,
    ),
    backgroundColor: count > 0 ? Palette.warningSoft : null,
    label: Text('$label: $count'),
    onPressed: onPressed,
  );
}
