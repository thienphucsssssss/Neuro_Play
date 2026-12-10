import 'package:material_ui/material_ui.dart';

import 'cube.dart';

class CubeSwipeInstructions extends StatelessWidget {
  const CubeSwipeInstructions({super.key});

  @override
  Widget build(BuildContext context) => const Text(
    'Chạm vào khối và vuốt để xoay hàng hoặc cột. '
    'Kéo vùng trống để đổi góc nhìn.',
  );
}

class CubeNotationControls extends StatefulWidget {
  const CubeNotationControls({
    required this.enabled,
    required this.onMove,
    super.key,
  });

  final bool enabled;
  final ValueChanged<CubeMove> onMove;

  @override
  State<CubeNotationControls> createState() => _CubeNotationControlsState();
}

class _CubeNotationControlsState extends State<CubeNotationControls> {
  CubeFace _face = CubeFace.f;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 8),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    title: const Text('Ký hiệu xoay'),
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final face in CubeFace.values)
            ChoiceChip(
              label: Text('${face.letter} · ${face.label}'),
              selected: _face == face,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: widget.enabled
                  ? (_) => setState(() => _face = face)
                  : null,
            ),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (label, turns) in [
            ('Xoay thuận', 1),
            ('Xoay ngược', 3),
            ('Xoay 180°', 2),
          ])
            OutlinedButton(
              onPressed: widget.enabled
                  ? () => widget.onMove(CubeMove(_face, turns: turns))
                  : null,
              child: Text(label),
            ),
        ],
      ),
    ],
  );
}
