import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/auth/auth_controller.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/chat/chat_api.dart';
import 'package:game_tri_tue/chat/chat_controller.dart';
import 'package:game_tri_tue/chat/chat_inbox_screen.dart';
import 'package:game_tri_tue/chat/chat_thread_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'shows unread in the inbox and advances it only in the visible thread',
    (tester) async {
      final fixture = _ChatFixture();
      final (auth, controller) = await _setup(fixture);
      await tester.pumpWidget(
        MaterialApp(home: ChatInboxScreen(controller: controller)),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('2 tin chưa đọc')), findsOneWidget);
      expect(find.text('Đang online'), findsOneWidget);
      expect(fixture.lastRead, 0);

      await tester.tap(find.text('Bình'));
      await tester.pumpAndSettle();
      expect(find.text('Tin thứ hai'), findsOneWidget);
      expect(fixture.lastRead, 2);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('2 tin chưa đọc')), findsNothing);
      fixture.socket.add(const ChatPresence('2', false));
      await tester.pumpAndSettle();
      expect(find.text('Đang online'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      auth.dispose();
    },
  );

  testWidgets(
    'retries with the same request ID and shows one committed bubble',
    (tester) async {
      final fixture = _ChatFixture()..loseNextAck = true;
      final (auth, controller) = await _setup(fixture);
      final thread = controller.openThread(fixture.conversation);
      await tester.binding.setSurfaceSize(const Size(320, 660));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: ChatThreadScreen(controller: controller, thread: thread),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Chào bạn 👋');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      await tester.pumpAndSettle();
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Chào bạn 👋'), findsOneWidget);
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(fixture.sentIds.length, 2);
      expect(fixture.sentIds.toSet(), hasLength(1));
      expect(find.text('Chào bạn 👋'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
      expect(
        fixture.stored.where((message) => message.content == 'Chào bạn 👋'),
        hasLength(1),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      auth.dispose();
    },
  );

  testWidgets(
    'fills holes in an out-of-order realtime stream and deduplicates the event',
    (tester) async {
      final fixture = _ChatFixture();
      final (auth, controller) = await _setup(fixture);
      final thread = controller.openThread(fixture.conversation);
      await tester.pumpWidget(
        MaterialApp(
          home: ChatThreadScreen(controller: controller, thread: thread),
        ),
      );
      await tester.pumpAndSettle();
      final fourth = _message(4, 'Tin thứ tư');
      fixture.stored.addAll([_message(3, 'Tin thứ ba'), fourth]);
      fixture.socket.add(ChatReceived(fourth));
      fixture.socket.add(ChatReceived(fourth));
      await tester.pumpAndSettle();
      expect(fixture.catchUp, contains(2));
      expect(thread.messages.map((message) => message.seq), [1, 2, 3, 4]);
      expect(find.text('Tin thứ tư'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      auth.dispose();
    },
  );
}

Future<(AuthController, ChatController)> _setup(_ChatFixture fixture) async {
  final auth = AuthController(api: fixture, tokenStore: fixture);
  await auth.login('anh', 'password');
  final controller = ChatController(fixture, auth);
  await controller.connect();
  await controller.refreshInbox();
  return (auth, controller);
}

ChatMessage _message(
  int seq,
  String content, {
  String sender = '2',
  String? requestId,
}) => ChatMessage.fromJson({
  'conversationId': '7',
  'seq': seq,
  'senderId': sender,
  'clientMessageId': requestId ?? '$seq',
  'content': content,
  'createdAt': 1700000000000 + seq,
});

Map<String, dynamic> _json(ChatMessage message) => {
  'conversationId': message.conversationId,
  'seq': message.seq,
  'senderId': message.senderId,
  'clientMessageId': message.clientMessageId,
  'content': message.content,
  'createdAt': message.createdAt.millisecondsSinceEpoch,
};

class _ChatFixture implements AuthApi, RefreshTokenStore, ChatApi {
  final socket = StreamController<ChatEvent>.broadcast();
  final stored = [_message(1, 'Tin đầu tiên'), _message(2, 'Tin thứ hai')];
  final sentIds = <String>[];
  final catchUp = <int>[];
  var lastRead = 0;
  var loseNextAck = false;
  static const tokens = AuthTokens(
    accessToken: 'access',
    refreshToken: 'refresh',
  );
  int get unread => stored
      .where((message) => message.senderId == '2' && message.seq > lastRead)
      .length;
  ChatConversation get conversation => ChatConversation.fromJson(_row());

  Map<String, dynamic> _row() => {
    'id': '7',
    'peer': {
      'id': '2',
      'username': 'binh',
      'displayName': 'Bình',
      'online': true,
    },
    'lastSeq': stored.last.seq,
    'lastReadSeq': lastRead,
    'lastActivity': stored.last.createdAt.millisecondsSinceEpoch,
    'preview': stored.last.content,
    'unread': unread,
  };

  @override
  Future<ChatInbox> inbox(String token, {String? cursor}) async =>
      ChatInbox.fromJson({
        'conversations': [_row()],
        'totalUnread': unread,
        'nextCursor': null,
      });

  @override
  Future<ChatConversation> openChat(String token, String username) async =>
      conversation;

  @override
  Future<ChatHistory> chatHistory(
    String token,
    String id, {
    int? before,
    int? after,
  }) async {
    if (after != null) catchUp.add(after);
    return ChatHistory.fromJson({
      'messages': stored
          .where((message) => message.seq > (after ?? 0))
          .map(_json)
          .toList(),
      'lastSeq': stored.last.seq,
      'lastReadSeq': lastRead,
      'hasMore': false,
      'online': true,
    });
  }

  @override
  Future<int> readChat(String token, String id, int through) async {
    lastRead = through;
    return lastRead;
  }

  @override
  Future<ChatSocket> connectChat(String token) async => _Socket(this);

  @override
  Future<AuthTokens> login(String identifier, String password) async => tokens;
  @override
  Future<AuthTokens> refresh(String refreshToken) async => tokens;
  @override
  Future<AuthUser> me(String accessToken) async => const AuthUser(
    id: '1',
    username: 'anh',
    email: 'anh@example.test',
    displayName: 'Anh',
    avatarUrl: null,
  );
  @override
  Future<void> logout(String refreshToken) async {}
  @override
  Future<void> register(Registration registration) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String token) async {}
}

class _Socket implements ChatSocket {
  _Socket(this.fixture);
  final _ChatFixture fixture;
  bool _open = true;
  @override
  bool get connected => _open;
  @override
  Stream<ChatEvent> get updates => fixture.socket.stream;

  @override
  Future<ChatMessage> send(
    String id,
    String clientMessageId,
    String content,
  ) async {
    fixture.sentIds.add(clientMessageId);
    final existing = fixture.stored
        .where((message) => message.clientMessageId == clientMessageId)
        .firstOrNull;
    if (existing != null) {
      fixture.socket.add(ChatReceived(existing));
      return existing;
    }
    final message = _message(
      fixture.stored.length + 1,
      content,
      sender: '1',
      requestId: clientMessageId,
    );
    fixture.stored.add(message);
    if (fixture.loseNextAck) {
      fixture.loseNextAck = false;
      throw const AuthRequestException('Mất xác nhận');
    }
    return message;
  }

  @override
  void close() {
    _open = false;
    unawaited(fixture.socket.close());
  }
}
