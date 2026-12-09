import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/neuro_theme.dart';
import 'cube.dart';
import 'cube_labels.dart';
import 'cube_render_controller.dart';

class CubeWebView extends StatefulWidget {
  const CubeWebView({
    required this.renderer,
    this.onMove,
    this.colorFaces = const {},
    this.showReload = false,
    super.key,
  });

  final CubeRenderController renderer;
  final ValueChanged<CubeMove>? onMove;
  final Map<CubeFace, CubeFace> colorFaces;
  final bool showReload;

  @override
  State<CubeWebView> createState() => _CubeWebViewState();
}

class _CubeWebViewState extends State<CubeWebView> {
  static const _asset = 'assets/rubik/index.html';
  static final _colors = {
    for (final face in CubeFace.values)
      face.letter: '#${face.color.toARGB32().toRadixString(16).substring(2)}',
  };
  WebViewController? _web;
  int _generation = 0;
  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    if (_supported) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open();
      });
    }
  }

  void _open() {
    final web = WebViewController();
    final renderer = widget.renderer;
    final generation = renderer.attach(
      (method, value) => web.runJavaScript(
        'window.cubeViewer.$method(${value == null ? '' : jsonEncode(value)})',
      ),
      interactive: widget.onMove != null,
    );
    setState(() {
      _web = web;
      _generation = generation;
    });
    unawaited(_configure(web, renderer, generation));
  }

  Future<void> _configure(
    WebViewController web,
    CubeRenderController renderer,
    int generation,
  ) async {
    try {
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setBackgroundColor(NeuroTheme.cubeFill);
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              request.url == 'file:///android_asset/flutter_assets/$_asset'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) renderer.fail(generation);
          },
        ),
      );
      await web.addJavaScriptChannel(
        'CubeBridge',
        onMessageReceived: (message) {
          if (mounted) {
            renderer.receive(
              generation,
              message.message,
              colors: {
                for (final face in CubeFace.values)
                  face.letter:
                      _colors[(widget.colorFaces[face] ?? face).letter]!,
              },
              onMove: widget.onMove,
            );
          }
        },
      );
      if (mounted && renderer.isCurrent(generation)) {
        await web.loadFlutterAsset(_asset);
      }
    } catch (_) {
      renderer.fail(generation);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported) return const Text('Màn xem khối 3D hiện hỗ trợ Android.');
    final renderer = widget.renderer;
    return ListenableBuilder(
      listenable: renderer,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
            child: AspectRatio(
              aspectRatio: 1.13,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_web case final web?)
                    WebViewWidget(
                      key: ValueKey(_generation),
                      controller: web,
                      gestureRecognizers: {
                        Factory<EagerGestureRecognizer>(
                          EagerGestureRecognizer.new,
                        ),
                      },
                    ),
                  if (!renderer.isReady && renderer.error == null)
                    const ColoredBox(
                      color: NeuroTheme.cubeFill,
                      child: Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Đang tải khối 3D',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (renderer.error case final message?)
            Semantics(liveRegion: true, child: Text(message)),
          if (renderer.isReady || renderer.error != null)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (renderer.isReady) ...[
                  IconButton(
                    tooltip: 'Góc nhìn trái',
                    onPressed: () => renderer.orbit(-0.55),
                    icon: const Icon(Icons.rotate_left),
                  ),
                  IconButton(
                    tooltip: 'Góc nhìn phải',
                    onPressed: () => renderer.orbit(0.55),
                    icon: const Icon(Icons.rotate_right),
                  ),
                  TextButton(
                    onPressed: renderer.resetCamera,
                    child: const Text('Đặt lại góc nhìn'),
                  ),
                ],
                if (renderer.error != null || widget.showReload)
                  TextButton(
                    onPressed: renderer.isIdle || renderer.error != null
                        ? _open
                        : null,
                    child: const Text('Tải lại khối 3D'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
