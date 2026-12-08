import 'package:material_ui/material_ui.dart';

import 'badge_icon.dart';
import 'badge_models.dart';

class BadgeShowcaseStrip extends StatelessWidget {
  const BadgeShowcaseStrip({
    required this.badges,
    this.iconSize = 24,
    this.alignment = Alignment.centerLeft,
    super.key,
  });

  final List<BadgeShowcaseEntry> badges;
  final double iconSize;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty) return const SizedBox.shrink();
    final names = badges
        .map((badge) => '${badge.nameVi}, cấp ${badgeTierLabel(badge.tier)}')
        .join('; ');
    return Align(
      alignment: alignment,
      child: Semantics(
        container: true,
        button: true,
        label: 'Huy hiệu trưng bày. $names',
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              useSafeArea: true,
              showDragHandle: true,
              isScrollControlled: true,
              builder: (context) => SafeArea(
                top: false,
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Text(
                      'Huy hiệu trưng bày',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    for (final badge in badges)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: BadgeIcon(
                          icon: badge.icon,
                          tier: badge.tier,
                          size: 40,
                        ),
                        title: Text(badge.nameVi),
                        subtitle: Text('Cấp ${badgeTierLabel(badge.tier)}'),
                      ),
                  ],
                ),
              ),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: 48,
                minHeight: iconSize < 24 ? 40 : 48,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  for (final badge in badges)
                    BadgeIcon(
                      icon: badge.icon,
                      tier: badge.tier,
                      size: iconSize,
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
