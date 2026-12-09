import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/neuro_theme.dart';
import '../game_widgets.dart';
import 'cube.dart';
import 'cube_labels.dart';
import 'cube_render_controller.dart';
import 'cube_timeline.dart';
import 'cube_web_view.dart';

class CubeSolutionScreen extends StatefulWidget {
  const CubeSolutionScreen({
    required this.start,
    required this.moves,
    this.colorFaces = const {},
    super.key,
  });
  final CubeState start;
  final List<CubeMove> moves;
  final Map<CubeFace, CubeFace> colorFaces;

  @override
  State<CubeSolutionScreen> createState() => _CubeSolutionScreenState();
}

class _CubeSolutionScreenState extends State<CubeSolutionScreen> {
  late final _timeline = CubeTimeline(widget.start, widget.moves);
  late final _renderer = CubeRenderController(_timeline.states.first);
  int _index = 0;
  int? _pending;
  bool _playing = false;
  double _speed = 1;

  bool get _idle => _renderer.isIdle && _pending == null;
  bool get _finished =>
      _index == _timeline.moves.length && _timeline.states[_index].isSolved;

  @override
  void dispose() {
    _renderer.dispose();
    super.dispose();
  }

  Future<bool> _moveTo(int target, {bool reset = false}) async {
    if (!_idle || target < 0 || target > _timeline.moves.length) return false;
    setState(() => _pending = target);
    final state = _timeline.states[target];
    final confirmed = reset
        ? await _renderer.show(state)
        : await _renderer.turn(
            state,
            _timeline.turnBetween(_index, target),
            MediaQuery.disableAnimationsOf(context)
                ? 0
                : (480 / _speed).round(),
          );
    if (!mounted) return false;
    setState(() {
      _pending = null;
      if (confirmed) _index = target;
    });
    if (kDebugMode && confirmed && _finished) {
      debugPrint('Cube 3D verified solved: ${state.facelets}');
    }
    return confirmed;
  }

  Future<void> _playPause() async {
    if (_playing) {
      setState(() => _playing = false);
      return;
    }
    setState(() => _playing = true);
    while (mounted && _playing && _index < _timeline.moves.length) {
      if (!await _moveTo(_index + 1)) break;
    }
    if (mounted && _playing) setState(() => _playing = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _renderer,
    builder: (context, _) {
      final total = _timeline.moves.length;
      final pending = _pending;
      final canStep = _idle && !_playing;
      final caption = switch (pending) {
        0 when _index > 1 => 'Đang trở về bước đầu.',
        final int target when target == _index - 1 => cubeMoveDescription(
          _timeline.turnBetween(_index, target),
        ),
        _ when _finished => 'Đã giải khối.',
        _ when total == 0 => 'Không có nước giải.',
        _ => cubeMoveDescription(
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
          CubeWebView(renderer: _renderer, colorFaces: widget.colorFaces),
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
                  onPressed: canStep && _index > 0
                      ? () => unawaited(_moveTo(_index - 1))
                      : null,
                  child: const Text('Lùi'),
                ),
                FilledButton(
                  onPressed: _playing || canStep && _index < total
                      ? _playPause
                      : null,
                  child: Text(_playing ? 'Tạm dừng' : 'Tự chạy'),
                ),
                OutlinedButton(
                  onPressed: canStep && _index < total
                      ? () => unawaited(_moveTo(_index + 1))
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
              onChanged: _renderer.isReady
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
              onPressed: canStep && _index != 0
                  ? () => unawaited(_moveTo(0, reset: true))
                  : null,
              child: const Text('Xem lại từ đầu'),
            ),
          ],
        ],
      );
    },
  );
}
