import '../core/realtime_connection.dart';

final class ChatPeer {
  ChatPeer.fromJson(SocketObject json)
    : id = json['id'] as String,
      username = json['username'] as String,
      name = json['displayName'] as String,
      avatarUrl = json['avatarUrl'] as String?,
      online = json['online'] as bool;

  final String id;
  final String username;
  final String name;
  final String? avatarUrl;
  final bool online;
}

final class ChatConversation {
  ChatConversation.fromJson(SocketObject json)
    : id = json['id'] as String,
      peer = ChatPeer.fromJson(RealtimeConnection.object(json['peer'])),
      lastSeq = json['lastSeq'] as int,
      lastReadSeq = json['lastReadSeq'] as int,
      lastActivity = DateTime.fromMillisecondsSinceEpoch(
        json['lastActivity'] as int,
      ),
      preview = json['preview'] as String?,
      unread = json['unread'] as int;

  final String id;
  final ChatPeer peer;
  final int lastSeq;
  final int lastReadSeq;
  final DateTime lastActivity;
  final String? preview;
  final int unread;
}

final class ChatMessage {
  ChatMessage.fromJson(SocketObject json)
    : conversationId = json['conversationId'] as String,
      seq = json['seq'] as int,
      senderId = json['senderId'] as String,
      clientMessageId = json['clientMessageId'] as String,
      content = json['content'] as String,
      createdAt = DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int);

  final String conversationId;
  final int seq;
  final String senderId;
  final String clientMessageId;
  final String content;
  final DateTime createdAt;
}

final class ChatInbox {
  ChatInbox.fromJson(SocketObject json)
    : conversations = (json['conversations'] as List<dynamic>)
          .map(
            (row) => ChatConversation.fromJson(RealtimeConnection.object(row)),
          )
          .toList(),
      unread = json['totalUnread'] as int,
      next = json['nextCursor'] as String?;

  final List<ChatConversation> conversations;
  final int unread;
  final String? next;
}

final class ChatHistory {
  ChatHistory.fromJson(SocketObject json)
    : messages = (json['messages'] as List<dynamic>)
          .map((row) => ChatMessage.fromJson(RealtimeConnection.object(row)))
          .toList(),
      hasMore = json['hasMore'] as bool,
      lastSeq = json['lastSeq'] as int,
      lastReadSeq = json['lastReadSeq'] as int,
      online = json['online'] as bool;

  final List<ChatMessage> messages;
  final bool hasMore;
  final int lastSeq;
  final int lastReadSeq;
  final bool online;
}

sealed class ChatEvent {
  const ChatEvent();
}

final class ChatReceived extends ChatEvent {
  const ChatReceived(this.message);
  final ChatMessage message;
}

final class ChatInboxChanged extends ChatEvent {
  const ChatInboxChanged();
}

final class ChatPresence extends ChatEvent {
  const ChatPresence(this.userId, this.online);
  final String userId;
  final bool online;
}

abstract interface class ChatSocket {
  bool get connected;
  Stream<ChatEvent> get updates;
  Future<ChatMessage> send(String id, String clientMessageId, String content);
  void close();
}

abstract interface class ChatApi {
  Future<ChatInbox> inbox(String token, {String? cursor});
  Future<ChatConversation> openChat(String token, String username);
  Future<ChatHistory> chatHistory(
    String token,
    String id, {
    int? before,
    int? after,
  });
  Future<int> readChat(String token, String id, int through);
  Future<ChatSocket> connectChat(String token);
}
