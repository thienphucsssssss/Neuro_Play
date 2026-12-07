import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../core/neuro_theme.dart';
import '../games/caro/caro_replay.dart';
import '../games/game_widgets.dart';
import '../matches/elo_badge.dart';
import 'competition_api.dart';
import 'score_paging.dart';
import 'score_widgets.dart';

class ProfilePane extends StatefulWidget {
  const ProfilePane({
    required this.api,
    required this.health,
    this.badges,
    required this.active,
    super.key,
  });
  final CompetitionApi api;
  final Widget health;
  final Widget? badges;
  final bool active;

  @override
  State<ProfilePane> createState() => _ProfilePaneState();
}

class _ProfilePaneState extends State<ProfilePane> {
  ScoreGame? _filter;
  late final _pager = ScorePaging<ScoreHistoryEntry, ScoreHistoryPage>(
    fetch: (page) {
      final game = _filter;
      return context.read<AuthController>().requestWithSession(
        (token) => widget.api.scoreHistory(token, game, page),
      );
    },
    items: (page) => page.entries,
    next: (page) => page.nextPage,
    id: (row) => row.sessionId,
  );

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
      if (mounted && widget.active) unawaited(_pager.refresh());
    });
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await context.read<AuthController>().reloadProfile();
    if (mounted) await _pager.refresh();
  }

  void _openReplay(CaroReplayApi api, ScoreHistoryEntry entry) {
    final auth = context.read<AuthController>();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SavedCaroReplay(
          load: () => auth.requestWithSession(
            (token) => api.caroReplay(token, entry.sessionId),
          ),
        ),
      ),
    );
  }

  Future<void> _logout(AuthController auth) async {
    final yes = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Đăng xuất khỏi Neuro Play?',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Đăng xuất'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Ở lại'),
            ),
          ],
        ),
      ),
    );
    if (mounted && yes == true) await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final user = auth.user;
    if (user == null) return const SizedBox.shrink();
    final replayApi = switch (widget.api) {
      final CaroReplayApi api => api,
      _ => null,
    };
    return ListenableBuilder(
      listenable: _pager,
      builder: (context, _) => ScorePageScroll(
        onRefresh: _refresh,
        children: [
          ListTile(
            tileColor: NeuroTheme.card,
            leading: ScoreAvatar(name: user.displayName, url: user.avatarUrl),
            title: Text(user.displayName),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text('@${user.username}\n${user.email}'),
                EloBadge(rating: user.elo),
              ],
            ),
          ),
          if (auth.message case final message?)
            Semantics(liveRegion: true, child: Text(message)),
          TextButton(
            onPressed: auth.busy ? null : _refresh,
            child: const Text('Tải lại hồ sơ'),
          ),
          ?widget.badges,
          if (_pager.latest case final page?) ...[
            Text(
              'Thống kê theo trò',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final stats in page.stats)
              ListTile(
                tileColor: NeuroTheme.card,
                title: Text(stats.game.label),
                subtitle: Text(
                  '${stats.played} ván'
                  '${stats.game == ScoreGame.caro ? ' · ${stats.wins} thắng' : ''}'
                  '${stats.bestScore == null ? '' : ' · Cao nhất ${scoreNumber(stats.bestScore!)} điểm'}',
                ),
              ),
          ],
          Text('Lịch sử điểm', style: Theme.of(context).textTheme.titleMedium),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final game in [null, ...ScoreGame.values])
                ChoiceChip(
                  label: Text(game?.label ?? 'Tất cả'),
                  selected: _filter == game,
                  onSelected: (_) {
                    if (game == _filter) return;
                    setState(() => _filter = game);
                    unawaited(_pager.refresh(clear: true));
                  },
                ),
            ],
          ),
          for (final entry in _pager.rows)
            _HistoryRow(
              entry: entry,
              onReplay:
                  entry.game == ScoreGame.caro &&
                      entry.replayAvailable &&
                      replayApi != null
                  ? () => _openReplay(replayApi, entry)
                  : null,
            ),
          ScoreListStatus(
            pager: _pager,
            empty: 'Chưa có ván đã lưu cho lựa chọn này.',
          ),
          const Divider(),
          widget.health,
          OutlinedButton(
            onPressed: auth.busy ? null : () => _logout(auth),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry, this.onReplay});
  final ScoreHistoryEntry entry;
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('dd/MM/yyyy HH:mm')
        .format(entry.finishedAt.toUtc().add(const Duration(hours: 7)));
    final detail = switch (entry.game) {
      ScoreGame.sudoku => '${entry.mistakes} lỗi',
      ScoreGame.puzzle => '${entry.moveCount ?? 0} bước',
      ScoreGame.rubik => '${entry.moveCount ?? 0} nước',
      ScoreGame.caro => '${entry.outcome.label} · ${entry.moveCount ?? 0} nước',
    };
    return ListTile(
      tileColor: NeuroTheme.card,
      title: Text(
        '${entry.game.label} · ${entry.game.difficultyLabel(entry.difficulty)}',
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${scoreNumber(entry.score)} điểm · ${roundTime(Duration(seconds: entry.durationSec))} · $detail\n$date',
          ),
          if (onReplay case final open?)
            TextButton.icon(
              onPressed: open,
              icon: const Icon(Icons.replay),
              label: const Text('Xem lại ván'),
            )
          else if (entry.game == ScoreGame.caro)
            const Text('Chưa có dữ liệu xem lại'),
        ],
      ),
    );
  }
}
