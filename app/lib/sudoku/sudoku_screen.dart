import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import '../badges/badge_controller.dart';
import '../core/daily_progress.dart';
import '../core/neuro_theme.dart';
import '../core/practice_progress.dart';
import '../core/rewards_api.dart';
import '../core/rewards_panel.dart';
import 'scan/sudoku_scan_screen.dart';
import 'sudoku_api.dart';
import 'sudoku_board.dart';
import 'sudoku_coach.dart';
import 'sudoku_game.dart';
import 'sudoku_grid.dart';
import 'sudoku_keypad.dart';
import 'sudoku_puzzle.dart';
import 'sudoku_result.dart';

class SudokuScreen extends StatefulWidget {
  const SudokuScreen({
    required this.api,
    required this.authorize,
    this.initialDifficulty,
    this.recordPractice,
    this.challengeEntry,
    this.dailyProgress,
    this.rewards,
    this.badges,
    super.key,
  });

  final SudokuApi api;
  final SudokuAuthorize authorize;
  final SudokuDifficulty? initialDifficulty;
  final PracticeProgress? Function(SudokuResult, DateTime)? recordPractice;
  final Widget? challengeEntry;
  final DailyProgressController? dailyProgress;
  final RewardsController? rewards;
  final BadgeController? badges;

  @override
  State<SudokuScreen> createState() => _SudokuScreenState();
}

class _SudokuScreenState extends State<SudokuScreen> {
  late final SudokuGame _game;
  late final ScrollController _scroll;
  final _coachCard = GlobalKey();
  bool _confirmingExit = false;
  SudokuHint? _coachHint;
  CoachExplanation? _coachExplanation;
  CancelToken? _coachRequest;
  SudokuHint? _coachRetry;
  String? _coachError;
  bool get _coachLocksBoard => _coachRequest != null || _coachRetry != null;
  bool _revealed = false;
  SudokuResult? _handledResult;
  PracticeProgress? _practice;
  DateTime? _completedAt;
  Future<SudokuRecommendation?>? _recommendation;
  CancelToken? _recommendationRequest;

  @override
  void initState() {
    super.initState();
    _scroll = ScrollController();
    _game = SudokuGame(api: widget.api, authorize: widget.authorize)
      ..addListener(_captureResult);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.rewards case final rewards? when mounted) {
        unawaited(rewards.refresh());
      }
    });
    if (widget.initialDifficulty case final difficulty?) {
      unawaited(_game.start(difficulty));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _game.phase == SudokuPhase.choosing) {
          setState(_refreshRecommendation);
        }
      });
    }
  }

  void _refreshRecommendation() {
    final api = widget.api;
    if (api is SudokuRecommendationApi) {
      _recommendationRequest?.cancel();
      final cancel = CancelToken();
      _recommendationRequest = cancel;
      _recommendation = _fetchRecommendation(
        api as SudokuRecommendationApi,
        cancel,
      );
    }
  }

  Future<SudokuRecommendation?> _fetchRecommendation(
    SudokuRecommendationApi api,
    CancelToken cancel,
  ) async {
    final deadline = Timer(const Duration(seconds: 2), cancel.cancel);
    try {
      return await widget.authorize(
        (token) => api.sudokuRecommendation(token, cancel),
      );
    } on Exception {
      return null;
    } finally {
      deadline.cancel();
    }
  }

  void _captureResult() {
    if (_coachHint case final hint?
        when hint.boardRevision != _game.boardRevision) {
      _clearHint();
    }
    final result = _game.result;
    if (result == null || identical(result, _handledResult)) return;
    _handledResult = result;
    final now = DateTime.now();
    _completedAt = now;
    _practice = widget.recordPractice?.call(result, now);
    if (widget.dailyProgress case final progress?) {
      unawaited(progress.refresh());
    }
    if (widget.badges case final badges?) unawaited(badges.refresh());
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _coachRequest?.cancel();
    _recommendationRequest?.cancel();
    _game.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    if (_confirmingExit || _coachRequest != null) return;
    if (_game.requiresExitConfirmation || _coachRetry != null) {
      _confirmingExit = true;
      final leave = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: const Text('Rời ván Sudoku?'),
          content: Text(
            _coachRetry == null
                ? 'Tiến độ của ván này sẽ mất khi bạn rời bàn.'
                : 'Lượt gợi ý chưa hiện kết quả. Bạn có thể ở lại và thử tải lại lượt này.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Chơi tiếp'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Rời ván'),
            ),
          ],
        ),
      );
      _confirmingExit = false;
      if (leave != true) return;
    }
    if (mounted) {
      _recommendationRequest?.cancel();
      Navigator.of(context).pop();
    }
  }

  Future<void> _playDifficulty(SudokuDifficulty difficulty) {
    _recommendationRequest?.cancel();
    return _game.start(difficulty);
  }

  void _chooseAgain() {
    _clearHint();
    _refreshRecommendation();
    _game.chooseAgain();
  }

  void _clearHint() {
    if (_coachHint == null && _coachError == null) return;
    setState(() {
      _coachHint = null;
      _coachExplanation = null;
      _coachError = null;
      _revealed = false;
    });
  }

  void _select(int index) {
    if (!_coachLocksBoard) _game.select(index);
  }

  Future<void> _hint(SudokuBoard board) async {
    if (_coachRequest != null) return;
    if (_coachHint?.boardRevision == _game.boardRevision) {
      _scrollToHint();
      return;
    }
    final hint = _coachRetry ?? findSudokuHint(board, _game.boardRevision);
    if (hint == null) return;
    if (hint.technique == SudokuHintTechnique.review) {
      setState(
        () => _coachError = 'Hãy sửa các ô đang báo lỗi trước khi xin gợi ý.',
      );
      return;
    }
    final api = widget.api;
    final session = _game.sessionId;
    if (api is! SudokuCoachApi || session == null) {
      setState(() => _coachError = 'Chưa thể kết nối dịch vụ gợi ý.');
      return;
    }
    final coachApi = api as SudokuCoachApi;
    final request = CancelToken();
    setState(() {
      _coachError = null;
      _coachRequest = request;
    });
    try {
      final opened = await widget.authorize(
        (token) => coachApi.explainSudoku(token, session, hint, request),
      );
      if (!mounted || _game.boardRevision != hint.boardRevision) return;
      widget.rewards?.updateBalance(opened.balance);
      final confirmed = confirmedSudokuHint(
        opened.step,
        board,
        hint.boardRevision,
      );
      _game.select(confirmed.targetCell);
      setState(() {
        _coachHint = confirmed;
        _coachRetry = null;
        _coachExplanation = opened.explanation;
        _revealed = false;
      });
      _scrollToHint();
    } on InsufficientRewardPoints catch (failure) {
      if (!mounted) return;
      final rewards = widget.rewards;
      rewards?.updateBalance(failure.balance);
      setState(() {
        _coachRetry = null;
        _coachError = 'Bạn chưa đủ điểm để mở gợi ý.';
      });
      if (rewards != null) {
        unawaited(showRewardsSheet(context, rewards));
      }
    } on Exception catch (failure) {
      final status = failure is AuthRequestException
          ? failure.statusCode
          : null;
      if (mounted) {
        setState(() {
          _coachRetry =
              status == null ||
                  status >= 500 ||
                  (status == 429 && _coachRetry != null)
              ? hint
              : null;
          _coachError = authErrorMessage(failure);
        });
      }
    } finally {
      if (mounted) setState(() => _coachRequest = null);
    }
  }

  void _scrollToHint() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final card = _coachCard.currentContext;
      if (mounted && card != null) {
        unawaited(
          Scrollable.ensureVisible(
            card,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
      }
    });
  }

  void _zoom() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ExpandedSudoku(
        game: _game,
        select: _select,
        enter: _enter,
        erase: _erase,
      ),
    );
  }

  void _enter(int digit) {
    if (_coachLocksBoard) return;
    unawaited(_game.enter(digit));
  }

  void _erase() {
    if (_coachLocksBoard) return;
    unawaited(_game.erase());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _game,
    builder: (_, _) => PopScope<void>(
      canPop: !_coachLocksBoard && !_game.requiresExitConfirmation,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _leave),
          title: Text(
            _game.phase == SudokuPhase.completed ? 'Kết quả' : 'Sudoku',
          ),
        ),
        body: SafeArea(child: _content()),
      ),
    ),
  );

  Widget _content() => switch (_game.phase) {
    SudokuPhase.choosing => _difficultyPicker(),
    SudokuPhase.loading => const Center(
      child: CircularProgressIndicator(semanticsLabel: 'Đang tải đề'),
    ),
    SudokuPhase.loadFailed => _loadFailed(),
    SudokuPhase.completed => _panel(
      maxWidth: 960,
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([widget.dailyProgress, widget.badges]),
          builder: (_, _) => _resultView(),
        ),
      ],
    ),
    _ => _play(_game.board!),
  };

  Widget _resultView() => SudokuResultView(
    result: _game.result!,
    progress: _practice,
    missionXp: widget.dailyProgress?.progress?.missionXp ?? 0,
    badgeXp: widget.badges?.badgeXp ?? 0,
    completedAt: _completedAt!,
    onHome: _leave,
    onReplay: _chooseAgain,
  );

  Widget _panel({required List<Widget> children, double maxWidth = 440}) =>
      SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      );

  Widget _difficultyPicker() => _panel(
    children: [
      const Icon(Icons.grid_3x3, color: NeuroTheme.sudoku, size: 48),
      const SizedBox(height: 12),
      Text('Chọn độ khó', style: Theme.of(context).textTheme.headlineMedium),
      const Text('Suy luận logic · Tìm số bằng cách loại trừ'),
      const SizedBox(height: 16),
      if (_recommendation case final request?)
        FutureBuilder<SudokuRecommendation?>(
          future: request,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Đang xem lịch sử Sudoku…'),
              );
            }
            final suggested = snapshot.data;
            if (suggested == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _RecommendationCard(
                recommendation: suggested,
                onPlay: () => _playDifficulty(suggested.difficulty),
              ),
            );
          },
        ),
      for (final difficulty in SudokuDifficulty.values) ...[
        OutlinedButton(
          onPressed: () => _playDifficulty(difficulty),
          child: Text(difficulty.label),
        ),
        const SizedBox(height: 8),
      ],
      if (widget.challengeEntry case final entry?) ...[
        const SizedBox(height: 16),
        entry,
      ],
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(builder: (_) => const SudokuScanScreen()),
          ),
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('Quét đề Sudoku'),
        ),
      ],
    ],
  );

  Widget _loadFailed() => _panel(
    children: [
      Text(_game.error!, textAlign: TextAlign.center),
      const SizedBox(height: 16),
      FilledButton(onPressed: _game.retryLoad, child: const Text('Thử lại')),
      TextButton(onPressed: _chooseAgain, child: const Text('Đổi độ khó')),
    ],
  );

  Widget _play(SudokuBoard board) {
    final playing = _game.phase == SudokuPhase.playing;
    final hintPending = _coachRequest != null;
    final canEdit = !_coachLocksBoard && _game.canInteract && board.canEdit;
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final type = Theme.of(context).textTheme;
    final selected = board.selected;
    final grid = SudokuGrid(
      board: board,
      onSelect: !_coachLocksBoard && _game.canInteract ? _select : null,
      hint: _coachHint?.targetCell,
      evidence: _coachHint?.evidenceCells ?? const {},
      lastCorrect: _lastCorrect(_game, board),
    );
    final control = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (playing) ...[
          _SelectedCell(board: board, selected: selected),
          const SizedBox(height: 8),
          SudokuKeypad(
            digitsEnabled:
                canEdit && (!board.noteMode || board.valueAt(selected!) == 0),
            eraseEnabled: canEdit,
            onDigit: _enter,
            onErase: _erase,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                style: board.noteMode
                    ? OutlinedButton.styleFrom(
                        backgroundColor: NeuroTheme.primaryContainer,
                        foregroundColor: NeuroTheme.onPrimaryContainer,
                        side: const BorderSide(color: NeuroTheme.primary),
                      )
                    : null,
                onPressed: !_coachLocksBoard && _game.canInteract
                    ? () => _game.toggleNotes(!board.noteMode)
                    : null,
                child: Semantics(
                  toggled: board.noteMode,
                  child: const Text('Ghi chú'),
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.lightbulb_outline),
                onPressed: !hintPending && _game.canInteract
                    ? () => _hint(board)
                    : null,
                label: Text(
                  hintPending
                      ? 'Đang mở gợi ý…'
                      : _coachRetry != null
                      ? 'Thử lại gợi ý'
                      : _coachHint != null
                      ? 'Xem lại gợi ý'
                      : 'Gợi ý · 5 điểm',
                ),
              ),
              OutlinedButton(
                onPressed: _coachLocksBoard ? null : _zoom,
                child: const Text('Phóng to'),
              ),
            ],
          ),
          if (_coachError case final error?) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: const TextStyle(color: NeuroTheme.error),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
        if (_coachHint == null && _game.error == null)
          Semantics(
            liveRegion: true,
            child: Text(
              _game.sendingMove
                  ? 'Đang xác nhận nước đi…'
                  : !playing
                  ? 'Đang lưu điểm…'
                  : selected != null && board.isWrong(selected)
                  ? 'Ô này chưa đúng. Bạn có thể thử lại.'
                  : 'Điểm sẽ được lưu khi bạn giải xong.',
              style: type.bodyMedium?.copyWith(
                color: selected != null && board.isWrong(selected)
                    ? NeuroTheme.error
                    : NeuroTheme.muted,
              ),
            ),
          ),
        if (_game.error case final message?) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: const TextStyle(color: NeuroTheme.error),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: playing ? _game.retryMove : _game.retrySubmit,
              child: Text(playing ? 'Thử lại' : 'Nộp lại'),
            ),
          ),
        ],
      ],
    );
    return _panel(
      maxWidth: wide ? 960 : 456,
      children: [
        Text(
          'Mức ${_game.difficulty!.label.toLowerCase()} · Suy luận logic',
          style: type.bodyMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 20,
          runSpacing: 4,
          children: [
            _ElapsedDisplay(game: _game),
            SudokuMetric(label: 'Số lỗi', value: '${_game.mistakes}'),
            SudokuMetric(
              label: 'Ô còn trống',
              value:
                  '${Iterable<int>.generate(81).where((i) => board.valueAt(i) == 0).length}',
            ),
            if (widget.rewards case final rewards?)
              ListenableBuilder(
                listenable: rewards,
                builder: (context, _) => SudokuMetric(
                  label: 'Điểm thưởng',
                  value: rewards.balance?.toString() ?? '—',
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 24,
            children: [
              SizedBox(width: 456, child: grid),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 336),
                  child: control,
                ),
              ),
            ],
          )
        else ...[
          grid,
          const SizedBox(height: 12),
        ],
        if (_coachHint case final hint?) ...[
          const SizedBox(height: 8),
          _CoachCard(
            key: _coachCard,
            hint: hint,
            explanation: _coachExplanation,
            revealed: _revealed,
            onReveal: () => setState(() => _revealed = true),
          ),
          const SizedBox(height: 12),
        ],
        if (!wide) control,
      ],
    );
  }
}

String _position(int index) => 'Hàng ${index ~/ 9 + 1}, cột ${index % 9 + 1}';

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.recommendation,
    required this.onPlay,
  });

  final SudokuRecommendation recommendation;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final previousDifficulty = switch ((
      recommendation.reason,
      recommendation.difficulty,
    )) {
      (SudokuRecommendationReason.raise, SudokuDifficulty.medium) =>
        SudokuDifficulty.easy,
      (SudokuRecommendationReason.raise, SudokuDifficulty.hard) =>
        SudokuDifficulty.medium,
      (SudokuRecommendationReason.lower, SudokuDifficulty.easy) =>
        SudokuDifficulty.medium,
      (SudokuRecommendationReason.lower, SudokuDifficulty.medium) =>
        SudokuDifficulty.hard,
      (SudokuRecommendationReason.newPlayer, _) => null,
      (_, final difficulty) => difficulty,
    };
    final reason = switch (recommendation.reason) {
      SudokuRecommendationReason.newPlayer =>
        'Bắt đầu ở mức Dễ để làm quen với bàn.',
      SudokuRecommendationReason.learning =>
        'Giữ mức hiện tại trong khi thu thập thêm kết quả.',
      SudokuRecommendationReason.raise =>
        'Bạn giải nhanh và ít lỗi trong các ván gần đây.',
      SudokuRecommendationReason.lower =>
        'Thử mức nhẹ hơn để luyện cách loại trừ.',
      SudokuRecommendationReason.steady =>
        'Giữ mức này dựa trên ${recommendation.sampleCount} ván gần đây.',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroTheme.sudokuFill,
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Mức đề xuất: ${recommendation.difficulty.label}',
                style: type.titleMedium,
              ),
            ),
            if (previousDifficulty != null)
              Text(
                'Mức vừa chơi: ${previousDifficulty.label}',
                style: type.labelLarge,
              ),
            Text(reason, style: type.bodyMedium),
            FilledButton(
              onPressed: onPlay,
              child: const Text('Chơi mức đề xuất'),
            ),
          ],
        ),
      ),
    );
  }
}

int? _lastCorrect(SudokuGame game, SudokuBoard board) {
  final index = game.lastCorrectIndex;
  return index != null && board.valueAt(index) != 0 ? index : null;
}

class _SelectedCell extends StatelessWidget {
  const _SelectedCell({required this.board, required this.selected});

  final SudokuBoard board;
  final int? selected;

  @override
  Widget build(BuildContext context) {
    final index = selected;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Text('Ô đang chọn', style: Theme.of(context).textTheme.labelLarge),
        Text(
          index == null
              ? 'Chạm vào một ô'
              : '${_position(index)}${board.valueAt(index) == 0 ? '' : ' · ${board.valueAt(index)}'}${board.isGiven(index) ? ' · Số cho sẵn' : ''}',
        ),
      ],
    );
  }
}

class _CoachCard extends StatelessWidget {
  const _CoachCard({
    required this.hint,
    required this.explanation,
    required this.revealed,
    required this.onReveal,
    super.key,
  });

  final SudokuHint hint;
  final CoachExplanation? explanation;
  final bool revealed;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: NeuroTheme.primaryContainer,
        border: Border.all(color: NeuroTheme.onPrimaryContainer),
        borderRadius: BorderRadius.circular(NeuroTheme.controlRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          const CircleAvatar(
            radius: 11,
            foregroundColor: NeuroTheme.onPrimary,
            backgroundColor: NeuroTheme.onPrimaryContainer,
            child: Text('1'),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  hint.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  _position(hint.targetCell),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Text(
                  explanation?.text ?? hint.explanation,
                  style: const TextStyle(color: NeuroTheme.onPrimaryContainer),
                ),
                if (hint.technique == SudokuHintTechnique.candidates)
                  Text('Có thể điền ${hint.candidates.join(', ')}.'),
                if (hint.digit case final digit?)
                  if (revealed)
                    Text(
                      'Số cần điền là $digit.',
                      style: Theme.of(context).textTheme.titleMedium,
                    )
                  else
                    TextButton(
                      onPressed: onReveal,
                      child: const Text('Xem số'),
                    ),
                Text(
                  explanation?.fromAi == true ? 'Diễn giải AI' : 'Gợi ý Sudoku',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ElapsedDisplay extends StatefulWidget {
  const _ElapsedDisplay({required this.game});

  final SudokuGame game;

  @override
  State<_ElapsedDisplay> createState() => _ElapsedDisplayState();
}

class _ElapsedDisplayState extends State<_ElapsedDisplay> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.game.phase == SudokuPhase.playing) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SudokuMetric(
    label: 'Thời gian',
    value: formatSudokuTime(widget.game.elapsedSec),
  );
}

class _ExpandedSudoku extends StatefulWidget {
  const _ExpandedSudoku({
    required this.game,
    required this.select,
    required this.enter,
    required this.erase,
  });

  final SudokuGame game;
  final ValueChanged<int> select;
  final ValueChanged<int> enter;
  final VoidCallback erase;

  @override
  State<_ExpandedSudoku> createState() => _ExpandedSudokuState();
}

class _ExpandedSudokuState extends State<_ExpandedSudoku> {
  static const _cell = 50.0;
  final _horizontal = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final index = widget.game.board?.selected;
      if (mounted && index != null) _show(index);
    });
  }

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  void _show(int index) {
    if (!_horizontal.hasClients) return;
    final content = _horizontal.position;
    final column = index % 9;
    final leading = column * _cell;
    final trailing = leading + _cell;
    final target = leading < content.pixels
        ? leading
        : trailing > content.pixels + content.viewportDimension
        ? trailing - content.viewportDimension
        : content.pixels;
    if (target != content.pixels) {
      _horizontal.jumpTo(
        target.clamp(content.minScrollExtent, content.maxScrollExtent),
      );
    }
  }

  void _move(int row, int column) {
    final selected = widget.game.board?.selected;
    final target = selected == null
        ? 0
        : (selected ~/ 9 + row).clamp(0, 8) * 9 +
              (selected % 9 + column).clamp(0, 8);
    widget.select(target);
    _show(target);
  }

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: .92,
    child: ListenableBuilder(
      listenable: widget.game,
      builder: (context, _) {
        final game = widget.game;
        final board = game.board!;
        final selected = board.selected;
        final canEdit = game.canInteract && board.canEdit;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Bàn Sudoku phóng to',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                _SelectedCell(board: board, selected: selected),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final (r, c, icon, label) in [
                      (0, -1, Icons.arrow_back, 'Sang trái'),
                      (-1, 0, Icons.arrow_upward, 'Lên một hàng'),
                      (1, 0, Icons.arrow_downward, 'Xuống một hàng'),
                      (0, 1, Icons.arrow_forward, 'Sang phải'),
                    ])
                      IconButton.outlined(
                        tooltip: label,
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: game.canInteract ? () => _move(r, c) : null,
                        icon: Icon(icon),
                      ),
                  ],
                ),
                Scrollbar(
                  controller: _horizontal,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _horizontal,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SizedBox(
                      width: _cell * 9,
                      child: SudokuGrid(
                        board: board,
                        enlarged: true,
                        lastCorrect: _lastCorrect(game, board),
                        onSelect: game.canInteract ? widget.select : null,
                      ),
                    ),
                  ),
                ),
                SudokuKeypad(
                  digitsEnabled:
                      canEdit &&
                      (!board.noteMode || board.valueAt(selected!) == 0),
                  eraseEnabled: canEdit,
                  onDigit: widget.enter,
                  onErase: widget.erase,
                  enlarged: true,
                ),
                if (game.error case final message?)
                  Semantics(liveRegion: true, child: Text(message))
                else if (game.phase == SudokuPhase.completed)
                  const Text('Đã lưu kết quả. Đóng bàn phóng to để xem điểm.')
                else if (game.sendingMove)
                  const Text('Đang xác nhận nước đi…'),
              ],
            ),
          ),
        );
      },
    ),
  );
}
