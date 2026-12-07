import '../matches/match_api.dart';
import 'competition_api.dart';

abstract interface class CaroLeaderboardApi {
  Future<LeaderboardPage> caroEloLeaderboard(
    String token,
    ScoreScope scope,
    int page, {
    int? asOf,
    String? scopeVersion,
  });
}

LeaderboardPage decodeCaroEloLeaderboard(Map<String, dynamic> json) {
  if (json case {
    'entries': final List<Object?> entries,
    'me': final Object? me,
    'ahead': final Object? ahead,
    'nextPage': final int? nextPage,
    'asOf': final int asOf,
  }) {
    final myId = switch (me) {
      {'userId': final String id} => id,
      null => null,
      _ => throw const FormatException('Invalid Caro personal ranking'),
    };

    LeaderboardEntry entry(Object? raw) {
      final player = EloLeaderboardEntry.fromJson(raw);
      return LeaderboardEntry(
        userId: player.userId,
        displayName: player.displayName,
        avatarUrl: player.avatarUrl,
        rank: player.rank,
        score: player.elo,
        durationSec: 0,
        mine: player.userId == myId,
        ratedMatches: switch (raw) {
          {'ratedMatches': final int count} => count,
          _ => null,
        },
        tied: switch (raw) {
          {'tied': true} => true,
          _ => false,
        },
      );
    }

    return LeaderboardPage(
      entries: List.unmodifiable(entries.map(entry)),
      me: me == null ? null : entry(me),
      ahead: ahead == null ? null : entry(ahead),
      nextPage: nextPage,
      asOf: asOf,
      friendsCount: json['friendsCount'] as int?,
      scopeVersion: json['scopeVersion'] as String?,
    );
  }
  throw const FormatException('Invalid Caro leaderboard');
}
