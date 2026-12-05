import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/features/catalogue/catalogue_page.dart';

void main() {
  testWidgets('version rows show their own profile and new version action', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = CatalogueRepository(db);
    final s = experimentalAtlantik750;
    final a = WorkshopCatalogue(
      companies: [CatalogueCompany(id: 'c', name: s.reference.companyName)],
      systems: [CatalogueSystem(companyId: 'c', definition: s)],
      profiles: [
        CatalogueProfile(
          id: 'p',
          systemId: s.reference.id,
          systemVersion: s.reference.version,
          code: 'F1',
          name: 'Original',
          role: ProfileRole.frame,
        ),
      ],
    );
    final b = a.createSystemVersion(
      s.reference.id,
      fromVersion: s.reference.version,
      newVersion: '2',
      profileIds: {'p': 'p2'},
    );
    await repo.save(b);
    tester.view.physicalSize = const Size(1400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: CataloguePage(repository: repo)));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.reference.companyName));
    await tester.pumpAndSettle();
    expect(find.text('F1 · Original'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
    await db.close();
  });
}
