import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../auth/auth_controller.dart';
import '../../auth/auth_models.dart';
import 'cube.dart';
import 'cube_solve_api.dart';

typedef RenderPracticeCube = Future<bool> Function(
  CubeState board,
  CubeMove? move,
);

class CubePractice extends ChangeNotifier {
  CubePractice(this._solve, {Random? random}) : _random = random ?? Random() {
    _start = _board = scramble(_random).board;
  }

  final RequestCubeSolution _solve;
  final Random _random;
  final _history = <({CubeState before, CubeMove move})>[];
  late CubeState _start;
  late CubeState _board;
  List<CubeMove> _solution = const [];
  int _revision = 0;
  bool _transitioning = false;
  bool _requesting = false;
  bool _disposed = false;
  String? _hintError;

  CubeState get board => _board;
  int get moveCount => _history.length;
  CubeMove? get lastMove => _history.lastOrNull?.move;
  List<CubeMove> get solution => _solution;
  CubeMove? get hint => _solution.firstOrNull;
  bool get isMoving => _transitioning;
  bool get isRequesting => _requesting;
  String? get hintError => _hintError;

  static ({CubeState board, List<CubeMove> moves}) scramble(Random random) {
    while (true) {
      final moves = <CubeMove>[];
      for (var i = 0; i < 20; i++) {
        final faces = CubeFace.values
            .where((face) => face != moves.lastOrNull?.face)
            .toList();
        moves.add(
          CubeMove(
            faces[random.nextInt(faces.length)],
            turns: 1 + random.nextInt(3),
          ),
        );
      }
      final board = CubeState.solved.applyAll(moves);
      if (!board.isSolved) {
        return (board: board, moves: List.unmodifiable(moves));
      }
    }
  }

  Future<void> requestHint() async {
    if (_disposed ||
        _requesting ||
        _transitioning ||
        board.isSolved ||
        _solution.isNotEmpty) {
      return;
    }
    final revision = _revision;
    final snapshot = _board;
    _requesting = true;
    _hintError = null;
    notifyListeners();
    try {
      final moves = await _solve(snapshot);
      if (_disposed || revision != _revision) return;
      if (moves.isEmpty || !snapshot.applyAll(moves).isSolved) {
        throw const AuthRequestException('Phản hồi gợi ý không hợp lệ.');
      }
      _solution = List.unmodifiable(moves);
    } on Exception catch (error) {
      if (!_disposed && revision == _revision) {
        _hintError = authErrorMessage(error);
      }
    } finally {
      if (!_disposed && revision == _revision) {
        _requesting = false;
        notifyListeners();
      }
    }
  }

  Future<bool> play(CubeMove move, RenderPracticeCube render) {
    final before = _board;
    return _change(_board.apply(move), move, render, () {
      final next = hint;
      _history.add((before: before, move: move));
      if (move.face == next?.face &&
          move.turns == next?.turns &&
          move.slice == next?.slice) {
        _solution = List.unmodifiable(_solution.skip(1));
      } else {
        _solution = const [];
      }
    });
  }

  Future<bool> undo(RenderPracticeCube render) {
    final last = _history.lastOrNull;
    if (last == null) return Future.value(false);
    return _change(last.before, last.move.inverse, render, () {
      _history.removeLast();
      _solution = const [];
    });
  }

  Future<bool> reset(RenderPracticeCube render) => _restart(_start, render);

  Future<bool> shuffle(RenderPracticeCube render) =>
      _restart(scramble(_random).board, render);

  Future<bool> _restart(CubeState target, RenderPracticeCube render) =>
      _change(target, null, render, () {
        _start = target;
        _history.clear();
        _solution = const [];
      });

  Future<bool> _change(
    CubeState target,
    CubeMove? move,
    RenderPracticeCube render,
    VoidCallback commit,
  ) async {
    if (_disposed || _transitioning) return false;
    _transitioning = true;
    notifyListeners();
    try {
      if (!await render(target, move) || _disposed) return false;
      _board = target;
      _revision++;
      _requesting = false;
      _hintError = null;
      commit();
      return true;
    } finally {
      if (!_disposed) {
        _transitioning = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
