import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';

void main() {
  test('matches ranked server facelets for the shared turn sequences', () {
    final cases = jsonDecode(
      File('../server/test-support/rubik-facelets.json').readAsStringSync(),
    ) as List;
    for (final entry in cases.cast<Map<String, dynamic>>()) {
      final moves = (entry['moves'] as List).cast<String>().map(CubeMove.parse);
      expect(CubeState.solved.applyAll(moves).facelets, entry['facelets']);
    }
  });

  const solved = 'UUUUUUUUURRRRRRRRRFFFFFFFFFDDDDDDDDDLLLLLLLLLBBBBBBBBB';
  const scramble = ['R', "U'", 'F2', 'L', 'D2', "B'", 'R2'];
  final moves = scramble.map(CubeMove.parse).toList();
  final scrambled = CubeState.solved.applyAll(moves);

  test('serializes Kociemba order and checks counts and centers', () {
    expect(CubeState.solved.facelets, solved);
    expect(CubeState.parse(scrambled.facelets).facelets, scrambled.facelets);
    expect(() => CubeState.parse('U'), throwsFormatException);
    expect(
      () => CubeState.parse(solved.replaceFirst('U', 'x')),
      throwsFormatException,
    );
    expect(
      () => CubeState.parse(solved.replaceFirst('U', 'R')),
      throwsFormatException,
    );
    expect(() => CubeMove.parse('R3'), throwsFormatException);
  });

  for (final face in CubeFace.values) {
    test('${face.letter} uses four quarters, two halves and inverse turns', () {
      final turn = CubeMove(face);
      final half = CubeMove(face, turns: 2);
      expect(
        scrambled.applyAll(List.filled(4, turn)).facelets,
        scrambled.facelets,
      );
      expect(
        scrambled.applyAll([turn, turn]).facelets,
        scrambled.apply(half).facelets,
      );
      expect(
        scrambled.applyAll([turn, turn.inverse]).facelets,
        scrambled.facelets,
      );
      expect(scrambled.applyAll([half, half]).facelets, scrambled.facelets);
    });
  }

  test('clockwise F moves the U bottom row onto the R left column', () {
    final rotated = CubeState.solved.apply(CubeMove.parse('F')).facelets;
    expect([rotated[9], rotated[12], rotated[15]], ['U', 'U', 'U']);
    expect(rotated.substring(6, 9), 'LLL');
    expect(rotated.substring(27, 30), 'RRR');
  });

  test('reverses a mixed scramble in reverse move order', () {
    expect(scrambled.isSolved, isFalse);
    expect(
      scrambled.applyAll(moves.reversed.map((move) => move.inverse)).facelets,
      solved,
    );
  });
}
