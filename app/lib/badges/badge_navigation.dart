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

Future<void> chooseBadgeFrame(
  BuildContext context,
  BadgeController controller,
) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _FramePicker(controller: controller),
);

class _FramePicker extends StatefulWidget {
  const _FramePicker({required this.controller});

  final BadgeController controller;

  @override
  State<_FramePicker> createState() => _FramePickerState();
}

class _FramePickerState extends State<_FramePicker> {
  bool _saving = false;

  Future<void> _equip(String? badgeId) async {
    setState(() => _saving = true);
    final saved = await widget.controller.equipFrame(badgeId);
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa đổi được khung. Hãy thử lại.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.controller.snapshot;
    final selected = widget.controller.equippedFrameId;
    final frames = [
      for (final badge in snapshot?.enabledCatalog ?? const <BadgeDefinition>[])
        if (snapshot!.progressFor(badge.id).claimedTiers.contains(3)) badge,
    ];
    return SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text('Khung avatar', style: Theme.of(context).textTheme.titleLarge),
          if (frames.isEmpty) const Text('Nhận một huy hiệu Vàng để mở khung.'),
          ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: const Text('Không đeo khung'),
            trailing: selected == null ? const Icon(Icons.check) : null,
            enabled: !_saving && selected != null,
            onTap: () => _equip(null),
          ),
          for (final badge in frames)
            ListTile(
              leading: BadgeIcon(icon: badge.icon, tier: 3, size: 44),
              title: Text(badge.nameVi),
              trailing: selected == badge.id ? const Icon(Icons.check) : null,
              enabled: !_saving && selected != badge.id,
              onTap: () => _equip(badge.id),
            ),
        ],
      ),
    );
  }
}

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
