import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/games/ranked/ranked_round.dart';
import 'package:game_tri_tue/games/round_clock.dart';
import 'package:game_tri_tue/scores/competition_api.dart';

void main() {
  test(
    'lost final move and submission responses retry the same server requests',
    () async {
      final api = _RankedApi();
      var now = const Duration(seconds: 10);
      final round = RankedRound(
        game: ScoreGame.puzzle,
        api: api,
        authorize: _authorize,
        clock: RoundClock(now: () => now),
      );
      addTearDown(round.dispose);
      await round.start(ScoreDifficulty.easy);
      final board = round.puzzle!.tiles;
      await round.move(0);
      expect(api.moves, isEmpty);

      await round.move(8);
      expect(round.hasPendingMove, isTrue);
      expect(round.puzzle!.tiles, board);
      expect(round.result, isNull);

      now += const Duration(seconds: 100);
      await round.retryMove();
      expect(api.moves, [api.moves.first, api.moves.first]);
      expect(round.puzzle!.isSolved, isTrue);
      expect(round.phase, RankedPhase.saveFailed);
      expect(round.elapsed, const Duration(seconds: 9));
      expect(round.result, isNull);
      expect(round.canMove, isFalse);

      await round.retrySave();
      expect(api.submissions, ['23', '23']);
      expect(round.phase, RankedPhase.completed);
      expect(round.result?.score, 977);
      expect(round.moveCount, 1);
    },
  );

  test('Caro app records the authoritative X and O for replay', () async {
    final api = _RankedApi(caro: true);
    final round = RankedRound(
      game: ScoreGame.caro,
      api: api,
      authorize: _authorize,
    );
    addTearDown(round.dispose);
    await round.start(ScoreDifficulty.easy);
    await round.move(112);
    await round.retryMove();
    expect(round.caroMoves.map((move) => move.index), [112, 113]);
    expect(round.moveCount, 2);
    expect(api.submissions, isEmpty);
  });
}

Future<T> _authorize<T>(Future<T> Function(String) call) => call('test-token');

class _RankedApi implements CompetitionApi {
  _RankedApi({this.caro = false});

  final bool caro;
  final moves = <RankedMove>[];
  final submissions = <String>[];

  @override
  Future<RankedStart> startRanked(
    String token,
    ScoreGame game,
    ScoreDifficulty difficulty,
  ) async => RankedStart(
    sessionId: '23',
    difficulty: difficulty,
    elapsedSec: 0,
    board: caro ? List.filled(225, 0) : const [1, 2, 3, 4, 5, 6, 7, 0, 8],
  );

  @override
  Future<RankedReceipt> moveRanked(
    String token,
    ScoreGame game,
    RankedMove move,
  ) async {
    moves.add(move);
    if (moves.length == 1) throw const AuthRequestException('Mất phản hồi.');
    final caroBoard = List<int>.filled(225, 0);
    caroBoard[112] = 1;
    caroBoard[113] = 2;
    return RankedReceipt(
      moveNo: move.moveNo,
      board: caro ? caroBoard : const [1, 2, 3, 4, 5, 6, 7, 8, 0],
      moveCount: caro ? 2 : 1,
      computerCellIndex: caro ? 113 : null,
      elapsedSec: 9,
      outcome: caro ? null : RoundOutcome.solved,
    );
  }

  @override
  Future<RankedResult> submitRanked(
    String token,
    ScoreGame game,
    String sessionId,
  ) async {
    submissions.add(sessionId);
    if (submissions.length == 1) {
      throw const AuthRequestException('Mất phản hồi.');
    }
    return RankedResult(
      sessionId: sessionId,
      game: game,
      difficulty: ScoreDifficulty.easy,
      outcome: RoundOutcome.solved,
      durationSec: 9,
      score: 977,
      moveCount: 1,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
