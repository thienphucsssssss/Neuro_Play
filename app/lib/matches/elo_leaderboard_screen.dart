import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../core/neuro_theme.dart';
import '../scores/score_paging.dart';
import '../scores/score_widgets.dart';
import 'elo_badge.dart';
import 'match_api.dart';

class EloLeaderboardScreen extends StatefulWidget {
  const EloLeaderboardScreen({
    required this.api,
    required this.auth,
    super.key,
  });

  final EloLeaderboardApi api;
  final AuthController auth;

  @override
  State<EloLeaderboardScreen> createState() => _EloLeaderboardScreenState();
}

class _EloLeaderboardScreenState extends State<EloLeaderboardScreen> {
  late final _pager = ScorePaging<EloLeaderboardEntry, EloLeaderboardPage>(
    fetch: _fetchPage,
    items: (page) => page.entries,
    next: (page) => page.nextPage,
    id: (row) => row.userId,
  );

  Future<EloLeaderboardPage> _fetchPage(int page) async {
    final previous = _pager.latest?.me;
    final result = await widget.auth.requestWithSession(
      (token) => widget.api.eloLeaderboard(token, page),
    );
    final current = result.me;
    if (mounted &&
        page > 1 &&
        (previous?.rank != current?.rank || previous?.elo != current?.elo)) {
      // Reload the list before mixing rows with a newer personal rating.
      unawaited(_pager.refresh());
    }
    return result;
  }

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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bảng xếp hạng ELO')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _pager,
        builder: (context, _) {
          final page = _pager.latest;
          final mine = page?.me;
          return ScorePageScroll(
            onRefresh: () => _pager.refresh(),
            children: [
              if (page != null)
                _PersonalRating(
                  rank: mine?.rank,
                  elo: mine?.elo ?? widget.auth.user?.elo,
                ),
              if (_pager.rows.isNotEmpty)
                Text(
                  'Thứ hạng Sudoku',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              for (final player in _pager.rows)
                _RatingRow(player: player, mine: player.userId == mine?.userId),
              ScoreListStatus(
                pager: _pager,
                empty: 'Chưa có người chơi được xếp hạng.',
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _PersonalRating extends StatelessWidget {
  const _PersonalRating({required this.rank, required this.elo});

  final int? rank;
  final int? elo;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: NeuroTheme.primaryContainer,
        borderRadius: BorderRadius.circular(NeuroTheme.sheetRadius),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Semantics(
            header: true,
            child: Text('Hạng của bạn', style: type.titleMedium),
          ),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (rank case final value?)
                Text(
                  '#$value',
                  semanticsLabel: 'Hạng $value',
                  style: NeuroTheme.score,
                ),
              if (elo case final rating?) EloBadge(rating: rating),
            ],
          ),
          if (rank == null) const Text('Chơi một trận để có hạng'),
        ],
      ),
    );
  }
}

class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.player, required this.mine});

  final EloLeaderboardEntry player;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final name = mine ? '${player.displayName} · Bạn' : player.displayName;
    return Semantics(
      container: true,
      label: 'Hạng ${player.rank}, $name, ELO ${player.elo}',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: mine ? NeuroTheme.inset : NeuroTheme.card,
          borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
        ),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final person = Row(
              spacing: 8,
              children: [
                Text('#${player.rank}', style: type.labelLarge),
                ScoreAvatar(name: player.displayName, url: player.avatarUrl),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            );
            final badge = EloBadge(rating: player.elo);
            final compact =
                bounds.maxWidth < 270 ||
                MediaQuery.textScalerOf(context).scale(16) >= 25;
            return compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [person, badge],
                  )
                : Row(
                    spacing: 8,
                    children: [
                      Expanded(child: person),
                      badge,
                    ],
                  );
          },
        ),
      ),
    );
  }
}
