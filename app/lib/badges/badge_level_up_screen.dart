import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'badge_icon.dart';
import 'badge_models.dart';
import 'badge_theme.dart';
import 'badge_widgets.dart';

class BadgeLevelUpScreen extends StatefulWidget {
  const BadgeLevelUpScreen({
    required this.badge,
    required this.award,
    required this.onClaim,
    required this.onDefer,
    required this.onViewBadge,
    super.key,
  });

  final BadgeDefinition badge;
  final BadgePendingAward award;
  final Future<bool> Function() onClaim;
  final Future<void> Function() onDefer;
  final Future<void> Function() onViewBadge;

  @override
  State<BadgeLevelUpScreen> createState() => _BadgeLevelUpScreenState();
}

class _BadgeLevelUpScreenState extends State<BadgeLevelUpScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _claim() async {
    if (_busy) return;
    _startAction();
    try {
      if (await widget.onClaim()) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
    } on Exception {
      // Leave the event available for retry.
    }
    _finishAction('Chưa nhận được thưởng. Vui lòng thử lại.');
  }

  Future<void> _defer() async {
    if (_busy) return;
    _startAction();
    try {
      await widget.onDefer();
      if (mounted) Navigator.of(context).pop();
    } on Exception {
      _finishAction('Chưa lưu được yêu cầu nhận thưởng. Vui lòng thử lại.');
    }
  }

  Future<void> _view() async {
    if (_busy) return;
    _startAction();
    try {
      await widget.onViewBadge();
      _finishAction();
    } on Exception {
      _finishAction('Chưa mở được huy hiệu. Vui lòng thử lại.');
    }
  }

  void _startAction() => setState(() {
    _busy = true;
    _error = null;
  });

  void _finishAction([String? error]) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final badge = widget.badge;
    final award = widget.award;
    final goal = '${badgeTarget(badge, award.tier)} ${badge.unit}'.trimRight();
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_defer());
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: NeuroBadgeTheme.ink,
          body: _CelebrationBackdrop(
            child: SafeArea(
              minimum: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          constraints: const BoxConstraints(
                            minHeight: 48,
                            minWidth: 48,
                          ),
                          color: NeuroBadgeTheme.celebrationText,
                          tooltip: 'Quay lại',
                          onPressed: _busy ? null : _defer,
                          icon: const Icon(Icons.arrow_back),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    0,
                                    12,
                                    0,
                                    14,
                                  ),
                                  child: Column(
                                    children: [
                                      const Text(
                                        'LÊN CẤP HUY HIỆU',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color:
                                              NeuroBadgeTheme.celebrationGold,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                          letterSpacing: 1.6,
                                        ),
                                      ),
                                      const SizedBox(height: 15),
                                      _CelebrationEmblem(
                                        icon: badge.icon,
                                        tier: award.tier,
                                      ),
                                      const SizedBox(height: 12),
                                      Semantics(
                                        header: true,
                                        child: Text(
                                          badge.nameVi,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: NeuroBadgeTheme.card,
                                            fontSize: 32,
                                            fontWeight: FontWeight.w800,
                                            height: 1.12,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        '${badgeTierLabel(award.previousTier)} → ${badgeTierLabel(award.tier)}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color:
                                              NeuroBadgeTheme.celebrationGold,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        '${badge.descriptionVi}\nMốc đã đạt · $goal',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color:
                                              NeuroBadgeTheme.celebrationText,
                                          fontSize: 16,
                                          height: 1.4,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        alignment: WrapAlignment.center,
                                        children: [
                                          _RewardChip(
                                            icon: Icons.bolt_outlined,
                                            label:
                                                '+${badgeNumber(award.xp)} XP',
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (_error case final error?)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      error,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: NeuroBadgeTheme.celebrationText,
                                      ),
                                    ),
                                  ),
                                ),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        NeuroBadgeTheme.celebrationGold,
                                    foregroundColor: NeuroBadgeTheme.ink,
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
                                  onPressed: _busy ? null : _claim,
                                  child: const Text('Nhận thưởng'),
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor:
                                      NeuroBadgeTheme.celebrationText,
                                  minimumSize: const Size(48, 48),
                                  textStyle: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onPressed: _busy ? null : _view,
                                child: const Text('Xem huy hiệu'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CelebrationBackdrop extends StatelessWidget {
  const _CelebrationBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [NeuroBadgeTheme.secondaryInk, NeuroBadgeTheme.ink],
      ),
    ),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.38),
          radius: 1.1,
          colors: [
            NeuroBadgeTheme.celebrationLight,
            NeuroBadgeTheme.celebration,
            Colors.transparent,
          ],
          stops: [0, 0.48, 1],
        ),
      ),
      child: child,
    ),
  );
}

class _CelebrationEmblem extends StatefulWidget {
  const _CelebrationEmblem({required this.icon, required this.tier});

  final String icon;
  final int tier;

  @override
  State<_CelebrationEmblem> createState() => _CelebrationEmblemState();
}

class _CelebrationEmblemState extends State<_CelebrationEmblem>
    with TickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
    animationBehavior: AnimationBehavior.preserve,
  );
  late final _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  bool? _reducedMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    final previous = _reducedMotion;
    if (reduced == previous) return;
    _reducedMotion = reduced;
    if (previous == null) {
      _entrance.duration = Duration(milliseconds: reduced ? 160 : 450);
      unawaited(_entrance.forward());
      if (!reduced) {
        unawaited(HapticFeedback.lightImpact());
        unawaited(_shine.forward());
      }
    } else if (reduced) {
      _entrance.value = 1;
      _shine.value = 0;
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 246,
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_entrance, _shine]),
        child: Center(
          child: BadgeIcon(icon: widget.icon, tier: widget.tier, size: 190),
        ),
        builder: (context, child) {
          final reduce = _reducedMotion == true;
          final alpha = reduce
              ? 0.52
              : 0.52 + 0.16 * (1 - (_shine.value * 2 - 1).abs());
          return DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  NeuroBadgeTheme.celebrationGold.withValues(alpha: alpha),
                  NeuroBadgeTheme.celebrationGold.withValues(
                    alpha: alpha * 0.7,
                  ),
                  Colors.transparent,
                ],
                stops: const [0, 0.65, 1],
              ),
            ),
            child: reduce
                ? Opacity(opacity: _entrance.value, child: child)
                : Transform.scale(
                    scale:
                        0.6 +
                        0.4 * Curves.easeOutBack.transform(_entrance.value),
                    child: child,
                  ),
          );
        },
      ),
    ),
  );
}

class _RewardChip extends StatelessWidget {
  const _RewardChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: NeuroBadgeTheme.card,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: 17, color: NeuroBadgeTheme.primary),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                color: NeuroBadgeTheme.ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
