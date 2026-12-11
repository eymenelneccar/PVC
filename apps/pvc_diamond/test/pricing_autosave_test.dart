import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/quote_repository.dart';
import 'package:pvc_diamond/data/pricing_models.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/draft_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/data/catalogue_repository.dart';
import 'package:pvc_diamond/data/template_repository.dart';
import 'package:pvc_diamond/documents/quote_pdf.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/features/pricing/pricing_settings_page.dart';
import 'package:pvc_diamond/features/pricing/quote_page.dart';
import 'package:pvc_diamond/main.dart';
import 'package:pvc_diamond/features/designer/designer_page.dart';
import 'package:pvc_diamond/features/designer/templates_page.dart';
import 'windows_findings_ui_test.dart' show phone, settle, catalogue;
import 'c4_c15_c13_test.dart' show templateOf;
import 'pdf_text.dart';

DesignSnapshot design() => DesignSnapshot.calculate(
  GridWindowDesign.single(
    WindowDesign(
      widthMm: 1000,
      heightMm: 1500,
      quantity: 1,
      opening: OpeningMode.hingedRight,
      system: experimentalAtlantik750.reference,
    ),
  ),
  experimentalAtlantik750,
);
Fields fixture() => {
  ...pricingDefaults(),
  'currency': 'usd',
  'priceCurrency': 'syp',
  'costCurrency': 'usd',
  'method': 'fixed',
  'fixedPrice': '2500',
  'cost': '100',
  'workshop': 'ورشة الاختبار',
  'address': 'عنوان تجريبي',
  'phone': '0123',
  'customer': 'زبون اختبار',
  'number': 'QT-12',
  'rate': '2.500',
  'validDays': '14',
  'discountType': 'percent',
  'discountValue': '10',
  'taxEnabled': 'true',
  'tax': '5',
  'roundStep': '10',
};
QuoteInput input([Fields? f]) => QuoteInput(
  fields: f ?? fixture(),
  design: design(),
  title: 'شباك اختبار',
  extras: [
    {'description': 'نقل', 'quantity': '1', 'price': '250', 'cost': '10'},
  ],
);
Finder k(String value) => find.byKey(ValueKey(value));
Future<void> tap(WidgetTester t, Finder f) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
  if (f.evaluate().isEmpty) {
    final scroll = t.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(0);
    await t.pumpAndSettle();
    if (f.evaluate().isEmpty) {
      await t.scrollUntilVisible(
        f,
        300,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 100,
      );
    }
  }
  await Scrollable.ensureVisible(t.element(f), alignment: 0.5);
  await t.pumpAndSettle();
  await t.tap(f);
  await settle(t);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'all three methods call core, no financial defaults, money and input precision',
    () {
      expect(pricingDefaults()['rate'], isNull);
      expect(pricingDefaults()['profit'], isNull);
      expect(input().calculate().total, const Money(Currency.usd, 104000));
      expect(
        moneyText(const Money(Currency.syp, 1234567)),
        '1,234,567 ليرة سورية',
      );
      expect(
        moneyText(const Money(Currency.usd, 123456)),
        '1,234.56 دولار أميركي',
      );
      expect(() => decimalInput('1.001', 2, 'المبلغ'), throwsFormatException);
      final area = {
        ...fixture(),
        'method': 'area',
        'areaPrice': '1000',
        'taxEnabled': 'false',
        'discountType': 'none',
        'roundStep': '',
      };
      final expected = buildQuote(
        currency: Currency.usd,
        items: [
          PricingItem(
            description: 'شباك اختبار',
            quantity: 1,
            areaMm2: 1500000,
            method: AreaPricing(
              pricePerSquareMetre: const Money(Currency.syp, 1000),
            ),
            unitCost: const Money(Currency.usd, 10000),
          ),
        ],
        extras: [
          ExtraLine(
            description: 'نقل',
            quantity: 1,
            unitPrice: const Money(Currency.syp, 250),
            unitCost: const Money(Currency.usd, 1000),
          ),
        ],
        rate: ExchangeRate(sypPerUsdMilli: 2500),
      );
      expect(input(area).calculate().total, expected.total);
      final cost = {
        ...area,
        'method': 'cost',
        'overhead': '10',
        'profit': '20',
      };
      expect(
        input(cost).calculate().lines.first.unitPrice,
        const Money(Currency.usd, 13200),
      );
      expect(
        () => input({...fixture(), 'rate': ''}).calculate(),
        throwsA(isA<PricingException>()),
      );
    },
  );
  test(
    'issued quotes are immutable versioned UUID snapshots and backups 1-5 read',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_quotes');
      final db = AppDatabase(NativeDatabase.memory());
      final designs = DesignRepository(db);
      final id = await designs.create('window', design());
      final repo = QuoteRepository(db, clock: () => DateTime.utc(2026, 12, 7));
      final q1 = await repo.issue(id, input());
      final frozen = q1.row.resultJson;
      await repo.saveSettings({...pricingDefaults(), 'rate': '99.000'});
      expect(
        (await repo.settings())['rateUpdatedAt'],
        '2026-12-07T00:00:00.000Z',
      );
      final q2 = await repo.issue(
        id,
        input({...fixture(), 'fixedPrice': '5000'}),
        rootId: q1.row.rootId,
      );
      expect(q2.row.version, 2);
      expect(q2.row.id, isNot(q1.row.id));
      expect((await repo.list(id)).last.row.resultJson, frozen);
      expect(q1.result.total, const Money(Currency.usd, 104000));
      final backups = BackupService(designs, dir);
      final file = await backups.create();
      final doc =
          jsonDecode(await File(file.path).readAsString())
              as Map<String, dynamic>;
      expect(doc['version'], backupFormatVersion);
      await repo.softDelete(q2.row.id);
      expect((await repo.list(id)).length, 1);
      await backups.restore(file.path);
      expect((await repo.list(id)).length, 2);
      for (final v in [1, 2, 3, 4]) {
        final old = {...doc, 'version': v}..remove('quotes');
        if (v < 4) old.remove('templates');
        if (v < 3) old.remove('production');
        if (v == 1) old.remove('catalogue');
        final legacy = File('${dir.path}/v$v.json');
        await legacy.writeAsString(jsonEncode(old));
        await backups.restore(legacy.path);
        expect((await repo.list(id)).last.row.resultJson, frozen);
      }
      final bad = {
        ...doc,
        'quotes': [
          {'id': 'bad'},
        ],
      };
      final invalid = File('${dir.path}/invalid.json');
      await invalid.writeAsString(jsonEncode(bad));
      await expectLater(backups.restore(invalid.path), throwsFormatException);
      expect((await repo.list(id)).length, 2);
      await db.close();
      await dir.delete(recursive: true);
    },
  );
  test(
    'migration 4 to 5 preserves designs catalogue stock and templates',
    () async {
      final dir = await Directory.systemTemp.createTemp('pvc_4to5');
      final file = File('${dir.path}/db.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      final id = await DesignRepository(db).create('preserved', design());
      await CatalogueRepository(db).save(catalogue());
      await TemplateRepository(db).create(templateOf('قالب'));
      await ProductionRepository(db).addOffcut(
        StockOffcut(id: 'existing', materialCode: 'F', lengthMm: 500),
        'مصدر',
      );
      final before = jsonEncode(await ProductionRepository(db).exportState());
      await db.customStatement('DROP TABLE saved_quotes');
      await db.customStatement('PRAGMA user_version=4');
      await db.close();
      db = AppDatabase(NativeDatabase(file));
      expect((await DesignRepository(db).load(id)).$1, 'preserved');
      expect((await CatalogueRepository(db).load()).systems.length, 1);
      expect((await TemplateRepository(db).list()).length, 1);
      expect(jsonEncode(await ProductionRepository(db).exportState()), before);
      expect((await QuoteRepository(db).issue(id, input())).row.version, 1);
      expect(
        (await db.customSelect('PRAGMA user_version').getSingle())
            .data
            .values
            .single,
        db.schemaVersion,
      );
      await db.close();
      await dir.delete(recursive: true);
    },
  );
  test(
    'quote PDF extracted amounts words rate width first and zero owner details',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final id = await DesignRepository(db).create('window', design());
      final issued = await QuoteRepository(
        db,
        clock: () => DateTime.utc(2026, 12, 7),
      ).issue(id, input());
      final bytes = await buildQuotePdf(issued, await PdfFonts.load());
      final text = squash(normalizeArabicForms(pdfText(bytes)));
      expect(text, contains('1,040.00'));
      expect(text, contains('ألفوأربعون'));
      expect(text.replaceAll(':', ''), contains('سعرالصرفالمعتمد'));
      expect(text, contains('2.500'));
      // The size is spelled out, so it cannot be read the wrong way round.
      expect(text.replaceAll(' ', ''), contains('العرض1000مم×الارتفاع1500مم'));
      expect(text.replaceAll(' ', ''), isNot(contains('العرض1500')));
      expect(text, contains('2026/12/21'));
      expect(text, isNot(contains('التكلفة')));
      expect(text, isNot(contains('الربح')));
      expect(text, contains('الضريبة'));
      expect(text, contains('الخصم'));
      expect(text, contains('التقريب'));
      final folder = Directory('build/test-output')
        ..createSync(recursive: true);
      File('${folder.path}/quote.pdf').writeAsBytesSync(bytes);
      await db.close();
    },
  );
  testWidgets(
    'pricing settings at 390 start empty, tax hidden and rate date persisted',
    (t) async {
      phone(t);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = QuoteRepository(db);
      await t.pumpWidget(
        MaterialApp(home: PricingSettingsPage(repository: repo)),
      );
      await settle(t);
      expect(t.widget<TextFormField>(k('price-rate')).initialValue, '');
      expect(k('price-tax'), findsNothing);
      await t.enterText(k('price-rate'), '25.125');
      await tap(t, k('save-pricing-settings'));
      expect((await t.runAsync(repo.settings))!['rate'], '25.125');
      expect((await t.runAsync(repo.settings))!['rateUpdatedAt'], isNotNull);
      await tap(t, k('price-tax-enabled'));
      expect(k('price-tax'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    },
  );
  testWidgets(
    'saved design quote at 390 shows core error and owner figures only collapsed',
    (t) async {
      phone(t);
      final db = AppDatabase(NativeDatabase.memory());
      final designs = DesignRepository(db);
      late int id;
      await t.runAsync(() async {
        id = await designs.create('window', design());
        await QuoteRepository(db).saveSettings({...fixture(), 'rate': ''});
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: QuotePage(designId: id, designs: designs),
          ),
        ),
      );
      await settle(t);
      expect(find.textContaining('التكلفة:'), findsNothing);
      await tap(t, k('calculate-quote'));
      expect(
        find.text('يوجد مبلغ بعملة أخرى. أدخل سعر الصرف أولاً.'),
        findsOneWidget,
      );
      await tap(t, k('price-rate'));
      await t.enterText(k('price-rate'), '2.500');
      await tap(t, k('calculate-quote'));
      expect(
        k('quote-error'),
        findsNothing,
        reason: find
            .byType(Text)
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .join(' | '),
      );
      await tap(t, k('quote-total'));
      expect(find.textContaining('950.00'), findsOneWidget);
      await tap(t, k('quote-owner'));
      await tap(t, k('price-cost'));
      await t.enterText(k('price-cost'), '2000');
      await tap(t, k('calculate-quote'));
      await tap(t, find.text('أقل من التكلفة'));
      expect(find.text('أقل من التكلفة'), findsOneWidget);
      await tap(t, find.text('لصاحب الورشة'));
      expect(find.textContaining('التكلفة:'), findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    },
  );
  test('brand icon copies exactly match supplied assets', () {
    expect(
      File('windows/runner/resources/app_icon.ico').readAsBytesSync(),
      File('../../brand/app-icon.ico').readAsBytesSync(),
    );
    for (final pair in {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    }.entries) {
      expect(
        File(
          'android/app/src/main/res/mipmap-${pair.key}/ic_launcher.png',
        ).readAsBytesSync(),
        File('../../brand/app-icon-${pair.value}.png').readAsBytesSync(),
      );
    }
  });
  testWidgets('template subtitle isolates counts and width-first size at 390', (
    t,
  ) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = TemplateRepository(db);
    await t.runAsync(() => repo.create(templateOf('قالب اتجاه')));
    await t.pumpWidget(
      MaterialApp(
        home: TemplatesPage(
          repository: repo,
          supportedOpenings: OpeningMode.values.toSet(),
          systemName: 'اختبار',
        ),
      ),
    );
    await settle(t);
    final description = t.widget<Text>(find.textContaining('\u2066'));
    expect(description.textDirection, TextDirection.rtl);
    expect(description.data, contains('\u2066'));
    expect(description.data, contains('\u2069 مم'));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });

  testWidgets('autosave crash recovery at 390 never overwrites saved design', (
    t,
  ) async {
    phone(t);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_draft_ui'),
    ))!;
    final dbFile = File('${dir.path}/database.sqlite');
    var db = AppDatabase(NativeDatabase(dbFile));
    var designs = DesignRepository(db);
    var storage = AppStorage(designs, BackupService(designs, dir));
    final savedId = (await t.runAsync(
      () => designs.create('محفوظ قبل المسودة', design()),
    ))!;
    await t.pumpWidget(
      DiamondApp(
        storage: storage,
        home: DesignerPage(storage: storage),
      ),
    );
    await settle(t);
    await tap(t, k('library'));
    await tap(t, find.text('محفوظ قبل المسودة'));
    await t.ensureVisible(k('width'));
    await t.enterText(k('width'), '1660');
    await t.pump(const Duration(milliseconds: 800));
    await settle(t);
    expect(await t.runAsync(() => DraftRepository(db).read()), isNotNull);
    expect(
      (await t.runAsync(() => designs.load(savedId)))!.$2.design.widthMm,
      1000,
    );
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
    db = AppDatabase(NativeDatabase(dbFile));
    designs = DesignRepository(db);
    storage = AppStorage(designs, BackupService(designs, dir));
    await t.pumpWidget(
      DiamondApp(
        storage: storage,
        home: DesignerPage(storage: storage),
      ),
    );
    await settle(t);
    expect(find.text('وُجدت مسودة غير محفوظة'), findsOneWidget);
    await tap(t, k('recover-draft'));
    expect(t.widget<TextFormField>(k('width')).controller!.text, '1660');
    expect(
      (await t.runAsync(() => designs.load(savedId)))!.$2.design.widthMm,
      1000,
    );
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      DiamondApp(
        storage: storage,
        home: DesignerPage(storage: storage),
      ),
    );
    await settle(t);
    await tap(t, k('discard-draft'));
    expect(t.widget<TextFormField>(k('width')).controller!.text, '1200');
    expect(await t.runAsync(() => DraftRepository(db).read()), isNull);
    expect(find.byType(Image), findsWidgets);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
    await t.runAsync(() => dir.delete(recursive: true));
  });
}
