import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';
import 'package:game_tri_tue/games/rubik/cube_timeline.dart';

void main() {
  test('plays an actual Kociemba response forward and back in Dart', () {
    final start = CubeState.parse(
      'DUUBULDBFRBFRRULLLBRDFFFBLURDBFDFDRFRULBLUFDURRBLBDUDL',
    );
    final moves = [
      'D2',
      "L'",
      "D'",
      'L2',
      'U',
      'R2',
      'F',
      'B',
      'L',
      'B',
      "D'",
      'B2',
      'R2',
      "U'",
      'R2',
      "U'",
      'F2',
      'R2',
      "U'",
      'L2',
    ].map(CubeMove.parse).toList();
    final timeline = CubeTimeline(start, moves);
    expect(timeline.states.length, 21);
    expect(timeline.states.last.facelets, CubeState.solvedFacelets);
    for (var i = 1; i < timeline.states.length; i++) {
      final backward = timeline.states[i].apply(timeline.turnBetween(i, i - 1));
      expect(backward.facelets, timeline.states[i - 1].facelets);
    }
    expect(() => timeline.turnBetween(0, 2), throwsArgumentError);
  });
}
