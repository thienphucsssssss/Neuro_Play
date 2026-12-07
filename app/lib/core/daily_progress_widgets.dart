import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'daily_progress.dart';
import 'daily_sheet_header.dart';
import 'neuro_theme.dart';
import 'reward_chip.dart';

enum DailyMissionAction { sudoku, ranked }

Future<DailyMissionAction?> showDailyMissions(
  BuildContext context,
  DailyProgressController controller,
) {
  unawaited(controller.refresh());
  return showModalBottomSheet<DailyMissionAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: NeuroTheme.overlay,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: DailyProgressSection(
          controller: controller,
          title: 'Nhiệm vụ hôm nay',
          header: const DailySheetHeader(
            title: 'Nhiệm vụ hôm nay',
            closeLabel: 'Đóng nhiệm vụ',
          ),
          builder: (progress) => DailyMissions(
            progress: progress,
            takeChestCelebration: controller.takeChestCelebration,
            onSudoku: () =>
                Navigator.pop(sheetContext, DailyMissionAction.sudoku),
            onRanked: () =>
                Navigator.pop(sheetContext, DailyMissionAction.ranked),
          ),
        ),
      ),
    ),
  );
}

class DailyProgressSection extends StatelessWidget {
  const DailyProgressSection({
    required this.controller,
    required this.title,
    required this.builder,
    this.header,
    super.key,
  });

  final DailyProgressController controller;
  final String title;
  final Widget Function(DailyProgress) builder;
  final Widget? header;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final progress = controller.progress;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          ?header,
          if (progress != null)
            builder(progress)
          else if (header == null)
            Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (controller.loading && progress == null)
            LinearProgressIndicator(semanticsLabel: 'Đang tải $title'),
          if (controller.failed) ...[
            Text(
              progress == null
                  ? 'Chưa tải được tiến độ.'
                  : 'Dữ liệu lúc ${_syncedLabel(progress.syncedAt)} (giờ Việt Nam).',
            ),
            OutlinedButton(
              onPressed: controller.loading ? null : controller.refresh,
              child: const Text('Tải lại tiến độ'),
            ),
          ],
        ],
      );
    },
  );

  String _syncedLabel(DateTime syncedAt) =>
      DateFormat('HH:mm · dd/MM/yyyy')
          .format(syncedAt.toUtc().add(const Duration(hours: 7)));
}

class DailyMissions extends StatelessWidget {
  const DailyMissions({
    required this.progress,
    required this.onSudoku,
    required this.onRanked,
    this.takeChestCelebration,
    super.key,
  });

  final DailyProgress progress;
  final VoidCallback onSudoku;
  final VoidCallback onRanked;
  final bool Function(String)? takeChestCelebration;

  @override
  Widget build(BuildContext context) {
    final completed = progress.completedTaskCount;
    final total = progress.tasks.length;
    final allDone = total > 0 && completed == total;
    final type = Theme.of(context).textTheme;
    final tasks = [
      ...progress.tasks.where((task) => task.completed < task.target),
      ...progress.tasks.where((task) => task.completed >= task.target),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Card(
          margin: EdgeInsets.zero,
          color: allDone ? NeuroTheme.successFill : NeuroTheme.card,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                if (allDone)
                  Semantics(
                    liveRegion: true,
                    child: Row(
                      spacing: 8,
                      children: [
                        const Icon(
                          Icons.celebration_rounded,
                          color: NeuroTheme.success,
                        ),
                        Expanded(
                          child: Text(
                            'Hoàn thành hết hôm nay',
                            style: type.titleMedium?.copyWith(
                              color: NeuroTheme.success,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Text(
                  '$completed/$total hoàn thành',
                  style: allDone
                      ? type.labelLarge?.copyWith(color: NeuroTheme.success)
                      : type.titleMedium,
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: total == 0 ? 0 : completed / total,
                    semanticsLabel: 'Tiến độ nhiệm vụ hôm nay',
                    minHeight: 6,
                    color: allDone ? NeuroTheme.success : null,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (progress.chestPoints > 0)
          _MissionChest(
            key: ValueKey(progress.localDate),
            progress: progress,
            allDone: allDone,
            takeCelebration: takeChestCelebration,
          ),
        for (final task in tasks)
          _MissionRow(
            task: task,
            onPlay: task.code == 'sudoku' ? onSudoku : onRanked,
          ),
      ],
    );
  }
}

class _MissionChest extends StatefulWidget {
  const _MissionChest({
    super.key,
    required this.progress,
    required this.allDone,
    required this.takeCelebration,
  });

  final DailyProgress progress;
  final bool allDone;
  final bool Function(String)? takeCelebration;

  @override
  State<_MissionChest> createState() => _MissionChestState();
}

class _MissionChestState extends State<_MissionChest>
    with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeCelebrate();
  }

  @override
  void didUpdateWidget(covariant _MissionChest oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeCelebrate();
  }

  void _maybeCelebrate() {
    if (!widget.progress.chestAwarded ||
        widget.takeCelebration?.call(widget.progress.localDate) != true) {
      return;
    }
    if (!MediaQuery.disableAnimationsOf(context)) _open.forward(from: 0);
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opened = widget.progress.chestAwarded;
    final type = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: opened,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: NeuroTheme.card,
          border: Border.all(color: NeuroTheme.sliding.withValues(alpha: .28)),
          borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            spacing: 10,
            children: [
              AnimatedBuilder(
                animation: _open,
                builder: (_, child) => Transform.scale(
                  scale:
                      1 +
                      0.26 *
                          Curves.easeInOut.transform(
                            1 - (2 * _open.value - 1).abs(),
                          ),
                  child: child,
                ),
                child: CircleAvatar(
                  radius: 22,
                  backgroundColor: NeuroTheme.slidingFill,
                  foregroundColor: NeuroTheme.sliding,
                  child: Icon(
                    opened
                        ? Icons.redeem_rounded
                        : Icons.card_giftcard_outlined,
                    size: 26,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      opened ? 'Rương đã mở' : 'Rương nhiệm vụ',
                      style: type.titleMedium?.copyWith(
                        color: NeuroTheme.sliding,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      opened
                          ? 'Điểm đã cộng vào số dư.'
                          : widget.allDone
                          ? 'Đang đồng bộ thưởng rương.'
                          : 'Hoàn thành mọi nhiệm vụ để mở rương.',
                      style: type.bodyMedium?.copyWith(color: NeuroTheme.ink),
                    ),
                  ],
                ),
              ),
              RewardChip.points(widget.progress.chestPoints, prominent: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _MissionRow extends StatelessWidget {
  const _MissionRow({required this.task, required this.onPlay});

  final DailyTask task;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sudoku = task.code == 'sudoku';
    final done = task.completed >= task.target;
    final title = sudoku
        ? 'Giải một ván Sudoku'
        : 'Hoàn thành một ván Xếp hình hoặc Caro';
    return Card(
      color: done ? NeuroTheme.related : NeuroTheme.card,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: 8,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: sudoku
                  ? NeuroTheme.primaryContainer
                  : NeuroTheme.caroFill,
              foregroundColor: sudoku ? NeuroTheme.primary : NeuroTheme.caro,
              child: Icon(
                sudoku ? Icons.grid_on_rounded : Icons.extension_outlined,
                size: 18,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: done ? NeuroTheme.muted : NeuroTheme.ink,
                    ),
                  ),
                  Text(
                    sudoku
                        ? 'Giải xong một đề Sudoku trong ứng dụng.'
                        : 'Xếp hình: giải xong bàn Xếp hạng.\n'
                              'Caro: chơi hết ván Xếp hạng với máy, '
                              'tính cả thắng, hòa hoặc thua.',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (task.rewardXp > 0 || task.rewardPoints > 0)
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        if (task.rewardXp > 0) RewardChip.xp(task.rewardXp),
                        if (task.rewardPoints > 0)
                          RewardChip.points(task.rewardPoints),
                      ],
                    ),
                  if (done && task.rewardPoints > 0 && !task.rewarded)
                    Text(
                      'Đang đồng bộ thưởng',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
            if (done)
              Column(
                children: [
                  const Icon(
                    Icons.check_circle,
                    color: NeuroTheme.success,
                    size: 23,
                  ),
                  Text(
                    'Đã xong',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: NeuroTheme.success,
                    ),
                  ),
                ],
              )
            else
              FilledButton(
                onPressed: onPlay,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(NeuroTheme.touch, NeuroTheme.touch),
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                ),
                child: const Text('Chơi'),
              ),
          ],
        ),
      ),
    );
  }
}

class PracticeBadges extends StatelessWidget {
  const PracticeBadges({
    required this.progress,
    this.showAll = false,
    super.key,
  });

  final DailyProgress progress;
  final bool showAll;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    if (showAll) {
      return LayoutBuilder(
        builder: (context, bounds) {
          const gap = 8.0;
          final columns = bounds.maxWidth >= 384 ? 3 : 2;
          final width = (bounds.maxWidth - (columns - 1) * gap) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final badge in progress.badges)
                SizedBox(
                  width: width,
                  child: _BadgeTile(badge: badge, streak: progress.streak),
                ),
            ],
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Row(
          children: [
            Expanded(child: Text('Huy hiệu', style: type.titleLarge)),
            if (progress.badges.isNotEmpty)
              TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('Tất cả huy hiệu')),
                      body: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          PracticeBadges(progress: progress, showAll: true),
                        ],
                      ),
                    ),
                  ),
                ),
                child: const Text('Xem tất cả'),
              ),
          ],
        ),
        if (progress.badges.isEmpty)
          const Text('Chơi một ván để bắt đầu bộ sưu tập.')
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: IntrinsicHeight(
              child: Row(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final badge in progress.badges.take(4))
                    SizedBox(
                      width: 116,
                      child: _BadgeTile(badge: badge, streak: progress.streak),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.streak});

  final PracticeBadge badge;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final (name, icon, condition) = switch (badge.code) {
      'first-day' => (
        'Khởi đầu',
        Icons.flag_outlined,
        'Hoàn thành ít nhất một nhiệm vụ trong ngày.',
      ),
      'streak-3' => (
        '3 ngày liên tiếp',
        Icons.local_fire_department_outlined,
        'Hoàn thành ít nhất một nhiệm vụ mỗi ngày trong 3 ngày liên tiếp.',
      ),
      _ => (
        '7 ngày liên tiếp',
        Icons.emoji_events_outlined,
        'Hoàn thành ít nhất một nhiệm vụ mỗi ngày trong 7 ngày liên tiếp.',
      ),
    };
    final date = badge.earnedOn;
    final achieved = date != null;
    final caption = achieved
        ? 'Đã đạt'
        : '${badge.progress}/${badge.target} ngày';
    final remaining = (badge.target - streak).clamp(0, badge.target);
    final (badgeFill, foreground) = !achieved
        ? (const Color(0xFFE9EBED), const Color(0xFF4C5159))
        : badge.code == 'first-day'
        ? (const Color(0xFFFFCB58), const Color(0xFF663D09))
        : (NeuroTheme.primaryPressed, NeuroTheme.onPrimary);
    return Material(
      color: NeuroTheme.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
        side: const BorderSide(color: NeuroTheme.rule),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          useSafeArea: true,
          builder: (context) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                Text(name, style: type.titleLarge),
                Text(condition),
                Text(
                  date == null
                      ? 'Còn $remaining ngày đến mốc'
                      : 'Đạt ngày ${DateFormat('dd/MM/yyyy').format(DateTime.parse(date))}',
                ),
              ],
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          child: Column(
            spacing: 7,
            children: [
              CircleAvatar(
                radius: 25,
                backgroundColor: badgeFill,
                foregroundColor: foreground,
                child: Icon(icon, size: 29),
              ),
              Text(name, textAlign: TextAlign.center, style: type.labelLarge),
              if (achieved)
                Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.center,
                  children: [
                    const Icon(
                      Icons.check_circle,
                      size: 14,
                      color: NeuroTheme.success,
                    ),
                    Text(
                      caption,
                      style: type.bodySmall?.copyWith(
                        color: NeuroTheme.success,
                      ),
                    ),
                  ],
                )
              else ...[
                Text(
                  caption,
                  style: type.bodyMedium?.copyWith(color: foreground),
                ),
                LinearProgressIndicator(
                  value: badge.target <= 0
                      ? 0
                      : (badge.progress / badge.target).clamp(0.0, 1.0),
                  semanticsLabel: 'Tiến độ $name',
                  color: NeuroTheme.muted,
                  backgroundColor: NeuroTheme.inset,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
