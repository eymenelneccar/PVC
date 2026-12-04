/// Initial shared contract. Dimensions are millimetres, never centimetres.
/// A sketch is NOT a manufacturing calculation or an approved system.
enum OpeningMode { fixed, hingedRight, hingedLeft, tilt }

enum FormulaApproval { experimental, approved }

final class SystemReference {
  const SystemReference({
    required this.id,
    required this.companyName,
    required this.systemName,
    required this.version,
    required this.approval,
  });

  final String id;
  final String companyName;
  final String systemName;
  final String version;
  final FormulaApproval approval;
}

final class WindowDesign {
  WindowDesign({
    required this.widthMm,
    required this.heightMm,
    required this.quantity,
    required this.opening,
    required this.system,
  }) {
    if (widthMm <= 0 || heightMm <= 0) {
      throw ArgumentError('Window dimensions must be positive millimetres.');
    }
    if (quantity <= 0) {
      throw ArgumentError.value(quantity, 'quantity', 'Must be positive.');
    }
  }

  final int widthMm;
  final int heightMm;
  final int quantity;
  final OpeningMode opening;
  final SystemReference system;

  /// Outer rectangular area only. Not glass area, billable area or material BOM.
  double get outerAreaSquareMetres => widthMm * heightMm / 1000000;
  double get totalOuterAreaSquareMetres => outerAreaSquareMetres * quantity;
}
