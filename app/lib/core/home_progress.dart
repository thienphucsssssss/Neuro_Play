import 'package:material_ui/material_ui.dart';

import 'neuro_theme.dart';
import 'practice_progress.dart';
import 'rewards_api.dart';
import 'rewards_panel.dart';

class HomeProgress extends StatelessWidget {
  const HomeProgress({
    required this.today,
    required this.practice,
    required this.missionXp,
    this.badgeXp = 0,
    this.weekPlayedDates = const {},
    this.rewards,
    this.onCheckIn,
    super.key,
  });

  final DateTime today;
  final PracticeProgress? practice;
  final int? missionXp;
  final int badgeXp;
  final Set<DateTime> weekPlayedDates;
  final RewardsController? rewards;
  final VoidCallback? onCheckIn;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final progress = practice;
    final status = rewards?.status;
    final claimed = status?.claimedToday ?? false;
    final pending = status != null && !claimed;
    final streak = status?.streak;
    final base =
        progress ?? (badgeXp > 0 ? const PracticeProgress.empty() : null);
    final experience = base?.experience(
      missionXp: missionXp ?? 0,
      badgeXp: badgeXp,
    );
    final level = experience?.level;
    final levelXp = experience?.levelXp;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NeuroTheme.card,
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
        border: Border.all(color: NeuroTheme.rule),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                StreakFlame(
                  progress: const AlwaysStoppedAnimation(1),
                  active: (streak ?? 0) > 0,
                  milestone: false,
                  size: 48,
                ),
                Expanded(
                  child: Semantics(
                    label: streak == null
                        ? null
                        : 'Chuỗi điểm danh $streak ngày',
                    excludeSemantics: streak != null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (streak != null)
                          Wrap(
                            spacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('$streak', style: NeuroTheme.score),
                              Text('ngày', style: type.titleMedium),
                            ],
                          ),
                        Text('Chuỗi điểm danh', style: type.labelLarge),
                      ],
                    ),
                  ),
                ),
                if (rewards case final controller?)
                  Tooltip(
                    message: 'Lịch điểm danh',
                    child: TextButton.icon(
                      onPressed:
                          onCheckIn ??
                          () => showRewardsSheet(context, controller),
                      iconAlignment: IconAlignment.start,
                      icon: Icon(
                        claimed
                            ? Icons.check_rounded
                            : pending
                            ? Icons.circle
                            : Icons.calendar_today_outlined,
                        size: pending ? 8 : 15,
                      ),
                      label: Text(claimed ? 'Đã nhận' : 'Điểm danh'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        foregroundColor: claimed
                            ? NeuroTheme.success
                            : pending
                            ? NeuroTheme.error
                            : NeuroTheme.onPrimaryContainer,
                        backgroundColor: claimed
                            ? NeuroTheme.successFill
                            : pending
                            ? NeuroTheme.errorFill
                            : NeuroTheme.primaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
            if (level != null && levelXp != null) ...[
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text('Cấp $level', style: type.titleMedium),
                  Text(
                    '$levelXp / ${PracticeProgress.xpPerLevel} XP',
                    style: type.labelLarge?.copyWith(
                      color: NeuroTheme.onPrimaryContainer,
                      fontFeatures: NeuroTheme.digits,
                    ),
                  ),
                ],
              ),
              LinearProgressIndicator(
                value: levelXp / PracticeProgress.xpPerLevel,
                minHeight: 7,
                borderRadius: BorderRadius.circular(7),
                color: NeuroTheme.primary,
                backgroundColor: NeuroTheme.primaryContainer,
                semanticsLabel: 'Tiến độ cấp $level',
              ),
              const Divider(height: 1),
              Text('Luyện tuần này', style: type.labelLarge),
            ],
            if (progress != null || weekPlayedDates.isNotEmpty)
              _HomeWeek(
                progress: progress,
                today: today,
                weekPlayedDates: weekPlayedDates,
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeWeek extends StatelessWidget {
  const _HomeWeek({
    required this.progress,
    required this.today,
    required this.weekPlayedDates,
  });

  final PracticeProgress? progress;
  final DateTime today;
  final Set<DateTime> weekPlayedDates;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 4,
    children: [
      for (final date in PracticeProgress.weekOf(today))
        Expanded(
          child: _WeekDay(
            date: date,
            today: today,
            done:
                weekPlayedDates.contains(date) ||
                (progress?.practicedOn(date) ?? false),
          ),
        ),
    ],
  );
}

class _WeekDay extends StatelessWidget {
  const _WeekDay({required this.date, required this.today, required this.done});

  final DateTime date;
  final DateTime today;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final current = DateUtils.isSameDay(date, today);
    final past = date.isBefore(today);
    final (icon, color, background, description) = switch ((
      done,
      current,
      past,
    )) {
      (true, _, _) => (
        Icons.check_rounded,
        NeuroTheme.success,
        NeuroTheme.successFill,
        'đã chơi',
      ),
      (_, true, _) => (
        Icons.radio_button_checked_rounded,
        NeuroTheme.primary,
        NeuroTheme.primaryContainer,
        'chưa chơi',
      ),
      (_, _, true) => (
        Icons.remove_rounded,
        NeuroTheme.error,
        NeuroTheme.errorFill,
        'bỏ lỡ',
      ),
      _ => (Icons.circle, NeuroTheme.muted, NeuroTheme.surface, 'sắp tới'),
    };
    final sunday = date.weekday == DateTime.sunday;
    final weekday = date.weekday + 1;
    final dayName = sunday ? 'Chủ nhật' : 'Thứ $weekday';
    return Semantics(
      label: '$dayName, ${current ? 'hôm nay, ' : ''}$description',
      excludeSemantics: true,
      child: Column(
        spacing: 3,
        children: [
          SizedBox(
            height: 34,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: background,
                border: Border.all(
                  color: current
                      ? NeuroTheme.primary
                      : color.withValues(alpha: .22),
                  width: current ? 2 : 1,
                ),
              ),
              child: Icon(
                icon,
                size: icon == Icons.circle ? 8 : 22,
                color: color,
              ),
            ),
          ),
          SizedBox(
            height: 22,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                sunday ? 'CN' : 'T$weekday',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
