import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../core/neuro_theme.dart';
import '../games/game_widgets.dart';
import 'competition_api.dart';
import 'score_paging.dart';
import 'score_widgets.dart';

class LeaderboardPane extends StatefulWidget {
  const LeaderboardPane({required this.api, required this.active, super.key});
  final CompetitionApi api;
  final bool active;

  @override
  State<LeaderboardPane> createState() => _LeaderboardPaneState();
}

class _LeaderboardPaneState extends State<LeaderboardPane> {
  ScoreFilter _filter = (
    game: ScoreGame.sudoku,
    difficulty: ScoreDifficulty.easy,
    period: ScorePeriod.week,
  );
  late final ScorePaging<LeaderboardEntry, LeaderboardPage> _pager =
      ScorePaging(
        fetch: (page) {
          final filter = _filter;
          final cutoff = page == 1 ? null : _pager.latest?.asOf;
          return context.read<AuthController>().requestWithSession(
            (token) => widget.api.leaderboard(token, filter, page, cutoff),
          );
        },
        items: (page) => page.entries,
        next: (page) => page.nextPage,
        id: (row) => row.userId,
      );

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
    _pager.dispose();
    super.dispose();
  }

  void _choose({
    ScoreGame? game,
    ScoreDifficulty? difficulty,
    ScorePeriod? period,
  }) {
    final chosen = game ?? _filter.game;
    final requested = difficulty ?? _filter.difficulty;
    final next = (
      game: chosen,
      difficulty: chosen.difficulties.contains(requested)
          ? requested
          : chosen.difficulties.first,
      period: period ?? _filter.period,
    );
    if (next == _filter) return;
    setState(() => _filter = next);
    unawaited(_pager.refresh(clear: true));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _pager,
    builder: (context, _) {
      final me = _pager.latest?.me;
      return ScorePageScroll(
        onRefresh: () => _pager.refresh(),
        children: [
          LayoutBuilder(
            builder: (context, bounds) {
              final filters = <Widget>[
                ScoreFilterField(
                  label: 'Trò chơi',
                  value: _filter.game,
                  options: ScoreGame.values,
                  title: (value) => value.label,
                  onChanged: (value) => _choose(game: value),
                ),
                ScoreFilterField(
                  label: _filter.game == ScoreGame.puzzle
                      ? 'Kích thước'
                      : 'Độ khó',
                  value: _filter.difficulty,
                  options: _filter.game.difficulties,
                  title: _filter.game.difficultyLabel,
                  onChanged: (value) => _choose(difficulty: value),
                ),
                ScoreFilterField(
                  label: 'Thời gian',
                  value: _filter.period,
                  options: ScorePeriod.values,
                  title: (value) => value.label,
                  onChanged: (value) => _choose(period: value),
                ),
              ];
              return bounds.maxWidth >= 560
                  ? Row(
                      spacing: 12,
                      children: [
                        for (final filter in filters) Expanded(child: filter),
                      ],
                    )
                  : Column(spacing: 8, children: filters);
            },
          ),
          if (_pager.latest != null)
            if (me == null)
              const Text('Bạn chưa có hạng trong bộ lọc này.')
            else ...[
              Text(
                'Hạng của bạn',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              _RankingRow(entry: me),
            ],
          if (_pager.rows.isNotEmpty)
            Text('Bảng điểm', style: Theme.of(context).textTheme.titleMedium),
          for (final entry in _pager.rows) _RankingRow(entry: entry),
          ScoreListStatus(
            pager: _pager,
            empty: 'Chưa có điểm trong bộ lọc này.',
          ),
        ],
      );
    },
  );
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({required this.entry});
  final LeaderboardEntry entry;

  @override
  Widget build(BuildContext context) => ListTile(
    tileColor: entry.mine ? NeuroTheme.primaryContainer : NeuroTheme.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
    ),
    leading: ScoreAvatar(name: entry.displayName, url: entry.avatarUrl),
    title: Text(
      '#${entry.rank} · ${entry.displayName}${entry.mine ? ' · Bạn' : ''}',
    ),
    subtitle: Text(
      '${scoreNumber(entry.score)} điểm · ${roundTime(Duration(seconds: entry.durationSec))}',
    ),
  );
}
