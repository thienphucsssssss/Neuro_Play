import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/neuro_theme.dart';
import '../game_widgets.dart';
import 'cube.dart';
import 'cube_labels.dart';
import 'cube_timeline.dart';

class CubeSolutionScreen extends StatefulWidget {
  const CubeSolutionScreen({
    required this.start,
    required this.moves,
    super.key,
  });
  final CubeState start;
  final List<CubeMove> moves;

  @override
  State<CubeSolutionScreen> createState() => _CubeSolutionScreenState();
}

class _CubeSolutionScreenState extends State<CubeSolutionScreen> {
  static const _asset = 'assets/rubik/index.html';
  static const _geometryError =
      'Không hiển thị được khối 3D. Hãy tải lại để tiếp tục.';
  late final _timeline = CubeTimeline(widget.start, widget.moves);
  WebViewController? _web;
  Timer? _deadline;
  int _generation = 0;
  int _command = 0;
  int _index = 0;
  int? _pending;
  bool _initializing = true;
  bool _receivedReady = false;
  bool _playing = false;
  double _speed = 1;
  String? _error;

  bool get _usable => _web != null && !_initializing && _error == null;
  bool get _idle => _usable && _pending == null;
  bool get _finished =>
      _index == _timeline.moves.length && _timeline.states[_index].isSolved;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _deadline?.cancel();
    super.dispose();
  }

  void _open() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      _initializing = false;
      _error = 'Màn xem khối 3D hiện hỗ trợ Android.';
      return;
    }
    final generation = ++_generation;
    final web = WebViewController();
    _web = web;
    _initializing = true;
    _receivedReady = false;
    _pending = null;
    _error = null;
    _armDeadline(const Duration(seconds: 12), generation);
    unawaited(_configure(web, generation));
  }

  Future<void> _configure(WebViewController web, int generation) async {
    try {
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setBackgroundColor(NeuroTheme.cubeFill);
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              request.url == 'file:///android_asset/flutter_assets/$_asset'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) _fail(generation);
          },
        ),
      );
      await web.addJavaScriptChannel(
        'CubeBridge',
        onMessageReceived: (message) => _receive(message.message, generation),
      );
      if (mounted && generation == _generation) {
        await web.loadFlutterAsset(_asset);
      }
    } catch (_) {
      _fail(generation);
    }
  }

  void _fail(int generation) {
    if (!mounted || generation != _generation) return;
    _deadline?.cancel();
    setState(() {
      _error = _geometryError;
      _playing = false;
      _pending = null;
      _initializing = false;
    });
  }

  void _armDeadline(Duration duration, int generation) {
    _deadline?.cancel();
    _deadline = Timer(duration, () => _fail(generation));
  }

  void _receive(String payload, int generation) {
    if (!mounted || generation != _generation || _error != null) return;
    final Object? message;
    try {
      message = jsonDecode(payload);
    } on FormatException {
      _fail(generation);
      return;
    }
    switch (message) {
      case {'event': 'onReady'} when !_receivedReady:
        _receivedReady = true;
        _send(
          'setState',
          _index,
          parameters: {
            'geometry': [
              for (final sticker in CubeState.geometry)
                [
                  sticker.point.x,
                  sticker.point.y,
                  sticker.point.z,
                  sticker.normal.x,
                  sticker.normal.y,
                  sticker.normal.z,
                ],
            ],
            'colors': {
              for (final face in CubeFace.values)
                face.letter:
                    '#${face.color.toARGB32().toRadixString(16).substring(2)}',
            },
          },
        );
      case {
            'event': 'onMoveFinished',
            'commandId': final int command,
            'index': final int index,
            'facelets': final String facelets,
          }
          when command == _command && index == _pending:
        if (facelets != _timeline.states[index].facelets) {
          _fail(generation);
          return;
        }
        _deadline?.cancel();
        setState(() {
          _index = index;
          _initializing = false;
          _pending = null;
          if (_finished) _playing = false;
        });
        if (kDebugMode && _finished) {
          debugPrint('Cube 3D verified solved: $facelets');
        }
        if (_playing) _advance(_index + 1, autoplay: true);
      case {'event': 'onError'}:
        _fail(generation);
    }
  }

  Future<void> _call(String method, [Object? input]) async {
    final generation = _generation;
    try {
      await _web!.runJavaScript(
        'window.cubeViewer.$method(${input == null ? '' : jsonEncode(input)})',
      );
    } catch (_) {
      _fail(generation);
    }
  }

  void _send(
    String method,
    int target, {
    Map<String, Object> parameters = const {},
    bool sequence = false,
  }) {
    setState(() => _pending = target);
    _armDeadline(const Duration(seconds: 6), _generation);
    final step = {
      'commandId': ++_command,
      'index': target,
      'facelets': _timeline.states[target].facelets,
      ...parameters,
    };
    unawaited(_call(method, sequence ? [step] : step));
  }

  void _advance(int target, {bool autoplay = false}) {
    if (!_idle || target < 0 || target > _timeline.moves.length) return;
    _send(
      autoplay ? 'playSequence' : 'applyMove',
      target,
      sequence: autoplay,
      parameters: {
        'move': _timeline.turnBetween(_index, target).toString(),
        'milliseconds': MediaQuery.disableAnimationsOf(context)
            ? 0
            : (480 / _speed).round(),
      },
    );
  }

  void _playPause() {
    if (_playing) {
      setState(() => _playing = false);
      unawaited(_call('pause'));
    } else {
      setState(() => _playing = true);
      _advance(_index + 1, autoplay: true);
    }
  }

  String _description(CubeMove move) =>
      'Xoay mặt ${move.face.label.toLowerCase()} ${switch (move.turns) {
        2 => '180°',
        3 => 'ngược chiều kim đồng hồ',
        _ => 'theo chiều kim đồng hồ',
      }} khi nhìn thẳng vào mặt đó.';

  @override
  Widget build(BuildContext context) {
    final total = _timeline.moves.length;
    final pending = _pending;
    final caption = switch (pending) {
      0 when _index > 1 => 'Đang trở về bước đầu.',
      final int target when target == _index - 1 => _description(
        _timeline.turnBetween(_index, target),
      ),
      _ when _finished => 'Đã giải khối.',
      _ => _description(
        _timeline.moves[(pending ?? _index + 1).clamp(1, total) - 1],
      ),
    };
    return LocalGamePage(
      title: 'Lời giải 3D',
      maxWidth: 520,
      children: [
        Text(
          'Suy luận logic',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: NeuroTheme.cube),
        ),
        if (_web case final controller?)
          ClipRRect(
            borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
            child: AspectRatio(
              aspectRatio: 1.13,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  WebViewWidget(
                    key: ValueKey(_generation),
                    controller: controller,
                    gestureRecognizers: {
                      Factory<EagerGestureRecognizer>(
                        EagerGestureRecognizer.new,
                      ),
                    },
                  ),
                  if (_initializing)
                    const ColoredBox(
                      color: NeuroTheme.cubeFill,
                      child: Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Đang tải khối 3D',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (_error case final message?) ...[
          Semantics(liveRegion: true, child: Text(message)),
          if (_web != null)
            OutlinedButton(
              onPressed: () => setState(_open),
              child: const Text('Tải lại khối 3D'),
            ),
        ],
        if (_usable)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              IconButton(
                tooltip: 'Góc nhìn trái',
                onPressed: () => _call('orbit', -0.55),
                icon: const Icon(Icons.rotate_left),
              ),
              IconButton(
                tooltip: 'Góc nhìn phải',
                onPressed: () => _call('orbit', 0.55),
                icon: const Icon(Icons.rotate_right),
              ),
              TextButton(
                onPressed: () => _call('resetCamera'),
                child: const Text('Đặt lại góc nhìn'),
              ),
            ],
          ),
        Semantics(
          liveRegion: true,
          child: Text(
            'Bước $_index/$total · $caption',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (total > 0) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: _idle && _index > 0
                    ? () => _advance(_index - 1)
                    : null,
                child: const Text('Lùi'),
              ),
              FilledButton(
                onPressed: _playing || _idle && _index < total
                    ? _playPause
                    : null,
                child: Text(_playing ? 'Tạm dừng' : 'Tự chạy'),
              ),
              OutlinedButton(
                onPressed: _idle && _index < total
                    ? () => _advance(_index + 1)
                    : null,
                child: const Text('Tiếp'),
              ),
            ],
          ),
          Text('Tốc độ ${_speed.toStringAsFixed(2).replaceFirst('.', ',')}×'),
          Slider(
            value: _speed,
            min: 0.5,
            max: 1.5,
            divisions: 4,
            semanticFormatterCallback: (speed) =>
                '${speed.toStringAsFixed(2)} lần tốc độ',
            onChanged: _usable
                ? (value) => setState(() => _speed = value)
                : null,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final (i, move) in _timeline.moves.indexed)
                Semantics(
                  label: 'Bước ${i + 1}, $move',
                  selected: i + 1 == (pending ?? _index),
                  child: Chip(
                    label: Text('$move'),
                    backgroundColor: i + 1 == (pending ?? _index)
                        ? NeuroTheme.cubeFill
                        : null,
                  ),
                ),
            ],
          ),
          TextButton(
            onPressed: _idle && _index != 0 ? () => _send('reset', 0) : null,
            child: const Text('Xem lại từ đầu'),
          ),
        ],
      ],
    );
  }
}
