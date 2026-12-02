import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import '../sudoku/sudoku_puzzle.dart';
import 'match_api.dart';

typedef _Move = ({String matchId, int number, int index, int value});

final class MatchController extends ChangeNotifier {
  MatchController(this.api, this.auth);

  final MatchApi api;
  final AuthController auth;
  final _matches = <String, MatchSnapshot>{};
  MatchSocket? _socket;
  StreamSubscription<MatchSnapshot>? _subscription;
  Timer? _retry;
  Timer? _heartbeat;
  bool _foreground = true;
  bool _disposed = false;
  bool _connecting = false;
  bool _joining = false;
  String? _joined;
  _Move? _pending;
  ({String username, SudokuDifficulty difficulty, String id})? _inviteRequest;
  int _attempt = 0;
  int _clockOffset = 0;
  int _lastServerTime = 0;
  String? _message;
  bool _sending = false;

  String? get message => _message;
  bool get sending => _sending;
  bool get connected => _socket?.connected ?? false;
  int get serverNow => DateTime.now().millisecondsSinceEpoch + _clockOffset;
  Iterable<MatchSnapshot> get invitations =>
      _matches.values.where((match) => match.status == MatchStatus.invited);
  int get incomingCount => invitations.where((match) => !match.isHost).length;
  Iterable<MatchSnapshot> get recent => _matches.values
      .toList()
      .reversed
      .where(
        (match) =>
            match.status == MatchStatus.ended &&
            (match.rating != null || match.isHost),
      )
      .take(8);
  MatchSnapshot? get active =>
      _matches.values.where((match) => match.active).firstOrNull;
  MatchSnapshot? match(String id) => _matches[id];
  bool joined(String id) => connected && _joined == id;
  bool moving(String id) => _pending?.matchId == id;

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
  }

  Future<void> connect() async {
    if (_disposed || !_foreground || _connecting || connected) return;
    _retry?.cancel();
    _retry = null;
    _connecting = true;
    try {
      final channel = await auth.requestWithSession(api.openMatches);
      if (_disposed || !_foreground || !channel.connected) {
        channel.close();
        return;
      }
      _socket = channel;
      _subscription = channel.updates.listen((update) {
        _receive(update);
        unawaited(_joinActive());
      }, onDone: () => _reconnect(channel));
      await refresh();
      await _joinActive();
      if (_socket != channel || !channel.connected) return;
      _attempt = 0;
      _heartbeat = Timer.periodic(
        const Duration(seconds: 10),
        (_) => unawaited(_sendHeartbeat(channel)),
      );
    } on AuthRequestException catch (error) {
      if (_message != error.message) {
        _message = error.message;
        _notify();
      }
      if (_socket case final socket?) _reconnect(socket);
    } finally {
      _connecting = false;
      if (!connected) _schedule();
      _notify();
    }
  }

  Future<void> refresh() async {
    final snapshots = await auth.requestWithSession(api.matches);
    if (_disposed) return;
    for (final match in snapshots.reversed) {
      _receive(match);
    }
    _message = null;
    _notify();
  }

  void _receive(MatchSnapshot update) {
    if (_disposed) return;
    if (update.serverNow >= _lastServerTime) {
      _lastServerTime = update.serverNow;
      _clockOffset = update.serverNow - DateTime.now().millisecondsSinceEpoch;
    }
    final previous = _matches[update.id];
    if (previous != null &&
        (update.revision < previous.revision ||
            update.revision == previous.revision &&
                update.serverNow < previous.serverNow)) {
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
    if (update.status == MatchStatus.ended) {
      if (update.id == _joined) _joined = null;
      if (_pending?.matchId == update.id) _pending = null;
      if (update.rating != null && previous?.rating == null) {
        unawaited(auth.reloadProfile());
      }
    }
    _notify();
  }

  Future<void> _joinActive() async {
    final socket = _socket;
    final current = active;
    if (_joining ||
        socket == null ||
        !socket.connected ||
        current == null ||
        current.id == _joined) {
      return;
    }
    _joining = true;
    try {
      final update = await socket.request('join', {'matchId': current.id});
      if (_socket != socket) return;
      _receive(update);
      _joined = match(update.id)?.active == true ? update.id : null;
      if (_pending case final move? when move.matchId == _joined) {
        await _sendMove(socket, move);
      }
    } on AuthRequestException {
      _reconnect(socket);
    } finally {
      _joining = false;
      _notify();
      if (_socket != socket && connected) unawaited(_joinActive());
    }
  }

  Future<void> _sendHeartbeat(MatchSocket socket) async {
    final id = _joined;
    if (_socket != socket || id == null || !socket.connected) return;
    try {
      final update = await socket.request('heartbeat', {'matchId': id});
      if (_socket == socket) _receive(update);
    } on AuthRequestException {
      _reconnect(socket);
    }
  }

  Future<void> invite(String username, SudokuDifficulty difficulty) async {
    final existing = _inviteRequest;
    final id =
        existing != null &&
            existing.username == username &&
            existing.difficulty == difficulty
        ? existing.id
        : _uuid();
    _inviteRequest = (username: username, difficulty: difficulty, id: id);
    await _http(() async {
      final update = await auth.requestWithSession(
        (token) => api.invite(token, username, difficulty, id),
      );
      _inviteRequest = null;
      return update;
    });
  }

  Future<void> decide(String id, MatchDecision decision) => _http(
    () => auth.requestWithSession((token) => api.decide(token, id, decision)),
  );

  Future<void> _http(Future<MatchSnapshot> Function() request) async {
    if (_sending || _disposed) return;
    _sending = true;
    _message = null;
    _notify();
    try {
      _receive(await request());
      unawaited(_joinActive());
    } on AuthRequestException catch (error) {
      _message = error.message;
    } finally {
      _sending = false;
      _notify();
    }
  }

  Future<void> ready(String id) async {
    final socket = _socket;
    if (socket == null || !joined(id)) return;
    try {
      final update = await socket.request('ready', {'matchId': id});
      if (_socket == socket) _receive(update);
    } on AuthRequestException catch (error) {
      _message = error.message;
      _reconnect(socket);
    }
  }

  Future<void> move(String id, int index, int value) async {
    final socket = _socket;
    final current = match(id);
    if (socket == null ||
        !joined(id) ||
        _pending != null ||
        current == null ||
        current.status != MatchStatus.playing) {
      return;
    }
    final move = (
      matchId: id,
      number: current.moveNo + 1,
      index: index,
      value: value,
    );
    _pending = move;
    _message = null;
    _notify();
    await _sendMove(socket, move);
  }

  Future<void> _sendMove(MatchSocket socket, _Move move) async {
    try {
      final update = await socket.request('move', {
        'matchId': move.matchId,
        'moveNo': move.number,
        'cellIndex': move.index,
        'value': move.value,
      });
      if (_socket != socket) return;
      if (_pending == move) _pending = null;
      _receive(update);
      if (update.me.durationSec != null &&
          update.status == MatchStatus.playing) {
        unawaited(_confirmFinish(socket, move.matchId));
      }
    } on AuthRequestException catch (error) {
      if (_socket != socket) return;
      if (error.statusCode case final code?
          when code >= 400 && code < 500 && code != 401) {
        // Another device may have taken the same turn. Load the authoritative board.
        if (_pending == move) _pending = null;
        _message = error.message;
      }
      _reconnect(socket);
    }
  }

  Future<void> _confirmFinish(MatchSocket socket, String id) async {
    try {
      final update = await socket.request('finish', {'matchId': id});
      if (_socket == socket) _receive(update);
    } on AuthRequestException {
      // The final accepted move has already recorded the finish.
    }
  }

  void _reconnect(MatchSocket channel) {
    if (_socket != channel) return;
    _detach();
    _schedule();
  }

  void _schedule() {
    if (_disposed || !_foreground || _retry != null) return;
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

  static String _uuid() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
