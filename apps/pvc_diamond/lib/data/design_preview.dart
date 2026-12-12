import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:drift/drift.dart' show Variable;

import 'database.dart';
import 'measurement_repository.dart';

/// Profile colours of the coloured preview (release 1.5 item 1). Display
/// only: a colour never changes a cut, a glass size or a price. The two
/// wood laminates are drawn with a procedural grain, never with a picture
/// of any brand's foil.
enum ProfileColour {
  white('أبيض', Color(0xfff6f6f3)),
  anthracite('أنثراسيت RAL 7016', Color(0xff383e42)),
  cream('كريمي', Color(0xffe8dfc8)),
  brown('بني', Color(0xff4f3628)),
  goldenOak('بلوط ذهبي', Color(0xffb47838), grain: Color(0xff7a4718)),
  walnut('جوز', Color(0xff5d3b25), grain: Color(0xff2c180c));

  const ProfileColour(this.label, this.base, {this.grain});
  final String label;
  final Color base;

  /// The darker tone of a wood laminate; `null` for a plain colour.
  final Color? grain;
  bool get isWood => grain != null;
}

/// What is behind the window on the preview.
enum PreviewBackground {
  none('بدون'),
  wall('جدار'),
  photo('صورة البيت');

  const PreviewBackground(this.label);
  final String label;
}

/// Where the window sits on the photo: its centre and its width, as
/// fractions of the photo's width and height (the height follows the
/// window's own proportions).
class PreviewPlacement {
  PreviewPlacement(this.cx, this.cy, this.width) {
    if (![cx, cy, width].every((v) => v.isFinite) ||
        cx < 0 ||
        cx > 1 ||
        cy < 0 ||
        cy > 1 ||
        width < minWidth ||
        width > 1) {
      throw const FormatException('مكان الشباك على الصورة غير صالح.');
    }
  }

  static const minWidth = 0.03;
  static final centred = PreviewPlacement(0.5, 0.5, 0.4);

  final double cx;
  final double cy;
  final double width;

  Map<String, Object?> toJson() => {'cx': cx, 'cy': cy, 'width': width};

  factory PreviewPlacement.fromJson(Object? raw) {
    final j = raw! as Map<String, Object?>;
    if (j.length != 3) throw const FormatException('placement');
    double read(String k) => (j[k]! as num).toDouble();
    return PreviewPlacement(read('cx'), read('cy'), read('width'));
  }

  @override
  bool operator ==(Object other) =>
      other is PreviewPlacement &&
      other.cx == cx &&
      other.cy == cy &&
      other.width == width;

  @override
  int get hashCode => Object.hash(cx, cy, width);
}

/// The display settings of one saved design's coloured preview. Stored
/// next to the design (never inside its snapshot), so the manufacturing
/// data cannot change when the colours do.
class DesignPreview {
  DesignPreview({
    this.inside = ProfileColour.white,
    this.outside = ProfileColour.white,
    this.background = PreviewBackground.wall,
    this.photo,
    this.placement,
  }) {
    if ((photo == null) != (placement == null)) {
      throw const FormatException('صورة البيت بلا مكان للشباك.');
    }
    if (background == PreviewBackground.photo && photo == null) {
      throw const FormatException('اختر صورة البيت أولاً.');
    }
    if (photo != null && !isPhotoName(photo!)) {
      throw const FormatException('اسم الصورة غير صالح.');
    }
  }

  final ProfileColour inside;
  final ProfileColour outside;
  final PreviewBackground background;

  /// The photo file (content-addressed name in the photos folder).
  final String? photo;
  final PreviewPlacement? placement;

  /// Both sides the same colour, or one laminated side.
  bool get sameBothSides => inside == outside;

  DesignPreview copyWith({
    ProfileColour? inside,
    ProfileColour? outside,
    PreviewBackground? background,
    String? photo,
    PreviewPlacement? placement,
  }) => DesignPreview(
    inside: inside ?? this.inside,
    outside: outside ?? this.outside,
    background: background ?? this.background,
    photo: photo ?? this.photo,
    placement: placement ?? this.placement,
  );

  Map<String, Object?> toJson() => {
    'inside': inside.name,
    'outside': outside.name,
    'background': background.name,
    if (photo != null) 'photo': photo,
    if (placement != null) 'placement': placement!.toJson(),
  };

  static const _keys = {
    'inside',
    'outside',
    'background',
    'photo',
    'placement',
  };

  factory DesignPreview.fromJson(Object? raw) {
    final j = raw! as Map<String, Object?>;
    if (j.keys.any((k) => !_keys.contains(k))) {
      throw const FormatException('Unknown preview field');
    }
    return DesignPreview(
      inside: ProfileColour.values.byName(j['inside']! as String),
      outside: ProfileColour.values.byName(j['outside']! as String),
      background: PreviewBackground.values.byName(j['background']! as String),
      photo: j['photo'] as String?,
      placement: j['placement'] == null
          ? null
          : PreviewPlacement.fromJson(j['placement']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DesignPreview &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// The preview colours an order quote freezes per item (field
/// `previewItem<i>`), so an issued quote prints the same colours later.
String previewFieldKey(int index) => 'previewItem$index';
const colourPreviewsKey = 'colourPreviews';

/// Reads one frozen `previewItem<i>` field; white on a plain wall when it
/// is missing or unreadable (an older quote).
DesignPreview previewFromField(String? raw) {
  if (raw == null) return DesignPreview();
  try {
    return DesignPreview.fromJson(jsonDecode(raw));
  } on Object {
    return DesignPreview();
  }
}

/// Stored preview settings of each saved design (raw SQL table
/// `design_previews`, schema 9). Deleting a design deletes its settings.
/// The background photo stays on the device: it is never sent anywhere,
/// only copied into backups like the measurement photos.
class DesignPreviewRepository {
  DesignPreviewRepository(this.db, {this.photos, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final AppDatabase db;

  /// The photos folder shared with the measurement sheets.
  final Directory? photos;
  final DateTime Function() _clock;

  static Future<void> createTable(AppDatabase db) => db.customStatement(
    'CREATE TABLE IF NOT EXISTS design_previews ('
    'design_id INTEGER PRIMARY KEY REFERENCES saved_designs(id) '
    'ON DELETE CASCADE, '
    'json TEXT NOT NULL, '
    'updated_at INTEGER NOT NULL)',
  );

  MeasurementRepository get _photoStore =>
      MeasurementRepository(db, photos: photos);

  /// The colours the owner saved for [designId], or null when none were
  /// chosen (the white default is for the picture only, never for buying
  /// accessories in a colour).
  Future<DesignPreview?> saved(int designId) async {
    final row = await db
        .customSelect(
          'SELECT json FROM design_previews WHERE design_id = ?',
          variables: [Variable.withInt(designId)],
        )
        .getSingleOrNull();
    if (row == null) return null;
    return DesignPreview.fromJson(jsonDecode(row.read<String>('json')));
  }

  /// The saved settings, or the defaults (white, plain wall).
  Future<DesignPreview> load(int designId) async {
    final row = await db
        .customSelect(
          'SELECT json FROM design_previews WHERE design_id = ?',
          variables: [Variable.withInt(designId)],
        )
        .getSingleOrNull();
    if (row == null) return DesignPreview();
    return DesignPreview.fromJson(jsonDecode(row.read<String>('json')));
  }

  Future<void> save(int designId, DesignPreview preview) async {
    final exists = await db
        .customSelect(
          'SELECT 1 FROM saved_designs WHERE id = ?',
          variables: [Variable.withInt(designId)],
        )
        .getSingleOrNull();
    if (exists == null) throw const FormatException('التصميم غير موجود.');
    await db.customStatement(
      'INSERT INTO design_previews (design_id, json, updated_at) '
      'VALUES (?, ?, ?) ON CONFLICT(design_id) DO UPDATE SET '
      'json = excluded.json, updated_at = excluded.updated_at',
      [designId, jsonEncode(preview.toJson()), _clock().millisecondsSinceEpoch],
    );
  }

  /// Copies a picked photo into the photos folder (same rules as a
  /// measurement photo: JPG/PNG/WEBP/HEIC, at most 2 MB).
  Future<String> addPhoto(File source) => _photoStore.addPhoto(source);

  File? photoFile(String name) => _photoStore.photoFile(name);

  /// Photos of the measurement-sheet lines that became this design.
  Future<List<String>> measurementPhotos(int designId) async {
    final out = <String>[];
    for (final s in await _photoStore.sheets()) {
      for (final l in s.lines) {
        if (l.designId != designId) continue;
        for (final n in l.photos) {
          if (!out.contains(n)) out.add(n);
        }
      }
    }
    return out;
  }

  // ------------------------------------------------------------------ backup

  Future<Map<String, Object?>> exportRows() async {
    final rows = await db
        .customSelect('SELECT * FROM design_previews ORDER BY design_id')
        .get();
    final photoData = <String, String>{};
    final settings = <Map<String, Object?>>[];
    for (final r in rows) {
      final data = jsonDecode(r.read<String>('json')) as Map<String, Object?>;
      final preview = DesignPreview.fromJson(data);
      var stored = preview;
      if (preview.photo case final name?) {
        final f = photoFile(name);
        if (f != null && await f.exists()) {
          photoData[name] = base64Encode(await f.readAsBytes());
        } else {
          // The file is gone: keep the colours, drop the photo.
          stored = DesignPreview(
            inside: preview.inside,
            outside: preview.outside,
            background: preview.background == PreviewBackground.photo
                ? PreviewBackground.wall
                : preview.background,
          );
        }
      }
      settings.add({
        'designId': r.read<int>('design_id'),
        'data': stored.toJson(),
        'updatedAt': r.read<int>('updated_at'),
      });
    }
    return {'settings': settings, 'photos': photoData};
  }

  /// Strictly parses [raw] from [exportRows]. Throws [FormatException].
  static PreviewRows parseRows(Object? raw, {required Set<int> designIds}) {
    try {
      final j = raw! as Map<String, Object?>;
      if (j.length != 2) throw const FormatException('keys');
      final photoBytes = <String, Uint8List>{};
      for (final MapEntry(:key, :value)
          in (j['photos']! as Map<String, Object?>).entries) {
        photoBytes[key] = checkedPhoto(key, value! as String);
      }
      final seen = <int>{};
      final referenced = <String>{};
      final rows = <(int, String, int)>[];
      for (final s in j['settings']! as List) {
        final m = s! as Map<String, Object?>;
        if (m.length != 3) throw const FormatException('row keys');
        final id = m['designId']! as int;
        if (!designIds.contains(id) || !seen.add(id)) {
          throw const FormatException('design');
        }
        final preview = DesignPreview.fromJson(m['data']);
        if (preview.photo case final name?) {
          if (!photoBytes.containsKey(name)) {
            throw const FormatException('missing photo');
          }
          referenced.add(name);
        }
        rows.add((id, jsonEncode(preview.toJson()), m['updatedAt']! as int));
      }
      if (photoBytes.keys.any((k) => !referenced.contains(k))) {
        throw const FormatException('unreferenced photo');
      }
      return PreviewRows(rows, photoBytes);
    } catch (_) {
      throw const FormatException('بيانات المعاينة الملوّنة غير صالحة.');
    }
  }

  Future<void> writePhotos(PreviewRows rows) async {
    for (final MapEntry(:key, :value) in rows.photos.entries) {
      await _photoStore.writePhotoBytes(key, value);
    }
  }

  Future<void> clear() => db.customStatement('DELETE FROM design_previews');

  Future<void> insertRows(PreviewRows rows) async {
    for (final (id, json, updated) in rows.settings) {
      await db.customInsert(
        'INSERT INTO design_previews (design_id, json, updated_at) '
        'VALUES (?, ?, ?)',
        variables: [
          Variable.withInt(id),
          Variable.withString(json),
          Variable.withInt(updated),
        ],
      );
    }
  }

  Future<bool> isEmpty() async =>
      (await db
              .customSelect('SELECT COUNT(*) AS n FROM design_previews')
              .getSingle())
          .read<int>('n') ==
      0;
}

class PreviewRows {
  const PreviewRows(this.settings, this.photos);

  /// (design id, settings JSON, updated at in ms).
  final List<(int, String, int)> settings;
  final Map<String, Uint8List> photos;
}
