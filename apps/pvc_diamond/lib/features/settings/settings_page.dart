import 'package:flutter/material.dart';

import '../../app/app_version.dart';

import '../../data/catalogue_repository.dart';
import '../../data/storage.dart';
import '../catalogue/catalogue_page.dart';
import '../finance/finance_pages.dart';
import '../library/saved_designs_page.dart';
import '../owner/owner_pin.dart';
import '../production/cut_jobs_page.dart';
import '../production/workshop_settings_page.dart';
import 'backup_card.dart';
import '../owner/worker_gate.dart';

/// «الإعدادات» from the home screen: the owner PIN and the entry points
/// that are not needed every day. Owner-only screens ask for the PIN
/// themselves.
class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.storage, super.key});
  final AppStorage storage;

  @override
  Widget build(BuildContext context) => NotForWorker.page(
    db: storage.repository.db,
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final db = storage.repository.db;
    Future<void> push(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          OwnerPinTile(db: db),
          const SizedBox(height: 12),
          WorkerModeTile(db: db),
          const SizedBox(height: 12),
          BackupCard(storage: storage),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  key: const ValueKey('settings-workshop'),
                  leading: const Icon(Icons.handyman_outlined),
                  title: const Text('إعدادات الورشة'),
                  subtitle: const Text(
                    'المنشار، تحويل وحدات الشراء، الزجاج، التسعير',
                  ),
                  onTap: () async {
                    final s = await storage.production.settings();
                    if (!context.mounted) return;
                    await push(
                      WorkshopSettingsPage(
                        settings: s,
                        repository: storage.production,
                      ),
                    );
                  },
                ),
                ListTile(
                  key: const ValueKey('settings-catalogue'),
                  leading: const Icon(Icons.account_tree_outlined),
                  title: const Text('الشركات والأنظمة والمعادلات'),
                  onTap: () => push(
                    CataloguePage(
                      repository: CatalogueRepository(db),
                      importFolder: storage.importFolder,
                    ),
                  ),
                ),
                ListTile(
                  key: const ValueKey('settings-cut-jobs'),
                  leading: const Icon(Icons.content_cut),
                  title: const Text('خطط القص'),
                  onTap: () => push(
                    CutJobsPage(
                      production: storage.production,
                      designs: storage.repository,
                    ),
                  ),
                ),
                ListTile(
                  key: const ValueKey('settings-cheques'),
                  leading: const Icon(Icons.event_note_outlined),
                  title: const Text('الشيكات'),
                  onTap: () => push(ChequesPage(db: db)),
                ),
                ListTile(
                  key: const ValueKey('settings-cashbox'),
                  leading: const Icon(Icons.point_of_sale_outlined),
                  title: const Text('الصندوق'),
                  onTap: () => push(CashboxPage(db: db)),
                ),
                ListTile(
                  key: const ValueKey('settings-library'),
                  leading: const Icon(Icons.folder_open_outlined),
                  title: const Text('التصاميم المحفوظة والنسخ الاحتياطية'),
                  onTap: () => push(SavedDesignsPage(storage: storage)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const AppVersionTile(),
        ],
      ),
    );
  }
}

/// «الإصدار 1.0.0 (بناء 1)», read from the bundled pubspec.
class AppVersionTile extends StatelessWidget {
  const AppVersionTile({super.key});

  @override
  Widget build(BuildContext context) => FutureBuilder<AppVersion>(
    future: AppVersion.load(DefaultAssetBundle.of(context)),
    builder: (context, snap) => ListTile(
      key: const ValueKey('settings-version'),
      leading: const Icon(Icons.info_outline),
      title: Text(
        snap.data?.label ?? (snap.hasError ? 'الإصدار غير معروف' : 'الإصدار …'),
      ),
      subtitle: const Text('PVC DIAMOND'),
    ),
  );
}
