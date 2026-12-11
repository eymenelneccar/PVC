import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/features/designer/calculation_panel.dart';
import 'package:pvc_engine/pvc_engine.dart';

const _p = Provenance(source: 'test', evidence: EvidenceLevel.assumption);

SystemFormula _f(FormulaTarget t, String id, String expression) =>
    SystemFormula(
      target: t,
      formula: SourcedFormula(
        id: id,
        expression: expression,
        resultUnit: FormulaUnit.mm,
        provenance: _p,
      ),
    );

GridWindowDesign _design() => GridWindowDesign(
  widthMm: 1200,
  heightMm: 1500,
  system: experimentalAtlantik750.reference,
  quantity: 1,
  columns: [
    GridColumn(
      widthMm: 1200,
      rows: [GridRow(heightMm: 1500, opening: OpeningMode.hingedLeft)],
    ),
  ],
);

WorkshopCatalogue _catalogue(List<SystemFormula> formulas) => WorkshopCatalogue(
  companies: [
    CatalogueCompany(
      id: 'co',
      name: experimentalAtlantik750.reference.companyName,
    ),
  ],
  systems: [
    CatalogueSystem(
      companyId: 'co',
      definition: experimentalAtlantik750,
      formulas: formulas,
    ),
  ],
  profiles: [],
);

Future<void> _pump(WidgetTester t, FormulaSet? formulas) async {
  t.view.physicalSize = const Size(1000, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CalculationPanel(
            design: _design(),
            system: experimentalAtlantik750,
            formulas: formulas,
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('CatalogueRepository.formulasFor', () {
    test('returns the version formulas, ignoring lab experiments', () async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = CatalogueRepository(db);
      await repo.save(
        _catalogue([
          _f(FormulaTarget.sashSpan, 's', 'span - deductStart - deductEnd'),
          _f(FormulaTarget.experiment, 'lab', 'W - H'),
        ]),
      );
      final set = await repo.formulasFor(experimentalAtlantik750.reference);
      expect(set!.formulas.map((f) => f.id), ['s']);
      await db.close();
    });

    test('null without formulas or without the version', () async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = CatalogueRepository(db);
      expect(await repo.formulasFor(experimentalAtlantik750.reference), isNull);
      await repo.save(_catalogue([]));
      expect(await repo.formulasFor(experimentalAtlantik750.reference), isNull);
      await db.close();
    });
  });

  testWidgets('equivalent formulas give the same cuts and show the trace', (
    t,
  ) async {
    final fixed = calculateGridWindow(_design(), experimentalAtlantik750);
    final set = fixedNumberEquivalentFormulas();
    final viaFormulas = calculateGridWindow(
      _design(),
      experimentalAtlantik750,
      formulas: set,
    );
    expect(
      viaFormulas.pieces.map((p) => p.cutLengthMm),
      fixed.pieces.map((p) => p.cutLengthMm),
    );
    await _pump(t, set);
    await t.tap(find.text('افتراضات ومواد غير محسوبة'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('formula-trace')), findsOneWidget);
  });

  testWidgets('a formula that rejects the design shows its Arabic message', (
    t,
  ) async {
    await _pump(
      t,
      FormulaSet([
        _f(
          FormulaTarget.sashSpan,
          'bad',
          'span - deductStart - deductEnd - span',
        ),
      ]),
    );
    expect(find.byKey(const ValueKey('calculation-error')), findsOneWidget);
    expect(find.textContaining('معادلة النظام رفضت التصميم'), findsOneWidget);
    expect(find.textContaining('bad'), findsWidgets);
  });

  testWidgets('without formulas there is no formula trace', (t) async {
    await _pump(t, null);
    await t.tap(find.text('افتراضات ومواد غير محسوبة'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('formula-trace')), findsNothing);
  });
}
