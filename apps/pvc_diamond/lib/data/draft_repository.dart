import 'draft_validation.dart';
export 'draft_validation.dart';
import 'database.dart';
import 'production_repository.dart';

class DraftRepository {
  DraftRepository(this.db);
  final AppDatabase db;
  Future<Map<String, Object?>?> read() =>
      ProductionRepository(db).record('draft');
  Future<void> write(Map<String, Object?> value) async {
    validateDraft(value);
    await ProductionRepository(db).putRecord('draft', value);
  }

  Future<void> clear() =>
      db.customStatement("DELETE FROM workshop_records WHERE key='draft'");
}
