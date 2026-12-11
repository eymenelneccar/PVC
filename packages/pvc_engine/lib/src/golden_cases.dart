import 'dart:convert';

import 'calculation.dart';
import 'door.dart';
import 'experimental_fixtures.dart';
import 'formula.dart' show MillimetrePolicy;
import 'formula_calculation.dart';
import 'grid.dart';
import 'models.dart';
import 'shapes.dart';
import 'shutter.dart';
import 'sliding.dart';
import 'system_definition.dart';

/// Golden cases: a real (or reference) window, door, sliding window or
/// roller shutter as it was actually cut, compared piece by piece with what
/// the engine calculates.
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

/// What the case describes, and so which engine path calculates it:
/// [window] → `calculateGridWindow`, [door] → `calculateDoor`,
/// [sliding] → `calculateSlidingWindow`, [rollerShutter] → `calculateShutter`,
/// [shapedFrame] → `calculateShapedFrame` (special-shape outer frame, W2.3).
enum GoldenProduct { window, door, sliding, rollerShutter, shapedFrame }

/// Kind of piece in a case. The first three are the window roles; a door
/// adds its [threshold]; a roller shutter has its own five parts.
enum GoldenPart {
  frame,
  sash,
  mullion,
  threshold,
  guideRail,
  boxProfile,
  axle,
  slat,
  bottomSlat,
}

/// Parts a case of [product] may list.
Set<GoldenPart> goldenPartsFor(GoldenProduct product) => switch (product) {
  GoldenProduct.window => {
    GoldenPart.frame,
    GoldenPart.sash,
    GoldenPart.mullion,
  },
  GoldenProduct.door => {
    GoldenPart.frame,
    GoldenPart.sash,
    GoldenPart.mullion,
    GoldenPart.threshold,
  },
  GoldenProduct.sliding => {GoldenPart.frame, GoldenPart.sash},
  GoldenProduct.rollerShutter => {
    GoldenPart.guideRail,
    GoldenPart.boxProfile,
    GoldenPart.axle,
    GoldenPart.slat,
    GoldenPart.bottomSlat,
  },
  GoldenProduct.shapedFrame => {GoldenPart.frame},
};

/// Arabic name of a case part, for reports.
String goldenPartLabelAr(GoldenPart p) => switch (p) {
  GoldenPart.frame => pieceRoleLabelAr(PieceRole.frame),
  GoldenPart.sash => pieceRoleLabelAr(PieceRole.sash),
  GoldenPart.mullion => pieceRoleLabelAr(PieceRole.mullion),
  GoldenPart.threshold => 'عتبة',
  GoldenPart.guideRail => shutterPartLabelAr(ShutterPart.guideRail),
  GoldenPart.boxProfile => shutterPartLabelAr(ShutterPart.boxProfile),
  GoldenPart.axle => shutterPartLabelAr(ShutterPart.axle),
  GoldenPart.slat => shutterPartLabelAr(ShutterPart.slat),
  GoldenPart.bottomSlat => shutterPartLabelAr(ShutterPart.bottomSlat),
};

/// The engine role of a window/door/sliding part; null for a threshold or
/// a shutter part, which have no [PieceRole].
PieceRole? _roleOf(GoldenPart p) => switch (p) {
  GoldenPart.frame => PieceRole.frame,
  GoldenPart.sash => PieceRole.sash,
  GoldenPart.mullion => PieceRole.mullion,
  _ => null,
};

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
/// [quantity] is per window (door, shutter). Axis is not recorded: a cut
/// list does not say whether a piece ends up horizontal or vertical.
final class GoldenCasePiece {
  const GoldenCasePiece({
    required this.part,
    required this.lengthMm,
    required this.startAngle,
    required this.endAngle,
    required this.quantity,
  });

  final GoldenPart part;

  /// [part] as an engine [PieceRole]; null for a threshold or shutter part.
  PieceRole? get role => _roleOf(part);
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

/// Door fields of a case (product `door`), as in [DoorDesign].
final class GoldenDoorDesign {
  const GoldenDoorDesign({
    required this.leafCount,
    required this.bottom,
    required this.use,
    required this.hinge,
    required this.upperFill,
    required this.transomFromLeafBottomMm,
    required this.lowerFill,
  });

  final int leafCount;
  final DoorBottom bottom;
  final DoorUse use;
  final DoorHinge hinge;
  final DoorFill upperFill;
  final int? transomFromLeafBottomMm;
  final DoorFill? lowerFill;
}

/// Shutter fields of a case (product `rollerShutter`), as in [ShutterDesign].
final class GoldenShutterDesign {
  const GoldenShutterDesign({required this.kind, required this.operationSide});
  final ShutterKind kind;
  final ShutterOperationSide operationSide;
}

/// Special-shape fields of a case (product `shapedFrame`), as in
/// [ShapedFrameDesign].
final class GoldenShapedDesign {
  const GoldenShapedDesign({
    required this.shape,
    required this.opening,
    required this.lengthRounding,
  });
  final FrameShape shape;
  final OpeningMode opening;
  final MillimetrePolicy lengthRounding;
}

/// One group of identical special-shape pieces (product `shapedFrame`).
///
/// Angles are in TENTHS of a degree and ORDERED: lay the piece with its
/// outer edge down and its outer face toward you; start = left end. A
/// piece and its mirror twin have reversed angles and are different pieces.
/// [lengthMm] is the whole-mm length after the case's declared rounding.
final class GoldenShapedPiece {
  const GoldenShapedPiece({
    required this.part,
    required this.lengthMm,
    required this.startAngleTenths,
    required this.endAngleTenths,
    required this.quantity,
  });

  final GoldenPart part;
  final int lengthMm;
  final int startAngleTenths;
  final int endAngleTenths;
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
    this.door,
    this.slidingSashCount,
    this.shutter,
    List<GoldenCaseGlass> expectedPanels = const [],
    this.expectedWindowHeightMm,
    this.shaped,
    List<GoldenShapedPiece> expectedShapedPieces = const [],
    this.formulas,
  }) : columns = List.unmodifiable(columns),
       expectedPieces = List.unmodifiable(expectedPieces),
       expectedGlass = List.unmodifiable(expectedGlass),
       expectedPanels = List.unmodifiable(expectedPanels),
       expectedShapedPieces = List.unmodifiable(expectedShapedPieces);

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

  /// Door fields; null for other products and for a door written as a
  /// window grid ([columns] not empty), which the engine cannot calculate.
  final GoldenDoorDesign? door;

  /// Number of sliding sashes (product `sliding` only).
  final int? slidingSashCount;

  /// Shutter fields (product `rollerShutter` only).
  final GoldenShutterDesign? shutter;

  /// Door panels (lambri), finished width × height; doors only.
  final List<GoldenCaseGlass> expectedPanels;

  /// Height left for the window under an INTEGRATED shutter.
  final int? expectedWindowHeightMm;

  /// Special-shape fields (product `shapedFrame` only).
  final GoldenShapedDesign? shaped;

  /// Pieces of a `shapedFrame` case (tenths of a degree, ordered angles).
  /// For that product [expectedPieces] is empty.
  final List<GoldenShapedPiece> expectedShapedPieces;

  /// Authored formulas to calculate the case with (product `window` only,
  /// plan W1.4); null = the system's fixed numbers.
  final FormulaSet? formulas;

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
      if (columns.isNotEmpty)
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
      if (door case final d?) ...{
        'leafCount': d.leafCount,
        'bottom': d.bottom.name,
        'use': d.use.name,
        'hinge': d.hinge.name,
        'upperFill': d.upperFill.name,
        'transomFromLeafBottomMm': ?d.transomFromLeafBottomMm,
        'lowerFill': ?d.lowerFill?.name,
      },
      'sashCount': ?slidingSashCount,
      if (shutter case final s?) ...{
        'kind': s.kind.name,
        'operationSide': s.operationSide.name,
      },
      if (shaped case final s?) ..._shapedDesignJson(s),
    },
    'expectedPieces': [
      for (final p in expectedPieces)
        {
          'role': p.part.name,
          'lengthMm': p.lengthMm,
          'startAngle': p.startAngle,
          'endAngle': p.endAngle,
          'quantity': p.quantity,
        },
      for (final p in expectedShapedPieces)
        {
          'role': p.part.name,
          'lengthMm': p.lengthMm,
          'startAngle': _tenthsJson(p.startAngleTenths),
          'endAngle': _tenthsJson(p.endAngleTenths),
          'quantity': p.quantity,
        },
    ],
    'expectedGlass': [
      for (final g in expectedGlass)
        {'widthMm': g.widthMm, 'heightMm': g.heightMm, 'quantity': g.quantity},
    ],
    if (expectedPanels.isNotEmpty)
      'expectedPanels': [
        for (final g in expectedPanels)
          {
            'widthMm': g.widthMm,
            'heightMm': g.heightMm,
            'quantity': g.quantity,
          },
      ],
    'expectedWindowHeightMm': ?expectedWindowHeightMm,
    'formulas': ?formulas?.toJson(),
    'note': ?note,
  };
}

/// 450 → 45, 694 → 69.4 (JSON numbers).
num _tenthsJson(int tenths) => tenths % 10 == 0 ? tenths ~/ 10 : tenths / 10;

Map<String, Object?> _shapedDesignJson(GoldenShapedDesign s) {
  Map<String, Object?> cut(CornerCut c) => {
    'horizontalMm': c.horizontalMm,
    'verticalMm': c.verticalMm,
  };
  return {
    'shape': _shapeName(s.shape),
    'opening': s.opening.name,
    'lengthRounding': s.lengthRounding.name,
    ...switch (s.shape) {
      CutCornersShape(
        :final topLeft,
        :final topRight,
        :final bottomLeft,
        :final bottomRight,
      ) =>
        {
          if (topLeft != null) 'topLeft': cut(topLeft),
          if (topRight != null) 'topRight': cut(topRight),
          if (bottomLeft != null) 'bottomLeft': cut(bottomLeft),
          if (bottomRight != null) 'bottomRight': cut(bottomRight),
        },
      OctagonShape(:final corner) => {'corner': cut(corner)},
      GableShape(:final sideHeightMm, :final apexFromLeftMm) => {
        'sideHeightMm': sideHeightMm,
        'apexFromLeftMm': ?apexFromLeftMm,
      },
      TrapezoidShape(:final topLeftInsetMm, :final topRightInsetMm) => {
        'topLeftInsetMm': topLeftInsetMm,
        'topRightInsetMm': topRightInsetMm,
      },
      TriangleShape(:final apexFromLeftMm) => {
        'apexFromLeftMm': apexFromLeftMm,
      },
    },
  };
}

String _shapeName(FrameShape s) => switch (s) {
  CutCornersShape() => 'cutCorners',
  OctagonShape() => 'octagon',
  GableShape() => 'gable',
  TrapezoidShape() => 'trapezoid',
  TriangleShape() => 'triangle',
};

/// Design keys of each `shapedFrame` shape, besides the common ones.
const _shapeKeys = {
  'cutCorners': {'topLeft', 'topRight', 'bottomLeft', 'bottomRight'},
  'octagon': {'corner'},
  'gable': {'sideHeightMm', 'apexFromLeftMm'},
  'trapezoid': {'topLeftInsetMm', 'topRightInsetMm'},
  'triangle': {'apexFromLeftMm'},
};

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
      optional: {
        'note',
        'expectedPanels',
        'expectedWindowHeightMm',
        'formulas',
      },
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

    final rawDesign = root['design'];
    final legacyDoorGrid =
        product == GoldenProduct.door &&
        rawDesign is Map<String, Object?> &&
        rawDesign.containsKey('columns');
    final design = _object(
      rawDesign,
      'design',
      required: switch (product) {
        GoldenProduct.window => {'widthMm', 'heightMm', 'columns'},
        GoldenProduct.door when legacyDoorGrid => {
          'widthMm',
          'heightMm',
          'columns',
        },
        GoldenProduct.door => {
          'widthMm',
          'heightMm',
          'leafCount',
          'bottom',
          'use',
          'hinge',
          'upperFill',
        },
        GoldenProduct.sliding => {'widthMm', 'heightMm', 'sashCount'},
        GoldenProduct.rollerShutter => {
          'widthMm',
          'heightMm',
          'kind',
          'operationSide',
        },
        GoldenProduct.shapedFrame => {
          'widthMm',
          'heightMm',
          'shape',
          'opening',
          'lengthRounding',
        },
      },
      optional: switch (product) {
        GoldenProduct.door when !legacyDoorGrid => {
          'transomFromLeafBottomMm',
          'lowerFill',
        },
        GoldenProduct.shapedFrame => {for (final k in _shapeKeys.values) ...k},
        _ => const {},
      },
    );
    final width = _mm(design['widthMm'], 'design.widthMm');
    final height = _mm(design['heightMm'], 'design.heightMm');
    final columns = design.containsKey('columns')
        ? _columns(design['columns'], width, height)
        : <GoldenCaseColumn>[];

    GoldenDoorDesign? door;
    if (product == GoldenProduct.door && !legacyDoorGrid) {
      final hasTransom = design.containsKey('transomFromLeafBottomMm');
      if (hasTransom != design.containsKey('lowerFill')) {
        _fail(
          'design.lowerFill',
          'العارضة تحتاج transomFromLeafBottomMm وlowerFill معاً.',
        );
      }
      door = GoldenDoorDesign(
        leafCount: _int(
          design['leafCount'],
          'design.leafCount',
          min: 1,
          max: 10,
        ),
        bottom: _enum(DoorBottom.values, design['bottom'], 'design.bottom'),
        use: _enum(DoorUse.values, design['use'], 'design.use'),
        hinge: _enum(DoorHinge.values, design['hinge'], 'design.hinge'),
        upperFill: _enum(
          DoorFill.values,
          design['upperFill'],
          'design.upperFill',
        ),
        transomFromLeafBottomMm: hasTransom
            ? _mm(
                design['transomFromLeafBottomMm'],
                'design.transomFromLeafBottomMm',
              )
            : null,
        lowerFill: hasTransom
            ? _enum(DoorFill.values, design['lowerFill'], 'design.lowerFill')
            : null,
      );
    }
    final sashCount = product == GoldenProduct.sliding
        ? _int(design['sashCount'], 'design.sashCount', min: 2, max: 10)
        : null;
    final shutter = product == GoldenProduct.rollerShutter
        ? GoldenShutterDesign(
            kind: _enum(ShutterKind.values, design['kind'], 'design.kind'),
            operationSide: _enum(
              ShutterOperationSide.values,
              design['operationSide'],
              'design.operationSide',
            ),
          )
        : null;

    final shaped = product == GoldenProduct.shapedFrame
        ? _shapedDesign(design)
        : null;

    final allowedParts = goldenPartsFor(product);
    final rawPieces = _list(
      root['expectedPieces'],
      'expectedPieces',
      nonEmpty: true,
    );
    final pieces = <GoldenCasePiece>[];
    final shapedPieces = <GoldenShapedPiece>[];
    for (final (i, raw) in rawPieces.indexed) {
      final p = 'expectedPieces[$i]';
      final o = _object(
        raw,
        p,
        required: {'role', 'lengthMm', 'startAngle', 'endAngle', 'quantity'},
      );
      final part = _enum(GoldenPart.values, o['role'], '$p.role');
      if (!allowedParts.contains(part)) {
        _fail(
          '$p.role',
          '«${part.name}» غير مسموح لـ product = ${product.name}؛ المسموح: '
              '${allowedParts.map((e) => e.name).join('، ')}.',
        );
      }
      if (shaped != null) {
        shapedPieces.add(
          GoldenShapedPiece(
            part: part,
            lengthMm: _mm(o['lengthMm'], '$p.lengthMm'),
            startAngleTenths: _tenths(o['startAngle'], '$p.startAngle'),
            endAngleTenths: _tenths(o['endAngle'], '$p.endAngle'),
            quantity: _qty(o['quantity'], '$p.quantity'),
          ),
        );
        continue;
      }
      pieces.add(
        GoldenCasePiece(
          part: part,
          lengthMm: _mm(o['lengthMm'], '$p.lengthMm'),
          startAngle: _int(o['startAngle'], '$p.startAngle', min: 1, max: 90),
          endAngle: _int(o['endAngle'], '$p.endAngle', min: 1, max: 90),
          quantity: _qty(o['quantity'], '$p.quantity'),
        ),
      );
    }

    final glass = _panes(root['expectedGlass'], 'expectedGlass');
    if (product == GoldenProduct.rollerShutter && glass.isNotEmpty) {
      _fail('expectedGlass', 'الأباجور لا زجاج له؛ اتركها قائمة فارغة [].');
    }
    if (product == GoldenProduct.shapedFrame && glass.isNotEmpty) {
      _fail(
        'expectedGlass',
        'زجاج الأشكال الخاصة قالب مضلّع وليس عرضاً × ارتفاعاً، ولا يُحسب بلا '
            'خصم زجاج؛ اتركها قائمة فارغة [].',
      );
    }

    var panels = <GoldenCaseGlass>[];
    if (root.containsKey('expectedPanels')) {
      if (product != GoldenProduct.door) {
        _fail('expectedPanels', 'مسموح للأبواب فقط (product = door).');
      }
      panels = _panes(root['expectedPanels'], 'expectedPanels');
    }

    int? windowHeight;
    if (root.containsKey('expectedWindowHeightMm')) {
      if (shutter?.kind != ShutterKind.integrated) {
        _fail(
          'expectedWindowHeightMm',
          'مسموح للأباجور المدمج فقط (design.kind = integrated).',
        );
      }
      windowHeight = _mm(
        root['expectedWindowHeightMm'],
        'expectedWindowHeightMm',
      );
    } else if (shutter?.kind == ShutterKind.integrated) {
      _fail(
        'expectedWindowHeightMm',
        'حقل مطلوب مفقود: ارتفاع الشباك تحت الأباجور المدمج.',
      );
    }

    String? note;
    if (root.containsKey('note') && root['note'] != null) {
      final n = root['note'];
      if (n is! String) _fail('note', 'يجب أن يكون نصاً.');
      if (n.length > 2000) _fail('note', 'أطول من 2000 حرف.');
      note = n;
    }

    FormulaSet? formulas;
    if (root.containsKey('formulas')) {
      if (product != GoldenProduct.window) {
        _fail('formulas', 'المعادلات مدعومة لحالات الشبابيك (window) فقط.');
      }
      try {
        formulas = FormulaSet.fromJson(root['formulas']);
      } on FormatException catch (e) {
        _fail('formulas', 'غير صالحة: ${e.message}');
      }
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
      door: door,
      slidingSashCount: sashCount,
      shutter: shutter,
      expectedPanels: panels,
      expectedWindowHeightMm: windowHeight,
      shaped: shaped,
      expectedShapedPieces: shapedPieces,
      formulas: formulas,
    );
  }

  /// An angle in degrees with at most one decimal (69.4), as tenths;
  /// 0.1..90 degrees. More decimals are refused, never rounded.
  int _tenths(Object? v, String path) {
    if (v is! num) _fail(path, 'يجب أن يكون عدداً.');
    final scaled = v * 10;
    final t = scaled.round();
    if (!scaled.isFinite || (scaled - t).abs() > 1e-9) {
      _fail(
        path,
        'الزاوية بعُشر الدرجة على الأكثر (رقم عشري واحد)، القيمة $v.',
      );
    }
    if (t < 1 || t > 900) _fail(path, 'خارج المجال 0.1..90 درجة (القيمة $v).');
    return t;
  }

  GoldenShapedDesign _shapedDesign(Map<String, Object?> design) {
    final shapeName = design['shape'];
    if (shapeName is! String || !_shapeKeys.containsKey(shapeName)) {
      _fail(
        'design.shape',
        'قيمة غير معروفة «$shapeName»؛ المسموح: '
            '${_shapeKeys.keys.join('، ')}.',
      );
    }
    final own = _shapeKeys[shapeName]!;
    for (final k in design.keys) {
      if (_shapeKeys.values.any((s) => s.contains(k)) && !own.contains(k)) {
        _fail('design.$k', 'مفتاح لا يخص الشكل «$shapeName».');
      }
    }
    CornerCut? cut(String key) {
      if (!design.containsKey(key)) return null;
      final o = _object(
        design[key],
        'design.$key',
        required: {'horizontalMm', 'verticalMm'},
      );
      return CornerCut(
        horizontalMm: _mm(o['horizontalMm'], 'design.$key.horizontalMm'),
        verticalMm: _mm(o['verticalMm'], 'design.$key.verticalMm'),
      );
    }

    int need(String key, {int min = 1}) {
      if (!design.containsKey(key)) _fail('design.$key', 'حقل مطلوب مفقود.');
      return _int(design[key], 'design.$key', min: min, max: _maxMm);
    }

    final FrameShape shape;
    try {
      shape = switch (shapeName) {
        'cutCorners' => CutCornersShape(
          topLeft: cut('topLeft'),
          topRight: cut('topRight'),
          bottomLeft: cut('bottomLeft'),
          bottomRight: cut('bottomRight'),
        ),
        'octagon' => OctagonShape(
          cut('corner') ?? _fail('design.corner', 'حقل مطلوب مفقود.'),
        ),
        'gable' => GableShape(
          sideHeightMm: need('sideHeightMm'),
          apexFromLeftMm: need('apexFromLeftMm'),
        ),
        'trapezoid' => TrapezoidShape(
          topLeftInsetMm: need('topLeftInsetMm', min: 0),
          topRightInsetMm: need('topRightInsetMm', min: 0),
        ),
        _ => TriangleShape(apexFromLeftMm: need('apexFromLeftMm', min: 0)),
      };
    } on ArgumentError catch (e) {
      _fail('design', '${e.message}');
    }
    return GoldenShapedDesign(
      shape: shape,
      opening: _enum(OpeningMode.values, design['opening'], 'design.opening'),
      lengthRounding: _enum(
        MillimetrePolicy.values,
        design['lengthRounding'],
        'design.lengthRounding',
      ),
    );
  }

  List<GoldenCaseColumn> _columns(Object? raw, int width, int height) {
    final rawColumns = _list(raw, 'design.columns', nonEmpty: true);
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
    return columns;
  }

  List<GoldenCaseGlass> _panes(Object? raw, String path) {
    final list = _list(raw, path, nonEmpty: false);
    final panes = <GoldenCaseGlass>[];
    for (final (i, item) in list.indexed) {
      final p = '$path[$i]';
      final o = _object(item, p, required: {'widthMm', 'heightMm', 'quantity'});
      panes.add(
        GoldenCaseGlass(
          widthMm: _mm(o['widthMm'], '$p.widthMm'),
          heightMm: _mm(o['heightMm'], '$p.heightMm'),
          quantity: _qty(o['quantity'], '$p.quantity'),
        ),
      );
    }
    return panes;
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
    required this.part,
    required this.kind,
    required this.quantity,
    required this.expectedLengthMm,
    required this.actualLengthMm,
    required this.expectedAngles,
    required this.actualAngles,
  });

  final GoldenPart part;

  /// [part] as an engine [PieceRole]; null for a threshold or shutter part.
  PieceRole? get role => _roleOf(part);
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

/// One row of the special-shape piece comparison (product `shapedFrame`):
/// like [GoldenPieceDiff], but the angles are tenths of a degree and
/// ORDERED (a mirror twin is a different piece).
final class GoldenShapedPieceDiff {
  const GoldenShapedPieceDiff({
    required this.part,
    required this.kind,
    required this.quantity,
    required this.expectedLengthMm,
    required this.actualLengthMm,
    required this.expectedAnglesTenths,
    required this.actualAnglesTenths,
  });

  final GoldenPart part;
  final PieceDiffKind kind;
  final int quantity;
  final int? expectedLengthMm;
  final int? actualLengthMm;
  final (int, int)? expectedAnglesTenths;
  final (int, int)? actualAnglesTenths;

  /// Engine minus expected, in mm; null for missing/extra rows.
  int? get differenceMm => expectedLengthMm == null || actualLengthMm == null
      ? null
      : actualLengthMm! - expectedLengthMm!;
}

enum GlassDiffKind { same, size, missing, extra }

/// One row of the glass (or door panel) comparison, covering [quantity]
/// identical panes.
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
    List<GoldenGlassDiff> panels = const [],
    this.expectedWindowHeightMm,
    this.actualWindowHeightMm,
    List<GoldenShapedPieceDiff> shapedPieces = const [],
    List<String> notesAr = const [],
  }) : pieces = List.unmodifiable(pieces),
       glass = List.unmodifiable(glass),
       panels = List.unmodifiable(panels),
       shapedPieces = List.unmodifiable(shapedPieces),
       notesAr = List.unmodifiable(notesAr);

  final GoldenCase goldenCase;
  final GoldenStatus status;

  /// Why the engine could not calculate the case (Arabic); null otherwise.
  final String? unsupportedReasonAr;
  final List<GoldenPieceDiff> pieces;
  final List<GoldenGlassDiff> glass;

  /// Door panels compared like glass (doors only).
  final List<GoldenGlassDiff> panels;

  /// Window height under an integrated shutter: the case's and the engine's.
  final int? expectedWindowHeightMm;
  final int? actualWindowHeightMm;

  /// Special-shape pieces (product `shapedFrame`); empty otherwise.
  final List<GoldenShapedPieceDiff> shapedPieces;

  /// Notes that hold even on a match (Arabic): rounded lengths, what is not
  /// calculated (special shapes), and for a window calculated with formulas
  /// which target used which formula and every formula rounding.
  final List<String> notesAr;

  bool get matched => status == GoldenStatus.match;

  Iterable<GoldenShapedPieceDiff> get shapedPieceProblems =>
      shapedPieces.where((d) => d.kind != PieceDiffKind.same);

  Iterable<GoldenPieceDiff> get pieceProblems =>
      pieces.where((d) => d.kind != PieceDiffKind.same);
  Iterable<GoldenGlassDiff> get glassProblems =>
      glass.where((d) => d.kind != GlassDiffKind.same);
  Iterable<GoldenGlassDiff> get panelProblems =>
      panels.where((d) => d.kind != GlassDiffKind.same);

  /// True when the case gives a window height and the engine's differs.
  bool get windowHeightDiffers =>
      expectedWindowHeightMm != actualWindowHeightMm;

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
      final role = goldenPartLabelAr(d.part);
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
    for (final d in shapedPieceProblems) {
      final role = goldenPartLabelAr(d.part);
      String ang((int, int)? a) =>
          a == null ? '' : ' (${tenthsLabel(a.$1)}°/${tenthsLabel(a.$2)}°)';
      b.writeln(switch (d.kind) {
        PieceDiffKind.missing =>
          '  قطعة ناقصة: $role ${d.expectedLengthMm} مم'
              '${ang(d.expectedAnglesTenths)} × ${d.quantity} — المحرك لا ينتجها',
        PieceDiffKind.extra =>
          '  قطعة زائدة: $role ${d.actualLengthMm} مم'
              '${ang(d.actualAnglesTenths)} × ${d.quantity} — ليست في الحالة',
        _ =>
          '  فرق: $role متوقع ${d.expectedLengthMm} مم'
              '${ang(d.expectedAnglesTenths)}، المحرك ${d.actualLengthMm} مم'
              '${ang(d.actualAnglesTenths)}، الفرق ${_signed(d.differenceMm!)} '
              'مم × ${d.quantity}',
      });
    }
    for (final (what, diffs) in [
      ('زجاج', glassProblems),
      ('حشوة', panelProblems),
    ]) {
      for (final d in diffs) {
        b.writeln(switch (d.kind) {
          GlassDiffKind.missing =>
            '  $what ناقص: ${d.expectedWidthMm} × ${d.expectedHeightMm} مم'
                ' × ${d.quantity} — المحرك لا ينتجه',
          GlassDiffKind.extra =>
            '  $what زائد: ${d.actualWidthMm} × ${d.actualHeightMm} مم'
                ' × ${d.quantity} — ليس في الحالة',
          _ =>
            '  فرق $what: متوقع ${d.expectedWidthMm} × ${d.expectedHeightMm}'
                '، المحرك ${d.actualWidthMm} × ${d.actualHeightMm}'
                '، الفرق ${_signed(d.widthDifferenceMm!)} × '
                '${_signed(d.heightDifferenceMm!)} مم × ${d.quantity}',
        });
      }
    }
    if (windowHeightDiffers) {
      final e = expectedWindowHeightMm, a = actualWindowHeightMm;
      b.writeln(
        e != null && a != null
            ? '  فرق ارتفاع الشباك تحت الأباجور: متوقع $e مم، المحرك $a مم'
                  '، الفرق ${_signed(a - e)} مم'
            : '  ارتفاع الشباك تحت الأباجور: متوقع ${e ?? '—'}، '
                  'المحرك ${a ?? '—'}',
      );
    }
    for (final note in notesAr) {
      b.writeln('  ملاحظة: $note');
    }
    return b.toString();
  }
}

String _signed(int v) => v > 0 ? '+$v' : '$v';

/// Finds the system definition for a case's system reference.
typedef GoldenSystemResolver =
    SystemDefinition? Function(String id, String version);
typedef GoldenDoorSystemResolver =
    DoorSystemDefinition? Function(String id, String version);
typedef GoldenSlidingSystemResolver =
    SlidingSystemDefinition? Function(String id, String version);
typedef GoldenShutterSystemResolver =
    ShutterSystemDefinition? Function(String id, String version);
typedef GoldenShapedSystemResolver =
    ShapedFrameSystemDefinition? Function(String id, String version);

/// Systems the engine ships with (experimental only).
SystemDefinition? builtInGoldenSystem(String id, String version) {
  for (final s in [experimentalAtlantik750]) {
    if (s.reference.id == id && s.reference.version == version) return s;
  }
  return null;
}

/// The engine ships no door system (the reference publishes no door
/// deductions), so built-in door cases are always «غير مدعوم». Pass a
/// resolver backed by a sourced door system to compare doors.
DoorSystemDefinition? builtInGoldenDoorSystem(String id, String version) =>
    null;

/// Sliding systems the engine ships with (experimental only).
SlidingSystemDefinition? builtInGoldenSlidingSystem(String id, String version) {
  for (final s in [experimentalPergeSliding]) {
    if (s.reference.id == id && s.reference.version == version) return s;
  }
  return null;
}

/// Roller-shutter systems the engine ships with (experimental only).
ShutterSystemDefinition? builtInGoldenShutterSystem(String id, String version) {
  for (final s in [experimentalShutter195]) {
    if (s.reference.id == id && s.reference.version == version) return s;
  }
  return null;
}

/// Special-shape rule sets the engine ships with (experimental only).
ShapedFrameSystemDefinition? builtInGoldenShapedSystem(
  String id,
  String version,
) {
  for (final s in [experimentalShapedFrame]) {
    if (s.reference.id == id && s.reference.version == version) return s;
  }
  return null;
}

/// What one engine path produced, in case terms (quantities per item).
typedef _Engine = ({
  List<GoldenCasePiece> pieces,
  List<GoldenCaseGlass> glass,
  List<GoldenCaseGlass> panels,
  int? windowHeightMm,
});

GoldenCasePiece _fromCut(CutPiece p, GoldenPart part) => GoldenCasePiece(
  part: part,
  lengthMm: p.cutLengthMm,
  startAngle: p.startAngleDegrees,
  endAngle: p.endAngleDegrees,
  quantity: p.quantityPerWindow,
);

GoldenPart _partOf(PieceRole r) => switch (r) {
  PieceRole.frame => GoldenPart.frame,
  PieceRole.sash => GoldenPart.sash,
  PieceRole.mullion => GoldenPart.mullion,
};

GoldenPart _shutterPartOf(ShutterPart p) => switch (p) {
  ShutterPart.guideRail => GoldenPart.guideRail,
  ShutterPart.boxProfile => GoldenPart.boxProfile,
  ShutterPart.axle => GoldenPart.axle,
  ShutterPart.slat => GoldenPart.slat,
  ShutterPart.bottomSlat => GoldenPart.bottomSlat,
};

List<GoldenCaseGlass> _fromPanes(List<GlassPane> panes) => [
  for (final g in panes)
    GoldenCaseGlass(
      widthMm: g.widthMm,
      heightMm: g.heightMm,
      quantity: g.quantityPerWindow,
    ),
];

/// Compares [goldenCase] with the engine's calculation.
///
/// Windows go through [calculateGridWindow], doors through [calculateDoor],
/// sliding windows through [calculateSlidingWindow] and roller shutters
/// through [calculateShutter], each with quantity 1 and the system found by
/// the matching resolver. A system the resolver does not know, a door
/// written as a window grid, and any case the engine rejects are reported
/// unsupported. Pieces are compared by part and cut length (all axes
/// together), with quantities per item; glass and door panels by
/// width × height; an integrated shutter also by the window height left
/// under it.
///
/// A window case is calculated with its own `formulas` when it has them,
/// otherwise with [formulas] when given (plan W1.4), otherwise with the
/// system's fixed numbers. A formula the engine refuses makes the case
/// unsupported with the formula's Arabic message.
GoldenCaseReport compareGoldenCase(
  GoldenCase goldenCase, {
  GoldenSystemResolver resolveSystem = builtInGoldenSystem,
  GoldenDoorSystemResolver resolveDoorSystem = builtInGoldenDoorSystem,
  GoldenSlidingSystemResolver resolveSlidingSystem = builtInGoldenSlidingSystem,
  GoldenShutterSystemResolver resolveShutterSystem = builtInGoldenShutterSystem,
  GoldenShapedSystemResolver resolveShapedSystem = builtInGoldenShapedSystem,
  FormulaSet? formulas,
}) {
  GoldenCaseReport unsupported(String why) => GoldenCaseReport._(
    goldenCase: goldenCase,
    status: GoldenStatus.unsupported,
    unsupportedReasonAr: why,
    pieces: const [],
    glass: const [],
  );

  final c = goldenCase;
  if (c.product == GoldenProduct.door && c.door == null) {
    return unsupported(
      'الحالة تصف الباب كشبكة أعمدة وصفوف، ولا يوجد مسار حساب للأبواب من '
      'شبكة شباك؛ اكتب حقول الباب (leafCount، bottom، use، hinge، '
      'upperFill) بدل columns.',
    );
  }
  String unknown() =>
      'النظام ${c.systemId}@${c.systemVersion} غير معروف للمحرك.';

  final _Engine engine;
  var notes = const <String>[];
  try {
    switch (c.product) {
      case GoldenProduct.window:
        final system = resolveSystem(c.systemId, c.systemVersion);
        if (system == null) return unsupported(unknown());
        final calc = calculateGridWindow(
          GridWindowDesign(
            widthMm: c.widthMm,
            heightMm: c.heightMm,
            quantity: 1,
            system: system.reference,
            columns: [
              for (final col in c.columns)
                GridColumn(
                  widthMm: col.widthMm,
                  rows: [
                    for (final r in col.rows)
                      GridRow(heightMm: r.heightMm, opening: r.opening),
                  ],
                ),
            ],
          ),
          system,
          formulas: c.formulas ?? formulas,
        );
        notes = calc.formulaTrace?.notesAr ?? const [];
        engine = (
          pieces: [for (final p in calc.pieces) _fromCut(p, _partOf(p.role))],
          glass: _fromPanes(calc.glass),
          panels: const [],
          windowHeightMm: null,
        );
      case GoldenProduct.door:
        final system = resolveDoorSystem(c.systemId, c.systemVersion);
        if (system == null) return unsupported(unknown());
        final d = c.door!;
        final calc = calculateDoor(
          DoorDesign(
            widthMm: c.widthMm,
            heightMm: c.heightMm,
            leafCount: d.leafCount,
            bottom: d.bottom,
            use: d.use,
            hinge: d.hinge,
            quantity: 1,
            system: system.reference,
            upperFill: d.upperFill,
            transomFromLeafBottomMm: d.transomFromLeafBottomMm,
            lowerFill: d.lowerFill,
          ),
          system,
        );
        engine = (
          pieces: [
            for (final p in calc.pieces) _fromCut(p, _partOf(p.role)),
            for (final p in calc.thresholdPieces)
              _fromCut(p, GoldenPart.threshold),
          ],
          glass: _fromPanes(calc.glass),
          panels: [
            for (final p in calc.panels)
              GoldenCaseGlass(
                widthMm: p.widthMm,
                heightMm: p.heightMm,
                quantity: p.quantityPerDoor,
              ),
          ],
          windowHeightMm: null,
        );
      case GoldenProduct.sliding:
        final system = resolveSlidingSystem(c.systemId, c.systemVersion);
        if (system == null) return unsupported(unknown());
        final calc = calculateSlidingWindow(
          SlidingWindowDesign(
            widthMm: c.widthMm,
            heightMm: c.heightMm,
            sashCount: c.slidingSashCount!,
            quantity: 1,
            system: system.reference,
          ),
          system,
        );
        engine = (
          pieces: [for (final p in calc.pieces) _fromCut(p, _partOf(p.role))],
          glass: _fromPanes(calc.glass),
          panels: const [],
          windowHeightMm: null,
        );
      case GoldenProduct.rollerShutter:
        final system = resolveShutterSystem(c.systemId, c.systemVersion);
        if (system == null) return unsupported(unknown());
        final s = c.shutter!;
        final calc = calculateShutter(
          ShutterDesign(
            widthMm: c.widthMm,
            heightMm: c.heightMm,
            quantity: 1,
            kind: s.kind,
            operationSide: s.operationSide,
            system: system.reference,
          ),
          system,
        );
        engine = (
          pieces: [
            for (final p in calc.pieces)
              GoldenCasePiece(
                part: _shutterPartOf(p.part),
                lengthMm: p.lengthMm,
                startAngle: p.startAngleDegrees,
                endAngle: p.endAngleDegrees,
                quantity: p.quantityPerShutter,
              ),
          ],
          glass: const [],
          panels: const [],
          windowHeightMm: calc.windowHeightBelowMm,
        );
      case GoldenProduct.shapedFrame:
        final system = resolveShapedSystem(c.systemId, c.systemVersion);
        if (system == null) return unsupported(unknown());
        final s = c.shaped!;
        final calc = calculateShapedFrame(
          ShapedFrameDesign(
            widthMm: c.widthMm,
            heightMm: c.heightMm,
            shape: s.shape,
            quantity: 1,
            opening: s.opening,
            lengthRounding: s.lengthRounding,
            system: system.reference,
          ),
          system,
        );
        return _shapedReport(c, calc);
    }
  } on EngineRejection catch (e) {
    final why = switch (e.reason) {
      RejectionReason.unsupportedOpening
          when c.product == GoldenProduct.window =>
        'نوع فتح أو زجاج ثابت لا يملك النظام معادلته',
      RejectionReason.unsupportedOpening => 'خيار غير معرّف في هذا النظام',
      RejectionReason.unsupportedGeometry => 'هندسة زوايا لا يحسبها المحرك',
      RejectionReason.tooSmall => 'مقاس أصغر من الخصومات',
      RejectionReason.systemMismatch => 'عدم تطابق النظام',
    };
    return unsupported('$why (${e.message})');
  } on FormulaRejection catch (e) {
    return unsupported('معادلة مرفوضة: ${e.messageAr}');
  } on ArgumentError catch (e) {
    return unsupported('مدخلات يرفضها المحرك (${e.message})');
  }

  final pieceDiffs = <GoldenPieceDiff>[
    for (final part in GoldenPart.values)
      ..._comparePieces(
        part,
        c.expectedPieces.where((p) => p.part == part),
        engine.pieces.where((p) => p.part == part),
      ),
  ];
  final glassDiffs = _compareGlass(c.expectedGlass, engine.glass);
  final panelDiffs = _compareGlass(c.expectedPanels, engine.panels);
  final ok =
      pieceDiffs.every((d) => d.kind == PieceDiffKind.same) &&
      glassDiffs.every((d) => d.kind == GlassDiffKind.same) &&
      panelDiffs.every((d) => d.kind == GlassDiffKind.same) &&
      c.expectedWindowHeightMm == engine.windowHeightMm;
  return GoldenCaseReport._(
    goldenCase: c,
    status: ok ? GoldenStatus.match : GoldenStatus.mismatch,
    unsupportedReasonAr: null,
    pieces: pieceDiffs,
    glass: glassDiffs,
    panels: panelDiffs,
    expectedWindowHeightMm: c.expectedWindowHeightMm,
    actualWindowHeightMm: engine.windowHeightMm,
    notesAr: notes,
  );
}

/// Compares a `shapedFrame` case with [calc]: pieces by part, whole-mm
/// length and ORDERED tenth-degree angles. Adds notes for every rounded
/// length and for what is not calculated (weld allowance, glass).
GoldenCaseReport _shapedReport(GoldenCase c, ShapedFrameCalculation calc) {
  final expected = [
    for (final p in c.expectedShapedPieces)
      for (var i = 0; i < p.quantity; i++)
        (p.part, p.lengthMm, (p.startAngleTenths, p.endAngleTenths)),
  ];
  final actual = [
    for (final p in calc.pieces)
      for (var i = 0; i < p.quantityPerFrame; i++)
        (
          GoldenPart.frame,
          p.cutLengthMm,
          (p.startAngle.tenths, p.endAngle.tenths),
        ),
  ];
  final diffs = <GoldenShapedPieceDiff>[
    for (final part in GoldenPart.values)
      for (final MapEntry(key: (ex, ac), value: n) in _pair(
        [
          for (final u in expected)
            if (u.$1 == part) (u.$2, u.$3),
        ],
        [
          for (final u in actual)
            if (u.$1 == part) (u.$2, u.$3),
        ],
      ).entries)
        GoldenShapedPieceDiff(
          part: part,
          quantity: n,
          expectedLengthMm: ex?.$1,
          actualLengthMm: ac?.$1,
          expectedAnglesTenths: ex?.$2,
          actualAnglesTenths: ac?.$2,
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
  final policy = millimetrePolicyLabelAr(calc.design.lengthRounding);
  final notes = <String>[
    for (final p in calc.pieces)
      if (p.isLengthRounded)
        'طول مقرّب: ${p.positionsLabelAr} ${p.cutLengthMm} مم '
            '(الدقيق √${p.outerEdgeLength.squaredMm2} ≈ '
            '${p.outerEdgeLength.exactLabel} مم، التقريب: $policy) '
            '× ${p.quantityPerFrame}',
    if (calc.notCalculated.contains(ShapedNotCalculated.weldAllowance))
      'الأطوال على الحافة الخارجية بلا سماحية لحام (غير معروفة للنظام).',
    'الزوايا بعُشر الدرجة ومرتّبة: البداية هي الطرف الأيسر والقطعة على '
        'حافتها الخارجية ووجهها الخارجي نحوك.',
    'الزجاج المشكّل: غير محسوب (لا يوجد خصم زجاج للأشكال الخاصة).',
  ];
  final ok = diffs.every((d) => d.kind == PieceDiffKind.same);
  return GoldenCaseReport._(
    goldenCase: c,
    status: ok ? GoldenStatus.match : GoldenStatus.mismatch,
    unsupportedReasonAr: null,
    pieces: const [],
    glass: const [],
    shapedPieces: diffs,
    notesAr: notes,
  );
}

/// Pairs expected with actual units: exact matches first, then the rest
/// longest-with-longest (units sort by their natural order, descending).
/// Returns each (expected, actual) row with its count, first-seen order.
Map<(_Unit?, _Unit?), int> _pair(List<_Unit> expected, List<_Unit> actual) {
  int order(_Unit x, _Unit y) {
    final l = y.$1.compareTo(x.$1);
    if (l != 0) return l;
    final s = x.$2.$1.compareTo(y.$2.$1);
    return s != 0 ? s : x.$2.$2.compareTo(y.$2.$2);
  }

  final e = [...expected]..sort(order);
  final restA = [...actual]..sort(order);
  final rows = <(_Unit?, _Unit?)>[];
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
  final counts = <(_Unit?, _Unit?), int>{};
  for (final r in rows) {
    counts.update(r, (v) => v + 1, ifAbsent: () => 1);
  }
  return counts;
}

/// Angles are compared as an unordered pair (a 45°/90° piece is the same
/// piece turned round as a 90°/45° one).
(int, int) _angles(int a, int b) => a <= b ? (a, b) : (b, a);

typedef _Unit = (int length, (int, int) angles);

/// Expands groups into single pieces, removes exact matches, then pairs the
/// rest longest-with-longest. Unpaired pieces are missing or extra.
List<GoldenPieceDiff> _comparePieces(
  GoldenPart part,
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
        part: part,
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
