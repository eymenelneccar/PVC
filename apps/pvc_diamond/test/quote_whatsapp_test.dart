import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_preview.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/device_settings.dart';
import 'package:pvc_diamond/data/order_quote_repository.dart';
import 'package:pvc_diamond/data/order_repository.dart';
import 'package:pvc_diamond/data/pricing_models.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/data/quote_repository.dart';
import 'package:pvc_diamond/data/worker_mode.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/documents/order_quote_pdf.dart';
import 'package:pvc_diamond/features/finance/finance_pages.dart';
import 'package:pvc_diamond/features/orders/order_quote_page.dart'
    show OrderQuotePage, withFrozenPreviews;
import 'package:pvc_diamond/features/share/whatsapp.dart';
import 'package:pvc_engine/pvc_engine.dart';

import 'orders_test.dart' show snapshot, pricing;
import 'pdf_text.dart';
import 'windows_findings_ui_test.dart' show phone, settle;

Finder k(String v) => find.byKey(ValueKey(v));

/// TEST-ONLY design: 1800 × 1500 in two columns: the left one fixed, the
/// right one a tilt sash over a left-hinged sash. Stored without a
/// calculation (the quote prices by area only).
DesignSnapshot gridSnapshot() => DesignSnapshot(
  design: GridWindowDesign(
    widthMm: 1800,
    heightMm: 1500,
    quantity: 1,
    system: experimentalAtlantik750.reference,
    columns: [
      GridColumn(
        widthMm: 900,
        rows: [GridRow(heightMm: 1500, opening: OpeningMode.fixed)],
      ),
      GridColumn(
        widthMm: 900,
        rows: [
          GridRow(heightMm: 500, opening: OpeningMode.tilt),
          GridRow(heightMm: 1000, opening: OpeningMode.hingedLeft),
        ],
      ),
    ],
  ),
  system: experimentalAtlantik750,
);

const glass = 'دبل 4+16+4';

/// Two items: the first with a glass and golden-oak inside colour, the
/// second with no glass (white).
OrderQuoteInput twoItems({bool colours = true, bool withGlass = true}) =>
    OrderQuoteInput(
      fields: withFrozenPreviews(
        {
          ...pricing(),
          'number': 'Q-7',
          colourPreviewsKey: '$colours',
        },
        [DesignPreview(inside: ProfileColour.goldenOak), DesignPreview()],
      ),
      items: [
        OrderQuoteItem(
          title: 'شباك صالون',
          location: 'صالون',
          design: snapshot(1500, 1500),
          glassSpec: withGlass ? glass : '',
        ),
        OrderQuoteItem(
          title: 'شباك غرفة',
          location: 'غرفة النوم',
          design: gridSnapshot(),
        ),
      ],
      extras: const [],
    );

class Fixture {
  Fixture(this.db, this.order, this.customer, this.designA, this.designB);
  final AppDatabase db;
  final int order;
  final int customer;
  final int designA;
  final int designB;
}

Future<Fixture> fixture({String customerPhone = '0933 111 222'}) async {
  final db = AppDatabase(NativeDatabase.memory());
  final designs = DesignRepository(db);
  final a = await designs.create('شباك صالون', snapshot(1500, 1500));
  final b = await designs.create('شباك غرفة', gridSnapshot());
  final orders = OrderRepository(db);
  final c = await orders.createCustomer(
    name: 'أبو محمد',
    phone: customerPhone,
  );
  final o = await orders.createOrder(customerId: c, title: 'بيت المزة');
  await orders.addDesign(o, a, location: 'صالون');
  await orders.addDesign(o, b, location: 'غرفة النوم');
  await QuoteRepository(db).saveSettings({
    ...pricing()
      ..remove('customer')
      ..remove('number'),
    'number': 'Q-7',
  });
  return Fixture(db, o, c, a, b);
}

/// Records every step instead of opening anything.
class FakeSender {
  FakeSender(this.dir, {required this.desktop});
  final Directory dir;
  final bool desktop;
  final shared = <(Uint8List, String, String)>[];
  final saved = <File>[];
  final copied = <String>[];
  final urls = <Uri>[];
  final folders = <String>[];

  WhatsAppSender get sender => WhatsAppSender(
    desktop: desktop,
    share: (pdf, name, text) async => shared.add((pdf, name, text)),
    save: (pdf, name) async {
      final f = File('${dir.path}/${safeFileName(name)}');
      await f.writeAsBytes(pdf);
      saved.add(f);
      return f;
    },
    copy: (text) async => copied.add(text),
    openUrl: (uri) async => urls.add(uri),
    openFolder: (folder) async => folders.add(folder.path),
  );
}

void main() {
  group('Syrian WhatsApp number', () {
    test('accepted forms become 963…', () {
      expect(syrianWhatsAppNumber('0933 111 222'), '963933111222');
      expect(syrianWhatsAppNumber('0933-111-222'), '963933111222');
      expect(syrianWhatsAppNumber('٠٩٣٣ ١١١ ٢٢٢'), '963933111222');
      expect(syrianWhatsAppNumber('+963 933 111 222'), '963933111222');
      expect(syrianWhatsAppNumber('00963933111222'), '963933111222');
      expect(syrianWhatsAppNumber('‏0933111222'), '963933111222');
    });
    test('anything else is refused, never guessed', () {
      for (final bad in [
        '',
        '933111222',
        '963933111222',
        '093311122',
        '09331112222',
        '+9639331112',
        '0033933111222',
        '011 222 3344',
        'أبو محمد',
      ]) {
        expect(syrianWhatsAppNumber(bad), isNull, reason: bad);
      }
    });
    test('the wa.me link carries the text encoded', () {
      final uri = whatsAppUri('963933111222', 'مرحباً: 1,000 & 2');
      expect(uri.toString(), startsWith('https://wa.me/963933111222?text='));
      expect(uri.queryParameters['text'], 'مرحباً: 1,000 & 2');
    });
    test('days in Arabic', () {
      expect(daysText(1), 'يوماً واحداً');
      expect(daysText(2), 'يومين');
      expect(daysText(7), '7 أيام');
      expect(daysText(15), '15 يوماً');
    });
  });

  group('quote details', () {
    test('each item: system, version, openings, glass; frozen', () async {
      final f = await fixture();
      final issued = await OrderQuoteRepository(f.db).issue(f.order, twoItems());
      final ref = experimentalAtlantik750.reference;
      final system =
          'النظام: ${ref.companyName} ${ref.systemName} · الإصدار ${ref.version}';
      expect(itemDetailLines(issued.input.items[0]), [
        system,
        'الفتح: مفصلي يمين',
        'الزجاج: $glass',
      ]);
      expect(itemDetailLines(issued.input.items[1]), [
        system,
        'الفتح من اليسار: ثابت | قلّاب / مفصلي يسار',
      ]);
      // Frozen in the stored input, only where set.
      final stored = jsonDecode(issued.row.inputJson) as Map;
      final items = stored['items'] as List;
      expect((items[0] as Map)['glassSpec'], glass);
      expect((items[1] as Map).containsKey('glassSpec'), isFalse);
      // Glass never enters a price: same totals with and without it.
      expect(
        twoItems().calculate().total,
        twoItems(withGlass: false).calculate().total,
      );
      expect(issued.result.total, const Money(Currency.syp, 49500));

      final bytes = await buildOrderQuotePdf(issued, await PdfFonts.load());
      final text = squash(normalizeArabicForms(pdfText(bytes)));
      for (final part in [
        'شباك صالون',
        'شباك غرفة',
        'المكان: صالون',
        'المكان: غرفة النوم',
        ref.systemName,
        'الإصدار',
        'مفصلي يمين',
        'مفصلي يسار',
        'ثابت',
        'قلّاب',
        'الزجاج',
        '4+16+4',
        'بلوط ذهبي',
        'أبيض',
        '49,500',
      ]) {
        expect(text, contains(squash(part)), reason: part);
      }
      await f.db.close();
    });

    test(
      'an old issued quote without glassSpec reads, re-encodes and prints',
      () async {
        final f = await fixture();
        final old = await OrderQuoteRepository(
          f.db,
        ).issue(f.order, twoItems(withGlass: false, colours: false));
        final raw = old.row.inputJson;
        // The exact shape quotes had before this change: 5 keys per item.
        for (final item in (jsonDecode(raw) as Map)['items'] as List) {
          expect((item as Map).keys.toSet(), {
            'title',
            'location',
            'design',
            'cost',
            'fixedPrice',
          });
        }
        final read = OrderQuoteInput.fromJson(
          Map<String, Object?>.from(jsonDecode(raw) as Map),
        );
        expect(utf8.encode(jsonEncode(read.toJson())), utf8.encode(raw));
        expect(read.items.every((i) => i.glassSpec.isEmpty), isTrue);

        // Through a backup too.
        final rows = await OrderQuoteRepository(f.db).exportRows();
        final parsed = OrderQuoteRepository.parseRows(
          jsonDecode(jsonEncode(rows)),
          {f.order},
        );
        expect(parsed.single.inputJson.value, raw);

        final text = squash(
          normalizeArabicForms(
            pdfText(await buildOrderQuotePdf(old, await PdfFonts.load())),
          ),
        );
        expect(text, contains(squash('مفصلي يمين')));
        expect(text, isNot(contains(squash('الزجاج'))));

        // A glassSpec key must hold a real value.
        Map<String, Object?> item(Object? glass) => {
          ...(jsonDecode(raw) as Map)['items'][0] as Map<String, Object?>,
          'glassSpec': glass,
        };
        for (final bad in ['', ' x', 'a\nb', 5, null]) {
          expect(
            () => OrderQuoteItem.fromJson(item(bad)),
            throwsFormatException,
            reason: '$bad',
          );
        }
        expect(OrderQuoteItem.fromJson(item('مفرد 6')).glassSpec, 'مفرد 6');
        await f.db.close();
      },
    );
  });

  group('WhatsApp text', () {
    test('quote text has number, order, total, validity, name', () async {
      final f = await fixture();
      final q = await OrderQuoteRepository(f.db).issue(f.order, twoItems());
      expect(
        quoteWhatsAppText(q, orderTitle: 'بيت المزة'),
        'مرحباً أبو محمد، هذا عرض السعر رقم Q-7 لطلبية بيت المزة: '
        'المجموع 49,500 ليرة سورية، صالح 15 يوماً. — ورشة الاختبار',
      );
      final v2 = await OrderQuoteRepository(
        f.db,
      ).issue(f.order, twoItems(), rootId: q.row.rootId);
      expect(quoteWhatsAppText(v2), contains('رقم Q-7 (النسخة 2): المجموع'));
      await f.db.close();
    });
  });

  group('WhatsApp button', () {
    Future<(Fixture, IssuedOrderQuote, Directory)> setUpQuote(
      WidgetTester t, {
      String customerPhone = '0933 111 222',
    }) async {
      phone(t);
      rootBundle.clear();
      return (await t.runAsync(() async {
        final f = await fixture(customerPhone: customerPhone);
        final q = await OrderQuoteRepository(f.db).issue(f.order, twoItems());
        final dir = await Directory.systemTemp.createTemp('pvc_whatsapp');
        return (f, q, dir);
      }))!;
    }

    Widget host(Widget button) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(appBar: AppBar(actions: [button])),
      ),
    );

    Future<void> tidy(WidgetTester t, Fixture f, Directory dir) async {
      await t.pumpWidget(const SizedBox());
      await t.runAsync(f.db.close);
      await t.runAsync(() => dir.delete(recursive: true));
    }

    testWidgets('phone: share sheet with the PDF and the text', (t) async {
      final (f, q, dir) = await setUpQuote(t);
      final fake = FakeSender(dir, desktop: false);
      await t.pumpWidget(
        host(
          QuoteWhatsAppButton(
            db: f.db,
            quote: q,
            customerPhone: '0933 111 222',
            orderTitle: 'بيت المزة',
            sender: fake.sender,
          ),
        ),
      );
      await settle(t);
      await t.tap(k('whatsapp-quote'));
      await settle(t);
      final (pdf, name, text) = fake.shared.single;
      expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');
      expect(name, 'عرض-سعر-Q-7-v1.pdf');
      expect(text, contains('Q-7'));
      expect(text, contains('49,500 ليرة سورية'));
      expect(text, contains('أبو محمد'));
      expect(fake.urls, isEmpty);
      expect(t.takeException(), isNull);
      await tidy(t, f, dir);
    });

    testWidgets('Windows: wa.me link, text copied, PDF saved, folder', (
      t,
    ) async {
      final (f, q, dir) = await setUpQuote(t);
      final fake = FakeSender(dir, desktop: true);
      await t.pumpWidget(
        host(
          QuoteWhatsAppButton(
            db: f.db,
            quote: q,
            customerPhone: '0933 111 222',
            orderTitle: 'بيت المزة',
            sender: fake.sender,
          ),
        ),
      );
      await settle(t);
      await t.tap(k('whatsapp-quote'));
      await settle(t);
      final expected = quoteWhatsAppText(q, orderTitle: 'بيت المزة');
      final uri = fake.urls.single;
      expect(uri.toString(), startsWith('https://wa.me/963933111222?text='));
      expect(uri.queryParameters['text'], expected);
      expect(fake.copied.single, expected);
      expect(fake.saved.single.path, endsWith('عرض-سعر-Q-7-v1.pdf'));
      expect(fake.folders.single, dir.path);
      expect(fake.shared, isEmpty);
      // The owner is told that the file is not attached by the link.
      expect(k('whatsapp-opened'), findsOneWidget);
      expect(find.textContaining('لا يرفق الملفات'), findsOneWidget);
      expect(find.textContaining('+963933111222'), findsOneWidget);
      expect(t.takeException(), isNull);
      await tidy(t, f, dir);
    });

    testWidgets('a bad number: Arabic message, no link opened', (t) async {
      final (f, q, dir) = await setUpQuote(t, customerPhone: '12345');
      final fake = FakeSender(dir, desktop: true);
      await t.pumpWidget(
        host(
          QuoteWhatsAppButton(
            db: f.db,
            quote: q,
            customerPhone: '12345',
            sender: fake.sender,
          ),
        ),
      );
      await settle(t);
      await t.tap(k('whatsapp-quote'));
      await settle(t);
      expect(k('whatsapp-bad-number'), findsOneWidget);
      expect(find.textContaining('غير صالح لواتساب'), findsOneWidget);
      expect(fake.urls, isEmpty);
      expect(fake.saved, isEmpty);
      expect(fake.copied, isEmpty);
      await tidy(t, f, dir);
    });

    testWidgets('statement: same button, same steps', (t) async {
      final (f, _, dir) = await setUpQuote(t);
      final fake = FakeSender(dir, desktop: true);
      await t.pumpWidget(
        MaterialApp(
          home: StatementPage(
            db: f.db,
            customerId: f.customer,
            whatsApp: fake.sender,
          ),
        ),
      );
      await settle(t);
      await t.tap(k('statement-whatsapp'));
      await settle(t);
      final uri = fake.urls.single;
      expect(uri.toString(), startsWith('https://wa.me/963933111222?text='));
      expect(
        uri.queryParameters['text'],
        startsWith('مرحباً أبو محمد، هذا كشف حسابك لدى ورشة الاختبار.'),
      );
      expect(fake.copied.single, uri.queryParameters['text']);
      expect(fake.saved.single.path, endsWith('.pdf'));
      expect(t.takeException(), isNull);
      await tidy(t, f, dir);
    });

    testWidgets('worker mode: no WhatsApp button anywhere', (t) async {
      final (f, q, dir) = await setUpQuote(t);
      await t.runAsync(() async {
        await OwnerLock.of(f.db).setPin('2468');
        await WorkerMode.of(f.db).enable();
      });
      await t.pumpWidget(
        host(
          QuoteWhatsAppButton(
            db: f.db,
            quote: q,
            customerPhone: '0933 111 222',
          ),
        ),
      );
      await settle(t);
      expect(k('whatsapp-quote'), findsNothing);
      await t.pumpWidget(
        MaterialApp(
          home: StatementPage(db: f.db, customerId: f.customer),
        ),
      );
      await settle(t);
      expect(k('statement-whatsapp'), findsNothing);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrderQuotePage(
              db: f.db,
              orderId: f.order,
              customerName: 'أبو محمد',
            ),
          ),
        ),
      );
      await settle(t);
      expect(k('whatsapp-quote-${q.row.id}'), findsNothing);
      await tidy(t, f, dir);
    });
  });

  group('quote screen', () {
    testWidgets('saved colours switch the coloured preview on; owner can '
        'switch it off; issued quotes get a WhatsApp button', (t) async {
      phone(t);
      final (f, q) = (await t.runAsync(() async {
        final f = await fixture();
        await DesignPreviewRepository(
          f.db,
        ).save(f.designA, DesignPreview(inside: ProfileColour.goldenOak));
        await ProductionRepository(f.db).saveGlassSpec(f.designA, glass);
        final q = await OrderQuoteRepository(
          f.db,
        ).issue(f.order, twoItems());
        return (f, q);
      }))!;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrderQuotePage(
              db: f.db,
              orderId: f.order,
              customerName: 'أبو محمد',
            ),
          ),
        ),
      );
      await settle(t);
      SwitchListTile tile() =>
          t.widget<SwitchListTile>(k('quote-colour-previews'));
      await t.scrollUntilVisible(
        k('quote-colour-previews'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tile().value, isTrue);
      await t.tap(k('quote-colour-previews'));
      await settle(t);
      expect(tile().value, isFalse);
      await t.scrollUntilVisible(
        k('whatsapp-quote-${q.row.id}'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(k('whatsapp-quote-${q.row.id}'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(f.db.close);
    });

    testWidgets('no saved colours: line drawings by default', (t) async {
      phone(t);
      final f = (await t.runAsync(fixture))!;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrderQuotePage(
              db: f.db,
              orderId: f.order,
              customerName: 'أبو محمد',
            ),
          ),
        ),
      );
      await settle(t);
      await t.scrollUntilVisible(
        k('quote-colour-previews'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        t.widget<SwitchListTile>(k('quote-colour-previews')).value,
        isFalse,
      );
      await t.pumpWidget(const SizedBox());
      await t.runAsync(f.db.close);
    });
  });
}
