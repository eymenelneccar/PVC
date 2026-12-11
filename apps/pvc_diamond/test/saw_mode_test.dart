import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/production_repository.dart';
import 'package:pvc_diamond/features/production/cut_jobs_page.dart';
import 'package:pvc_diamond/features/production/saw_mode_page.dart';

import 'finance_ui_test.dart' show app, inside;
import 'orders_ui_test.dart' show k, tapK;
import 'stock_test.dart' show stockSettings, twoDesignPlans;
import 'windows_findings_ui_test.dart' show phone, settle;

Future<StoredCutJob> savedJob(AppDatabase db) async {
  final p = ProductionRepository(db);
  await p.saveSettings(stockSettings());
  return p.ensureJob('saw-test', twoDesignPlans(const []));
}

/// Every text on screen, to check that the saw shows no money.
String screenText(WidgetTester t) => [
  for (final w in t.widgetList<Text>(find.byType(Text)))
    w.data ?? w.textSpan?.toPlainText() ?? '',
].join('\n');

void main() {
  testWidgets('saw mode: one piece at a time; marks survive a restart', (
    t,
  ) async {
    phone(t);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_saw'),
    ))!;
    final file = File('${dir.path}/db.sqlite');
    var db = AppDatabase(NativeDatabase(file));
    final job = (await t.runAsync(() => savedJob(db)))!;
    final pieces = sawPieces(job);
    expect(pieces.length, greaterThan(3));

    await t.pumpWidget(
      app(
        SawModePage(
          repository: ProductionRepository(db),
          signature: job.signature,
        ),
      ),
    );
    await settle(t);
    final (p0, b0, c0) = pieces[0];
    expect(inside('saw-length', '${c0.lengthMm}'), findsOneWidget);
    expect(
      inside('saw-bar', 'عود ${b0.index} من ${p0.bars.length}'),
      findsOneWidget,
    );
    expect(inside('saw-bar', p0.materialCode), findsOneWidget);
    expect(k('saw-angles'), findsOneWidget);
    expect(inside('saw-label', c0.label), findsOneWidget);
    expect(inside('saw-next', '${pieces[1].$3.lengthMm} مم'), findsOneWidget);
    expect(
      inside('saw-progress', 'قُصّ 0 من ${pieces.length}'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull, reason: 'no overflow at 390 px');

    await tapK(t, 'saw-cut');
    await tapK(t, 'saw-cut');
    await tapK(t, 'saw-cut');
    expect(inside('saw-progress', 'قُصّ 3 من'), findsOneWidget);
    await tapK(t, 'saw-undo');
    expect(inside('saw-progress', 'قُصّ 2 من'), findsOneWidget);
    expect(inside('saw-length', '${pieces[2].$3.lengthMm}'), findsOneWidget);

    // No owner data or money anywhere on the saw.
    final text = screenText(t);
    for (final money in ['ل.س', r'$', 'السعر', 'التكلفة', 'الربح', 'زبون']) {
      expect(text, isNot(contains(money)), reason: money);
    }

    // Restart: a new database connection on the same file.
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
    db = AppDatabase(NativeDatabase(file));
    await t.pumpWidget(
      app(
        SawModePage(
          repository: ProductionRepository(db),
          signature: job.signature,
        ),
      ),
    );
    await settle(t);
    expect(
      inside('saw-progress', 'قُصّ 2 من ${pieces.length}'),
      findsOneWidget,
    );
    expect(inside('saw-length', '${pieces[2].$3.lengthMm}'), findsOneWidget);
    final stored = (await t.runAsync(
      () => ProductionRepository(db).findJob(job.signature),
    ))!;
    expect(stored.checked, {
      for (final (p, b, c) in pieces.take(2)) cutMark(p, b, c),
    });

    // Landscape (phone on its side): no overflow.
    t.view.physicalSize = const Size(844, 390);
    await settle(t);
    expect(t.takeException(), isNull, reason: 'no overflow in landscape');

    // Cut everything: the saw says so and points to confirming.
    for (var i = 2; i < pieces.length; i++) {
      await tapK(t, 'saw-cut');
    }
    expect(k('saw-all-done'), findsOneWidget);
    expect(t.widget<FilledButton>(k('saw-cut')).onPressed, isNull);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
  });

  testWidgets('a confirmed plan is read-only on the saw', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final job = (await t.runAsync(() async {
      final j = await savedJob(db);
      return ProductionRepository(db).confirm(j);
    }))!;
    await t.pumpWidget(
      app(
        SawModePage(
          repository: ProductionRepository(db),
          signature: job.signature,
        ),
      ),
    );
    await settle(t);
    expect(k('saw-all-done'), findsOneWidget);
    expect(k('saw-locked'), findsOneWidget);
    expect(t.widget<OutlinedButton>(k('saw-undo')).onPressed, isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });

  testWidgets('cut plans list opens the saw', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final job = (await t.runAsync(() => savedJob(db)))!;
    await t.pumpWidget(
      app(
        CutJobsPage(
          production: ProductionRepository(db),
          designs: DesignRepository(db),
        ),
      ),
    );
    await settle(t);
    await tapK(t, 'job-${job.id}');
    expect(find.byType(SawModePage), findsOneWidget);
    await tapK(t, 'saw-cut');
    await t.tap(find.byType(BackButton));
    await settle(t);
    expect(find.textContaining('مقصوص 1 من'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });

  testWidgets('the screen stays on while the saw is open', (t) async {
    phone(t);
    final db = AppDatabase(NativeDatabase.memory());
    final job = (await t.runAsync(() => savedJob(db)))!;
    final calls = <bool>[];
    await t.pumpWidget(
      app(
        SawModePage(
          repository: ProductionRepository(db),
          signature: job.signature,
          keepScreenOn: (on) async => calls.add(on),
        ),
      ),
    );
    await settle(t);
    expect(calls, [true]);
    await tapK(t, 'saw-cut');
    expect(calls, [true], reason: 'cutting does not toggle it');
    await t.pumpWidget(const SizedBox());
    expect(calls, [true, false], reason: 'released when the saw closes');

    // A platform that refuses: the saw still works.
    await t.pumpWidget(
      app(
        SawModePage(
          repository: ProductionRepository(db),
          signature: job.signature,
          keepScreenOn: (_) async => throw Exception('no wakelock'),
        ),
      ),
    );
    await settle(t);
    expect(t.takeException(), isNull);
    expect(inside('saw-progress', 'قُصّ 1 من'), findsOneWidget);
    await tapK(t, 'saw-cut');
    expect(inside('saw-progress', 'قُصّ 2 من'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
  });
}
