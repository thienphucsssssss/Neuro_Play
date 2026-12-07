import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'cube.dart';

typedef CubeCommandSender = Future<void> Function(String method, Object? value);

class CubeRenderController extends ChangeNotifier {
  CubeRenderController(CubeState initial) : _confirmed = initial;

  static const _renderError =
      'Không hiển thị được khối 3D. Hãy tải lại để tiếp tục.';
  CubeState _confirmed;
  CubeCommandSender? _send;
  Timer? _deadline;
  int _generation = 0;
  int _command = 0;
  bool _ready = false;
  bool _interactive = false;
  bool _started = false;
  bool _disposed = false;
  String? _error;
  ({int id, CubeState target, Completer<bool> result})? _pending;

  String get confirmedFacelets => _confirmed.facelets;
  bool get isReady => _ready && _error == null;
  bool get isIdle => isReady && _pending == null;
  String? get error => _error;

  int attach(CubeCommandSender send, {required bool interactive}) {
    _cancelPending();
    final generation = ++_generation;
    _send = send;
    _interactive = interactive;
    _ready = false;
    _started = false;
    _error = null;
    _arm(const Duration(seconds: 12), generation);
    notifyListeners();
    return generation;
  }

  bool isCurrent(int generation) => !_disposed && generation == _generation;

  void receive(
    int generation,
    String payload, {
    required Map<String, String> colors,
    ValueChanged<CubeMove>? onMove,
  }) {
    if (!isCurrent(generation) || _error != null) return;
    final Object? event;
    try {
      event = jsonDecode(payload);
    } on FormatException {
      fail(generation);
      return;
    }
    switch (event) {
      case {'event': 'onReady'} when !_started:
        _started = true;
        unawaited(
          _change('setState', _confirmed, {
            'geometry': [
              for (final (:point, :normal) in CubeState.geometry)
                [point.x, point.y, point.z, normal.x, normal.y, normal.z],
            ],
            'colors': colors,
            'interactive': _interactive,
          }),
        );
      case {
        'event': 'onMoveFinished',
        'commandId': final int id,
        'facelets': final String facelets,
      }:
        final pending = _pending;
        if (pending == null || pending.id != id) return;
        if (pending.target.facelets != facelets) {
          fail(generation);
          return;
        }
        _deadline?.cancel();
        _pending = null;
        _confirmed = pending.target;
        _ready = true;
        pending.result.complete(true);
        notifyListeners();
      case {'event': 'onMoveRequested', 'move': final String notation}
          when _interactive && isIdle && onMove != null:
        final CubeMove move;
        try {
          move = CubeMove.parse(notation);
        } on FormatException {
          return;
        }
        onMove(move);
      case {'event': 'onError'}:
        fail(generation);
    }
  }

  Future<bool> show(CubeState board) =>
      isIdle ? _change('reset', board, const {}) : Future.value(false);

  Future<bool> turn(CubeState board, CubeMove move, int milliseconds) => isIdle
      ? _change('applyMove', board, {
          'move': move.toString(),
          'milliseconds': milliseconds,
        })
      : Future.value(false);

  void orbit(double radians) {
    if (isReady) unawaited(_call('orbit', radians));
  }

  void resetCamera() {
    if (isReady) unawaited(_call('resetCamera', null));
  }

  Future<bool> _change(
    String method,
    CubeState target,
    Map<String, Object> args,
  ) {
    final id = ++_command;
    final result = Completer<bool>();
    _pending = (id: id, target: target, result: result);
    _arm(const Duration(seconds: 6), _generation);
    unawaited(
      _call(method, {'commandId': id, 'facelets': target.facelets, ...args}),
    );
    notifyListeners();
    return result.future;
  }

  Future<void> _call(String method, Object? args) async {
    final generation = _generation;
    try {
      await _send!(method, args);
    } catch (_) {
      fail(generation);
    }
  }

  void _arm(Duration timeout, int generation) {
    _deadline?.cancel();
    _deadline = Timer(timeout, () => fail(generation));
  }

  void _cancelPending() {
    _deadline?.cancel();
    _pending?.result.complete(false);
    _pending = null;
  }

  void fail(int generation) {
    if (!isCurrent(generation) || _error != null) return;
    _cancelPending();
    _ready = false;
    _error = _renderError;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelPending();
    _send = null;
    super.dispose();
  }
}
