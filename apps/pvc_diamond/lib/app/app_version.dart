import 'package:flutter/services.dart';

/// The app's version. `pubspec.yaml` is the only source: it is bundled as an
/// asset and its `version:` line is read here, the same line Flutter uses for
/// the Windows file version and the Android version name/code.
class AppVersion {
  const AppVersion(this.name, this.build);

  /// `1.0.0`.
  final String name;

  /// The build number after `+` (1 when the line has none).
  final int build;

  /// `1.0.0+1`, written into backups.
  String get full => '$name+$build';

  /// «الإصدار 1.0.0 (بناء 1)».
  String get label => 'الإصدار $name (بناء $build)';

  static final _line = RegExp(
    r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)(?:\+([0-9]+))?\s*$',
    multiLine: true,
  );

  /// Reads the `version:` line of a pubspec. Throws [FormatException] when
  /// there is none, so a broken build is noticed instead of showing `0.0.0`.
  static AppVersion parse(String pubspec) {
    final m = _line.firstMatch(pubspec);
    if (m == null) throw const FormatException('No version in pubspec.yaml');
    return AppVersion(m.group(1)!, int.parse(m.group(2) ?? '1'));
  }

  static Future<AppVersion> load([AssetBundle? bundle]) async =>
      parse(await (bundle ?? rootBundle).loadString('pubspec.yaml'));
}
