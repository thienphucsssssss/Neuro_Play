import 'package:material_ui/material_ui.dart';

import '../../core/neuro_theme.dart';
import 'scan_orientation.dart';

IconData scanTurnIcon(CubeScanTurn move) => switch (move) {
  CubeScanTurn.left => Icons.arrow_back_rounded,
  CubeScanTurn.right => Icons.arrow_forward_rounded,
  CubeScanTurn.up => Icons.arrow_upward_rounded,
  CubeScanTurn.down => Icons.arrow_downward_rounded,
};

class ScanTurnOverlay extends StatelessWidget {
  const ScanTurnOverlay({
    required this.move,
    required this.animation,
    super.key,
  });

  final CubeScanTurn move;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: NeuroTheme.ink.withValues(alpha: .8),
            border: Border.all(color: Colors.white70),
            borderRadius: BorderRadius.circular(12),
          ),
          child: SizedBox.square(
            dimension: 52,
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, child) {
                final reduce = MediaQuery.disableAnimationsOf(context);
                final progress = animation.value;
                final distance = reduce
                    ? 0.0
                    : (Curves.easeInOut.transform(progress) - .5) * 16;
                final opacity = reduce
                    ? 1.0
                    : ((1 - progress) * 5).clamp(.10, 1.0);
                final offset = switch (move) {
                  CubeScanTurn.left => Offset(-distance, 0),
                  CubeScanTurn.right => Offset(distance, 0),
                  CubeScanTurn.up => Offset(0, -distance),
                  CubeScanTurn.down => Offset(0, distance),
                };
                return Center(
                  child: Transform.translate(
                    offset: offset,
                    child: Opacity(opacity: opacity, child: child),
                  ),
                );
              },
              child: Icon(scanTurnIcon(move), color: Colors.white, size: 32),
            ),
          ),
        ),
      ),
    ),
  );
}
