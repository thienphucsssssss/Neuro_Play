import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../auth/auth_models.dart';
import 'match_api.dart';

final class SocketIoMatches implements MatchSocket {
  SocketIoMatches._(this._socket);

  final io.Socket _socket;
  final _updates = StreamController<MatchSnapshot>.broadcast();
  bool _closing = false;
  static const _networkError = AuthRequestException(
    'Không kết nối được thách đấu.',
  );

  static Future<MatchSocket> open(String baseUrl, String token) async {
    final socket = io.io(
      '${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/matches',
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableForceNew()
          .disableAutoConnect()
          .disableReconnection()
          .setAuth({'token': token})
          .build(),
    );
    final channel = SocketIoMatches._(socket);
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
            : _networkError,
      );
    });
    socket.onDisconnect((_) {
      if (!opened.isCompleted) opened.completeError(_networkError);
      channel.close();
    });
    for (final event in ['invite', 'start', 'progress', 'result']) {
      socket.on('match:$event', (data) {
        if (channel._closing) return;
        try {
          channel._updates.add(MatchSnapshot.fromJson(_object(data)));
        } catch (_) {
          // A fresh snapshot will be requested when the channel reconnects.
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
      throw _networkError;
    } on Exception {
      channel.close();
      rethrow;
    }
  }

  @override
  bool get connected => !_closing && _socket.connected;

  @override
  Stream<MatchSnapshot> get updates => _updates.stream;

  @override
  Future<MatchSnapshot> request(
    String event,
    Map<String, Object> payload,
  ) async {
    if (!connected) throw _networkError;
    try {
      final reply = _object(
        await _socket.timeout(4000).emitWithAckAsync('match:$event', payload),
      );
      if (reply case {
        'error': final String message,
        'status': final int status,
      }) {
        throw AuthRequestException(message, statusCode: status);
      }
      return MatchSnapshot.fromJson(_object(reply['match']));
    } on AuthRequestException {
      rethrow;
    } catch (_) {
      throw _networkError;
    }
  }

  @override
  void close() {
    if (_closing) return;
    _closing = true;
    _socket.dispose();
    unawaited(_updates.close());
  }

  static Map<String, dynamic> _object(dynamic value) =>
      Map<String, dynamic>.from(value as Map);
}
