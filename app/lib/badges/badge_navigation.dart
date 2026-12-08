import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/neuro_theme.dart';
import '../scores/profile_share.dart';
import 'badge_collection_screen.dart';
import 'badge_controller.dart';
import 'badge_detail_screen.dart';
import 'badge_icon.dart';
import 'badge_models.dart';

Future<String?> openBadgeCollection(
  BuildContext context,
  BadgeController controller,
) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    builder: (context) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) => BadgeCollectionScreen(
        snapshot: controller.snapshot,
        isLoading: controller.isLoading,
        isOffline: controller.isOffline,
        onRefresh: controller.refresh,
        onBadgeTap: (badge) async {
          final target = await openBadgeDetail(context, controller, badge);
          if (target != null && context.mounted) {
            Navigator.of(context).pop(target);
          }
        },
      ),
    ),
  ),
);

Future<String?> openBadgeDetail(
  BuildContext context,
  BadgeController controller,
  BadgeDefinition badge, {
  String backLabel = 'Tất cả huy hiệu',
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    builder: (context) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final progress = controller.snapshot!.progressFor(badge.id);
        return BadgeDetailScreen(
          badge: badge,
          progress: progress,
          backLabel: backLabel,
          onPlay: () => Navigator.of(context).pop(badge.ctaTarget),
          onShare: () {
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
              unawaited(
                showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  showDragHandle: true,
                  isScrollControlled: true,
                  builder: (_) =>
                      _ShareBadge(badge: badge, tier: progress.tier),
                ),
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Chia sẻ ảnh hỗ trợ trên Android.'),
                ),
              );
            }
          },
        );
      },
    ),
  ),
);

class _ShareBadge extends StatefulWidget {
  const _ShareBadge({required this.badge, required this.tier});

  final BadgeDefinition badge;
  final int tier;

  @override
  State<_ShareBadge> createState() => _ShareBadgeState();
}

class _ShareBadgeState extends State<_ShareBadge> {
  final _preview = GlobalKey();
  bool _busy = false;
  bool _failed = false;

  Future<void> _share() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await shareCapturedCard(_preview);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text('Chia sẻ huy hiệu', style: type.titleLarge),
            RepaintBoundary(
              key: _preview,
              child: ColoredBox(
                color: NeuroTheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    spacing: 8,
                    children: [
                      Text('Neuro Play', style: type.labelLarge),
                      BadgeIcon(
                        icon: widget.badge.icon,
                        tier: widget.tier,
                        size: 100,
                      ),
                      Text(
                        widget.badge.nameVi,
                        style: type.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      Text('Cấp Vàng', style: type.titleMedium),
                    ],
                  ),
                ),
              ),
            ),
            if (_failed) const Text('Không tạo được ảnh. Hãy thử lại.'),
            FilledButton(
              onPressed: _busy ? null : _share,
              child: Text(_busy ? 'Đang tạo ảnh…' : 'Chia sẻ ảnh'),
            ),
          ],
        ),
      ),
    );
  }
}
