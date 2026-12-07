import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'neuro_theme.dart';
import 'rewards_api.dart';

Future<void> showRewardsSheet(
  BuildContext context,
  RewardsController controller,
) {
  unawaited(controller.refresh());
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: RewardsPanel(controller: controller, details: true),
    ),
  );
}

class RewardsPanel extends StatefulWidget {
  const RewardsPanel({
    required this.controller,
    this.details = false,
    super.key,
  });

  final RewardsController controller;
  final bool details;

  @override
  State<RewardsPanel> createState() => _RewardsPanelState();
}

class _RewardsPanelState extends State<RewardsPanel>
    with SingleTickerProviderStateMixin {
  late final _flame = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );
  RewardClaim? _received;

  Future<void> _claim() async {
    final result = await widget.controller.claim();
    if (!mounted || result == null || result.awarded == 0) return;
    setState(() => _received = result);
    if (!MediaQuery.disableAnimationsOf(context)) _flame.forward(from: 0);
  }

  @override
  void dispose() {
    _flame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final state = controller.status;
      final type = Theme.of(context).textTheme;
      final today = state?.localDate;
      final received =
          _received?.status.localDate == today && state?.claimedToday == true
          ? _received
          : null;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      final flame = _StreakFlame(
        progress: reduceMotion ? const AlwaysStoppedAnimation(1.0) : _flame,
        active: (state?.streak ?? 0) > 0,
        milestone: (received?.bonusPoints ?? 0) > 0,
        size: widget.details ? 58 : 40,
      );
      final receipt = received == null
          ? null
          : Semantics(
              liveRegion: true,
              child: Text(
                received.bonusPoints > 0
                    ? '+${received.awarded} điểm · Thưởng chuỗi +${received.bonusPoints}'
                    : '+${received.awarded} điểm thưởng',
                style: type.titleSmall?.copyWith(
                  color: NeuroTheme.onPrimaryContainer,
                ),
              ),
            );
      return DecoratedBox(
        decoration: BoxDecoration(
          color: NeuroTheme.card,
          border: Border.all(color: NeuroTheme.rule),
          borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
        ),
        child: Padding(
          padding: EdgeInsets.all(widget.details ? 16 : 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (!widget.details)
                Row(
                  spacing: 6,
                  children: [
                    Expanded(
                      child: Material(
                        color: Colors.transparent,
                        child: Tooltip(
                          message: 'Lịch điểm danh',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              NeuroTheme.controlRadius,
                            ),
                            onTap: () => showRewardsSheet(context, controller),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: NeuroTheme.touch,
                              ),
                              child: Row(
                                spacing: 8,
                                children: [
                                  flame,
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Điểm danh',
                                          style: type.titleMedium,
                                        ),
                                        if (state != null)
                                          Text(
                                            '${state.streak} ngày · ${controller.balance ?? state.balance} điểm thưởng',
                                            style: type.bodySmall,
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (state != null)
                      Flexible(
                        child: state.claimedToday
                            ? const Text('Đã nhận', textAlign: TextAlign.end)
                            : FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                                onPressed: controller.busy ? null : _claim,
                                child: Text(
                                  '+${state.checkInPoints} điểm',
                                  semanticsLabel:
                                      'Điểm danh, nhận ${state.checkInPoints} điểm',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                      ),
                  ],
                )
              else
                Row(
                  spacing: 12,
                  children: [
                    flame,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text('Điểm danh', style: type.titleLarge),
                          if (state != null)
                            Text(
                              '${state.streak} ngày liên tiếp',
                              style: type.titleMedium,
                            ),
                          if (controller.balance case final balance?)
                            Text(
                              'Điểm thưởng: $balance',
                              style: type.bodyMedium,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              if (widget.details && state != null) ...[
                _RewardCalendar(state: state),
                Text(
                  'Thưởng tiếp ở ngày ${state.nextBonusDay}',
                  style: type.bodySmall,
                ),

                if (state.claimedToday)
                  Text('Đã điểm danh hôm nay', style: type.labelLarge)
                else
                  FilledButton(
                    onPressed: controller.busy ? null : _claim,
                    child: Text('Điểm danh +${state.checkInPoints}'),
                  ),
                if (state.claimedToday)
                  const Text('Có thể nhận điểm tiếp lúc 00:00 giờ Việt Nam.'),
              ],
              ?receipt,
              if (state == null && controller.busy)
                const Text('Đang tải điểm thưởng…'),
              if (controller.error case final error?) ...[
                Text(error, style: const TextStyle(color: NeuroTheme.error)),
                TextButton(
                  onPressed: controller.refresh,
                  child: const Text('Tải lại điểm thưởng'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _RewardCalendar extends StatelessWidget {
  const _RewardCalendar({required this.state});
  final RewardStatus state;

  @override
  Widget build(BuildContext context) {
    final current = state.streak + (state.claimedToday ? 0 : 1);
    final first = ((current - 1) ~/ 7) * 7 + 1;
    final type = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, bounds) {
        final columns = bounds.maxWidth >= 520 ? 7 : 4;
        final tileWidth = (bounds.maxWidth - (columns - 1) * 8) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var day = first; day < first + 7; day++)
              Semantics(
                label:
                    'Ngày $day, ${day == current ? 'hôm nay, ' : ''}${day <= state.streak ? 'đã nhận' : 'chưa nhận'}',
                child: Container(
                  width: tileWidth,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: day == current
                        ? NeuroTheme.primaryContainer
                        : NeuroTheme.inset,
                    border: Border.all(
                      color: day == current
                          ? NeuroTheme.primary
                          : NeuroTheme.rule,
                    ),
                    borderRadius: BorderRadius.circular(
                      NeuroTheme.controlRadius,
                    ),
                  ),
                  child: Column(
                    spacing: 4,
                    children: [
                      Text(
                        'Ngày $day',
                        style: type.labelMedium,
                        textAlign: TextAlign.center,
                      ),
                      Icon(
                        day <= state.streak
                            ? Icons.check_circle
                            : day == 3 || day % 7 == 0
                            ? Icons.card_giftcard
                            : Icons.circle_outlined,
                        size: 18,
                        color: NeuroTheme.primary,
                      ),
                      Text(
                        day == 3
                            ? '+25'
                            : day % 7 == 0
                            ? '+40'
                            : '+10',
                        style: type.labelLarge,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StreakFlame extends StatelessWidget {
  const _StreakFlame({
    required this.progress,
    required this.active,
    required this.milestone,
    required this.size,
  });
  final double size;
  final Animation<double> progress;
  final bool active;
  final bool milestone;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: AnimatedBuilder(
        animation: progress,
        builder: (_, _) {
          final t = progress.value;
          final pulse = (1 - t) * math.sin(t * 2 * math.pi).abs();
          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (t < 1)
                for (var i = 0; i < 5; i++)
                  Transform.translate(
                    offset: Offset(
                      math.cos(i * math.pi / 4) * (22 + t * 14),
                      -math.sin(i * math.pi / 4) * (23 + t * 14) - 4,
                    ),
                    child: Icon(
                      Icons.auto_awesome,
                      size: milestone ? 12 : 8,
                      color: const Color(0xFFFA8C3D).withValues(alpha: 1 - t),
                    ),
                  ),
              Transform.scale(
                scale: 1 + pulse * (milestone ? .26 : .16),
                child: Container(
                  width: size - 4,
                  height: size - 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? const Color(0xFFFDE7CC) : NeuroTheme.inset,
                    boxShadow: [
                      if (milestone && pulse > 0)
                        BoxShadow(
                          color: const Color(0xFFFFAE42)
                              .withValues(alpha: pulse),
                          blurRadius: 22,
                        ),
                    ],
                  ),
                  child: Icon(
                    Icons.local_fire_department_rounded,
                    size: size * .58,
                    color: active ? const Color(0xFFBD3B0D) : NeuroTheme.muted,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
