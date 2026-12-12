import 'package:pvc_engine/pvc_engine.dart';

import 'catalogue_repository.dart';
import 'csv.dart';
import 'database.dart';
import 'pricing_models.dart' show decimalInput, moneyJson, moneyRead;
import 'production_repository.dart';
import 'stock_repository.dart';
import 'workshop_settings.dart';

/// Catalogue import from an Excel sheet saved as CSV (AGENT-014 part 2).
///
/// Two sheets, each with its own template: PROFILES (attached to a system
/// that already exists in the catalogue) and MATERIALS (accessories, steel,
/// glass, consumables, by code). A file is first PLANNED — nothing written —
/// and the owner sees what would be added, updated and refused (line +
/// Arabic reason). [CatalogueImporter.apply] then writes everything in one
/// transaction, or nothing.
///
/// What an import writes: profile code/name/role/bar length in the
/// catalogue; purchase-unit conversions (source = file name + date); the
/// price list (workshop record `price_list`, in every backup); material
/// minimum stock. What it NEVER writes: formulas, deductions, golden
/// examples, steel or accessory rules, approval. Those stay in the formula
/// editor with their provenance; a column that looks like one is listed as
/// ignored, and a cell starting with «=» refuses its row.

enum ImportKind { profiles, materials }

/// Written in the example row of each template; a row that still has it is
/// refused, so the example never becomes real data.
const exampleMarker = 'مثال — احذفه';

const profileHeaders = [
  'الشركة',
  'النظام',
  'الوظيفة',
  'الكود',
  'الاسم',
  'طول العمود (مم)',
  'وحدة الشراء',
  'السعر',
  'العملة',
  'اللون',
];

const materialHeaders = [
  'الكود',
  'الاسم',
  'وحدة الاستعمال',
  'وحدة الشراء',
  'الكمية في وحدة الشراء',
  'السعر',
  'العملة',
  'الحد الأدنى للمخزون',
];

const _requiredProfile = {'الشركة', 'النظام', 'الوظيفة', 'الكود', 'الاسم'};
const _requiredMaterial = {'الكود', 'الاسم', 'وحدة الاستعمال'};

/// File names the app saves the templates under.
String templateFileName(ImportKind kind) => switch (kind) {
  ImportKind.profiles => 'قالب-القطاعات.csv',
  ImportKind.materials => 'قالب-المواد.csv',
};

/// A template: Arabic headers and one example row marked [exampleMarker].
String templateCsv(ImportKind kind) => switch (kind) {
  ImportKind.profiles => writeCsv([
    profileHeaders,
    [
      'Atlantik',
      'Atlantik 750',
      'حلق',
      'AT-750-01',
      exampleMarker,
      '6500',
      'عمود',
      '250000',
      'ليرة',
      'أبيض',
    ],
  ]),
  ImportKind.materials => writeCsv([
    materialHeaders,
    [
      'ACC-HINGE-01',
      exampleMarker,
      'قطعة',
      'علبة',
      '100',
      '12.50',
      'دولار',
      '200',
    ],
  ]),
};

// ------------------------------------------------------------ price list

/// One imported price: per PURCHASE unit (per bar, per box …).
class PriceItem {
  PriceItem({
    required this.kind,
    required this.code,
    required this.name,
    this.systemId,
    this.systemVersion,
    this.purchaseUnit,
    this.colour = '',
    this.price,
    required this.sourceFile,
    required this.importedOn,
  }) {
    for (final v in [code, name, sourceFile]) {
      if (v.trim().isEmpty || v.length > 200) {
        throw const FormatException('Invalid price item');
      }
    }
    if ((kind == ImportKind.profiles) !=
            (systemId != null && systemVersion != null) ||
        (purchaseUnit != null &&
            (purchaseUnit!.trim().isEmpty || purchaseUnit!.length > 50)) ||
        colour.length > 100 ||
        (price != null && price!.minor < 0) ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(importedOn)) {
      throw const FormatException('Invalid price item');
    }
  }

  final ImportKind kind;
  final String code, name;

  /// Profiles only: the system version the profile belongs to.
  final String? systemId, systemVersion;
  final String? purchaseUnit;
  final String colour;
  final Money? price;

  /// Where this line came from: the CSV file name and the import date
  /// (`2026-12-11`).
  final String sourceFile, importedOn;

  String get key => kind == ImportKind.profiles
      ? 'p\u0000$systemId\u0000$systemVersion\u0000$code'
      : 'm\u0000$code';

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'code': code,
    'name': name,
    'systemId': systemId,
    'systemVersion': systemVersion,
    'purchaseUnit': purchaseUnit,
    'colour': colour,
    'price': price == null ? null : moneyJson(price!),
    'sourceFile': sourceFile,
    'importedOn': importedOn,
  };

  static const _keys = {
    'kind',
    'code',
    'name',
    'systemId',
    'systemVersion',
    'purchaseUnit',
    'colour',
    'price',
    'sourceFile',
    'importedOn',
  };

  static PriceItem fromJson(Object? value) {
    try {
      final j = value as Map;
      if (j.keys.toSet().difference(_keys).isNotEmpty ||
          j.length != _keys.length) {
        throw const FormatException('Invalid price item');
      }
      final price = j['price'] == null ? null : moneyRead(j['price']);
      return PriceItem(
        kind: ImportKind.values.byName(j['kind'] as String),
        code: j['code'] as String,
        name: j['name'] as String,
        systemId: j['systemId'] as String?,
        systemVersion: j['systemVersion'] as String?,
        purchaseUnit: j['purchaseUnit'] as String?,
        colour: j['colour'] as String,
        price: price,
        sourceFile: j['sourceFile'] as String,
        importedOn: j['importedOn'] as String,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid price item');
    }
  }
}

/// The imported price list, stored as the workshop record `price_list`.
class PriceList {
  PriceList(List<PriceItem> items) : items = List.unmodifiable(items) {
    final keys = <String>{};
    for (final i in items) {
      if (!keys.add(i.key)) throw const FormatException('Duplicate price');
    }
  }
  static const recordKey = 'price_list';
  final List<PriceItem> items;

  Map<String, Object?> toJson() => {
    'version': 1,
    'items': [for (final i in items) i.toJson()],
  };

  /// Strict: used on load and when a backup is validated.
  static PriceList fromJson(Map<String, Object?> j) {
    if (j['version'] != 1 || j.length != 2 || j['items'] is! List) {
      throw const FormatException('Invalid price list');
    }
    return PriceList([
      for (final i in j['items'] as List) PriceItem.fromJson(i),
    ]);
  }

  static Future<PriceList> load(AppDatabase db) async {
    final j = await ProductionRepository(db).record(recordKey);
    return j == null ? PriceList(const []) : fromJson(j);
  }
}

// ------------------------------------------------------------------ plan

/// A row that will be written.
class PlannedRow {
  const PlannedRow(this.line, this.code, this.name, {this.detail = ''});
  final int line;
  final String code, name;

  /// «Atlantik 750 · حلق · 6500 مم · 250,000 ليرة سورية».
  final String detail;
}

/// A row that will NOT be written, with the reason.
class RefusedRow {
  const RefusedRow(this.line, this.reason);
  final int line;
  final String reason;
}

class IgnoredColumn {
  const IgnoredColumn(this.header, this.reason);
  final String header, reason;
}

/// Everything an import would do. [error] set: the whole file is refused.
class ImportPlan {
  ImportPlan._({
    required this.fileName,
    required this.importedOn,
    required this.text,
    this.kind,
    this.error,
    this.adds = const [],
    this.updates = const [],
    this.refused = const [],
    this.ignoredColumns = const [],
    this.catalogue,
    this.conversions = const {},
    this.prices = const [],
    this.minimums = const [],
  });

  final String fileName, importedOn, text;
  final ImportKind? kind;
  final String? error;
  final List<PlannedRow> adds, updates;
  final List<RefusedRow> refused;
  final List<IgnoredColumn> ignoredColumns;

  // What apply writes (null catalogue = profiles unchanged).
  final WorkshopCatalogue? catalogue;
  final Map<String, UnitConversion> conversions;
  final List<PriceItem> prices;
  final List<(StockKey, UsageUnit, int)> minimums;

  bool get canImport =>
      error == null && (adds.isNotEmpty || updates.isNotEmpty);

  /// Same outcome (used to check nothing changed between preview and import).
  String get signature => [
    kind?.name,
    for (final r in adds) 'a${r.line}:${r.code}',
    for (final r in updates) 'u${r.line}:${r.code}',
    for (final r in refused) 'r${r.line}:${r.reason}',
  ].join('|');
}

/// The state an import is planned against.
class ImportState {
  const ImportState({
    required this.catalogue,
    required this.settings,
    required this.prices,
    required this.stockUnits,
  });
  final WorkshopCatalogue catalogue;
  final WorkshopSettings settings;
  final PriceList prices;

  /// Stock items with movements: their usage unit is fixed.
  final Map<StockKey, UsageUnit> stockUnits;

  static Future<ImportState> load(AppDatabase db) async {
    final ledger = await StockRepository(db).ledger();
    return ImportState(
      catalogue: await CatalogueRepository(db).load(),
      settings: await ProductionRepository(db).settings(),
      prices: await PriceList.load(db),
      stockUnits: {for (final b in ledger.balances()) b.key: b.unit},
    );
  }
}

String _clean(String v) => v.replaceAll(RegExp(r'\s+'), ' ').trim();

/// «١٬٥٠٠٬٠٠٠» / «1,500,000» / «12.50» → ASCII digits without thousands
/// separators. Commas are ALWAYS thousands separators here.
String normalizeNumber(String text) {
  final out = StringBuffer();
  for (final c in text.trim().runes) {
    if (c >= 0x0660 && c <= 0x0669) {
      out.writeCharCode(0x30 + c - 0x0660);
    } else if (c >= 0x06F0 && c <= 0x06F9) {
      out.writeCharCode(0x30 + c - 0x06F0);
    } else if (c == 0x066B) {
      out.write('.');
    } else if (c == 0x2C ||
        c == 0x066C ||
        c == 0x20 ||
        c == 0xA0 ||
        c == 0x202F ||
        c == 0x27 ||
        c == 0x2019) {
      // thousands separators: , ٬ space nbsp ' ’
    } else {
      out.writeCharCode(c);
    }
  }
  return out.toString();
}

Currency? parseCurrency(String text) {
  final t = _clean(text).toLowerCase();
  const syp = {'ليرة', 'ليرة سورية', 'ليره', 'ل.س', 'ل س', 'ل.س.', 'syp'};
  const usd = {
    'دولار',
    'دولار أميركي',
    'دولار أمريكي',
    'دولار امريكي',
    r'$',
    'usd',
  };
  if (syp.contains(t)) return Currency.syp;
  if (usd.contains(t)) return Currency.usd;
  return null;
}

ProfileRole? parseRole(String text) {
  final t = _clean(text);
  for (final r in ProfileRole.values) {
    if (r.name == t.toLowerCase()) return r;
  }
  return switch (t) {
    'حلق' || 'إطار' || 'اطار' => ProfileRole.frame,
    'ضلفة' || 'ضلفه' || 'درفة' || 'درفه' => ProfileRole.sash,
    'قاطع' || 'مليون' => ProfileRole.mullion,
    'كشاف' || 'حلية' || 'حلية زجاج' || 'خرزة' => ProfileRole.bead,
    'عتبة' || 'عتبه' => ProfileRole.threshold,
    'توسعة' || 'تطويلة' || 'وصلة' => ProfileRole.extension,
    _ => null,
  };
}

UsageUnit? parseUsageUnit(String text) {
  final t = _clean(text);
  for (final u in UsageUnit.values) {
    if (u.name == t || u.labelAr == t) return u;
  }
  return switch (t) {
    'متر' || 'م.ط' || 'متر طولي' => UsageUnit.metre,
    'متر مربع' || 'م2' || 'م٢' => UsageUnit.squareMetre,
    'قطع' || 'حبة' || 'عدد' => UsageUnit.piece,
    'كيلو' || 'كيلوغرام' || 'كغم' => UsageUnit.kilogram,
    'ليتر' => UsageUnit.litre,
    _ => null,
  };
}

/// Columns that look like manufacturing formulas or deductions.
final _formulaColumn = RegExp(
  r'معادل|خصم|استقطاع|ناقص|تنزيل|formula|deduct',
  caseSensitive: false,
);

/// Plans an import of [text] (the CSV file) without writing anything.
ImportPlan planImport(
  String text, {
  required String fileName,
  required DateTime now,
  required ImportState state,
}) {
  final day =
      '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  ImportPlan fail(String error, [ImportKind? kind]) => ImportPlan._(
    fileName: fileName,
    importedOn: day,
    text: text,
    kind: kind,
    error: error,
  );

  final List<CsvRecord> records;
  try {
    records = parseCsv(text);
  } on FormatException catch (e) {
    return fail(e.message);
  }
  final rows = records.where((r) => !r.isBlank).toList();
  if (rows.isEmpty) return fail('الملف فارغ.');
  final header = [for (final h in rows.first.cells) _clean(h)];
  final ImportKind kind;
  if (header.contains('الشركة') && header.contains('النظام')) {
    kind = ImportKind.profiles;
  } else if (header.contains('وحدة الاستعمال')) {
    kind = ImportKind.materials;
  } else {
    return fail(
      'السطر الأول ليس عناوين قالب القطاعات ولا قالب المواد. نزّل القالب من البرنامج واستعمل عناوينه كما هي.',
    );
  }
  final known = kind == ImportKind.profiles ? profileHeaders : materialHeaders;
  final required = kind == ImportKind.profiles
      ? _requiredProfile
      : _requiredMaterial;
  final missing = required.where((h) => !header.contains(h)).toList();
  if (missing.isNotEmpty) {
    return fail('أعمدة ناقصة: ${missing.join('، ')}.', kind);
  }
  final column = <String, int>{};
  final ignored = <IgnoredColumn>[];
  for (final (i, h) in header.indexed) {
    if (h.isEmpty) continue;
    if (column.containsKey(h)) {
      return fail('العمود «$h» مكرر في السطر الأول.', kind);
    }
    if (known.contains(h)) {
      column[h] = i;
    } else {
      ignored.add(
        IgnoredColumn(
          h,
          _formulaColumn.hasMatch(h)
              ? 'المعادلات والخصومات لا تُستورد من ملف؛ تبقى في محرر المعادلات مع مصدرها.'
              : 'عمود غير معروف، لم يُستورد.',
        ),
      );
    }
  }

  final adds = <PlannedRow>[];
  final updates = <PlannedRow>[];
  final refused = <RefusedRow>[];
  final prices = {for (final p in state.prices.items) p.key: p};
  final conversions = Map<String, UnitConversion>.of(
    state.settings.conversions,
  );
  final minimums = <(StockKey, UsageUnit, int)>[];
  var profiles = List<CatalogueProfile>.of(state.catalogue.profiles);
  var profilesChanged = false;
  final seen = <String, int>{}; // key in this file → first line
  final provenance = Provenance(
    source: 'استيراد Excel: $fileName — $day',
    evidence: EvidenceLevel.referenceDocument,
    note: 'من ملف صاحب الورشة، لم يُراجَع مقابل كتالوج الشركة',
  );
  var newIds = 0;

  for (final record in rows.skip(1)) {
    final line = record.line;
    String cell(String h) {
      final i = column[h];
      return i == null || i >= record.cells.length
          ? ''
          : _clean(record.cells[i]);
    }

    try {
      if (record.cells.any((c) => c.contains('مثال') && c.contains('احذف'))) {
        throw const FormatException('سطر المثال من القالب: احذفه من الملف.');
      }
      if (record.cells.any((c) => c.trimLeft().startsWith('='))) {
        throw const FormatException(
          'خلية تبدأ بـ «=» (معادلة). المعادلات لا تُستورد؛ احفظ القيم فقط.',
        );
      }
      String text(String h, {int max = 200, bool optional = false}) {
        final v = cell(h);
        if (v.isEmpty && !optional) throw FormatException('«$h» فارغ.');
        if (v.length > max) {
          throw FormatException('«$h» أطول من $max حرفاً.');
        }
        return v;
      }

      Money? price() {
        final p = cell('السعر');
        final c = cell('العملة');
        if (p.isEmpty && c.isEmpty) return null;
        if (p.isEmpty) throw const FormatException('العملة مكتوبة بلا سعر.');
        final currency = parseCurrency(c);
        if (currency == null) {
          throw FormatException(
            c.isEmpty
                ? 'اكتب العملة: ليرة أو دولار.'
                : 'العملة «$c» غير معروفة؛ اكتب ليرة أو دولار.',
          );
        }
        final places = currency == Currency.usd ? 2 : 0;
        final minor = decimalInput(normalizeNumber(p), places, 'السعر')!;
        return Money(currency, minor);
      }

      final colour = cell('اللون');
      if (colour.length > 100) {
        throw const FormatException('«اللون» أطول من 100 حرف.');
      }

      if (kind == ImportKind.profiles) {
        final companyName = text('الشركة');
        final systemName = text('النظام');
        final roleText = text('الوظيفة');
        final code = text('الكود');
        final name = text('الاسم');
        final role = parseRole(roleText);
        if (role == null) {
          throw FormatException(
            'الوظيفة «$roleText» غير معروفة (حلق، ضلفة، قاطع، كشاف، عتبة، توسعة).',
          );
        }
        final company = state.catalogue.companies
            .where((c) => c.name.trim() == companyName)
            .firstOrNull;
        if (company == null) {
          throw FormatException(
            'الشركة «$companyName» غير موجودة في الكتالوج؛ أضفها من الكتالوج أولاً.',
          );
        }
        final versions = state.catalogue.systems
            .where(
              (s) =>
                  s.companyId == company.id &&
                  s.definition.reference.systemName.trim() == systemName,
            )
            .toList();
        if (versions.isEmpty) {
          throw FormatException(
            'النظام «$systemName» غير موجود عند $companyName؛ أنشئه من الكتالوج أولاً (المعادلات لا تُستورد من ملف).',
          );
        }
        if (versions.map((s) => s.id).toSet().length > 1) {
          throw FormatException(
            'عند $companyName أكثر من نظام باسم «$systemName»؛ غيّر اسم أحدهما.',
          );
        }
        final system = versions.last; // newest version
        final lengthText = cell('طول العمود (مم)');
        int? barMm;
        if (lengthText.isNotEmpty) {
          barMm = decimalInput(
            normalizeNumber(lengthText),
            0,
            'طول العمود بالمليمتر (رقم صحيح)',
          );
          if (barMm == null || barMm <= 0 || barMm > 100000) {
            throw const FormatException('طول العمود بين 1 و100000 مم.');
          }
        }
        var unit = cell('وحدة الشراء');
        if (unit.length > 50) {
          throw const FormatException('«وحدة الشراء» أطول من 50 حرفاً.');
        }
        if (unit.isEmpty && barMm != null) unit = 'عمود';
        if (unit.isNotEmpty && barMm == null) {
          throw const FormatException(
            'وحدة الشراء بلا طول عمود: اكتب طول العمود بالمليمتر.',
          );
        }
        final money = price();
        final fileKey = 'p\u0000${system.key}\u0000$code';
        if (seen[fileKey] case final first?) {
          throw FormatException('الكود $code مكرر في الملف (السطر $first).');
        }
        final existingConversion = conversions[code];
        if (barMm != null &&
            existingConversion != null &&
            existingConversion.usageUnit != UsageUnit.metre) {
          throw FormatException(
            'الكود $code معرّف لمادة تُستعمل بـ«${existingConversion.usageUnit.labelAr}»؛ القطاع يُستعمل بالمتر.',
          );
        }
        final index = profiles.indexWhere(
          (p) => p.systemKey == system.key && p.code == code,
        );
        final old = index < 0 ? null : profiles[index];
        final profile = CatalogueProfile(
          id: old?.id ?? 'imp_${now.microsecondsSinceEpoch}_${newIds++}',
          systemId: system.id,
          systemVersion: system.version,
          code: code,
          name: name,
          role: role,
          wallThicknessMicrometres: old?.wallThicknessMicrometres,
          stockLengthMm: barMm ?? old?.stockLengthMm,
          imageAssetId: old?.imageAssetId,
          weightGramsPerMetre: old?.weightGramsPerMetre,
        );
        seen[fileKey] = line;
        if (old == null) {
          profiles.add(profile);
        } else {
          profiles[index] = profile;
        }
        profilesChanged = true;
        if (barMm != null) {
          conversions[code] = keepPurchasePrice(
            conversions[code],
            UnitConversion(
              materialCode: code,
              purchaseUnitAr: unit,
              usageUnit: UsageUnit.metre,
              usagePerPurchase: Rational(BigInt.from(barMm), BigInt.from(1000)),
              provenance: provenance,
            ),
          );
        }
        final item = PriceItem(
          kind: kind,
          code: code,
          name: name,
          systemId: system.id,
          systemVersion: system.version,
          purchaseUnit: unit.isEmpty ? null : unit,
          colour: colour,
          price: money,
          sourceFile: fileName,
          importedOn: day,
        );
        prices[item.key] = item;
        (old == null ? adds : updates).add(
          PlannedRow(
            line,
            code,
            name,
            detail: [
              '${system.definition.reference.systemName} ${system.version}',
              roleText,
              if (barMm != null) '$barMm مم',
              if (money != null) moneyTextShort(money),
              if (colour.isNotEmpty) colour,
            ].join(' · '),
          ),
        );
      } else {
        final code = text('الكود');
        final name = text('الاسم');
        final unitText = text('وحدة الاستعمال', max: 50);
        final unit = parseUsageUnit(unitText);
        if (unit == null) {
          throw FormatException(
            'وحدة الاستعمال «$unitText» غير معروفة (م، م²، قطعة، كغ، لتر).',
          );
        }
        final purchaseUnit = cell('وحدة الشراء');
        final perText = cell('الكمية في وحدة الشراء');
        if (purchaseUnit.length > 50) {
          throw const FormatException('«وحدة الشراء» أطول من 50 حرفاً.');
        }
        if (purchaseUnit.isEmpty != perText.isEmpty) {
          throw const FormatException(
            'اكتب وحدة الشراء والكمية فيها معاً، أو اتركهما فارغين.',
          );
        }
        Rational? per;
        if (perText.isNotEmpty) {
          final micro = decimalInput(
            normalizeNumber(perText),
            6,
            'الكمية في وحدة الشراء',
          )!;
          per = Rational(BigInt.from(micro), BigInt.from(1000000));
          if (micro <= 0 || per.compareTo(Rational.fromInt(1000000)) > 0) {
            throw const FormatException(
              'الكمية في وحدة الشراء أكبر من صفر وحتى مليون.',
            );
          }
        }
        final money = price();
        final minimumText = cell('الحد الأدنى للمخزون');
        final minimum = minimumText.isEmpty
            ? null
            : quantityInput(
                normalizeNumber(minimumText),
                unit,
                'الحد الأدنى للمخزون',
              );
        final fileKey = 'm\u0000$code';
        if (seen[fileKey] case final first?) {
          throw FormatException('الكود $code مكرر في الملف (السطر $first).');
        }
        final existingConversion = conversions[code];
        if (existingConversion != null &&
            existingConversion.usageUnit != unit) {
          throw FormatException(
            'الكود $code معرّف بوحدة «${existingConversion.usageUnit.labelAr}» لا «${unit.labelAr}».',
          );
        }
        final stockUnit = state.stockUnits[StockKey(code)];
        if (stockUnit != null && stockUnit != unit) {
          throw FormatException(
            'للكود $code حركات في المخزن بوحدة «${stockUnit.labelAr}».',
          );
        }
        if (state.catalogue.profiles.any((p) => p.code == code)) {
          throw FormatException(
            'الكود $code كود قطاع في الكتالوج؛ استعمل قالب القطاعات.',
          );
        }
        seen[fileKey] = line;
        final isUpdate =
            prices.containsKey('m\u0000$code') || existingConversion != null;
        if (per != null) {
          conversions[code] = keepPurchasePrice(
            conversions[code],
            UnitConversion(
              materialCode: code,
              purchaseUnitAr: purchaseUnit,
              usageUnit: unit,
              usagePerPurchase: per,
              provenance: provenance,
            ),
          );
        }
        final item = PriceItem(
          kind: kind,
          code: code,
          name: name,
          purchaseUnit: purchaseUnit.isEmpty ? null : purchaseUnit,
          colour: colour,
          price: money,
          sourceFile: fileName,
          importedOn: day,
        );
        prices[item.key] = item;
        if (minimum != null) minimums.add((StockKey(code), unit, minimum));
        (isUpdate ? updates : adds).add(
          PlannedRow(
            line,
            code,
            name,
            detail: [
              unit.labelAr,
              if (per != null) '$purchaseUnit = $perText ${unit.labelAr}',
              if (money != null) moneyTextShort(money),
              if (minimum != null) 'الحد الأدنى $minimumText',
            ].join(' · '),
          ),
        );
      }
    } on FormatException catch (e) {
      refused.add(RefusedRow(line, e.message));
    } on ArgumentError catch (e) {
      refused.add(RefusedRow(line, 'قيمة غير صالحة: ${e.message}'));
    }
  }

  WorkshopCatalogue? catalogue;
  if (profilesChanged) {
    catalogue = WorkshopCatalogue(
      companies: state.catalogue.companies,
      systems: state.catalogue.systems,
      profiles: profiles,
    );
  }
  if (adds.isEmpty && updates.isEmpty && refused.isEmpty) {
    return fail('لا توجد أسطر بعد سطر العناوين.', kind);
  }
  return ImportPlan._(
    fileName: fileName,
    importedOn: day,
    text: text,
    kind: kind,
    adds: adds,
    updates: updates,
    refused: refused,
    ignoredColumns: ignored,
    catalogue: catalogue,
    conversions: conversions,
    prices: prices.values.toList(),
    minimums: minimums,
  );
}

/// «250,000 ل.س» / «12.50 $».
String moneyTextShort(Money m) {
  final digits = m.minor.toString().padLeft(
    m.currency == Currency.usd ? 3 : 1,
    '0',
  );
  final whole = m.currency == Currency.usd
      ? digits.substring(0, digits.length - 2)
      : digits;
  final grouped = whole.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (x) => '${x[1]},',
  );
  return m.currency == Currency.usd
      ? '$grouped.${digits.substring(digits.length - 2)} \$'
      : '$grouped ل.س';
}

class CatalogueImporter {
  CatalogueImporter(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _clock;

  Future<ImportPlan> preview(String text, String fileName) async => planImport(
    text,
    fileName: fileName,
    now: _clock(),
    state: await ImportState.load(db),
  );

  /// Writes [plan] in ONE transaction. The plan is computed again inside
  /// it; if the result differs from what the owner saw, nothing is written.
  Future<void> apply(ImportPlan plan) => db.transaction(() async {
    if (!plan.canImport) throw const FormatException('لا يوجد ما يُستورد.');
    final again = planImport(
      plan.text,
      fileName: plan.fileName,
      now: _clock(),
      state: await ImportState.load(db),
    );
    if (again.signature != plan.signature ||
        again.importedOn != plan.importedOn) {
      throw const FormatException(
        'تغيّرت البيانات منذ المعاينة. أعد المعاينة قبل الاستيراد.',
      );
    }
    if (again.catalogue != null) {
      await CatalogueRepository(db).save(again.catalogue!);
    }
    final production = ProductionRepository(db);
    final s = await production.settings();
    await production.saveSettings(
      WorkshopSettings(
        saws: s.saws,
        conversions: again.conversions,
        minimumGlassAreaMm2: s.minimumGlassAreaMm2,
        minimumGlassAreaSource: s.minimumGlassAreaSource,
        installationGapMm: s.installationGapMm,
      ),
    );
    await production.putRecord(
      PriceList.recordKey,
      PriceList(again.prices).toJson(),
    );
    final stock = StockRepository(db);
    for (final (key, unit, minimum) in again.minimums) {
      await stock.setMinimum(key, unit, minimum);
    }
  });
}

/// Keeps the purchase price the workshop entered for [old] when an import
/// replaces the conversion with [fresh] for the same purchase unit, unit and
/// ratio. Any change to those makes the old price meaningless, so it is
/// dropped (the material then shows as "بلا سعر"), never carried over.
UnitConversion keepPurchasePrice(UnitConversion? old, UnitConversion fresh) {
  final price = old?.pricePerPurchase;
  if (price == null ||
      old!.purchaseUnitAr != fresh.purchaseUnitAr ||
      old.usageUnit != fresh.usageUnit ||
      old.usagePerPurchase != fresh.usagePerPurchase) {
    return fresh;
  }
  return fresh.withPrice(price);
}
