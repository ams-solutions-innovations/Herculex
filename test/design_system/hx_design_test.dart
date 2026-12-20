import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/tokens/hx_design.dart';

void main() {
  test('fromStored maps names and falls back to standard', () {
    expect(HxDesign.fromStored('sage'), HxDesign.sage);
    expect(HxDesign.fromStored('standard'), HxDesign.standard);
    expect(HxDesign.fromStored(null), HxDesign.standard);
    expect(HxDesign.fromStored('frost'), HxDesign.standard);
  });

  test('isSimplified is true only for non-standard designs', () {
    expect(HxDesign.standard.isSimplified, isFalse);
    expect(HxDesign.sage.isSimplified, isTrue);
  });
}
