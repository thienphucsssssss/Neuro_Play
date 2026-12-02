import 'package:material_ui/material_ui.dart';

import '../core/neuro_theme.dart';

class SudokuKeypad extends StatelessWidget {
  const SudokuKeypad({
    required this.digitsEnabled,
    required this.eraseEnabled,
    required this.onDigit,
    required this.onErase,
    this.enlarged = false,
    super.key,
  });

  final bool digitsEnabled;
  final bool eraseEnabled;
  final ValueChanged<int> onDigit;
  final VoidCallback onErase;
  final bool enlarged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      final columns = ((constraints.maxWidth + gap) / (NeuroTheme.touch + gap))
          .floor()
          .clamp(1, 5);
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var digit = 1; digit <= 9; digit++)
            SizedBox(
              width: width,
              height: NeuroTheme.touch,
              child: OutlinedButton(
                key: ValueKey(
                  '${enlarged ? 'enlarged' : 'sudoku'}-digit-$digit',
                ),
                style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: digitsEnabled ? () => onDigit(digit) : null,
                child: Text(
                  '$digit',
                  style: const TextStyle(
                    fontSize: 18,
                    fontFeatures: NeuroTheme.digits,
                  ),
                ),
              ),
            ),
          SizedBox(
            width: width,
            height: NeuroTheme.touch,
            child: Tooltip(
              message: 'Xóa số',
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: eraseEnabled ? onErase : null,
                child: const Icon(Icons.backspace_outlined, size: 18),
              ),
            ),
          ),
        ],
      );
    },
  );
}
