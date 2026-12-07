import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'badge_icon.dart';
import 'badge_models.dart';
import 'badge_theme.dart';
import 'badge_widgets.dart';

class BadgeProfileSection extends StatelessWidget {
  const BadgeProfileSection({
    this.snapshot,
    this.isLoading = false,
    this.isOffline = false,
    this.onRefresh,
    required this.onSeeAll,
    required this.onBadgeTap,
    super.key,
  });

  final BadgeSnapshot? snapshot;
  final bool isLoading;
  final bool isOffline;
  final VoidCallback? onRefresh;
  final VoidCallback onSeeAll;
  final ValueChanged<BadgeDefinition> onBadgeTap;

  @override
  Widget build(BuildContext context) {
    final data = snapshot;
    final selection = data == null
        ? const <BadgeDefinition>[]
        : _previewBadges(data);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Huy hiệu',
                  style: TextStyle(
                    color: NeuroBadgeTheme.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: NeuroBadgeTheme.primary,
                minimumSize: const Size.square(NeuroBadgeTheme.touchSize),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Xem tất cả'),
            ),
          ],
        ),
        if (isOffline && data != null) ...[
          const BadgeSyncBanner(),
          const SizedBox(height: 8),
        ],
        if (data == null && isLoading)
          Semantics(
            label: 'Đang tải huy hiệu',
            liveRegion: true,
            child: _PreviewRow(skeleton: true),
          )
        else if (data == null)
          BadgeLoadError(onRetry: onRefresh)
        else if (selection.isEmpty)
          const Text(
            'Chưa có huy hiệu',
            style: TextStyle(color: NeuroBadgeTheme.muted),
          )
        else
          _PreviewRow(
            badges: selection,
            snapshot: data,
            onBadgeTap: onBadgeTap,
          ),
      ],
    );
  }
}

List<BadgeDefinition> _previewBadges(BadgeSnapshot snapshot) {
  final indexed = snapshot.enabledCatalog.indexed.toList();
  final fresh = indexed.every((entry) {
    final progress = snapshot.progressFor(entry.$2.id);
    return (progress.value ?? 0) == 0 && progress.tier == 0;
  });

  if (fresh) {
    final preferred = [
      for (final id in ['never_tired', 'enduring_flame', 'lightning'])
        if (snapshot.definitionFor(id) case final badge? when badge.enabled)
          badge,
    ];
    return [
      ...preferred,
      for (final (_, badge) in indexed)
        if (!preferred.contains(badge)) badge,
    ].take(3).toList();
  }

  indexed.sort((a, b) {
    final progressA = snapshot.progressFor(a.$2.id);
    final progressB = snapshot.progressFor(b.$2.id);
    final aGold = progressA.tier == 3;
    final bGold = progressB.tier == 3;
    if (aGold && bGold) return a.$1.compareTo(b.$1);
    if (aGold != bGold) return aGold ? 1 : -1;
    final fractionOrder = progressB
        .fractionToNext(b.$2)
        .compareTo(progressA.fractionToNext(a.$2));
    if (fractionOrder != 0) return fractionOrder;
    final tierOrder = progressB.tier.compareTo(progressA.tier);
    return tierOrder == 0 ? a.$1.compareTo(b.$1) : tierOrder;
  });
  return indexed.take(3).map((entry) => entry.$2).toList();
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    this.badges = const [],
    this.snapshot,
    this.onBadgeTap,
    this.skeleton = false,
  });

  final List<BadgeDefinition> badges;
  final BadgeSnapshot? snapshot;
  final ValueChanged<BadgeDefinition>? onBadgeTap;
  final bool skeleton;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var index = 0; index < 3; index++) ...[
        if (index > 0) const SizedBox(width: 12),
        Expanded(
          child: skeleton
              ? const _PreviewCard()
              : index >= badges.length
              ? const SizedBox.shrink()
              : _PreviewCard(
                  badge: badges[index],
                  progress: snapshot!.progressFor(badges[index].id),
                  onTap: () => onBadgeTap!(badges[index]),
                ),
        ),
      ],
    ],
  );
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({this.badge, this.progress, this.onTap});

  final BadgeDefinition? badge;
  final BadgeProgress? progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final definition = badge;
    final record = progress;
    final tier = record?.tier ?? 0;
    final nextTier = record?.nextTier;
    final scaler = MediaQuery.textScalerOf(context);

    final content = Padding(
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final iconSize = math.min(64.0, constraints.maxWidth);
          return Column(
            children: [
              BadgeIcon(
                icon: definition?.icon ?? '',
                tier: tier,
                size: iconSize,
                skeleton: definition == null,
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: scaler.scale(13) * 2.5,
                child: Center(
                  child: definition == null
                      ? const BadgeSkeletonLine(58, 10)
                      : Text(
                          definition.nameVi,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: NeuroBadgeTheme.ink,
                            fontSize: 13,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              SizedBox(
                height: scaler.scale(12) * 2.4,
                child: Center(
                  child: definition == null
                      ? const BadgeSkeletonLine(36, 8)
                      : BadgeTierStatus(tier: tier),
                ),
              ),
              const SizedBox(height: 6),
              BadgeProgressBar(
                value: record == null || definition == null
                    ? 0
                    : record.fractionToNext(definition),
                color: tier == 3
                    ? NeuroBadgeTheme.gold.progress
                    : NeuroBadgeTheme.primary,
              ),
              const SizedBox(height: 5),
              SizedBox(
                height: scaler.scale(12) * 2.5,
                child: Center(
                  child: definition == null
                      ? const BadgeSkeletonLine(42, 8)
                      : Text(
                          nextTier == null
                              ? 'Hoàn tất'
                              : badgeMeasurement(definition, record!, nextTier),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: NeuroBadgeTheme.muted,
                            fontSize: 12,
                            height: 1.2,
                          ),
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return Material(
      color: NeuroBadgeTheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(NeuroBadgeTheme.cardRadius),
        ),
        side: BorderSide(color: NeuroBadgeTheme.rule),
      ),
      clipBehavior: Clip.antiAlias,
      child: definition == null || record == null
          ? ExcludeSemantics(child: content)
          : MergeSemantics(
              child: Semantics(
                button: true,
                label: badgeSemantics(definition, record),
                child: InkWell(
                  onTap: onTap,
                  child: ExcludeSemantics(child: content),
                ),
              ),
            ),
    );
  }
}
