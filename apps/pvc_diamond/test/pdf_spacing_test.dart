import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_diamond/documents/cut_sheet_pdf.dart';

void main() {
  test('a space after a tailed letter is doubled, once', () {
    expect(pdfSpacing('عرض سعر رقم 5'), 'عرض سعر  رقم 5');
    expect(pdfSpacing('سعر الوحدة'), 'سعر  الوحدة');
    expect(pdfSpacing('بالمتر المربع'), 'بالمتر  المربع');
    expect(pdfSpacing('طاولة جبنز مربعة'), 'طاولة جبنز  مربعة');
    // Already doubled, at the end, or not a tailed letter: unchanged.
    expect(pdfSpacing('سعر  رقم'), 'سعر  رقم');
    expect(pdfSpacing('سعر'), 'سعر');
    expect(pdfSpacing('عرض سعة'), 'عرض سعة');
    expect(pdfSpacing('1800 × 1500'), '1800 × 1500');
  });
}
