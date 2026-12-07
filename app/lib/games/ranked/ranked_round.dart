import 'package:flutter/foundation.dart';

import '../../auth/auth_controller.dart';
import '../../auth/auth_models.dart';
import '../../scores/competition_api.dart';
import '../caro/caro_board.dart';
import '../sliding/sliding_board.dart';
import '../round_clock.dart';

typedef AuthorizeCompetition = Future<T> Function<T>(
  Future<T> Function(String),
);

enum RankedPhase {
  choosing,
  loading,
  loadFailed,
  playing,
  saving,
  saveFailed,
  completed,
  expired,
}

final class RankedRound extends ChangeNotifier {
  RankedRound({
    required this.game,
    required this.api,
    required this.authorize,
    RoundClock? clock,
  }) : _clock = clock ?? RoundClock();

  final ScoreGame game;
  final CompetitionApi api;
  final AuthorizeCompetition authorize;
  final RoundClock _clock;
  RankedPhase phase = RankedPhase.choosing;
  ScoreDifficulty? difficulty;
  SlidingBoard? puzzle;
  CaroBoard? caro;
  final _caroMoves = <CaroMove>[];
  RankedResult? result;
  RoundOutcome? outcome;
  String? error;
  String? _session;
  RankedMove? _pending;
  int _nextMove = 1;
  int moveCount = 0;
  int _elapsedSec = 0;
  bool _sending = false;
  bool _disposed = false;

  List<CaroMove> get caroMoves => List.unmodifiable(_caroMoves);
  int? get lastCaroMove => _caroMoves.isEmpty ? null : _caroMoves.last.index;
  bool get sending => _sending;
  bool get canMove => phase == RankedPhase.playing && _pending == null;
  bool get hasPendingMove => _pending != null;
  Duration get elapsed =>
      Duration(seconds: _elapsedSec) +
      (phase == RankedPhase.playing ? _clock.elapsed : Duration.zero);

  Future<void> start(ScoreDifficulty level) async {
    if (phase == RankedPhase.loading ||
        phase == RankedPhase.saving ||
        _sending) {
      return;
    }
    if ((game != ScoreGame.puzzle && game != ScoreGame.caro) ||
        !game.difficulties.contains(level)) {
      return;
    }
    difficulty = level;
    phase = RankedPhase.loading;
    outcome = null;
    result = null;
    error = null;
    puzzle = null;
    caro = null;
    _caroMoves.clear();
    _session = null;
    _pending = null;
    _nextMove = 1;
    moveCount = 0;
    _change();
    try {
      final start = await authorize(
        (token) => api.startRanked(token, game, level),
      );
      if (_disposed) return;
      if (start.difficulty != level ||
          !RegExp(r'^[1-9][0-9]*$').hasMatch(start.sessionId) ||
          start.elapsedSec < 0) {
        throw const FormatException('Invalid session');
      }
      _applyBoard(start.board);
      _session = start.sessionId;
      _elapsedSec = start.elapsedSec;
      _clock.start();
      phase = RankedPhase.playing;
    } on Exception catch (failure) {
      phase = RankedPhase.loadFailed;
      error = _message(failure);
    } finally {
      _change();
    }
  }

  void chooseAgain() {
    if (phase == RankedPhase.loadFailed ||
        phase == RankedPhase.completed ||
        phase == RankedPhase.expired) {
      phase = RankedPhase.choosing;
      error = null;
      _change();
    }
  }

  Future<void> move(int index) async {
    if (!canMove) return;
    final legal = game == ScoreGame.puzzle
        ? puzzle!.legalMoves.contains(index)
        : caro!.isEmpty(index);
    if (!legal) return;
    _pending = (sessionId: _session!, moveNo: _nextMove, cellIndex: index);
    await retryMove();
  }

  Future<void> retryMove() async {
    final pending = _pending;
    if (pending == null || _sending || phase != RankedPhase.playing) return;
    _sending = true;
    error = null;
    _change();
    try {
      final received = await authorize(
        (token) => api.moveRanked(token, game, pending),
      );
      if (_disposed) return;
      if (received.moveNo != pending.moveNo ||
          received.moveCount <= moveCount ||
          received.elapsedSec < 0) {
        throw const FormatException('Invalid move receipt');
      }
      final reply = received.computerCellIndex;
      if (game == ScoreGame.caro &&
          (reply != null && (reply < 0 || reply >= CaroBoard.cellCount) ||
              reply == null && received.outcome == null)) {
        throw const FormatException('Invalid Caro move receipt');
      }
      _applyBoard(received.board);
      if (game == ScoreGame.caro) {
        _caroMoves.add((index: pending.cellIndex, mark: CaroMark.x));
        if (reply != null) _caroMoves.add((index: reply, mark: CaroMark.o));
      }
      moveCount = received.moveCount;
      _elapsedSec = received.elapsedSec;
      _clock.start();
      _nextMove++;
      _pending = null;
      outcome = received.outcome;
      if (outcome != null) phase = RankedPhase.saving;
    } on Exception catch (failure) {
      error = _message(failure);
      if (failure is AuthRequestException) {
        if (failure.statusCode == 404 || failure.statusCode == 409) {
          _pending = null;
          phase = RankedPhase.expired;
        } else if (failure.statusCode == 422) {
          _pending = null;
        }
      }
    } finally {
      _sending = false;
      _change();
    }
    if (!_disposed && phase == RankedPhase.saving) await _save();
  }

  Future<void> retrySave() async {
    if (phase != RankedPhase.saveFailed) return;
    phase = RankedPhase.saving;
    await _save();
  }

  Future<void> _save() async {
    error = null;
    _change();
    try {
      final saved = await authorize(
        (token) => api.submitRanked(token, game, _session!),
      );
      if (_disposed) return;
      if (saved.sessionId != _session ||
          saved.game != game ||
          saved.difficulty != difficulty ||
          saved.outcome != outcome ||
          saved.durationSec != _elapsedSec ||
          saved.moveCount != moveCount ||
          saved.score < 0) {
        throw const FormatException('Invalid stored result');
      }
      result = saved;
      phase = RankedPhase.completed;
    } on Exception catch (failure) {
      error = _message(failure);
      phase = RankedPhase.saveFailed;
    } finally {
      _change();
    }
  }

  void _applyBoard(List<int> board) {
    if (game == ScoreGame.puzzle) {
      final size = difficulty == ScoreDifficulty.easy ? 3 : 4;
      try {
        puzzle = SlidingBoard(size, board);
      } on ArgumentError {
        throw const FormatException('Invalid sliding puzzle');
      }
    } else {
      if (board.length != CaroBoard.cellCount ||
          board.any((value) => value < 0 || value > 2)) {
        throw const FormatException('Invalid Caro board');
      }
      caro = CaroBoard.fromCells(
        board.map(
          (cell) => switch (cell) {
            1 => CaroMark.x,
            2 => CaroMark.o,
            _ => null,
          },
        ),
      );
    }
  }

  String _message(Exception error) => error is FormatException
      ? 'Phản hồi từ máy chủ không hợp lệ.'
      : authErrorMessage(error);

  void _change() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
