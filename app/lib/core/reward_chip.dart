import 'package:material_ui/material_ui.dart';

import 'neuro_theme.dart';

class RewardChip extends StatelessWidget {
  const RewardChip.points(this.amount, {this.prominent = false, super.key})
    : _isXp = false;

  const RewardChip.xp(this.amount, {super.key})
    : _isXp = true,
      prominent = false;

  final int amount;
  final bool prominent;
  final bool _isXp;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _isXp ? NeuroTheme.primaryContainer : NeuroTheme.slidingFill,
        borderRadius: BorderRadius.circular(NeuroTheme.controlRadius),
      ),
      child: Text(
        '+$amount ${_isXp ? 'XP' : 'điểm'}',
        style: (prominent ? type.titleMedium : type.labelLarge)?.copyWith(
          color: _isXp ? NeuroTheme.onPrimaryContainer : NeuroTheme.sliding,
          fontFeatures: NeuroTheme.digits,
        ),
      ),
    );
  }
}
