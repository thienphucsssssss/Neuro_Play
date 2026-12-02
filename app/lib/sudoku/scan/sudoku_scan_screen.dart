import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/neuro_theme.dart';
import 'sudoku_ocr.dart';
import 'sudoku_scan_review.dart';

class SudokuScanScreen extends StatefulWidget {
  const SudokuScanScreen({super.key});

  @override
  State<SudokuScanScreen> createState() => _SudokuScanScreenState();
}

class _SudokuScanScreenState extends State<SudokuScanScreen> {
  late final AppLifecycleListener _lifecycle;
  Future<void> _cameraDisposal = Future<void>.value();
  CameraController? _camera;
  SudokuPhoto? _photo;
  Rect _crop = const Rect.fromLTWH(0, 0, 1, 1);
  bool _opening = false;
  bool _busy = false;
  bool _wantCamera = false;
  bool _foreground = true;
  bool _blocked = false;
  String? _error;
  int _cameraVersion = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        if (_wantCamera && _photo == null && !_busy) unawaited(_openCamera());
      },
      onPause: () {
        _foreground = false;
        _release();
      },
    );
    unawaited(_recoverPhoto());
  }

  void _release() {
    _cameraVersion++;
    final camera = _camera;
    _camera = null;
    if (camera != null) {
      _cameraDisposal = _cameraDisposal
          .then((_) => camera.dispose())
          .catchError(
            (
              Object _,
            ) {}, // A disconnected camera may already have been disposed.
          );
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _release();
    super.dispose();
  }

  Future<void> _recoverPhoto() async {
    try {
      final result = await ImagePicker().retrieveLostData();
      final file = result.files?.firstOrNull;
      if (mounted && !_busy && _photo == null && file != null) {
        setState(() => _busy = true);
        try {
          await _loadPickedPhoto(file);
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      }
    } on Exception {
      // A picker without recoverable data leaves the ordinary camera screen.
    }
  }

  Future<void> _openCamera({bool requestPermission = false}) async {
    _wantCamera = true;
    if (_camera != null || _opening || !_foreground) return;
    final version = ++_cameraVersion;
    setState(() {
      _opening = true;
      _error = null;
    });
    CameraController? opened;
    try {
      await _cameraDisposal;
      if (!mounted || version != _cameraVersion) return;
      final permission = requestPermission
          ? await Permission.camera.request()
          : await Permission.camera.status;
      if (!mounted || version != _cameraVersion) return;
      if (!permission.isGranted) {
        setState(() {
          _blocked = permission.isPermanentlyDenied || permission.isRestricted;
          _error = 'Bạn có thể cấp quyền Camera hoặc chọn ảnh có sẵn.';
        });
        return;
      }
      final cameras = await availableCameras();
      final rear = cameras
          .where((camera) => camera.lensDirection == CameraLensDirection.back)
          .firstOrNull;
      if (rear == null) {
        throw const FormatException('Thiết bị không có camera sau.');
      }
      if (!mounted || version != _cameraVersion) return;
      opened = CameraController(
        rear,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await opened.initialize();
      if (!mounted || version != _cameraVersion) return;
      setState(() {
        _camera = opened;
        _blocked = false;
      });
      opened = null;
    } on Exception {
      if (mounted && version == _cameraVersion) {
        setState(
          () => _error =
              'Chưa mở được camera. Bạn có thể chọn ảnh hoặc nhập tay.',
        );
      }
    } finally {
      await opened?.dispose();
      if (mounted) {
        setState(() => _opening = false);
        if (version != _cameraVersion &&
            _foreground &&
            _wantCamera &&
            _photo == null &&
            !_busy) {
          unawaited(_openCamera());
        }
      }
    }
  }

  Future<void> _loadPhoto(XFile file, {required bool fromCamera}) async {
    if (await file.length() > 24 * 1024 * 1024) {
      throw const FormatException('Ảnh lớn hơn 24 MB. Hãy chọn ảnh nhỏ hơn.');
    }
    final bytes = await file.readAsBytes();
    final photo = await prepareSudokuPhoto(bytes);
    if (!mounted) return;
    _release();
    setState(() {
      _photo = photo;
      _crop = _initialCrop(photo, fromCamera ? sudokuGuideFraction : 1);
    });
  }

  Rect _initialCrop(SudokuPhoto photo, double fraction) {
    final size = Size(photo.width.toDouble(), photo.height.toDouble());
    final guide = sudokuGuide(size, fraction: fraction);
    return Rect.fromLTRB(
      guide.left / size.width,
      guide.top / size.height,
      guide.right / size.width,
      guide.bottom / size.height,
    );
  }

  Future<void> _capture() async {
    final camera = _camera;
    if (camera == null) return;
    await _run(() async {
      final file = await camera.takePicture();
      try {
        await _loadPhoto(file, fromCamera: true);
      } finally {
        try {
          await File(file.path).delete();
        } on FileSystemException {
          // The Android camera may already have cleared its cache.
        }
      }
    });
  }

  Future<void> _pick() async {
    _release();
    await _run(() async {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file != null) await _loadPickedPhoto(file);
    });
  }

  Future<void> _loadPickedPhoto(XFile file) async {
    try {
      await _loadPhoto(file, fromCamera: false);
    } finally {
      await _clearPickerCache(file.path);
    }
  }

  Future<void> _clearPickerCache(String path) async {
    try {
      final cache = await Directory.systemTemp.resolveSymbolicLinks();
      final source = await File(path).resolveSymbolicLinks();
      if (source.startsWith('$cache${Platform.pathSeparator}')) {
        final copy = File(source);
        await copy.delete();
        if (copy.parent.path != cache) await copy.parent.delete();
      }
    } on FileSystemException {
      // Preserve files outside the app cache and folders that are still in use.
    }
  }

  Future<void> _rotate() async {
    final old = _photo!;
    await _run(() async {
      final photo = await prepareSudokuPhoto(old.bytes, rotate: true);
      if (!mounted) return;
      setState(() {
        _photo = photo;
        _crop = Rect.fromLTRB(
          1 - _crop.bottom,
          _crop.left,
          1 - _crop.top,
          _crop.right,
        );
      });
    });
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Exception {
      if (mounted) {
        setState(
          () => _error = 'Chưa xử lý được ảnh. Hãy thử lại hoặc nhập tay.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_foreground && _wantCamera && _photo == null && _camera == null) {
          unawaited(_openCamera());
        }
      }
    }
  }

  Future<void> _review([SudokuScan? scan]) async {
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => SudokuScanReview(scan: scan)),
    );
  }

  void _resetPhoto() {
    setState(() {
      _photo = null;
      _error = null;
    });
    if (_wantCamera) unawaited(_openCamera());
  }

  void _adjustCrop(Size size, Offset delta, {required bool start}) {
    final dx = delta.dx / size.width;
    final dy = delta.dy / size.height;
    setState(() {
      _crop = start
          ? Rect.fromLTRB(
              (_crop.left + dx).clamp(0, _crop.right - .12),
              (_crop.top + dy).clamp(0, _crop.bottom - .12),
              _crop.right,
              _crop.bottom,
            )
          : Rect.fromLTRB(
              _crop.left,
              _crop.top,
              (_crop.right + dx).clamp(_crop.left + .12, 1),
              (_crop.bottom + dy).clamp(_crop.top + .12, 1),
            );
    });
  }

  Widget _cropHandle(Offset point, Size size, {required bool start}) {
    final label = start ? 'Góc trên bên trái' : 'Góc dưới bên phải';
    final adjustments = <LogicalKeyboardKey, (String, Offset)>{
      LogicalKeyboardKey.arrowLeft: ('Dịch trái', const Offset(-8, 0)),
      LogicalKeyboardKey.arrowRight: ('Dịch phải', const Offset(8, 0)),
      LogicalKeyboardKey.arrowUp: ('Dịch lên', const Offset(0, -8)),
      LogicalKeyboardKey.arrowDown: ('Dịch xuống', const Offset(0, 8)),
    };
    final half = NeuroTheme.touch / 2;
    return Positioned(
      left: (point.dx - half).clamp(0, size.width - NeuroTheme.touch),
      top: (point.dy - half).clamp(0, size.height - NeuroTheme.touch),
      width: NeuroTheme.touch,
      height: NeuroTheme.touch,
      child: Semantics(
        label: label,
        hint: 'Dùng các thao tác dịch góc hoặc phím mũi tên để chỉnh vùng cắt.',
        customSemanticsActions: {
          for (final (action, delta) in adjustments.values)
            CustomSemanticsAction(label: action): () =>
                _adjustCrop(size, delta, start: start),
        },
        child: Focus(
          onKeyEvent: (_, event) {
            final adjustment = adjustments[event.logicalKey];
            if (adjustment == null || event is KeyUpEvent) {
              return KeyEventResult.ignored;
            }
            _adjustCrop(size, adjustment.$2, start: start);
            return KeyEventResult.handled;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (details) =>
                _adjustCrop(size, details.delta, start: start),
            child: Center(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: NeuroTheme.sudoku,
                ),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.adjust, color: Colors.white, size: 22),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    return Scaffold(
      appBar: AppBar(
        title: Text(photo == null ? 'Quét đề Sudoku' : 'Căn lưới Sudoku'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(NeuroTheme.gutter),
              child: Column(
                spacing: 12,
                children: [
                  Text(
                    photo == null ? 'Đưa toàn bộ lưới 9×9 vào khung.' : 'Kéo hai góc đến sát viền đề. Xoay ảnh để số hướng lên.',
                  ),
                  Expanded(child: _preview()),
                  if (_error case final message?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        style: const TextStyle(color: NeuroTheme.error),
                      ),
                    ),
                  if (_busy || _opening)
                    const LinearProgressIndicator(semanticsLabel: 'Đang xử lý')
                  else if (photo != null)
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: _resetPhoto,
                          child: const Text('Chụp lại'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _rotate,
                          icon: const Icon(Icons.rotate_right),
                          label: const Text('Xoay ảnh'),
                        ),
                        FilledButton(
                          onPressed: () => _run(() async {
                            final scan = await recognizeSudoku(photo, _crop);
                            await _review(scan);
                          }),
                          child: const Text('Đọc chữ số'),
                        ),
                      ],
                    )
                  else if (_camera != null)
                    FilledButton.icon(
                      onPressed: _capture,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Chụp đề'),
                    )
                  else
                    FilledButton.icon(
                      onPressed: _blocked
                          ? openAppSettings
                          : () => _openCamera(requestPermission: true),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: Text(_blocked ? 'Mở cài đặt' : 'Mở camera'),
                    ),
                  if (photo == null)
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: _busy || _opening ? null : _pick,
                          child: const Text('Chọn ảnh'),
                        ),
                        TextButton(
                          onPressed: _busy || _opening
                              ? null
                              : () async {
                                  _release();
                                  setState(() {});
                                  await _review();
                                  if (mounted && _wantCamera) {
                                    unawaited(_openCamera());
                                  }
                                },
                          child: const Text('Nhập tay'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _preview() {
    final photo = _photo;
    final camera = _camera;
    final ratio = photo != null
        ? photo.width / photo.height
        : camera == null
        ? 1.0
        : MediaQuery.orientationOf(context) == Orientation.portrait
        ? 1 / camera.value.aspectRatio
        : camera.value.aspectRatio;
    return Center(
      child: AspectRatio(
        aspectRatio: ratio,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final bounds = photo == null
                ? sudokuGuide(size)
                : Rect.fromLTRB(
                    _crop.left * size.width,
                    _crop.top * size.height,
                    _crop.right * size.width,
                    _crop.bottom * size.height,
                  );
            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                if (photo != null)
                  Image.memory(
                    photo.bytes,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                  )
                else if (camera != null)
                  CameraPreview(camera)
                else
                  const ColoredBox(color: NeuroTheme.inset),
                CustomPaint(
                  painter: _ScanGuide(bounds, camera != null || photo != null),
                ),
                if (photo != null &&
                    !_busy &&
                    size.shortestSide >= NeuroTheme.touch)
                  for (final (point, start) in [
                    (bounds.topLeft, true),
                    (bounds.bottomRight, false),
                  ])
                    _cropHandle(point, size, start: start),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ScanGuide extends CustomPainter {
  const _ScanGuide(this.bounds, this.overPhoto);

  final Rect bounds;
  final bool overPhoto;

  @override
  void paint(Canvas canvas, Size size) {
    if (overPhoto) {
      final mask = Path()..fillType = PathFillType.evenOdd;
      mask.addRect(Offset.zero & size);
      mask.addRect(bounds);
      canvas.drawPath(mask, Paint()..color = const Color(0x7015213A));
    }
    final lines = Paint()..color = overPhoto ? Colors.white : NeuroTheme.sudoku;
    for (var i = 0; i <= 9; i++) {
      lines.strokeWidth = i % 3 == 0 ? 2 : .65;
      final x = bounds.left + bounds.width * i / 9;
      final y = bounds.top + bounds.height * i / 9;
      canvas.drawLine(Offset(x, bounds.top), Offset(x, bounds.bottom), lines);
      canvas.drawLine(Offset(bounds.left, y), Offset(bounds.right, y), lines);
    }
  }

  @override
  bool shouldRepaint(_ScanGuide oldDelegate) =>
      oldDelegate.bounds != bounds || oldDelegate.overPhoto != overPhoto;
}
