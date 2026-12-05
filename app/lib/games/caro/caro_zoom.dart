import 'package:material_ui/material_ui.dart';

import 'caro_board.dart';
import 'caro_grid.dart';

typedef CaroZoomView = ({
  CaroBoard board,
  int? lastMove,
  List<int> winningLine,
  bool canPlay,
  String status,
});

class CaroZoom extends StatefulWidget {
  const CaroZoom({
    required this.changes,
    required this.position,
    required this.onPlay,
    this.actions,
    this.reviewPlayed,
    this.reviewSuggested,
    super.key,
  });

  final Listenable changes;
  final CaroZoomView Function() position;
  final ValueChanged<int> onPlay;
  final Widget Function()? actions;
  final int? reviewPlayed;
  final int? reviewSuggested;

  @override
  State<CaroZoom> createState() => _CaroZoomState();
}

class _CaroZoomState extends State<CaroZoom> {
  static const _cell = 48.0;
  static const _side = CaroBoard.size * _cell;
  final _transform = TransformationController();
  late int _selected =
      widget.reviewSuggested ?? widget.position().lastMove ?? CaroBoard.center;
  Size _viewport = Size.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal();
    });
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _select(int index) {
    setState(() => _selected = index);
    _reveal();
  }

  void _moveCursor(int row, int column) {
    final r = (_selected ~/ CaroBoard.size + row).clamp(0, CaroBoard.size - 1);
    final c = (_selected % CaroBoard.size + column).clamp(
      0,
      CaroBoard.size - 1,
    );
    _select(r * CaroBoard.size + c);
  }

  void _reveal() {
    if (_viewport.isEmpty) return;
    // Keep the selected cell fully visible without changing the 48dp scale.
    final current = _transform.value.getTranslation();
    double reveal(double translation, int index, double viewport) {
      final leading = index * _cell + translation;
      final correction = leading < 0
          ? -leading
          : leading + _cell > viewport
          ? viewport - leading - _cell
          : 0.0;
      return (translation + correction).clamp(-(_side - viewport), 0.0);
    }

    final x = reveal(current.x, _selected % CaroBoard.size, _viewport.width);
    final y = reveal(current.y, _selected ~/ CaroBoard.size, _viewport.height);
    _transform.value = Matrix4.identity()..setTranslationRaw(x, y, 0);
  }

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: .94,
    child: SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, bounds) {
          _viewport = Size(
            (bounds.maxWidth - 32).clamp(1.0, _side),
            (bounds.maxHeight * .55).clamp(96.0, 440.0),
          );
          return ListenableBuilder(
            listenable: widget.changes,
            builder: (context, _) {
              final game = widget.position();
              final enabled = game.canPlay && game.board.isEmpty(_selected);
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Bàn Caro phóng to',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Đóng',
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        game.status,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),

                    Semantics(
                      liveRegion: true,
                      child: Text(
                        '${caroCoordinates(_selected)} · ${game.board.cells[_selected]?.label ?? 'Ô trống'}',
                      ),
                    ),
                    Center(
                      child: SizedBox.fromSize(
                        size: _viewport,
                        child: InteractiveViewer(
                          transformationController: _transform,
                          constrained: false,
                          scaleEnabled: false,
                          minScale: 1,
                          maxScale: 1,
                          child: SizedBox.square(
                            dimension: _side,
                            child: CaroGrid(
                              board: game.board,
                              selected: _selected,
                              lastMove: game.lastMove,
                              winningLine: game.winningLine,
                              reviewPlayed: widget.reviewPlayed,
                              reviewSuggested: widget.reviewSuggested,
                              onTap: _select,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final (dr, dc, icon, label) in [
                          (0, -1, Icons.arrow_back, 'Sang trái'),
                          (-1, 0, Icons.arrow_upward, 'Lên một hàng'),
                          (1, 0, Icons.arrow_downward, 'Xuống một hàng'),
                          (0, 1, Icons.arrow_forward, 'Sang phải'),
                        ])
                          IconButton.outlined(
                            tooltip: label,
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: () => _moveCursor(dr, dc),
                            icon: Icon(icon),
                          ),
                      ],
                    ),
                    FilledButton(
                      onPressed: enabled
                          ? () => widget.onPlay(_selected)
                          : null,
                      child: const Text('Đánh vào ô đã chọn'),
                    ),
                    if (widget.actions case final actions?) actions(),
                  ],
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
