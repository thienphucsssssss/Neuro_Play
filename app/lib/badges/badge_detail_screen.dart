import 'package:material_ui/material_ui.dart';

import '../games/game_widgets.dart' show roundTime;
import 'badge_icon.dart';
import 'badge_models.dart';
import 'badge_theme.dart';
import 'badge_widgets.dart';

class BadgeDetailScreen extends StatelessWidget {
  const BadgeDetailScreen({
    required this.badge,
    required this.progress,
    required this.onPlay,
    required this.onShare,
    this.backLabel = 'Tất cả huy hiệu',
    this.readOnly = false,
    super.key,
  });

  final BadgeDefinition badge;
  final BadgeProgress progress;
  final VoidCallback onPlay;
  final VoidCallback onShare;
  final String backLabel;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final nextTier = progress.nextTier;
    return Scaffold(
      backgroundColor: NeuroBadgeTheme.background,
      appBar: AppBar(
        backgroundColor: NeuroBadgeTheme.background,
        foregroundColor: NeuroBadgeTheme.primary,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        titleSpacing: 8,
        title: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: NeuroBadgeTheme.primary,
            minimumSize: const Size.square(NeuroBadgeTheme.touchSize),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back),
          label: Text(backLabel),
        ),
      ),
      body: SafeArea(
        top: false,
        bottom: readOnly,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: NeuroBadgeTheme.maxContentWidth,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                NeuroBadgeTheme.gutter,
                6,
                NeuroBadgeTheme.gutter,
                16,
              ),
              children: [
                _BadgeHeading(badge: badge, progress: progress),
                const SizedBox(height: 16),
                if (nextTier == null)
                  const _CompletedBadge()
                else
                  _NextTier(badge: badge, progress: progress, tier: nextTier),
                const SizedBox(height: 16),
                for (var tier = 1; tier <= 3; tier++) ...[
                  if (tier > 1) const SizedBox(height: 8),
                  _Milestone(
                    badge: badge,
                    progress: progress,
                    tier: tier,
                    isNext: nextTier == tier,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: readOnly
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(
                NeuroBadgeTheme.gutter,
                8,
                NeuroBadgeTheme.gutter,
                12,
              ),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: NeuroBadgeTheme.maxContentWidth,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: nextTier == null
                        ? OutlinedButton.icon(
                            onPressed: onShare,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: NeuroBadgeTheme.primary,
                              backgroundColor: Colors.transparent,
                              side: const BorderSide(
                                color: NeuroBadgeTheme.primary,
                              ),
                              minimumSize: const Size(
                                48,
                                NeuroBadgeTheme.actionHeight,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            icon: const Icon(
                              Icons.ios_share_outlined,
                              size: 20,
                            ),
                            label: const Text('Chia sẻ'),
                          )
                        : FilledButton(
                            onPressed: onPlay,
                            style: FilledButton.styleFrom(
                              backgroundColor: NeuroBadgeTheme.primary,
                              foregroundColor: NeuroBadgeTheme.card,
                              minimumSize: const Size(
                                48,
                                NeuroBadgeTheme.actionHeight,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            child: const Text('Chơi ngay'),
                          ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _BadgeHeading extends StatelessWidget {
  const _BadgeHeading({required this.badge, required this.progress});

  final BadgeDefinition badge;
  final BadgeProgress progress;

  @override
  Widget build(BuildContext context) {
    final tier = progress.tier;
    final bestTime = progress.value;
    return Column(
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [NeuroBadgeTheme.card, NeuroBadgeTheme.halo],
            ),
          ),
          child: SizedBox.square(
            dimension: 166,
            child: Center(
              child: BadgeIcon(icon: badge.icon, tier: tier, size: 150),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Semantics(
          header: true,
          child: Text(
            badge.nameVi,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: NeuroBadgeTheme.ink,
              fontSize: 26,
              height: 1.12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: BoxDecoration(
            color: NeuroBadgeTheme.tier(tier).fill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              tier == 0 ? badgeTierLabel(tier) : 'Cấp ${badgeTierLabel(tier)}',
              style: TextStyle(
                color: tier == 0
                    ? NeuroBadgeTheme.muted
                    : NeuroBadgeTheme.tier(tier).glyph,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          badge.descriptionVi,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: NeuroBadgeTheme.secondaryInk,
            fontSize: 15,
            height: 1.35,
          ),
        ),
        if (badge.lowerIsBetter &&
            badge.unit == 'giây' &&
            bestTime != null &&
            bestTime > 0) ...[
          const SizedBox(height: 6),
          Text(
            'Kỷ lục của bạn: ${roundTime(Duration(seconds: bestTime))}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: NeuroBadgeTheme.secondaryInk,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

class _NextTier extends StatelessWidget {
  const _NextTier({
    required this.badge,
    required this.progress,
    required this.tier,
  });

  final BadgeDefinition badge;
  final BadgeProgress progress;
  final int tier;

  @override
  Widget build(BuildContext context) {
    final remaining = progress.remainingFor(badge, tier);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroBadgeTheme.card,
        borderRadius: BorderRadius.circular(NeuroBadgeTheme.cardRadius),
        border: Border.all(color: NeuroBadgeTheme.rule),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final title = Text(
                  'Tới cấp ${badgeTierLabel(tier)}',
                  style: const TextStyle(
                    color: NeuroBadgeTheme.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                );
                final measurement = Text(
                  badgeMeasurement(badge, progress, tier),
                  style: const TextStyle(
                    color: NeuroBadgeTheme.secondaryInk,
                    fontSize: 15,
                  ),
                );
                final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
                if (constraints.maxWidth < 210 * scale) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [title, const SizedBox(height: 3), measurement],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 10),
                    Flexible(child: measurement),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            BadgeProgressBar(
              value: progress.fractionFor(badge, tier),
              height: 12,
              color: NeuroBadgeTheme.tier(tier).progress,
            ),
            if (badge.lowerIsBetter) ...[
              const SizedBox(height: 8),
              Text(
                remaining == null
                    ? 'Hoàn thành một ván để ghi kỷ lục.'
                    : 'Giảm thêm ${badgeNumber(remaining)} ${badge.unit}',
                style: const TextStyle(
                  color: NeuroBadgeTheme.remaining,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompletedBadge extends StatelessWidget {
  const _CompletedBadge();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      color: NeuroBadgeTheme.completeFill,
      borderRadius: BorderRadius.all(
        Radius.circular(NeuroBadgeTheme.cardRadius),
      ),
    ),
    child: Padding(
      padding: EdgeInsets.all(16),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.verified_outlined,
              color: NeuroBadgeTheme.complete,
            ),
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Bạn đã đạt cấp cao nhất',
              style: TextStyle(
                color: NeuroBadgeTheme.complete,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Milestone extends StatelessWidget {
  const _Milestone({
    required this.badge,
    required this.progress,
    required this.tier,
    required this.isNext,
  });

  final BadgeDefinition badge;
  final BadgeProgress progress;
  final int tier;
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final reached = progress.tier >= tier;
    final remaining = progress.remainingFor(badge, tier);
    final target =
        '${badgeTierLabel(tier)} · ${badgeTarget(badge, tier)} ${badge.unit}'
            .trimRight();
    final reward = '+${badgeTierXp(tier)} XP';
    final status = reached
        ? 'Đã đạt'
        : remaining == null
        ? 'Chưa có kỷ lục'
        : 'Còn ${badgeNumber(remaining)}';

    return Semantics(
      label: isNext ? 'Mốc kế tiếp' : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: BoxDecoration(
          color: isNext ? NeuroBadgeTheme.nextFill : NeuroBadgeTheme.card,
          border: Border.all(
            color: isNext ? NeuroBadgeTheme.nextBorder : NeuroBadgeTheme.rule,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            BadgeIcon(icon: badge.icon, tier: tier, size: 36),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    target,
                    style: const TextStyle(
                      color: NeuroBadgeTheme.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    reward,
                    style: const TextStyle(
                      color: NeuroBadgeTheme.muted,
                      fontSize: 13,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  status,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: reached
                        ? NeuroBadgeTheme.complete
                        : NeuroBadgeTheme.remaining,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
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
