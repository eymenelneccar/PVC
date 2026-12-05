import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_engine/pvc_engine.dart';

void main() {
  test(
    'catalogue persists and schema v1 upgrades without losing designs',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = CatalogueRepository(db);
      expect((await repo.load()).companies, isEmpty);
      final c = WorkshopCatalogue(
        companies: [CatalogueCompany(id: 'c', name: 'Company')],
        systems: [],
        profiles: [],
      );
      await repo.save(c);
      expect(jsonEncode((await repo.load()).toJson()), jsonEncode(c.toJson()));
      await db.customStatement('DROP TABLE workshop_catalogue');
      await db.customStatement('PRAGMA user_version = 1');
      await db.customStatement(
        "INSERT INTO saved_designs(title,snapshot_json,contract_version,system_id,system_version,width_mm,height_mm,quantity,has_result,created_at,updated_at) VALUES('kept','{}',1,'s','1',600,600,1,0,0,0)",
      );
      await db.migration.onUpgrade(db.createMigrator(), 1, 2);
      expect((await repo.load()).companies, isEmpty);
      expect(
        (await db.customSelect('SELECT title FROM saved_designs').getSingle())
            .read<String>('title'),
        'kept',
      );
      await db.close();
    },
  );
}
