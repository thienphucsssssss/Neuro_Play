import 'package:material_ui/material_ui.dart';

import '../../auth/auth_controller.dart';
import '../../core/neuro_theme.dart';
import '../game_widgets.dart';
import 'color_scan.dart';
import 'cube.dart';
import 'cube_labels.dart';
import 'cube_practice_screen.dart';
import 'cube_ranked_screen.dart';
import 'cube_solution_screen.dart';
import 'cube_solve_api.dart';
import 'scan_face_review.dart';
import 'scan_orientation.dart';
import 'scan_screen.dart';

class CubeEntryScreen extends StatelessWidget {
  const CubeEntryScreen({required this.solve, this.ranked, super.key});

  final RequestCubeSolution solve;
  final CubeRankedScreen? ranked;

  void _review(BuildContext context, {CubeScanResult? scan}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CubeReviewScreen(solve: solve, scan: scan),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LocalGamePage(
    title: 'Khối lập phương',
    children: [
      Text('Giải khối 3×3', style: Theme.of(context).textTheme.headlineMedium),
      const Text(
        'Quét đủ sáu mặt hoặc nhập màu bằng tay để xem từng bước giải trong không gian 3D.',
      ),
      if (ranked case final screen?)
        FilledButton.icon(
          onPressed: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => screen)),
          icon: const Icon(Icons.emoji_events_outlined),
          label: const Text('Xếp hạng 3×3'),
        ),
      OutlinedButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CubePracticeScreen(solve: solve),
          ),
        ),
        child: const Text('Luyện tập 3×3'),
      ),
      OutlinedButton.icon(
        onPressed: () async {
          final photos = await Navigator.of(context).push(
            MaterialPageRoute<CubeScanResult>(
              builder: (_) => const CubeScanScreen(),
            ),
          );
          if (context.mounted && photos != null) {
            _review(context, scan: photos);
          }
        },
        icon: const Icon(Icons.camera_alt_outlined),
        label: const Text('Quét bằng camera'),
      ),
      OutlinedButton(
        onPressed: () => _review(context),
        child: const Text('Nhập màu bằng tay'),
      ),
    ],
  );
}

class CubeReviewScreen extends StatefulWidget {
  const CubeReviewScreen({required this.solve, this.scan, super.key});

  final RequestCubeSolution solve;
  final CubeScanResult? scan;

  @override
  State<CubeReviewScreen> createState() => _CubeReviewScreenState();
}

class _CubeReviewScreenState extends State<CubeReviewScreen> {
  late var _photos = widget.scan?.photos;

  late final _edits = {...?widget.scan?.edits};
  late final _uncertain = {...?widget.scan?.uncertain};
  CubeFace _selectedFace = CubeFace.u;
  bool _busy = false;
  String? _error;

  List<CubeFace?> _stickers(ColorScan? scan) => List.generate(
    54,
    (i) => _edits.containsKey(i)
        ? _edits[i]
        : scan == null || _check(i, scan)
        ? null
        : scan.physicalColors[scan.predictions[i].face],
  );

  bool _check(int index, ColorScan? scan) {
    if (scan == null || _edits.containsKey(index)) return false;
    final predicted = scan.predictions[index];
    return _uncertain.contains(index) ||
        !scan.physicalColors.containsKey(predicted.face) ||
        predicted.confidence < lowConfidence ||
        index % 9 == 4 &&
            scan.centerConflicts.any(
              (pair) => pair.$1 == predicted.face || pair.$2 == predicted.face,
            );
  }

  Future<void> _retake() async {
    final photos = await Navigator.of(context).push(
      MaterialPageRoute<CubeScanResult>(
        builder: (_) => CubeScanScreen(
          initial: CubeScanResult(
            _photos!,
            uncertain: _uncertain,
            edits: _edits,
          ),
        ),
      ),
    );
    if (!mounted || photos == null) return;
    setState(() {
      _photos = photos.photos;
      _edits
        ..clear()
        ..addAll(photos.edits);
      _uncertain
        ..clear()
        ..addAll(photos.uncertain);
      _error = null;
    });
  }

  Future<void> _edit(int index, CubeFace? current) async {
    final choice = await chooseCubeStickerColor(
      context,
      face: CubeFace.values[index ~/ 9],
      cell: index % 9,
      faceNumber: _photos == null
          ? null
          : cubeScanNumber(CubeFace.values[index ~/ 9]),
      current: current,
      allowClear: true,
    );
    if (!mounted || choice == null) return;
    setState(() {
      _edits[index] = choice == -1 ? null : CubeFace.values[choice];
      _error = null;
    });
  }

  Future<void> _solve(
    List<CubeFace?> stickers,
    Map<CubeFace, CubeFace>? physicalColors,
  ) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final positions = physicalColors?.map(
        (position, color) => MapEntry(color, position),
      );
      final cube = CubeState.parse(
        stickers
            .map(
              (color) =>
                  (positions == null ? color! : positions[color]!).letter,
            )
            .join(),
      );
      final moves = await widget.solve(cube);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CubeSolutionScreen(
            start: cube,
            moves: moves,
            colorFaces: physicalColors ?? const {},
          ),
        ),
      );
    } on Exception catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = _photos;
    final colors = photos == null
        ? null
        : scanCenterColors(photos, _uncertain, _edits);
    final scan = photos == null
        ? null
        : classifyCubeColors(photos, physicalColors: colors);
    final stickers = _stickers(scan);
    final counts = CubeColorCounts(stickers);
    final conflicts = (scan?.centerConflicts ?? const <CenterConflict>[])
        .where(
          (pair) =>
              _edits[pair.$1.centerIndex] == null ||
              _edits[pair.$2.centerIndex] == null,
        )
        .toList();
    final misplaced = scan != null
        ? const <CubeFace>[]
        : counts.misplacedCenters.where(
            (face) => stickers[face.centerIndex] != null,
          );
    final duplicateCenters =
        colors != null && colors.values.toSet().length != colors.length;
    final ready =
        counts.missing == 0 &&
        counts.differences.isEmpty &&
        conflicts.isEmpty &&
        (colors == null
            ? counts.misplacedCenters.isEmpty
            : colors.length == 6 && !duplicateCenters);
    final flagged = List.generate(54, (i) => _check(i, scan));
    final checkCount = flagged.where((value) => value).length;
    return LocalGamePage(
      title: 'Kiểm tra màu',
      maxWidth: 640,
      children: [
        Text(
          scan == null ? 'Nhập màu cho 54 ô' : 'Kiểm tra 54 ô màu',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const Text(
          'Chạm một ô để đổi màu. Chọn tên mặt bên dưới để chỉnh trên các ô lớn hơn.',
        ),
        if (checkCount != 0)
          Text(
            'Có $checkCount ô camera chưa đọc rõ. Chạm vào ô trống để chọn màu.',
          ),
        _CubeNet(
          stickers: stickers,
          flagged: flagged,
          edit: _busy ? null : _edit,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final face in CubeFace.values)
              ChoiceChip(
                label: Text(face.label),
                selected: _selectedFace == face,
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _selectedFace = face),
              ),
          ],
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 192),
            child: _FaceGrid(
              face: _selectedFace,
              stickers: stickers,
              flagged: flagged,
              edit: _busy ? null : _edit,
            ),
          ),
        ),
        Text('Số ô theo màu', style: Theme.of(context).textTheme.titleMedium),
        Semantics(
          liveRegion: true,
          child: Text(
            counts.missing == 0
                ? 'Đã điền đủ 54 ô.'
                : 'Còn ${counts.missing} ô chưa điền.',
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final face in CubeFace.values)
              Chip(
                avatar: _Swatch(color: face.color),
                label: Text(
                  '${face.colorLabel} ${counts.counts[face]}/9${counts.counts[face]! > 9 ? ' · Thừa' : ''}',
                ),
              ),
          ],
        ),
        if (misplaced.isNotEmpty)
          Text(
            'Màu tâm cần sửa ở mặt ${misplaced.map((face) => face.label.toLowerCase()).join(', ')}.',
          ),
        if (duplicateCenters)
          const Text(
            'Có nhiều mặt cùng màu tâm. Kiểm tra và sửa màu tâm hoặc chụp lại mặt.',
          ),
        if (conflicts.isNotEmpty)
          Text(
            'Camera chưa phân biệt được màu tâm của ${conflicts.map((pair) => 'mặt ${cubeScanNumber(pair.$1)} và mặt ${cubeScanNumber(pair.$2)}').join(', ')}. Hãy chọn màu tâm tương ứng với khối thật hoặc chụp lại các mặt này.',
          ),
        if (_error case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        FilledButton(
          onPressed: _busy || !ready ? null : () => _solve(stickers, colors),
          child: Text(
            _busy
                ? 'Đang tìm lời giải…'
                : _error == null
                ? 'Giải'
                : 'Thử giải lại',
          ),
        ),
        if (scan != null)
          OutlinedButton(
            onPressed: _busy ? null : _retake,
            child: const Text('Chụp lại từng mặt'),
          ),
      ],
    );
  }
}

typedef _EditSticker = void Function(int index, CubeFace? color);

class _CubeNet extends StatelessWidget {
  const _CubeNet({
    required this.stickers,
    required this.flagged,
    required this.edit,
  });
  final List<CubeFace?> stickers;
  final List<bool> flagged;
  final _EditSticker? edit;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Column(
      spacing: 4,
      children: [
        for (final row in const <List<CubeFace?>>[
          [null, CubeFace.u, null, null],
          [CubeFace.l, CubeFace.f, CubeFace.r, CubeFace.b],
          [null, CubeFace.d, null, null],
        ])
          Row(
            spacing: 4,
            children: [
              for (final face in row)
                Expanded(
                  child: face == null
                      ? const SizedBox.shrink()
                      : _FaceGrid(
                          face: face,
                          stickers: stickers,
                          flagged: flagged,
                          edit: edit,
                          compact: true,
                        ),
                ),
            ],
          ),
      ],
    ),
  );
}

class _FaceGrid extends StatelessWidget {
  const _FaceGrid({
    required this.face,
    required this.stickers,
    required this.flagged,
    required this.edit,
    this.compact = false,
  });
  final CubeFace face;
  final List<CubeFace?> stickers;
  final List<bool> flagged;
  final _EditSticker? edit;
  final bool compact;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 2,
    children: [
      Text(
        compact ? face.letter : 'Mặt ${face.label.toLowerCase()}',
        style: Theme.of(context).textTheme.labelMedium,
      ),
      for (var row = 0; row < 3; row++)
        Row(
          spacing: 2,
          children: [
            for (var col = 0; col < 3; col++)
              Expanded(child: _tile(face.index * 9 + row * 3 + col)),
          ],
        ),
    ],
  );

  Widget _tile(int index) {
    final position = index % 9;
    final color = stickers[index];
    final needsCheck = flagged[index];
    final name = color?.colorLabel.toLowerCase() ?? 'chưa có màu';
    final label =
        'Mặt ${face.label.toLowerCase()}, hàng ${position ~/ 3 + 1}, cột ${position % 3 + 1}, $name';
    final action = edit == null ? null : () => edit!(index, color);
    return AspectRatio(
      aspectRatio: 1,
      child: Semantics(
        label: label,
        button: true,
        enabled: edit != null,
        onTap: action,
        excludeSemantics: true,
        child: Material(
          color: color?.color ?? Colors.transparent,
          shape: RoundedRectangleBorder(
            side: BorderSide(
              color: needsCheck ? NeuroTheme.ink : NeuroTheme.outline,
              width: needsCheck ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(compact ? 3 : 6),
          ),
          child: InkWell(
            onTap: action,
            child: Center(
              child: color == null
                  ? EmptyStickerMark(compact: compact)
                  : position == 4
                  ? const _CenterMark()
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: NeuroTheme.outline),
    ),
  );
}

class _CenterMark extends StatelessWidget {
  const _CenterMark();

  @override
  Widget build(BuildContext context) =>
      const CircleAvatar(radius: 3, backgroundColor: NeuroTheme.ink);
}
