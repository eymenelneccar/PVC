import 'dart:convert';
import 'package:pvc_engine/pvc_engine.dart';
import 'database.dart';

class CatalogueRepository {
  CatalogueRepository(this.db);
  final AppDatabase db;
  Future<WorkshopCatalogue> load() async {
    final row = await db
        .customSelect('SELECT json FROM workshop_catalogue WHERE id = 1')
        .getSingleOrNull();
    if (row == null) {
      return WorkshopCatalogue(companies: [], systems: [], profiles: []);
    }
    return WorkshopCatalogue.fromJson(
      jsonDecode(row.read<String>('json')) as Map<String, Object?>,
    );
  }

  Future<void> save(WorkshopCatalogue catalogue) async {
    final text = jsonEncode(catalogue.toJson());
    WorkshopCatalogue.fromJson(jsonDecode(text) as Map<String, Object?>);
    await db.customStatement(
      'INSERT INTO workshop_catalogue(id,json) VALUES(1,?) ON CONFLICT(id) DO UPDATE SET json=excluded.json',
      [text],
    );
  }
}
