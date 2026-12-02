import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/neuro_theme.dart';
import '../game_widgets.dart';
import 'cube.dart';
import 'cube_labels.dart';
import 'cube_practice.dart';
import 'cube_render_controller.dart';
import 'cube_solution_screen.dart';
import 'cube_solve_api.dart';
import 'cube_web_view.dart';

class CubePracticeScreen extends StatefulWidget {
  const CubePracticeScreen({required this.solve, super.key});

  final RequestCubeSolution solve;

  @override
  State<CubePracticeScreen> createState() => _CubePracticeScreenState();
}

class _CubePracticeScreenState extends State<CubePracticeScreen> {
  late final _practice = CubePractice(widget.solve);
  late final _renderer = CubeRenderController(_practice.board);
  late final _changes = Listenable.merge([_practice, _renderer]);
  CubeFace _face = CubeFace.f;

  bool get _editable => _renderer.isIdle && !_practice.isMoving;

  @override
  void dispose() {
    _practice.dispose();
    _renderer.dispose();
    super.dispose();
  }

  Future<bool> _render(CubeState target, CubeMove? move) => move == null
      ? _renderer.show(target)
      : _renderer.turn(
          target,
          move,
          MediaQuery.disableAnimationsOf(context) ? 0 : 260,
        );

  Future<void> _play(CubeMove move) async {
    if (!_editable) return;
    if (await _practice.play(move, _render) && mounted) {
      setState(() => _face = move.face);
    }
  }

  void _watchSolution() {
    final snapshot = _practice.board;
    final moves = _practice.solution;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CubeSolutionScreen(start: snapshot, moves: moves),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final hint = _practice.hint;
      final last = _practice.lastMove;
      final solved = _practice.board.isSolved;
      final canUndo = _editable && _practice.moveCount > 0;
      return LocalGamePage(
        title: 'Luyện tập 3×3',
        maxWidth: 520,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              'Số nước: ${_practice.moveCount}${solved
                  ? ' · Đã giải khối.'
                  : last == null
                  ? ''
                  : ' · Nước vừa xoay $last'}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          CubeWebView(renderer: _renderer, onMove: _play, showReload: true),
          const Text(
            'Kéo quanh tâm mặt để xoay lớp. Kéo vùng trống để đổi góc nhìn.',
          ),
          if (!solved && hint == null) ...[
            if (_practice.hintError case final error?)
              Semantics(liveRegion: true, child: Text(error)),
            FilledButton(
              onPressed: _editable && !_practice.isRequesting
                  ? _practice.requestHint
                  : null,
              child: Text(
                _practice.isRequesting
                    ? 'Đang tìm gợi ý…'
                    : _practice.hintError == null
                    ? 'Gợi ý nước tiếp theo'
                    : 'Thử lại gợi ý',
              ),
            ),
          ],
          if (hint != null)
            Card(
              color: NeuroTheme.cubeFill,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Gợi ý: $hint · ${cubeMoveDescription(hint)}',
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton(
                          onPressed: _editable ? () => _play(hint) : null,
                          child: const Text('Áp dụng nước này'),
                        ),
                        OutlinedButton(
                          onPressed: _editable ? _watchSolution : null,
                          child: const Text('Xem lời giải'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          Text(
            'Chọn mặt để xoay',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final face in CubeFace.values)
                Semantics(
                  label: 'Mặt ${face.label.toLowerCase()}',
                  child: ChoiceChip(
                    label: Text(face.letter),
                    selected: _face == face,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: _editable
                        ? (_) => setState(() => _face = face)
                        : null,
                  ),
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, turns) in [
                ('Xoay thuận', 1),
                ('Xoay ngược', 3),
                ('Xoay 180°', 2),
              ])
                OutlinedButton(
                  onPressed: _editable
                      ? () => _play(CubeMove(_face, turns: turns))
                      : null,
                  child: Text(label),
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: canUndo
                    ? () => unawaited(_practice.undo(_render))
                    : null,
                child: const Text('Hoàn tác'),
              ),
              TextButton(
                onPressed: canUndo
                    ? () => unawaited(_practice.reset(_render))
                    : null,
                child: const Text('Về thế ban đầu'),
              ),
              TextButton(
                onPressed: _editable
                    ? () => unawaited(_practice.shuffle(_render))
                    : null,
                child: const Text('Xáo trộn mới'),
              ),
            ],
          ),
        ],
      );
    },
  );
}
