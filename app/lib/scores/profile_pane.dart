import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import '../core/daily_progress.dart';
import '../core/daily_progress_widgets.dart';
import '../core/neuro_theme.dart';
import '../core/practice_progress.dart';
import '../core/rewards_api.dart';
import 'caro_leaderboard_api.dart';
import 'competition_api.dart';
import 'profile_history.dart';
import 'profile_widgets.dart';
import 'score_widgets.dart';

class ProfilePane extends StatefulWidget {
  const ProfilePane({
    required this.api,
    required this.active,
    this.practice,
    this.progress,
    this.rewards,
    this.reloadPractice,
    this.onPlay,
    super.key,
  });
  final CompetitionApi api;
  final bool active;
  final PracticeProgress? practice;
  final DailyProgressController? progress;
  final RewardsController? rewards;
  final Future<void> Function()? reloadPractice;
  final ValueChanged<ScoreGame>? onPlay;

  @override
  State<ProfilePane> createState() => _ProfilePaneState();
}

class _ProfilePaneState extends State<ProfilePane> {
  static const _previewCount = 5;
  ScoreGame? _filter;
  int _request = 0;
  List<GameScoreStats>? _stats;
  Map<ScoreGame, Future<ProfileRank>> _ranks = const {};
  late final _pager = historyPager((page) {
    final game = _filter;
    return context.read<AuthController>().requestWithSession(
      (token) => widget.api.scoreHistory(token, game, page),
    );
  });

  @override
  void initState() {
    super.initState();
    if (widget.active) _refreshAfterBuild();
  }

  @override
  void didUpdateWidget(ProfilePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _refreshAfterBuild();
  }

  void _refreshAfterBuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.active) unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _loadHistory({
    bool clear = false,
    bool updateStats = false,
  }) async {
    final request = ++_request;
    final auth = context.read<AuthController>();
    await _pager.refresh(clear: clear);
    if (!mounted || request != _request || _pager.error != null) return;
    final page = _pager.latest;
    if (page == null || (!updateStats && _stats != null)) return;
    final api = widget.api;
    setState(() {
      _stats = page.stats;
      _ranks = {
        for (final stat in page.stats)
          if (stat.game != ScoreGame.caro && stat.played > 0)
            stat.game: _readRank(() => _weeklyRank(auth, stat)),
        if (api case final CaroLeaderboardApi caro)
          ScoreGame.caro: _readRank(() => _caroRank(auth, caro)),
      };
    });
  }

  Future<ProfileRank> _readRank(
    Future<LeaderboardEntry?> Function() load,
  ) async {
    try {
      final entry = await load();
      return (
        rank: entry?.rank,
        ratedMatches: entry?.ratedMatches,
        failed: false,
      );
    } on Exception {
      return (rank: null, ratedMatches: null, failed: true);
    }
  }

  Future<LeaderboardEntry?> _weeklyRank(
    AuthController auth,
    GameScoreStats stat,
  ) async {
    final game = stat.game;
    final difficulty = game == ScoreGame.rubik
        ? ScoreDifficulty.medium
        : stat.latestDifficulty;
    if (!game.difficulties.contains(difficulty)) return null;
    final result = await auth.requestWithSession(
      (token) => widget.api.leaderboard(
        token,
        (
          game: game,
          difficulty: difficulty!,
          period: ScorePeriod.week,
          scope: ScoreScope.global,
        ),
        1,
        null,
      ),
    );
    return result.me;
  }

  Future<LeaderboardEntry?> _caroRank(
    AuthController auth,
    CaroLeaderboardApi api,
  ) async {
    final result = await auth.requestWithSession(
      (token) => api.caroEloLeaderboard(token, ScoreScope.global, 1),
    );
    return result.me;
  }

  Future<void> _refresh() async {
    final auth = context.read<AuthController>();
    await Future.wait([
      _loadHistory(updateStats: true),
      auth.reloadProfile(),
      if (widget.reloadPractice case final reload?) reload(),
      if (widget.progress case final progress?) progress.refresh(),
      if (widget.rewards case final rewards?) rewards.refresh(),
    ]);
  }

  void _settings(AuthUser user) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Cài đặt')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Tài khoản', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.alternate_email),
                title: const Text('Tên đăng nhập'),
                subtitle: SelectableText('@${user.username}'),
              ),
              ListTile(
                leading: const Icon(Icons.email_outlined),
                title: const Text('Email'),
                subtitle: SelectableText(user.email),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openHistory() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            ProfileHistoryScreen(api: widget.api, initialFilter: _filter),
      ),
    );
  }

  Future<void> _logout(AuthController auth) async {
    final yes = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất khỏi Neuro Play?'),
        content: const Text('Bạn có thể đăng nhập lại để tiếp tục chơi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Ở lại'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: NeuroTheme.error),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    await auth.logout();
    if (auth.message case final message? when mounted && auth.user != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final user = auth.user;
    if (user == null) return const SizedBox.shrink();
    final type = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: Listenable.merge([_pager, widget.progress, widget.rewards]),
      builder: (context, _) {
        final stats = _stats;
        final total =
            stats == null || stats.any((game) => game.totalScore == null)
            ? null
            : stats.fold(0, (total, game) => total + game.totalScore!);
        final historyError = _pager.error;
        final error = historyError ?? (auth.profileRetry ? auth.message : null);
        final showPreview =
            _pager.rows.length > _previewCount || _pager.nextPage != null;
        final preview = _pager.rows.take(_previewCount);
        return ScorePageScroll(
          onRefresh: _refresh,
          children: [
            ProfileSummary(
              user: user,
              practice: widget.practice,
              missionXp: widget.progress?.progress?.missionXp,
              streak: widget.rewards?.status?.streak,
              totalScore: total,
              openSettings: () => _settings(user),
            ),
            if (error != null)
              _ProfileError(
                message: error,
                hasData: stats != null,
                onRetry: _refresh,
              ),
            if (widget.progress case final progress?)
              DailyProgressSection(
                controller: progress,
                title: 'Huy hiệu',
                builder: (snapshot) => PracticeBadges(progress: snapshot),
              ),
            if (stats == null && historyError == null) const ProfileSkeleton(),
            if (stats != null) ...[
              Text('Thống kê theo trò', style: type.titleLarge),
              ProfileGames(stats: stats, ranks: _ranks, onPlay: widget.onPlay),
              Text('Lịch sử điểm', style: type.titleLarge),
              ProfileHistoryFilters(
                selected: _filter,
                onSelect: (next) {
                  _filter = next;
                  unawaited(_loadHistory(clear: true));
                },
              ),
              if (_pager.rows.isEmpty && _pager.loading)
                const LinearProgressIndicator(
                  semanticsLabel: 'Đang tải lịch sử điểm',
                ),
              if (_pager.rows.isEmpty &&
                  !_pager.loading &&
                  historyError == null)
                Text(
                  _filter == null
                      ? 'Chơi một ván để bắt đầu lưu thành tích.'
                      : 'Chưa có ván đã lưu cho lựa chọn này.',
                ),
              if (preview.any((entry) => isProfileScoreRecord(entry, stats)))
                const ProfileRecordLegend(),
              for (final entry in preview)
                ProfileHistoryRow(
                  entry: entry,
                  api: widget.api,
                  personalBest: isProfileScoreRecord(entry, stats),
                ),
              if (showPreview)
                OutlinedButton(
                  onPressed: _openHistory,
                  child: const Text('Xem thêm'),
                ),
            ],
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              color: NeuroTheme.card,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tài khoản', style: type.titleSmall),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      minTileHeight: NeuroTheme.touch,
                      leading: const Icon(Icons.settings_outlined),
                      title: const Text('Cài đặt tài khoản'),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => _settings(user),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      minTileHeight: NeuroTheme.touch,
                      leading: const Icon(Icons.logout_rounded),
                      title: const Text('Đăng xuất'),
                      textColor: NeuroTheme.error,
                      iconColor: NeuroTheme.error,
                      onTap: auth.busy ? null : () => _logout(auth),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({
    required this.message,
    required this.hasData,
    required this.onRetry,
  });
  final String message;
  final bool hasData;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: NeuroTheme.errorFill,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: NeuroTheme.error),
            ),
          ),
          if (hasData) const Text('Đang hiển thị dữ liệu đã tải gần nhất.'),
          TextButton(onPressed: onRetry, child: const Text('Thử lại')),
        ],
      ),
    ),
  );
}
