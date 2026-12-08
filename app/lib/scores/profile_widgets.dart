import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_models.dart';
import '../badges/badge_models.dart';
import '../badges/badge_showcase.dart';
import '../core/neuro_theme.dart';
import '../core/practice_progress.dart';
import '../core/rewards_panel.dart';
import '../games/game_widgets.dart';
import 'competition_api.dart';
import 'profile_avatar.dart';
import 'profile_api.dart';
import 'score_widgets.dart';

typedef ProfileRank = ({int? rank, int? ratedMatches, bool failed});

class ProfileSummary extends StatelessWidget {
  const ProfileSummary({
    required this.user,
    required this.displayName,
    required this.portrait,
    required this.practice,
    required this.missionXp,
    required this.streak,
    required this.totalScore,
    required this.openSettings,
    this.joinedAt,
    this.badgeXp = 0,
    this.showcase = const [],
    this.onEditShowcase,
    this.onEdit,
    this.onFriends,
    this.onShare,
    super.key,
  });

  final AuthUser user;
  final String displayName;
  final ProfilePortrait portrait;
  final PracticeProgress? practice;
  final int? missionXp;
  final int? streak;
  final int? totalScore;
  final VoidCallback openSettings;
  final DateTime? joinedAt;
  final int badgeXp;
  final List<BadgeShowcaseEntry> showcase;
  final VoidCallback? onEditShowcase;
  final VoidCallback? onEdit;
  final VoidCallback? onFriends;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final base =
        practice ?? (badgeXp > 0 ? const PracticeProgress.empty() : null);
    final experience = base?.experience(
      missionXp: missionXp ?? 0,
      badgeXp: badgeXp,
    );
    final levelXp = experience?.levelXp;
    final goal = PracticeProgress.xpPerLevel;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroTheme.card,
        border: Border.all(color: NeuroTheme.rule),
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: NeuroTheme.primaryContainer,
                borderRadius: BorderRadius.circular(NeuroTheme.controlRadius),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 12),
                child: Row(
                  spacing: 12,
                  children: [
                    ProfileAvatar(
                      user: user,
                      portrait: portrait,
                      onEdit: onEdit,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text(displayName, style: type.headlineSmall),
                          if (showcase.isNotEmpty)
                            BadgeShowcaseStrip(badges: showcase),
                          if (onEditShowcase != null)
                            TextButton(
                              onPressed: onEditShowcase,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                padding: EdgeInsets.zero,
                                alignment: Alignment.centerLeft,
                              ),
                              child: const Text('Trang trí huy hiệu'),
                            ),
                          if (joinedAt case final joined?)
                            Text(
                              'Tham gia ${DateFormat('dd/MM/yyyy').format(joined.add(const Duration(hours: 7)))}',
                              style: type.bodyMedium?.copyWith(
                                color: NeuroTheme.onPrimaryContainer,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cài đặt tài khoản',
                      onPressed: openSettings,
                      icon: const Icon(Icons.settings_outlined),
                      constraints: const BoxConstraints.tightFor(
                        width: NeuroTheme.touch,
                        height: NeuroTheme.touch,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (onEdit != null || onFriends != null || onShare != null)
              Wrap(
                spacing: 5,
                runSpacing: 4,
                children: [
                  if (onEdit != null)
                    OutlinedButton(
                      onPressed: onEdit,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Chỉnh sửa'),
                    ),
                  if (onFriends != null)
                    TextButton.icon(
                      onPressed: onFriends,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(Icons.group_outlined, size: 18),
                      label: const Text('Bạn bè'),
                    ),
                  if (onShare != null)
                    TextButton.icon(
                      onPressed: onShare,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: const Text('Chia sẻ'),
                    ),
                ],
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Expanded(
                  child: _ProfileMetric(
                    label: 'Cấp',
                    value: experience?.level.toString(),
                    icon: Icons.military_tech_rounded,
                  ),
                ),
                Expanded(
                  child: _ProfileMetric(
                    label: 'Chuỗi ngày',
                    value: streak?.toString(),
                    flame: true,
                  ),
                ),
                Expanded(
                  child: Tooltip(
                    message: 'Điểm thành tích của bốn trò đã lưu',
                    child: _ProfileMetric(
                      label: 'Tổng điểm',
                      value: totalScore == null
                          ? null
                          : scoreNumber(totalScore!),
                      icon: Icons.stars_rounded,
                    ),
                  ),
                ),
              ],
            ),
            if (experience != null && levelXp != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text(
                        'Cấp ${experience.level} → Cấp ${experience.level + 1}',
                        style: type.labelLarge,
                      ),
                      Text('$levelXp / $goal XP', style: type.labelLarge),
                    ],
                  ),
                  LinearProgressIndicator(
                    value: levelXp / goal,
                    semanticsLabel: 'Tiến độ lên cấp tiếp theo',
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                    color: NeuroTheme.primary,
                    backgroundColor: NeuroTheme.primaryContainer,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ProfileMetric extends StatelessWidget {
  const _ProfileMetric({
    required this.label,
    required this.value,
    this.flame = false,
    this.icon,
  });
  final String label;
  final String? value;
  final bool flame;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        '$label, ${value ?? 'chưa có dữ liệu'}${flame && value != null ? ' ngày điểm danh' : ''}',
    excludeSemantics: true,
    child: Column(
      spacing: 2,
      children: [
        if (flame)
          StreakFlame(
            progress: const AlwaysStoppedAnimation(1),
            active: value != null && value != '0',
            milestone: false,
            size: 32,
          ),
        if (icon case final glyph?)
          CircleAvatar(
            radius: 16,
            backgroundColor: NeuroTheme.primaryContainer,
            foregroundColor: NeuroTheme.primaryPressed,
            child: Icon(glyph, size: 18),
          ),
        Text(
          value ?? '—',
          textAlign: TextAlign.center,
          style: NeuroTheme.metric.copyWith(color: NeuroTheme.ink),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: NeuroTheme.ink, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class ProfileGames extends StatelessWidget {
  const ProfileGames({
    required this.stats,
    required this.ranks,
    required this.onPlay,
    super.key,
  });
  final List<GameScoreStats> stats;
  final Map<ScoreGame, Future<ProfileRank>> ranks;
  final ValueChanged<ScoreGame>? onPlay;

  @override
  Widget build(BuildContext context) {
    final statsByGame = {for (final stat in stats) stat.game: stat};
    const rows = [
      (ScoreGame.sudoku, ScoreGame.rubik),
      (ScoreGame.puzzle, ScoreGame.caro),
    ];
    Widget card(ScoreGame game) => _ProfileGameCard(
      game: game,
      stats: statsByGame[game],
      rank: ranks[game],
      onPlay: onPlay == null ? null : () => onPlay!(game),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns =
            constraints.maxWidth >= 280 &&
            MediaQuery.textScalerOf(context).scale(16) <= 24;
        const gap = 8.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            for (final (left, right) in rows)
              if (twoColumns)
                IntrinsicHeight(
                  child: Row(
                    spacing: gap,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: card(left)),
                      Expanded(child: card(right)),
                    ],
                  ),
                ),
            if (!twoColumns)
              for (final (left, right) in rows) ...[card(left), card(right)],
          ],
        );
      },
    );
  }
}

class _ProfileGameCard extends StatelessWidget {
  const _ProfileGameCard({
    required this.game,
    required this.stats,
    required this.rank,
    required this.onPlay,
  });
  final ScoreGame game;
  final GameScoreStats? stats;
  final Future<ProfileRank>? rank;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final (asset, accent, fill) = switch (game) {
      ScoreGame.sudoku => ('sudoku', NeuroTheme.sudoku, NeuroTheme.sudokuFill),
      ScoreGame.rubik => ('rubik', NeuroTheme.cube, NeuroTheme.cubeFill),
      ScoreGame.puzzle => (
        'puzzle',
        NeuroTheme.sliding,
        NeuroTheme.slidingFill,
      ),
      ScoreGame.caro => ('caro', NeuroTheme.caro, NeuroTheme.caroFill),
    };
    final played = stats?.played ?? 0;
    final best = switch ((game, stats?.bestDurationSec, stats?.bestScore)) {
      (ScoreGame.rubik, final seconds?, _) => roundTime(
        Duration(seconds: seconds),
      ),
      (ScoreGame.rubik, _, _) => null,
      (_, _, final score?) => '${scoreNumber(score)} điểm',
      _ => null,
    };
    return FutureBuilder<ProfileRank>(
      future: rank,
      builder: (context, snapshot) {
        final placement = snapshot.data?.rank;
        final matches = snapshot.data?.ratedMatches;
        final caro = game == ScoreGame.caro;
        final firstGame =
            played == 0 &&
            placement == null &&
            snapshot.connectionState != ConnectionState.waiting &&
            snapshot.data?.failed != true;
        final statsStyle = type.bodyLarge?.copyWith(
          color: NeuroTheme.ink,
          fontWeight: FontWeight.w600,
          height: 1.25,
        );
        final rankText = snapshot.data?.failed == true
            ? 'Chưa tải được hạng'
            : snapshot.connectionState == ConnectionState.waiting
            ? 'Đang tải hạng'
            : placement == null
            ? 'Chưa có hạng'
            : caro
            ? 'Hạng ELO #$placement'
            : 'Hạng #$placement';
        return Material(
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
            side: BorderSide(color: accent.withValues(alpha: .25)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 3,
              children: [
                Image.asset(
                  'assets/home/$asset.png',
                  height: 54,
                  excludeFromSemantics: true,
                ),
                Text(
                  game == ScoreGame.rubik ? 'Rubik 3×3' : game.label,
                  style: type.titleMedium,
                ),
                Text(
                  caro
                      ? matches != null && matches > 0
                            ? '$matches ván đối kháng'
                            : placement != null
                            ? 'Có hạng đối kháng'
                            : '$played ván đấu máy'
                      : '$played ván đã lưu',
                  style: statsStyle,
                ),
                Text(
                  best == null
                      ? caro && placement != null
                            ? 'Chưa đấu máy'
                            : 'Chưa có kỷ lục'
                      : game == ScoreGame.rubik
                      ? 'Nhanh nhất · $best'
                      : 'Kỷ lục · $best',
                  style: statsStyle,
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: rankText),
                      if (placement != null && !caro)
                        TextSpan(
                          text: ' tuần này',
                          style: type.bodyMedium?.copyWith(color: accent),
                        ),
                    ],
                  ),
                  style: type.titleMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (onPlay != null && firstGame)
                  FilledButton(
                    onPressed: onPlay,
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: NeuroTheme.onPrimary,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                    ),
                    child: const Text(
                      'Chơi thử ngay',
                      textAlign: TextAlign.center,
                    ),
                  )
                else if (onPlay != null)
                  OutlinedButton(
                    onPressed: onPlay,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accent,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                    ),
                    child: const Text('Chơi', textAlign: TextAlign.center),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Đang tải thống kê và lịch sử',
    liveRegion: true,
    child: ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (var row = 0; row < 2; row++)
            const Row(
              spacing: 8,
              children: [
                Expanded(child: _SkeletonBlock(104)),
                Expanded(child: _SkeletonBlock(104)),
              ],
            ),
          const _SkeletonBlock(58),
        ],
      ),
    ),
  );
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock(this.height);
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      color: NeuroTheme.inset,
      borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
    ),
  );
}
