import '../core/realtime_connection.dart';
import 'chat_api.dart';

final class SocketIoChat implements ChatSocket {
  SocketIoChat._(this._channel);

  final RealtimeConnection<ChatEvent> _channel;

  static Future<ChatSocket> open(String baseUrl, String token) async =>
      SocketIoChat._(
        await RealtimeConnection.open(
          baseUrl: baseUrl,
          namespace: 'chat',
          token: token,
          networkError: 'Không kết nối được tin nhắn.',
          decoders: {
            'chat:receive': (json) => ChatReceived(ChatMessage.fromJson(json)),
            'chat:inbox': (_) => const ChatInboxChanged(),
            'chat:presence': (json) =>
                ChatPresence(json['userId'] as String, json['online'] as bool),
          },
        ),
      );

  @override
  bool get connected => _channel.connected;
  @override
  Stream<ChatEvent> get updates => _channel.updates;
  @override
  void close() => _channel.close();

  @override
  Future<ChatMessage> send(String id, String clientMessageId, String content) =>
      _channel.request(
        'chat:send',
        {
          'conversationId': id,
          'clientMessageId': clientMessageId,
          'content': content,
        },
        (reply) =>
            ChatMessage.fromJson(RealtimeConnection.object(reply['message'])),
      );
}
