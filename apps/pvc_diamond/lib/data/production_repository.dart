import 'draft_validation.dart';
import 'pricing_models.dart';
import 'dart:io';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'database.dart';
import 'stock_repository.dart';
import 'workshop_settings.dart';
import 'catalogue_import.dart' show PriceList;
import 'order_control.dart' show OrderControlSettings;

Map<String, Object?> _object(Object? v) {
  if (v is! Map<String, Object?>) {
    throw const FormatException('Expected object');
  }
  return v;
}

T _field<T>(Map<String, Object?> j, String key) {
  final v = j[key];
  if (v is! T) throw FormatException('Invalid $key');
  return v;
}

Map<String, Object?> offcutJson(StockOffcut o) => {
  'id': o.id,
  'materialCode': o.materialCode,
  'colour': o.colour,
  'lengthMm': o.lengthMm,
};
StockOffcut offcutFromJson(Object? value) {
  final j = _object(value);
  try {
    return StockOffcut(
      id: _field<String>(j, 'id'),
      materialCode: _field<String>(j, 'materialCode'),
      colour: _field<String>(j, 'colour'),
      lengthMm: _field<int>(j, 'lengthMm'),
    );
  } on ArgumentError {
    throw const FormatException('Invalid offcut');
  }
}

Map<String, Object?> planJson(CuttingPlan p) => {
  'materialCode': p.materialCode,
  'colour': p.colour,
  'barLengthMm': p.barLengthMm,
  'lowerBoundNewBars': p.lowerBoundNewBars,
  'bars': [
    for (final b in p.bars)
      {
        'index': b.index,
        'source': b.source.name,
        'offcutId': b.offcutId,
        'lengthMm': b.lengthMm,
        'trimMm': b.trimMm,
        'remainderMicrometres': b.remainderMicrometres,
        'remainderKind': b.remainderKind.name,
        'highWaste': b.highWaste,
        'cuts': [
          for (final c in b.cuts)
            {
              'number': c.number,
              'label': c.label,
              'origin': c.origin,
              'lengthMm': c.lengthMm,
              'startMicrometres': c.startMicrometres,
              if (c.startAngleDegrees != null)
                'startAngleDegrees': c.startAngleDegrees,
              if (c.endAngleDegrees != null)
                'endAngleDegrees': c.endAngleDegrees,
            },
        ],
      },
  ],
};
String cutMark(CuttingPlan p, BarPlan b, CutPlacement c) =>
    jsonEncode([p.materialCode, p.colour, b.index, c.number]);
List<CuttingPlan> plansFromJson(Object? value) {
  if (value is! List) throw const FormatException('Invalid plans');
  final out = <CuttingPlan>[];
  final groups = <String>{};
  for (final entry in value) {
    final j = _object(entry);
    final code = _field<String>(j, 'materialCode');
    final colour = _field<String>(j, 'colour');
    if (code.isEmpty || !groups.add(jsonEncode([code, colour]))) {
      throw const FormatException('Duplicate material');
    }
    final barLength = _field<int>(j, 'barLengthMm');
    if (barLength <= 0 || barLength > 20000) {
      throw const FormatException('Invalid bar');
    }
    final bars = <BarPlan>[];
    final numbers = <int>{};
    final offcuts = <String>{};
    for (final item in _field<List>(j, 'bars')) {
      final b = _object(item);
      final index = _field<int>(b, 'index');
      final length = _field<int>(b, 'lengthMm');
      final trim = _field<int>(b, 'trimMm');
      final rem = _field<int>(b, 'remainderMicrometres');
      if (index != bars.length + 1 ||
          length <= 0 ||
          length > 20000 ||
          trim < 0 ||
          trim >= length ||
          rem < 0 ||
          rem > (length - trim) * 1000) {
        throw const FormatException('Invalid bar bounds');
      }
      final source = BarSource.values.byName(_field<String>(b, 'source'));
      final remainder = RemainderKind.values.byName(
        _field<String>(b, 'remainderKind'),
      );
      final offcut = b['offcutId'];
      if (source == BarSource.offcut &&
          (offcut is! String || !offcuts.add(offcut))) {
        throw const FormatException('Invalid offcut reference');
      }
      if (source == BarSource.newBar &&
          (offcut != null || length != barLength)) {
        throw const FormatException('Invalid new bar');
      }
      if (source == BarSource.offcut && trim != 0) {
        throw const FormatException('Offcut trim must be zero');
      }
      if (remainder == RemainderKind.none && rem != 0 ||
          remainder == RemainderKind.keptOffcut && rem < 1000) {
        throw const FormatException('Invalid remainder kind');
      }
      final cuts = <CutPlacement>[];
      // Engine placements are relative to the usable bar, after start trim.
      var end = 0;
      for (final item in _field<List>(b, 'cuts')) {
        final c = _object(item);
        final n = _field<int>(c, 'number');
        final mm = _field<int>(c, 'lengthMm');
        final start = _field<int>(c, 'startMicrometres');
        int? angle(String key) {
          final v = c[key];
          if (v != null && (v is! int || v <= 0 || v > 180)) {
            throw const FormatException('Invalid cut angle');
          }
          return v as int?;
        }

        if (n <= 0 ||
            !numbers.add(n) ||
            mm <= 0 ||
            start < end ||
            start + mm * 1000 > (length - trim) * 1000 - rem) {
          throw const FormatException('Invalid cut bounds');
        }
        cuts.add(
          CutPlacement(
            number: n,
            label: _field<String>(c, 'label'),
            origin: _field<String>(c, 'origin'),
            lengthMm: mm,
            startMicrometres: start,
            startAngleDegrees: angle('startAngleDegrees'),
            endAngleDegrees: angle('endAngleDegrees'),
          ),
        );
        end = start + mm * 1000;
      }
      if (cuts.isEmpty) throw const FormatException('Empty planned bar');
      bars.add(
        BarPlan(
          index: index,
          source: source,
          offcutId: offcut as String?,
          lengthMm: length,
          trimMm: trim,
          cuts: List.unmodifiable(cuts),
          remainderMicrometres: rem,
          remainderKind: remainder,
          highWaste: _field<bool>(b, 'highWaste'),
        ),
      );
    }
    final lower = _field<int>(j, 'lowerBoundNewBars');
    if (lower < 0) throw const FormatException('Invalid bound');
    out.add(
      CuttingPlan(
        materialCode: code,
        colour: colour,
        barLengthMm: barLength,
        bars: List.unmodifiable(bars),
        unplaced: const [],
        lowerBoundNewBars: lower,
      ),
    );
  }
  return out;
}

class InventoryOffcut {
  const InventoryOffcut(this.offcut, this.source, this.consumedBy);
  final StockOffcut offcut;
  final String source;
  final int? consumedBy;
}

/// True when a saved plan predates cut angles: not one cut carries either
/// angle, so the plan records nothing about the intended saw setup.
bool planPredatesAngles(StoredCutJob job) => job.plans.every(
  (p) => p.bars.every(
    (b) => b.cuts.every(
      (c) => c.startAngleDegrees == null && c.endAngleDegrees == null,
    ),
  ),
);

class StoredCutJob {
  StoredCutJob(
    this.id,
    this.signature,
    this.plans,
    this.checked,
    this.confirmed,
  );
  final int id;
  final String signature;
  final List<CuttingPlan> plans;
  final Set<String> checked;
  final bool confirmed;
}

class ProductionRepository {
  ProductionRepository(this.db);
  final AppDatabase db;
  Future<Map<String, Object?>?> record(String key) async {
    final r = await db
        .customSelect(
          'SELECT json FROM workshop_records WHERE key=?',
          variables: [Variable.withString(key)],
        )
        .getSingleOrNull();
    return r == null ? null : _object(jsonDecode(r.read<String>('json')));
  }

  Future<void> putRecord(
    String key,
    Map<String, Object?> value,
  ) => db.customStatement(
    'INSERT INTO workshop_records(key,json) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET json=excluded.json',
    [key, jsonEncode(value)],
  );
  Future<String> glassSpec(int id) async {
    final j = await record('glass:$id');
    return j == null ? '' : checkedGlassSpec(j['spec']);
  }

  static String checkedGlassSpec(Object? value) {
    if (value is! String ||
        value.length > 200 ||
        value.contains(RegExp(r'[\r\n]'))) {
      throw const FormatException('Invalid glass specification');
    }
    return value.trim();
  }

  Future<void> saveGlassSpec(int id, String spec) =>
      putRecord('glass:$id', {'spec': checkedGlassSpec(spec)});

  Future<SystemDefinition?> preferredSystem() async {
    final j = await record('preferred_system');
    return j == null ? null : systemDefinitionFromJson(j);
  }

  Future<void> chooseSystem(SystemDefinition system) =>
      putRecord('preferred_system', systemDefinitionToJson(system));
  Future<WorkshopSettings> settings() async {
    final j = await record('settings');
    return j == null ? WorkshopSettings() : WorkshopSettings.fromJson(j);
  }

  Future<void> saveSettings(WorkshopSettings s) =>
      putRecord('settings', s.toJson());
  Future<void> importLegacySettings({File? legacyFile}) async {
    if (await record('settings') != null) return;
    final old = legacyFile ?? await WorkshopSettings.file();
    if (await old.exists()) {
      final s = WorkshopSettings.fromJson(
        _object(jsonDecode(await old.readAsString())),
      );
      await saveSettings(s);
    } else {
      await saveSettings(WorkshopSettings());
    }
  }

  Future<List<InventoryOffcut>> inventory({bool availableOnly = true}) async {
    final rows = await db
        .customSelect(
          'SELECT * FROM stock_offcuts ${availableOnly ? 'WHERE consumed_by IS NULL' : ''} ORDER BY id',
        )
        .get();
    return [
      for (final r in rows)
        InventoryOffcut(
          offcutFromJson(jsonDecode(r.read<String>('json'))),
          r.read<String>('source'),
          r.readNullable<int>('consumed_by'),
        ),
    ];
  }

  Future<void> addOffcut(StockOffcut o, String source) async {
    if (o.id.startsWith('cut_')) {
      throw ArgumentError('Reserved generated offcut reference');
    }
    await _insertOffcut(o, source);
  }

  Future<void> _insertOffcut(StockOffcut o, String source) async {
    if (source.trim().isEmpty) throw ArgumentError('Offcut source required');
    await db.customStatement(
      'INSERT INTO stock_offcuts(id,json,source) VALUES(?,?,?)',
      [o.id, jsonEncode(offcutJson(o)), source],
    );
  }

  StoredCutJob _job(QueryRow r) {
    final plans = plansFromJson(jsonDecode(r.read<String>('payload')));
    final check = jsonDecode(r.read<String>('checked'));
    if (check is! List || check.any((c) => c is! String)) {
      throw const FormatException('Invalid checks');
    }
    final valid = {
      for (final p in plans)
        for (final b in p.bars)
          for (final c in b.cuts) cutMark(p, b, c),
    };
    if (!valid.containsAll(check.cast<String>())) {
      throw const FormatException('Unknown cut mark');
    }
    return StoredCutJob(
      r.read<int>('id'),
      r.read<String>('signature'),
      plans,
      check.cast<String>().toSet(),
      r.read<int>('confirmed') == 1,
    );
  }

  Future<StoredCutJob?> findJob(String signature) async {
    final r = await db
        .customSelect(
          'SELECT * FROM cut_jobs WHERE signature=?',
          variables: [Variable.withString(signature)],
        )
        .getSingleOrNull();
    return r == null ? null : _job(r);
  }

  /// Every saved cut plan, newest first.
  Future<List<StoredCutJob>> jobs() async => [
    for (final r
        in await db
            .customSelect('SELECT * FROM cut_jobs ORDER BY id DESC')
            .get())
      _job(r),
  ];

  /// Saved plans whose cut is not confirmed yet (home alerts).
  Future<int> unconfirmedJobCount() async =>
      (await db
              .customSelect(
                'SELECT COUNT(*) AS n FROM cut_jobs WHERE confirmed=0',
              )
              .getSingle())
          .read<int>('n');

  Future<StoredCutJob> ensureJob(
    String signature,
    List<CuttingPlan> plans,
  ) async {
    if (plans.isEmpty || plans.any((p) => p.unplaced.isNotEmpty)) {
      throw ArgumentError('Only fully placed plans can be saved');
    }
    final payload = jsonEncode(plans.map(planJson).toList());
    plansFromJson(jsonDecode(payload));
    await db.customStatement(
      'INSERT OR IGNORE INTO cut_jobs(signature,payload) VALUES(?,?)',
      [signature, payload],
    );
    return (await findJob(signature))!;
  }

  Future<StoredCutJob> mark(StoredCutJob job, String key, bool value) =>
      db.transaction(() async {
        final current = (await findJob(job.signature))!;
        if (current.confirmed) throw StateError('Completed plan is locked');
        final valid = {
          for (final p in current.plans)
            for (final b in p.bars)
              for (final c in b.cuts) cutMark(p, b, c),
        };
        if (!valid.contains(key)) throw ArgumentError('Unknown piece');
        final marks = {...current.checked};
        if (value) {
          marks.add(key);
        } else {
          marks.remove(key);
        }
        final list = marks.toList()..sort();
        await db.customStatement('UPDATE cut_jobs SET checked=? WHERE id=?', [
          jsonEncode(list),
          current.id,
        ]);
        return (await findJob(job.signature))!;
      });
  Future<bool> resetUnstartedJob(String signature) => db.transaction(() async {
    final job = await findJob(signature);
    if (job == null) return true;
    if (job.confirmed || job.checked.isNotEmpty) return false;
    await db.customStatement('DELETE FROM cut_jobs WHERE id=?', [job.id]);
    return true;
  });

  /// Rebuilds an angle-less plan from the current calculation, so an order
  /// saved before angles existed shows the real saw setup. Plans already
  /// started (any cut checked) or confirmed are history and stay untouched.
  Future<StoredCutJob> rebuildUnstartedAnglelessJob(
    StoredCutJob job,
    List<CuttingPlan> plans,
  ) async {
    if (job.confirmed || job.checked.isNotEmpty || !planPredatesAngles(job)) {
      return job;
    }
    final payload = jsonEncode(plans.map(planJson).toList());
    plansFromJson(jsonDecode(payload));
    await db.transaction(() async {
      final current = (await findJob(job.signature))!;
      if (current.confirmed || current.checked.isNotEmpty) return;
      await db.customStatement(
        'UPDATE cut_jobs SET payload=?, checked=? WHERE id=?',
        [payload, '[]', current.id],
      );
    });
    return (await findJob(job.signature))!;
  }

  Future<StoredCutJob> confirm(StoredCutJob job) => db.transaction(() async {
    final current = (await findJob(job.signature))!;
    if (current.confirmed) return current;
    final inventoryById = {for (final o in await inventory()) o.offcut.id: o};
    final consumed = <String>{};
    for (final p in current.plans) {
      for (final b in p.bars) {
        if (b.source == BarSource.offcut) {
          final old = inventoryById[b.offcutId];
          if (old == null ||
              old.offcut.materialCode != p.materialCode ||
              old.offcut.colour != p.colour ||
              old.offcut.lengthMm != b.lengthMm ||
              !consumed.add(b.offcutId!)) {
            throw StateError('Offcut unavailable; rebuild plan');
          }
        }
      }
    }
    for (final id in consumed) {
      await db.customStatement(
        'UPDATE stock_offcuts SET consumed_by=? WHERE id=?',
        [current.id, id],
      );
    }
    for (final (pi, p) in current.plans.indexed) {
      for (final b in p.bars) {
        if (b.remainderKind == RemainderKind.keptOffcut && b.remainderMm > 0) {
          await _insertOffcut(
            StockOffcut(
              id: 'cut_${current.id}_${pi}_${b.index}',
              materialCode: p.materialCode,
              colour: p.colour,
              lengthMm: b.remainderMm,
            ),
            'ناتج قص مؤكد: خطة ${current.id}، عود ${b.index}',
          );
        }
      }
    }
    // New bars leave the bar ledger in the same transaction (#92); a
    // confirmed job returns early above, so it is never deducted twice.
    final stock = StockRepository(db);
    final CutConsumption consumption;
    try {
      consumption = consumptionFromPlans(
        plans: current.plans,
        idPrefix: 'cut${current.id}-s${await stock.nextSeq()}',
        reference: 'cut-job:${current.id}',
      );
    } on StockException catch (e) {
      throw FormatException(e.messageAr);
    }
    await stock.append(consumption.movements, DateTime.now());
    final all = [
      for (final p in current.plans)
        for (final b in p.bars)
          for (final c in b.cuts) cutMark(p, b, c),
    ]..sort();
    await db.customStatement(
      'UPDATE cut_jobs SET confirmed=1,checked=? WHERE id=?',
      [jsonEncode(all), current.id],
    );
    return (await findJob(job.signature))!;
  });

  /// Undoes a confirmed cut (an amendment): the job's bar consumption is
  /// reversed in the ledger (never deleted), the offcuts it used return to
  /// the store, the offcuts it produced leave it, and its marks are cleared
  /// so the plan can be rebuilt. Refused when another plan uses an offcut
  /// this one produced.
  Future<StoredCutJob> unconfirm(
    StoredCutJob job,
    String reason,
  ) => db.transaction(() async {
    if (reason.trim().isEmpty) {
      throw const FormatException('اكتب سبب إلغاء التأكيد.');
    }
    final current = (await findJob(job.signature))!;
    if (!current.confirmed) return current;
    final produced = {
      for (final (pi, p) in current.plans.indexed)
        for (final b in p.bars)
          if (b.remainderKind == RemainderKind.keptOffcut && b.remainderMm > 0)
            'cut_${current.id}_${pi}_${b.index}',
    };
    for (final r
        in await db
            .customSelect(
              'SELECT id, payload FROM cut_jobs WHERE id<>?',
              variables: [Variable.withInt(current.id)],
            )
            .get()) {
      final other = plansFromJson(jsonDecode(r.read<String>('payload')));
      if (other.any((p) => p.bars.any((b) => produced.contains(b.offcutId)))) {
        throw const FormatException(
          'خطة قص أخرى تستعمل بواقي هذه الخطة؛ ألغِ تأكيدها أو أعد بناءها أولاً.',
        );
      }
    }
    for (final id in produced) {
      await db.customStatement('DELETE FROM stock_offcuts WHERE id=?', [id]);
    }
    await db.customStatement(
      'UPDATE stock_offcuts SET consumed_by=NULL WHERE consumed_by=?',
      [current.id],
    );
    final stock = StockRepository(db);
    final ledger = await stock.ledger();
    await stock.append([
      for (final m in ledger.movements)
        if (m.reference == 'cut-job:${current.id}' &&
            m.kind == StockMovementKind.consumption &&
            !ledger.isReversed(m.id))
          ledger.reversalOf(
            m.id,
            newId: 'rev-${m.id}',
            note: 'إلغاء تأكيد القص: ${reason.trim()}',
          ),
    ], DateTime.now());
    await db.customStatement(
      "UPDATE cut_jobs SET confirmed=0,checked='[]' WHERE id=?",
      [current.id],
    );
    return (await findJob(job.signature))!;
  });
  Future<Map<String, Object?>> exportState() async => db.transaction(
    () async => {
      'version': 1,
      'records': [
        for (final r
            in await db
                .customSelect('SELECT * FROM workshop_records ORDER BY key')
                .get())
          {
            'key': r.read<String>('key'),
            'value': jsonDecode(r.read<String>('json')),
          },
      ],
      'offcuts': [
        for (final r in await inventory(availableOnly: false))
          {
            'offcut': offcutJson(r.offcut),
            'source': r.source,
            'consumedBy': r.consumedBy,
          },
      ],
      'jobs': [
        for (final r
            in await db
                .customSelect('SELECT * FROM cut_jobs ORDER BY id')
                .get())
          {
            'id': r.read<int>('id'),
            'signature': r.read<String>('signature'),
            'plans': jsonDecode(r.read<String>('payload')),
            'checked': jsonDecode(r.read<String>('checked')),
            'confirmed': r.read<int>('confirmed') == 1,
          },
      ],
    },
  );
  static void validateState(Map<String, Object?> state) {
    try {
      _validateState(state);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid production state');
    }
  }

  static void _validateState(Map<String, Object?> state) {
    if (state['version'] != 1) {
      throw const FormatException('Unknown production state');
    }
    final keys = <String>{};
    for (final v in _field<List>(state, 'records')) {
      final r = _object(v);
      final key = _field<String>(r, 'key');
      if (!keys.add(key)) throw const FormatException('Duplicate record');
      final j = _object(r['value']);
      if (key == 'pricing_settings') {
        validatePricingSettings(readFields(j));
      } else if (key == 'draft') {
        validateDraft(j);
      } else if (key == 'settings') {
        WorkshopSettings.fromJson(j);
      } else if (RegExp(r'^glass:[1-9][0-9]*$').hasMatch(key)) {
        checkedGlassSpec(j['spec']);
      } else if (key == 'preferred_system') {
        systemDefinitionFromJson(j);
      } else if (key == PriceList.recordKey) {
        PriceList.fromJson(j);
      } else if (key == OrderControlSettings.recordKey) {
        OrderControlSettings.fromJson(j);
      } else if (RegExp(r'^selection:[1-9][0-9]*$').hasMatch(key)) {
        final ids = _field<List>(j, 'ids');
        if (ids.any((v) => v is! int || v <= 0) ||
            ids.toSet().length != ids.length) {
          throw const FormatException('Invalid selection');
        }
      } else {
        throw const FormatException('Unknown record');
      }
    }
    final ids = <int>{};
    final signatures = <String>{};
    for (final v in _field<List>(state, 'jobs')) {
      final j = _object(v);
      final id = _field<int>(j, 'id');
      if (id <= 0 ||
          !ids.add(id) ||
          !signatures.add(_field<String>(j, 'signature'))) {
        throw const FormatException('Duplicate job');
      }
      final plans = plansFromJson(j['plans']);
      final valid = {
        for (final p in plans)
          for (final b in p.bars)
            for (final c in b.cuts) cutMark(p, b, c),
      };
      final marks = _field<List>(j, 'checked');
      if (marks.any((m) => m is! String || !valid.contains(m)) ||
          marks.toSet().length != marks.length) {
        throw const FormatException('Invalid marks');
      }
      if (_field<bool>(j, 'confirmed') && marks.length != valid.length) {
        throw const FormatException('Incomplete confirmed plan');
      }
    }
    final stockIds = <String>{};
    for (final v in _field<List>(state, 'offcuts')) {
      final j = _object(v);
      final o = offcutFromJson(j['offcut']);
      if (!stockIds.add(o.id) || _field<String>(j, 'source').trim().isEmpty) {
        throw const FormatException('Invalid stock');
      }
      final used = j['consumedBy'];
      if (used != null && (used is! int || !ids.contains(used))) {
        throw const FormatException('Unknown consuming plan');
      }
    }
    final stock = {
      for (final value in state['offcuts'] as List)
        (_object(_object(value)['offcut'])['id'] as String): _object(value),
    };
    for (final value in state['jobs'] as List) {
      final j = _object(value);
      final jobId = j['id'] as int;
      final confirmed = j['confirmed'] == true;
      final used = <String>{};
      for (final (pi, p) in plansFromJson(j['plans']).indexed) {
        for (final bar in p.bars) {
          if (bar.source == BarSource.offcut) {
            final row = stock[bar.offcutId];
            if (row == null || !used.add(bar.offcutId!)) {
              throw const FormatException('Missing or repeated source offcut');
            }
            final source = offcutFromJson(row['offcut']);
            if (source.materialCode != p.materialCode ||
                source.colour != p.colour ||
                source.lengthMm != bar.lengthMm) {
              throw const FormatException('Offcut does not match plan');
            }
            if (confirmed && row['consumedBy'] != jobId) {
              throw const FormatException(
                'Confirmed stock consumption missing',
              );
            }
          }
          if (confirmed &&
              bar.remainderKind == RemainderKind.keptOffcut &&
              bar.remainderMm > 0) {
            final row = stock['cut_${jobId}_${pi}_${bar.index}'];
            if (row == null) {
              throw const FormatException('Confirmed remainder missing');
            }
            final remainder = offcutFromJson(row['offcut']);
            if (remainder.materialCode != p.materialCode ||
                remainder.colour != p.colour ||
                remainder.lengthMm != bar.remainderMm) {
              throw const FormatException('Wrong remainder');
            }
          }
        }
      }
    }
    for (final value in state['offcuts'] as List) {
      final row = _object(value);
      if (row['consumedBy'] case final int jobId) {
        final job = (state['jobs'] as List)
            .map(_object)
            .singleWhere((j) => j['id'] == jobId);
        if (job['confirmed'] != true ||
            !plansFromJson(job['plans']).any(
              (p) => p.bars.any(
                (b) => b.offcutId == offcutFromJson(row['offcut']).id,
              ),
            )) {
          throw const FormatException('Invalid consuming job');
        }
      }
    }
  }

  Future<void> restoreState(Map<String, Object?> state) async {
    validateState(state);
    await db.transaction(() async {
      await db.customStatement('DELETE FROM stock_offcuts');
      await db.customStatement('DELETE FROM cut_jobs');
      await db.customStatement('DELETE FROM workshop_records');
      for (final v in state['records'] as List) {
        final r = _object(v);
        await putRecord(r['key'] as String, _object(r['value']));
      }
      for (final v in state['jobs'] as List) {
        final j = _object(v);
        await db.customStatement(
          'INSERT INTO cut_jobs(id,signature,payload,checked,confirmed) VALUES(?,?,?,?,?)',
          [
            j['id'],
            j['signature'],
            jsonEncode(j['plans']),
            jsonEncode(j['checked']),
            j['confirmed'] == true ? 1 : 0,
          ],
        );
      }
      for (final v in state['offcuts'] as List) {
        final j = _object(v);
        final o = offcutFromJson(j['offcut']);
        await db.customStatement(
          'INSERT INTO stock_offcuts(id,json,source,consumed_by) VALUES(?,?,?,?)',
          [o.id, jsonEncode(offcutJson(o)), j['source'], j['consumedBy']],
        );
      }
    });
  }
}
