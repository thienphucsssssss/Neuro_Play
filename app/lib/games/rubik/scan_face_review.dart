import 'package:material_ui/material_ui.dart';

import '../../core/neuro_theme.dart';
import 'cube.dart';
import 'cube_labels.dart';

Future<int?> chooseCubeStickerColor(
  BuildContext context, {
  required CubeFace face,
  int? faceNumber,
  required int cell,
  required CubeFace? current,
  bool allowClear = false,
}) => showModalBottomSheet<int>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Mặt ${faceNumber ?? face.label}, hàng ${cell ~/ 3 + 1}, cột ${cell % 3 + 1}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final color in CubeFace.values)
          ListTile(
            leading: CircleAvatar(backgroundColor: color.color, radius: 12),
            title: Text(color.colorLabel),
            selected: current == color,
            trailing: current == color ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(context, color.index),
          ),
        if (allowClear)
          TextButton(
            onPressed: () => Navigator.pop(context, -1),
            child: const Text('Xóa màu ô'),
          ),
      ],
    ),
  ),
);

class CubeFaceReview extends StatelessWidget {
  const CubeFaceReview({
    required this.faceNumber,
    required this.colors,
    required this.calibrated,
    required this.flagged,
    required this.onEdit,
    required this.onRetake,
    required this.onDelete,
    required this.similarFaces,
    this.latest = false,
    super.key,
  });

  final int faceNumber;
  final List<CubeFace?> colors;
  final bool calibrated;
  final Set<int> flagged;
  final List<int> similarFaces;
  final ValueChanged<int>? onEdit;
  final VoidCallback? onRetake;
  final VoidCallback? onDelete;
  final bool latest;

  @override
  Widget build(BuildContext context) {
    final clearCount = colors.whereType<CubeFace>().length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 10,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              latest ? 'Mặt vừa chụp' : 'Mặt $faceNumber đã lưu',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              '$clearCount/9 ô có màu'
              '${flagged.isEmpty ? '' : ' · ${flagged.length} ô cần kiểm tra'}',
            ),
            Text(
              !calibrated
                  ? 'Màu ước lượng. App sẽ đối chiếu theo sáu tâm khi quét xong.'
                  : 'Chạm ô cần sửa. Đối chiếu với khối thật.',
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 205),
                child: Column(
                  spacing: 4,
                  children: [
                    for (var row = 0; row < 3; row++)
                      Row(
                        spacing: 4,
                        children: [
                          for (var col = 0; col < 3; col++)
                            Expanded(child: _tile(row * 3 + col)),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (similarFaces.isNotEmpty)
              Semantics(
                liveRegion: true,
                child: Text(
                  'Màu tâm gần với mặt ${similarFaces.join(', ')} đã lưu. Kiểm tra xem có chụp trùng mặt.',
                  style: const TextStyle(color: NeuroTheme.error),
                ),
              ),
            OutlinedButton(
              onPressed: onRetake,
              child: const Text('Chụp lại mặt này'),
            ),
            TextButton.icon(
              onPressed: onDelete,
              style: TextButton.styleFrom(foregroundColor: NeuroTheme.error),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Xóa mặt này'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(int index) {
    final known = colors[index];
    final check = flagged.contains(index);
    final action = onEdit == null ? null : () => onEdit!(index);
    return AspectRatio(
      aspectRatio: 1,
      child: Semantics(
        label:
            'Hàng ${index ~/ 3 + 1}, cột ${index % 3 + 1}'
            ', ${known?.colorLabel ?? 'chưa có màu'}',
        button: true,
        enabled: action != null,
        onTap: action,
        excludeSemantics: true,
        child: Material(
          color: known?.color ?? Colors.transparent,
          shape: RoundedRectangleBorder(
            side: BorderSide(
              color: check ? NeuroTheme.ink : NeuroTheme.outline,
            ),
            borderRadius: BorderRadius.circular(6),
          ),
          child: InkWell(
            onTap: action,
            borderRadius: BorderRadius.circular(6),
            child: Center(
              child: known == null
                  ? const EmptyStickerMark()
                  : index == 4
                  ? const CircleAvatar(
                      radius: 5,
                      backgroundColor: Colors.white,
                      child: CircleAvatar(
                        radius: 3,
                        backgroundColor: NeuroTheme.ink,
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class EmptyStickerMark extends StatelessWidget {
  const EmptyStickerMark({this.compact = false, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context) => Center(
    child: Icon(
      Icons.remove_rounded,
      size: compact ? 11 : 20,
      color: NeuroTheme.muted,
    ),
  );
}
