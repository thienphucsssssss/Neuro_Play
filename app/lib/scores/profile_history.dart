import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../core/neuro_theme.dart';
import '../games/caro/caro_replay.dart';
import '../games/game_widgets.dart';
import 'competition_api.dart';
import 'score_paging.dart';
import 'score_widgets.dart';

ScorePaging<ScoreHistoryEntry, ScoreHistoryPage> historyPager(
  Future<ScoreHistoryPage> Function(int) fetch,
) => ScorePaging(
  fetch: fetch,
  items: (page) => page.entries,
  next: (page) => page.nextPage,
  id: (row) => row.sessionId,
);

DateTime _vietnamTime(DateTime time) =>
    time.toUtc().add(const Duration(hours: 7));

String _dayLabel(DateTime day, DateTime now) {
  if (DateUtils.isSameDay(day, now)) return 'Hôm nay';
  if (DateUtils.isSameDay(day, now.subtract(const Duration(days: 1)))) {
    return 'Hôm qua';
  }
  return DateFormat('dd/MM/yyyy').format(day);
}

String _historyGroup(DateTime day, DateTime now) {
  final label = _dayLabel(day, now);
  if (label == 'Hôm nay' || label == 'Hôm qua') return label;
  final monday = DateTime.utc(now.year, now.month, now.day - now.weekday + 1);
  return day.isBefore(monday) &&
          !day.isBefore(monday.subtract(const Duration(days: 7)))
      ? 'Tuần trước'
      : label;
}

bool isProfileScoreRecord(
  ScoreHistoryEntry entry,
  List<GameScoreStats> stats,
) =>
    entry.score > 0 &&
    stats.any(
      (game) => game.game == entry.game && game.bestScore == entry.score,
    );

class ProfileRecordLegend extends StatelessWidget {
  const ProfileRecordLegend({super.key});

  @override
  Widget build(BuildContext context) => Row(
    spacing: 6,
    children: [
      const Icon(
        Icons.emoji_events_outlined,
        size: 16,
        color: NeuroTheme.sliding,
      ),
      Expanded(
        child: Text(
          'Kỷ lục điểm cá nhân theo trò',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    ],
  );
}

class ProfileHistoryFilters extends StatefulWidget {
  const ProfileHistoryFilters({
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final ScoreGame? selected;
  final ValueChanged<ScoreGame?> onSelect;

  @override
  State<ProfileHistoryFilters> createState() => _ProfileHistoryFiltersState();
}

class _ProfileHistoryFiltersState extends State<ProfileHistoryFilters> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.axis == Axis.horizontal) {
            setState(() {});
          }
          return false;
        },
        child: LayoutBuilder(
          builder: (context, constraints) => AnimatedBuilder(
            animation: _scroll,
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 12),
              child: Row(
                spacing: 8,
                children: [
                  for (final game in [null, ...ScoreGame.values])
                    ChoiceChip(
                      label: Text(game?.label ?? 'Tất cả'),
                      selected: widget.selected == game,
                      onSelected: (_) {
                        if (widget.selected != game) widget.onSelect(game);
                      },
                    ),
                ],
              ),
            ),
            builder: (context, child) {
              final measured =
                  _scroll.hasClients && _scroll.position.hasContentDimensions;
              final more = measured
                  ? _scroll.position.extentAfter > 2
                  : constraints.maxWidth < 440;
              return Stack(
                alignment: Alignment.centerRight,
                children: [
                  child!,
                  if (more)
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              NeuroTheme.surface.withValues(alpha: 0),
                              NeuroTheme.surface,
                              NeuroTheme.surface,
                            ],
                            stops: const [0, .76, 1],
                          ),
                        ),
                        child: IconButton(
                          tooltip: 'Xem thêm trò chơi trong bộ lọc',
                          icon: const Icon(Icons.chevron_right, size: 22),
                          padding: const EdgeInsets.only(left: 16),
                          onPressed: () {
                            if (!_scroll.hasClients) return;
                            final position = _scroll.position;
                            if (!position.hasContentDimensions) return;
                            unawaited(
                              _scroll.animateTo(
                                position.maxScrollExtent,
                                duration: NeuroTheme.result,
                                curve: Curves.easeOut,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      );
}

class ProfileHistoryRow extends StatelessWidget {
  const ProfileHistoryRow({
    required this.entry,
    required this.api,
    this.grouped = false,
    this.personalBest = false,
    super.key,
  });
  final ScoreHistoryEntry entry;
  final CompetitionApi api;
  final bool grouped;
  final bool personalBest;

  @override
  Widget build(BuildContext context) {
    final game = entry.game;
    final type = Theme.of(context).textTheme;
    final (icon, ink, fill) = switch (game) {
      ScoreGame.sudoku => (
        Icons.grid_on,
        NeuroTheme.sudoku,
        NeuroTheme.sudokuFill,
      ),
      ScoreGame.puzzle => (
        Icons.extension_outlined,
        NeuroTheme.sliding,
        NeuroTheme.slidingFill,
      ),
      ScoreGame.caro => (
        Icons.close_rounded,
        NeuroTheme.caro,
        NeuroTheme.caroFill,
      ),
      ScoreGame.rubik => (
        Icons.view_in_ar_outlined,
        NeuroTheme.cube,
        NeuroTheme.cubeFill,
      ),
    };
    final finished = _vietnamTime(entry.finishedAt);
    final day = _dayLabel(finished, _vietnamTime(DateTime.now()));
    final clock = DateFormat('HH:mm').format(finished);
    final duration = roundTime(Duration(seconds: entry.durationSec));
    final detail = switch (game) {
      ScoreGame.sudoku when entry.mistakes == 0 => null,
      ScoreGame.sudoku => '${entry.mistakes} lỗi',
      ScoreGame.puzzle =>
        entry.moveCount == null ? null : '${entry.moveCount} bước',
      ScoreGame.rubik =>
        entry.moveCount == null ? null : '${entry.moveCount} nước',
      ScoreGame.caro =>
        entry.moveCount == null
            ? entry.outcome.label
            : '${entry.outcome.label} · ${entry.moveCount} nước',
    };
    final replay = switch (api) {
      final CaroReplayApi replay
          when game == ScoreGame.caro && entry.replayAvailable =>
        replay,
      _ => null,
    };
    final summary = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Row(
        spacing: 8,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: fill,
            foregroundColor: ink,
            child: Icon(icon, size: 17),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${game.label} · ${game.difficultyLabel(entry.difficulty)}',
                        style: type.titleSmall,
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(
                          spacing: 4,
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (personalBest)
                              const Tooltip(
                                message: 'Kỷ lục điểm cá nhân theo trò',
                                child: Icon(
                                  Icons.emoji_events,
                                  size: 16,
                                  color: NeuroTheme.sliding,
                                ),
                              ),
                            Text(
                              '${scoreNumber(entry.score)} điểm',
                              textAlign: TextAlign.end,
                              style: type.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontFeatures: NeuroTheme.digits,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      grouped ? clock : '$day $clock',
                      style: type.bodyMedium,
                    ),
                    Text('·', style: type.bodyMedium),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 3,
                      children: [
                        const Icon(
                          Icons.schedule,
                          size: 14,
                          semanticLabel: 'Thời gian hoàn thành',
                        ),
                        Text(duration, style: type.bodyMedium),
                      ],
                    ),
                    if (detail != null)
                      Text('· $detail', style: type.bodyMedium),
                    if (game == ScoreGame.sudoku && entry.mistakes == 0)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: NeuroTheme.successFill,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          child: Text(
                            'Không lỗi',
                            style: type.labelMedium?.copyWith(
                              color: NeuroTheme.success,
                            ),
                          ),
                        ),
                      ),
                    if (replay != null)
                      const Icon(
                        Icons.replay,
                        size: 15,
                        color: NeuroTheme.primary,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Card(
      margin: EdgeInsets.zero,
      color: NeuroTheme.card,
      clipBehavior: Clip.antiAlias,
      child: replay == null
          ? summary
          : Tooltip(
              message: 'Xem lại ván',
              child: InkWell(
                onTap: () => _openReplay(context, replay),
                child: summary,
              ),
            ),
    );
  }

  void _openReplay(BuildContext context, CaroReplayApi replay) {
    final auth = context.read<AuthController>();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SavedCaroReplay(
          load: () => auth.requestWithSession(
            (token) => replay.caroReplay(token, entry.sessionId),
          ),
        ),
      ),
    );
  }
}

class ProfileHistoryScreen extends StatefulWidget {
  const ProfileHistoryScreen({
    required this.api,
    this.initialFilter,
    super.key,
  });
  final CompetitionApi api;
  final ScoreGame? initialFilter;

  @override
  State<ProfileHistoryScreen> createState() => _ProfileHistoryScreenState();
}

class _ProfileHistoryScreenState extends State<ProfileHistoryScreen> {
  late ScoreGame? _filter = widget.initialFilter;
  ScoreDifficulty? _difficulty;
  ScoreHistorySort _sort = ScoreHistorySort.recent;
  late final _pager = historyPager((page) {
    final game = _filter;
    final difficulty = _difficulty;
    final sort = _sort;
    final api = widget.api;
    return context.read<AuthController>().requestWithSession(
      (token) => switch (api) {
        final FilteredScoreHistoryApi filtered => filtered.filteredHistory(
          token,
          game,
          page,
          difficulty: difficulty,
          sort: sort,
        ),
        _ => api.scoreHistory(token, game, page),
      },
    );
  });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_pager.refresh());
    });
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _update() => unawaited(_pager.refresh(clear: true));

  String get _difficultyLabel =>
      _filter?.usesSize == true ? 'Kích cỡ' : 'Độ khó';

  String _difficultyName(ScoreDifficulty? difficulty) => difficulty == null
      ? 'Tất cả'
      : _filter?.difficultyLabel(difficulty) ?? difficulty.label;

  String _sortName(ScoreHistorySort sort) =>
      sort == ScoreHistorySort.recent ? 'Mới nhất' : 'Điểm cao nhất';

  Future<void> _openFilters() async {
    var difficulty = _difficulty;
    var sort = _sort;
    final applied = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(
                  'Bộ lọc lịch sử',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                ScoreFilterField<({ScoreDifficulty? value})>(
                  label: _difficultyLabel,
                  value: (value: difficulty),
                  options: [
                    (value: null),
                    for (final option
                        in _filter?.difficulties ?? ScoreDifficulty.values)
                      (value: option),
                  ],
                  title: (option) => _difficultyName(option.value),
                  onChanged: (option) =>
                      update(() => difficulty = option.value),
                ),
                ScoreFilterField<ScoreHistorySort>(
                  label: 'Sắp xếp',
                  value: sort,
                  options: ScoreHistorySort.values,
                  title: _sortName,
                  onChanged: (option) => update(() => sort = option),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(sheetContext, true),
                  child: const Text('Áp dụng'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted ||
        applied != true ||
        (difficulty == _difficulty && sort == _sort)) {
      return;
    }
    _difficulty = difficulty;
    _sort = sort;
    _update();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lịch sử điểm')),
    body: ListenableBuilder(
      listenable: _pager,
      builder: (context, _) {
        final now = _vietnamTime(DateTime.now());
        final grouped = _sort == ScoreHistorySort.recent;
        final stats = _pager.latest?.stats ?? const <GameScoreStats>[];
        final type = Theme.of(context).textTheme;
        final rows = <Widget>[];
        String? previousGroup;
        for (final entry in _pager.rows) {
          final date = _vietnamTime(entry.finishedAt);
          final group = grouped ? _historyGroup(date, now) : null;
          if (group != null && group != previousGroup) {
            rows.add(
              Semantics(
                header: true,
                child: Text(group, style: type.titleSmall),
              ),
            );
          }
          previousGroup = group;
          rows.add(
            ProfileHistoryRow(
              entry: entry,
              api: widget.api,
              grouped: group != null && group != 'Tuần trước',
              personalBest: isProfileScoreRecord(entry, stats),
            ),
          );
        }
        return ScorePageScroll(
          onRefresh: _pager.refresh,
          children: [
            ProfileHistoryFilters(
              selected: _filter,
              onSelect: (game) {
                _filter = game;
                if (game != null && !game.difficulties.contains(_difficulty)) {
                  _difficulty = null;
                }
                _update();
              },
            ),
            if (widget.api is FilteredScoreHistoryApi)
              Row(
                spacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openFilters,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('Bộ lọc'),
                  ),
                  Expanded(
                    child: Text(
                      _difficulty == null
                          ? _sortName(_sort)
                          : '${_difficultyName(_difficulty)} · ${_sortName(_sort)}',
                      style: type.bodyMedium,
                    ),
                  ),
                ],
              ),
            if (_pager.rows.any((entry) => isProfileScoreRecord(entry, stats)))
              const ProfileRecordLegend(),
            ...rows,
            ScoreListStatus(
              pager: _pager,
              empty: 'Chưa có ván đã lưu cho lựa chọn này.',
            ),
          ],
        );
      },
    ),
  );
}
