import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'daily_progress.dart';
import 'neuro_theme.dart';

enum DailyMissionAction { sudoku, ranked }

Future<DailyMissionAction?> showDailyMissions(
  BuildContext context,
  DailyProgressController controller,
) => showModalBottomSheet<DailyMissionAction>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (sheetContext) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: DailyProgressSection(
        controller: controller,
        title: 'Nhiệm vụ hôm nay',
        header: Row(
          children: [
            Expanded(
              child: Text(
                'Nhiệm vụ hôm nay',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Đóng nhiệm vụ',
              onPressed: () => Navigator.pop(sheetContext),
              style: IconButton.styleFrom(
                minimumSize: const Size.square(NeuroTheme.touch),
              ),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        builder: (progress) => DailyMissions(
          progress: progress,
          onSudoku: () =>
              Navigator.pop(sheetContext, DailyMissionAction.sudoku),
          onRanked: () =>
              Navigator.pop(sheetContext, DailyMissionAction.ranked),
        ),
      ),
    ),
  ),
);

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
    super.key,
  });

  final DailyProgress progress;
  final VoidCallback onSudoku;
  final VoidCallback onRanked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final completed = progress.tasks
        .where((task) => task.completed >= task.target)
        .length;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(NeuroTheme.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              children: [
                Expanded(child: Text('Chuỗi chơi · ${progress.streak} ngày')),
                Semantics(
                  label:
                      'Đã hoàn thành $completed trên ${progress.tasks.length} nhiệm vụ',
                  excludeSemantics: true,
                  child: Text(
                    '$completed/${progress.tasks.length}',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            for (final task in progress.tasks)
              _MissionRow(
                task: task,
                onPlay: task.code == 'sudoku' ? onSudoku : onRanked,
              ),
          ],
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
    final sudoku = task.code == 'sudoku';
    final done = task.completed >= task.target;
    return ListTile(
      minTileHeight: NeuroTheme.touch,
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: sudoku
            ? NeuroTheme.primaryContainer
            : NeuroTheme.caroFill,
        foregroundColor: sudoku ? NeuroTheme.primary : NeuroTheme.caro,
        child: Icon(sudoku ? Icons.grid_on_rounded : Icons.extension_outlined),
      ),
      title: Text(
        sudoku
            ? 'Giải một ván Sudoku'
            : 'Hoàn thành một ván Xếp hình hoặc Caro',
      ),
      subtitle: Text(
        done
            ? 'Đã xong'
            : '${task.completed}/${task.target} · ${sudoku ? 'Chơi đơn' : 'Chế độ Xếp hạng'}',
      ),
      trailing: Icon(done ? Icons.check_circle_outline : Icons.chevron_right),
      onTap: done ? null : onPlay,
    );
  }
}

class PracticeBadges extends StatelessWidget {
  const PracticeBadges({required this.progress, super.key});

  final DailyProgress progress;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Text('Huy hiệu', style: Theme.of(context).textTheme.titleLarge),
      Text('Chuỗi chơi dài nhất · ${progress.longestStreak} ngày'),
      for (final badge in progress.badges)
        _BadgeTile(badge: badge, streak: progress.streak),
    ],
  );
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.streak});

  final PracticeBadge badge;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final (name, icon, condition) = switch (badge.code) {
      'first-day' => (
        'Bắt đầu luyện tập',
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
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        minTileHeight: NeuroTheme.touch,
        leading: CircleAvatar(
          backgroundColor: date == null
              ? color.surfaceContainerHighest
              : color.primaryContainer,
          foregroundColor: date == null
              ? color.onSurfaceVariant
              : color.onPrimaryContainer,
          child: Icon(icon),
        ),
        title: Text(name),
        subtitle: Text(
          date == null
              ? 'Chưa đạt · Kỷ lục ${badge.progress}/${badge.target} ngày'
              : 'Đã đạt',
        ),
        trailing: Icon(
          date == null ? Icons.lock_outline : Icons.check_circle_outline,
        ),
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
                Text(name, style: Theme.of(context).textTheme.titleLarge),
                Text(condition),
                Text(
                  date == null
                      ? 'Còn ${badge.target - streak} ngày đến mốc'
                      : 'Đạt ngày ${DateFormat('dd/MM/yyyy').format(DateTime.parse(date))}',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
