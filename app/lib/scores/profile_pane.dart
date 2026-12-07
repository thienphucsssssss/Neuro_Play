import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import '../badges/badge_controller.dart';
import '../badges/badge_models.dart';
import '../badges/badge_navigation.dart';
import '../badges/badge_profile_section.dart';
import '../core/daily_progress.dart';
import '../core/daily_progress_widgets.dart';
import '../core/neuro_theme.dart';
import '../core/practice_progress.dart';
import '../core/rewards_api.dart';
import 'caro_leaderboard_api.dart';
import 'competition_api.dart';
import 'friends_api.dart';
import 'friends_sheet.dart';
import 'profile_api.dart';
import 'profile_avatar.dart';
import 'profile_history.dart';
import 'profile_share.dart';
import 'profile_week.dart';
import 'profile_widgets.dart';
import 'score_widgets.dart';

class ProfilePane extends StatefulWidget {
  const ProfilePane({
    required this.api,
    required this.active,
    this.practice,
    this.progress,
    this.rewards,
    this.badges,
    this.onBadgeTarget,
    this.reloadPractice,
    this.onPlay,
    super.key,
  });
  final CompetitionApi api;
  final bool active;
  final PracticeProgress? practice;
  final DailyProgressController? progress;
  final RewardsController? rewards;
  final BadgeController? badges;
  final Future<void> Function(String)? onBadgeTarget;
  final Future<void> Function()? reloadPractice;
  final Future<void> Function(ScoreGame)? onPlay;

  @override
  State<ProfilePane> createState() => _ProfilePaneState();
}

class _ProfilePaneState extends State<ProfilePane> {
  static const _previewCount = 5;
  ScoreGame? _filter;
  int _request = 0;
  int _detailsRequest = 0;
  ProfileDetails? _details;
  ProfilePortrait? _legacyPortrait;
  Timer? _dayRollover;
  bool _openingShare = false;
  String? _detailsError;
  late final AppLifecycleListener _lifecycle;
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
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (widget.active) unawaited(_refreshDetails());
      },
    );
    final user = context.read<AuthController>().user;
    if (user != null) unawaited(_loadLegacy(user.id));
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
    _dayRollover?.cancel();
    _lifecycle.dispose();
    _pager.dispose();
    super.dispose();
  }

  Future<void> _loadLegacy(String userId) async {
    final legacy = await readLegacyPortrait(userId);
    if (mounted) setState(() => _legacyPortrait = legacy);
  }

  ProfilePortrait get _portrait => switch (_details?.avatar) {
    final CharacterPortrait selected => selected,
    final PhotoPortrait selected => selected,
    _ => _legacyPortrait ?? const DefaultPortrait(),
  };

  void _applyDetails(ProfileDetails details) {
    _scheduleDayRefresh();
    setState(() {
      _details = details;
      _detailsError = null;
    });
  }

  void _scheduleDayRefresh() {
    _dayRollover?.cancel();
    const vietnamOffset = Duration(hours: 7);
    final now = DateTime.now().toUtc();
    final local = now.add(vietnamOffset);
    final midnight = DateTime.utc(
      local.year,
      local.month,
      local.day + 1,
    ).subtract(vietnamOffset);
    _dayRollover = Timer(midnight.difference(now), () {
      if (!mounted || !widget.active) return;
      setState(() {});
      _scheduleDayRefresh();
      unawaited(_refreshDetails());
    });
  }

  Future<void> _refreshDetails() async {
    final api = widget.api;
    if (api is! ProfileApi) return;
    final request = ++_detailsRequest;
    final auth = context.read<AuthController>();
    try {
      final details = await auth.requestWithSession(
        (api as ProfileApi).profileDetails,
      );
      if (mounted && request == _detailsRequest) _applyDetails(details);
    } on Exception catch (error) {
      if (mounted && request == _detailsRequest) {
        setState(
          () => _detailsError = error is AuthRequestException
              ? error.message
              : 'Chưa tải được tiến độ tuần.',
        );
      }
    }
  }

  Future<void> _saveDetails(ProfileChanges update) async {
    final api = widget.api as ProfileApi;
    final request = ++_detailsRequest;
    final auth = context.read<AuthController>();
    final details = await auth.requestWithSession(
      (token) => api.updateProfile(token, update),
    );
    if (!mounted) return;
    if (request == _detailsRequest) _applyDetails(details);
    if (update.displayName != null) unawaited(auth.reloadProfile());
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
      _refreshDetails(),
      if (widget.reloadPractice case final reload?) reload(),
      if (widget.progress case final progress?) progress.refresh(),
      if (widget.rewards case final rewards?) rewards.refresh(),
      if (widget.badges case final badges?) badges.refresh(),
    ]);
  }

  void _settings(AuthUser user) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _ProfileSettings(
          user: user,
          shareEnabled: _details?.shareEnabled,
          saveSharing: (enabled) =>
              _saveDetails(ProfileChanges(shareEnabled: enabled)),
          badges: widget.badges,
        ),
      ),
    );
  }

  void _edit(AuthUser user, ProfileDetails details) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => EditProfileScreen(
          user: user,
          displayName: details.displayName,
          portrait: _portrait,
          onSave: _saveDetails,
        ),
      ),
    );
  }

  void _goal(ProfileDetails details) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => ProfileGoalSheet(
          goal: details.weeklyGoal,
          save: (goal) => _saveDetails(ProfileChanges(weeklyGoal: goal)),
        ),
      ),
    );
  }

  void _friends(FriendsApi api) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => FriendsSheet(
          api: api,
          onChanged: () {
            if (widget.badges case final badges?) unawaited(badges.refresh());
          },
        ),
      ),
    );
  }

  Future<void> _share(AuthUser user, int? totalScore) async {
    if (_openingShare) return;
    _openingShare = true;
    try {
      await _refreshDetails();
      if (!mounted) return;
      final details = _details;
      if (details == null || _detailsError != null || !details.shareEnabled) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              details?.shareEnabled == false
                  ? 'Chia sẻ hồ sơ đang tắt trong Cài đặt.'
                  : 'Chưa kiểm tra được quyền chia sẻ. Hãy thử lại.',
            ),
          ),
        );
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => ProfileShareSheet(
          user: user,
          details: details,
          portrait: _portrait,
          level: (widget.practice ?? const PracticeProgress.empty())
              .experience(
                missionXp: widget.progress?.progress?.missionXp ?? 0,
                badgeXp: widget.badges?.badgeXp ?? 0,
              )
              .level,
          streak: widget.rewards?.status?.streak,
          totalScore: totalScore,
        ),
      );
    } finally {
      _openingShare = false;
    }
  }

  Future<void> _play(ScoreGame game) async {
    await widget.onPlay?.call(game);
    if (mounted) await _refresh();
  }

  Future<void> _badgeTarget(String? target) async {
    if (!mounted || target == null) return;
    if (widget.api case final FriendsApi api when target == 'friends') {
      _friends(api);
    } else if (target == 'weeklyGoal' && _details != null) {
      _goal(_details!);
    } else {
      await widget.onBadgeTarget?.call(target);
    }
  }

  Future<void> _showBadgeCollection(BadgeController badges) async =>
      _badgeTarget(await openBadgeCollection(context, badges));

  Future<void> _showBadgeDetail(
    BadgeController badges,
    BadgeDefinition badge,
  ) async => _badgeTarget(
    await openBadgeDetail(context, badges, badge, backLabel: 'Hồ sơ'),
  );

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
      listenable: Listenable.merge([
        _pager,
        widget.progress,
        widget.rewards,
        widget.badges,
      ]),
      builder: (context, _) {
        final stats = _stats;
        final details = _details;
        final badges = widget.badges;
        final selectedFrame = badges?.equippedFrameId;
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
              displayName: details?.displayName ?? user.displayName,
              portrait: _portrait,
              joinedAt: details?.joinedAt,
              practice: widget.practice,
              missionXp: widget.progress?.progress?.missionXp,
              badgeXp: badges?.badgeXp ?? 0,
              frameId: selectedFrame,
              frameBadge: selectedFrame == null
                  ? null
                  : badges?.snapshot?.definitionFor(selectedFrame),
              streak: widget.rewards?.status?.streak,
              totalScore: total,
              openSettings: () => _settings(user),
              onEdit: details == null ? null : () => _edit(user, details),
              onFriends: switch (widget.api) {
                final FriendsApi friends => () => _friends(friends),
                _ => null,
              },
              onShare:
                  details?.shareEnabled == true &&
                      !kIsWeb &&
                      defaultTargetPlatform == TargetPlatform.android
                  ? () => unawaited(_share(user, total))
                  : null,
            ),
            if (details != null)
              ProfileWeek(details: details, onEditGoal: () => _goal(details))
            else if (widget.api is ProfileApi && _detailsError == null)
              const SizedBox(
                height: 4,
                child: LinearProgressIndicator(
                  semanticsLabel: 'Đang tải tiến độ tuần',
                ),
              ),
            if (_detailsError case final error?)
              _ProfileError(
                message: error,
                hasData: details != null,
                onRetry: _refreshDetails,
              ),
            if (error != null)
              _ProfileError(
                message: error,
                hasData: stats != null,
                onRetry: _refresh,
              ),
            if (badges != null) ...[
              BadgeProfileSection(
                snapshot: badges.snapshot,
                isLoading: badges.isLoading,
                isOffline: badges.isOffline,
                onRefresh: () => unawaited(badges.refresh()),
                onSeeAll: () => unawaited(_showBadgeCollection(badges)),
                onBadgeTap: (badge) =>
                    unawaited(_showBadgeDetail(badges, badge)),
              ),
              if (widget.progress?.progress case final legacy?)
                if (legacy.badges.any((badge) => badge.earnedOn != null))
                  ExpansionTile(
                    title: const Text('Thành tích trước đây'),
                    children: [
                      for (final badge in legacy.badges.where(
                        (badge) => badge.earnedOn != null,
                      ))
                        ListTile(
                          leading: const Icon(Icons.workspace_premium_outlined),
                          title: Text(switch (badge.code) {
                            'first-day' => 'Khởi đầu',
                            'streak-3' => '3 ngày liên tiếp',
                            _ => '7 ngày liên tiếp',
                          }),
                        ),
                    ],
                  ),
            ] else if (widget.progress case final progress?)
              DailyProgressSection(
                controller: progress,
                title: 'Huy hiệu',
                builder: (snapshot) => PracticeBadges(progress: snapshot),
              ),
            if (stats == null && historyError == null) const ProfileSkeleton(),
            if (stats != null) ...[
              Text('Thống kê theo trò', style: type.titleLarge),
              ProfileGames(
                stats: stats,
                ranks: _ranks,
                onPlay: widget.onPlay == null
                    ? null
                    : (game) => unawaited(_play(game)),
              ),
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

class _ProfileSettings extends StatefulWidget {
  const _ProfileSettings({
    required this.user,
    required this.shareEnabled,
    required this.saveSharing,
    this.badges,
  });
  final AuthUser user;
  final bool? shareEnabled;
  final Future<void> Function(bool) saveSharing;
  final BadgeController? badges;

  @override
  State<_ProfileSettings> createState() => _ProfileSettingsState();
}

class _ProfileSettingsState extends State<_ProfileSettings> {
  late bool? _shareEnabled = widget.shareEnabled;
  bool _saving = false;
  bool _failed = false;

  Future<void> _update(bool enabled) async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.saveSharing(enabled);
      if (mounted) setState(() => _shareEnabled = enabled);
    } on Exception {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Cài đặt')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Tài khoản', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        ListTile(
          leading: const Icon(Icons.alternate_email),
          title: const Text('Tên đăng nhập'),
          subtitle: SelectableText('@${widget.user.username}'),
        ),
        ListTile(
          leading: const Icon(Icons.email_outlined),
          title: const Text('Email'),
          subtitle: SelectableText(widget.user.email),
        ),
        if (widget.badges case final badges?)
          ListTile(
            leading: const Icon(Icons.workspace_premium_outlined),
            title: const Text('Khung avatar'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => chooseBadgeFrame(context, badges),
          ),
        if (_shareEnabled case final enabled?) ...[
          const Divider(),
          Text('Quyền riêng tư', style: Theme.of(context).textTheme.titleLarge),
          SwitchListTile(
            value: enabled,
            onChanged: _saving ? null : _update,
            title: const Text('Cho phép chia sẻ hồ sơ'),
            subtitle: const Text(
              'Ảnh hồ sơ chỉ được tạo khi bạn chọn chia sẻ.',
            ),
          ),
          if (_failed)
            Semantics(
              liveRegion: true,
              child: const Text(
                'Chưa lưu được quyền chia sẻ.',
                style: TextStyle(color: NeuroTheme.error),
              ),
            ),
        ],
      ],
    ),
  );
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
