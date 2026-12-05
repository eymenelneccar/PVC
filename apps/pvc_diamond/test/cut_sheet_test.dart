import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';
import 'package:pvc_diamond/features/designer/design_state.dart';
import 'package:pvc_engine/pvc_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => lengthUnit.value = LengthUnit.mm);

  test('sizes are never flipped by right-to-left layout', () {
    expect(directionFor('423 × 1302'), pw.TextDirection.ltr);
    expect(directionFor('45° / 45°'), pw.TextDirection.ltr);
    expect(directionFor('زجاج ضلفة'), pw.TextDirection.rtl);
    expect(directionFor('6 لوح'), pw.TextDirection.rtl);
  });

  test('cut sheet PDF builds with Arabic fonts and the real result', () async {
    final columns = [
      EditableColumn(860, [EditableRow(1500, OpeningMode.hingedLeft)]),
      EditableColumn(640, [
        EditableRow(450, OpeningMode.tilt),
        EditableRow(1050, OpeningMode.hingedRight),
      ]),
    ];
    final layout = resolveLayout(
      width: '1500',
      height: '1500',
      quantity: '2',
      columns: columns,
    );
    final calc = calculateGridWindow(
      layout.toDesign(experimentalAtlantik750.reference),
      experimentalAtlantik750,
    );
    final bytes = await buildCutSheetPdf(
      CutSheetData(
        title: 'جامع جبالة - صحن الجامع',
        layout: layout,
        calculation: calc,
        createdAt: DateTime.utc(2026, 12, 5, 9),
      ),
      await PdfFonts.load(),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(20000), reason: 'fonts are embedded');
    final out = Directory('build/test-output')..createSync(recursive: true);
    File('${out.path}/cut_sheet.pdf').writeAsBytesSync(bytes);
  });
}
