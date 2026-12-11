import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show QueryExecutor;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/catalogue_import.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/csv.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/device_settings.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/stock_repository.dart';
import 'package:pvc_diamond/features/catalogue/catalogue_import_page.dart';
import 'package:pvc_diamond/features/catalogue/catalogue_page.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'finance_ui_test.dart' show app;
import 'orders_ui_test.dart' show k, tapK;
import 'windows_findings_ui_test.dart' show phone, settle;

const _p = Provenance(source: 'كتالوج', evidence: EvidenceLevel.assumption);

/// TEST-ONLY: company «Atlantik», system «Atlantik 750» with one authored
/// formula, and one profile AT-02.
WorkshopCatalogue seedCatalogue() {
  final j = systemDefinitionToJson(experimentalAtlantik750);
  final ref = j['reference'] as Map<String, Object?>;
  ref['id'] = 'at750';
  ref['systemName'] = 'Atlantik 750';
  ref['companyName'] = 'Atlantik';
  return WorkshopCatalogue(
    companies: [CatalogueCompany(id: 'atl', name: 'Atlantik')],
    systems: [
      CatalogueSystem(
        companyId: 'atl',
        definition: systemDefinitionFromJson(j),
        formulas: [
          SystemFormula(
            target: FormulaTarget.sashSpan,
            formula: SourcedFormula(
              id: 'f1',
              expression: 'span-deductStart-deductEnd',
              resultUnit: FormulaUnit.mm,
              provenance: _p,
            ),
          ),
        ],
      ),
    ],
    profiles: [
      CatalogueProfile(
        id: 'p2',
        systemId: 'at750',
        code: 'AT-02',
        name: 'ضلفة قديمة',
        role: ProfileRole.sash,
        wallThicknessMicrometres: 2800,
      ),
    ],
  );
}

Future<AppDatabase> seededDb([QueryExecutor? executor]) async {
  final db = AppDatabase(executor ?? NativeDatabase.memory());
  await CatalogueRepository(db).save(seedCatalogue());
  await ProductionRepository(
    db,
  ).importLegacySettings(legacyFile: File('/nonexistent/pvc-settings.json'));
  return db;
}

final day = DateTime(2026, 12, 11, 9);

String profilesCsv() => writeCsv([
  [...profileHeaders, 'خصم اللحام'],
  // 2: new profile, price with thousands separators, Arabic text
  [
    'Atlantik',
    'Atlantik 750',
    'حلق',
    'AT-01',
    'حلق 70، أبيض',
    '6,500',
    'عمود',
    '1,250,000',
    'ليرة',
    'أبيض',
    '3',
  ],
  // 3: same code as an existing profile → update
  [
    'Atlantik',
    'Atlantik 750',
    'ضلفة',
    'AT-02',
    'ضلفة "Z"',
    '6000',
    '',
    '14.75',
    'دولار',
    '',
    '',
  ],
  // 4: unknown company
  ['Deceuninck', 'X', 'حلق', 'D-1', 'حلق', '6500', '', '', '', '', ''],
  // 5: unknown role
  ['Atlantik', 'Atlantik 750', 'زجاج', 'AT-09', 'زجاج', '', '', '', '', '', ''],
  // 6: repeated code in the file
  [
    'Atlantik',
    'Atlantik 750',
    'حلق',
    'AT-01',
    'مكرر',
    '6500',
    '',
    '',
    '',
    '',
    '',
  ],
  // 7: a formula cell
  [
    'Atlantik',
    'Atlantik 750',
    'قاطع',
    'AT-03',
    'قاطع',
    '=6000+500',
    '',
    '',
    '',
    '',
    '',
  ],
  // 8: the template's example row left in
  [
    'Atlantik',
    'Atlantik 750',
    'عتبة',
    'AT-04',
    exampleMarker,
    '6500',
    '',
    '',
    '',
    '',
    '',
  ],
  // 9: price without currency
  [
    'Atlantik',
    'Atlantik 750',
    'كشاف',
    'AT-05',
    'كشاف',
    '6500',
    '',
    '9000',
    '',
    '',
    '',
  ],
]);

String materialsCsv() => writeCsv([
  materialHeaders,
  ['ACC-H1', 'مفصلة', 'قطعة', 'علبة', '100', '12.50', 'دولار', '200'],
  ['STEEL-1', 'حديد تقوية', 'م', 'قضيب', '6', '', '', '30.5'],
  ['F', 'أبيض بالمتر', 'قطعة', '', '', '', '', ''],
]);

void main() {
  group('CSV', () {
    test('quotes, commas and line breaks inside quotes, BOM, Arabic', () {
      final rows = parseCsv(
        '﻿الاسم,السعر\r\n"حلق، ""أبيض""",1500\r\n"سطر\nثانٍ",\r\n',
      );
      expect(rows.map((r) => r.cells), [
        ['الاسم', 'السعر'],
        ['حلق، "أبيض"', '1500'],
        ['سطر\nثانٍ', ''],
      ]);
      expect(rows.map((r) => r.line), [1, 2, 3]);
      final quoted = parseCsv('a,"x,y",b\nc,d,e');
      expect(quoted.first.cells, ['a', 'x,y', 'b']);
      expect(quoted.last.line, 2);
    });

    test('semicolon files (Excel with an Arabic list separator)', () {
      final rows = parseCsv('الكود;الاسم\nA;"1,5;x"\n');
      expect(rows.last.cells, ['A', '1,5;x']);
    });

    test('an unclosed quote is refused with its line', () {
      expect(
        () => parseCsv('a,b\n1,"open\n2,3\n'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('السطر 2'),
          ),
        ),
      );
    });

    test('writeCsv round-trips and starts with a BOM', () {
      final rows = [
        ['أ', 'b,c', 'd"e'],
        ['', ' x ', 'سطر\nآخر'],
      ];
      final text = writeCsv(rows);
      expect(text.startsWith('﻿'), isTrue);
      expect(parseCsv(text).map((r) => r.cells), rows);
    });

    test('numbers: Arabic digits and thousands separators', () {
      expect(normalizeNumber('١٬٥٠٠٬٠٠٠'), '1500000');
      expect(normalizeNumber('1,250,000'), '1250000');
      expect(normalizeNumber('12٫50'), '12.50');
    });
  });

  group('templates', () {
    test('Arabic headers and one example row that is never imported', () {
      for (final kind in ImportKind.values) {
        final rows = parseCsv(templateCsv(kind));
        expect(
          rows.first.cells,
          kind == ImportKind.profiles ? profileHeaders : materialHeaders,
        );
        expect(rows, hasLength(2));
        expect(rows.last.cells, contains(exampleMarker));
      }
    });

    test('importing an untouched template refuses the example', () async {
      final db = await seededDb();
      final plan = await CatalogueImporter(
        db,
        clock: () => day,
      ).preview(templateCsv(ImportKind.materials), 'قالب.csv');
      expect(plan.adds, isEmpty);
      expect(plan.refused.single.line, 2);
      expect(plan.refused.single.reason, contains('سطر المثال'));
      expect(plan.canImport, isFalse);
      await db.close();
    });
  });

  group('profiles', () {
    test(
      'preview counts, reasons with line numbers, ignored columns',
      () async {
        final db = await seededDb();
        final plan = await CatalogueImporter(
          db,
          clock: () => day,
        ).preview(profilesCsv(), 'أسعار.csv');
        expect(plan.error, isNull);
        expect(plan.kind, ImportKind.profiles);
        expect(plan.adds.map((r) => (r.line, r.code)), [(2, 'AT-01')]);
        expect(plan.updates.map((r) => (r.line, r.code)), [(3, 'AT-02')]);
        final reasons = {for (final r in plan.refused) r.line: r.reason};
        expect(reasons.keys, [4, 5, 6, 7, 8, 9]);
        expect(reasons[4], contains('الشركة «Deceuninck» غير موجودة'));
        expect(reasons[5], contains('الوظيفة «زجاج» غير معروفة'));
        expect(reasons[6], contains('مكرر في الملف (السطر 2)'));
        expect(reasons[7], contains('معادلة'));
        expect(reasons[8], contains('سطر المثال'));
        expect(reasons[9], contains('اكتب العملة'));
        expect(plan.ignoredColumns.single.header, 'خصم اللحام');
        expect(plan.ignoredColumns.single.reason, contains('محرر المعادلات'));
        await db.close();
      },
    );

    test('cancel writes nothing', () async {
      final db = await seededDb();
      Future<String> snapshot() async => jsonEncode({
        'catalogue': (await CatalogueRepository(db).load()).toJson(),
        'production': await ProductionRepository(db).exportState(),
        'stock': await StockRepository(db).exportRows(),
      });
      final before = await snapshot();
      final importer = CatalogueImporter(db, clock: () => day);
      final plan = await importer.preview(profilesCsv(), 'أسعار.csv');
      expect(plan.canImport, isTrue);
      // The owner presses «إلغاء»: apply is never called.
      expect(await snapshot(), before);
      await db.close();
    });

    test('import writes profiles, conversions with source, prices; never '
        'formulas', () async {
      final db = await seededDb();
      final systemsBefore = jsonEncode(
        (await CatalogueRepository(db).load()).toJson()['systems'],
      );
      final importer = CatalogueImporter(db, clock: () => day);
      await importer.apply(await importer.preview(profilesCsv(), 'أسعار.csv'));

      final c = await CatalogueRepository(db).load();
      expect(
        jsonEncode(c.toJson()['systems']),
        systemsBefore,
        reason: 'formulas, examples and rules untouched',
      );
      expect(c.systems.single.formulas.single.formula.id, 'f1');
      final at01 = c.profiles.singleWhere((x) => x.code == 'AT-01');
      expect(at01.name, 'حلق 70، أبيض');
      expect(at01.role, ProfileRole.frame);
      expect(at01.stockLengthMm, 6500);
      final at02 = c.profiles.singleWhere((x) => x.code == 'AT-02');
      expect(at02.id, 'p2', reason: 'updated in place');
      expect(at02.name, 'ضلفة "Z"');
      expect(at02.wallThicknessMicrometres, 2800, reason: 'kept');
      expect(at02.stockLengthMm, 6000);
      expect(c.profiles, hasLength(2), reason: 'refused rows not written');

      final s = await ProductionRepository(db).settings();
      final conv = s.conversions['AT-01']!;
      expect(conv.purchaseUnitAr, 'عمود');
      expect(conv.usageUnit, UsageUnit.metre);
      expect(conv.usagePerPurchase, Rational(BigInt.from(13), BigInt.two));
      expect(conv.provenance.source, 'استيراد Excel: أسعار.csv — 2026-12-11');
      expect(s.conversions['AT-02']!.purchaseUnitAr, 'عمود', reason: 'default');

      final prices = await PriceList.load(db);
      final p1 = prices.items.singleWhere((i) => i.code == 'AT-01');
      expect(p1.price, const Money(Currency.syp, 1250000));
      expect(p1.colour, 'أبيض');
      expect(p1.sourceFile, 'أسعار.csv');
      expect(p1.importedOn, '2026-12-11');
      expect(
        prices.items.singleWhere((i) => i.code == 'AT-02').price,
        const Money(Currency.usd, 1475),
      );
      await db.close();
    });

    test(
      'nothing is written when the data changed after the preview',
      () async {
        final db = await seededDb();
        final importer = CatalogueImporter(db, clock: () => day);
        final plan = await importer.preview(profilesCsv(), 'أسعار.csv');
        // Someone deletes the company's profile AT-02 in the meantime.
        final c = await CatalogueRepository(db).load();
        await CatalogueRepository(db).save(
          WorkshopCatalogue(
            companies: c.companies,
            systems: c.systems,
            profiles: const [],
          ),
        );
        await expectLater(
          importer.apply(plan),
          throwsA(isA<FormatException>()),
        );
        expect((await CatalogueRepository(db).load()).profiles, isEmpty);
        expect((await PriceList.load(db)).items, isEmpty);
        await db.close();
      },
    );
  });

  group('materials', () {
    test(
      'units, purchase conversion, minimum stock; unit clash refused',
      () async {
        final db = await seededDb();
        // F already moves in metres in the stock ledger.
        final stock = StockRepository(db);
        await ProductionRepository(
          db,
        ).saveSettings((await ProductionRepository(db).settings()));
        await stock.setMinimum(StockKey('F'), UsageUnit.metre, 1000);
        await stock.append([
          StockMovement(
            id: 'x-1',
            kind: StockMovementKind.receipt,
            key: StockKey('F'),
            unit: UsageUnit.metre,
            quantity: 6500,
            reference: 'test',
          ),
        ], day);
        final importer = CatalogueImporter(db, clock: () => day);
        final plan = await importer.preview(materialsCsv(), 'مواد.csv');
        expect(plan.kind, ImportKind.materials);
        expect(plan.adds.map((r) => r.code), ['ACC-H1', 'STEEL-1']);
        expect(plan.refused.single.line, 4);
        expect(plan.refused.single.reason, contains('حركات في المخزن'));
        await importer.apply(plan);

        final s = await ProductionRepository(db).settings();
        expect(
          s.conversions['ACC-H1']!.usagePerPurchase,
          Rational.fromInt(100),
        );
        expect(s.conversions['ACC-H1']!.usageUnit, UsageUnit.piece);
        expect(s.conversions['STEEL-1']!.usageUnit, UsageUnit.metre);
        final rows = await stock.exportRows();
        expect(
          (rows['minimums'] as List).map(
            (m) => ((m as Map)['materialCode'], m['minimum']),
          ),
          containsAll([('ACC-H1', 200), ('STEEL-1', 30500)]),
        );
        final prices = await PriceList.load(db);
        expect(
          prices.items.singleWhere((i) => i.code == 'ACC-H1').price,
          const Money(Currency.usd, 1250),
        );
        expect(
          prices.items.singleWhere((i) => i.code == 'STEEL-1').price,
          isNull,
        );
        await db.close();
      },
    );

    test('a file that is neither template is refused as a whole', () async {
      final db = await seededDb();
      final plan = await CatalogueImporter(
        db,
        clock: () => day,
      ).preview('name,price\nx,1\n', 'other.csv');
      expect(plan.error, contains('ليس عناوين'));
      expect(plan.canImport, isFalse);
      await db.close();
    });
  });

  group('storage', () {
    test('a FILE database from the previous code: import, reopen, backup '
        '9, older backups keep the price list', () async {
      final dir = await Directory.systemTemp.createTemp('pvc_import');
      final file = File(p.join(dir.path, 'db.sqlite'));
      // Made like the previous release: catalogue, settings, no price list.
      var db = await seededDb(NativeDatabase(file));
      final backups = Directory(p.join(dir.path, 'backups'));
      final old = await BackupService(DesignRepository(db), backups).create();
      expect((await PriceList.load(db)).items, isEmpty);
      final importer = CatalogueImporter(db, clock: () => day);
      await importer.apply(await importer.preview(materialsCsv(), 'مواد.csv'));
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      expect((await PriceList.load(db)).items, hasLength(3));
      final service = BackupService(DesignRepository(db), backups);
      final fresh = await service.create();
      final doc = jsonDecode(await File(fresh.path).readAsString()) as Map;
      expect(doc['version'], backupFormatVersion);
      expect(
        ((doc['production'] as Map)['records'] as List).map(
          (r) => (r as Map)['key'],
        ),
        contains('price_list'),
      );

      // Restoring the version 9 file restores the prices …
      await ProductionRepository(
        db,
      ).putRecord('price_list', {'version': 1, 'items': []});
      await service.restore(fresh.path);
      expect((await PriceList.load(db)).items, hasLength(3));

      // … and an older (version 8) file keeps the prices already here.
      final v8 =
          jsonDecode(await File(old.path).readAsString())
              as Map<String, Object?>;
      v8['version'] = 8;
      (v8['stock']! as Map).remove('cancellations'); // added in 12
      final v8File = File(p.join(dir.path, 'v8.json'));
      await v8File.writeAsString(jsonEncode(v8));
      await service.restore(v8File.path);
      expect((await PriceList.load(db)).items, hasLength(3));

      // A broken price list in a backup is refused before anything changes.
      (((doc['production'] as Map)['records'] as List).singleWhere(
            (r) => (r as Map)['key'] == 'price_list',
          )
          as Map)['value'] = {
        'version': 1,
        'items': [
          {'kind': 'x'},
        ],
      };
      final bad = File(p.join(dir.path, 'bad.json'));
      await bad.writeAsString(jsonEncode(doc));
      await expectLater(service.restore(bad.path), throwsFormatException);
      expect((await PriceList.load(db)).items, hasLength(3));
      await db.close();
      await dir.delete(recursive: true);
    });
  });

  group('screen', () {
    testWidgets('owner PIN, templates, preview, cancel, import at 390 px', (
      t,
    ) async {
      phone(t);
      final dir = (await t.runAsync(
        () => Directory.systemTemp.createTemp('pvc_import_ui'),
      ))!;
      final folder = Directory(p.join(dir.path, 'import'));
      final db = (await t.runAsync(seededDb))!;
      await t.runAsync(() => OwnerLock.of(db).setPin('4829'));
      OwnerLock.of(db).lock();
      final opened = <String>[];
      await t.pumpWidget(
        app(
          CataloguePage(
            repository: CatalogueRepository(db),
            importFolder: folder,
          ),
        ),
      );
      await settle(t);
      await tapK(t, 'catalogue-import');
      await settle(t);
      expect(k('owner-pin'), findsOneWidget, reason: 'owner only');
      await t.enterText(k('owner-pin'), '4829');
      await tapK(t, 'owner-pin-ok');
      await settle(t);
      expect(find.byType(CatalogueImportPage), findsOneWidget);
      expect(k('import-empty'), findsOneWidget);
      expect(t.takeException(), isNull);

      // Replace the share/open hooks: push the page again with fakes.
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        app(
          CatalogueImportPage(
            db: db,
            folder: folder,
            clock: () => day,
            openFolder: (f) async => opened.add(f.path),
            shareTemplates: (files, f) async => opened.add('share'),
          ),
        ),
      );
      await settle(t);
      await tapK(t, 'import-templates');
      await settle(t);
      expect(opened, ['share']);
      expect(
        File(p.join(folder.path, 'قالب-القطاعات.csv')).existsSync(),
        isTrue,
      );
      expect(k('import-file-قالب-المواد.csv'), findsOneWidget);

      await t.runAsync(
        () =>
            File(p.join(folder.path, 'مواد.csv')).writeAsString(materialsCsv()),
      );
      await tapK(t, 'import-refresh');
      await settle(t);
      await tapK(t, 'import-file-مواد.csv');
      await settle(t);
      expect(find.text('سيُضاف: 3'), findsOneWidget);
      expect(find.text('مرفوض: 0'), findsOneWidget);
      expect(t.takeException(), isNull, reason: 'no overflow at 390 px');

      await tapK(t, 'import-cancel');
      await settle(t);
      expect(find.text('أُلغي الاستيراد. لم يتغيّر شيء.'), findsOneWidget);
      expect((await t.runAsync(() => PriceList.load(db)))!.items, isEmpty);

      await tapK(t, 'import-file-مواد.csv');
      await settle(t);
      await tapK(t, 'import-confirm');
      await settle(t);
      expect(find.textContaining('تم الاستيراد من مواد.csv'), findsOneWidget);
      expect((await t.runAsync(() => PriceList.load(db)))!.items, hasLength(3));

      t.view.physicalSize = const Size(1280, 800);
      await t.pump();
      expect(t.takeException(), isNull, reason: 'desktop width');

      await t.pumpWidget(app(PriceListPage(db: db)));
      await settle(t);
      expect(
        find.textContaining('المصدر: مواد.csv — 2026-12-11'),
        findsWidgets,
      );

      await t.pumpWidget(const SizedBox());
      await t.runAsync(() async {
        await db.close();
        await dir.delete(recursive: true);
      });
    });

    testWidgets('price list empty state says what to do', (t) async {
      phone(t);
      final db = AppDatabase(NativeDatabase.memory());
      await t.pumpWidget(app(PriceListPage(db: db)));
      await settle(t);
      expect(k('prices-empty'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    });
  });
}
