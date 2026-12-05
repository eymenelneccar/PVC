import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/features/catalogue/version_checks_page.dart';
import 'package:pvc_diamond/features/catalogue/expression_sandbox.dart';

void main() {
  testWidgets(
    'verification displays failed expected/actual and approval reasons',
    (t) async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = CatalogueRepository(db);
      const provenance = Provenance(
        source: 'test',
        evidence: EvidenceLevel.assumption,
      );
      final s = CatalogueSystem(
        companyId: 'co',
        definition: experimentalAtlantik750,
        examples: [
          GoldenExample(
            id: 'example',
            target: FormulaTarget.sashSpan,
            expectedMm: 533,
            spanMm: 600,
            start: BoundaryKind.frame,
            end: BoundaryKind.frame,
            provenance: provenance,
          ),
        ],
      );
      final c = WorkshopCatalogue(
        companies: [
          CatalogueCompany(id: 'co', name: s.definition.reference.companyName),
        ],
        systems: [s],
        profiles: [],
      );
      await repo.save(c);
      await t.pumpWidget(
        MaterialApp(
          home: VersionChecksPage(
            repository: repo,
            initial: c,
            versionKey: s.key,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('533'), findsWidgets);
      expect(find.textContaining('532'), findsWidgets);
      final approve = t.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'اعتماد الإصدار'),
      );
      expect(approve.onPressed, isNull);
      expect(find.byKey(const ValueKey('approval-blockers')), findsOneWidget);
      expect(find.byKey(const ValueKey('title-input')), findsNothing);
      expect(find.textContaining('غير موثّقة'), findsWidgets);
      await t.pumpWidget(const SizedBox());
      await db.close();
    },
  );
  testWidgets('sandbox saves target-compiled formula with assumption source', (
    t,
  ) async {
    SystemFormula? saved;
    t.view.physicalSize = const Size(1200, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: ExpressionSandbox(
          onSave: (f) async {
            saved = f;
          },
        ),
      ),
    );
    await t.tap(find.text('حفظ في الإصدار'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('title-input')),
      'formula.test',
    );
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('title-input')),
      'Workshop reference',
    );
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await t.pumpAndSettle();
    expect(saved!.id, 'formula.test');
    expect(saved!.formula.provenance.evidence, EvidenceLevel.assumption);
    expect(saved!.formula.provenance.source, 'Workshop reference');
  });
}
