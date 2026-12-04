import 'package:pvc_engine/pvc_engine.dart';
import 'package:test/test.dart';

void main() {
  const system = SystemReference(
    id: 'experimental',
    companyName: 'Sample',
    systemName: 'Rectangle',
    version: '0.1',
    approval: FormulaApproval.experimental,
  );
  WindowDesign design(int width, int height, int quantity) => WindowDesign(
    widthMm: width,
    heightMm: height,
    quantity: quantity,
    opening: OpeningMode.fixed,
    system: system,
  );

  test('outer area uses mm and quantity, not glass deductions', () {
    final item = design(1200, 1500, 3);
    expect(item.outerAreaSquareMetres, 1.8);
    expect(item.totalOuterAreaSquareMetres, closeTo(5.4, 0.000001));
  });

  test('invalid dimensions and quantity are rejected at domain boundary', () {
    expect(() => design(0, 1500, 1), throwsArgumentError);
    expect(() => design(1200, -1, 1), throwsArgumentError);
    expect(() => design(1200, 1500, 0), throwsArgumentError);
  });
}
