import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import '../core/neuro_theme.dart';
import '../games/game_widgets.dart';
import 'caro_leaderboard_api.dart';
import 'competition_api.dart';
import 'friends_api.dart';
import 'friends_sheet.dart';
import 'score_paging.dart';
import 'score_widgets.dart';

const _podiumBlue = Color(0xFF20366F);

enum _RankingMetric {
  points('Điểm cao nhất', 'điểm'),
  time('Thời gian giải', 'giây'),
  elo('ELO đối kháng', 'ELO');

  const _RankingMetric(this.label, this.unit);
  final String label;
  final String unit;

  String format(LeaderboardEntry entry) =>
      this == time ? _duration(entry) : '${scoreNumber(entry.score)} $unit';

  String? semantics(LeaderboardEntry entry) =>
      this == time ? 'Thời gian giải ${_duration(entry)}' : null;
}

class CaroEloLeaderboardScreen extends StatelessWidget {
  const CaroEloLeaderboardScreen({required this.api, super.key});

  final CompetitionApi api;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ELO Cờ Caro')),
    body: SafeArea(child: LeaderboardPane._caroElo(api: api)),
  );
}

class LeaderboardPane extends StatefulWidget {
  const LeaderboardPane({required this.api, required this.active, super.key})
    : _onlyCaroElo = false;
  const LeaderboardPane._caroElo({required this.api})
    : active = true,
      _onlyCaroElo = true;

  final CompetitionApi api;
  final bool active;
  final bool _onlyCaroElo;

  @override
  State<LeaderboardPane> createState() => _LeaderboardPaneState();
}

class _LeaderboardPaneState extends State<LeaderboardPane> {
  final _scroll = ScrollController();
  bool _preferCaroElo = true;
  late ScoreFilter _filter = (
    game: widget._onlyCaroElo ? ScoreGame.caro : ScoreGame.sudoku,
    difficulty: ScoreDifficulty.easy,
    period: ScorePeriod.week,
    scope: ScoreScope.global,
  );
  late final ScorePaging<LeaderboardEntry, LeaderboardPage> _pager =
      ScorePaging(
        fetch: _fetchPage,
        items: (page) => page.entries,
        next: (page) => page.nextPage,
        id: (row) => row.userId,
      );

  CaroLeaderboardApi? get _caroApi => switch (widget.api) {
    final CaroLeaderboardApi api => api,
    _ => null,
  };

  bool get _showsCaroElo =>
      _filter.game == ScoreGame.caro && _preferCaroElo && _caroApi != null;

  Future<LeaderboardPage> _fetchPage(int page) async {
    final filter = _filter;
    final previous = page == 1 ? null : _pager.latest;
    final caro = _showsCaroElo ? _caroApi : null;
    bool stillOnPage() =>
        mounted &&
        filter == _filter &&
        (caro != null) == _showsCaroElo &&
        identical(_pager.latest, previous);
    try {
      return await context.read<AuthController>().requestWithSession(
        (token) => caro == null
            ? widget.api.leaderboard(
                token,
                filter,
                page,
                previous?.asOf,
                scopeVersion: previous?.scopeVersion,
              )
            : caro.caroEloLeaderboard(
                token,
                filter.scope,
                page,
                asOf: previous?.asOf,
                scopeVersion: previous?.scopeVersion,
              ),
      );
    } on AuthRequestException catch (error) {
      if (page > 1 &&
          error.statusCode == 409 &&
          (caro != null || filter.scope == ScoreScope.friends) &&
          stillOnPage()) {
        _resetScroll();
        unawaited(_pager.refresh(clear: true));
      }
      rethrow;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.active) _refreshAfterBuild();
  }

  @override
  void didUpdateWidget(LeaderboardPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _refreshAfterBuild();
  }

  void _refreshAfterBuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.active) unawaited(_pager.refresh());
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _pager.dispose();
    super.dispose();
  }

  void _choose({
    ScoreGame? game,
    ScoreDifficulty? difficulty,
    ScorePeriod? period,
    ScoreScope? scope,
  }) {
    final chosen = game ?? _filter.game;
    final requested = difficulty ?? _filter.difficulty;
    final next = (
      game: chosen,
      difficulty: chosen.difficulties.contains(requested)
          ? requested
          : chosen.difficulties.first,
      period: period ?? _filter.period,
      scope: scope ?? _filter.scope,
    );
    if (next == _filter) return;
    _resetScroll();
    setState(() => _filter = next);
    unawaited(_pager.refresh(clear: true));
  }

  void _resetScroll() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _chooseCaroMode(bool elo) {
    if (elo == _preferCaroElo) return;
    _resetScroll();
    setState(() => _preferCaroElo = elo);
    unawaited(_pager.refresh(clear: true));
  }

  Future<void> _openFilter<T>({
    required String label,
    required T selected,
    required List<T> options,
    required String Function(T) title,
    required ValueChanged<T> choose,
  }) async {
    final option = await showModalBottomSheet<T>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              for (final choice in options)
                ListTile(
                  title: Text(title(choice)),
                  selected: choice == selected,
                  trailing: choice == selected ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.of(context).pop(choice),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted && option != null) choose(option);
  }

  FriendsApi? get _friendsApi => switch (widget.api) {
    final FriendsApi friends => friends,
    _ => null,
  };

  Future<void> _manageFriends(FriendsApi api) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      builder: (_) => FriendsSheet(
        api: api,
        onChanged: () {
          if (mounted && _filter.scope == ScoreScope.friends) {
            unawaited(_pager.refresh(clear: true));
          }
        },
      ),
    );
  }

  Widget _filters() {
    final game = _filter.game;
    final difficultyLabel = game.usesSize ? 'Kích thước' : 'Độ khó';
    const segmentStyle = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(48, 48)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        if (!widget._onlyCaroElo)
          Row(
            spacing: 6,
            children: [
              for (final option in [
                ScoreGame.sudoku,
                ScoreGame.rubik,
                ScoreGame.puzzle,
                ScoreGame.caro,
              ])
                Expanded(
                  child: _GameTab(
                    game: option,
                    selected: option == game,
                    onTap: () => _choose(game: option),
                  ),
                ),
            ],
          ),
        if (game == ScoreGame.caro && _caroApi != null && !widget._onlyCaroElo)
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Đấu máy')),
              ButtonSegment(value: true, label: Text('Đối kháng · ELO')),
            ],
            selected: {_preferCaroElo},
            showSelectedIcon: false,
            style: segmentStyle,
            onSelectionChanged: (values) => _chooseCaroMode(values.single),
          ),
        if (_friendsApi case final api?)
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: SegmentedButton<ScoreScope>(
                  segments: [
                    for (final scope in ScoreScope.values)
                      ButtonSegment(
                        value: scope,
                        label: Text(scope.label, textAlign: TextAlign.center),
                      ),
                  ],
                  selected: {_filter.scope},
                  showSelectedIcon: false,
                  style: segmentStyle,
                  onSelectionChanged: (values) => _choose(scope: values.single),
                ),
              ),
              IconButton(
                tooltip: 'Quản lý bạn bè',
                onPressed: () => _manageFriends(api),
                icon: const Icon(Icons.group_outlined),
              ),
            ],
          ),
        if (_showsCaroElo)
          Text(
            widget._onlyCaroElo
                ? 'Caro đối kháng · Xếp theo ELO hiện tại'
                : 'Xếp theo ELO hiện tại từ các trận Caro 1–1.',
            style: Theme.of(context).textTheme.bodySmall,
          )
        else
          Row(
            spacing: 8,
            children: [
              Flexible(
                child: _FilterChip(
                  label: difficultyLabel,
                  value: game.difficultyLabel(_filter.difficulty),
                  onTap: game.difficulties.length == 1
                      ? null
                      : () => _openFilter(
                          label: difficultyLabel,
                          selected: _filter.difficulty,
                          options: game.difficulties,
                          title: game.difficultyLabel,
                          choose: (value) => _choose(difficulty: value),
                        ),
                ),
              ),
              Flexible(
                child: _FilterChip(
                  label: 'Kỳ xếp hạng',
                  value: _filter.period.label,
                  onTap: () => _openFilter(
                    label: 'Kỳ xếp hạng',
                    selected: _filter.period,
                    options: ScorePeriod.values,
                    title: (value) => value.label,
                    choose: (value) => _choose(period: value),
                  ),
                ),
              ),
            ],
          ),
        if (!_showsCaroElo &&
            widget.active &&
            _filter.period == ScorePeriod.week)
          Align(
            alignment: Alignment.centerRight,
            child: _WeekCountdown(
              asOf: _pager.latest?.asOf,
              onWeekEnded: () {
                if (_scroll.hasClients) _scroll.jumpTo(0);
                unawaited(_pager.refresh(clear: true));
              },
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _pager,
    builder: (context, _) {
      final rows = _pager.rows;
      final page = _pager.latest;
      final leaders = rows.take(3).toList();
      final metric = _showsCaroElo
          ? _RankingMetric.elo
          : _filter.game == ScoreGame.rubik
          ? _RankingMetric.time
          : _RankingMetric.points;
      final friends = _filter.scope == ScoreScope.friends;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _pager.refresh,
                  child: CustomScrollView(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                        sliver: SliverToBoxAdapter(child: _filters()),
                      ),
                      if (_pager.error != null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: _RankingNotice(
                              icon: Icons.sync_problem_outlined,
                              title: _pager.error!,
                              detail: rows.isEmpty
                                  ? null
                                  : 'Đang hiển thị bảng đã tải gần nhất.',
                              onRetry: _pager.retry,
                            ),
                          ),
                        ),
                      if (_friendsApi case final api?
                          when friends && page?.friendsCount == 0)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          sliver: SliverToBoxAdapter(
                            child: _RankingNotice(
                              icon: Icons.group_outlined,
                              title: 'Bạn chưa có bạn bè.',
                              detail: 'Mời bạn bè để cùng so tài.',
                              actionLabel: 'Mời bạn bè',
                              onRetry: () => _manageFriends(api),
                            ),
                          ),
                        ),
                      if (leaders.isNotEmpty)
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: _PodiumHeader(
                            leaders: leaders,
                            metric: metric,
                            caption:
                                '${_filter.game.label} · ${_filter.scope.label}',
                            onExpand: () {
                              if (MediaQuery.disableAnimationsOf(context)) {
                                _scroll.jumpTo(0);
                              } else {
                                unawaited(
                                  _scroll.animateTo(
                                    0,
                                    duration: NeuroTheme.result,
                                    curve: Curves.easeOut,
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      if (rows.length > leaders.length)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                          sliver: SliverToBoxAdapter(
                            child: Row(
                              spacing: 8,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Bảng điểm',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    metric.label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                    textAlign: TextAlign.end,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.builder(
                          itemCount: rows.length - leaders.length,
                          itemBuilder: (context, index) => _RankingRow(
                            entry: rows[index + leaders.length],
                            metric: metric,
                          ),
                        ),
                      ),
                      if (_pager.error == null)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          sliver: SliverToBoxAdapter(
                            child:
                                !_pager.loading && page != null && rows.isEmpty
                                ? _RankingNotice(
                                    icon: Icons.leaderboard_outlined,
                                    title: metric == _RankingMetric.elo
                                        ? (friends
                                              ? 'Chưa có hạng ELO Caro trong nhóm bạn bè.'
                                              : 'Chưa có kết quả Caro đối kháng.')
                                        : friends
                                        ? 'Chưa có điểm của bạn hoặc bạn bè trong bộ lọc này.'
                                        : 'Chưa có kết quả trong bộ lọc này.',
                                  )
                                : ScoreListStatus(pager: _pager, empty: ''),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (page != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  child: _MyRank(page: page, metric: metric),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _GameTab extends StatelessWidget {
  const _GameTab({
    required this.game,
    required this.selected,
    required this.onTap,
  });

  final ScoreGame game;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (ink, fill) = switch (game) {
      ScoreGame.sudoku => (NeuroTheme.sudoku, NeuroTheme.sudokuFill),
      ScoreGame.rubik => (NeuroTheme.cube, NeuroTheme.cubeFill),
      ScoreGame.puzzle => (NeuroTheme.sliding, NeuroTheme.slidingFill),
      ScoreGame.caro => (NeuroTheme.caro, NeuroTheme.caroFill),
    };
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(NeuroTheme.controlRadius),
      side: BorderSide(color: selected ? ink : Colors.transparent, width: 2),
    );
    return Semantics(
      selected: selected,
      child: Material(
        shape: shape,
        clipBehavior: Clip.antiAlias,
        color: fill,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 53),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/home/${game.name}.png',
                    height: 24,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                  Text(
                    game.label,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: ink, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.value, this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      value,
      style: const TextStyle(fontWeight: FontWeight.w700),
    );
    final content = OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: const BorderSide(color: NeuroTheme.rule),
    );
    return Semantics(
      label: '$label, $value',
      button: onTap != null,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
          color: NeuroTheme.card,
          shape: content,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Flexible(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          title,
                        ],
                      ),
                    ),
                    if (onTap != null) const Icon(Icons.expand_more, size: 17),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekCountdown extends StatefulWidget {
  const _WeekCountdown({required this.asOf, required this.onWeekEnded});
  final int? asOf;
  final VoidCallback onWeekEnded;

  @override
  State<_WeekCountdown> createState() => _WeekCountdownState();
}

class _WeekCountdownState extends State<_WeekCountdown> {
  late final Timer _timer;
  int? _refreshedWeekEnd;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      final now = DateTime.now().toUtc();
      final deadline = _deadline(now);
      final end = deadline.millisecondsSinceEpoch;
      if (widget.asOf != null &&
          !now.isBefore(deadline) &&
          _refreshedWeekEnd != end) {
        _refreshedWeekEnd = end;
        widget.onWeekEnded();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  DateTime _deadline(DateTime now) {
    const vietnam = Duration(hours: 7);
    final snapshot = widget.asOf;
    final vietnamDate =
        (snapshot == null
                ? now
                : DateTime.fromMillisecondsSinceEpoch(snapshot, isUtc: true))
            .add(vietnam);
    return DateTime.utc(
      vietnamDate.year,
      vietnamDate.month,
      vietnamDate.day + 8 - vietnamDate.weekday,
    ).subtract(vietnam);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    final remaining = _deadline(now).difference(now);
    final hours = (remaining.inHours % 24).toString().padLeft(2, '0');
    final minutes = (remaining.inMinutes % 60).toString().padLeft(2, '0');
    return Text(
      remaining <= Duration.zero
          ? 'Tuần đã kết thúc'
          : 'Tuần còn ${remaining.inDays} ngày $hours:$minutes',
      style: Theme.of(context).textTheme.bodySmall,
      textAlign: TextAlign.end,
    );
  }
}

class _PodiumHeader extends SliverPersistentHeaderDelegate {
  const _PodiumHeader({
    required this.leaders,
    required this.metric,
    required this.caption,
    required this.onExpand,
  });
  final List<LeaderboardEntry> leaders;
  final _RankingMetric metric;
  final String caption;
  final VoidCallback onExpand;

  @override
  double get minExtent => 56;

  @override
  double get maxExtent => 177;

  @override
  bool shouldRebuild(covariant _PodiumHeader oldDelegate) =>
      oldDelegate.leaders != leaders ||
      oldDelegate.metric != metric ||
      oldDelegate.caption != caption;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final compact = shrinkOffset > 35;
    final byPlace = [
      leaders.length >= 2 ? leaders[1] : null,
      leaders[0],
      leaders.length >= 3 ? leaders[2] : null,
    ];
    return ColoredBox(
      color: NeuroTheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
        child: compact
            ? Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  height: 50,
                  child: Material(
                    color: _podiumBlue,
                    borderRadius: BorderRadius.circular(
                      NeuroTheme.controlRadius,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onExpand,
                      child: Tooltip(
                        message: 'Xem bục Top 3 đầy đủ',
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              spacing: 7,
                              children: [
                                const Text(
                                  'Top 3',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                for (final leader in leaders)
                                  Expanded(
                                    child: Row(
                                      spacing: 2,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            '${leader.rank} · ${leader.displayName}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        _RankMovement(delta: leader.rankDelta),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
                  gradient: const RadialGradient(
                    center: Alignment.bottomCenter,
                    radius: 1.15,
                    colors: [Color(0xFF3B60B8), _podiumBlue, Color(0xFF172857)],
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(8, 5, 8, 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        const Text(
                          'Top 3',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                    Expanded(
                      child: Row(
                        spacing: 5,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final leader in byPlace)
                            if (leader != null)
                              Expanded(
                                child: _PodiumPlace(
                                  entry: leader,
                                  metric: metric,
                                ),
                              )
                            else
                              const Spacer(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _PodiumPlace extends StatelessWidget {
  const _PodiumPlace({required this.entry, required this.metric});
  final LeaderboardEntry entry;
  final _RankingMetric metric;

  @override
  Widget build(BuildContext context) {
    final (step, color) = switch (entry.rank) {
      1 => (34.0, const Color(0xFFF7DA95)),
      2 => (24.0, const Color(0xFFDCE7FA)),
      _ => (18.0, const Color(0xFFE7BEA3)),
    };
    return LayoutBuilder(
      builder: (context, constraints) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          width: constraints.maxWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: SizedBox.square(
                  dimension: entry.rank == 1 ? 36 : 29,
                  child: ScoreAvatar(
                    name: entry.displayName,
                    url: entry.avatarUrl,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 3,
                children: [
                  Flexible(
                    child: Text(
                      entry.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _RankMovement(delta: entry.rankDelta),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  metric.format(entry),
                  semanticsLabel: metric.semantics(entry),
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                ),
              ),
              const SizedBox(height: 3),
              Container(
                height: step,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(7),
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    entry.tied ? '${entry.rank} · Đồng hạng' : '${entry.rank}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _duration(LeaderboardEntry entry) =>
    roundTime(Duration(seconds: entry.durationSec));

class _RankingRow extends StatelessWidget {
  const _RankingRow({required this.entry, required this.metric});
  final LeaderboardEntry entry;
  final _RankingMetric metric;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 4),
    color: entry.mine ? NeuroTheme.primaryContainer : NeuroTheme.card,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        spacing: 7,
        children: [
          Text(
            '#${entry.rank}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          SizedBox.square(
            dimension: 30,
            child: ScoreAvatar(name: entry.displayName, url: entry.avatarUrl),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.mine ? '${entry.displayName} · Bạn' : entry.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (entry.tied)
                  Text(
                    'Đồng hạng',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          if (metric != _RankingMetric.elo)
            _RankMovement(delta: entry.rankDelta, reserveSpace: true),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (metric != _RankingMetric.time)
                Text(
                  metric.format(entry),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              if (metric != _RankingMetric.elo)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 3,
                  children: [
                    const Icon(
                      Icons.schedule,
                      size: 14,
                      color: NeuroTheme.muted,
                    ),
                    Text(
                      _duration(entry),
                      semanticsLabel: 'Thời gian giải ${_duration(entry)}',
                      style: metric == _RankingMetric.time
                          ? const TextStyle(fontWeight: FontWeight.w700)
                          : Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _MyRank extends StatelessWidget {
  const _MyRank({required this.page, required this.metric});
  final LeaderboardPage page;
  final _RankingMetric metric;

  @override
  Widget build(BuildContext context) {
    final me = page.me;
    final ahead = page.ahead;
    final type = Theme.of(context).textTheme;
    final String detail;
    if (me == null) {
      detail = metric == _RankingMetric.elo
          ? 'Chơi một trận đối kháng để có hạng ELO.'
          : 'Hoàn thành một ván xếp hạng để có tên trên bảng.';
    } else if (me.rank == 1) {
      detail = me.tied ? 'Bạn đang đồng hạng nhất.' : 'Bạn đang dẫn đầu.';
    } else if (ahead == null) {
      detail = '';
    } else if (metric == _RankingMetric.time ||
        (metric == _RankingMetric.points && ahead.score == me.score)) {
      final seconds = me.durationSec - ahead.durationSec + 1;
      detail = 'Nhanh hơn $seconds giây để vượt hạng #${ahead.rank}.';
    } else {
      final points = scoreNumber(ahead.score - me.score + 1);
      detail = 'Còn $points ${metric.unit} để vượt hạng #${ahead.rank}.';
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroTheme.primaryContainer,
        border: Border.all(color: NeuroTheme.rule),
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 3,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    me == null
                        ? 'Bạn chưa có hạng trong bộ lọc này.'
                        : '#${me.rank}  Hạng của bạn',
                    style: type.titleSmall?.copyWith(
                      color: NeuroTheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (me != null) _RankMovement(delta: me.rankDelta),
                if (me != null)
                  Flexible(
                    child: Text(
                      metric.format(me),
                      semanticsLabel: metric.semantics(me),
                      textAlign: TextAlign.end,
                      style: type.titleSmall?.copyWith(
                        color: NeuroTheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            if (detail.isNotEmpty) Text(detail, style: type.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _RankMovement extends StatelessWidget {
  const _RankMovement({required this.delta, this.reserveSpace = false});

  final int? delta;
  final bool reserveSpace;

  @override
  Widget build(BuildContext context) {
    final change = delta;
    if (change == null || change == 0) {
      return SizedBox(width: reserveSpace ? 27 : 0);
    }
    final up = change > 0;
    final amount = scoreNumber(change.abs());
    final description =
        '${up ? 'Tăng' : 'Giảm'} $amount hạng so với tuần trước';
    return Tooltip(
      message: description,
      excludeFromSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 27),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(5),
          color: up ? NeuroTheme.successFill : NeuroTheme.errorFill,
        ),
        child: Text(
          '${up ? '↑' : '↓'}$amount',
          semanticsLabel: description,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: up ? NeuroTheme.success : NeuroTheme.error,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _RankingNotice extends StatelessWidget {
  const _RankingNotice({
    required this.icon,
    required this.title,
    this.detail,
    this.onRetry,
    this.actionLabel = 'Thử lại',
  });
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback? onRetry;
  final String actionLabel;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: NeuroTheme.muted),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(liveRegion: true, child: Text(title)),
                if (detail case final message?) Text(message),
                if (onRetry != null)
                  TextButton(onPressed: onRetry, child: Text(actionLabel)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
