import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'auth/auth_controller.dart';
import 'chat/chat_api.dart';
import 'chat/chat_controller.dart';
import 'chat/chat_inbox_screen.dart';
import 'core/daily_progress.dart';
import 'core/daily_progress_widgets.dart';
import 'core/neuro_theme.dart';
import 'core/practice_progress.dart';
import 'core/practice_widgets.dart';
import 'core/rewards_api.dart';
import 'core/rewards_panel.dart';
import 'games/caro/duel/caro_duel_lobby.dart';
import 'games/ranked/ranked_screen.dart';
import 'games/rubik/cube_entry_screen.dart';
import 'games/rubik/cube_ranked_api.dart';
import 'games/rubik/cube_ranked_screen.dart';
import 'games/rubik/cube_solve_api.dart';
import 'matches/match_api.dart';
import 'matches/match_controller.dart';
import 'matches/sudoku_challenge_entry.dart';
import 'scores/competition_api.dart';
import 'scores/leaderboard_pane.dart';
import 'scores/profile_pane.dart';
import 'sudoku/sudoku_api.dart';
import 'sudoku/sudoku_puzzle.dart';
import 'sudoku/sudoku_screen.dart';

class GameHome extends StatefulWidget {
  const GameHome({
    required this.sudokuApi,
    required this.competitionApi,
    required this.health,
    super.key,
  });

  final SudokuApi sudokuApi;
  final CompetitionApi competitionApi;
  final Widget health;

  @override
  State<GameHome> createState() => _GameHomeState();
}

class _GameHomeState extends State<GameHome> {
  late final AppLifecycleListener _lifecycle;
  late final PracticeStore _store;
  MatchController? _matches;
  ChatController? _chat;
  RewardsController? _rewards;
  DailyProgressController? _dailyProgress;
  late Future<void> _load;
  Future<void> _writes = Future<void>.value();
  PracticeProgress? _progress;
  bool _loadFailed = false;
  bool _saveFailed = false;
  bool _openingSudoku = false;
  int _destination = 0;
  final _visited = <int>{0};

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthController>();
    if (widget.competitionApi case final DailyProgressApi api) {
      final progress = _dailyProgress = DailyProgressController(
        () => auth.requestWithSession(api.dailyProgress),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(progress.refresh());
      });
    }
    if (widget.sudokuApi case final RewardsApi api) {
      final rewards = _rewards = RewardsController(
        api,
        auth.requestWithSession,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(rewards.refresh());
      });
    }
    if (context.read<MatchApi?>() case final api?) {
      final matches = _matches = MatchController(api, auth);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(matches.connect());
      });
    }
    if (context.read<ChatApi?>() case final api?) {
      final chat = _chat = ChatController(api, auth);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(chat.connect());
      });
    }
    _store = PracticeStore(auth.user!.id);
    _load = _loadPractice();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _matches?.setForeground(true);
        _chat?.setForeground(true);
        unawaited(auth.reloadProfile());
        _refreshDailyProgress();
        if (_rewards case final rewards?) unawaited(rewards.refresh());
        setState(() {});
      },
      onHide: () => _chat?.setForeground(false),
      onPause: () {
        _matches?.setForeground(false);
        _chat?.setForeground(false);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _matches?.dispose();
    _chat?.dispose();
    _rewards?.dispose();
    _dailyProgress?.dispose();
    super.dispose();
  }

  Future<void> _loadPractice() async {
    try {
      final progress = await _store.load();
      if (mounted) setState(() => _progress = progress);
    } on Exception {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  void _savePractice(PracticeProgress progress) {
    _writes = _writes.then((_) async {
      try {
        await _store.save(progress);
        if (mounted && _saveFailed) setState(() => _saveFailed = false);
      } on Exception {
        if (mounted) setState(() => _saveFailed = true);
      }
    });
  }

  PracticeProgress? _record(SudokuResult result, DateTime now) {
    final previous = _progress;
    if (!mounted || previous == null) return null;
    final progress = previous.record(result.sessionId, now);
    if (identical(previous, progress)) return progress;
    setState(() => _progress = progress);
    _savePractice(progress);
    return progress;
  }

  Future<void> _play({SudokuDifficulty? difficulty}) async {
    final auth = context.read<AuthController>();
    if (_openingSudoku || auth.busy) return;
    final navigator = Navigator.of(context);
    _openingSudoku = true;
    try {
      await _load;
      if (!mounted || auth.busy) return;
      await navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => SudokuScreen(
            api: widget.sudokuApi,
            authorize: auth.requestWithSession,
            rewards: _rewards,
            initialDifficulty: difficulty,
            recordPractice: _record,
            challengeEntry: switch (_matches) {
              final matches? => SudokuChallengeEntry(controller: matches),
              null => null,
            },
          ),
        ),
      );
    } finally {
      _openingSudoku = false;
      _refreshDailyProgress();
      if (mounted && _rewards != null) unawaited(_rewards!.refresh());
    }
  }

  void _navigate(int index) {
    if (index == _destination) return;
    setState(() {
      _destination = index;
      _visited.add(index);
    });
  }

  void _refreshDailyProgress() {
    if (_dailyProgress case final progress? when mounted) {
      unawaited(progress.refresh());
    }
  }

  Future<void> _openGame(ScoreGame game, {bool ranked = false}) async {
    final auth = context.read<AuthController>();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ranked
            ? RankedGameScreen(
                game: game,
                api: widget.competitionApi,
                authorize: auth.requestWithSession,
              )
            : GameModeScreen(
                game: game,
                api: widget.competitionApi,
                authorize: auth.requestWithSession,
                onRankedReturn: _refreshDailyProgress,
                caroDuel: game == ScoreGame.caro ? _buildCaroDuel : null,
              ),
      ),
    );
    _refreshDailyProgress();
  }

  Widget _buildCaroDuel(BuildContext context) => CaroDuelLobby(
    onOpenLeaderboard: () => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CaroEloLeaderboardScreen(api: widget.competitionApi),
      ),
    ),
  );

  Future<void> _openDailyMissions(DailyProgressController controller) async {
    final action = await showDailyMissions(context, controller);
    if (!mounted) return;
    switch (action) {
      case DailyMissionAction.sudoku:
        await _play();
      case DailyMissionAction.ranked:
        await _chooseRankedMission();
      case null:
        break;
    }
  }

  Future<void> _chooseRankedMission() async {
    final game = await showModalBottomSheet<ScoreGame>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final game in [ScoreGame.puzzle, ScoreGame.caro])
              ListTile(
                title: Text('${game.label} · Xếp hạng'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, game),
              ),
          ],
        ),
      ),
    );
    if (mounted && game != null) await _openGame(game, ranked: true);
  }

  void _openCube(CubeSolveApi api) {
    final auth = context.read<AuthController>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CubeEntryScreen(
          ranked: switch (api) {
            final CubeRankedApi ranked => CubeRankedScreen(
              api: ranked,
              auth: auth,
            ),
            _ => null,
          },
          solve: (cube) =>
              auth.requestWithSession((token) => api.solveCube(token, cube)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final cubeApi = context.watch<CubeSolveApi?>();
    final today = DateTime.now();
    final progress = _progress;
    final daily = _dailyProgress == null
        ? _DailyChallenge(
            completed: progress?.practicedOn(today) ?? false,
            onPlay: auth.busy
                ? null
                : () => _play(difficulty: SudokuDifficulty.medium),
          )
        : null;
    final practice = _practice(today, progress);
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (_dailyProgress case final controller? when _destination == 0)
            IconButton(
              tooltip: 'Nhiệm vụ hôm nay',
              onPressed: () => _openDailyMissions(controller),
              style: IconButton.styleFrom(
                minimumSize: const Size.square(NeuroTheme.touch),
                foregroundColor: NeuroTheme.primary,
              ),
              icon: const Icon(Icons.assignment_outlined),
            ),
          if (_destination == 0 && _chat != null)
            ListenableBuilder(
              listenable: _chat!,
              builder: (context, _) {
                final chat = _chat!;
                return IconButton(
                  tooltip: chat.unread == 0
                      ? 'Tin nhắn'
                      : 'Tin nhắn, ${chat.unread} tin chưa đọc',
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => ChatInboxScreen(controller: chat),
                    ),
                  ),
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.chat_bubble_outline_rounded),
                      if (chat.unread > 0)
                        Positioned(
                          top: -8,
                          right: -9,
                          child: ExcludeSemantics(
                            child: ChatUnreadBadge(chat.unread),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
        title: switch (_destination) {
          1 => const Text('Bảng xếp hạng'),
          2 => const Text('Hồ sơ'),
          _ => const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.dashboard_rounded,
                color: NeuroTheme.primary,
                size: 27,
              ),
              SizedBox(width: 8),
              Flexible(child: Text('Neuro Play')),
            ],
          ),
        },
      ),
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _destination,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final gutter = constraints.maxWidth >= 600
                    ? 24.0
                    : NeuroTheme.gutter;
                return SingleChildScrollView(
                  primary: false,
                  padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 32),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _GameLibrary(
                            onSudoku: auth.busy ? null : _play,
                            matches: _matches,
                            onCube: cubeApi == null
                                ? null
                                : () => _openCube(cubeApi),
                            onPuzzle: () => _openGame(ScoreGame.puzzle),
                            onCaro: () => _openGame(ScoreGame.caro),
                          ),
                          if (_rewards case final rewards?) ...[
                            const SizedBox(height: 12),
                            RewardsPanel(controller: rewards),
                          ],
                          if (daily != null) ...[
                            const SizedBox(height: 16),
                            daily,
                          ],
                          const SizedBox(height: 16),
                          practice,
                          if (auth.message case final message?) ...[
                            const SizedBox(height: 12),
                            Semantics(liveRegion: true, child: Text(message)),
                          ],
                          if (auth.profileRetry)
                            TextButton(
                              onPressed: auth.busy ? null : auth.reloadProfile,
                              child: const Text('Tải lại hồ sơ'),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            if (_visited.contains(1))
              LeaderboardPane(
                api: widget.competitionApi,
                active: _destination == 1,
              )
            else
              const SizedBox.shrink(),
            if (_visited.contains(2))
              ProfilePane(
                api: widget.competitionApi,
                health: widget.health,
                active: _destination == 2,
                badges: switch (_dailyProgress) {
                  final controller? => DailyProgressSection(
                    controller: controller,
                    title: 'Huy hiệu',
                    builder: (snapshot) => PracticeBadges(progress: snapshot),
                  ),
                  null => null,
                },
              )
            else
              const SizedBox.shrink(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _destination,
        onDestinationSelected: _navigate,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            label: 'Trang chủ',
          ),
          NavigationDestination(
            icon: Icon(Icons.leaderboard_outlined),
            label: 'Xếp hạng',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_circle_outlined),
            label: 'Hồ sơ',
          ),
        ],
      ),
    );
  }

  Widget _practice(DateTime today, PracticeProgress? progress) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Tiến độ Sudoku trên thiết bị'),
        const SizedBox(height: 4),
        if (progress != null) ...[
          Text(
            progress.streak(today) == 0
                ? 'Bắt đầu chuỗi luyện tập'
                : 'Chuỗi luyện Sudoku · ${progress.streak(today)} ngày',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          PracticeWeek(progress: progress, today: today),
          const SizedBox(height: 16),
          PracticeMeter(
            label: 'Cấp ${progress.level}',
            valueLabel:
                '${progress.levelXp} / ${PracticeProgress.xpPerLevel} XP',
            value: progress.levelXp / PracticeProgress.xpPerLevel,
          ),
          if (_saveFailed) ...[
            const SizedBox(height: 8),
            const Text('Chưa thể lưu tiến độ trên thiết bị.'),
            TextButton(
              onPressed: () => _savePractice(progress),
              child: const Text('Lưu lại tiến độ'),
            ),
          ],
        ] else if (_loadFailed) ...[
          const Text('Chưa đọc được tiến độ trên thiết bị.'),
          TextButton(
            onPressed: () => setState(() {
              _loadFailed = false;
              _load = _loadPractice();
            }),
            child: const Text('Tải lại tiến độ'),
          ),
        ] else
          const LinearProgressIndicator(semanticsLabel: 'Đang tải tiến độ'),
      ],
    ),
  );
}

class _DailyChallenge extends StatelessWidget {
  const _DailyChallenge({required this.completed, required this.onPlay});

  final bool completed;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    const foreground = NeuroTheme.onPrimary;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: NeuroTheme.primary,
        borderRadius: BorderRadius.circular(NeuroTheme.sheetRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              completed ? 'Thử thách hôm nay · Đã xong' : 'Thử thách hôm nay',
              style: type.labelLarge?.copyWith(color: foreground),
            ),
          ),
          LayoutBuilder(
            builder: (context, bounds) => Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sudoku',
                        style: type.displaySmall?.copyWith(color: foreground),
                      ),
                      Text(
                        'Mức vừa · Suy luận logic',
                        style: type.bodyMedium?.copyWith(color: foreground),
                      ),
                    ],
                  ),
                ),
                if (bounds.maxWidth >= 248 &&
                    MediaQuery.textScalerOf(context).scale(16) < 22)
                  ExcludeSemantics(
                    child: _DailyArt(
                      size: (bounds.maxWidth * .34).clamp(88.0, 132.0),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onPlay,
            style: OutlinedButton.styleFrom(
              backgroundColor: foreground,
              foregroundColor: NeuroTheme.onPrimaryContainer,
              minimumSize: const Size(NeuroTheme.touch, NeuroTheme.touch),
              side: const BorderSide(color: foreground),
            ),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: Text(
              completed ? 'Chơi lại' : 'Chơi ngay',
              semanticsLabel: completed
                  ? 'Chơi lại thử thách Sudoku hôm nay'
                  : 'Chơi thử thách Sudoku hôm nay',
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyArt extends StatelessWidget {
  const _DailyArt({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    const digits = ['2', '', '9', '', '', '4', '', '6', '3'];
    final tile = size * .23;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: -.22,
            child: SizedBox(
              width: tile * 3 + 8,
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (var index = 0; index < digits.length; index++)
                    Container(
                      width: tile,
                      height: tile,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: index == 0 || index == 8
                            ? NeuroTheme.primaryContainer
                            : NeuroTheme.primaryPressed,
                        border: Border.all(color: NeuroTheme.primaryContainer),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        digits[index],
                        style: TextStyle(
                          color: index == 0 || index == 8
                              ? NeuroTheme.onPrimaryContainer
                              : NeuroTheme.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Positioned(
            right: size * .10,
            top: size * .12,
            child: Transform.rotate(
              angle: .18,
              child: Container(
                width: size * .36,
                height: size * .36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: NeuroTheme.sudokuFill,
                  borderRadius: BorderRadius.circular(8),
                  border: const Border(
                    bottom: BorderSide(color: NeuroTheme.sudoku, width: 4),
                  ),
                ),
                child: Text(
                  '7',
                  style: TextStyle(
                    fontSize: size * .19,
                    fontWeight: FontWeight.w700,
                    color: NeuroTheme.sudoku,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GameLibrary extends StatelessWidget {
  const _GameLibrary({
    required this.onSudoku,
    required this.matches,
    required this.onCube,
    required this.onPuzzle,
    required this.onCaro,
  });

  final VoidCallback? onSudoku;
  final MatchController? matches;
  final VoidCallback? onCube;
  final VoidCallback onPuzzle;
  final VoidCallback onCaro;

  @override
  Widget build(BuildContext context) {
    Widget sudoku([String? notice]) => _GameTile(
      asset: 'sudoku',
      title: 'Sudoku',
      skill: 'Suy luận logic',
      notice: notice,
      accent: NeuroTheme.sudoku,
      background: NeuroTheme.sudokuFill,
      onTap: onSudoku,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text('Chọn trò chơi', style: Theme.of(context).textTheme.headlineSmall),
        _GameTileRow(
          left: switch (matches) {
            final controller? => ListenableBuilder(
              listenable: controller,
              builder: (_, _) =>
                  sudoku(SudokuChallengeEntry.notice(controller)),
            ),
            null => sudoku(),
          },
          right: _GameTile(
            asset: 'rubik',
            title: 'Rubik 3×3',
            skill: 'Suy luận logic',
            accent: NeuroTheme.cube,
            background: NeuroTheme.cubeFill,
            onTap: onCube,
          ),
        ),
        _GameTileRow(
          left: _GameTile(
            asset: 'puzzle',
            title: 'Xếp hình',
            skill: 'Tư duy không gian',
            accent: NeuroTheme.sliding,
            background: NeuroTheme.slidingFill,
            onTap: onPuzzle,
          ),
          right: _GameTile(
            asset: 'caro',
            title: 'Cờ Caro',
            skill: 'Chiến thuật',
            accent: NeuroTheme.caro,
            background: NeuroTheme.caroFill,
            onTap: onCaro,
          ),
        ),
      ],
    );
  }
}

class _GameTileRow extends StatelessWidget {
  const _GameTileRow({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        Expanded(child: right),
      ],
    ),
  );
}

class _GameTile extends StatelessWidget {
  const _GameTile({
    required this.asset,
    required this.title,
    required this.skill,
    required this.accent,
    required this.background,
    required this.onTap,
    this.notice,
  });

  final String asset;
  final String title;
  final String skill;
  final String? notice;
  final Color accent;
  final Color background;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
        side: BorderSide(color: accent.withValues(alpha: .24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset(
                'assets/home/$asset.png',
                height: 86,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
              Row(
                children: [
                  Expanded(child: Text(title, style: type.titleMedium)),
                  Icon(Icons.chevron_right, color: accent, size: 18),
                ],
              ),
              Text(
                skill,
                style: type.bodySmall?.copyWith(color: NeuroTheme.muted),
              ),
              if (notice case final message?)
                Text(
                  message,
                  style: type.labelMedium?.copyWith(color: NeuroTheme.primary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
