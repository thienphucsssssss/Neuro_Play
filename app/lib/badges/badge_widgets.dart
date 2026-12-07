import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'badge_models.dart';
import 'badge_theme.dart';

final _numberFormat = NumberFormat.decimalPattern('vi');

String badgeNumber(int value) => _numberFormat.format(value);

String badgeTarget(BadgeDefinition badge, int tier) {
  final threshold = badgeNumber(badge.thresholdFor(tier));
  return badge.lowerIsBetter ? '≤ $threshold' : threshold;
}

String badgeMeasurement(
  BadgeDefinition badge,
  BadgeProgress progress,
  int tier,
) {
  final actual = progress.value == null && badge.lowerIsBetter
      ? '—'
      : badgeNumber(progress.value ?? 0);
  return '$actual / ${badgeTarget(badge, tier)} ${badge.unit}'.trimRight();
}

String badgeSemantics(BadgeDefinition badge, BadgeProgress progress) {
  final tier = progress.tier == 0
      ? 'chưa mở'
      : 'cấp ${badgeTierLabel(progress.tier)}';
  final nextTier = progress.nextTier;
  if (nextTier == null) return '${badge.nameVi}, $tier';
  if (badge.lowerIsBetter) {
    final actual = progress.value;
    final target = badgeNumber(badge.thresholdFor(nextTier));
    return '${badge.nameVi}, $tier, '
        '${actual == null ? 'chưa có kỷ lục' : '${badgeNumber(actual)} ${badge.unit}'}, '
        'mục tiêu $target ${badge.unit} trở xuống tới cấp ${badgeTierLabel(nextTier)}';
  }
  return '${badge.nameVi}, $tier, ${badgeNumber(progress.value ?? 0)} trên '
      '${badgeNumber(badge.thresholdFor(nextTier))} ${badge.unit} tới cấp '
      '${badgeTierLabel(nextTier)}';
}

final _markPattern = RegExp(r'[\u0300-\u036f]');

String badgeSearchText(String text) {
  const groups = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  final letters = text.toLowerCase().replaceAll(_markPattern, '').trim();
  return letters.split('').map((letter) {
    for (final entry in groups.entries) {
      if (entry.value.contains(letter)) return entry.key;
    }
    return letter;
  }).join();
}

class BadgeProgressBar extends StatelessWidget {
  const BadgeProgressBar({
    required this.value,
    this.color = NeuroBadgeTheme.primary,
    this.height = 8,
    super.key,
  });

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: value,
    minHeight: height,
    borderRadius: BorderRadius.circular(height / 2),
    backgroundColor: NeuroBadgeTheme.track,
    color: color,
  );
}

class BadgeTierStatus extends StatelessWidget {
  const BadgeTierStatus({required this.tier, super.key});

  final int tier;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 5,
    runSpacing: 2,
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        badgeTierLabel(tier),
        style: const TextStyle(
          fontSize: 12,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: NeuroBadgeTheme.muted,
        ),
      ),
      if (tier > 0)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var level = 1; level <= 3; level++) ...[
              if (level > 1) const SizedBox(width: 4),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: level <= tier
                      ? NeuroBadgeTheme.primary
                      : NeuroBadgeTheme.pipEmpty,
                  shape: BoxShape.circle,
                ),
                child: const SizedBox.square(dimension: 7),
              ),
            ],
          ],
        ),
    ],
  );
}

class BadgeSyncBanner extends StatelessWidget {
  const BadgeSyncBanner({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroBadgeTheme.selected,
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.cloud_off_outlined,
                size: 17,
                color: NeuroBadgeTheme.primary,
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Chưa đồng bộ',
                style: TextStyle(
                  color: NeuroBadgeTheme.secondaryInk,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class BadgeLoadError extends StatelessWidget {
  const BadgeLoadError({required this.onRetry, super.key});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        'Chưa tải được huy hiệu.',
        textAlign: TextAlign.center,
        style: TextStyle(color: NeuroBadgeTheme.secondaryInk, fontSize: 15),
      ),
      TextButton(
        onPressed: onRetry,
        style: TextButton.styleFrom(
          minimumSize: const Size.square(NeuroBadgeTheme.touchSize),
          foregroundColor: NeuroBadgeTheme.primary,
        ),
        child: const Text('Thử lại'),
      ),
    ],
  );
}

class BadgeSkeletonLine extends StatelessWidget {
  const BadgeSkeletonLine(this.width, this.height, {super.key});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: NeuroBadgeTheme.track,
      borderRadius: BorderRadius.all(Radius.circular(4)),
    ),
    child: SizedBox(width: width, height: height),
  );
}
