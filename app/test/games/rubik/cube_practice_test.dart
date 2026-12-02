import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';
import 'package:game_tri_tue/games/rubik/cube_practice.dart';

Future<bool> _ack(CubeState _, CubeMove? _) async => true;

void main() {
  const seed = 481;
  final scramble = CubePractice.scramble(Random(seed));
  final solution = scramble.moves.reversed.map((move) => move.inverse).toList();

  test('generates a reproducible unsolved state from 20 legal turns', () {
    expect(scramble.moves, hasLength(20));
    expect(scramble.board.isSolved, isFalse);
    expect(scramble.board.applyAll(solution).isSolved, isTrue);
    expect(
      CubePractice.scramble(Random(seed)).board.facelets,
      scramble.board.facelets,
    );
    for (var i = 1; i < scramble.moves.length; i++) {
      expect(scramble.moves[i].face, isNot(scramble.moves[i - 1].face));
    }
  });

  test(
    'keeps confirmed state until render and restores it on undo and reset',
    () async {
      final game = CubePractice((_) async => solution, random: Random(seed));
      addTearDown(game.dispose);
      final start = game.board.facelets;
      final turn = CubeMove.parse('R2');
      final confirmed = Completer<bool>();
      final pending = game.play(turn, (_, _) => confirmed.future);
      expect(game.board.facelets, start);
      expect(game.moveCount, 0);
      expect(await game.play(turn, _ack), isFalse);
      confirmed.complete(false);
      expect(await pending, isFalse);
      expect(game.board.facelets, start);

      expect(await game.play(turn, _ack), isTrue);
      expect(game.moveCount, 1);
      expect(
        await game.undo((board, reverse) async {
          expect(board.facelets, start);
          expect(reverse.toString(), 'R2');
          return true;
        }),
        isTrue,
      );
      expect(game.moveCount, 0);
      await game.play(CubeMove.parse("F'"), _ack);
      expect(await game.reset(_ack), isTrue);
      expect(game.board.facelets, start);
      expect(game.moveCount, 0);
      expect(await game.shuffle(_ack), isTrue);
      expect(game.board.facelets, isNot(start));
      expect(game.moveCount, 0);
    },
  );

  test(
    'requests the confirmed state and consumes one hint without another call',
    () async {
      var requests = 0;
      final game = CubePractice((board) async {
        expect(board.facelets, scramble.board.facelets);
        requests++;
        return solution;
      }, random: Random(seed));
      addTearDown(game.dispose);
      await game.requestHint();
      expect(game.hint.toString(), solution[0].toString());
      await game.play(game.hint!, _ack);
      expect(game.moveCount, 1);
      expect(game.hint.toString(), solution[1].toString());
      expect(game.board.applyAll(game.solution).isSolved, isTrue);
      await game.requestHint();
      expect(requests, 1);
      final otherFace = CubeFace.values.firstWhere(
        (face) => face != game.hint!.face,
      );
      await game.play(CubeMove(otherFace), _ack);
      expect(game.hint, isNull);
    },
  );

  test(
    'drops a late reply even if undo returned to the original board',
    () async {
      final stale = Completer<List<CubeMove>>();
      final game = CubePractice((_) => stale.future, random: Random(seed));
      addTearDown(game.dispose);
      final request = game.requestHint();
      expect(game.isRequesting, isTrue);
      await game.play(CubeMove.parse('L'), _ack);
      await game.undo(_ack);
      stale.complete(solution);
      await request;
      expect(game.board.facelets, scramble.board.facelets);
      expect(game.hint, isNull);
      expect(game.isRequesting, isFalse);
    },
  );

  test(
    'keeps the board through an API error and plays every remaining hint',
    () async {
      var attempts = 0;
      final game = CubePractice((_) async {
        if (++attempts == 1) throw const AuthRequestException('Thử lại sau.');
        return solution;
      }, random: Random(seed));
      addTearDown(game.dispose);
      await game.requestHint();
      expect(game.hintError, 'Thử lại sau.');
      expect(game.board.facelets, scramble.board.facelets);
      await game.requestHint();
      expect(game.hintError, isNull);
      while (game.hint != null) {
        expect(await game.play(game.hint!, _ack), isTrue);
      }
      expect(game.board.isSolved, isTrue);
      await game.requestHint();
      expect(attempts, 2);
      expect(game.moveCount, solution.length);
    },
  );
}
