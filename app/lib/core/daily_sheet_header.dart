import 'package:material_ui/material_ui.dart';

import 'neuro_theme.dart';

class DailySheetHeader extends StatelessWidget {
  const DailySheetHeader({
    required this.title,
    required this.closeLabel,
    super.key,
  });

  final String title;
  final String closeLabel;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
        ),
      ),
      IconButton(
        tooltip: closeLabel,
        onPressed: () => Navigator.of(context).pop(),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(NeuroTheme.touch),
        ),
        icon: const Icon(Icons.close),
      ),
    ],
  );
}
