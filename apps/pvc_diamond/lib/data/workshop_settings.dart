import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:pvc_engine/pvc_engine.dart';

class WorkshopSettings {
  WorkshopSettings({
    Map<CutMaterial, SawSettings>? saws,
    Map<String, UnitConversion>? conversions,
    this.minimumGlassAreaMm2,
    this.minimumGlassAreaSource = '',
  }) : saws = saws ?? {},
       conversions = conversions ?? {} {
    if (minimumGlassAreaMm2 != null &&
        (minimumGlassAreaMm2! <= 0 ||
            minimumGlassAreaMm2! > 100000000 ||
            minimumGlassAreaSource.trim().isEmpty)) {
      throw ArgumentError('Glass minimum requires positive area and source');
    }
  }
  final int? minimumGlassAreaMm2;
  final String minimumGlassAreaSource;
  final Map<CutMaterial, SawSettings> saws;
  final Map<String, UnitConversion> conversions;
  Map<String, Object?> toJson() => {
    'version': 1,
    if (minimumGlassAreaMm2 != null) 'minimumGlassAreaMm2': minimumGlassAreaMm2,
    if (minimumGlassAreaMm2 != null)
      'minimumGlassAreaSource': minimumGlassAreaSource,
    'saws': [
      for (final kind in CutMaterial.values)
        if (saws[kind] case final s?) s.toJson(),
    ],
    'conversions': [
      for (final code in (conversions.keys.toList()..sort()))
        conversions[code]!.toJson(),
    ],
  };
  factory WorkshopSettings.fromJson(Map<String, Object?> j) {
    if (j['version'] != 1) {
      throw const FormatException('Unsupported workshop settings');
    }
    final saws = [
      for (final s in j['saws'] as List)
        SawSettings.fromJson(Map<String, Object?>.from(s as Map)),
    ];
    final conversions = [
      for (final c in j['conversions'] as List)
        UnitConversion.fromJson(Map<String, Object?>.from(c as Map)),
    ];
    if (saws.map((s) => s.material).toSet().length != saws.length ||
        conversions.map((c) => c.materialCode).toSet().length !=
            conversions.length) {
      throw const FormatException('Duplicate settings');
    }
    return WorkshopSettings(
      minimumGlassAreaMm2: j['minimumGlassAreaMm2'] as int?,
      minimumGlassAreaSource: j['minimumGlassAreaSource'] as String? ?? '',
      saws: {for (final s in saws) s.material: s},
      conversions: {for (final c in conversions) c.materialCode: c},
    );
  }
  static Future<File> file() async => File(
    '${(await getApplicationSupportDirectory()).path}/pvc-workshop-settings.json',
  );
}
