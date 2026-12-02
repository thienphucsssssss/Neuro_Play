import 'package:material_ui/material_ui.dart';

import '../core/neuro_theme.dart';
import 'elo_badge.dart';
import 'match_controller.dart';
import 'match_screen.dart';

class SudokuChallengeEntry extends StatelessWidget {
  const SudokuChallengeEntry({required this.controller, super.key});

  final MatchController controller;

  static String? notice(MatchController controller) {
    if (controller.active != null) return 'Có trận thách đấu đang chơi';
    final incoming = controller.incomingCount;
    return incoming > 0 ? '$incoming lời mời thách đấu' : null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, controller.auth]),
    builder: (context, _) {
      final text = Theme.of(context).textTheme;
      return Material(
        color: NeuroTheme.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
          side: const BorderSide(color: NeuroTheme.rule),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => MatchScreen(controller: controller),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              spacing: 12,
              children: [
                Container(
                  width: NeuroTheme.touch,
                  height: NeuroTheme.touch,
                  decoration: BoxDecoration(
                    color: NeuroTheme.sudokuFill,
                    borderRadius: BorderRadius.circular(
                      NeuroTheme.controlRadius,
                    ),
                  ),
                  child: const Icon(
                    Icons.groups_2_outlined,
                    color: NeuroTheme.sudoku,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text('Thách đấu 1 đấu 1', style: text.titleMedium),
                      Text(
                        notice(controller) ?? 'Giải cùng đề với bạn bè',
                        style: text.bodyMedium?.copyWith(
                          color: NeuroTheme.muted,
                        ),
                      ),
                      if (controller.auth.user case final user?)
                        EloBadge(rating: user.elo),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: NeuroTheme.muted,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
