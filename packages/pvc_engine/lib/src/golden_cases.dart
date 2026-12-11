import 'dart:convert';

import 'calculation.dart';
import 'experimental_fixtures.dart';
import 'grid.dart';
import 'models.dart';
import 'system_definition.dart';

/// Golden cases: a real (or reference) window as it was actually cut,
/// compared piece by piece with what the engine calculates.
///
/// A case is a strict, versioned JSON document (see [GoldenCase.fromJson]
/// and docs/golden-cases.md). Loading never guesses: unknown keys, wrong
/// types, fractional or non-positive millimetres are refused with an Arabic
/// [FormatException]. Comparing never invents a number: when the engine
/// cannot calculate the case, the report says «غير مدعوم» and why.
///
/// This module is pure Dart: it parses a JSON string and never touches the
/// filesystem. Reading files is done by `bin/golden.dart`.

/// Format tag and current format version of a golden-case document.
const goldenCaseFormat = 'pvc-diamond-golden-case';
const goldenCaseFormatVersion = 1;

/// Upper bound for any millimetre value in a case (100 m).
const _maxMm = 100000;

/// Upper bound for any quantity in a case.
const _maxQuantity = 10000;

/// What the case describes. Only windows have a calculation path today.
enum GoldenProduct { window, door }

/// Where the expected numbers came from.
enum GoldenSourceKind { workshop, catalogue, referenceDocument }

/// How far the expected numbers are trusted.
///
/// [experimental] is for cases derived from reference documents or
/// arithmetic; it must never be presented as a verified example.
enum GoldenEvidence { experimental, catalogueVerified, workshopVerified }

/// Arabic name of an evidence level, for reports.
String goldenEvidenceLabelAr(GoldenEvidence e) => switch (e) {
  GoldenEvidence.experimental => 'تجريبي',
  GoldenEvidence.catalogueVerified => 'موثّق بالكتالوج',
  GoldenEvidence.workshopVerified => 'متحقق بالورشة',
};

/// Arabic name of a piece role, for reports.
String pieceRoleLabelAr(PieceRole r) => switch (r) {
  PieceRole.frame => 'حلق',
  PieceRole.sash => 'ضلفة',
  PieceRole.mullion => 'قاطع',
};

final class GoldenCaseSource {
  const GoldenCaseSource({
    required this.kind,
    required this.name,
    required this.page,
  });

  final GoldenSourceKind kind;

  /// Workshop name, catalogue title or document title.
  final String name;

  /// Page reference in the catalogue/document, if any.
  final String? page;
}

/// One cell of the design, top to bottom inside its column.
final class GoldenCaseRow {
  const GoldenCaseRow({required this.heightMm, required this.opening});
  final int heightMm;
  final OpeningMode opening;
}

/// One column of the design, left to right.
final class GoldenCaseColumn {
  GoldenCaseColumn({required this.widthMm, required List<GoldenCaseRow> rows})
    : rows = List.unmodifiable(rows);
  final int widthMm;
  final List<GoldenCaseRow> rows;
}

/// One group of identical profile pieces as cut by the saw.
///
/// [lengthMm] is the CUT length (what was measured on the cut piece).
/// [quantity] is per window. Axis is not recorded: a cut list does not
/// say whether a piece ends up horizontal or vertical.
final class GoldenCasePiece {
  const GoldenCasePiece({
    required this.role,
    required this.lengthMm,
    required this.startAngle,
    required this.endAngle,
    required this.quantity,
  });

  final PieceRole role;
  final int lengthMm;
  final int startAngle;
  final int endAngle;
  final int quantity;
}

/// One group of identical glass panes, width × height as in the drawing.
final class GoldenCaseGlass {
  const GoldenCaseGlass({
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
  });

  final int widthMm;
  final int heightMm;
  final int quantity;
}

/// A validated golden case. Build it with [GoldenCase.fromJson] or
/// [parseGoldenCase]; the constructor is private so every case is checked.
final class GoldenCase {
  GoldenCase._({
    required this.id,
    required this.product,
    required this.systemId,
    required this.systemVersion,
    required this.source,
    required this.evidence,
    required this.widthMm,
    required this.heightMm,
    required List<GoldenCaseColumn> columns,
    required List<GoldenCasePiece> expectedPieces,
    required List<GoldenCaseGlass> expectedGlass,
    required this.note,
  }) : columns = List.unmodifiable(columns),
       expectedPieces = List.unmodifiable(expectedPieces),
       expectedGlass = List.unmodifiable(expectedGlass);

  final String id;
  final GoldenProduct product;
  final String systemId;
  final String systemVersion;
  final GoldenCaseSource source;
  final GoldenEvidence evidence;
  final int widthMm;
  final int heightMm;
  final List<GoldenCaseColumn> columns;
  final List<GoldenCasePiece> expectedPieces;
  final List<GoldenCaseGlass> expectedGlass;
  final String? note;

  /// Strict loader for format version [goldenCaseFormatVersion].
  /// Throws [FormatException] with an Arabic message naming the field.
  static GoldenCase fromJson(Object? json) => _CaseReader().read(json);

  Map<String, Object?> toJson() => {
    'format': goldenCaseFormat,
    'formatVersion': goldenCaseFormatVersion,
    'id': id,
    'product': product.name,
    'system': {'id': systemId, 'version': systemVersion},
    'source': {
      'kind': source.kind.name,
      'name': source.name,
      'page': ?source.page,
    },
    'evidence': evidence.name,
    'design': {
      'widthMm': widthMm,
      'heightMm': heightMm,
      'columns': [
        for (final c in columns)
          {
            'widthMm': c.widthMm,
            'rows': [
              for (final r in c.rows)
                {'heightMm': r.heightMm, 'opening': r.opening.name},
            ],
          },
      ],
    },
    'expectedPieces': [
      for (final p in expectedPieces)
        {
          'role': p.role.name,
          'lengthMm': p.lengthMm,
          'startAngle': p.startAngle,
          'endAngle': p.endAngle,
          'quantity': p.quantity,
        },
    ],
    'expectedGlass': [
      for (final g in expectedGlass)
        {'widthMm': g.widthMm, 'heightMm': g.heightMm, 'quantity': g.quantity},
    ],
    'note': ?note,
  };
}

/// Parses a golden-case JSON document. Throws [FormatException] (Arabic).
GoldenCase parseGoldenCase(String text) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException catch (e) {
    throw FormatException('الملف ليس JSON صالحاً: ${e.message}');
  }
  return GoldenCase.fromJson(decoded);
}

// ------------------------------------------------------------------ loader

final class _CaseReader {
  Never _fail(String path, String why) =>
      throw FormatException('حالة ذهبية غير صالحة: «$path» $why');

  Map<String, Object?> _object(
    Object? v,
    String path, {
    required Set<String> required,
    Set<String> optional = const {},
  }) {
    if (v is! Map<String, Object?>) {
      _fail(path.isEmpty ? 'الجذر' : path, 'يجب أن يكون كائناً {}.');
    }
    for (final k in v.keys) {
      if (!required.contains(k) && !optional.contains(k)) {
        _fail(path.isEmpty ? k : '$path.$k', 'مفتاح غير معروف.');
      }
    }
    for (final k in required) {
      if (!v.containsKey(k)) {
        _fail(path.isEmpty ? k : '$path.$k', 'حقل مطلوب مفقود.');
      }
    }
    return v;
  }

  String _string(Object? v, String path) {
    if (v is! String) _fail(path, 'يجب أن يكون نصاً.');
    if (v.trim().isEmpty) _fail(path, 'لا يجوز أن يكون فارغاً.');
    if (v.length > 500) _fail(path, 'أطول من 500 حرف.');
    return v;
  }

  int _int(Object? v, String path, {required int min, required int max}) {
    if (v is! int) {
      if (v is num) {
        _fail(path, 'يجب أن يكون عدداً صحيحاً بلا كسور (القيمة $v).');
      }
      _fail(path, 'يجب أن يكون عدداً صحيحاً.');
    }
    if (v < min || v > max) {
      if (v <= 0 && min > 0) _fail(path, 'يجب أن يكون موجباً (القيمة $v).');
      _fail(path, 'خارج المجال $min..$max (القيمة $v).');
    }
    return v;
  }

  int _mm(Object? v, String path) => _int(v, path, min: 1, max: _maxMm);
  int _qty(Object? v, String path) => _int(v, path, min: 1, max: _maxQuantity);

  T _enum<T extends Enum>(List<T> values, Object? v, String path) {
    if (v is! String) _fail(path, 'يجب أن يكون نصاً.');
    for (final e in values) {
      if (e.name == v) return e;
    }
    _fail(
      path,
      'قيمة غير معروفة «$v»؛ المسموح: ${values.map((e) => e.name).join('، ')}.',
    );
  }

  List<Object?> _list(Object? v, String path, {required bool nonEmpty}) {
    if (v is! List<Object?>) _fail(path, 'يجب أن يكون قائمة [].');
    if (nonEmpty && v.isEmpty) _fail(path, 'لا يجوز أن تكون القائمة فارغة.');
    return v;
  }

  GoldenCase read(Object? json) {
    final root = _object(
      json,
      '',
      required: {
        'format',
        'formatVersion',
        'id',
        'product',
        'system',
        'source',
        'evidence',
        'design',
        'expectedPieces',
        'expectedGlass',
      },
      optional: {'note'},
    );
    if (root['format'] != goldenCaseFormat) {
      _fail('format', 'يجب أن يكون «$goldenCaseFormat».');
    }
    final version = root['formatVersion'];
    if (version is! int) _fail('formatVersion', 'يجب أن يكون عدداً صحيحاً.');
    if (version != goldenCaseFormatVersion) {
      _fail(
        'formatVersion',
        'الإصدار $version غير مدعوم؛ المدعوم $goldenCaseFormatVersion فقط.',
      );
    }

    final id = _string(root['id'], 'id');
    if (!RegExp(r'^[A-Za-z0-9_.-]{1,100}$').hasMatch(id)) {
      _fail('id', 'يُسمح فقط بالحروف اللاتينية والأرقام و _ . - (حتى 100).');
    }
    final product = _enum(GoldenProduct.values, root['product'], 'product');

    final sys = _object(root['system'], 'system', required: {'id', 'version'});
    final systemId = _string(sys['id'], 'system.id');
    final systemVersion = _string(sys['version'], 'system.version');

    final src = _object(
      root['source'],
      'source',
      required: {'kind', 'name'},
      optional: {'page'},
    );
    final kind = _enum(GoldenSourceKind.values, src['kind'], 'source.kind');
    final sourceName = _string(src['name'], 'source.name');
    final page = src['page'] == null
        ? null
        : _string(src['page'], 'source.page');

    final evidence = _enum(GoldenEvidence.values, root['evidence'], 'evidence');
    if (evidence == GoldenEvidence.workshopVerified &&
        kind != GoldenSourceKind.workshop) {
      _fail(
        'evidence',
        'workshopVerified يتطلب أن يكون source.kind = workshop.',
      );
    }
    if (evidence == GoldenEvidence.catalogueVerified &&
        kind != GoldenSourceKind.catalogue) {
      _fail(
        'evidence',
        'catalogueVerified يتطلب أن يكون source.kind = catalogue.',
      );
    }

    final design = _object(
      root['design'],
      'design',
      required: {'widthMm', 'heightMm', 'columns'},
    );
    final width = _mm(design['widthMm'], 'design.widthMm');
    final height = _mm(design['heightMm'], 'design.heightMm');
    final rawColumns = _list(
      design['columns'],
      'design.columns',
      nonEmpty: true,
    );
    final columns = <GoldenCaseColumn>[];
    for (final (ci, rawColumn) in rawColumns.indexed) {
      final cp = 'design.columns[$ci]';
      final c = _object(rawColumn, cp, required: {'widthMm', 'rows'});
      final cw = _mm(c['widthMm'], '$cp.widthMm');
      final rawRows = _list(c['rows'], '$cp.rows', nonEmpty: true);
      final rows = <GoldenCaseRow>[];
      for (final (ri, rawRow) in rawRows.indexed) {
        final rp = '$cp.rows[$ri]';
        final r = _object(rawRow, rp, required: {'heightMm', 'opening'});
        rows.add(
          GoldenCaseRow(
            heightMm: _mm(r['heightMm'], '$rp.heightMm'),
            opening: _enum(OpeningMode.values, r['opening'], '$rp.opening'),
          ),
        );
      }
      final rowSum = rows.fold(0, (s, r) => s + r.heightMm);
      if (rowSum != height) {
        _fail(
          '$cp.rows',
          'مجموع ارتفاعات الصفوف $rowSum مم لا يساوي الارتفاع $height مم.',
        );
      }
      columns.add(GoldenCaseColumn(widthMm: cw, rows: rows));
    }
    final colSum = columns.fold(0, (s, c) => s + c.widthMm);
    if (colSum != width) {
      _fail(
        'design.columns',
        'مجموع عروض الأعمدة $colSum مم لا يساوي العرض $width مم.',
      );
    }

    final rawPieces = _list(
      root['expectedPieces'],
      'expectedPieces',
      nonEmpty: true,
    );
    final pieces = <GoldenCasePiece>[];
    for (final (i, raw) in rawPieces.indexed) {
      final p = 'expectedPieces[$i]';
      final o = _object(
        raw,
        p,
        required: {'role', 'lengthMm', 'startAngle', 'endAngle', 'quantity'},
      );
      pieces.add(
        GoldenCasePiece(
          role: _enum(PieceRole.values, o['role'], '$p.role'),
          lengthMm: _mm(o['lengthMm'], '$p.lengthMm'),
          startAngle: _int(o['startAngle'], '$p.startAngle', min: 1, max: 90),
          endAngle: _int(o['endAngle'], '$p.endAngle', min: 1, max: 90),
          quantity: _qty(o['quantity'], '$p.quantity'),
        ),
      );
    }

    final rawGlass = _list(
      root['expectedGlass'],
      'expectedGlass',
      nonEmpty: false,
    );
    final glass = <GoldenCaseGlass>[];
    for (final (i, raw) in rawGlass.indexed) {
      final p = 'expectedGlass[$i]';
      final o = _object(raw, p, required: {'widthMm', 'heightMm', 'quantity'});
      glass.add(
        GoldenCaseGlass(
          widthMm: _mm(o['widthMm'], '$p.widthMm'),
          heightMm: _mm(o['heightMm'], '$p.heightMm'),
          quantity: _qty(o['quantity'], '$p.quantity'),
        ),
      );
    }

    String? note;
    if (root.containsKey('note') && root['note'] != null) {
      final n = root['note'];
      if (n is! String) _fail('note', 'يجب أن يكون نصاً.');
      if (n.length > 2000) _fail('note', 'أطول من 2000 حرف.');
      note = n;
    }

    return GoldenCase._(
      id: id,
      product: product,
      systemId: systemId,
      systemVersion: systemVersion,
      source: GoldenCaseSource(kind: kind, name: sourceName, page: page),
      evidence: evidence,
      widthMm: width,
      heightMm: height,
      columns: columns,
      expectedPieces: pieces,
      expectedGlass: glass,
      note: note,
    );
  }
}

// -------------------------------------------------------------- comparison

enum GoldenStatus {
  /// Every piece and pane equals the engine's output.
  match,

  /// The engine calculated the case and something differs.
  mismatch,

  /// The engine cannot calculate this case; nothing was compared.
  unsupported,
}

enum PieceDiffKind { same, length, angle, lengthAndAngle, missing, extra }

/// One row of the piece comparison, covering [quantity] identical pieces.
///
/// `missing`: expected but the engine has no such piece (actual is null).
/// `extra`: the engine produces it but the case does not list it.
final class GoldenPieceDiff {
  const GoldenPieceDiff({
    required this.role,
    required this.kind,
    required this.quantity,
    required this.expectedLengthMm,
    required this.actualLengthMm,
    required this.expectedAngles,
    required this.actualAngles,
  });

  final PieceRole role;
  final PieceDiffKind kind;
  final int quantity;
  final int? expectedLengthMm;
  final int? actualLengthMm;
  final (int, int)? expectedAngles;
  final (int, int)? actualAngles;

  /// Engine minus expected, in mm; null for missing/extra rows.
  int? get differenceMm => expectedLengthMm == null || actualLengthMm == null
      ? null
      : actualLengthMm! - expectedLengthMm!;
}

enum GlassDiffKind { same, size, missing, extra }

/// One row of the glass comparison, covering [quantity] identical panes.
final class GoldenGlassDiff {
  const GoldenGlassDiff({
    required this.kind,
    required this.quantity,
    required this.expectedWidthMm,
    required this.expectedHeightMm,
    required this.actualWidthMm,
    required this.actualHeightMm,
  });

  final GlassDiffKind kind;
  final int quantity;
  final int? expectedWidthMm;
  final int? expectedHeightMm;
  final int? actualWidthMm;
  final int? actualHeightMm;

  int? get widthDifferenceMm => expectedWidthMm == null || actualWidthMm == null
      ? null
      : actualWidthMm! - expectedWidthMm!;
  int? get heightDifferenceMm =>
      expectedHeightMm == null || actualHeightMm == null
      ? null
      : actualHeightMm! - expectedHeightMm!;
}

/// Result of comparing one case with the engine.
final class GoldenCaseReport {
  GoldenCaseReport._({
    required this.goldenCase,
    required this.status,
    required this.unsupportedReasonAr,
    required List<GoldenPieceDiff> pieces,
    required List<GoldenGlassDiff> glass,
  }) : pieces = List.unmodifiable(pieces),
       glass = List.unmodifiable(glass);

  final GoldenCase goldenCase;
  final GoldenStatus status;

  /// Why the engine could not calculate the case (Arabic); null otherwise.
  final String? unsupportedReasonAr;
  final List<GoldenPieceDiff> pieces;
  final List<GoldenGlassDiff> glass;

  bool get matched => status == GoldenStatus.match;

  Iterable<GoldenPieceDiff> get pieceProblems =>
      pieces.where((d) => d.kind != PieceDiffKind.same);
  Iterable<GoldenGlassDiff> get glassProblems =>
      glass.where((d) => d.kind != GlassDiffKind.same);

  /// Multi-line Arabic report. The first line is a one-line verdict.
  String toArabicText() {
    final c = goldenCase;
    final b = StringBuffer()
      ..writeln(
        '${c.id}: ${switch (status) {
          GoldenStatus.match => 'مطابقة',
          GoldenStatus.mismatch => 'مختلفة',
          GoldenStatus.unsupported => 'غير مدعوم',
        }} '
        '(${goldenEvidenceLabelAr(c.evidence)}، ${c.systemId}@${c.systemVersion})',
      );
    if (status == GoldenStatus.unsupported) {
      b.writeln('  السبب: $unsupportedReasonAr');
      return b.toString();
    }
    for (final d in pieceProblems) {
      final role = pieceRoleLabelAr(d.role);
      String ang((int, int)? a) => a == null ? '' : ' (${a.$1}°/${a.$2}°)';
      b.writeln(switch (d.kind) {
        PieceDiffKind.missing =>
          '  قطعة ناقصة: $role ${d.expectedLengthMm} مم'
              '${ang(d.expectedAngles)} × ${d.quantity} — المحرك لا ينتجها',
        PieceDiffKind.extra =>
          '  قطعة زائدة: $role ${d.actualLengthMm} مم'
              '${ang(d.actualAngles)} × ${d.quantity} — ليست في الحالة',
        _ =>
          '  فرق: $role متوقع ${d.expectedLengthMm} مم${ang(d.expectedAngles)}'
              '، المحرك ${d.actualLengthMm} مم${ang(d.actualAngles)}'
              '، الفرق ${_signed(d.differenceMm!)} مم × ${d.quantity}',
      });
    }
    for (final d in glassProblems) {
      b.writeln(switch (d.kind) {
        GlassDiffKind.missing =>
          '  زجاج ناقص: ${d.expectedWidthMm} × ${d.expectedHeightMm} مم'
              ' × ${d.quantity} — المحرك لا ينتجه',
        GlassDiffKind.extra =>
          '  زجاج زائد: ${d.actualWidthMm} × ${d.actualHeightMm} مم'
              ' × ${d.quantity} — ليس في الحالة',
        _ =>
          '  فرق زجاج: متوقع ${d.expectedWidthMm} × ${d.expectedHeightMm}'
              '، المحرك ${d.actualWidthMm} × ${d.actualHeightMm}'
              '، الفرق ${_signed(d.widthDifferenceMm!)} × '
              '${_signed(d.heightDifferenceMm!)} مم × ${d.quantity}',
      });
    }
    return b.toString();
  }
}

String _signed(int v) => v > 0 ? '+$v' : '$v';

/// Finds the system definition for a case's system reference.
typedef GoldenSystemResolver =
    SystemDefinition? Function(String id, String version);

/// Systems the engine ships with (experimental only).
SystemDefinition? builtInGoldenSystem(String id, String version) {
  for (final s in [experimentalAtlantik750]) {
    if (s.reference.id == id && s.reference.version == version) return s;
  }
  return null;
}

/// Compares [goldenCase] with the engine's calculation.
///
/// Windows go through [calculateGridWindow]. Doors have no calculation path
/// in the engine yet and are reported unsupported, as is any case the
/// engine rejects. Pieces are compared by role and cut length (all axes
/// together), with quantities per window; glass by width × height.
GoldenCaseReport compareGoldenCase(
  GoldenCase goldenCase, {
  GoldenSystemResolver resolveSystem = builtInGoldenSystem,
}) {
  GoldenCaseReport unsupported(String why) => GoldenCaseReport._(
    goldenCase: goldenCase,
    status: GoldenStatus.unsupported,
    unsupportedReasonAr: why,
    pieces: const [],
    glass: const [],
  );

  if (goldenCase.product == GoldenProduct.door) {
    return unsupported('المحرك لا يملك مسار حساب للأبواب بعد.');
  }
  final system = resolveSystem(goldenCase.systemId, goldenCase.systemVersion);
  if (system == null) {
    return unsupported(
      'النظام ${goldenCase.systemId}@${goldenCase.systemVersion} '
      'غير معروف للمحرك.',
    );
  }

  final GridWindowCalculation calc;
  try {
    calc = calculateGridWindow(
      GridWindowDesign(
        widthMm: goldenCase.widthMm,
        heightMm: goldenCase.heightMm,
        quantity: 1,
        system: system.reference,
        columns: [
          for (final c in goldenCase.columns)
            GridColumn(
              widthMm: c.widthMm,
              rows: [
                for (final r in c.rows)
                  GridRow(heightMm: r.heightMm, opening: r.opening),
              ],
            ),
        ],
      ),
      system,
    );
  } on EngineRejection catch (e) {
    final why = switch (e.reason) {
      RejectionReason.unsupportedOpening =>
        'نوع فتح أو زجاج ثابت لا يملك النظام معادلته',
      RejectionReason.unsupportedGeometry => 'هندسة زوايا لا يحسبها المحرك',
      RejectionReason.tooSmall => 'مقاس أصغر من الخصومات',
      RejectionReason.systemMismatch => 'عدم تطابق النظام',
    };
    return unsupported('$why (${e.message})');
  }

  final actualPieces = [
    for (final p in calc.pieces)
      GoldenCasePiece(
        role: p.role,
        lengthMm: p.cutLengthMm,
        startAngle: p.startAngleDegrees,
        endAngle: p.endAngleDegrees,
        quantity: p.quantityPerWindow,
      ),
  ];
  final actualGlass = [
    for (final g in calc.glass)
      GoldenCaseGlass(
        widthMm: g.widthMm,
        heightMm: g.heightMm,
        quantity: g.quantityPerWindow,
      ),
  ];

  final pieceDiffs = <GoldenPieceDiff>[
    for (final role in PieceRole.values)
      ..._comparePieces(
        role,
        goldenCase.expectedPieces.where((p) => p.role == role),
        actualPieces.where((p) => p.role == role),
      ),
  ];
  final glassDiffs = _compareGlass(goldenCase.expectedGlass, actualGlass);
  final ok =
      pieceDiffs.every((d) => d.kind == PieceDiffKind.same) &&
      glassDiffs.every((d) => d.kind == GlassDiffKind.same);
  return GoldenCaseReport._(
    goldenCase: goldenCase,
    status: ok ? GoldenStatus.match : GoldenStatus.mismatch,
    unsupportedReasonAr: null,
    pieces: pieceDiffs,
    glass: glassDiffs,
  );
}

/// Angles are compared as an unordered pair (a 45°/90° piece is the same
/// piece turned round as a 90°/45° one).
(int, int) _angles(int a, int b) => a <= b ? (a, b) : (b, a);

typedef _Unit = (int length, (int, int) angles);

/// Expands groups into single pieces, removes exact matches, then pairs the
/// rest longest-with-longest. Unpaired pieces are missing or extra.
List<GoldenPieceDiff> _comparePieces(
  PieceRole role,
  Iterable<GoldenCasePiece> expected,
  Iterable<GoldenCasePiece> actual,
) {
  List<_Unit> expand(Iterable<GoldenCasePiece> ps) => [
    for (final p in ps)
      for (var i = 0; i < p.quantity; i++)
        (p.lengthMm, _angles(p.startAngle, p.endAngle)),
  ];
  int byLength(_Unit a, _Unit b) {
    final l = b.$1.compareTo(a.$1);
    if (l != 0) return l;
    final s = a.$2.$1.compareTo(b.$2.$1);
    return s != 0 ? s : a.$2.$2.compareTo(b.$2.$2);
  }

  final e = expand(expected)..sort(byLength);
  final a = expand(actual)..sort(byLength);
  final rows = <(_Unit?, _Unit?)>[];
  final restA = [...a];
  final restE = <_Unit>[];
  for (final u in e) {
    final i = restA.indexOf(u);
    if (i >= 0) {
      rows.add((u, restA.removeAt(i)));
    } else {
      restE.add(u);
    }
  }
  final paired = restE.length < restA.length ? restE.length : restA.length;
  for (var i = 0; i < paired; i++) {
    rows.add((restE[i], restA[i]));
  }
  for (final u in restE.skip(paired)) {
    rows.add((u, null));
  }
  for (final u in restA.skip(paired)) {
    rows.add((null, u));
  }

  // Group identical rows back together, keeping first-seen order.
  final counts = <(_Unit?, _Unit?), int>{};
  for (final r in rows) {
    counts.update(r, (v) => v + 1, ifAbsent: () => 1);
  }
  return [
    for (final MapEntry(key: (ex, ac), value: n) in counts.entries)
      GoldenPieceDiff(
        role: role,
        quantity: n,
        expectedLengthMm: ex?.$1,
        actualLengthMm: ac?.$1,
        expectedAngles: ex?.$2,
        actualAngles: ac?.$2,
        kind: switch ((ex, ac)) {
          (null, _) => PieceDiffKind.extra,
          (_, null) => PieceDiffKind.missing,
          (final x?, final y?) when x == y => PieceDiffKind.same,
          (final x?, final y?) when x.$2 == y.$2 => PieceDiffKind.length,
          (final x?, final y?) when x.$1 == y.$1 => PieceDiffKind.angle,
          _ => PieceDiffKind.lengthAndAngle,
        },
      ),
  ];
}

typedef _Pane = (int width, int height);

List<GoldenGlassDiff> _compareGlass(
  List<GoldenCaseGlass> expected,
  List<GoldenCaseGlass> actual,
) {
  List<_Pane> expand(List<GoldenCaseGlass> gs) => [
    for (final g in gs)
      for (var i = 0; i < g.quantity; i++) (g.widthMm, g.heightMm),
  ];
  int order(_Pane x, _Pane y) {
    final w = y.$1.compareTo(x.$1);
    return w != 0 ? w : y.$2.compareTo(x.$2);
  }

  final e = expand(expected)..sort(order);
  final restA = expand(actual)..sort(order);
  final rows = <(_Pane?, _Pane?)>[];
  final restE = <_Pane>[];
  for (final u in e) {
    final i = restA.indexOf(u);
    if (i >= 0) {
      rows.add((u, restA.removeAt(i)));
    } else {
      restE.add(u);
    }
  }
  final paired = restE.length < restA.length ? restE.length : restA.length;
  for (var i = 0; i < paired; i++) {
    rows.add((restE[i], restA[i]));
  }
  for (final u in restE.skip(paired)) {
    rows.add((u, null));
  }
  for (final u in restA.skip(paired)) {
    rows.add((null, u));
  }
  final counts = <(_Pane?, _Pane?), int>{};
  for (final r in rows) {
    counts.update(r, (v) => v + 1, ifAbsent: () => 1);
  }
  return [
    for (final MapEntry(key: (ex, ac), value: n) in counts.entries)
      GoldenGlassDiff(
        quantity: n,
        expectedWidthMm: ex?.$1,
        expectedHeightMm: ex?.$2,
        actualWidthMm: ac?.$1,
        actualHeightMm: ac?.$2,
        kind: switch ((ex, ac)) {
          (null, _) => GlassDiffKind.extra,
          (_, null) => GlassDiffKind.missing,
          (final x?, final y?) when x == y => GlassDiffKind.same,
          _ => GlassDiffKind.size,
        },
      ),
  ];
}
