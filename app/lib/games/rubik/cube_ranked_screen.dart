import 'package:material_ui/material_ui.dart';

import '../../auth/auth_controller.dart';
import '../../core/neuro_theme.dart';
import '../../scores/score_widgets.dart';
import '../game_widgets.dart';
import 'cube.dart';
import 'cube_labels.dart';
import 'cube_ranked_api.dart';
import 'cube_render_controller.dart';
import 'cube_web_view.dart';

class CubeRankedScreen extends StatefulWidget {
  const CubeRankedScreen({required this.api, required this.auth, super.key});

  final CubeRankedApi api;
  final AuthController auth;

  @override
  State<CubeRankedScreen> createState() => _CubeRankedScreenState();
}

class _CubeRankedScreenState extends State<CubeRankedScreen> {
  final _renderer = CubeRenderController(CubeState.solved);
  final _clock = Stopwatch();
  CubeRankedRound? _round;
  CubeFace _face = CubeFace.f;
  bool _busy = false;
  String? _error;

  bool get _canTurn =>
      !_busy && _error == null && _renderer.isIdle && _round != null;
  Duration _elapsed() => (_round?.elapsed ?? Duration.zero) + _clock.elapsed;

  @override
  void dispose() {
    _renderer.dispose();
    super.dispose();
  }

  Future<void> _request(
    Future<CubeRankedRound> Function(String token) operation, {
    CubeMove? move,
  }) async {
    if (_busy || !_renderer.isIdle) return;
    final previous = _round;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final round = await widget.auth.requestWithSession(operation);
      if (!mounted) return;
      _clock
        ..reset()
        ..start();
      setState(() => _round = round);
      final animate =
          move != null &&
          previous != null &&
          _renderer.confirmedFacelets == previous.board.facelets &&
          previous.board.apply(move).facelets == round.board.facelets;
      if (_renderer.confirmedFacelets != round.board.facelets) {
        final rendered = await (animate
            ? _renderer.turn(
                round.board,
                move,
                MediaQuery.disableAnimationsOf(context) ? 0 : 260,
              )
            : _renderer.show(round.board));
        if (!mounted) return;
        if (!rendered && round.result == null) {
          setState(() => _error = 'Khối 3D chưa đồng bộ. Hãy thử lại.');
        }
      }
      if (move != null) setState(() => _face = move.face);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _play(CubeMove move) async {
    final round = _round;
    if (!_canTurn || round == null || round.result != null) return;
    await _request(
      (token) =>
          widget.api.turnCube(token, round.sessionId, round.moveNo + 1, move),
      move: move,
    );
  }

  @override
  Widget build(BuildContext context) {
    final round = _round;
    final result = round?.result;
    if (result != null && !_busy) return _result(context, result);

    return ListenableBuilder(
      listenable: _renderer,
      builder: (context, _) => LocalGamePage(
        title: 'Rubik 3×3 Xếp hạng',
        maxWidth: 520,
        children: [
          if (round != null)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 16,
              runSpacing: 8,
              children: [
                LocalGameClock(elapsed: _elapsed),
                LocalGameMetric(label: 'Số nước', value: '${round.moveNo}'),
                LocalGameMetric(label: 'Gợi ý', value: '${round.hintsUsed}'),
              ],
            ),
          CubeWebView(
            key: const ValueKey('ranked-cube-view'),
            renderer: _renderer,
            onMove: _play,
            showReload: true,
          ),
          if (_error case final message?) ...[
            Semantics(liveRegion: true, child: Text(message)),
            if (round != null)
              OutlinedButton(
                onPressed: !_busy && _renderer.isIdle
                    ? () => _request(
                        (token) => widget.api.readCube(token, round.sessionId),
                      )
                    : null,
                child: const Text('Đồng bộ lại'),
              ),
          ],
          if (round == null)
            FilledButton(
              onPressed: !_busy && _renderer.isIdle
                  ? () => _request(widget.api.startCube)
                  : null,
              child: Text(_busy ? 'Đang tạo ván…' : 'Bắt đầu ván'),
            )
          else ...[
            if (_busy)
              const LinearProgressIndicator(
                semanticsLabel: 'Đang xác nhận với máy chủ',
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
                      onSelected: _canTurn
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
                    onPressed: _canTurn
                        ? () => _play(CubeMove(_face, turns: turns))
                        : null,
                    child: Text(label),
                  ),
              ],
            ),
            if (round.hint case final hint?)
              Card(
                color: NeuroTheme.cubeFill,
                child: ListTile(
                  title: Text('Gợi ý · $hint'),
                  subtitle: Text(cubeMoveDescription(hint)),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: _canTurn,
                  onTap: _canTurn ? () => _play(hint) : null,
                ),
              )
            else
              TextButton(
                onPressed: _canTurn
                    ? () => _request(
                        (token) => widget.api.hintCube(
                          token,
                          round.sessionId,
                          round.moveNo,
                        ),
                      )
                    : null,
                child: const Text('Gợi ý một nước (−40 điểm)'),
              ),
          ],
        ],
      ),
    );
  }

  Widget _result(BuildContext context, CubeRankedResult result) =>
      LocalGamePage(
        title: 'Kết quả Rubik',
        children: [
          LocalGameResult(
            title: 'Đã giải khối 3×3',
            skill: 'Suy luận logic',
            success: true,
            metrics: [
              SizedBox(
                width: double.infinity,
                child: Semantics(
                  header: true,
                  child: Text(
                    '${scoreNumber(result.score)} điểm',
                    style: NeuroTheme.score.copyWith(color: NeuroTheme.success),
                  ),
                ),
              ),
              LocalGameMetric(
                label: 'Thời gian',
                value: roundTime(Duration(seconds: result.durationSec)),
              ),
              LocalGameMetric(label: 'Số nước', value: '${result.moveCount}'),
              LocalGameMetric(label: 'Gợi ý', value: '${result.hintsUsed}'),
            ],
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Về mục Rubik'),
          ),
        ],
      );
}
