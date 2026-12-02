import 'package:material_ui/material_ui.dart';

import '../../core/neuro_theme.dart';
import 'color_scan.dart';
import 'cube.dart';
import 'cube_labels.dart';

class CubeFaceReview extends StatelessWidget {
  const CubeFaceReview({
    required this.face,
    required this.samples,
    required this.similarFaces,
    super.key,
  });

  final CubeFace face;
  final List<Rgb> samples;
  final List<CubeFace> similarFaces;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    child: Column(
      spacing: 12,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Kiểm tra mặt ${face.label.toLowerCase()}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          'Đối chiếu 9 ô với khối thật. Tâm có vòng tròn cần khớp màu ${face.colorLabel.toLowerCase()}.',
        ),
        Center(
          child: SizedBox(
            width: 144,
            child: Semantics(
              image: true,
              label: 'Lưới 3 nhân 3 màu đọc từ ảnh',
              child: Column(
                spacing: 3,
                children: [
                  for (var row = 0; row < 3; row++)
                    Row(
                      spacing: 3,
                      children: [
                        for (var column = 0; column < 3; column++)
                          Expanded(
                            child: _SampleTile(
                              sample: samples[row * 3 + column],
                              center: row == 1 && column == 1,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        if (similarFaces.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Text(
              'Màu tâm gần với mặt ${similarFaces.map((face) => face.label.toLowerCase()).join(', ')} đã lưu. Kiểm tra xem bạn có chụp trùng mặt.',
              style: const TextStyle(color: NeuroTheme.error),
            ),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Dùng mặt này'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Chụp lại mặt này'),
        ),
      ],
    ),
  );
}

class _SampleTile extends StatelessWidget {
  const _SampleTile({required this.sample, required this.center});

  final Rgb sample;
  final bool center;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Color.fromARGB(255, sample.red, sample.green, sample.blue),
        border: Border.all(color: NeuroTheme.outline),
        borderRadius: BorderRadius.circular(NeuroTheme.controlRadius),
      ),
      child: center
          ? const Center(
              child: CircleAvatar(
                radius: 9,
                backgroundColor: Colors.white,
                child: CircleAvatar(radius: 5, backgroundColor: NeuroTheme.ink),
              ),
            )
          : null,
    ),
  );
}
