import '../badges/badge_models.dart';
import '../sudoku/sudoku_puzzle.dart';

enum MatchStatus { invited, waiting, countdown, playing, ended }

enum MatchOutcome { win, loss, draw, cancelled }

final class MatchPlayer {
  MatchPlayer.fromJson(Map<String, dynamic> json)
    : username = json['username'] as String,
      displayName = json['displayName'] as String,
      ready = json['ready'] as bool,
      correctCells = json['correctCells'] as int,
      durationSec = json['durationSec'] as int?,
      mistakes = json['mistakes'] as int,
      score = json['score'] as int?,
      showcase = BadgeShowcaseEntry.listFromJson(json['showcase']);

  final String username;
  final String displayName;
  final bool ready;
  final int correctCells;
  final int? durationSec;
  final int mistakes;
  final int? score;
  final List<BadgeShowcaseEntry> showcase;
}

final class MatchRating {
  MatchRating.fromJson(Map<String, dynamic> json)
    : outcome = MatchOutcome.values.byName(json['outcome'] as String),
      before = json['eloBefore'] as int,
      after = json['eloAfter'] as int;

  final MatchOutcome outcome;
  final int before;
  final int after;
}

final class MatchSnapshot {
  MatchSnapshot.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      difficulty = SudokuDifficulty.values.byName(json['difficulty'] as String),
      status = MatchStatus.values.byName(json['status'] as String),
      reason = json['reason'] as String?,
      revision = json['revision'] as int,
      serverNow = json['serverNow'] as int,
      startsAt = json['startsAt'] as int?,
      deadlineAt = json['deadlineAt'] as int?,
      puzzle = _digits(json['puzzle']),
      board = _digits(json['board']),
      wrongCells = (json['wrongCells'] as List<dynamic>).cast<int>().toSet(),
      moveNo = json['moveNo'] as int,
      isHost = json['role'] == 'host',
      me = MatchPlayer.fromJson(json['me'] as Map<String, dynamic>),
      opponent = MatchPlayer.fromJson(json['opponent'] as Map<String, dynamic>),
      rating = json['result'] == null
          ? null
          : MatchRating.fromJson(json['result'] as Map<String, dynamic>);

  final String id;
  final SudokuDifficulty difficulty;
  final MatchStatus status;
  final String? reason;
  final int revision;
  final int serverNow;
  final int? startsAt;
  final int? deadlineAt;
  final List<int>? puzzle;
  final List<int>? board;
  final Set<int> wrongCells;
  final int moveNo;
  final bool isHost;
  final MatchPlayer me;
  final MatchPlayer opponent;
  final MatchRating? rating;

  bool get active =>
      status == MatchStatus.waiting ||
      status == MatchStatus.countdown ||
      status == MatchStatus.playing;

  static List<int>? _digits(Object? value) {
    if (value == null) return null;
    if (value is! String || !RegExp(r'^[0-9]{81}$').hasMatch(value)) {
      throw const FormatException('Invalid match board');
    }
    return List.unmodifiable(value.codeUnits.map((digit) => digit - 48));
  }
}

enum MatchDecision { accept, decline, cancel, forfeit }

abstract interface class MatchApi {
  Future<List<MatchSnapshot>> matches(String token);
  Future<MatchSnapshot> invite(
    String token,
    String username,
    SudokuDifficulty difficulty,
    String requestId,
  );
  Future<MatchSnapshot> decide(String token, String id, MatchDecision decision);
  Future<MatchSocket> openMatches(String token);
}

abstract interface class EloLeaderboardApi {
  Future<EloLeaderboardPage> eloLeaderboard(String token, int page);
}

final class EloLeaderboardEntry {
  const EloLeaderboardEntry({
    required this.userId,
    required this.displayName,
    required this.rank,
    required this.elo,
    this.avatarUrl,
  });

  factory EloLeaderboardEntry.fromJson(Object? json) => switch (json) {
    {
      'userId': String userId,
      'displayName': String displayName,
      'avatarUrl': String? avatarUrl,
      'rank': int rank,
      'elo': int elo,
    }
        when rank > 0 =>
      EloLeaderboardEntry(
        userId: userId,
        displayName: displayName,
        avatarUrl: avatarUrl,
        rank: rank,
        elo: elo,
      ),
    _ => throw const FormatException('Invalid ELO ranking entry'),
  };

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final int rank;
  final int elo;
}

final class EloLeaderboardPage {
  const EloLeaderboardPage({
    required this.entries,
    required this.me,
    required this.nextPage,
  });

  factory EloLeaderboardPage.fromJson(Map<String, dynamic> json) =>
      switch (json) {
        {
          'entries': List<dynamic> entries,
          'me': final me,
          'nextPage': int? nextPage,
        }
            when nextPage == null || nextPage > 1 =>
          EloLeaderboardPage(
            entries: List.unmodifiable(
              entries.map(EloLeaderboardEntry.fromJson),
            ),
            me: me == null ? null : EloLeaderboardEntry.fromJson(me),
            nextPage: nextPage,
          ),
        _ => throw const FormatException('Invalid ELO leaderboard'),
      };

  final List<EloLeaderboardEntry> entries;
  final EloLeaderboardEntry? me;
  final int? nextPage;
}

abstract interface class MatchSocket {
  Stream<MatchSnapshot> get updates;
  bool get connected;
  Future<MatchSnapshot> request(String event, Map<String, Object> payload);
  void close();
}
