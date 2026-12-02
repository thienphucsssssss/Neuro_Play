import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';
import 'package:game_tri_tue/games/rubik/cube_render_controller.dart';

void main() {
  test(
    'confirms once, ignores old messages and recovers the last confirmed state',
    () async {
      final calls = <(String, Object?)>[];
      Future<void> send(String method, Object? args) async =>
          calls.add((method, args));
      final view = CubeRenderController(CubeState.solved);
      addTearDown(view.dispose);
      final gestures = <String>[];
      void deliver(int generation, Map<String, Object> event) => view.receive(
        generation,
        jsonEncode(event),
        colors: const {},
        onMove: (move) => gestures.add('$move'),
      );
      Map<String, Object> lastCall() => calls.last.$2! as Map<String, Object>;
      void finish(int generation, {String? facelets}) => deliver(generation, {
        'event': 'onMoveFinished',
        'commandId': lastCall()['commandId']!,
        'facelets': facelets ?? lastCall()['facelets']!,
      });

      final first = view.attach(send, interactive: true);
      deliver(first, {'event': 'onReady'});
      expect(calls.last.$1, 'setState');
      finish(first);
      expect(view.isIdle, isTrue);
      final move = CubeMove.parse("F'");
      deliver(first, {'event': 'onMoveRequested', 'move': "F'"});
      expect(gestures, ["F'"]);
      final moved = CubeState.solved.apply(move);
      final turn = view.turn(moved, move, 260);
      deliver(first, {'event': 'onMoveRequested', 'move': 'R'});
      expect(gestures, hasLength(1));
      finish(first);
      expect(await turn, isTrue);
      finish(first, facelets: CubeState.solvedFacelets);
      expect(view.error, isNull);

      final failed = view.turn(CubeState.solved, move.inverse, 260);
      finish(first, facelets: moved.facelets);
      expect(await failed, isFalse);
      expect(view.error, isNotNull);
      final second = view.attach(send, interactive: false);
      deliver(second, {'event': 'onReady'});
      expect(lastCall()['facelets'], moved.facelets);
      finish(first);
      expect(view.isReady, isFalse);
      finish(second);
      expect(view.isIdle, isTrue);
      deliver(second, {'event': 'onMoveRequested', 'move': 'R'});
      expect(gestures, hasLength(1));
    },
  );
}
