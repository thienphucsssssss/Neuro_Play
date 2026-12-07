import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'daily_sheet_header.dart';
import 'neuro_theme.dart';
import 'reward_chip.dart';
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
    backgroundColor: NeuroTheme.overlay,
    builder: (_) => RewardsPanel(controller: controller, details: true),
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
  late final AppLifecycleListener? _lifecycle;
  RewardClaim? _received;

  @override
  void initState() {
    super.initState();
    _lifecycle = widget.details
        ? AppLifecycleListener(
            onResume: () => unawaited(widget.controller.refresh()),
          )
        : null;
  }

  Future<void> _claim() async {
    final result = await widget.controller.claim();
    if (!mounted || result == null || result.awarded == 0) return;
    setState(() => _received = result);
    if (!MediaQuery.disableAnimationsOf(context)) _flame.forward(from: 0);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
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
      final received =
          _received?.status.localDate == state?.localDate &&
              state?.claimedToday == true
          ? _received
          : null;
      final flame = StreakFlame(
        progress: MediaQuery.disableAnimationsOf(context)
            ? const AlwaysStoppedAnimation(1)
            : _flame,
        active: (state?.streak ?? 0) > 0,
        milestone: (received?.bonusPoints ?? 0) > 0,
        size: widget.details ? 42 : 40,
      );
      final receipt = widget.details || received == null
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
      final status = [
        if (state == null && controller.busy)
          const LinearProgressIndicator(semanticsLabel: 'Đang tải điểm thưởng'),
        if (controller.error case final error?) ...[
          Semantics(
            liveRegion: true,
            child: Text(error, style: const TextStyle(color: NeuroTheme.error)),
          ),
          TextButton(
            onPressed: controller.busy ? null : controller.refresh,
            child: const Text('Tải lại điểm thưởng'),
          ),
        ],
      ];
      return widget.details
          ? _sheet(context, state, flame, received, status)
          : _compact(context, state, flame, receipt, status);
    },
  );

  Widget _sheet(
    BuildContext context,
    RewardStatus? state,
    Widget flame,
    RewardClaim? received,
    List<Widget> status,
  ) {
    final controller = widget.controller;
    final type = Theme.of(context).textTheme;
    final localDate = state?.localDate;
    final dayReceipt = state?.days
        .where((day) => day.claimed && day.date == localDate)
        .firstOrNull;
    final todayPoints = state == null || !state.claimedToday
        ? null
        : received?.awarded ??
              (dayReceipt == null
                  ? _dayPoints(state.streak)
                  : _baseDayPoints + dayReceipt.bonusPoints);
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: NeuroTheme.gutter),
            child: DailySheetHeader(
              title: 'Điểm danh',
              closeLabel: 'Đóng điểm danh',
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  if (state != null) ...[
                    _RewardSurface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              flame,
                              Expanded(
                                flex: 3,
                                child: Text(
                                  '${state.streak} ngày liên tiếp',
                                  style: type.titleMedium,
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('Số dư', style: type.bodyMedium),
                                    Text(
                                      '${controller.balance ?? state.balance} điểm',
                                      style: type.labelLarge?.copyWith(
                                        color: NeuroTheme.onPrimaryContainer,
                                        fontFeatures: NeuroTheme.digits,
                                      ),
                                      textAlign: TextAlign.end,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (todayPoints != null) ...[
                            const Divider(height: 1),
                            Semantics(
                              liveRegion: received != null,
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'Hôm nay đã nhận',
                                    style: type.labelLarge,
                                  ),
                                  RewardChip.points(todayPoints),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    _RewardCalendar(state: state),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Thưởng tiếp ở ngày ${state.nextBonusDay}',
                          style: type.titleSmall,
                        ),
                        RewardChip.points(_dayPoints(state.nextBonusDay)),
                      ],
                    ),
                  ],
                  ...status,
                ],
              ),
            ),
          ),
          _ClaimFooter(state: state, busy: controller.busy, onClaim: _claim),
        ],
      ),
    );
  }

  Widget _compact(
    BuildContext context,
    RewardStatus? state,
    Widget flame,
    Widget? receipt,
    List<Widget> status,
  ) {
    final controller = widget.controller;
    final type = Theme.of(context).textTheme;
    return _RewardSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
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
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Điểm danh', style: type.titleMedium),
                                  if (state != null)
                                    Text(
                                      '${state.streak} ngày · Số dư ${controller.balance ?? state.balance} điểm',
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
                            minimumSize: const Size.square(NeuroTheme.touch),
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
          ),
          ?receipt,
          ...status,
        ],
      ),
    );
  }
}

class _RewardSurface extends StatelessWidget {
  const _RewardSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: NeuroTheme.card,
      border: Border.all(color: NeuroTheme.rule),
      borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
    ),
    child: child,
  );
}

class _ClaimFooter extends StatefulWidget {
  const _ClaimFooter({
    required this.state,
    required this.busy,
    required this.onClaim,
  });

  final RewardStatus? state;
  final bool busy;
  final VoidCallback onClaim;

  @override
  State<_ClaimFooter> createState() => _ClaimFooterState();
}

class _ClaimFooterState extends State<_ClaimFooter> {
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(
      const Duration(seconds: 15),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final claimed = state?.claimedToday ?? false;
    final remaining = state?.nextCheckInAt.difference(DateTime.now());
    final open = remaining != null && remaining > Duration.zero;
    final canClaim = open && !claimed && !widget.busy;
    final minutes = open ? (remaining.inMilliseconds + 59999) ~/ 60000 : 0;
    final hours = minutes ~/ 60;
    final minutePart = minutes % 60;
    final countdown = hours > 0
        ? '$hours giờ $minutePart phút'
        : '$minutes phút';
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: NeuroTheme.overlay,
        border: Border(top: BorderSide(color: NeuroTheme.rule)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 5,
          children: [
            if (state != null)
              Text(
                open
                    ? 'Còn $countdown ${claimed ? 'đến lượt nhận tiếp' : 'để nhận hôm nay'}.'
                    : 'Đang chờ thông tin điểm danh ngày mới.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: NeuroTheme.muted),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                disabledBackgroundColor: claimed
                    ? NeuroTheme.successFill
                    : null,
                disabledForegroundColor: claimed ? NeuroTheme.success : null,
              ),
              onPressed: canClaim ? widget.onClaim : null,
              child: Text(
                claimed
                    ? 'Đã nhận'
                    : state == null
                    ? 'Nhận điểm'
                    : 'Nhận ${state.checkInPoints} điểm',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _baseDayPoints = 10;

int _dayPoints(int day) =>
    _baseDayPoints +
    (day == 3
        ? 15
        : day % 7 == 0
        ? 30
        : 0);

class _RewardCalendar extends StatelessWidget {
  const _RewardCalendar({required this.state});
  final RewardStatus state;

  @override
  Widget build(BuildContext context) {
    final current = state.streak + (state.claimedToday ? 0 : 1);
    final first = ((current - 1) ~/ 7) * 7 + 1;
    return LayoutBuilder(
      builder: (context, bounds) {
        const gap = 6.0;
        final tileWidth = (bounds.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var day = first; day < first + 7; day++)
              SizedBox(
                width: day % 7 == 0 ? bounds.maxWidth : tileWidth,
                child: _RewardTile(
                  day: day,
                  current: current,
                  streak: state.streak,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RewardTile extends StatelessWidget {
  const _RewardTile({
    required this.day,
    required this.current,
    required this.streak,
  });

  final int day;
  final int current;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final today = day == current;
    final taken = day <= streak;
    final wide = day % 7 == 0;
    final points = _dayPoints(day);
    final milestone = points > _baseDayPoints;
    final status = taken
        ? 'Đã nhận'
        : today
        ? 'Có thể nhận'
        : 'Sắp tới';
    final (foreground, background, outline) = switch ((
      taken,
      today,
      milestone,
    )) {
      (true, _, _) => (
        NeuroTheme.success,
        NeuroTheme.successFill,
        NeuroTheme.success,
      ),
      (_, true, _) => (
        NeuroTheme.onPrimaryContainer,
        NeuroTheme.primaryContainer,
        NeuroTheme.primary,
      ),
      (_, _, true) => (
        NeuroTheme.sliding,
        NeuroTheme.slidingFill,
        NeuroTheme.rule,
      ),
      _ => (NeuroTheme.muted, NeuroTheme.card, NeuroTheme.rule),
    };
    final label = Text(
      today ? 'Ngày $day · Hôm nay' : 'Ngày $day',
      style: wide ? type.labelLarge : type.labelMedium,
    );
    final value = Text(
      wide ? '+$points điểm' : '+$points',
      style: wide
          ? type.titleMedium?.copyWith(color: foreground)
          : type.titleSmall,
    );
    final mark = Icon(
      milestone
          ? Icons.card_giftcard
          : taken
          ? Icons.check_circle
          : today
          ? Icons.today_outlined
          : Icons.circle_outlined,
      size: wide ? 26 : 16,
      color: foreground,
    );
    final caption = Text(
      status,
      style: type.bodySmall?.copyWith(color: foreground),
    );
    return Semantics(
      label: 'Ngày $day, ${today ? 'hôm nay, ' : ''}$status, $points điểm',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
        decoration: BoxDecoration(
          color: background,
          border: Border.all(color: outline),
          borderRadius: BorderRadius.circular(NeuroTheme.controlRadius),
        ),
        alignment: Alignment.center,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          textAlign: TextAlign.center,
          child: wide
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    mark,
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [label, value, caption],
                      ),
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    label,
                    value,
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 3,
                      children: [mark, caption],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class StreakFlame extends StatelessWidget {
  const StreakFlame({
    required this.progress,
    required this.active,
    required this.milestone,
    required this.size,
    super.key,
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
