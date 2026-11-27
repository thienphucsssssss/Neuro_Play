import 'package:material_ui/material_ui.dart';

import '../game_widgets.dart';
import 'caro_ai.dart';
import 'caro_board.dart';
import 'caro_game.dart';
import 'caro_grid.dart';
import 'caro_zoom.dart';

class CaroScreen extends StatefulWidget {
  const CaroScreen({this.createGame, super.key});

  final CaroGame Function()? createGame;

  @override
  State<CaroScreen> createState() => _CaroScreenState();
}

class _CaroScreenState extends State<CaroScreen> {
  static const _skill = 'Chiến thuật và dự đoán';
  late final CaroGame _game = widget.createGame?.call() ?? CaroGame();

  @override
  void dispose() {
    _game.dispose();
    super.dispose();
  }

  void _zoom() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CaroZoom(
        changes: _game,
        position: () => (
          board: _game.board,
          lastMove: _game.lastMove,
          winningLine: _game.winningLine,
          canPlay: _game.canPlay,
          status: _turnMessage(_game),
        ),
        onPlay: _game.play,
        actions: () => Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: _game.canUndo ? _game.undo : null,
              child: const Text('Hoàn tác'),
            ),
            if (_game.failed)
              OutlinedButton(
                onPressed: _game.retryComputer,
                child: const Text('Thử lại'),
              ),
          ],
        ),
      ),
    );
  }

  void _replay() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          CaroReplay(moves: _game.moves, winningLine: _game.winningLine),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _game,
    builder: (context, _) {
      final difficulty = _game.difficulty;
      final outcome = _game.outcome;
      return LocalGamePage(
        title: outcome == null ? 'Cờ Caro' : 'Kết quả Caro',
        children: difficulty == null
            ? [
                Text(
                  'Chọn độ khó',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const Text(_skill),
                const Text(
                  'Bạn cầm X và đi trước. Xếp ít nhất năm quân liên tiếp để thắng.',
                ),
                for (final level in CaroDifficulty.values)
                  OutlinedButton(
                    onPressed: () => _game.start(level),
                    child: Text(level.label),
                  ),
              ]
            : outcome != null
            ? [
                LocalGameResult(
                  title: switch (outcome) {
                    CaroOutcome.playerWin => 'Bạn thắng!',
                    CaroOutcome.computerWin => 'Máy thắng',
                    CaroOutcome.draw => 'Ván hòa',
                  },
                  skill: _skill,
                  success: outcome == CaroOutcome.playerWin,
                  metrics: [
                    LocalGameMetric(label: 'Độ khó', value: difficulty.label),
                    LocalGameMetric(
                      label: 'Số nước',
                      value: '${_game.moveCount}',
                    ),
                    LocalGameMetric(
                      label: 'Thời gian',
                      value: roundTime(_game.elapsed),
                    ),
                  ],
                ),
                CaroGrid(
                  board: _game.board,
                  lastMove: _game.lastMove,
                  winningLine: _game.winningLine,
                ),
                FilledButton(
                  onPressed: _replay,
                  child: const Text('Xem lại ván'),
                ),
                OutlinedButton(
                  onPressed: () => _game.start(difficulty),
                  child: const Text('Chơi ván mới'),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Về trang chủ'),
                ),
              ]
            : [
                Text('Mức ${difficulty.label.toLowerCase()} · $_skill'),
                Wrap(
                  spacing: 20,
                  runSpacing: 8,
                  children: [
                    LocalGameClock(elapsed: () => _game.elapsed),
                    LocalGameMetric(
                      label: 'Số nước',
                      value: '${_game.moveCount}',
                    ),
                  ],
                ),
                _TurnStatus(game: _game),
                CaroGrid(
                  board: _game.board,
                  lastMove: _game.lastMove,
                  onTap: _game.canPlay ? _game.play : null,
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: _game.canUndo ? _game.undo : null,
                      child: const Text('Hoàn tác'),
                    ),
                    OutlinedButton(
                      onPressed: _zoom,
                      child: const Text('Phóng to'),
                    ),
                    if (_game.failed)
                      FilledButton(
                        onPressed: _game.retryComputer,
                        child: const Text('Thử lại'),
                      ),
                  ],
                ),
              ],
      );
    },
  );
}

class _TurnStatus extends StatelessWidget {
  const _TurnStatus({required this.game});

  final CaroGame game;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      _turnMessage(game),
      style: Theme.of(context).textTheme.titleMedium,
    ),
  );
}

String _turnMessage(CaroGame game) => game.outcome != null
    ? 'Đã kết thúc ván. Đóng bàn phóng to để xem kết quả.'
    : game.failed
    ? 'Máy chưa chọn được nước đi. Bạn có thể thử lại hoặc hoàn tác.'
    : game.thinking
    ? 'Máy đang tính…'
    : 'Lượt của bạn (X)';

class CaroReplay extends StatefulWidget {
  const CaroReplay({required this.moves, required this.winningLine, super.key});

  final List<CaroMove> moves;
  final List<int> winningLine;

  @override
  State<CaroReplay> createState() => _CaroReplayState();
}

class _CaroReplayState extends State<CaroReplay> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final end = _step == widget.moves.length;
    final last = _step == 0 ? null : widget.moves[_step - 1];
    return LocalGamePage(
      title: 'Xem lại ván Caro',
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            'Nước $_step / ${widget.moves.length}'
            '${last == null ? '' : ' · ${last.mark.label} · ${caroCoordinates(last.index)}'}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        CaroGrid(
          board: CaroBoard.fromMoves(widget.moves.take(_step)),
          lastMove: last?.index,
          winningLine: end ? widget.winningLine : const [],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: _step == 0 ? null : () => setState(() => _step--),
              child: const Text('Lùi một nước'),
            ),
            FilledButton(
              onPressed: end ? null : () => setState(() => _step++),
              child: const Text('Tiến một nước'),
            ),
          ],
        ),
      ],
    );
  }
}
