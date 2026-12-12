import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../appointments/appointments_page.dart';
import '../../app/app_version.dart';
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
import 'home_tiles.dart';
import '../owner/owner_pin.dart';
import '../owner/worker_gate.dart';
import '../../data/device_settings.dart';
import '../../data/worker_mode.dart';

/// The start screen: a desktop-style start page (menu bar, «ابدأ» and
/// «السابق» side panel, coloured tiles with today's counts) on wide screens,
/// the same tiles stacked on phones, and today's alerts. Worker mode keeps
/// its own four-button screen.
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
  List<OrderSummary> recent = const [];
  AppVersion? version;

  @override
  void initState() {
    super.initState();
    load();
    watchAutoBackup();
    AppVersion.load().then((v) {
      if (mounted) setState(() => version = v);
    }, onError: (_) {});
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
      final orders = await OrderRepository(db).orders();
      if (mounted) {
        setState(() {
          recent = orders.take(5).toList();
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

  Future<void> openDesigner() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DesignerPage(storage: widget.storage),
      ),
    );
    await load();
  }

  void openHelp() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => const HelpPage(HelpTopic.home)),
  );

  Future<void> about() async {
    final v = await AppVersion.load();
    if (!mounted) return;
    showAboutDialog(
      context: context,
      applicationName: 'PVC DIAMOND',
      applicationVersion: v.label,
      applicationIcon: Image.asset(
        'assets/brand/logo-1024.png',
        width: 48,
        height: 48,
      ),
      children: const [
        Text(
          'برنامج ورش الألمنيوم وPVC: القياس، الرسم، القص، المواد، الطلبيات '
          'والمال. يعمل دون إنترنت.',
        ),
      ],
    );
  }

  void soon(String title, String description, String plan) => showComingSoon(
    context,
    title: title,
    description: description,
    planCode: plan,
  );

  /// The start screen tiles (owner). Keys are the ones tests and the help
  /// tour already use.
  List<HomeTile> tiles() {
    final a = alerts;
    return [
      HomeTile(
        key: const ValueKey('home-new-order'),
        label: 'طلبية جديدة',
        icon: Icons.note_add_outlined,
        colour: TileColours.orange,
        span: 2,
        onTap: newOrder,
      ),
      HomeTile(
        key: const ValueKey('home-orders'),
        label: 'طلبياتي',
        icon: Icons.folder_open_outlined,
        colour: TileColours.orangeDark,
        onTap: () => open((s) => OrdersPage(storage: s)),
      ),
      HomeTile(
        key: const ValueKey('home-designer'),
        label: 'رسم جديد',
        icon: Icons.architecture,
        colour: TileColours.red,
        onTap: openDesigner,
      ),
      HomeTile(
        key: const ValueKey('home-catalogue'),
        label: 'الكتالوج والأنظمة',
        icon: Icons.account_tree_outlined,
        colour: TileColours.teal,
        span: 2,
        onTap: openCatalogue,
      ),
      HomeTile(
        key: const ValueKey('home-measurements'),
        label: 'القياسات',
        icon: Icons.straighten,
        colour: TileColours.purple,
        onTap: () => open((s) => MeasurementsPage(storage: s)),
      ),
      HomeTile(
        key: const ValueKey('home-appointments'),
        label: 'المواعيد',
        icon: Icons.event_available_outlined,
        colour: TileColours.purpleDark,
        badge: a?.appointmentsToday,
        onTap: () => open(
          (s) => AppointmentsPage(db: s.repository.db, clock: widget.clock),
        ),
      ),
      HomeTile(
        key: const ValueKey('home-customers'),
        label: 'الزبائن',
        icon: Icons.people_outline,
        colour: TileColours.tealLight,
        onTap: () =>
            open((s) => CustomersPage(repo: OrderRepository(s.repository.db))),
      ),
      HomeTile(
        key: const ValueKey('home-cuts'),
        label: 'خطط القص والمنشار',
        icon: Icons.content_cut,
        colour: TileColours.green,
        badge: a?.unconfirmedCutJobs,
        onTap: () => open(
          (s) => CutJobsPage(production: s.production, designs: s.repository),
        ),
      ),
      HomeTile(
        key: const ValueKey('home-stock'),
        label: 'المخزن',
        icon: Icons.inventory_2_outlined,
        colour: TileColours.greenDark,
        badge: a?.stockBelowMinimum,
        onTap: () => open((s) => StockPage(db: s.repository.db)),
      ),
      HomeTile(
        key: const ValueKey('home-settings'),
        label: 'الإعدادات والنسخ الاحتياطي',
        icon: Icons.settings_outlined,
        colour: TileColours.slate,
        onTap: () => open((s) => SettingsPage(storage: s)),
      ),
      HomeTile(
        key: const ValueKey('home-debts'),
        label: 'الديون والشيكات',
        icon: Icons.account_balance_wallet_outlined,
        colour: TileColours.blue,
        span: 2,
        badge: a?.chequesDue,
        onTap: () => open((s) => DebtsPage(db: s.repository.db)),
      ),
      HomeTile(
        key: const ValueKey('home-help'),
        label: 'المساعدة',
        icon: Icons.help_outline,
        colour: TileColours.blue,
        onTap: openHelp,
      ),
      HomeTile(
        key: const ValueKey('home-about'),
        label: 'عن البرنامج',
        icon: Icons.info_outline,
        colour: TileColours.orangeDark,
        onTap: about,
      ),
      HomeTile(
        key: const ValueKey('home-updates'),
        label: 'التحديثات',
        icon: Icons.system_update_alt,
        colour: TileColours.green,
        comingSoon: true,
        onTap: () => soon(
          'التحديثات',
          'يعرض الإصدار الجديد ويثبّته تلقائياً بتوقيع موثوق.',
          'W4.11',
        ),
      ),
      HomeTile(
        key: const ValueKey('home-news'),
        label: 'الأخبار والنشرة',
        icon: Icons.campaign_outlined,
        colour: TileColours.purple,
        comingSoon: true,
        onTap: () => soon(
          'الأخبار والنشرة',
          'ما الجديد في البرنامج، وأنظمة وأسعار جديدة في المكتبة.',
          'W6.12',
        ),
      ),
      HomeTile(
        key: const ValueKey('home-remote-support'),
        label: 'الدعم عن بعد',
        icon: Icons.support_agent,
        colour: TileColours.blue,
        comingSoon: true,
        onTap: () => soon(
          'الدعم عن بعد',
          'تطلب المساعدة من داخل البرنامج، ويرى فريق الدعم ما تسمح به فقط.',
          'W6.13',
        ),
      ),
      HomeTile(
        key: const ValueKey('home-structural'),
        label: 'الحساب الإنشائي الأولي',
        icon: Icons.square_foot,
        colour: TileColours.tealLight,
        comingSoon: true,
        onTap: () => soon(
          'الحساب الإنشائي الأولي',
          'فحص أولي لحمل الرياح وسماكة الزجاج والحديد المطلوب حسب المقاس '
              'والارتفاع، من قيم موثّقة.',
          'W8.7',
        ),
      ),
    ];
  }

  /// «ابدأ» and «السابق» (recent orders), like a desktop start page.
  Widget startPanel() {
    Widget link(String key, IconData icon, String label, VoidCallback onTap) =>
        ListTile(
          key: ValueKey(key),
          dense: true,
          visualDensity: VisualDensity.compact,
          leading: Icon(icon, size: 20),
          title: Text(label),
          onTap: onTap,
        );
    Widget heading(String text) => Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w300),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        heading('ابدأ'),
        link(
          'start-new-order',
          Icons.note_add_outlined,
          'طلبية جديدة…',
          newOrder,
        ),
        link(
          'start-orders',
          Icons.folder_open_outlined,
          'فتح طلبية…',
          () => open((s) => OrdersPage(storage: s)),
        ),
        link('start-designer', Icons.architecture, 'رسم جديد…', openDesigner),
        link(
          'start-measurement',
          Icons.straighten,
          'ورقة قياس…',
          () => open((s) => MeasurementsPage(storage: s)),
        ),
        heading('السابق'),
        if (recent.isEmpty)
          const Padding(
            padding: EdgeInsetsDirectional.fromSTEB(16, 4, 16, 4),
            child: Text(
              'لا طلبيات بعد.',
              style: TextStyle(color: Palette.muted),
            ),
          ),
        for (final o in recent)
          ListTile(
            key: ValueKey('recent-order-${o.id}'),
            dense: true,
            visualDensity: VisualDensity.compact,
            title: Text(
              'طلبية: ${o.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              o.customerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => open((s) => OrderPage(storage: s, orderId: o.id)),
          ),
      ],
    );
  }

  /// The menu bar of wide screens: the same screens grouped by area.
  PreferredSizeWidget menuBar() {
    Widget menu(String label, List<(String, VoidCallback)> items) =>
        PopupMenuButton<VoidCallback>(
          tooltip: label,
          onSelected: (f) => f(),
          itemBuilder: (_) => [
            for (final (text, f) in items)
              PopupMenuItem(value: f, child: Text(text)),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        );
    return PreferredSize(
      preferredSize: const Size.fromHeight(40),
      child: Container(
        key: const ValueKey('home-menu-bar'),
        alignment: AlignmentDirectional.centerStart,
        color: Palette.surface,
        child: Row(
          children: [
            menu('إدارة المشاريع', [
              ('طلبية جديدة', newOrder),
              ('الطلبيات', () => open((s) => OrdersPage(storage: s))),
              (
                'الزبائن',
                () => open(
                  (s) => CustomersPage(repo: OrderRepository(s.repository.db)),
                ),
              ),
              (
                'المواعيد',
                () => open(
                  (s) => AppointmentsPage(
                    db: s.repository.db,
                    clock: widget.clock,
                  ),
                ),
              ),
            ]),
            menu('القياس والرسم', [
              ('ورقة قياس', () => open((s) => MeasurementsPage(storage: s))),
              ('رسم جديد', openDesigner),
            ]),
            menu('قاعدة الأنظمة', [('الكتالوج والأنظمة', openCatalogue)]),
            menu('الإنتاج', [
              (
                'خطط القص والمنشار',
                () => open(
                  (s) => CutJobsPage(
                    production: s.production,
                    designs: s.repository,
                  ),
                ),
              ),
              ('المخزن', () => open((s) => StockPage(db: s.repository.db))),
            ]),
            menu('المال', [
              ('الديون', () => open((s) => DebtsPage(db: s.repository.db))),
              ('الشيكات', () => open((s) => ChequesPage(db: s.repository.db))),
            ]),
            menu('الإعدادات', [
              (
                'الإعدادات والنسخ الاحتياطي',
                () => open((s) => SettingsPage(storage: s)),
              ),
            ]),
            menu('الخدمة', [('المساعدة', openHelp), ('عن البرنامج', about)]),
          ],
        ),
      ),
    );
  }

  Widget ownerHome(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1000;
    final main = ListView(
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
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 20),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            children: [
              Text(
                'PVC DIAMOND',
                key: const ValueKey('home-title'),
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: desktop ? 52 : 34,
                  fontWeight: FontWeight.w300,
                  color: Palette.ink,
                ),
              ),
              if (version case final v?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    v.label,
                    style: const TextStyle(color: Palette.muted),
                  ),
                ),
            ],
          ),
        ),
        Text('تنبيهات اليوم', style: Theme.of(context).textTheme.titleMedium),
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
                  onPressed: openDesigner,
                ),
            ],
          ),
        const SizedBox(height: 16),
        TileGrid(tiles: tiles()),
        if (!desktop) ...[const SizedBox(height: 8), Card(child: startPanel())],
      ],
    );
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
        bottom: desktop ? menuBar() : null,
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: desktop
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    key: const ValueKey('home-start-panel'),
                    width: 260,
                    child: Material(
                      color: const Color(0xffe9ecea),
                      child: SingleChildScrollView(
                        primary: false,
                        child: startPanel(),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1240),
                        child: main,
                      ),
                    ),
                  ),
                ],
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: main,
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
