import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/neuro_theme.dart';
import '../../scores/competition_api.dart';
import '../caro/caro_grid.dart';
import '../caro/caro_replay.dart';
import '../caro/caro_screen.dart';
import '../caro/caro_zoom.dart';
import '../game_widgets.dart';
import '../sliding/sliding_screen.dart';
import 'ranked_round.dart';

class GameModeScreen extends StatelessWidget {
  const GameModeScreen({
    required this.game,
    required this.api,
    required this.authorize,
    this.onRankedReturn,
    this.caroDuel,
    super.key,
  });

  final ScoreGame game;
  final CompetitionApi api;
  final AuthorizeCompetition authorize;
  final VoidCallback? onRankedReturn;
  final WidgetBuilder? caroDuel;

  @override
  Widget build(BuildContext context) => LocalGamePage(
    title: game.label,
    children: [
      Text('Chọn chế độ', style: Theme.of(context).textTheme.headlineMedium),
      if (caroDuel case final builder?) ...[
        FilledButton.icon(
          onPressed: () =>
              Navigator.of(context)
                  .push<void>(MaterialPageRoute(builder: builder)),
          icon: const Icon(Icons.people_outline),
          label: const Text('Đối kháng 1–1'),
        ),
        const Text('Mời người chơi khác và tranh hạng ELO Caro.'),
      ],
      FilledButton(
        onPressed: () async {
          await Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) =>
                  RankedGameScreen(game: game, api: api, authorize: authorize),
            ),
          );
          onRankedReturn?.call();
        },
        child: Text(
          game == ScoreGame.caro && caroDuel != null
              ? 'Xếp hạng đấu máy'
              : 'Xếp hạng',
        ),
      ),
      Text(
        game == ScoreGame.puzzle
            ? 'Máy chủ lưu điểm sau khi giải xong bàn.'
            : 'Máy chủ lưu kết quả. Ván thắng được đưa vào bảng xếp hạng.',
      ),
      OutlinedButton(
        onPressed: () => Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => game == ScoreGame.puzzle
                ? const SlidingScreen()
                : const CaroScreen(),
          ),
        ),
        child: const Text('Luyện tập'),
      ),
      Text(
        game == ScoreGame.puzzle
            ? 'Bạn có thể dùng gợi ý trong lúc luyện tập.'
            : 'Bạn có thể hoàn tác trong lúc luyện tập.',
      ),
    ],
  );
}

class RankedGameScreen extends StatefulWidget {
  const RankedGameScreen({
    required this.game,
    required this.api,
    required this.authorize,
    super.key,
  });

  final ScoreGame game;
  final CompetitionApi api;
  final AuthorizeCompetition authorize;

  @override
  State<RankedGameScreen> createState() => _RankedGameScreenState();
}

class _RankedGameScreenState extends State<RankedGameScreen> {
  late final RankedRound _round = RankedRound(
    game: widget.game,
    api: widget.api,
    authorize: widget.authorize,
  );

  bool get _isPuzzle => widget.game == ScoreGame.puzzle;
  String get _skill =>
      _isPuzzle ? 'Không gian và lập kế hoạch' : 'Chiến thuật và dự đoán';
  String get _moveLabel => _isPuzzle ? 'Số bước' : 'Số nước';

  @override
  void dispose() {
    _round.dispose();
    super.dispose();
  }

  List<int> get _winningLine {
    final last = _round.lastCaroMove;
    return last == null ? const [] : _round.caro!.winningLine(last);
  }

  void _zoom() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CaroZoom(
        changes: _round,
        position: () => (
          board: _round.caro!,
          lastMove: _round.lastCaroMove,
          winningLine: _winningLine,
          canPlay: _round.canMove,
          status: _status,
        ),
        onPlay: _round.move,
        actions: () {
          if (_round.hasPendingMove && !_round.sending) {
            return OutlinedButton(
              onPressed: _round.retryMove,
              child: const Text('Thử lại nước đi'),
            );
          }
          if (_round.phase == RankedPhase.saveFailed) {
            return FilledButton(
              onPressed: _round.retrySave,
              child: const Text('Lưu lại'),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }

  String get _status {
    if (_round.error case final message?) return message;
    return switch (_round.phase) {
      RankedPhase.saving => 'Đang lưu điểm…',
      RankedPhase.completed => 'Đã lưu điểm. Đóng bàn phóng to để xem kết quả.',
      _ when _round.sending =>
        _isPuzzle ? 'Đang xác nhận nước đi…' : 'Máy đang tính…',
      _ => _isPuzzle ? 'Trượt ô kề vào ô trống.' : 'Lượt của bạn (X)',
    };
  }

  List<Widget> _choose(BuildContext context) => [
    Text(
      _isPuzzle ? 'Chọn kích thước bàn' : 'Chọn độ khó',
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    Text(_skill),
    for (final level in widget.game.difficulties)
      OutlinedButton(
        onPressed: () => _round.start(level),
        child: Text(widget.game.difficultyLabel(level)),
      ),
  ];

  List<Widget> _play() => [
    Text('${widget.game.difficultyLabel(_round.difficulty!)} · $_skill'),
    Wrap(
      spacing: 24,
      runSpacing: 8,
      children: [
        if (_round.phase == RankedPhase.playing)
          LocalGameClock(elapsed: () => _round.elapsed)
        else
          LocalGameMetric(label: 'Thời gian', value: roundTime(_round.elapsed)),
        LocalGameMetric(label: _moveLabel, value: '${_round.moveCount}'),
      ],
    ),
    Semantics(liveRegion: true, child: Text(_status)),
    if (_round.hasPendingMove && !_round.sending)
      FilledButton(
        onPressed: _round.retryMove,
        child: const Text('Thử lại nước đi'),
      ),
    if (_round.phase == RankedPhase.saveFailed)
      FilledButton(onPressed: _round.retrySave, child: const Text('Lưu lại')),
    if (!_isPuzzle)
      OutlinedButton(onPressed: _zoom, child: const Text('Phóng to')),
    if (_isPuzzle)
      SlidingGrid(
        board: _round.puzzle!,
        hint: null,
        onSlide: _round.canMove ? _round.move : null,
      )
    else
      CaroGrid(
        board: _round.caro!,
        lastMove: _round.lastCaroMove,
        winningLine: _winningLine,
        onTap: _round.canMove ? _round.move : null,
      ),
  ];

  List<Widget> _result(RankedResult result) => [
    const Text(
      'Đã lưu điểm',
      style: TextStyle(color: NeuroTheme.success, fontWeight: FontWeight.w600),
    ),
    LocalGameResult(
      title: switch (result.outcome) {
        RoundOutcome.solved => 'Hoàn thành Xếp hình!',
        RoundOutcome.win => 'Bạn thắng!',
        RoundOutcome.draw => 'Ván hòa',
        RoundOutcome.loss => 'Máy thắng',
      },
      skill: _skill,
      success:
          result.outcome == RoundOutcome.solved ||
          result.outcome == RoundOutcome.win,
      metrics: [
        LocalGameMetric(
          label: 'Điểm',
          value: NumberFormat.decimalPattern('vi').format(result.score),
        ),
        LocalGameMetric(
          label: 'Thời gian',
          value: roundTime(Duration(seconds: result.durationSec)),
        ),
        LocalGameMetric(label: _moveLabel, value: '${result.moveCount}'),
      ],
    ),
    if (!_isPuzzle)
      OutlinedButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CaroReplay(
              moves: _round.caroMoves,
              winningLine: _winningLine,
              summary: '${result.difficulty.label} · ${result.outcome.label}',
            ),
          ),
        ),
        child: const Text('Xem lại ván'),
      ),
    FilledButton(
      onPressed: () => _round.start(result.difficulty),
      child: const Text('Chơi ván mới'),
    ),
    OutlinedButton(
      onPressed: _round.chooseAgain,
      child: const Text('Đổi mức chơi'),
    ),
    TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('Về trang chủ'),
    ),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _round,
    builder: (context, _) => LocalGamePage(
      title: '${widget.game.label} xếp hạng',
      children: switch (_round.phase) {
        RankedPhase.choosing => _choose(context),
        RankedPhase.loading => [
          const Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Đang mở ván xếp hạng',
            ),
          ),
        ],
        RankedPhase.loadFailed || RankedPhase.expired => [
          Text(_round.error!),
          if (_round.phase == RankedPhase.loadFailed)
            FilledButton(
              onPressed: () => _round.start(_round.difficulty!),
              child: const Text('Thử lại'),
            ),
          OutlinedButton(
            onPressed: _round.chooseAgain,
            child: const Text('Chọn ván mới'),
          ),
        ],
        RankedPhase.completed => _result(_round.result!),
        _ => _play(),
      },
    ),
  );
}
