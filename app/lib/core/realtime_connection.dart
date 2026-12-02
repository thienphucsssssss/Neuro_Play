import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../auth/auth_models.dart';

typedef SocketObject = Map<String, dynamic>;

final class RealtimeConnection<Event> {
  RealtimeConnection._(this._socket, this._networkError);

  final io.Socket _socket;
  final AuthRequestException _networkError;
  final _updates = StreamController<Event>.broadcast();
  bool _closing = false;

  static Future<RealtimeConnection<Event>> open<Event>({
    required String baseUrl,
    required String namespace,
    required String token,
    required String networkError,
    required Map<String, Event Function(SocketObject)> decoders,
  }) async {
    final socket = io.io(
      '${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/$namespace',
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableForceNew()
          .disableAutoConnect()
          .disableReconnection()
          .setAuth({'token': token})
          .build(),
    );
    final unavailable = AuthRequestException(networkError);
    final channel = RealtimeConnection<Event>._(socket, unavailable);
    final opened = Completer<void>();
    socket.onConnect((_) {
      if (!opened.isCompleted) opened.complete();
    });
    socket.onConnectError((data) {
      if (opened.isCompleted) return;
      final denied =
          data is Map &&
          data['data'] is Map &&
          (data['data'] as Map)['status'] == 401;
      opened.completeError(
        denied
            ? const AuthRequestException('Phiên đã hết hạn.', statusCode: 401)
            : unavailable,
      );
    });
    socket.onDisconnect((_) {
      if (!opened.isCompleted) opened.completeError(unavailable);
      channel.close();
    });
    for (final event in decoders.entries) {
      socket.on(event.key, (data) {
        if (channel._closing) return;
        try {
          channel._updates.add(event.value(data == null ? {} : object(data)));
        } catch (_) {
          // The feature reloads from its API after a reconnect.
          channel.close();
        }
      });
    }
    socket.connect();
    try {
      await opened.future.timeout(const Duration(seconds: 5));
      return channel;
    } on TimeoutException {
      channel.close();
      throw unavailable;
    } on Exception {
      channel.close();
      rethrow;
    }
  }

  bool get connected => !_closing && _socket.connected;
  Stream<Event> get updates => _updates.stream;

  Future<T> request<T>(
    String event,
    Map<String, Object> payload,
    T Function(SocketObject) decode,
  ) async {
    if (!connected) throw _networkError;
    try {
      final reply = object(
        await _socket.timeout(4000).emitWithAckAsync(event, payload),
      );
      if (reply case {
        'error': final String message,
        'status': final int status,
      }) {
        throw AuthRequestException(message, statusCode: status);
      }
      return decode(reply);
    } on AuthRequestException {
      rethrow;
    } catch (_) {
      throw _networkError;
    }
  }

  void close() {
    if (_closing) return;
    _closing = true;
    _socket.dispose();
    unawaited(_updates.close());
  }

  static SocketObject object(dynamic value) =>
      Map<String, dynamic>.from(value as Map);
}
