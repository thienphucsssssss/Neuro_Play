import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/neuro_theme.dart';
import '../game_widgets.dart';
import 'color_scan.dart';
import 'cube.dart';
import 'cube_labels.dart';
import 'photo_sampling.dart';
import 'scan_face_review.dart';
import 'scan_orientation.dart';
import 'scan_turn_overlay.dart';

class CubeScanScreen extends StatefulWidget {
  const CubeScanScreen({this.initial, this.captureSamples, super.key});

  final CubeScanResult? initial;
  @visibleForTesting
  final Future<List<CubePhotoSample>> Function()? captureSamples;

  @override
  State<CubeScanScreen> createState() => _CubeScanScreenState();
}

class _CubeScanScreenState extends State<CubeScanScreen>
    with SingleTickerProviderStateMixin {
  late final _faces = List<List<Rgb>?>.generate(
    6,
    (index) => widget.initial?.photos[index],
  );
  late final _uncertain = {...?widget.initial?.uncertain};
  late final _edits = {...?widget.initial?.edits};
  final _reviewAnchor = GlobalKey();
  final _cameraAnchor = GlobalKey();
  late final AnimationController _rotation;
  int? _target;
  int? _review;
  int? _latest;
  CubeScanTurn? _turn;
  bool _showRotation = false;

  bool _saved(int step) => _faces[cubeScanSteps[step].pose.front.index] != null;
  int? get _nextUncaptured {
    final next = cubeScanSteps.indexWhere(
      (step) => _faces[step.pose.front.index] == null,
    );
    return next < 0 ? null : next;
  }

  bool get _finished => !_faces.contains(null);
  bool get _canCapture => _camera != null || widget.captureSamples != null;
  bool get _busy => _opening || _capturing || _changingTorch;
  late final AppLifecycleListener _lifecycle;
  CameraController? _camera;
  Future<void> _cameraWork = Future<void>.value();
  int _generation = 0;
  bool _cameraRequested = false;
  bool _opening = false;
  bool _capturing = false;
  bool _changingTorch = false;
  bool _torch = false;
  bool _settingsRequired = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _target = _nextUncaptured;
    if (widget.initial != null) _review = 0;
    _rotation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _lifecycle = AppLifecycleListener(
      onPause: () {
        _rotation.stop();
        _configureCamera(open: false);
      },
      onResume: () {
        if (_showRotation && !MediaQuery.disableAnimationsOf(context)) {
          _rotation.repeat();
        }
        if (_cameraRequested && _camera == null && !_opening) {
          _configureCamera(open: true);
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _rotation.dispose();
    _configureCamera(open: false, repaint: false);
    super.dispose();
  }

  void _configureCamera({
    required bool open,
    bool askPermission = false,
    bool repaint = true,
  }) {
    final generation = ++_generation;
    final previous = _camera;
    void prepare() {
      _opening = open;
      _camera = null;
      _torch = false;
      if (open) _error = null;
    }

    if (repaint) {
      setState(prepare);
    } else {
      prepare();
    }
    _cameraWork = _cameraWork.then((_) async {
      try {
        await previous?.dispose();
        if (open && mounted && generation == _generation) {
          await _openCamera(generation, askPermission);
        }
      } on Exception catch (failure) {
        if (!mounted || generation != _generation) return;
        setState(
          () => _error =
              failure is CameraException &&
                  failure.code.startsWith('CameraAccess')
              ? 'Camera đang bị chặn. Kiểm tra quyền trong Cài đặt.'
              : 'Không mở được camera. Hãy thử lại hoặc nhập màu bằng tay.',
        );
      } finally {
        if (mounted && generation == _generation && open) {
          setState(() => _opening = false);
        }
      }
    });
  }

  Future<void> _openCamera(int generation, bool askPermission) async {
    var permission = await Permission.camera.status;
    if (askPermission && !permission.isGranted) {
      permission = await Permission.camera.request();
    }
    if (!mounted || generation != _generation) return;
    if (!permission.isGranted) {
      setState(() {
        _settingsRequired =
            permission.isPermanentlyDenied ||
            permission.isRestricted ||
            !askPermission && _settingsRequired;
        _error = _settingsRequired
            ? 'Camera đang bị chặn. Hãy bật quyền Camera trong Cài đặt.'
            : 'Bạn chưa cấp quyền camera. Bạn vẫn có thể nhập màu bằng tay.';
      });
      return;
    }
    _settingsRequired = false;
    final cameras = await availableCameras();
    if (!mounted || generation != _generation) return;
    final rear = cameras
        .where((camera) => camera.lensDirection == CameraLensDirection.back)
        .firstOrNull;
    if (rear == null) {
      setState(
        () => _error =
            'Thiết bị không có camera sau. Bạn có thể nhập màu bằng tay.',
      );
      return;
    }
    final controller = CameraController(
      rear,
      ResolutionPreset.medium,
      enableAudio: false,
    );
    try {
      await controller.initialize();
    } on Exception {
      await controller.dispose();
      rethrow;
    }
    if (!mounted || generation != _generation) {
      await controller.dispose();
      return;
    }
    setState(() => _camera = controller);
  }

  void _requestCamera() {
    _cameraRequested = true;
    _configureCamera(open: true, askPermission: true);
  }

  Future<void> _toggleTorch() async {
    final camera = _camera;
    if (camera == null) return;
    setState(() => _changingTorch = true);
    try {
      await camera.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      if (mounted && identical(_camera, camera)) {
        setState(() {
          _torch = !_torch;
          _error = null;
        });
      }
    } on CameraException {
      if (mounted && identical(_camera, camera)) {
        setState(
          () => _error =
              'Camera này không bật được đèn. Hãy chọn nơi có đủ sáng.',
        );
      }
    } finally {
      if (mounted) setState(() => _changingTorch = false);
    }
  }

  Future<void> _capture() async {
    final stepIndex = _target;
    if (stepIndex == null || !_canCapture || _busy) return;
    final camera = _camera;
    final step = cubeScanSteps[stepIndex];
    final face = step.pose.front;
    final offset = face.index * 9;
    _rotation.stop();
    setState(() {
      _showRotation = false;
      _capturing = true;
      _error = null;
    });
    try {
      final capture = widget.captureSamples;
      final samples = capture == null
          ? await _readCamera(camera!)
          : await capture();
      if (!mounted || !identical(_camera, camera)) return;
      final normalized = List<Rgb>.filled(9, samples.first.color);
      setState(() {
        _uncertain.removeWhere((i) => i >= offset && i < offset + 9);
        _edits.removeWhere((i, _) => i >= offset && i < offset + 9);
        for (var i = 0; i < 9; i++) {
          final cell = step.canonicalCell(i);
          normalized[cell] = samples[i].color;
          if (samples[i].uncertain) _uncertain.add(offset + cell);
        }
        _faces[face.index] = normalized;
        _review = _latest = stepIndex;
        _target = _nextUncaptured;
        _turn = _target == stepIndex + 1 ? step.next : null;
      });
    } on Exception {
      if (mounted && identical(_camera, camera)) {
        setState(() => _error = 'Chưa lấy được màu. Căn lại 9 ô rồi chụp lại.');
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
    if (mounted) _playRotation();
  }

  Future<List<CubePhotoSample>> _readCamera(CameraController camera) async {
    final photo = await camera.takePicture();
    final Uint8List bytes;
    try {
      bytes = await photo.readAsBytes();
    } finally {
      try {
        await File(photo.path).delete();
      } on FileSystemException catch (failure) {
        if (kDebugMode) {
          debugPrint(
            'Cube camera could not clear its temporary photo (${failure.osError?.errorCode}).',
          );
        }
      }
    }
    final samples = await compute(
      sampleCubePhoto,
      bytes,
      debugLabel: 'cubePhoto',
    );
    if (kDebugMode) {
      final unclear = samples.where((sample) => sample.uncertain).length;
      debugPrint(
        'Cube camera sampled ${samples.length} cells, $unclear need review.',
      );
    }
    return samples;
  }

  Future<void> _goTo(GlobalKey anchor) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || anchor.currentContext == null) return;
    await Scrollable.ensureVisible(
      anchor.currentContext!,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 230),
    );
  }

  void _playRotation() {
    if (_turn == null || !_canCapture || _busy) return;
    setState(() => _showRotation = true);
    _rotation.value = 0;
    if (!MediaQuery.disableAnimationsOf(context)) _rotation.repeat();
  }

  void _toggleRotation() {
    if (!_showRotation) {
      _playRotation();
      return;
    }
    _rotation.stop();
    setState(() => _showRotation = false);
  }

  void _select(int? index, {bool goToCamera = false}) {
    _rotation.stop();
    setState(() {
      if (index != null && _saved(index)) _review = index;
      _target = index;
      _turn = null;
      _showRotation = false;
      _error = null;
    });
    if (goToCamera) {
      if (!_canCapture && !_opening) _requestCamera();
      _goTo(_cameraAnchor);
    }
  }

  void _forgetFace(int index) {
    final face = cubeScanSteps[index].pose.front;
    final offset = face.index * 9;
    _faces[face.index] = null;
    _uncertain.removeWhere((cell) => cell >= offset && cell < offset + 9);
    _edits.removeWhere((cell, _) => cell >= offset && cell < offset + 9);
  }

  void _deleteFace(int index) {
    _rotation.stop();
    setState(() {
      _forgetFace(index);
      if (_latest == index) _latest = null;
      _review = null;
      _target = index;
      _turn = null;
      _showRotation = false;
      _error = null;
    });
  }

  Future<void> _clearScans() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa tất cả ảnh quét?'),
        content: const Text('Các mặt đã chụp và màu đã chỉnh sẽ được xóa.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: NeuroTheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa tất cả'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    _rotation.stop();
    setState(() {
      _faces.fillRange(0, _faces.length, null);
      _edits.clear();
      _uncertain.clear();
      _latest = _review = null;
      _target = 0;
      _turn = null;
      _showRotation = false;
      _error = null;
    });
    _goTo(_cameraAnchor);
  }

  Future<void> _edit(CubeScanStep step, int cell, CubeFace? current) async {
    final face = step.pose.front;
    final choice = await chooseCubeStickerColor(
      context,
      face: face,
      faceNumber: cubeScanNumber(face),
      cell: cell,
      current: current,
    );
    if (!mounted || choice == null) return;
    setState(
      () => _edits[face.index * 9 + step.canonicalCell(cell)] =
          CubeFace.values[choice],
    );
  }

  void _finish() => Navigator.pop(
    context,
    CubeScanResult(
      _faces.cast<List<Rgb>>(),
      uncertain: _uncertain,
      edits: _edits,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    final completed = _faces.whereType<List<Rgb>>().length;
    final stepIndex = _target;
    final step = stepIndex == null ? null : cubeScanSteps[stepIndex];
    final classified = _finished
        ? classifyCubeColors(
            _faces.cast<List<Rgb>>(),
            physicalColors: scanCenterColors(_faces, _uncertain, _edits),
          )
        : null;
    final turn = _turn;
    final preview = _canCapture;
    final reviewIndex = _review;
    final retake = stepIndex != null && _saved(stepIndex);
    final next = _nextUncaptured;
    return LocalGamePage(
      title: 'Quét khối lập phương',
      maxWidth: 500,
      children: [
        Text(
          stepIndex == null ? 'Đã quét 6/6 mặt' : 'Mặt ${stepIndex + 1}/6',
          key: _cameraAnchor,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        LinearProgressIndicator(
          value: completed / 6,
          semanticsLabel: 'Đã lưu $completed trên 6 mặt',
        ),
        if (preview && step != null)
          Stack(
            children: [
              if (camera != null)
                _CameraGrid(camera: camera)
              else
                const AspectRatio(
                  aspectRatio: 1,
                  child: ColoredBox(color: NeuroTheme.ink),
                ),
              if (_showRotation && turn != null)
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ScanTurnOverlay(move: turn, animation: _rotation),
                  ),
                ),
            ],
          ),
        if (step != null && completed == 0)
          const Text('Chọn bất kỳ mặt nào để bắt đầu. Căn 9 ô vào khung.'),
        if (retake)
          const Text(
            'Đưa mặt cần chụp lại vào khung theo đúng chiều ảnh đã lưu.',
          ),
        if (turn != null)
          OutlinedButton.icon(
            onPressed: _busy ? null : _toggleRotation,
            icon: Icon(scanTurnIcon(turn)),
            label: Text(
              '${turn.label} · ${_showRotation ? 'Tạm dừng' : 'Xem lại'}',
            ),
          ),
        if (_error case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        if (_opening)
          const Center(
            child: CircularProgressIndicator(semanticsLabel: 'Đang mở camera'),
          ),
        if (!preview && !_opening && step != null)
          FilledButton(
            onPressed: _settingsRequired
                ? () async {
                    if (!await openAppSettings() && mounted) {
                      setState(
                        () => _error = 'Mở Cài đặt Android, chọn Neuro Play rồi bật quyền Camera.',
                      );
                    }
                  }
                : _requestCamera,
            child: Text(
              _settingsRequired
                  ? 'Mở Cài đặt'
                  : _cameraRequested
                  ? 'Thử lại camera'
                  : 'Cho phép camera',
            ),
          ),
        if (preview && step != null)
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : _capture,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: Text(
                    _capturing
                        ? 'Đang lấy màu…'
                        : retake
                        ? 'Chụp lại mặt này'
                        : completed == 0
                        ? 'Chụp mặt này'
                        : 'Chụp tiếp',
                  ),
                ),
              ),
              if (camera != null)
                IconButton.outlined(
                  onPressed: _busy ? null : _toggleTorch,
                  icon: Icon(_torch ? Icons.flash_on : Icons.flash_off),
                  tooltip: _torch ? 'Tắt đèn pin' : 'Bật đèn pin',
                ),
            ],
          ),
        if (retake)
          TextButton(
            onPressed: _busy ? null : () => _select(next),
            child: const Text('Hủy chụp lại'),
          ),
        if (completed != 0 && step != null)
          TextButton.icon(
            onPressed: () => _goTo(_reviewAnchor),
            icon: const Icon(Icons.keyboard_arrow_down),
            label: const Text('Xem các mặt đã chụp'),
          ),
        Column(
          key: _reviewAnchor,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              'Các mặt đã quét',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text(
              'Chạm ô trống để chọn màu. Chạm tên mặt để xem hoặc chụp lại.',
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Column(
                  spacing: 8,
                  children: [
                    for (final row in const <List<int?>>[
                      [0, null, null],
                      [1, 2, null],
                      [null, 3, 4],
                      [null, null, 5],
                    ])
                      Row(
                        spacing: 8,
                        children: [
                          for (final i in row)
                            Expanded(
                              child: i == null
                                  ? const SizedBox.shrink()
                                  : _faceButton(i, classified, i == stepIndex),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (reviewIndex != null) _reviewCard(reviewIndex, classified),
          ],
        ),
        if (completed != 0)
          OutlinedButton.icon(
            onPressed: _busy ? null : _clearScans,
            icon: const Icon(Icons.delete_sweep_outlined),
            label: const Text('Xóa tất cả ảnh quét'),
          ),
        if (_finished && !retake)
          FilledButton(
            onPressed: _busy ? null : _finish,
            child: const Text('Kiểm tra 54 ô màu'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Quay lại cách nhập màu'),
        ),
      ],
    );
  }

  bool _needsCheck(int index, ColorScan? classified) {
    final face = CubeFace.values[index ~/ 9];
    if (_edits.containsKey(index)) {
      return _edits[index] == null;
    }
    if (index % 9 == 4 &&
        _similarCenters(face, _faces[face.index]!).isNotEmpty) {
      return true;
    }
    if (_uncertain.contains(index)) return true;
    if (classified != null) {
      return classified.predictions[index].confidence < lowConfidence ||
          _stickerColor(index, classified) == null;
    }
    return _stickerColor(index, classified) == null;
  }

  List<CubeFace> _similarCenters(CubeFace face, List<Rgb> samples) => [
    for (final other in CubeFace.values)
      if (other != face &&
          _faces[other.index] != null &&
          cubeCentersTooClose(samples[4], _faces[other.index]![4]))
        other,
  ];

  Widget _faceButton(int index, ColorScan? classified, bool active) {
    final step = cubeScanSteps[index];
    final face = step.pose.front;
    final raw = _faces[face.index];
    final checked =
        raw != null &&
        List.generate(
          9,
          (i) => face.index * 9 + i,
        ).any((i) => _needsCheck(i, classified));
    final status = raw == null
        ? 'chưa chụp'
        : checked
        ? 'cần kiểm tra'
        : 'đã lưu';
    final action = _busy || raw == null && index != _nextUncaptured
        ? null
        : () => _select(index);
    return Semantics(
      label: 'Mặt ${index + 1}, $status${active ? ', đang chọn' : ''}',
      selected: active,
      button: true,
      onTap: action,
      explicitChildNodes: true,
      child: Material(
        color: active ? NeuroTheme.primaryContainer : NeuroTheme.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: active ? NeuroTheme.primary : NeuroTheme.outline,
            width: active ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: action,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              spacing: 4,
              children: [
                for (var row = 0; row < 3; row++)
                  Row(
                    spacing: 2,
                    children: [
                      for (var col = 0; col < 3; col++)
                        Expanded(
                          child: _boardTile(step, row * 3 + col, classified),
                        ),
                    ],
                  ),
                Text(
                  'Mặt ${index + 1}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                Text(
                  status,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  CubeFace? _stickerColor(int index, ColorScan? classified) {
    if (_edits.containsKey(index)) return _edits[index];
    if (classified != null) {
      return classified.physicalColors[classified.predictions[index].face];
    }
    final samples = _faces[index ~/ 9];
    return samples == null ? null : previewStickerColor(samples[index % 9]);
  }

  Widget _boardTile(CubeScanStep step, int cell, ColorScan? classified) {
    final face = step.pose.front;
    final index = face.index * 9 + step.canonicalCell(cell);
    final saved = _faces[face.index] != null;
    final color = !saved || _needsCheck(index, classified)
        ? null
        : _stickerColor(index, classified);
    if (!saved) {
      return const AspectRatio(
        aspectRatio: 1,
        child: ColoredBox(color: NeuroTheme.cubeFill),
      );
    }
    final square = color == null
        ? const DecoratedBox(
            decoration: BoxDecoration(
              border: Border.fromBorderSide(
                BorderSide(color: NeuroTheme.outline),
              ),
              borderRadius: BorderRadius.all(Radius.circular(2)),
            ),
            child: EmptyStickerMark(compact: true),
          )
        : ColoredBox(color: color.color);
    final action = _busy ? null : () => _edit(step, cell, color);
    return AspectRatio(
      aspectRatio: 1,
      child: Semantics(
        label:
            'Mặt ${cubeScanNumber(face)}, hàng ${cell ~/ 3 + 1}, '
            'cột ${cell % 3 + 1}, ${color?.colorLabel ?? 'chưa có màu'}',
        button: true,
        enabled: action != null,
        onTap: action,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: action,
          child: square,
        ),
      ),
    );
  }

  Widget _reviewCard(int index, ColorScan? classified) {
    final step = cubeScanSteps[index];
    final face = step.pose.front;
    final samples = _faces[face.index]!;
    final offset = face.index * 9;
    final mapped = [for (var i = 0; i < 9; i++) step.canonicalCell(i)];
    final colors = [
      for (final i in mapped)
        _needsCheck(offset + i, classified)
            ? null
            : _stickerColor(offset + i, classified),
    ];
    return CubeFaceReview(
      faceNumber: index + 1,
      colors: colors,
      calibrated: classified != null,
      flagged: {
        for (var i = 0; i < 9; i++)
          if (_needsCheck(offset + mapped[i], classified)) i,
      },
      similarFaces: _edits[face.centerIndex] != null
          ? const []
          : _similarCenters(face, samples).map(cubeScanNumber).toList(),
      latest: index == _latest,
      onDelete: _busy ? null : () => _deleteFace(index),
      onEdit: _busy ? null : (i) => _edit(step, i, colors[i]),
      onRetake: _busy ? null : () => _select(index, goToCamera: true),
    );
  }
}

class _CameraGrid extends StatelessWidget {
  const _CameraGrid({required this.camera});
  final CameraController camera;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ValueListenableBuilder<CameraValue>(
            valueListenable: camera,
            builder: (context, value, _) {
              final size = value.previewSize!;
              final orientation =
                  value.lockedCaptureOrientation ?? value.deviceOrientation;
              final landscape =
                  orientation == DeviceOrientation.landscapeLeft ||
                  orientation == DeviceOrientation.landscapeRight;
              return FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: landscape ? size.width : size.height,
                  height: landscape ? size.height : size.width,
                  child: CameraPreview(camera),
                ),
              );
            },
          ),
          const IgnorePointer(child: CustomPaint(painter: _GridPainter())),
        ],
      ),
    ),
  );
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width * cubeGuideFraction,
      height: size.height * cubeGuideFraction,
    );
    final path = Path()..addRect(rect);
    for (final fraction in [1 / 3, 2 / 3]) {
      final x = rect.left + rect.width * fraction;
      final y = rect.top + rect.height * fraction;
      path
        ..moveTo(x, rect.top)
        ..lineTo(x, rect.bottom)
        ..moveTo(rect.left, y)
        ..lineTo(rect.right, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black87
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) => false;
}
