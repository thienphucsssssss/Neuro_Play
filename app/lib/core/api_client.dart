import 'package:dio/dio.dart';

import '../auth/auth_models.dart';
import '../badges/badge_controller.dart';
import '../badges/badge_models.dart';
import '../chat/chat_api.dart';
import '../chat/chat_socket.dart';
import '../games/rubik/cube.dart';
import '../games/rubik/cube_ranked_api.dart';
import '../games/rubik/cube_solve_api.dart';
import '../matches/match_api.dart';
import '../matches/match_socket.dart';
import '../scores/caro_leaderboard_api.dart';
import '../scores/competition_api.dart';
import '../scores/friends_api.dart';
import '../scores/profile_api.dart';
import '../sudoku/sudoku_api.dart';
import '../sudoku/sudoku_coach.dart';
import '../sudoku/sudoku_puzzle.dart';
import 'daily_progress.dart';
import 'rewards_api.dart';

class ApiClient
    implements
        AuthApi,
        SudokuApi,
        SudokuRecommendationApi,
        SudokuCoachApi,
        RewardsApi,
        DailyProgressApi,
        BadgeApi,
        CompetitionApi,
        FilteredScoreHistoryApi,
        ProfileApi,
        CaroLeaderboardApi,
        FriendsApi,
        CaroReplayApi,
        CubeSolveApi,
        CubeRankedApi,
        MatchApi,
        EloLeaderboardApi,
        ChatApi {
  final _http = Dio(
    BaseOptions(
      baseUrl: const String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'http://10.0.2.2:3000',
      ),
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
    ),
  );

  @override
  Future<OpenedSudokuHint> explainSudoku(
    String token,
    String sessionId,
    SudokuHint hint,
    CancelToken cancel,
  ) => _request(() async {
    final response = await _http.post<Map<String, dynamic>>(
      '/api/games/sudoku/coach',
      data: {'sessionId': sessionId, ...hint.toJson()},
      options: Options(
        headers: {'Authorization': 'Bearer $token'},
        receiveTimeout: const Duration(seconds: 8),
        validateStatus: (status) => status == 200 || status == 409,
      ),
      cancelToken: cancel,
    );
    if (response.statusCode == 409) {
      if (response.data case {
        'code': 'insufficient_reward_points',
        'balance': final int balance,
      }) {
        throw InsufficientRewardPoints(balance);
      }
      throw AuthRequestException(
        response.data?['error'] as String? ?? 'Bàn Sudoku đã thay đổi.',
        statusCode: 409,
      );
    }
    if (response.data
        case {
          'source': final String source,
          'explanation': final String text,
          'hint': final Map<String, dynamic> step,
          'balance': final int balance,
        }
        when (source == 'ai' || source == 'local') &&
            text.isNotEmpty &&
            text.length <= 400) {
      return (
        step: step,
        explanation: (text: text, fromAi: source == 'ai'),
        balance: balance,
      );
    }
    throw const FormatException('Invalid Sudoku coach response');
  });

  @override
  Future<DailyProgress> dailyProgress(String token) =>
      _authorizedJson('/api/practice/progress', token, DailyProgress.fromJson);

  @override
  Future<BadgeSnapshot> badgeSnapshot(String token) =>
      _authorizedJson('/api/badges/me', token, BadgeSnapshot.fromJson);

  @override
  Future<int> claimBadge(String token, String eventId) => _authorizedJson(
    '/api/badges/me/claims',
    token,
    (json) => json['badgeXp'] as int,
    body: {'eventId': eventId},
  );

  @override
  Future<void> updateBadgePresentation(
    String token,
    String eventId,
    String action,
  ) => _request(() async {
    await _http.post<void>(
      '/api/badges/me/presentations',
      data: {'eventId': eventId, 'action': action},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
  });

  @override
  Future<void> equipBadgeFrame(String token, String? badgeId) =>
      _request(() async {
        await _http.patch<void>(
          '/api/badges/me/frame',
          data: {'badgeId': badgeId},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });

  @override
  Future<RewardStatus> rewards(String token) =>
      _authorizedJson('/api/rewards', token, decodeRewardStatus);

  @override
  Future<RewardClaim> checkIn(String token, String localDate) => _request(
    () async {
      final response = await _http.post<Map<String, dynamic>>(
        '/api/rewards/check-in',
        data: {'localDate': localDate},
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
          validateStatus: (status) => status == 200 || status == 409,
        ),
      );
      final data = response.data;
      if (data case {'status': final Map<String, dynamic> status}
          when response.statusCode == 409) {
        return (status: decodeRewardStatus(status), awarded: 0, bonusPoints: 0);
      }
      if (data case {
        'claim': {'awarded': final int awarded, 'bonusPoints': final int bonus},
      }) {
        return (
          status: decodeRewardStatus(data),
          awarded: awarded,
          bonusPoints: bonus,
        );
      }
      throw const FormatException('Invalid check-in receipt');
    },
  );

  @override
  Future<ChatInbox> inbox(String token, {String? cursor}) => _authorizedJson(
    '/api/chat/conversations',
    token,
    ChatInbox.fromJson,
    query: {'cursor': ?cursor},
  );

  @override
  Future<ChatConversation> openChat(String token, String username) =>
      _authorizedJson(
        '/api/chat/conversations',
        token,
        ChatConversation.fromJson,
        body: {'username': username},
      );

  @override
  Future<ChatHistory> chatHistory(
    String token,
    String id, {
    int? before,
    int? after,
  }) => _authorizedJson(
    '/api/chat/conversations/$id/messages',
    token,
    ChatHistory.fromJson,
    query: {'before': ?before, 'after': ?after},
  );

  @override
  Future<int> readChat(String token, String id, int through) => _authorizedJson(
    '/api/chat/conversations/$id/read',
    token,
    (json) => json['lastReadSeq'] as int,
    body: {'through': through},
  );

  @override
  Future<ChatSocket> connectChat(String token) =>
      SocketIoChat.open(_http.options.baseUrl, token);

  @override
  Future<List<MatchSnapshot>> matches(String token) => _authorizedJson(
    '/api/matches',
    token,
    (value) => (value['matches'] as List<dynamic>)
        .map((match) => MatchSnapshot.fromJson(match as Map<String, dynamic>))
        .toList(),
  );

  @override
  Future<MatchSnapshot> invite(
    String token,
    String username,
    SudokuDifficulty difficulty,
    String requestId,
  ) => _authorizedJson(
    '/api/matches',
    token,
    MatchSnapshot.fromJson,
    body: {
      'username': username,
      'difficulty': difficulty.name,
      'requestId': requestId,
    },
  );

  @override
  Future<MatchSnapshot> decide(
    String token,
    String id,
    MatchDecision decision,
  ) => _authorizedJson(
    '/api/matches/$id/${decision.name}',
    token,
    MatchSnapshot.fromJson,
    body: const {},
  );

  @override
  Future<MatchSocket> openMatches(String token) =>
      SocketIoMatches.open(_http.options.baseUrl, token);

  Future<void> checkHealth() async {
    final response = await _http.get<Map<String, dynamic>>('/health');
    if (response.data?['status'] != 'ok') {
      throw StateError('Unexpected response from /health');
    }
  }

  static const _cubeRankedPath = '/api/games/rubik/ranked';

  @override
  Future<CubeRankedRound> startCube(String token) => _authorizedJson(
    '$_cubeRankedPath/new',
    token,
    CubeRankedRound.fromJson,
    body: const {},
  );

  @override
  Future<CubeRankedRound> readCube(String token, String id) =>
      _authorizedJson('$_cubeRankedPath/$id', token, CubeRankedRound.fromJson);

  @override
  Future<CubeRankedRound> turnCube(
    String token,
    String id,
    int moveNo,
    CubeMove move,
  ) => _authorizedJson(
    '$_cubeRankedPath/$id/move',
    token,
    CubeRankedRound.fromJson,
    body: {'moveNo': moveNo, 'move': move.toString()},
  );

  @override
  Future<CubeRankedRound> hintCube(String token, String id, int moveNo) =>
      _authorizedJson(
        '$_cubeRankedPath/$id/hint',
        token,
        CubeRankedRound.fromJson,
        body: {'moveNo': moveNo},
        receiveTimeout: const Duration(seconds: 12),
      );

  @override
  Future<List<CubeMove>> solveCube(String accessToken, CubeState cube) =>
      _request(() async {
        try {
          final response = await _http.post<Map<String, dynamic>>(
            '/api/games/rubik/solve',
            data: {'facelets': cube.facelets},
            options: Options(
              headers: {'Authorization': 'Bearer $accessToken'},
              receiveTimeout: const Duration(seconds: 13),
            ),
          );
          if (response.data
              case {
                'moves': final List<dynamic> tokens,
                'moveCount': final int count,
              }
              when tokens.length == count &&
                  count <= 100 &&
                  tokens.every((move) => move is String)) {
            final moves = tokens
                .cast<String>()
                .map(CubeMove.parse)
                .toList(growable: false);
            if (cube.applyAll(moves).isSolved) return moves;
          }
          throw const FormatException('Invalid cube solution');
        } on DioException catch (failure) {
          final status = failure.response?.statusCode;
          if (failure.response?.data case {'error': final String message}
              when status == 503 || status == 504) {
            throw AuthRequestException(message, statusCode: status);
          }
          rethrow;
        }
      });

  @override
  Future<RankedStart> startRanked(
    String token,
    ScoreGame game,
    ScoreDifficulty difficulty,
  ) => _authorizedJson(
    '/api/games/${game.name}/new',
    token,
    RankedStart.fromJson,
    body: game == ScoreGame.puzzle
        ? {'size': difficulty == ScoreDifficulty.easy ? 3 : 4}
        : {'difficulty': difficulty.name},
  );

  @override
  Future<RankedReceipt> moveRanked(
    String token,
    ScoreGame game,
    RankedMove move,
  ) => _authorizedJson(
    '/api/games/${game.name}/move',
    token,
    RankedReceipt.fromJson,
    body: {
      'sessionId': move.sessionId,
      'moveNo': move.moveNo,
      'cellIndex': move.cellIndex,
    },
  );

  @override
  Future<RankedResult> submitRanked(
    String token,
    ScoreGame game,
    String sessionId,
  ) => _authorizedJson(
    '/api/games/${game.name}/submit',
    token,
    RankedResult.fromJson,
    body: {'sessionId': sessionId},
  );

  @override
  Future<LeaderboardPage> leaderboard(
    String token,
    ScoreFilter filter,
    int page,
    int? asOf, {
    String? scopeVersion,
  }) => _authorizedJson(
    '/api/leaderboard',
    token,
    LeaderboardPage.fromJson,
    query: {
      'game': filter.game.name,
      'difficulty': filter.difficulty.name,
      'period': filter.period.name,
      'scope': filter.scope.name,
      'page': page,
      'asOf': ?asOf,
      'scopeVersion': ?scopeVersion,
    },
  );

  @override
  Future<List<FriendConnection>> friends(String token) => _authorizedJson(
    '/api/friends',
    token,
    (data) => switch (data['connections']) {
      final List<Object?> connections => [
        for (final row in connections)
          if (row is Map<String, dynamic>)
            FriendConnection.fromJson(row)
          else
            throw const FormatException('Invalid friend'),
      ],
      _ => throw const FormatException('Invalid friendships response'),
    },
  );

  @override
  Future<void> inviteFriend(String token, String username) => _friendAction(
    '/api/friends',
    token,
    'POST',
    body: {'username': username},
  );

  @override
  Future<void> acceptFriend(String token, String userId) =>
      _friendAction('/api/friends/$userId/accept', token, 'POST');

  @override
  Future<void> removeFriend(String token, String userId, FriendStatus status) =>
      _friendAction(
        '/api/friends/$userId?status=${status.name}',
        token,
        'DELETE',
      );

  Future<void> _friendAction(
    String path,
    String token,
    String method, {
    Map<String, String>? body,
  }) => _request(() async {
    await _http.request<void>(
      path,
      data: body,
      options: Options(
        method: method,
        headers: {'Authorization': 'Bearer $token'},
      ),
    );
  });

  @override
  Future<ScoreHistoryPage> scoreHistory(
    String token,
    ScoreGame? game,
    int page,
  ) => filteredHistory(token, game, page);

  @override
  Future<ScoreHistoryPage> filteredHistory(
    String token,
    ScoreGame? game,
    int page, {
    ScoreDifficulty? difficulty,
    ScoreHistorySort sort = ScoreHistorySort.recent,
  }) => _authorizedJson(
    '/api/scores/me',
    token,
    ScoreHistoryPage.fromJson,
    query: {
      'page': page,
      if (game != null) 'game': game.name,
      if (difficulty != null) 'difficulty': difficulty.name,
      if (sort != ScoreHistorySort.recent) 'sort': sort.name,
    },
  );

  @override
  Future<CaroReplayRecord> caroReplay(String token, String sessionId) =>
      _authorizedJson(
        '/api/games/caro/sessions/$sessionId/replay',
        token,
        CaroReplayRecord.fromJson,
      );

  @override
  Future<ProfileDetails> profileDetails(String token) =>
      _authorizedJson('/api/profile/me', token, ProfileDetails.fromJson);

  @override
  Future<ProfileDetails> updateProfile(String token, ProfileChanges update) =>
      _authorizedJson(
        '/api/profile/me',
        token,
        ProfileDetails.fromJson,
        body: update.toJson(),
        method: 'PATCH',
      );

  Future<T> _authorizedJson<T>(
    String path,
    String token,
    T Function(Map<String, dynamic>) decode, {
    Map<String, Object>? body,
    Map<String, Object>? query,
    CancelToken? cancel,
    Duration? receiveTimeout,
    String? method,
  }) => _request(() async {
    final response = await _http.request<Map<String, dynamic>>(
      path,
      data: body,
      queryParameters: query,
      cancelToken: cancel,
      options: Options(
        method: method ?? (body == null ? 'GET' : 'POST'),
        receiveTimeout: receiveTimeout,
        headers: {'Authorization': 'Bearer $token'},
      ),
    );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Missing authenticated response');
    }
    return decode(data);
  });

  @override
  Future<EloLeaderboardPage> eloLeaderboard(String token, int page) =>
      _authorizedJson(
        '/api/leaderboard/elo',
        token,
        EloLeaderboardPage.fromJson,
        query: {'page': page},
      );

  @override
  Future<LeaderboardPage> caroEloLeaderboard(
    String token,
    ScoreScope scope,
    int page, {
    int? asOf,
    String? scopeVersion,
  }) => _authorizedJson(
    '/api/leaderboard/elo',
    token,
    decodeCaroEloLeaderboard,
    query: {
      'game': 'caro',
      'scope': scope.name,
      'page': page,
      'asOf': ?asOf,
      'scopeVersion': ?scopeVersion,
    },
  );

  @override
  Future<SudokuRecommendation> sudokuRecommendation(
    String accessToken,
    CancelToken cancel,
  ) => _authorizedJson(
    '/api/games/sudoku/recommendation',
    accessToken,
    SudokuRecommendation.fromJson,
    cancel: cancel,
  );

  @override
  Future<SudokuPuzzle> newSudoku(
    String accessToken,
    SudokuDifficulty difficulty,
  ) => _sudoku('new', accessToken, {
    'difficulty': difficulty.name,
  }, SudokuPuzzle.fromJson);

  @override
  Future<SudokuMoveReceipt> moveSudoku(String accessToken, SudokuMove move) =>
      _sudoku('move', accessToken, move.toJson(), SudokuMoveReceipt.fromJson);

  @override
  Future<SudokuResult> submitSudoku(
    String accessToken,
    String sessionId,
    List<int> board,
  ) => _sudoku('submit', accessToken, {
    'sessionId': sessionId,
    'board': board,
  }, SudokuResult.fromJson);

  Future<T> _sudoku<T>(
    String route,
    String accessToken,
    Map<String, Object> data,
    T Function(Map<String, dynamic>) parse,
  ) => _request(() async {
    final response = await _http.post<Map<String, dynamic>>(
      '/api/games/sudoku/$route',
      data: data,
      options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
    );
    final body = response.data;
    if (body == null) throw const FormatException('Missing Sudoku response');
    return parse(body);
  });

  @override
  Future<void> register(Registration registration) => _request(() async {
    await _http.post<void>('/api/auth/register', data: registration.toJson());
  });

  @override
  Future<AuthTokens> login(String identifier, String password) => _tokens(
    '/api/auth/login',
    {'identifier': identifier, 'password': password},
  );

  @override
  Future<AuthTokens> refresh(String refreshToken) =>
      _tokens('/api/auth/refresh', {'refreshToken': refreshToken});

  @override
  Future<AuthUser> me(String accessToken) => _request(() async {
    final response = await _http.get<Map<String, dynamic>>(
      '/api/auth/me',
      options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
    );
    final body = response.data;
    if (body?['user'] case final Map<String, dynamic> profile) {
      return AuthUser.fromJson(profile);
    }
    throw const FormatException('Missing user profile');
  });

  @override
  Future<void> logout(String refreshToken) => _request(() async {
    await _http.post<void>(
      '/api/auth/logout',
      data: {'refreshToken': refreshToken},
    );
  });

  Future<AuthTokens> _tokens(String path, Map<String, String> data) => _request(
    () async {
      final response = await _http.post<Map<String, dynamic>>(path, data: data);
      final body = response.data;
      if (body == null) throw const FormatException('Missing tokens');
      return AuthTokens.fromJson(body);
    },
  );

  Future<T> _request<T>(Future<T> Function() send) async {
    try {
      return await send();
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == null) {
        throw const AuthRequestException('Không kết nối được máy chủ.');
      }
      final body = error.response?.data;
      if (body case {'error': final String message} when status < 500) {
        throw AuthRequestException(message, statusCode: status);
      }
      throw AuthRequestException(
        'Máy chủ chưa xử lý được yêu cầu. Vui lòng thử lại.',
        statusCode: status,
      );
    } on FormatException {
      throw const AuthRequestException('Phản hồi từ máy chủ không hợp lệ.');
    }
  }
}
