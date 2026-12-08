import 'package:dio/dio.dart';

import '../../../auth/auth_models.dart';
import '../../../badges/badge_models.dart';
import '../../../core/realtime_connection.dart';
import '../../../matches/match_api.dart';
import '../caro_board.dart';

enum CaroDuelRole { host, guest }

typedef CaroDuelPlayer = ({
  String username,
  String displayName,
  bool ready,
  List<BadgeShowcaseEntry> showcase,
});

final class CaroDuel {
  const CaroDuel({
    required this.id,
    required this.status,
    required this.role,
    required this.me,
    required this.opponent,
    required this.revision,
    required this.serverNow,
    required this.moveNo,
    this.reason,
    this.board,
    this.turn,
    this.lastCell,
    this.winningLine = const [],
    this.startsAt,
    this.deadlineAt,
    this.rating,
  });

  factory CaroDuel.fromJson(SocketObject json) {
    final board = json['board'] as String?;
    if (json['game'] != 'caro' ||
        board != null && !RegExp(r'^[012]{225}$').hasMatch(board)) {
      throw const FormatException('Invalid Caro game');
    }
    return CaroDuel(
      id: json['id'] as String,
      status: MatchStatus.values.byName(json['status'] as String),
      role: CaroDuelRole.values.byName(json['role'] as String),
      me: _player(RealtimeConnection.object(json['me'])),
      opponent: _player(RealtimeConnection.object(json['opponent'])),
      revision: json['revision'] as int,
      serverNow: json['serverNow'] as int,
      moveNo: json['moveNo'] as int,
      reason: json['reason'] as String?,
      board: board == null
          ? null
          : CaroBoard.fromCells(
              board.codeUnits.map(
                (value) => switch (value) {
                  49 => CaroMark.x,
                  50 => CaroMark.o,
                  _ => null,
                },
              ),
            ),
      turn: switch (json['turn']) {
        'host' => CaroDuelRole.host,
        'guest' => CaroDuelRole.guest,
        _ => null,
      },
      lastCell: json['lastCell'] as int?,
      winningLine: List<int>.unmodifiable(
        (json['winningLine'] as List<dynamic>? ?? []).cast<int>(),
      ),
      startsAt: json['startsAt'] as int?,
      deadlineAt: json['deadlineAt'] as int?,
      rating: json['result'] == null
          ? null
          : MatchRating.fromJson(RealtimeConnection.object(json['result'])),
    );
  }

  static CaroDuelPlayer _player(SocketObject player) => (
    username: player['username'] as String,
    displayName: player['displayName'] as String,
    ready: player['ready'] as bool,
    showcase: BadgeShowcaseEntry.listFromJson(player['showcase']),
  );

  final String id;
  final MatchStatus status;
  final CaroDuelRole role;
  final CaroDuelPlayer me;
  final CaroDuelPlayer opponent;
  final int revision;
  final int serverNow;
  final int moveNo;
  final String? reason;
  final CaroBoard? board;
  final CaroDuelRole? turn;
  final int? lastCell;
  final List<int> winningLine;
  final int? startsAt;
  final int? deadlineAt;
  final MatchRating? rating;

  bool get isHost => role == CaroDuelRole.host;
  bool get active =>
      status == MatchStatus.waiting ||
      status == MatchStatus.countdown ||
      status == MatchStatus.playing;
  bool get myTurn => status == MatchStatus.playing && turn == role;
}

abstract interface class CaroDuelApi {
  Future<List<CaroDuel>> matches(String token);
  Future<CaroDuel> invite(String token, String username, String requestId);
  Future<CaroDuel> decide(String token, String id, MatchDecision decision);
  Future<CaroDuelSocket> open(String token);
}

abstract interface class CaroDuelSocket {
  bool get connected;
  Stream<CaroDuel> get updates;
  Future<CaroDuel> request(String event, Map<String, Object> payload);
  void close();
}

final class CaroDuelHttpApi implements CaroDuelApi {
  CaroDuelHttpApi({String baseUrl = _defaultBaseUrl})
    : _http = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );

  static const _defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );

  final Dio _http;

  @override
  Future<List<CaroDuel>> matches(String token) => _request(
    token,
    '/api/matches',
    query: {'game': 'caro'},
    decode: (json) => [
      for (final item in json['matches'] as List<dynamic>)
        CaroDuel.fromJson(RealtimeConnection.object(item)),
    ],
  );

  @override
  Future<CaroDuel> invite(String token, String username, String requestId) =>
      _request(
        token,
        '/api/matches',
        data: {'game': 'caro', 'username': username, 'requestId': requestId},
        decode: CaroDuel.fromJson,
      );

  @override
  Future<CaroDuel> decide(String token, String id, MatchDecision decision) =>
      _request(
        token,
        '/api/matches/$id/${decision.name}',
        data: const {},
        decode: CaroDuel.fromJson,
      );

  Future<T> _request<T>(
    String token,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? data,
    required T Function(SocketObject) decode,
  }) async {
    try {
      final response = await _http.request<SocketObject>(
        path,
        queryParameters: query,
        data: data,
        options: Options(
          method: data == null ? 'GET' : 'POST',
          headers: {'Authorization': 'Bearer $token'},
        ),
      );
      final json = response.data;
      if (json == null) throw const FormatException('Missing Caro data');
      return decode(json);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == null) {
        throw const AuthRequestException('Không kết nối được máy chủ.');
      }
      if (error.response?.data case {'error': final String message}
          when status < 500) {
        throw AuthRequestException(message, statusCode: status);
      }
      throw AuthRequestException(
        'Máy chủ chưa xử lý được yêu cầu. Vui lòng thử lại.',
        statusCode: status,
      );
    } on FormatException {
      throw const AuthRequestException('Dữ liệu trận Caro không hợp lệ.');
    } on TypeError {
      throw const AuthRequestException('Dữ liệu trận Caro không hợp lệ.');
    }
  }

  @override
  Future<CaroDuelSocket> open(String token) async => _CaroSocket(
    await RealtimeConnection.open<CaroDuel?>(
      baseUrl: _http.options.baseUrl,
      namespace: 'matches',
      token: token,
      networkError: 'Không kết nối được đối kháng Caro.',
      decoders: {
        for (final event in ['invite', 'start', 'progress', 'result'])
          'match:$event': (json) =>
              json['game'] == 'caro' ? CaroDuel.fromJson(json) : null,
      },
    ),
  );

  void close() => _http.close(force: true);
}

final class _CaroSocket implements CaroDuelSocket {
  const _CaroSocket(this._channel);

  final RealtimeConnection<CaroDuel?> _channel;

  @override
  bool get connected => _channel.connected;

  @override
  Stream<CaroDuel> get updates =>
      _channel.updates.where((match) => match != null).cast<CaroDuel>();

  @override
  Future<CaroDuel> request(String event, Map<String, Object> payload) =>
      _channel.request(
        'match:$event',
        payload,
        (reply) => CaroDuel.fromJson(RealtimeConnection.object(reply['match'])),
      );

  @override
  void close() => _channel.close();
}
