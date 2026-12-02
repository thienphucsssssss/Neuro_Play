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

class CubeScanScreen extends StatefulWidget {
  const CubeScanScreen({this.initialFaces, super.key});

  final List<List<Rgb>>? initialFaces;

  @override
  State<CubeScanScreen> createState() => _CubeScanScreenState();
}

class _CubeScanScreenState extends State<CubeScanScreen> {
  late final _faces = List<List<Rgb>?>.generate(
    6,
    (index) => widget.initialFaces?[index],
  );
  late final AppLifecycleListener _lifecycle;
  CameraController? _camera;
  Future<void> _cameraWork = Future<void>.value();
  int _generation = 0;
  int _selected = 0;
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
    _lifecycle = AppLifecycleListener(
      onPause: () => _configureCamera(open: false),
      onResume: () {
        if (_cameraRequested && _camera == null && !_opening) {
          _configureCamera(open: true);
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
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
    final camera = _camera;
    if (camera == null || _capturing) return;
    final face = _selected;
    setState(() {
      _capturing = true;
      _error = null;
    });
    try {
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
      final watch = Stopwatch()..start();
      final samples = await compute(
        sampleCubePhoto,
        bytes,
        debugLabel: 'cubePhoto',
      );
      if (kDebugMode) {
        debugPrint(
          'Cube sampling face ${face + 1}: ${watch.elapsedMicroseconds / 1000} ms, ${samples.length} samples',
        );
      }
      if (!mounted || !identical(_camera, camera)) return;
      final similarFaces = [
        for (final other in CubeFace.values)
          if (other.index != face &&
              _faces[other.index] != null &&
              cubeCentersTooClose(samples[4], _faces[other.index]![4]))
            other,
      ];
      final accepted = await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => CubeFaceReview(
          face: CubeFace.values[face],
          samples: samples,
          similarFaces: similarFaces,
        ),
      );
      if (!mounted || accepted != true) return;
      setState(() {
        final wasNew = _faces[face] == null;
        _faces[face] = samples;
        final next = _faces.indexOf(null);
        if (wasNew && next >= 0) _selected = next;
      });
    } on Exception {
      if (mounted && identical(_camera, camera)) {
        setState(
          () => _error = 'Chưa lấy được màu. Căn lại mặt khối rồi chụp lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    final face = CubeFace.values[_selected];
    final completed = _faces.whereType<List<Rgb>>().length;
    final busy = _opening || _capturing || _changingTorch;
    return LocalGamePage(
      title: 'Quét khối lập phương',
      maxWidth: 500,
      children: [
        Text(
          'Mặt ${_selected + 1}/6 · ${face.label} (${face.colorLabel})',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        LinearProgressIndicator(
          value: completed / 6,
          semanticsLabel: 'Đã lưu $completed trên 6 mặt',
        ),
        Text(
          'Hướng mặt ${face.colorLabel.toLowerCase()} về camera. Dùng màu tâm để định hướng.',
        ),
        _OrientationGuide(face: face),
        if (camera != null) _CameraGrid(camera: camera),
        Text(
          camera == null
              ? 'Neuro Play dùng camera để lấy màu của 9 ô trên mỗi mặt.'
              : 'Căn 9 ô vào lưới. Tránh ánh sáng chói và bóng đổ.',
        ),
        if (_error case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        if (_opening)
          const Center(
            child: CircularProgressIndicator(semanticsLabel: 'Đang mở camera'),
          ),
        if (camera == null && !_opening)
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
        if (camera != null) ...[
          FilledButton.icon(
            onPressed: busy ? null : _capture,
            icon: const Icon(Icons.camera_alt_outlined),
            label: Text(
              _capturing
                  ? 'Đang lấy màu…'
                  : _faces[_selected] == null
                  ? 'Chụp'
                  : 'Chụp lại',
            ),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : _toggleTorch,
            icon: Icon(_torch ? Icons.flash_on : Icons.flash_off),
            label: Text(_torch ? 'Tắt đèn pin' : 'Bật đèn pin'),
          ),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final choice in CubeFace.values)
              ChoiceChip(
                selected: choice == face,
                avatar: _faces[choice.index] == null
                    ? null
                    : const Icon(Icons.check, size: 16),
                label: Text(choice.label),
                onSelected:
                    !busy &&
                        (_faces[choice.index] != null ||
                            choice.index == _faces.indexOf(null))
                    ? (_) => setState(() {
                        _selected = choice.index;
                        _error = null;
                      })
                    : null,
              ),
          ],
        ),
        if (completed == 6)
          FilledButton(
            onPressed: busy
                ? null
                : () =>
                      Navigator.pop(context, _faces.cast<List<Rgb>>().toList()),
            child: const Text('Kiểm tra 54 ô màu'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Quay lại cách nhập màu'),
        ),
      ],
    );
  }
}

class _OrientationGuide extends StatelessWidget {
  const _OrientationGuide({required this.face});
  final CubeFace face;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: NeuroTheme.cubeFill,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            '↑ Cạnh trên giáp mặt ${face.topNeighbor.colorLabel.toLowerCase()}',
          ),
          Text(
            '→ Cạnh phải giáp mặt ${face.rightNeighbor.colorLabel.toLowerCase()}',
          ),
        ],
      ),
    ),
  );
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
