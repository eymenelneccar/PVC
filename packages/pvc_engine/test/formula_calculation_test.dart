// Plan W1.4: authored formulas drive calculateGridWindow as an optional path.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

import '../bin/golden.dart' as cli;

const _p = Provenance(source: 'unit test', evidence: EvidenceLevel.assumption);
const _verified = Provenance(
  source: 'unit test workshop cut',
  evidence: EvidenceLevel.workshopVerified,
);

SystemDefinition _system({
  int? fixedAtMullion = 20,
  int weld = 3,
  FormulaApproval approval = FormulaApproval.experimental,
  Provenance provenance = _p,
}) => SystemDefinition(
  reference: SystemReference(
    id: 'grid-test',
    companyName: 'Test',
    systemName: 'Test',
    version: '1',
    approval: approval,
  ),
  supportedOpenings: OpeningMode.values.toSet(),
  frameCornerAngle: SourcedAngle(45, provenance),
  sashCornerAngle: SourcedAngle(45, provenance),
  mullionEndAngle: SourcedAngle(90, provenance),
  sashDeductionAtFrame: SourcedMm(34, provenance),
  sashDeductionAtMullion: SourcedMm(13, provenance),
  mullionDeductionAtFrame: SourcedMm(39, provenance),
  mullionDeductionAtMullion: SourcedMm(18, provenance),
  sashGlassDeductionPerSide: SourcedMm(65, provenance),
  fixedGlassDeductionAtFrame: SourcedMm(40, provenance),
  fixedGlassDeductionAtMullion: fixedAtMullion == null
      ? null
      : SourcedMm(fixedAtMullion, provenance),
  weldAllowancePerWeldedEnd: SourcedMm(weld, provenance),
);

SystemFormula _f(
  FormulaTarget target,
  String expression, {
  String? id,
  MillimetrePolicy rounding = MillimetrePolicy.exact,
  Provenance provenance = _p,
  int version = 1,
}) => SystemFormula(
  target: target,
  formula: SourcedFormula(
    id: id ?? 'test.${target.name}',
    expression: expression,
    resultUnit: FormulaUnit.mm,
    rounding: rounding,
    provenance: provenance,
    formulaVersion: version,
  ),
);

GridRow _r(int h, [OpeningMode o = OpeningMode.hingedRight]) =>
    GridRow(heightMm: h, opening: o);

GridColumn _c(int w, List<GridRow> rows) => GridColumn(widthMm: w, rows: rows);

GridWindowDesign _grid(
  SystemDefinition s,
  int w,
  int h,
  List<GridColumn> columns, {
  int quantity = 1,
}) => GridWindowDesign(
  widthMm: w,
  heightMm: h,
  quantity: quantity,
  system: s.reference,
  columns: columns,
);

/// Result JSON without the formula trace: what both paths must agree on.
String _canon(GridWindowCalculation c) {
  final j = gridCalculationToJson(c)..remove('formulaTrace');
  return jsonEncode(j);
}

/// Mixed design: fixed and sash cells, mullions and transoms.
GridWindowDesign _mixed(SystemDefinition s, {int quantity = 2}) =>
    _grid(s, 1800, 1400, [
      _c(600, [_r(400, OpeningMode.fixed), _r(1000)]),
      _c(1200, [_r(1400, OpeningMode.tilt)]),
    ], quantity: quantity);

Matcher _formulaRejected(FormulaRejectionKind kind) =>
    throwsA(isA<FormulaRejection>().having((e) => e.kind, 'kind', kind));

/// The same seeded sweep as the one run on 7b015d2 before this change.
List<(GridWindowDesign, SystemDefinition)> _sweep() {
  const sweep = Provenance(source: 'sweep', evidence: EvidenceLevel.assumption);
  final systems = [
    _system(provenance: sweep),
    _system(fixedAtMullion: null, weld: 0, provenance: sweep),
    experimentalAtlantik750,
  ];
  final rnd = Random(20261211);
  final out = <(GridWindowDesign, SystemDefinition)>[];
  for (var i = 0; i < 600; i++) {
    final s = systems[i % systems.length];
    final nc = 1 + rnd.nextInt(4);
    final widths = [for (var c = 0; c < nc; c++) 120 + rnd.nextInt(1100)];
    final h = 300 + rnd.nextInt(1700);
    final cols = <GridColumn>[];
    for (final w in widths) {
      final nr = 1 + rnd.nextInt(3);
      final hs = <int>[];
      var left = h;
      for (var r = 0; r < nr - 1 && left > 500; r++) {
        final x = 200 + rnd.nextInt(left - 400);
        hs.add(x);
        left -= x;
      }
      hs.add(left);
      cols.add(
        GridColumn(
          widthMm: w,
          rows: [
            for (final x in hs)
              GridRow(
                heightMm: x,
                opening:
                    OpeningMode.values[rnd.nextInt(OpeningMode.values.length)],
              ),
          ],
        ),
      );
    }
    out.add((
      GridWindowDesign(
        widthMm: widths.reduce((a, b) => a + b),
        heightMm: h,
        quantity: 1 + rnd.nextInt(5),
        system: s.reference,
        columns: cols,
      ),
      s,
    ));
  }
  return out;
}

String _fnv(String text) {
  var hash = 0xcbf29ce484222325;
  for (final b in utf8.encode(text)) {
    hash ^= b;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return 'bytes=${utf8.encode(text).length} '
      'fnv=${hash.toUnsigned(64).toRadixString(16)}';
}

void main() {
  final equivalent = fixedNumberEquivalentFormulas();

  group('FormulaSet', () {
    test('one formula per target; order does not matter', () {
      final a = FormulaSet([
        _f(FormulaTarget.cutLength, 'finished + weld*weldedEnds'),
        _f(FormulaTarget.sashSpan, 'span - deductStart - deductEnd'),
      ]);
      final b = FormulaSet([
        _f(FormulaTarget.sashSpan, 'span - deductStart - deductEnd'),
        _f(FormulaTarget.cutLength, 'finished + weld*weldedEnds'),
      ]);
      expect(jsonEncode(a.toJson()), jsonEncode(b.toJson()));
      expect(
        [for (final f in a.formulas) f.target],
        [FormulaTarget.sashSpan, FormulaTarget.cutLength],
      );
      expect(a[FormulaTarget.sashGlass], isNull);
      expect(a.isEmpty, isFalse);
      expect(FormulaSet(const []).isEmpty, isTrue);
    });

    test('two formulas for one target are refused, in Arabic too', () {
      expect(
        () => FormulaSet([
          _f(FormulaTarget.sashSpan, 'span - deductStart - deductEnd', id: 'a'),
          _f(FormulaTarget.sashSpan, 'span - 2*deductEnd', id: 'b'),
        ]),
        throwsA(
          isA<FormulaSetException>()
              .having((e) => e.target, 'target', FormulaTarget.sashSpan)
              .having((e) => e.messageAr, 'messageAr', contains('معادلتان'))
              .having((e) => e.messageAr, 'messageAr', contains('a و')),
        ),
      );
    });

    test('an experiment formula cannot drive a calculation', () {
      final lab = _f(FormulaTarget.experiment, 'W - 2*frame.t');
      expect(() => FormulaSet([lab]), throwsA(isA<FormulaSetException>()));
      final set = FormulaSet.fromSystemFormulas([
        lab,
        _f(FormulaTarget.sashGlass, 'sash - 2*glassDeduction'),
      ]);
      expect(set.formulas.single.target, FormulaTarget.sashGlass);
    });

    test('JSON round trip; duplicates in JSON are a FormatException', () {
      final back = FormulaSet.fromJson(
        jsonDecode(jsonEncode(equivalent.toJson())),
      );
      expect(jsonEncode(back.toJson()), jsonEncode(equivalent.toJson()));
      final dup = [
        _f(
          FormulaTarget.sashGlass,
          'sash - 2*glassDeduction',
          id: 'x',
        ).toJson(),
        _f(FormulaTarget.sashGlass, 'sash - glassDeduction', id: 'y').toJson(),
      ];
      expect(() => FormulaSet.fromJson(dup), throwsFormatException);
      expect(() => FormulaSet.fromJson({'a': 1}), throwsFormatException);
    });

    test('an unknown variable never reaches the calculation', () {
      // sashGlass knows `sash` and `glassDeduction` only.
      expect(
        () => _f(FormulaTarget.sashGlass, 'span - 2*glassDeduction'),
        throwsArgumentError,
      );
      final bad = _f(
        FormulaTarget.sashSpan,
        'span - deductStart - deductEnd',
      ).toJson();
      ((bad['formula']! as Map<String, Object?>))['expression'] =
          'span - frame.t';
      expect(() => FormulaSet.fromJson([bad]), throwsFormatException);
    });

    test('a catalogue version gives its set; experiments are skipped', () {
      final s = _system();
      final version = CatalogueSystem(
        companyId: 'co',
        definition: s,
        formulas: [
          _f(FormulaTarget.experiment, 'W - 2*frame.t', id: 'lab'),
          ...equivalent.formulas,
        ],
      );
      final set = FormulaSet.fromSystemFormulas(version.formulas);
      expect(set.formulas.length, 5);
      final c = calculateGridWindow(_mixed(s), s, formulas: set);
      expect(_canon(c), _canon(calculateGridWindow(_mixed(s), s)));
    });
  });

  group('default path is unchanged', () {
    test('no formulas: no trace and no new JSON key', () {
      final s = _system();
      final c = calculateGridWindow(_mixed(s), s);
      expect(c.formulaTrace, isNull);
      expect(gridCalculationToJson(c).containsKey('formulaTrace'), isFalse);
    });

    test('600 seeded designs give byte for byte what 7b015d2 gave', () {
      final out = StringBuffer();
      for (final (d, s) in _sweep()) {
        try {
          out.writeln(
            jsonEncode(gridCalculationToJson(calculateGridWindow(d, s))),
          );
        } on EngineRejection catch (e) {
          out.writeln('REJECT ${e.reason.name} ${e.message}');
        }
      }
      // Captured by running the same sweep on origin/main 7b015d2.
      expect(_fnv(out.toString()), 'bytes=821582 fnv=-72ae2934584f7d1b');
    });
  });

  group('equivalent formulas give the fixed-number results', () {
    test('every golden window case, both paths', () async {
      final dir = Directory('test/golden');
      var windows = 0;
      for (final file
          in dir.listSync().whereType<File>().toList()
            ..sort((a, b) => a.path.compareTo(b.path))) {
        final c = await cli.loadGoldenCaseFile(file.path);
        if (c.product != GoldenProduct.window) continue;
        windows++;
        final fixed = compareGoldenCase(c);
        final withFormulas = compareGoldenCase(c, formulas: equivalent);
        expect(fixed.status, GoldenStatus.match, reason: c.id);
        expect(withFormulas.status, GoldenStatus.match, reason: c.id);
        final system = builtInGoldenSystem(c.systemId, c.systemVersion)!;
        final design = GridWindowDesign(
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
        );
        expect(
          _canon(calculateGridWindow(design, system, formulas: equivalent)),
          _canon(calculateGridWindow(design, system)),
          reason: c.id,
        );
      }
      expect(windows, 4);
    });

    test('the grid test designs, both paths', () {
      final atlantik = experimentalAtlantik750;
      final s = _system();
      final cases = <(GridWindowDesign, SystemDefinition)>[
        (
          _grid(atlantik, 1500, 1500, [
            _c(750, [_r(1500, OpeningMode.hingedLeft)]),
            _c(750, [_r(1500)]),
          ]),
          atlantik,
        ),
        (
          _grid(atlantik, 1500, 1500, [
            _c(750, [_r(750), _r(750)]),
            _c(750, [_r(1500)]),
          ]),
          atlantik,
        ),
        (
          _grid(atlantik, 1700, 1450, [
            _c(300, [_r(1450, OpeningMode.hingedLeft)]),
            _c(1100, [_r(450, OpeningMode.tilt), _r(1000)]),
            _c(300, [_r(1450)]),
          ]),
          atlantik,
        ),
        (
          _grid(s, 1500, 1500, [
            _c(1000, [_r(1500, OpeningMode.fixed)]),
            _c(500, [_r(1500)]),
          ]),
          s,
        ),
        (
          _grid(_system(fixedAtMullion: null), 1000, 1000, [
            _c(1000, [_r(1000, OpeningMode.fixed)]),
          ]),
          _system(fixedAtMullion: null),
        ),
        (
          _grid(s, 2400, 1500, [
            _c(800, [_r(1500)]),
            _c(800, [_r(1500, OpeningMode.fixed)]),
            _c(800, [_r(1500, OpeningMode.hingedLeft)]),
          ], quantity: 5),
          s,
        ),
        (_mixed(s), s),
        for (final o in OpeningMode.values)
          (
            GridWindowDesign.single(
              WindowDesign(
                widthMm: 1234,
                heightMm: 987,
                quantity: 3,
                opening: o,
                system: s.reference,
              ),
            ),
            s,
          ),
      ];
      for (final (d, sys) in cases) {
        expect(
          _canon(calculateGridWindow(d, sys, formulas: equivalent)),
          _canon(calculateGridWindow(d, sys)),
        );
      }
    });

    test('the seeded sweep: same result, or a rejection on both paths', () {
      var same = 0;
      for (final (d, s) in _sweep()) {
        Object fixed;
        Object formula;
        try {
          fixed = _canon(calculateGridWindow(d, s));
        } on EngineRejection catch (e) {
          fixed = e;
        }
        try {
          formula = _canon(calculateGridWindow(d, s, formulas: equivalent));
        } on EngineRejection catch (e) {
          formula = e;
        } on FormulaRejection catch (e) {
          formula = e;
        }
        switch ((fixed, formula)) {
          case (final String a, final String b):
            expect(b, a);
            same++;
          case (
            EngineRejection(reason: RejectionReason.tooSmall),
            FormulaRejection(kind: FormulaRejectionKind.notPositive),
          ):
            break;
          case (final EngineRejection a, final EngineRejection b):
            expect(b.reason, a.reason);
            expect(b.message, a.message);
          default:
            fail('Paths disagree: $fixed / $formula');
        }
      }
      expect(same, greaterThan(250));
    });

    test('the trace names every target and its formula', () {
      final s = _system();
      final c = calculateGridWindow(_mixed(s), s, formulas: equivalent);
      final t = c.formulaTrace!;
      expect([for (final x in t.targets) x.target], calculationFormulaTargets);
      expect(t.targets.every((x) => x.usesFormula), isTrue);
      expect(t[FormulaTarget.sashSpan].evaluations, 4); // two sash cells
      expect(t[FormulaTarget.fixedGlass].evaluations, 2); // one fixed cell
      expect(t[FormulaTarget.sashGlass].formula!.id, 'equivalent.sashGlass');
      expect(t.roundings, isEmpty);
      expect(t.allFormulasVerified, isFalse);
    });
  });

  group('formulas change the result', () {
    test('1 mm more off the sash shows in the sash, its glass and its cut', () {
      final s = _system();
      final set = FormulaSet([
        _f(FormulaTarget.sashSpan, 'span - deductStart - deductEnd - 1mm'),
      ]);
      final d = _grid(s, 1500, 1500, [
        _c(750, [_r(1500, OpeningMode.hingedLeft)]),
        _c(750, [_r(1500)]),
      ]);
      final base = calculateGridWindow(d, s);
      final c = calculateGridWindow(d, s, formulas: set);
      for (final (i, cell) in c.cells.indexed) {
        final b = base.cells[i];
        expect(cell.sashWidthMm, b.sashWidthMm! - 1);
        expect(cell.sashHeightMm, b.sashHeightMm! - 1);
        expect(cell.glassWidthMm, b.glassWidthMm - 1);
        expect(cell.glassHeightMm, b.glassHeightMm - 1);
      }
      List<int> lengths(GridWindowCalculation x, PieceRole role) => [
        for (final p in x.pieces)
          if (p.role == role) p.cutLengthMm,
      ];
      expect(lengths(c, PieceRole.sash), [
        for (final v in lengths(base, PieceRole.sash)) v - 1,
      ]);
      expect(lengths(c, PieceRole.frame), lengths(base, PieceRole.frame));
      expect(lengths(c, PieceRole.mullion), lengths(base, PieceRole.mullion));
      final t = c.formulaTrace!;
      expect(t[FormulaTarget.sashSpan].formula!.id, 'test.sashSpan');
      expect(
        [
          for (final x in t.targets)
            if (!x.usesFormula) x.target,
        ],
        [
          FormulaTarget.mullionLength,
          FormulaTarget.sashGlass,
          FormulaTarget.fixedGlass,
          FormulaTarget.cutLength,
        ],
      );
      expect(t.notesAr.first, contains('بالمعادلة test.sashSpan'));
      expect(t.notesAr[1], contains('بالأرقام الثابتة'));
    });

    test('a formula cut length with its own weld rule', () {
      final s = _system(weld: 3);
      final set = FormulaSet([
        _f(FormulaTarget.cutLength, 'finished + weldedEnds*2mm'),
      ]);
      final c = calculateGridWindow(_mixed(s), s, formulas: set);
      for (final p in c.pieces) {
        expect(
          p.cutLengthMm - p.finishedLengthMm,
          p.startAngleDegrees == 90 ? 0 : 4,
        );
      }
    });

    test('the result is deterministic', () {
      final s = _system();
      final set = FormulaSet([
        _f(
          FormulaTarget.sashGlass,
          'sash - 2*glassDeduction - 1mm/2',
          rounding: MillimetrePolicy.roundHalfAwayFromZero,
        ),
      ]);
      String run() => jsonEncode(
        gridCalculationToJson(calculateGridWindow(_mixed(s), s, formulas: set)),
      );
      expect(run(), run());
    });
  });

  group('rounding is reported, never silent', () {
    test('roundHalfAwayFromZero and ceil keep the exact value', () {
      final s = _system();
      for (final (policy, delta) in [
        (MillimetrePolicy.roundHalfAwayFromZero, 0),
        (MillimetrePolicy.ceil, 0),
        (MillimetrePolicy.floor, -1),
      ]) {
        final set = FormulaSet([
          _f(
            FormulaTarget.sashGlass,
            'sash - 2*glassDeduction - 1mm/2',
            rounding: policy,
          ),
        ]);
        final c = calculateGridWindow(_mixed(s), s, formulas: set);
        final base = calculateGridWindow(_mixed(s), s);
        final sashCell = c.cells.firstWhere((x) => x.sashWidthMm != null);
        final baseCell = base.cells.firstWhere((x) => x.sashWidthMm != null);
        final w = baseCell.glassWidthMm;
        expect(sashCell.glassWidthMm, w + delta);
        final r = c.formulaTrace!.roundings;
        expect(r.length, 4, reason: policy.name); // two sashes, w and h
        expect(r.first.exactMm, Rational(BigInt.from(2 * w - 1), BigInt.two));
        expect(r.first.mm, w + delta);
        expect(r.first.policy, policy);
        expect(r.first.locationAr, contains('عرض زجاج الضلفة'));
        expect(r.first.noteAr, contains('${2 * w - 1}/2'));
      }
    });

    test('a fraction under the exact policy is refused in Arabic', () {
      final s = _system();
      final set = FormulaSet([
        _f(FormulaTarget.sashGlass, 'sash - 2*glassDeduction - 1mm/2'),
      ]);
      expect(
        () => calculateGridWindow(_mixed(s), s, formulas: set),
        throwsA(
          isA<FormulaRejection>()
              .having((e) => e.kind, 'kind', FormulaRejectionKind.formulaError)
              .having(
                (e) => e.formulaError?.code,
                'code',
                FormulaErrorCode.notWholeMillimetre,
              )
              .having(
                (e) => e.messageAr,
                'messageAr',
                contains('ليست مليمتراً'),
              )
              .having((e) => e.messageAr, 'messageAr', contains('زجاج الضلفة'))
              .having((e) => e.locationAr, 'locationAr', contains('العمود 1')),
        ),
      );
    });
  });

  group('impossible results are refused', () {
    final s = _system();
    final d = _mixed(s);

    test('division by zero', () {
      final set = FormulaSet([
        _f(
          FormulaTarget.mullionLength,
          'span / (deductStart - deductStart) * 1mm',
        ),
      ]);
      expect(
        () => calculateGridWindow(d, s, formulas: set),
        throwsA(
          isA<FormulaRejection>()
              .having(
                (e) => e.formulaError?.code,
                'code',
                FormulaErrorCode.divisionByZero,
              )
              .having(
                (e) => e.messageAr,
                'messageAr',
                contains('قسمة على صفر'),
              ),
        ),
      );
    });

    test('zero and negative results', () {
      expect(
        () => calculateGridWindow(
          d,
          s,
          formulas: FormulaSet([_f(FormulaTarget.sashSpan, 'span - span')]),
        ),
        _formulaRejected(FormulaRejectionKind.notPositive),
      );
      expect(
        () => calculateGridWindow(
          d,
          s,
          formulas: FormulaSet([_f(FormulaTarget.fixedGlass, 'span - 5000mm')]),
        ),
        throwsA(
          isA<FormulaRejection>()
              .having((e) => e.kind, 'kind', FormulaRejectionKind.notPositive)
              .having((e) => e.resultMm, 'resultMm', lessThan(0))
              .having((e) => e.messageAr, 'messageAr', contains('موجباً')),
        ),
      );
    });

    test('larger than its span or sash', () {
      expect(
        () => calculateGridWindow(
          d,
          s,
          formulas: FormulaSet([_f(FormulaTarget.sashSpan, 'span + 1mm')]),
        ),
        _formulaRejected(FormulaRejectionKind.exceedsLimit),
      );
      expect(
        () => calculateGridWindow(
          d,
          s,
          formulas: FormulaSet([_f(FormulaTarget.sashGlass, 'sash + 1mm')]),
        ),
        _formulaRejected(FormulaRejectionKind.exceedsLimit),
      );
    });

    test('a cut shorter than the finished piece', () {
      expect(
        () => calculateGridWindow(
          d,
          s,
          formulas: FormulaSet([_f(FormulaTarget.cutLength, 'finished - 1mm')]),
        ),
        throwsA(
          isA<FormulaRejection>()
              .having(
                (e) => e.kind,
                'kind',
                FormulaRejectionKind.shorterThanFinished,
              )
              .having((e) => e.messageAr, 'messageAr', contains('أقصر')),
        ),
      );
    });

    test('a formula path still keeps the engine checks', () {
      final noFixed = _system(fixedAtMullion: null);
      expect(
        () =>
            calculateGridWindow(_mixed(noFixed), noFixed, formulas: equivalent),
        throwsA(
          isA<EngineRejection>().having(
            (e) => e.reason,
            'reason',
            RejectionReason.unsupportedOpening,
          ),
        ),
      );
    });
  });

  group('approval', () {
    final approvedSystem = _system(
      approval: FormulaApproval.approved,
      provenance: _verified,
    );

    GridWindowCalculation complete(FormulaSet? set) {
      final c = calculateGridWindow(
        _mixed(approvedSystem),
        approvedSystem,
        formulas: set,
      );
      // The engine leaves materials uncalculated today; build the same
      // result as if they were all calculated, to test the formula clause.
      return GridWindowCalculation(
        measuredWidthMm: c.measuredWidthMm,
        measuredHeightMm: c.measuredHeightMm,
        windowQuantity: c.windowQuantity,
        system: c.system,
        cells: c.cells,
        pieces: c.pieces,
        glass: c.glass,
        notCalculated: const {},
        formulaTrace: c.formulaTrace,
      );
    }

    test('assumption formulas keep a result out of production', () {
      expect(complete(null).isProductionApproved, isTrue);
      final assumed = complete(equivalent);
      expect(assumed.isSystemApproved, isTrue);
      expect(assumed.formulaTrace!.allFormulasVerified, isFalse);
      expect(assumed.isProductionApproved, isFalse);
      final oneAssumed = complete(
        FormulaSet([
          _f(
            FormulaTarget.sashSpan,
            'span - deductStart - deductEnd',
            provenance: _verified,
          ),
          _f(FormulaTarget.cutLength, 'finished + weld*weldedEnds'),
        ]),
      );
      expect(oneAssumed.isProductionApproved, isFalse);
      final verified = complete(
        fixedNumberEquivalentFormulas(provenance: _verified),
      );
      expect(verified.isProductionApproved, isTrue);
      final catalogue = complete(
        fixedNumberEquivalentFormulas(
          provenance: const Provenance(
            source: 'catalogue',
            evidence: EvidenceLevel.catalogueVerified,
          ),
        ),
      );
      expect(catalogue.isProductionApproved, isTrue);
      final reference = complete(
        fixedNumberEquivalentFormulas(
          provenance: const Provenance(
            source: 'pdf',
            evidence: EvidenceLevel.referenceDocument,
          ),
        ),
      );
      expect(reference.isProductionApproved, isFalse);
    });

    test('a real calculation with formulas is never production approved', () {
      final c = calculateGridWindow(
        _mixed(approvedSystem),
        approvedSystem,
        formulas: equivalent,
      );
      expect(c.isProductionApproved, isFalse);
    });
  });

  group('snapshots', () {
    final s = _system();
    final changing = FormulaSet([
      _f(FormulaTarget.sashSpan, 'span - deductStart - deductEnd - 1mm'),
      _f(
        FormulaTarget.sashGlass,
        'sash - 2*glassDeduction - 1mm/2',
        rounding: MillimetrePolicy.ceil,
        version: 3,
      ),
    ]);

    test('a snapshot with formulas round-trips and recalculates with them', () {
      final snap = DesignSnapshot.calculate(_mixed(s), s, formulas: changing);
      final text = jsonEncode(snap.toJson());
      final back = DesignSnapshot.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(jsonEncode(back.toJson()), text);
      expect(
        jsonEncode(back.formulas!.toJson()),
        jsonEncode(changing.toJson()),
      );
      final trace = back.result!.formulaTrace!;
      expect(trace[FormulaTarget.sashGlass].formula!.formulaVersion, 3);
      expect(trace.roundings, isNotEmpty);
      expect(
        _canon(back.result!),
        _canon(calculateGridWindow(_mixed(s), s, formulas: changing)),
      );
      expect(
        _canon(back.result!),
        isNot(_canon(calculateGridWindow(_mixed(s), s))),
      );
    });

    test('dropping the formulas from a stored snapshot is detected', () {
      final json =
          jsonDecode(
                jsonEncode(
                  DesignSnapshot.calculate(
                    _mixed(s),
                    s,
                    formulas: changing,
                  ).toJson(),
                ),
              )
              as Map<String, Object?>;
      json.remove('formulas');
      expect(() => DesignSnapshot.fromJson(json), throwsFormatException);
    });

    test('a stored result that does not match its formulas is refused', () {
      final json =
          jsonDecode(
                jsonEncode(
                  DesignSnapshot.calculate(
                    _mixed(s),
                    s,
                    formulas: changing,
                  ).toJson(),
                ),
              )
              as Map<String, Object?>;
      json['formulas'] = equivalent.toJson();
      expect(() => DesignSnapshot.fromJson(json), throwsFormatException);
    });

    test('a fixed-number snapshot writes no formulas key', () {
      final snap = DesignSnapshot.calculate(_mixed(s), s);
      expect(snap.formulas, isNull);
      expect(snap.toJson().containsKey('formulas'), isFalse);
      expect(
        (snap.toJson()['result']! as Map).containsKey('formulaTrace'),
        isFalse,
      );
    });

    test('a snapshot written by 7b015d2 reads and recalculates the same', () {
      final text = File(
        'test/formulas/snapshot_7b015d2_atlantik_1700x1450.json',
      ).readAsStringSync().trim();
      final snap = DesignSnapshot.fromJson(
        jsonDecode(text) as Map<String, Object?>,
      );
      expect(snap.formulas, isNull);
      expect(snap.algorithmVersion, engineAlgorithmVersion);
      expect(jsonEncode(snap.toJson()), text);
      expect(
        jsonEncode(gridCalculationToJson(snap.result!)),
        jsonEncode(
          gridCalculationToJson(calculateGridWindow(snap.design, snap.system)),
        ),
      );
    });

    test('formulas on a legacy algorithm version are refused', () {
      expect(
        () => DesignSnapshot(
          design: _mixed(s),
          system: s,
          algorithmVersion: 0,
          formulas: changing,
        ),
        throwsArgumentError,
      );
    });

    test('a broken formulas field is a FormatException', () {
      final json =
          jsonDecode(
                jsonEncode(DesignSnapshot.calculate(_mixed(s), s).toJson()),
              )
              as Map<String, Object?>;
      json['formulas'] = 'span';
      expect(() => DesignSnapshot.fromJson(json), throwsFormatException);
    });

    test('the formula trace JSON is strict', () {
      final c = calculateGridWindow(_mixed(s), s, formulas: changing);
      final j =
          jsonDecode(jsonEncode(gridCalculationToJson(c)))
              as Map<String, Object?>;
      expect(
        jsonEncode(gridCalculationToJson(gridCalculationFromJson(j))),
        jsonEncode(j),
      );
      final broken = Map<String, Object?>.of(j)
        ..['formulaTrace'] = {'targets': <Object?>[], 'roundings': <Object?>[]};
      expect(() => gridCalculationFromJson(broken), throwsFormatException);
    });
  });

  group('golden cases with formulas', () {
    Map<String, Object?> load(String name) =>
        jsonDecode(File('test/golden/$name').readAsStringSync())
            as Map<String, Object?>;

    test('the formulas sample case carries and uses its formulas', () async {
      final c = await cli.loadGoldenCaseFile(
        'test/golden/atlantik750_middle_sash_formulas_1700x1450.json',
      );
      expect(c.formulas!.formulas.length, 5);
      final r = compareGoldenCase(c);
      expect(r.status, GoldenStatus.match);
      expect(r.notesAr.join('\n'), contains('بالمعادلة equivalent.sashSpan'));
      expect(
        jsonEncode(GoldenCase.fromJson(c.toJson()).toJson()),
        jsonEncode(c.toJson()),
      );
    });

    test('a formula that changes the cut shows as a mismatch', () {
      final json = load('atlantik750_two_sashes_1500x1500.json')
        ..['formulas'] = FormulaSet([
          _f(FormulaTarget.sashSpan, 'span - deductStart - deductEnd - 1mm'),
        ]).toJson();
      final r = compareGoldenCase(GoldenCase.fromJson(json));
      expect(r.status, GoldenStatus.mismatch);
      expect(r.pieceProblems, isNotEmpty);
    });

    test('a refused formula makes the case unsupported, in Arabic', () {
      final json = load('atlantik750_two_sashes_1500x1500.json')
        ..['formulas'] = FormulaSet([
          _f(FormulaTarget.sashGlass, 'sash - 2*glassDeduction - 1mm/2'),
        ]).toJson();
      final r = compareGoldenCase(GoldenCase.fromJson(json));
      expect(r.status, GoldenStatus.unsupported);
      expect(r.unsupportedReasonAr, contains('معادلة مرفوضة'));
    });

    test('formulas are for window cases only', () {
      final json = load('perge_sliding_two_sashes_1500x1200.json')
        ..['formulas'] = equivalent.toJson();
      expect(
        () => GoldenCase.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('formulas'),
          ),
        ),
      );
    });

    test('--formulas on the command line', () async {
      final out = StringBuffer();
      final code = await cli.runGolden([
        '--formulas',
        'test/formulas/fixed_equivalent.json',
        'test/golden',
      ], out);
      expect(code, 0, reason: out.toString());
      expect(out.toString(), contains('المعادلات من'));
      expect(out.toString(), contains('طابقت 9'));
      final usage = StringBuffer();
      expect(await cli.runGolden(['--formulas'], usage), 64);
      expect(
        await cli.runGolden([
          '--formulas',
          'test/formulas/missing.json',
          'test/golden',
        ], usage),
        64,
      );
      expect(
        await cli.runGolden([
          '--formulas',
          'test/golden/atlantik750_tilt_600x600.json',
          'test/golden',
        ], usage),
        64,
      );
      expect(usage.toString(), contains('ملف المعادلات غير صالح'));
    });
  });
}
