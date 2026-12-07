import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../auth/auth_controller.dart';
import '../../../auth/auth_models.dart';
import '../../../core/request_id.dart';
import '../../../matches/match_api.dart';
import 'caro_duel_api.dart';

typedef _CaroTurn = ({String id, int number, int index, int value});

final class CaroDuelController extends ChangeNotifier {
  CaroDuelController({required this.api, required this.auth});

  final CaroDuelApi api;
  final AuthController auth;

  final _matches = <String, CaroDuel>{};
  CaroDuelSocket? _socket;
  StreamSubscription<CaroDuel>? _subscription;
  Timer? _retry;
  Timer? _heartbeat;
  _CaroTurn? _pending;
  ({String username, String requestId})? _invitation;
  String? _joined;
  String? _message;
  bool _loading = true;
  bool _refreshing = false;
  bool _busy = false;
  bool _disposed = false;
  bool _foreground = true;
  bool _connecting = false;
  bool _joining = false;
  int _connectionEpoch = 0;
  int _attempt = 0;
  int _lastServerNow = 0;
  int _clockOffset = 0;

  CaroDuel? match(String id) => _matches[id];
  Iterable<CaroDuel> get invitations =>
      _matches.values.where((match) => match.status == MatchStatus.invited);
  Iterable<CaroDuel> get recent => _matches.values
      .toList()
      .reversed
      .where((match) => match.status == MatchStatus.ended)
      .take(8);
  CaroDuel? get active =>
      _matches.values.where((match) => match.active).firstOrNull;
  String? get message => _message;
  bool get connected => _socket?.connected ?? false;
  bool get loading => _loading;
  bool get busy => _busy;
  int get serverNow => DateTime.now().millisecondsSinceEpoch + _clockOffset;
  bool joined(String id) => connected && _joined == id;
  bool moving(String id) => _pending?.id == id;

  void start() {
    unawaited(refresh());
    unawaited(connect());
  }

  void setForeground(bool value) {
    if (_foreground == value || _disposed) return;
    _foreground = value;
    if (value) {
      start();
    } else {
      _connectionEpoch++;
      _retry?.cancel();
      _retry = null;
      _detach();
    }
  }

  Future<void> refresh() async {
    if (_refreshing || _disposed) return;
    _refreshing = true;
    try {
      final matches = await auth.requestWithSession(api.matches);
      if (_disposed) return;
      for (final match in matches.reversed) {
        _receive(match);
      }
      _message = null;
      unawaited(_joinActive());
    } on AuthRequestException catch (error) {
      _message = error.message;
    } finally {
      _refreshing = false;
      _loading = false;
      _notify();
    }
  }

  Future<void> connect() async {
    if (_disposed || !_foreground || _connecting || connected) return;
    _retry?.cancel();
    _retry = null;
    _connecting = true;
    final epoch = _connectionEpoch;
    try {
      final socket = await auth.requestWithSession(api.open);
      if (_disposed ||
          !_foreground ||
          epoch != _connectionEpoch ||
          !socket.connected) {
        socket.close();
        return;
      }
      _socket = socket;
      _subscription = socket.updates.listen((match) {
        _receive(match);
        unawaited(_joinActive());
      }, onDone: () => _reconnect(socket));
      await refresh();
      await _joinActive();
      if (_socket != socket || !socket.connected) return;
      _attempt = 0;
      _heartbeat = Timer.periodic(const Duration(seconds: 8), (_) {
        unawaited(_synchronize(socket));
      });
    } on AuthRequestException catch (error) {
      _message = error.message;
      if (_socket case final socket?) _reconnect(socket);
    } finally {
      _connecting = false;
      if (!connected) _scheduleReconnect();
      _notify();
    }
  }

  Future<void> invite(String username) {
    final previous = _invitation;
    final requestId = previous?.username == username
        ? previous!.requestId
        : newRequestId();
    _invitation = (username: username, requestId: requestId);
    return _run(() async {
      final result = await auth.requestWithSession(
        (token) => api.invite(token, username, requestId),
      );
      _invitation = null;
      return result;
    });
  }

  Future<void> decide(String id, MatchDecision decision) => _run(
    () => auth.requestWithSession((token) => api.decide(token, id, decision)),
  );

  Future<void> ready(String id) async {
    final socket = _socket;
    if (socket == null || !joined(id) || match(id)?.me.ready != false) return;
    await _run(() => socket.request('ready', {'matchId': id}));
  }

  Future<void> play(String id, int index) async {
    final socket = _socket;
    final current = match(id);
    if (socket == null ||
        !joined(id) ||
        _pending != null ||
        current == null ||
        !current.myTurn ||
        current.board?.isEmpty(index) != true) {
      return;
    }
    final turn = (
      id: id,
      number: current.moveNo + 1,
      index: index,
      value: current.isHost ? 1 : 2,
    );
    _pending = turn;
    _message = null;
    _notify();
    await _send(socket, turn);
  }

  Future<void> _send(CaroDuelSocket socket, _CaroTurn turn) async {
    try {
      final update = await socket.request('move', {
        'matchId': turn.id,
        'moveNo': turn.number,
        'cellIndex': turn.index,
        'value': turn.value,
      });
      if (_socket != socket) return;
      if (_pending == turn) _pending = null;
      _receive(update);
      _notify();
    } on AuthRequestException catch (error) {
      if (_socket != socket) return;
      final status = error.statusCode;
      if (status != null && status >= 400 && status < 500 && status != 401) {
        if (_pending == turn) _pending = null;
        _message = error.message;
        _notify();
        await _synchronize(socket);
      } else {
        _reconnect(socket);
      }
    }
  }

  Future<void> _run(Future<CaroDuel> Function() send) async {
    if (_busy || _disposed) return;
    _busy = true;
    _message = null;
    _notify();
    try {
      _receive(await send());
      unawaited(_joinActive());
    } on AuthRequestException catch (error) {
      _message = error.message;
      if (error.statusCode == null || error.statusCode == 401) {
        if (_socket case final socket?) _reconnect(socket);
      }
    } finally {
      _busy = false;
      _notify();
    }
  }

  void _receive(CaroDuel update) {
    if (_disposed) return;
    if (update.serverNow >= _lastServerNow) {
      _lastServerNow = update.serverNow;
      _clockOffset = update.serverNow - DateTime.now().millisecondsSinceEpoch;
    }
    final old = _matches[update.id];
    if (old != null &&
        (update.revision < old.revision ||
            update.revision == old.revision &&
                update.serverNow < old.serverNow)) {
      return;
    }
    _matches
      ..remove(update.id)
      ..[update.id] = update;
    if (_matches.length > 80) {
      final oldest = _matches.values
          .where((match) => match.status == MatchStatus.ended)
          .firstOrNull;
      if (oldest != null) _matches.remove(oldest.id);
    }
    if (update.status == MatchStatus.ended && _joined == update.id) {
      _joined = null;
    }
    if (_pending case final turn?
        when turn.id == update.id &&
            (update.status == MatchStatus.ended ||
                update.moveNo >= turn.number)) {
      _pending = null;
    }
    _notify();
  }

  Future<void> _joinActive() async {
    final socket = _socket;
    final game = active;
    if (_joining ||
        socket == null ||
        !socket.connected ||
        game == null ||
        _joined == game.id) {
      return;
    }
    _joining = true;
    try {
      final update = await socket.request('join', {'matchId': game.id});
      if (_socket != socket) return;
      _receive(update);
      _joined = match(game.id)?.active == true ? game.id : null;
      if (_pending case final turn? when turn.id == _joined) {
        await _send(socket, turn);
      }
    } on AuthRequestException {
      _reconnect(socket);
    } finally {
      _joining = false;
      _notify();
      if (_socket != socket && connected) unawaited(_joinActive());
    }
  }

  Future<void> _synchronize(CaroDuelSocket socket) async {
    final id = _joined;
    if (_socket != socket || id == null || !socket.connected) return;
    try {
      final update = await socket.request('heartbeat', {'matchId': id});
      if (_socket == socket) _receive(update);
    } on AuthRequestException {
      _reconnect(socket);
    }
  }

  void _reconnect(CaroDuelSocket socket) {
    if (_socket != socket) return;
    _detach();
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed ||
        !_foreground ||
        _retry != null ||
        auth.phase != AuthPhase.signedIn) {
      return;
    }
    final delay = min(1 << min(_attempt++, 3), 8);
    _retry = Timer(Duration(seconds: delay), () {
      _retry = null;
      unawaited(connect());
    });
  }

  void _detach() {
    final socket = _socket;
    _socket = null;
    _joined = null;
    _heartbeat?.cancel();
    _heartbeat = null;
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
