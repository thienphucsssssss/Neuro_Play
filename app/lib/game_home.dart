import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'auth/auth_controller.dart';
import 'badges/badge_controller.dart';
import 'badges/badge_level_up_screen.dart';
import 'badges/badge_navigation.dart';
import 'chat/chat_api.dart';
import 'chat/chat_controller.dart';
import 'chat/chat_inbox_screen.dart';
import 'core/daily_progress.dart';
import 'core/daily_progress_widgets.dart';
import 'core/home_progress.dart';
import 'core/neuro_theme.dart';
import 'core/practice_progress.dart';
import 'core/rewards_api.dart';
import 'core/rewards_panel.dart';
import 'games/caro/duel/caro_duel_lobby.dart';
import 'games/game_widgets.dart';
import 'games/ranked/ranked_screen.dart';
import 'games/rubik/cube_entry_screen.dart';
import 'games/rubik/cube_ranked_api.dart';
import 'games/rubik/cube_ranked_screen.dart';
import 'games/rubik/cube_solve_api.dart';
import 'matches/match_api.dart';
import 'matches/match_controller.dart';
import 'matches/sudoku_challenge_entry.dart';
import 'scores/caro_leaderboard_api.dart';
import 'scores/competition_api.dart';
import 'scores/leaderboard_pane.dart';
import 'scores/profile_pane.dart';
import 'scores/score_widgets.dart';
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
  BadgeController? _badges;
  bool _badgePresentationScheduled = false;
  bool _badgePresentationOpen = false;
  late Future<void> _load;
  Future<ScoreHistoryPage>? _scoreHighlights;
  Future<LeaderboardPage>? _caroHighlight;
  Future<SudokuRecommendation>? _sudokuHighlight;
  CancelToken? _recommendationRequest;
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
    if (widget.competitionApi case final BadgeApi api) {
      final userId = auth.user!.id;
      final badges = _badges = BadgeController(
        userId: userId,
        api: api,
        authorize: <T>(request) async {
          if (auth.user?.id != userId) {
            throw StateError('Badge session changed');
          }
          return auth.requestWithSession(request);
        },
      );
      badges.addListener(_scheduleBadgePresentation);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(badges.refresh());
      });
    }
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshHighlights();
    });
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _matches?.setForeground(true);
        _chat?.setForeground(true);
        unawaited(auth.reloadProfile());
        _refreshHomeProgress();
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
    _recommendationRequest?.cancel();
    _dailyProgress?.dispose();
    _badges?.dispose();
    super.dispose();
  }

  Future<void> _loadPractice() async {
    try {
      final progress = await _store.load();
      if (mounted) {
        setState(() {
          _progress = progress;
          _loadFailed = false;
        });
      }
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

  Future<void> _reloadPractice() async {
    await _writes;
    if (mounted) await _loadPractice();
  }

  PracticeProgress? _record(SudokuResult result, DateTime now) {
    final previous = _progress;
    if (!mounted || previous == null) return null;
    final progress = previous.record(result.sessionId, _vietnamDay(now));
    if (identical(previous, progress)) return progress;
    setState(() => _progress = progress);
    _savePractice(progress);
    return progress;
  }

  Future<void> _play({SudokuDifficulty? difficulty}) async {
    final auth = context.read<AuthController>();
    if (_openingSudoku || auth.phase != AuthPhase.signedIn) return;
    final navigator = Navigator.of(context);
    _openingSudoku = true;
    try {
      await _load;
      if (!mounted || auth.phase != AuthPhase.signedIn) return;
      await navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => SudokuScreen(
            api: widget.sudokuApi,
            authorize: auth.requestWithSession,
            rewards: _rewards,
            initialDifficulty: difficulty,
            recordPractice: _record,
            dailyProgress: _dailyProgress,
            badges: _badges,
            challengeEntry: switch (_matches) {
              final matches? => SudokuChallengeEntry(controller: matches),
              null => null,
            },
          ),
        ),
      );
    } finally {
      _openingSudoku = false;
      _refreshHomeProgress();
    }
  }

  void _navigate(int index) {
    if (index == _destination) return;
    setState(() {
      _destination = index;
      _visited.add(index);
    });
    if (index == 0) {
      if (_badges case final badges?) unawaited(badges.refresh());
      _scheduleBadgePresentation();
    }
  }

  void _refreshHomeProgress() {
    if (!mounted) return;
    if (_dailyProgress case final progress?) unawaited(progress.refresh());
    if (_rewards case final rewards?) unawaited(rewards.refresh());
    if (_badges case final badges?) unawaited(badges.refresh());
    _refreshHighlights();
  }

  void _scheduleBadgePresentation() {
    if (!mounted || _badgePresentationOpen || _badgePresentationScheduled) {
      return;
    }
    _badgePresentationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _badgePresentationScheduled = false;
      if (mounted) unawaited(_presentBadge());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _presentBadge() async {
    final badges = _badges;
    if (badges == null ||
        _destination != 0 ||
        _badgePresentationOpen ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final backfill = badges.takeBackfillNotice();
    if (backfill != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bạn đã mở ${backfill.count} huy hiệu.')),
      );
      unawaited(badges.acknowledgeBackfill(backfill.eventId));
    }
    final award = badges.nextAward;
    final badge = award == null
        ? null
        : badges.snapshot?.definitionFor(award.badgeId);
    if (award == null || badge == null) return;
    _badgePresentationOpen = true;
    String? playTarget;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (routeContext) => BadgeLevelUpScreen(
            badge: badge,
            award: award,
            onClaim: () => badges.claim(award.eventId),
            onDefer: () => badges.defer(award.eventId),
            onViewBadge: () async {
              playTarget = await openBadgeDetail(
                routeContext,
                badges,
                badge,
                backLabel: 'Lên cấp huy hiệu',
              );
              if (playTarget != null && routeContext.mounted) {
                await badges.defer(award.eventId);
                if (routeContext.mounted) Navigator.of(routeContext).pop();
              }
            },
          ),
        ),
      );
    } finally {
      _badgePresentationOpen = false;
    }
    if (!mounted) return;
    if (playTarget case final target?) await _openBadgeTarget(target);
    _scheduleBadgePresentation();
  }

  Future<void> _openBadgeTarget(String target) async {
    switch (target) {
      case 'sudoku':
        await _play();
      case 'rubik':
        if (context.read<CubeSolveApi?>() case final api?) await _openCube(api);
      case 'puzzle':
        await _openGame(ScoreGame.puzzle);
      case 'caro':
        await _openGame(ScoreGame.caro);
      case 'missions':
        if (_dailyProgress case final progress?) {
          await _openDailyMissions(progress);
        }
      case 'checkIn':
        if (_rewards case final rewards?) {
          await showRewardsSheet(context, rewards);
        }
      case 'leaderboard':
        _navigate(1);
      case 'friends' || 'weeklyGoal':
        _navigate(2);
    }
    if (_badges case final badges? when mounted) await badges.refresh();
  }

  void _refreshHighlights() {
    final auth = context.read<AuthController>();
    final competition = widget.competitionApi;
    final sudoku = widget.sudokuApi;
    _recommendationRequest?.cancel();
    final request = _recommendationRequest = CancelToken();
    setState(() {
      _scoreHighlights = auth.requestWithSession(
        (token) => competition.scoreHistory(token, null, 1),
      );
      if (competition case final CaroLeaderboardApi api) {
        _caroHighlight = auth.requestWithSession(
          (token) => api.caroEloLeaderboard(token, ScoreScope.global, 1),
        );
      }
      if (sudoku case final SudokuRecommendationApi api) {
        _sudokuHighlight = auth.requestWithSession(
          (token) => api.sudokuRecommendation(token, request),
        );
      }
    });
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
                onRankedReturn: _refreshHomeProgress,
                caroDuel: game == ScoreGame.caro ? _buildCaroDuel : null,
              ),
      ),
    );
    _refreshHomeProgress();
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

  Future<void> _openCube(CubeSolveApi api) async {
    final auth = context.read<AuthController>();
    await Navigator.of(context).push(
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
    _refreshHomeProgress();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final cubeApi = context.watch<CubeSolveApi?>();
    final today = _vietnamDay(DateTime.now());
    final progress = _progress;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (_dailyProgress case final controller? when _destination == 0)
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final data = controller.progress;
                return _HomeAction(
                  title: 'Nhiệm vụ',
                  tooltip: 'Nhiệm vụ hôm nay',
                  badgeLabel: data == null
                      ? null
                      : 'Đã hoàn thành ${data.completedTaskCount} trên ${data.tasks.length} nhiệm vụ',
                  badge: data == null
                      ? null
                      : '${data.completedTaskCount}/${data.tasks.length}',
                  icon: Icons.assignment_outlined,
                  onTap: () => _openDailyMissions(controller),
                );
              },
            ),
          if (_chat case final chat? when _destination == 0)
            ListenableBuilder(
              listenable: chat,
              builder: (context, _) => _HomeAction(
                title: 'Tin nhắn',
                tooltip: 'Tin nhắn',
                icon: Icons.chat_bubble_outline_rounded,
                badgeLabel: chat.unread > 0
                    ? '${chat.unread} tin chưa đọc'
                    : null,
                badge: chat.unread == 0
                    ? null
                    : chat.unread > 99
                    ? '99+'
                    : '${chat.unread}',
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => ChatInboxScreen(controller: chat),
                  ),
                ),
              ),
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
              Flexible(
                child: Text(
                  'Neuro Play',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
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
                  padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListenableBuilder(
                            listenable: Listenable.merge([
                              _dailyProgress,
                              _rewards,
                              _badges,
                            ]),
                            builder: (context, _) {
                              final missions = _dailyProgress;
                              final daily = missions?.progress;
                              final completed =
                                  (progress?.practicedOn(today) ?? false) ||
                                  (daily != null &&
                                      DateUtils.isSameDay(
                                        DateTime.tryParse(daily.localDate),
                                        today,
                                      ) &&
                                      daily.tasks.any(
                                        (task) =>
                                            task.code == 'sudoku' &&
                                            task.completed >= task.target,
                                      ));
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: 10,
                                children: [
                                  HomeProgress(
                                    today: today,
                                    practice: progress,
                                    missionXp: daily?.missionXp,
                                    badgeXp: _badges?.badgeXp ?? 0,
                                    weekPlayedDates: {
                                      ...?daily?.weekPlayedDates,
                                      if (completed) today,
                                    },
                                    rewards: _rewards,
                                    onCheckIn: () =>
                                        unawaited(_openBadgeTarget('checkIn')),
                                  ),
                                  _DailyChallenge(
                                    completed: completed,
                                    onOpen: completed
                                        ? missions == null
                                              ? null
                                              : () =>
                                                    _openDailyMissions(missions)
                                        : () => _play(
                                            difficulty: SudokuDifficulty.medium,
                                          ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          _GameLibrary(
                            stats: _scoreHighlights,
                            recommendation: _sudokuHighlight,
                            caro: _caroHighlight,
                            onSudoku: _play,
                            matches: _matches,
                            onCube: cubeApi == null
                                ? null
                                : () => _openCube(cubeApi),
                            onPuzzle: () => _openGame(ScoreGame.puzzle),
                            onCaro: () => _openGame(ScoreGame.caro),
                          ),
                          if (_saveFailed && progress != null)
                            TextButton(
                              onPressed: () => _savePractice(progress),
                              child: const Text('Lưu lại tiến độ'),
                            ),
                          if (_loadFailed)
                            TextButton(
                              onPressed: () {
                                setState(() => _loadFailed = false);
                                _load = _loadPractice();
                              },
                              child: const Text('Tải lại tiến độ'),
                            ),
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
                key: ValueKey(auth.user?.id),
                api: widget.competitionApi,
                active: _destination == 2,
                practice: progress,
                progress: _dailyProgress,
                rewards: _rewards,
                badges: _badges,
                onBadgeTarget: _openBadgeTarget,
                reloadPractice: _reloadPractice,
                onPlay: (game) async => switch (game) {
                  ScoreGame.sudoku => _play(),
                  ScoreGame.rubik =>
                    cubeApi == null ? null : _openCube(cubeApi),
                  _ => _openGame(game),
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
}

DateTime _vietnamDay(DateTime now) {
  final day = now.toUtc().add(const Duration(hours: 7));
  return DateTime(day.year, day.month, day.day);
}

class _HomeAction extends StatelessWidget {
  const _HomeAction({
    required this.title,
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.badge,
    this.badgeLabel,
  });

  final String title;
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final String? badge;
  final String? badgeLabel;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      label: badgeLabel == null ? tooltip : '$tooltip, $badgeLabel',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 68,
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 2,
            children: [
              SizedBox(
                height: 21,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 2,
                  children: [
                    Icon(icon, color: NeuroTheme.primary, size: 18),
                    if (badge case final count?)
                      Flexible(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9),
                            color: NeuroTheme.primaryContainer,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                count,
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 17,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DailyChallenge extends StatelessWidget {
  const _DailyChallenge({required this.completed, required this.onOpen});

  final bool completed;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final foreground = completed ? NeuroTheme.success : NeuroTheme.onPrimary;
    const actionSize = Size(NeuroTheme.touch, NeuroTheme.touch);
    const actionPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 8);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: completed ? NeuroTheme.successFill : NeuroTheme.primaryPressed,
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          spacing: 9,
          children: [
            Icon(
              completed
                  ? Icons.check_circle_outline
                  : Icons.auto_awesome_outlined,
              color: completed ? foreground : const Color(0xFFFFD77A),
              size: 25,
            ),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Thử thách hôm nay',
                    style: type.titleMedium?.copyWith(color: foreground),
                  ),
                  Text(
                    completed ? 'Sudoku · Đã hoàn thành' : 'Sudoku · Mức Vừa',
                    style: type.bodyMedium?.copyWith(color: foreground),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Align(
                alignment: Alignment.centerRight,
                child: completed
                    ? OutlinedButton(
                        onPressed: onOpen,
                        style: OutlinedButton.styleFrom(
                          minimumSize: actionSize,
                          padding: actionPadding,
                          foregroundColor: NeuroTheme.success,
                          backgroundColor: Colors.transparent,
                          side: BorderSide(
                            color: foreground.withValues(alpha: .5),
                          ),
                        ),
                        child: const Text(
                          'Xem lại',
                          semanticsLabel: 'Xem lại nhiệm vụ hôm nay',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : FilledButton.tonal(
                        onPressed: onOpen,
                        style: FilledButton.styleFrom(
                          minimumSize: actionSize,
                          padding: actionPadding,
                          foregroundColor: NeuroTheme.onPrimaryContainer,
                          backgroundColor: NeuroTheme.onPrimary,
                        ),
                        child: const Text(
                          'Chơi',
                          semanticsLabel: 'Chơi thử thách Sudoku hôm nay',
                          textAlign: TextAlign.center,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameLibrary extends StatelessWidget {
  const _GameLibrary({
    required this.stats,
    required this.recommendation,
    required this.caro,
    required this.onSudoku,
    required this.matches,
    required this.onCube,
    required this.onPuzzle,
    required this.onCaro,
  });

  final Future<ScoreHistoryPage>? stats;
  final Future<SudokuRecommendation>? recommendation;
  final Future<LeaderboardPage>? caro;
  final VoidCallback? onSudoku;
  final MatchController? matches;
  final VoidCallback? onCube;
  final VoidCallback onPuzzle;
  final VoidCallback onCaro;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: stats,
    builder: (context, snapshot) {
      final rubik = snapshot.data?.stats
          .where((row) => row.game == ScoreGame.rubik)
          .firstOrNull;
      final puzzle = snapshot.data?.stats
          .where((row) => row.game == ScoreGame.puzzle)
          .firstOrNull;
      final dataUnavailable = snapshot.hasError
          ? 'Chưa tải được thành tích'
          : 'Đang tải thành tích';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            'Chọn trò chơi',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          _GameTileRow(
            left: FutureBuilder(
              future: recommendation,
              builder: (context, snapshot) {
                final suggestion = snapshot.data;
                final metric = suggestion != null
                    ? 'Mức đề xuất · ${suggestion.difficulty.label}'
                    : snapshot.connectionState == ConnectionState.waiting
                    ? 'Đang tải đề xuất'
                    : 'Chọn độ khó để chơi';
                Widget sudoku([String? notice]) => _GameTile(
                  asset: 'sudoku',
                  title: 'Sudoku',
                  skill: 'Rèn suy luận',
                  metric: metric,
                  notice: notice,
                  accent: NeuroTheme.sudoku,
                  background: NeuroTheme.sudokuFill,
                  onTap: onSudoku,
                );
                return switch (matches) {
                  final controller? => ListenableBuilder(
                    listenable: controller,
                    builder: (_, _) =>
                        sudoku(SudokuChallengeEntry.notice(controller)),
                  ),
                  null => sudoku(),
                };
              },
            ),
            right: _GameTile(
              asset: 'rubik',
              title: 'Rubik 3×3',
              skill: 'Rèn hình dung khối',
              metric: switch (rubik?.bestDurationSec) {
                final seconds? =>
                  'Tốt nhất · ${roundTime(Duration(seconds: seconds))}',
                null when rubik != null && rubik.played > 0 =>
                  'Chưa có thời gian tốt nhất',
                _ when snapshot.hasData => 'Chưa có kỷ lục',
                _ => dataUnavailable,
              },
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
              metric: switch (puzzle?.bestScore) {
                final score? => 'Cao nhất · ${scoreNumber(score)} điểm',
                _ when snapshot.hasData => 'Chưa có điểm xếp hạng',
                _ => dataUnavailable,
              },
              accent: NeuroTheme.sliding,
              background: NeuroTheme.slidingFill,
              onTap: onPuzzle,
            ),
            right: FutureBuilder(
              future: caro,
              builder: (context, snapshot) => _GameTile(
                asset: 'caro',
                title: 'Cờ Caro',
                skill: 'Đọc thế cờ',
                metric: switch (snapshot.data?.me?.score) {
                  final rating? => 'Đối kháng · ${scoreNumber(rating)} ELO',
                  _ when snapshot.hasError => 'Chưa tải được ELO',
                  _ when snapshot.connectionState == ConnectionState.waiting =>
                    'Đang tải ELO',
                  _ => 'Chưa có hạng ELO',
                },
                accent: NeuroTheme.caro,
                background: NeuroTheme.caroFill,
                onTap: onCaro,
              ),
            ),
          ),
        ],
      );
    },
  );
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
    required this.metric,
    required this.accent,
    required this.background,
    required this.onTap,
    this.notice,
  });

  final String asset;
  final String title;
  final String skill;
  final String metric;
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
          padding: const EdgeInsets.fromLTRB(10, 5, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset(
                'assets/home/$asset.png',
                height: 78,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
              Text(title, style: type.titleMedium),
              Text(
                skill,
                style: type.bodyLarge?.copyWith(color: NeuroTheme.ink),
              ),
              const SizedBox(height: 2),
              Text(
                metric,
                style: type.bodyLarge?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
              if (notice case final message?)
                Text(
                  message,
                  style: type.labelLarge?.copyWith(color: NeuroTheme.primary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
