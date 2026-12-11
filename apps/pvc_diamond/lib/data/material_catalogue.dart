import 'package:pvc_engine/pvc_engine.dart';

import 'catalogue_import.dart' show ImportKind, PriceList, parseUsageUnit;
import 'catalogue_repository.dart';
import 'database.dart';
import 'production_repository.dart';
import 'stock_repository.dart';

/// Where a material of the picker comes from (AGENT-016 part 1).
enum MaterialSource {
  profile('قطاع'),
  steel('حديد'),
  accessory('إكسسوار'),
  imported('مادة مستوردة'),
  conversion('تحويل وحدات'),
  stock('من المخزن');

  const MaterialSource(this.labelAr);
  final String labelAr;
}

/// One line of the material picker: a code (and colour, when the catalogue
/// or the stock knows one) with its Arabic name and usage unit.
class MaterialChoice {
  const MaterialChoice({
    required this.code,
    required this.nameAr,
    required this.source,
    this.colour = '',
    this.unit,
  });
  final String code;
  final String nameAr;
  final MaterialSource source;
  final String colour;

  /// Null when nothing tells the unit (an accessory whose unit text is not
  /// one of the known units and has no conversion).
  final UsageUnit? unit;

  StockKey get key => StockKey(code, colour);

  /// Lower-cased text the search matches against.
  String get searchText => '$code $nameAr $colour'.toLowerCase();
}

/// Every material the workshop knows, for the picker: catalogue profiles,
/// steel and accessories of every system version, imported materials (and
/// the colours their price lines carry), purchase-unit conversions and the
/// items already in the stock ledger. Sorted by code then colour; one line
/// per (code, colour).
///
/// The unit comes from, in order: the stock ledger (fixed once a movement
/// exists), the material's purchase conversion, the source (profiles and
/// steel are metres), an accessory's own unit text.
Future<List<MaterialChoice>> materialChoices(AppDatabase db) async {
  final catalogue = await CatalogueRepository(db).load();
  final conversions = (await ProductionRepository(db).settings()).conversions;
  final prices = await PriceList.load(db);
  final ledger = await StockRepository(db).ledger();
  final stockUnits = {for (final b in ledger.balances()) b.key: b.unit};

  // code → (name, source, fallback unit)
  final base = <String, (String, MaterialSource, UsageUnit?)>{};
  void add(String code, String name, MaterialSource source, UsageUnit? unit) {
    final c = code.trim();
    if (c.isEmpty) return;
    final old = base[c];
    if (old == null) {
      base[c] = (name.trim(), source, unit);
    } else if (old.$1.isEmpty && name.trim().isNotEmpty) {
      base[c] = (name.trim(), old.$2, old.$3 ?? unit);
    }
  }

  for (final p in catalogue.profiles) {
    add(p.code, p.name, MaterialSource.profile, UsageUnit.metre);
  }
  for (final s in catalogue.systems) {
    for (final r in s.steelRules) {
      add(r.steelCode, r.steelName, MaterialSource.steel, UsageUnit.metre);
    }
    for (final r in s.accessoryRules) {
      add(
        r.materialCode,
        r.nameAr,
        MaterialSource.accessory,
        parseUsageUnit(r.unitAr),
      );
    }
  }
  final colours = <String, Set<String>>{};
  for (final i in prices.items) {
    add(
      i.code,
      i.name,
      i.kind == ImportKind.profiles
          ? MaterialSource.profile
          : MaterialSource.imported,
      i.kind == ImportKind.profiles ? UsageUnit.metre : null,
    );
    if (i.colour.trim().isNotEmpty) {
      (colours[i.code.trim()] ??= {}).add(i.colour.trim());
    }
  }
  for (final c in conversions.values) {
    add(c.materialCode, '', MaterialSource.conversion, c.usageUnit);
  }
  for (final k in stockUnits.keys) {
    add(k.materialCode, '', MaterialSource.stock, stockUnits[k]);
    if (k.colour.isNotEmpty) (colours[k.materialCode] ??= {}).add(k.colour);
  }

  final out = <MaterialChoice>[];
  final codes = base.keys.toList()..sort();
  for (final code in codes) {
    final (name, source, fallback) = base[code]!;
    UsageUnit? unitFor(String colour) =>
        stockUnits[StockKey(code, colour)] ??
        conversions[code]?.usageUnit ??
        fallback;
    for (final colour in ['', ...(colours[code]?.toList() ?? [])..sort()]) {
      out.add(
        MaterialChoice(
          code: code,
          nameAr: name,
          source: source,
          colour: colour,
          unit: unitFor(colour),
        ),
      );
    }
  }
  return out;
}

/// True when [code] (trimmed) is a material the picker knows.
bool isKnownMaterial(List<MaterialChoice> choices, String code) {
  final c = code.trim();
  return choices.any((m) => m.code == c);
}

/// Choices matching [query] by code, name or colour (all words must match).
List<MaterialChoice> searchMaterials(
  List<MaterialChoice> choices,
  String query,
) {
  final words = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  return [
    for (final m in choices)
      if (words.every(m.searchText.contains)) m,
  ];
}

/// Shown under a typed code that is not in [materialChoices].
const unknownMaterialText = 'مادة غير موجودة في الكتالوج';
