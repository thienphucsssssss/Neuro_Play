import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_controller.dart';
import '../../auth/auth_models.dart';
import '../../core/neuro_theme.dart';
import '../../scores/competition_api.dart';
import '../game_widgets.dart';
import 'caro_analysis.dart';
import 'caro_board.dart';
import 'caro_grid.dart';
import 'caro_zoom.dart';

const _title = 'Xem lại ván Caro';

class SavedCaroReplay extends StatefulWidget {
  const SavedCaroReplay({required this.load, super.key});
  final Future<CaroReplayRecord> Function() load;

  @override
  State<SavedCaroReplay> createState() => _SavedCaroReplayState();
}

class _SavedCaroReplayState extends State<SavedCaroReplay> {
  late Future<CaroReplayRecord> _pending = Future.microtask(widget.load);

  @override
  Widget build(BuildContext context) => FutureBuilder<CaroReplayRecord>(
    future: _pending,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LocalGamePage(
          title: _title,
          children: [
            Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Đang tải ván Caro',
              ),
            ),
          ],
        );
      }
      if (snapshot.data case final record?) {
        final board = CaroBoard.fromMoves(record.moves);
        return CaroReplay(
          moves: record.moves,
          winningLine: board.winningLine(record.moves.last.index),
          summary: '${record.difficulty.label} · ${record.outcome.label}',
        );
      }
      final error = snapshot.error;
      final unavailable =
          error is AuthRequestException && error.statusCode == 404;
      return LocalGamePage(
        title: _title,
        children: [
          Text(
            unavailable
                ? 'Chưa có dữ liệu xem lại'
                : error is Exception
                ? authErrorMessage(error)
                : 'Chưa thể tải ván Caro.',
          ),
          if (!unavailable)
            OutlinedButton(
              onPressed: () {
                final next = Future.microtask(widget.load);
                setState(() {
                  _pending = next;
                });
              },
              child: const Text('Thử lại'),
            ),
        ],
      );
    },
  );
}

class CaroReplay extends StatefulWidget {
  const CaroReplay({
    required this.moves,
    required this.winningLine,
    this.summary,
    super.key,
  });
  final List<CaroMove> moves;
  final List<int> winningLine;
  final String? summary;

  @override
  State<CaroReplay> createState() => _CaroReplayState();
}

class _CaroReplayState extends State<CaroReplay> {
  final _boardKey = GlobalKey();
  int _step = 0;
  List<CaroFinding>? _findings;
  CaroFinding? _selected;
  bool _preview = false;
  bool _failed = false;
  Future<List<CaroFinding>>? _analysis;

  void _goTo(int step) => setState(() {
    _step = step;
    _selected = null;
    _preview = false;
  });

  void _inspect(CaroFinding finding) {
    setState(() {
      _step = finding.ply - 1;
      _selected = finding;
      _preview = false;
    });
    _showBoard();
  }

  void _showBoard() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_boardKey.currentContext case final boardContext? when mounted) {
        Scrollable.ensureVisible(
          boardContext,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
    });
  }

  Future<void> _analyze() async {
    if (_analysis != null) return;
    final task = compute(analyzeCaro, List<CaroMove>.of(widget.moves));
    setState(() {
      _analysis = task;
      _failed = false;
    });
    try {
      final findings = await task;
      if (mounted && identical(_analysis, task)) {
        setState(() => _findings = findings);
      }
    } on Exception {
      if (mounted && identical(_analysis, task)) setState(() => _failed = true);
    } finally {
      if (mounted && identical(_analysis, task)) {
        setState(() => _analysis = null);
      }
    }
  }

  @override
  void didUpdateWidget(CaroReplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (listEquals(widget.moves, oldWidget.moves)) return;
    _step = 0;
    _findings = null;
    _selected = null;
    _preview = false;
    _failed = false;
    _analysis = null;
  }

  void _zoom(CaroBoard board, int? last, List<int> line, String status) =>
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => CaroZoom(
          changes: const AlwaysStoppedAnimation(0),
          position: () => (
            board: board,
            lastMove: last,
            winningLine: line,
            canPlay: false,
            status: status,
          ),
          onPlay: (_) {},
          reviewPlayed: _selected?.playedCell,
          reviewSuggested: _selected?.suggestedCell,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final end = _step == widget.moves.length;
    final last = _step == 0 ? null : widget.moves[_step - 1];
    final selected = _selected;
    final actual = CaroBoard.fromMoves(widget.moves.take(_step));
    final board = _preview && selected != null
        ? actual.place(selected.suggestedCell, CaroMark.x) ?? actual
        : actual;
    final status = selected == null
        ? 'Nước $_step / ${widget.moves.length}'
              '${last == null ? '' : ' · ${last.mark.label} · ${caroCoordinates(last.index)}'}'
        : _preview
        ? 'Minh họa nước ${selected.ply}'
        : 'Trước nước ${selected.ply}';
    final line = end ? widget.winningLine : const <int>[];
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final boardPane = Column(
      key: _boardKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (widget.summary case final summary?) Text(summary),
        Semantics(
          liveRegion: true,
          child: Text(status, style: Theme.of(context).textTheme.titleMedium),
        ),
        CaroGrid(
          board: board,
          lastMove: selected == null ? last?.index : null,
          winningLine: line,
          reviewPlayed: selected?.playedCell,
          reviewSuggested: selected?.suggestedCell,
        ),
        Row(
          spacing: 6,
          children: [
            IconButton.outlined(
              tooltip: 'Về đầu',
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              onPressed: _step == 0 && selected == null ? null : () => _goTo(0),
              icon: const Icon(Icons.first_page),
            ),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: _step == 0 ? null : () => _goTo(_step - 1),
                child: const Text('Lùi một nước', textAlign: TextAlign.center),
              ),
            ),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: end ? null : () => _goTo(_step + 1),
                child: const Text('Tiến một nước', textAlign: TextAlign.center),
              ),
            ),
            IconButton.outlined(
              tooltip: 'Về cuối',
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              onPressed: end ? null : () => _goTo(widget.moves.length),
              icon: const Icon(Icons.last_page),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _zoom(board, last?.index, line, status),
            icon: const Icon(Icons.zoom_in),
            label: const Text('Phóng to bàn cờ'),
          ),
        ),
      ],
    );
    final reviewPane = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (_findings == null)
          FilledButton.icon(
            onPressed: _analysis == null ? _analyze : null,
            icon: const Icon(Icons.insights_outlined),
            label: Text(
              _analysis != null
                  ? 'Đang phân tích…'
                  : _failed
                  ? 'Thử lại phân tích'
                  : 'Phân tích ván',
            ),
          ),
        if (_failed) const Text('Chưa thể phân tích ván này.'),
        if (_findings case final findings?) ...[
          Text(
            'Nhận xét ván đấu',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (findings.isEmpty)
            const Text('Không phát hiện lỗi chiến thuật rõ ràng.'),
          for (final finding in findings)
            ListTile(
              tileColor: NeuroTheme.card,
              selectedTileColor: NeuroTheme.primaryContainer,
              selected: selected == finding,
              minTileHeight: NeuroTheme.touch,
              title: Text(finding.reason.label),
              subtitle: Text('Nước ${finding.ply}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _inspect(finding),
            ),
        ],
        if (selected != null)
          _FindingCard(
            finding: selected,
            preview: _preview,
            onPreview: () {
              setState(() => _preview = !_preview);
              _showBoard();
            },
            onActual: () {
              _goTo(selected.ply);
              _showBoard();
            },
          ),
      ],
    );
    return LocalGamePage(
      title: _title,
      maxWidth: wide ? 840 : 480,
      children: [
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Expanded(flex: 4, child: boardPane),
              Expanded(flex: 3, child: reviewPane),
            ],
          )
        else ...[
          boardPane,
          reviewPane,
        ],
      ],
    );
  }
}

class _FindingCard extends StatelessWidget {
  const _FindingCard({
    required this.finding,
    required this.preview,
    required this.onPreview,
    required this.onActual,
  });
  final CaroFinding finding;
  final bool preview;
  final VoidCallback onPreview;
  final VoidCallback onActual;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: NeuroTheme.caroFill,
      borderRadius: BorderRadius.circular(NeuroTheme.cardRadius),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            finding.reason.label,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            finding.reason == CaroReviewReason.missedWin
                ? 'Đánh vào ô đề xuất để nối đủ năm quân X và thắng ngay.'
                : 'Đánh vào ô đề xuất để chặn nước thắng ngay của O.',
          ),
          _coordinate(Icons.close, 'Bạn đã đánh', finding.playedCell),
          _coordinate(
            Icons.star_outline,
            'Nước đề xuất',
            finding.suggestedCell,
          ),
          OutlinedButton(
            onPressed: onPreview,
            child: Text(preview ? 'Ẩn nước đề xuất' : 'Xem nước đề xuất'),
          ),
          TextButton(
            onPressed: onActual,
            child: const Text('Xem nước đã đánh'),
          ),
        ],
      ),
    ),
  );

  Widget _coordinate(IconData icon, String label, int cell) => Row(
    spacing: 8,
    children: [
      Icon(icon, size: 20),
      Expanded(child: Text('$label · ${caroCoordinates(cell)}')),
    ],
  );
}
