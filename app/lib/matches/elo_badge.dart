import 'package:material_ui/material_ui.dart';

import '../core/neuro_theme.dart';

class EloBadge extends StatelessWidget {
  const EloBadge({required this.rating, super.key});

  final int rating;

  @override
  Widget build(BuildContext context) => _RatingPill(
    text: 'ELO $rating',
    color: NeuroTheme.onPrimaryContainer,
    background: NeuroTheme.primaryContainer,
  );
}

class EloDeltaBadge extends StatelessWidget {
  const EloDeltaBadge({required this.delta, super.key});

  final int delta;

  Color get color => delta > 0
      ? NeuroTheme.success
      : delta < 0
      ? NeuroTheme.error
      : NeuroTheme.muted;

  @override
  Widget build(BuildContext context) => Semantics(
    label: delta == 0
        ? 'ELO giữ nguyên'
        : delta > 0
        ? 'Tăng $delta ELO'
        : 'Giảm ${delta.abs()} ELO',
    excludeSemantics: true,
    child: _RatingPill(
      text: delta > 0
          ? '+$delta'
          : delta < 0
          ? '−${delta.abs()}'
          : '0',
      color: color,
      background: delta > 0
          ? NeuroTheme.successFill
          : delta < 0
          ? NeuroTheme.errorFill
          : NeuroTheme.inset,
    ),
  );
}

class _RatingPill extends StatelessWidget {
  const _RatingPill({
    required this.text,
    required this.color,
    required this.background,
  });

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(NeuroTheme.controlRadius),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: color, fontFeatures: NeuroTheme.digits),
      ),
    ),
  );
}
