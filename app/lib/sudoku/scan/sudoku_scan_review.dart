import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/neuro_theme.dart';
import '../sudoku_board.dart';
import '../sudoku_grid.dart';
import '../sudoku_keypad.dart';
import '../sudoku_solver.dart';
import 'sudoku_ocr.dart';

class SudokuScanReview extends StatefulWidget {
  const SudokuScanReview({this.scan, super.key});

  final SudokuScan? scan;

  @override
  State<SudokuScanReview> createState() => _SudokuScanReviewState();
}

class _SudokuScanReviewState extends State<SudokuScanReview> {
  late final List<int> _digits =
      widget.scan?.values.toList() ?? List.filled(81, 0);
  late final Set<int> _uncertain = {...?widget.scan?.uncertain};
  SudokuSolveResult? _result;
  bool _working = false;
  int? _selected;

  void _change(int value) {
    final cell = _selected;
    if (cell == null) return;
    setState(() {
      _digits[cell] = value;
      _uncertain.remove(cell);
      _result = null;
    });
  }

  Future<void> _solve() async {
    setState(() => _working = true);
    final result = await compute(solveImportedSudoku, _digits.toList());
    if (!mounted) return;
    setState(() {
      _working = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final solution = result?.solution;
    final board = SudokuBoard(_digits)
      ..selected = solution == null ? _selected : null;
    if (solution != null) board.restoreValues(solution, {});
    return Scaffold(
      appBar: AppBar(
        title: Text(
          solution == null ? 'Kiểm tra đề Sudoku' : 'Lời giải Sudoku',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(NeuroTheme.gutter),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 456),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if (solution != null)
                      const Text(
                        'Số in đậm là số đề đã xác nhận. Các số còn lại do bộ giải điền.',
                      )
                    else if (widget.scan == null)
                      const Text('Chọn từng ô để nhập chữ số có sẵn trong đề.')
                    else
                      const Text(
                        'Đối chiếu các số với ảnh. Chọn ô để sửa hoặc xác nhận là ô trống.',
                      ),
                    if (_uncertain.isNotEmpty)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          '${_uncertain.length} ô cần kiểm tra được đánh dấu hỏi.',
                          style: const TextStyle(color: NeuroTheme.sudoku),
                        ),
                      ),
                    SudokuGrid(
                      board: board,
                      review: _uncertain,
                      onSelect: _working || solution != null
                          ? null
                          : (cell) => setState(() => _selected = cell),
                    ),
                    if (solution == null) ...[
                      if (_selected case final cell?)
                        Text(
                          'Đã chọn hàng ${cell ~/ 9 + 1}, cột ${cell % 9 + 1}',
                        ),
                      SudokuKeypad(
                        digitsEnabled: _selected != null && !_working,
                        eraseEnabled: _selected != null && !_working,
                        onDigit: _change,
                        onErase: () => _change(0),
                      ),
                      if (result != null || board.conflicts.isNotEmpty)
                        Semantics(
                          liveRegion: true,
                          child: Text(switch (result?.status ??
                              SudokuSolveStatus.conflict) {
                            SudokuSolveStatus.conflict =>
                              'Có số trùng trong hàng, cột hoặc khối.',
                            SudokuSolveStatus.unsolvable => 'Đề không có nghiệm. Hãy kiểm tra chữ số đã nhập.',
                            SudokuSolveStatus.multiple => 'Đề có nhiều nghiệm. Hãy kiểm tra xem có thiếu số không.',
                            SudokuSolveStatus.budget => 'Chưa xác định được lời giải. Hãy kiểm tra lại đề.',
                            SudokuSolveStatus.unique => '',
                          }, style: const TextStyle(color: NeuroTheme.error)),
                        ),
                      FilledButton(
                        onPressed:
                            _working ||
                                _uncertain.isNotEmpty ||
                                board.conflicts.isNotEmpty
                            ? null
                            : _solve,
                        child: Text(
                          _working ? 'Đang kiểm tra…' : 'Xem lời giải',
                        ),
                      ),
                    ] else
                      OutlinedButton(
                        onPressed: () => setState(() => _result = null),
                        child: const Text('Sửa đề'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        widget.scan == null
                            ? 'Quay lại nguồn ảnh'
                            : 'Quay lại ảnh',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
