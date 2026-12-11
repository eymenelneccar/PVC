import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/features/catalogue/formula_editor_page.dart';
import 'package:pvc_engine/pvc_engine.dart';

Future<(AppDatabase, CatalogueRepository, CatalogueSystem)> _setup(
  WidgetTester t, {
  Size size = const Size(1000, 2400),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final db = AppDatabase(NativeDatabase.memory());
  final repo = CatalogueRepository(db);
  final s = CatalogueSystem(
    companyId: 'co',
    definition: experimentalAtlantik750,
    examples: atlantik750ReferenceExamples,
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
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: FormulaEditorPage(
          repository: repo,
          initial: c,
          versionKey: s.key,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return (db, repo, s);
}

FilledButton _saveButton(WidgetTester t) =>
    t.widget<FilledButton>(find.byKey(const ValueKey('save-formula')));

Future<void> _close(WidgetTester t, AppDatabase db) async {
  await t.pumpWidget(const SizedBox());
  await db.close();
}

void main() {
  testWidgets('a passing formula is checked live and saved', (t) async {
    final (db, repo, s) = await _setup(t);
    expect(find.byKey(const ValueKey('editor-target')), findsOneWidget);
    expect(find.text('مقاس الضلفة عبر المسافة'), findsWidgets);
    expect(find.textContaining('كل الأمثلة مطابقة'), findsOneWidget);
    expect(_saveButton(t).onPressed, isNotNull);

    await t.ensureVisible(find.byKey(const ValueKey('save-formula')));
    await t.tap(find.byKey(const ValueKey('save-formula')));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('title-input')),
      'PDF p.12 table',
    );
    await t.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await t.pumpAndSettle();

    final stored = (await repo.load()).system(s.id, s.version)!;
    expect(stored.formulas.single.target, FormulaTarget.sashSpan);
    expect(stored.formulas.single.formula.provenance.source, 'PDF p.12 table');
    expect(stored.verify().every((c) => c.passed), isTrue);
    expect(find.textContaining('هذه هي المعادلة المحفوظة'), findsOneWidget);
    expect(_saveButton(t).onPressed, isNull);
    await _close(t, db);
  });

  testWidgets('a failing formula cannot be saved and shows the miss', (
    t,
  ) async {
    final (db, repo, s) = await _setup(t);
    await t.enterText(
      find.byKey(const ValueKey('formula-expression')),
      'span - deductStart - deductEnd - 1mm',
    );
    await t.pump();
    expect(find.textContaining('لا تُحفظ المعادلة'), findsOneWidget);
    expect(find.byIcon(Icons.cancel), findsWidgets);
    expect(_saveButton(t).onPressed, isNull);
    expect((await repo.load()).system(s.id, s.version)!.formulas, isEmpty);
    await _close(t, db);
  });

  testWidgets('a syntax error shows the Arabic message', (t) async {
    final (db, _, _) = await _setup(t);
    await t.enterText(
      find.byKey(const ValueKey('formula-expression')),
      'span - nope',
    );
    await t.pump();
    final status = find.byKey(const ValueKey('formula-status'));
    expect(
      find.descendant(of: status, matching: find.byIcon(Icons.error_outline)),
      findsOneWidget,
    );
    expect(_saveButton(t).onPressed, isNull);
    await _close(t, db);
  });

  testWidgets('tapping a coloured piece selects its target', (t) async {
    final (db, _, _) = await _setup(t);
    await t.tap(find.byKey(const ValueKey('piece-sashGlass')));
    await t.pumpAndSettle();
    final target = t.widget<Text>(find.byKey(const ValueKey('editor-target')));
    expect(target.data, 'زجاج الضلفة');
    final field = t.widget<TextField>(
      find.byKey(const ValueKey('formula-expression')),
    );
    expect(field.controller!.text, contains('glassDeduction'));
    expect(find.byKey(const ValueKey('var-glassDeduction')), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('piece-cutLength')));
    await t.pumpAndSettle();
    expect(
      t.widget<Text>(find.byKey(const ValueKey('editor-target'))).data,
      'طول القص',
    );
    // No cut examples in the reference table: allowed, with a warning.
    expect(find.textContaining('لا توجد أمثلة'), findsOneWidget);
    await _close(t, db);
  });

  testWidgets('narrow phone screen has no overflow', (t) async {
    final (db, _, _) = await _setup(t, size: const Size(360, 2400));
    expect(t.takeException(), isNull);
    await _close(t, db);
  });
}
