import '../games/caro/caro_board.dart';

enum ScoreGame {
  sudoku('Sudoku'),
  puzzle('Xếp hình'),
  caro('Cờ Caro'),
  rubik('Rubik');

  const ScoreGame(this.label);
  final String label;

  List<ScoreDifficulty> get difficulties => switch (this) {
    puzzle => const [ScoreDifficulty.easy, ScoreDifficulty.hard],
    rubik => const [ScoreDifficulty.medium],
    _ => ScoreDifficulty.values,
  };

  bool get usesSize => this == puzzle || this == rubik;

  String difficultyLabel(ScoreDifficulty difficulty) => switch (this) {
    puzzle => difficulty == ScoreDifficulty.easy ? '3 × 3' : '4 × 4',
    rubik => '3 × 3',
    _ => difficulty.label,
  };
}

enum ScoreDifficulty {
  easy('Dễ'),
  medium('Vừa'),
  hard('Khó');

  const ScoreDifficulty(this.label);
  final String label;
}

enum ScorePeriod {
  week('Tuần'),
  month('Tháng'),
  all('Toàn thời gian');

  const ScorePeriod(this.label);
  final String label;
}

enum RoundOutcome {
  solved('Hoàn thành'),
  win('Thắng'),
  draw('Hòa'),
  loss('Thua');

  const RoundOutcome(this.label);
  final String label;
}

enum ScoreScope {
  global('Toàn cầu'),
  friends('Bạn bè');

  const ScoreScope(this.label);
  final String label;
}

typedef ScoreFilter = ({
  ScoreGame game,
  ScoreDifficulty difficulty,
  ScorePeriod period,
  ScoreScope scope,
});

abstract interface class CompetitionApi {
  Future<RankedStart> startRanked(
    String token,
    ScoreGame game,
    ScoreDifficulty difficulty,
  );
  Future<RankedReceipt> moveRanked(
    String token,
    ScoreGame game,
    RankedMove move,
  );
  Future<RankedResult> submitRanked(
    String token,
    ScoreGame game,
    String sessionId,
  );
  Future<LeaderboardPage> leaderboard(
    String token,
    ScoreFilter filter,
    int page,
    int? asOf, {
    String? scopeVersion,
  });
  Future<ScoreHistoryPage> scoreHistory(
    String token,
    ScoreGame? game,
    int page,
  );
}

typedef RankedMove = ({String sessionId, int moveNo, int cellIndex});

enum ScoreHistorySort { recent, highScore }

abstract interface class FilteredScoreHistoryApi {
  Future<ScoreHistoryPage> filteredHistory(
    String token,
    ScoreGame? game,
    int page, {
    ScoreDifficulty? difficulty,
    ScoreHistorySort sort = ScoreHistorySort.recent,
  });
}

abstract interface class CaroReplayApi {
  Future<CaroReplayRecord> caroReplay(String token, String sessionId);
}

final class CaroReplayRecord {
  const CaroReplayRecord({
    required this.difficulty,
    required this.outcome,
    required this.moves,
  });

  factory CaroReplayRecord.fromJson(Map<String, dynamic> json) {
    final difficulty = _enum(
      ScoreDifficulty.values,
      _get<String>(json, 'difficulty'),
    );
    final outcome = _enum(RoundOutcome.values, _get<String>(json, 'outcome'));
    final moves = _items<CaroMove>(
      json,
      'moves',
      (row) => (
        index: _get<int>(row, 'cellIndex'),
        mark: _enum(CaroMark.values, _get<String>(row, 'mark')),
      ),
    );
    final used = <int>{};
    if (outcome == RoundOutcome.solved ||
        moves.isEmpty ||
        moves.length > CaroBoard.cellCount ||
        moves.indexed.any((entry) {
          final (offset, move) = entry;
          return move.mark != (offset.isEven ? CaroMark.x : CaroMark.o) ||
              move.index < 0 ||
              move.index >= CaroBoard.cellCount ||
              !used.add(move.index);
        })) {
      throw const FormatException('Invalid Caro replay');
    }
    return CaroReplayRecord(
      difficulty: difficulty,
      outcome: outcome,
      moves: List.unmodifiable(moves),
    );
  }

  final ScoreDifficulty difficulty;
  final RoundOutcome outcome;
  final List<CaroMove> moves;
}

final class RankedStart {
  const RankedStart({
    required this.sessionId,
    required this.difficulty,
    required this.board,
    required this.elapsedSec,
  });

  factory RankedStart.fromJson(Map<String, dynamic> json) => RankedStart(
    sessionId: _get<String>(json, 'sessionId'),
    difficulty: _enum(ScoreDifficulty.values, _get<String>(json, 'difficulty')),
    board: _board(json),
    elapsedSec: _get<int>(json, 'elapsedSec'),
  );

  final String sessionId;
  final ScoreDifficulty difficulty;
  final List<int> board;
  final int elapsedSec;
}

final class RankedReceipt {
  const RankedReceipt({
    required this.moveNo,
    required this.board,
    required this.moveCount,
    required this.computerCellIndex,
    required this.elapsedSec,
    required this.outcome,
  });

  factory RankedReceipt.fromJson(Map<String, dynamic> json) {
    final outcome = _get<String?>(json, 'outcome');
    return RankedReceipt(
      moveNo: _get<int>(json, 'moveNo'),
      board: _board(json),
      moveCount: _get<int>(json, 'moveCount'),
      computerCellIndex: _get<int?>(json, 'computerCellIndex'),
      elapsedSec: _get<int>(json, 'elapsedSec'),
      outcome: outcome == null ? null : _enum(RoundOutcome.values, outcome),
    );
  }

  final int moveNo;
  final List<int> board;
  final int moveCount;
  final int? computerCellIndex;
  final int elapsedSec;
  final RoundOutcome? outcome;
}

final class RankedResult {
  const RankedResult({
    required this.sessionId,
    required this.game,
    required this.difficulty,
    required this.outcome,
    required this.durationSec,
    required this.score,
    required this.moveCount,
  });

  factory RankedResult.fromJson(Map<String, dynamic> json) => RankedResult(
    sessionId: _get<String>(json, 'sessionId'),
    game: _enum(ScoreGame.values, _get<String>(json, 'game')),
    difficulty: _enum(ScoreDifficulty.values, _get<String>(json, 'difficulty')),
    outcome: _enum(RoundOutcome.values, _get<String>(json, 'outcome')),
    durationSec: _get<int>(json, 'durationSec'),
    score: _get<int>(json, 'score'),
    moveCount: _get<int>(json, 'moveCount'),
  );

  final String sessionId;
  final ScoreGame game;
  final ScoreDifficulty difficulty;
  final RoundOutcome outcome;
  final int durationSec;
  final int score;
  final int moveCount;
}

final class LeaderboardEntry {
  const LeaderboardEntry({
    required this.userId,
    required this.displayName,
    required this.avatarUrl,
    required this.rank,
    required this.score,
    required this.durationSec,
    required this.mine,
    this.tied = false,
    this.rankDelta,
    this.ratedMatches,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) =>
      LeaderboardEntry(
        userId: _get<String>(json, 'userId'),
        displayName: _get<String>(json, 'displayName'),
        avatarUrl: _get<String?>(json, 'avatarUrl'),
        rank: _get<int>(json, 'rank'),
        score: _get<int>(json, 'score'),
        durationSec: _get<int>(json, 'durationSec'),
        mine: _get<bool>(json, 'mine'),
        tied: json['tied'] == true,
        rankDelta: json['rankDelta'] as int?,
      );

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final int rank;
  final int score;
  final int durationSec;
  final bool mine;
  final bool tied;
  final int? rankDelta;
  final int? ratedMatches;
}

final class LeaderboardPage {
  const LeaderboardPage({
    required this.entries,
    required this.me,
    required this.nextPage,
    required this.asOf,
    this.ahead,
    this.friendsCount,
    this.scopeVersion,
  });

  factory LeaderboardPage.fromJson(Map<String, dynamic> json) {
    final raw = _get<Map<String, dynamic>?>(json, 'me');
    final ahead = json['ahead'] as Map<String, dynamic>?;
    return LeaderboardPage(
      entries: _items(json, 'entries', LeaderboardEntry.fromJson),
      me: raw == null ? null : LeaderboardEntry.fromJson(raw),
      ahead: ahead == null ? null : LeaderboardEntry.fromJson(ahead),
      friendsCount: json['friendsCount'] as int?,
      scopeVersion: json['scopeVersion'] as String?,
      nextPage: _get<int?>(json, 'nextPage'),
      asOf: _get<int>(json, 'asOf'),
    );
  }

  final List<LeaderboardEntry> entries;
  final LeaderboardEntry? me;
  final LeaderboardEntry? ahead;
  final int? friendsCount;
  final String? scopeVersion;
  final int? nextPage;
  final int asOf;
}

final class ScoreHistoryEntry {
  const ScoreHistoryEntry({
    required this.sessionId,
    required this.game,
    required this.difficulty,
    required this.score,
    required this.durationSec,
    required this.mistakes,
    required this.moveCount,
    required this.outcome,
    required this.finishedAt,
    this.replayAvailable = false,
  });

  factory ScoreHistoryEntry.fromJson(Map<String, dynamic> json) =>
      ScoreHistoryEntry(
        sessionId: _get<String>(json, 'sessionId'),
        game: _enum(ScoreGame.values, _get<String>(json, 'game')),
        difficulty: _enum(
          ScoreDifficulty.values,
          _get<String>(json, 'difficulty'),
        ),
        score: _get<int>(json, 'score'),
        durationSec: _get<int>(json, 'durationSec'),
        mistakes: _get<int>(json, 'mistakes'),
        moveCount: _get<int?>(json, 'moveCount'),
        outcome: _enum(RoundOutcome.values, _get<String>(json, 'outcome')),
        finishedAt: DateTime.parse(_get<String>(json, 'finishedAt')),
        replayAvailable: json['replayAvailable'] == true,
      );

  final String sessionId;
  final ScoreGame game;
  final ScoreDifficulty difficulty;
  final int score;
  final int durationSec;
  final int mistakes;
  final int? moveCount;
  final RoundOutcome outcome;
  final DateTime finishedAt;
  final bool replayAvailable;
}

final class GameScoreStats {
  const GameScoreStats({
    required this.game,
    required this.played,
    required this.bestScore,
    this.bestDurationSec,
    this.totalScore,
    this.latestDifficulty,
    required this.wins,
  });

  factory GameScoreStats.fromJson(Map<String, dynamic> json) => GameScoreStats(
    game: _enum(ScoreGame.values, _get<String>(json, 'game')),
    played: _get<int>(json, 'played'),
    bestScore: _get<int?>(json, 'bestScore'),
    wins: _get<int>(json, 'wins'),
    bestDurationSec: json['bestDurationSec'] as int?,
    totalScore: json['totalScore'] as int?,
    latestDifficulty: ScoreDifficulty.values
        .asNameMap()[json['latestDifficulty']],
  );

  final ScoreGame game;
  final int played;
  final int? bestScore;
  final int? bestDurationSec;
  final int? totalScore;
  final ScoreDifficulty? latestDifficulty;
  final int wins;
}

final class ScoreHistoryPage {
  const ScoreHistoryPage({
    required this.entries,
    required this.stats,
    required this.nextPage,
  });

  factory ScoreHistoryPage.fromJson(Map<String, dynamic> json) =>
      ScoreHistoryPage(
        entries: _items(json, 'entries', ScoreHistoryEntry.fromJson),
        stats: _items(json, 'stats', GameScoreStats.fromJson),
        nextPage: _get<int?>(json, 'nextPage'),
      );

  final List<ScoreHistoryEntry> entries;
  final List<GameScoreStats> stats;
  final int? nextPage;
}

T _get<T>(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (json.containsKey(key) && value is T) return value;
  throw FormatException('Invalid response field $key');
}

T _enum<T extends Enum>(List<T> values, String name) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  throw FormatException('Unknown value $name');
}

List<int> _board(Map<String, dynamic> json) {
  final values = _get<List<dynamic>>(json, 'board');
  if (values.any((value) => value is! int)) {
    throw const FormatException('Invalid board');
  }
  return List.unmodifiable(values.cast<int>());
}

List<T> _items<T>(
  Map<String, dynamic> json,
  String key,
  T Function(Map<String, dynamic>) decode,
) => _get<List<dynamic>>(json, key).map((value) {
  if (value is! Map<String, dynamic>) {
    throw FormatException('Invalid row in $key');
  }
  return decode(value);
}).toList();
