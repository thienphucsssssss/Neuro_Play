import '../core/realtime_connection.dart';
import 'match_api.dart';

final class SocketIoMatches implements MatchSocket {
  SocketIoMatches._(this._channel);

  final RealtimeConnection<MatchSnapshot?> _channel;

  static Future<MatchSocket> open(String baseUrl, String token) async =>
      SocketIoMatches._(
        await RealtimeConnection.open<MatchSnapshot?>(
          baseUrl: baseUrl,
          namespace: 'matches',
          token: token,
          networkError: 'Không kết nối được thách đấu.',
          decoders: {
            for (final event in ['invite', 'start', 'progress', 'result'])
              'match:$event': (json) =>
                  json['game'] == 'caro' ? null : MatchSnapshot.fromJson(json),
          },
        ),
      );

  @override
  bool get connected => _channel.connected;

  @override
  Stream<MatchSnapshot> get updates =>
      _channel.updates.where((match) => match != null).cast<MatchSnapshot>();

  @override
  Future<MatchSnapshot> request(String event, Map<String, Object> payload) =>
      _channel.request(
        'match:$event',
        payload,
        (reply) =>
            MatchSnapshot.fromJson(RealtimeConnection.object(reply['match'])),
      );

  @override
  void close() => _channel.close();
}
