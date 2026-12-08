import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/neuro_theme.dart';
import 'profile_api.dart';

class ProfileWeek extends StatelessWidget {
  const ProfileWeek({
    required this.details,
    required this.onEditGoal,
    this.now,
    super.key,
  });

  final ProfileDetails details;
  final VoidCallback onEditGoal;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final rounds = details.weeklyRounds;
    final goal = details.weeklyGoal;
    final reached = goal != null && rounds >= goal;
    final remaining = goal == null ? null : goal - rounds;
    final today =
        ((now ?? DateTime.now()).millisecondsSinceEpoch -
            details.weekStart.millisecondsSinceEpoch) ~/
        Duration.millisecondsPerDay;
    final start = details.weekStart.add(const Duration(hours: 7));
    final end = start.add(const Duration(days: 6));
    final date = DateFormat('dd/MM');
    final number = NumberFormat.decimalPattern('vi');
    final duration = Duration(seconds: details.weeklyPracticeSeconds);
    final minutes = duration.inMinutes % 60;
    final time = duration.inHours > 0
        ? '${duration.inHours} giờ $minutes phút'
        : minutes > 0
        ? '$minutes phút'
        : duration.inSeconds > 0
        ? '${duration.inSeconds} giây'
        : '0 phút';
    final dailyGoal = goal == null ? null : goal / 7;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Row(
          children: [
            Expanded(child: Text('Tiến độ tuần', style: type.titleLarge)),
            if (goal != null)
              IconButton(
                tooltip: 'Đổi mục tiêu',
                constraints: const BoxConstraints.tightFor(
                  width: NeuroTheme.touch,
                  height: NeuroTheme.touch,
                ),
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: onEditGoal,
              ),
          ],
        ),
        Card(
          color: NeuroTheme.card,
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text(
                  '${date.format(start)} – ${date.format(end)}',
                  style: type.bodyMedium,
                ),
                Text(
                  goal == null
                      ? '${number.format(rounds)} ván'
                      : '${number.format(rounds)} / $goal ván',
                  style: NeuroTheme.score.copyWith(color: NeuroTheme.ink),
                ),
                if (goal != null) ...[
                  LinearProgressIndicator(
                    value: math.min(1.0, rounds / goal),
                    minHeight: 7,
                    borderRadius: BorderRadius.circular(8),
                    color: reached ? NeuroTheme.success : NeuroTheme.outline,
                    backgroundColor: reached
                        ? NeuroTheme.successFill
                        : NeuroTheme.inset,
                    semanticsLabel: 'Đã chơi $rounds trên $goal ván mục tiêu',
                  ),
                  if (reached)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: NeuroTheme.successFill,
                        borderRadius: BorderRadius.circular(
                          NeuroTheme.controlRadius,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 7,
                          horizontal: 9,
                        ),
                        child: Row(
                          spacing: 6,
                          children: [
                            const Icon(
                              Icons.check_circle,
                              size: 19,
                              color: NeuroTheme.success,
                            ),
                            Expanded(
                              child: Text(
                                'Đã đạt mục tiêu tuần',
                                style: type.labelLarge?.copyWith(
                                  color: NeuroTheme.success,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Text(
                      'Còn ${number.format(remaining)} ván nữa là đạt mục tiêu.',
                      style: type.bodyMedium,
                    ),
                ] else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: onEditGoal,
                      icon: const Icon(Icons.flag_outlined, size: 18),
                      label: const Text('Đặt mục tiêu'),
                    ),
                  ),
                if (rounds == 0)
                  Text(
                    'Chưa có ván đã lưu trong tuần này.',
                    style: type.bodyMedium,
                  ),
                _WeekChart(
                  rounds: details.roundsByDay,
                  today: today,
                  dailyGoal: dailyGoal,
                ),
                if (dailyGoal != null)
                  Row(
                    spacing: 6,
                    children: [
                      const SizedBox(
                        width: 21,
                        height: 2,
                        child: CustomPaint(painter: _GoalLine()),
                      ),
                      Expanded(
                        child: Text(
                          'Mốc mỗi ngày · ${NumberFormat('0.#', 'vi').format(dailyGoal)} ván',
                          style: type.bodyMedium?.copyWith(
                            color: NeuroTheme.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                const Divider(height: 8),
                Row(
                  spacing: 6,
                  children: [
                    const Icon(
                      Icons.schedule,
                      size: 18,
                      color: NeuroTheme.muted,
                    ),
                    Expanded(
                      child: Text(
                        'Thời gian chơi tuần này · $time',
                        style: type.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WeekChart extends StatelessWidget {
  const _WeekChart({
    required this.rounds,
    required this.today,
    required this.dailyGoal,
  });

  final List<int> rounds;
  final int today;
  final double? dailyGoal;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final max = math.max(
      rounds.reduce(math.max).toDouble(),
      (dailyGoal ?? 0) * 1.2,
    );
    final scale = math.max(1.0, max);
    const plotHeight = 62.0;
    final valueHeight = MediaQuery.textScalerOf(context).scale(16) + 3;
    const days = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
    final number = NumberFormat.decimalPattern('vi');

    return Stack(
      children: [
        if (dailyGoal case final daily?)
          Positioned(
            left: 0,
            right: 0,
            top:
                valueHeight +
                math.min(plotHeight - 1, plotHeight * (1 - daily / scale)),
            height: 1,
            child: const CustomPaint(painter: _GoalLine()),
          ),
        Row(
          spacing: 3,
          children: [
            for (final (index, count) in rounds.indexed)
              Expanded(
                child: Semantics(
                  container: true,
                  excludeSemantics: true,
                  label: [
                    index == 6 ? 'Chủ nhật' : 'Thứ ${index + 2}',
                    if (index == today) 'Hôm nay',
                    if (index > today)
                      'Sắp tới'
                    else if (count == 0 && index < today)
                      'Chưa chơi'
                    else
                      '$count ván',
                  ].join(', '),
                  child: Column(
                    spacing: 4,
                    children: [
                      SizedBox(
                        height: valueHeight + plotHeight,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (count > 0)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: plotHeight * count / scale,
                                height: valueHeight,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    number.format(count),
                                    style: type.labelLarge,
                                  ),
                                ),
                              ),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: count > 0
                                  ? FractionallySizedBox(
                                      widthFactor: .66,
                                      child: Container(
                                        height: plotHeight * count / scale,
                                        decoration: BoxDecoration(
                                          color: index == today
                                              ? NeuroTheme.primary
                                              : NeuroTheme.outline,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                      ),
                                    )
                                  : index < today
                                  ? Container(
                                      width: 12,
                                      height: 2,
                                      color: NeuroTheme.outline,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: index == today
                              ? NeuroTheme.primaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(
                            NeuroTheme.controlRadius,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 2,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              days[index],
                              style: type.labelMedium?.copyWith(
                                color: index == today
                                    ? NeuroTheme.onPrimaryContainer
                                    : index > today
                                    ? NeuroTheme.muted
                                    : NeuroTheme.ink,
                                fontWeight: index == today
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _GoalLine extends CustomPainter {
  const _GoalLine();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = NeuroTheme.outline;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(math.min(x + 4, size.width), size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GoalLine oldDelegate) => false;
}

class ProfileGoalSheet extends StatefulWidget {
  const ProfileGoalSheet({this.goal, required this.save, super.key});
  final int? goal;
  final Future<void> Function(int) save;

  @override
  State<ProfileGoalSheet> createState() => _ProfileGoalSheetState();
}

class _ProfileGoalSheetState extends State<ProfileGoalSheet> {
  final _form = GlobalKey<FormState>();
  late final _goal = TextEditingController(text: '${widget.goal}');
  bool _busy = false;
  String? _failure;

  @override
  void dispose() {
    _goal.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await widget.save(int.parse(_goal.text.trim()));
      if (mounted) Navigator.pop(context);
    } on Exception {
      if (mounted) {
        setState(() => _failure = 'Chưa lưu được mục tiêu. Hãy thử lại.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                'Mục tiêu tuần',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              TextFormField(
                controller: _goal,
                keyboardType: TextInputType.number,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'Số ván mỗi tuần',
                  hintText: 'Ví dụ 5',
                ),
                validator: (value) {
                  final goal = int.tryParse(value?.trim() ?? '');
                  return goal == null || goal < 1 || goal > 99
                      ? 'Nhập từ 1 đến 99 ván.'
                      : null;
                },
              ),
              if (_failure case final failure?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    failure,
                    style: const TextStyle(color: NeuroTheme.error),
                  ),
                ),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Đang lưu…' : 'Lưu mục tiêu'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
