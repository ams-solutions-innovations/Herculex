import 'package:flutter_test/flutter_test.dart';
import 'package:herculex/design_system/components/hx_doodle.dart';

void main() {
  test('bands follow the canvas examples', () {
    expect(HxReadinessPose.fromScore(86), HxReadinessPose.good);
    expect(HxReadinessPose.fromScore(75), HxReadinessPose.good);
    expect(HxReadinessPose.fromScore(64), HxReadinessPose.okay);
    expect(HxReadinessPose.fromScore(50), HxReadinessPose.okay);
    expect(HxReadinessPose.fromScore(38), HxReadinessPose.rough);
    expect(HxReadinessPose.fromScore(49.9), HxReadinessPose.rough);
  });
  test('odd scores never throw', () {
    expect(HxReadinessPose.fromScore(double.nan), HxReadinessPose.okay);
    expect(HxReadinessPose.fromScore(-5), HxReadinessPose.rough);
    expect(HxReadinessPose.fromScore(140), HxReadinessPose.good);
  });
  test('each pose maps to its drawing', () {
    expect(HxReadinessPose.good.doodle, HxDoodleId.wakeUp);
    expect(HxReadinessPose.okay.doodle, HxDoodleId.coffee);
    expect(HxReadinessPose.rough.doodle, HxDoodleId.roughNight);
  });
}
