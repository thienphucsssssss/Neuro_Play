import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import '../core/request_id.dart';
import 'chat_api.dart';

final class PendingChatMessage {
  PendingChatMessage(this.content) : id = newRequestId();

  final String id;
  final String content;
  String? error;
  bool sending = false;
}

final class ChatThread {
  ChatThread(this.conversation) : lastRead = conversation.lastReadSeq;

  final ChatConversation conversation;
  final _messages = SplayTreeMap<int, ChatMessage>();
  final _outbox = <String, PendingChatMessage>{};
  int _synced = 0;
  int _readWanted = 0;
  int lastRead;
  bool loaded = false;
  bool loading = false;
  bool older = false;
  bool loadingOlder = false;
  bool _syncAgain = false;
  bool _reading = false;
  String? error;

  Iterable<ChatMessage> get messages =>
      _messages.values.where((m) => m.seq <= _synced);
  Iterable<PendingChatMessage> get pending => _outbox.values;
}

final class ChatController extends ChangeNotifier {
  ChatController(this.api, this.auth);

  final ChatApi api;
  final AuthController auth;
  final _rows = <String, ChatConversation>{};
  final _threads = <String, ChatThread>{};
  final _presence = <String, ({bool online, int version})>{};
  int _presenceVersion = 0;
  int unread = 0;
  String? _cursor;
  String? inboxError;
  bool inboxLoaded = false;
  bool _refreshAgain = false;
  bool _paging = false;
  int _inboxPages = 1;
  Future<void>? _refreshing;
  ChatThread? _active;
  ChatSocket? _socket;
  StreamSubscription<ChatEvent>? _subscription;
  Timer? _retry;
  int _attempt = 0;
  bool _connecting = false;
  bool _foreground = true;
  bool _disposed = false;

  bool get connected => _socket?.connected ?? false;
  bool get foreground => _foreground;
  bool get moreConversations => _cursor != null;
  bool get loadingMore => _paging;
  String get userId => auth.user?.id ?? '';
  bool online(ChatPeer peer) =>
      connected && (_presence[peer.id]?.online ?? peer.online);

  List<ChatConversation> get conversations =>
      _rows.values.toList()..sort((a, b) {
        final byDate = b.lastActivity.compareTo(a.lastActivity);
        if (byDate != 0) return byDate;
        return BigInt.parse(b.id).compareTo(BigInt.parse(a.id));
      });

  void setForeground(bool value) {
    if (_foreground == value) return;
    _foreground = value;
    if (value) {
      unawaited(connect());
    } else {
      _retry?.cancel();
      _retry = null;
      _detach();
    }
    _notify();
  }

  Future<void> connect() async {
    if (_disposed || !_foreground || _connecting || connected) return;
    _retry?.cancel();
    _retry = null;
    _connecting = true;
    try {
      final socket = await auth.requestWithSession(api.connectChat);
      if (_disposed || !_foreground || !socket.connected) {
        socket.close();
        return;
      }
      _socket = socket;
      _subscription = socket.updates.listen(
        _event,
        onDone: () {
          if (_socket == socket) _detach();
          _schedule();
        },
      );
      _attempt = 0;
      _notify();
      unawaited(refreshInbox());
      if (_active case final thread?) unawaited(sync(thread));
    } on AuthRequestException catch (error) {
      if (!inboxLoaded) inboxError = error.message;
    } finally {
      _connecting = false;
      _notify();
      if (!connected) _schedule();
    }
  }

  void _event(ChatEvent event) {
    switch (event) {
      case ChatInboxChanged():
        unawaited(refreshInbox());
      case ChatReceived(:final message):
        _accept(message);
      case ChatPresence(:final userId, :final online):
        _presence[userId] = (online: online, version: ++_presenceVersion);
        _notify();
    }
  }

  void _observePresence(String id, bool online, int requestedAt) {
    if ((_presence[id]?.version ?? 0) <= requestedAt) {
      _presence[id] = (online: online, version: requestedAt);
    }
  }

  Future<void> refreshInbox() {
    _refreshAgain = true;
    return _refreshing ??= _refreshInbox().whenComplete(
      () => _refreshing = null,
    );
  }

  Future<void> _refreshInbox() async {
    while (_refreshAgain && !_disposed) {
      _refreshAgain = false;
      final version = _presenceVersion;
      try {
        final pages = <ChatInbox>[];
        String? cursor;
        for (var index = 0; index < _inboxPages; index++) {
          final page = await auth.requestWithSession(
            (token) => api.inbox(token, cursor: cursor),
          );
          pages.add(page);
          cursor = page.next;
          if (cursor == null || _disposed) break;
        }
        if (_disposed) return;
        _rows.clear();
        for (final page in pages) {
          _applyInbox(page, version);
        }
        _cursor = cursor;
        inboxLoaded = true;
        inboxError = null;
      } on AuthRequestException catch (error) {
        inboxError = error.message;
      }
      _notify();
    }
  }

  Future<void> loadMoreInbox() async {
    if (_cursor == null || _paging || _disposed) return;
    _paging = true;
    _notify();
    try {
      await _refreshing;
      final cursor = _cursor;
      if (cursor == null || _disposed) return;
      final version = _presenceVersion;
      final page = await auth.requestWithSession(
        (t) => api.inbox(t, cursor: cursor),
      );
      if (_disposed) return;
      _applyInbox(page, version);
      _cursor = page.next;
      _inboxPages++;
      inboxError = null;
    } on AuthRequestException catch (error) {
      inboxError = error.message;
    } finally {
      _paging = false;
      _notify();
    }
  }

  void _applyInbox(ChatInbox page, int version) {
    unread = page.unread;
    for (final row in page.conversations) {
      _rows[row.id] = row;
      _observePresence(row.peer.id, row.peer.online, version);
      if (_threads[row.id] case final thread?) {
        thread.lastRead = max(thread.lastRead, row.lastReadSeq);
      }
    }
  }

  Future<ChatConversation> startChat(String username) =>
      auth.requestWithSession((token) => api.openChat(token, username));

  ChatThread openThread(ChatConversation conversation) =>
      _threads.putIfAbsent(conversation.id, () => ChatThread(conversation));

  void activate(ChatThread thread) {
    _active = thread;
    unawaited(sync(thread));
  }

  void deactivate(ChatThread thread) {
    if (identical(_active, thread)) _active = null;
  }

  Future<void> sync(ChatThread thread) async {
    if (_disposed) return;
    if (thread.loading) {
      thread._syncAgain = true;
      return;
    }
    thread.loading = true;
    thread.error = null;
    _notify();
    try {
      do {
        thread._syncAgain = false;
        final version = _presenceVersion;
        final firstPage = !thread.loaded;
        final page = await auth.requestWithSession(
          (token) => api.chatHistory(
            token,
            thread.conversation.id,
            after: firstPage ? null : thread._synced,
          ),
        );
        if (_disposed) return;
        if (firstPage) {
          thread.older = page.hasMore;
          // The initial page starts with the latest window, even when older pages exist.
          thread._synced = (page.messages.firstOrNull?.seq ?? 1) - 1;
          thread.loaded = true;
        }
        _merge(thread, page.messages);
        _observePresence(thread.conversation.peer.id, page.online, version);
        thread.lastRead = max(thread.lastRead, page.lastReadSeq);
        if (!firstPage && page.hasMore) thread._syncAgain = true;
        if ((thread._messages.lastKey() ?? 0) > thread._synced ||
            page.lastSeq > thread._synced) {
          thread._syncAgain = true;
        }
      } while (thread._syncAgain && !_disposed);
    } on AuthRequestException catch (error) {
      thread.error = error.message;
    } finally {
      thread.loading = false;
      _notify();
    }
  }

  Future<void> loadOlder(ChatThread thread) async {
    final before = thread._messages.firstKey();
    if (_disposed || thread.loadingOlder || !thread.older || before == null) {
      return;
    }
    thread.loadingOlder = true;
    thread.error = null;
    _notify();
    try {
      final page = await auth.requestWithSession(
        (token) =>
            api.chatHistory(token, thread.conversation.id, before: before),
      );
      if (_disposed) return;
      _merge(thread, page.messages);
      thread.older = page.hasMore;
      thread.lastRead = max(thread.lastRead, page.lastReadSeq);
    } on AuthRequestException catch (error) {
      thread.error = error.message;
    } finally {
      thread.loadingOlder = false;
      _notify();
    }
  }

  void _merge(ChatThread thread, Iterable<ChatMessage> messages) {
    for (final message in messages) {
      thread._messages[message.seq] = message;
      if (message.senderId == userId) {
        thread._outbox.remove(message.clientMessageId);
      }
    }
    if (thread.loaded) {
      while (thread._messages.containsKey(thread._synced + 1)) {
        thread._synced++;
      }
    }
  }

  void _accept(ChatMessage message) {
    if (_threads[message.conversationId] case final thread?) {
      _merge(thread, [message]);
      if (thread.loaded &&
          identical(thread, _active) &&
          message.seq > thread._synced) {
        unawaited(sync(thread));
      }
      _notify();
    }
  }

  void send(ChatThread thread, String content) {
    final pending = PendingChatMessage(content.trim());
    thread._outbox[pending.id] = pending;
    unawaited(retryMessage(thread, pending));
  }

  Future<void> retryMessage(
    ChatThread thread,
    PendingChatMessage pending,
  ) async {
    if (_disposed ||
        pending.sending ||
        !thread._outbox.containsKey(pending.id)) {
      return;
    }
    pending.error = null;
    pending.sending = true;
    _notify();
    try {
      final socket = _socket;
      if (socket == null || !socket.connected) {
        throw const AuthRequestException(
          'Chưa kết nối. Hãy thử lại khi có mạng.',
        );
      }
      _accept(
        await socket.send(thread.conversation.id, pending.id, pending.content),
      );
    } on AuthRequestException catch (error) {
      pending.error = error.message;
      if (error.statusCode == 401) {
        _detach();
        _schedule();
      }
    } finally {
      pending.sending = false;
      _notify();
    }
  }

  Future<void> readVisible(ChatThread thread, int seq) async {
    if (!_foreground || _disposed || !identical(_active, thread)) return;
    thread._readWanted = max(thread._readWanted, seq);
    if (thread._reading || thread._readWanted <= thread.lastRead) return;
    thread._reading = true;
    try {
      while (_foreground &&
          identical(_active, thread) &&
          thread._readWanted > thread.lastRead) {
        final through = thread._readWanted;
        final read = await auth.requestWithSession(
          (token) => api.readChat(token, thread.conversation.id, through),
        );
        if (_disposed) return;
        thread.lastRead = max(thread.lastRead, read);
        unawaited(refreshInbox());
      }
    } on AuthRequestException {
      // The next visible frame after reconnect can retry this cursor.
    } finally {
      thread._reading = false;
    }
  }

  void _schedule() {
    if (_disposed || !_foreground || connected || _retry != null) return;
    final delay = 1 << min(_attempt++, 3);
    _retry = Timer(Duration(seconds: delay), () {
      _retry = null;
      unawaited(connect());
    });
  }

  void _detach() {
    final socket = _socket;
    _socket = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    socket?.close();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _detach();
    super.dispose();
  }
}
