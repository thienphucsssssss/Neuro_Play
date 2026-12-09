import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';
import 'package:game_tri_tue/games/rubik/scan_orientation.dart';

void main() {
  test(
    'five single arrows cover the six faces from the white starting pose',
    () {
      expect(cubeScanSteps.map((step) => step.pose.front), [
        CubeFace.u,
        CubeFace.f,
        CubeFace.r,
        CubeFace.d,
        CubeFace.b,
        CubeFace.l,
      ]);
      expect(cubeScanSteps.map((step) => step.next), [
        CubeScanTurn.up,
        CubeScanTurn.left,
        CubeScanTurn.up,
        CubeScanTurn.left,
        CubeScanTurn.up,
        null,
      ]);
      for (var i = 0; i < 5; i++) {
        expect(
          cubeScanSteps[i].pose.turn(cubeScanSteps[i].next!),
          cubeScanSteps[i + 1].pose,
        );
      }
    },
  );

  test('photo turns map marked corners to solver indices', () {
    expect(cubeScanSteps.map((step) => step.canonicalCell(0)), [
      0,
      0,
      0,
      2,
      6,
      6,
    ]);
    for (final step in cubeScanSteps) {
      expect(List.generate(9, step.canonicalCell).toSet(), hasLength(9));
      expect(step.canonicalCell(4), 4);
    }
  });
}
