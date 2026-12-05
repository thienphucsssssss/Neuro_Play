import 'package:dio/dio.dart';

import 'sudoku_board.dart';

enum SudokuHintTechnique { review, nakedSingle, hiddenSingle, candidates }

final class SudokuHint {
  const SudokuHint({
    required this.technique,
    required this.targetCell,
    required this.candidates,
    required this.evidenceCells,
    required this.boardRevision,
    this.unit,
  });

  final SudokuHintTechnique technique;
  final int targetCell;
  final List<int> candidates;
  final Set<int> evidenceCells;
  final int boardRevision;
  final int? unit;

  int? get digit => switch (technique) {
    SudokuHintTechnique.nakedSingle ||
    SudokuHintTechnique.hiddenSingle => candidates.single,
    _ => null,
  };

  String get title => switch (technique) {
    SudokuHintTechnique.review => 'Kiểm tra ô đã điền',
    SudokuHintTechnique.nakedSingle => 'Chỉ còn một khả năng',
    SudokuHintTechnique.hiddenSingle => 'Chỉ còn một vị trí',
    SudokuHintTechnique.candidates => 'Rà soát các số có thể điền',
  };

  String get explanation => switch (technique) {
    SudokuHintTechnique.review =>
      'Hãy sửa hoặc xóa số chưa đúng trước khi suy luận từ các ô xung quanh.',
    SudokuHintTechnique.nakedSingle => 'Đối chiếu các ô được đánh dấu trong hàng, cột và khối. Các số đã có loại trừ mọi khả năng trừ một.',
    SudokuHintTechnique.hiddenSingle =>
      'Các ô trống khác trong ${_unitLabel(unit!)} đều bị loại cho một chữ số. Chỉ ô được chọn còn có thể nhận số đó.',
    SudokuHintTechnique.candidates =>
      'Sau khi loại các số đã có trong hàng, cột và khối, ô này còn các khả năng ${candidates.join(', ')}.',
  };

  Map<String, Object> toJson() => {
    'moveNo': boardRevision,
    'technique': technique.name,
    'targetCell': targetCell,
    'candidates': candidates,
    'unit': ?unit,
  };
}

String _unitLabel(int unit) => switch (unit) {
  < 9 => 'hàng ${unit + 1}',
  < 18 => 'cột ${unit - 8}',
  _ => 'khối ${unit - 17}',
};

typedef CoachExplanation = ({String text, bool fromAi});
typedef OpenedSudokuHint = ({
  Map<String, dynamic> step,
  CoachExplanation explanation,
  int balance,
});

abstract interface class SudokuCoachApi {
  Future<OpenedSudokuHint> explainSudoku(
    String token,
    String sessionId,
    SudokuHint hint,
    CancelToken cancel,
  );
}

SudokuHint confirmedSudokuHint(
  Map<String, dynamic> step,
  SudokuBoard board,
  int revision,
) {
  if (step
      case {
        'technique': final String technique,
        'targetCell': final int cell,
        'candidates': final List digits,
      }
      when cell >= 0 &&
          cell < 81 &&
          board.valueAt(cell) == 0 &&
          digits.isNotEmpty &&
          digits.every((digit) => digit is int && digit >= 1 && digit <= 9)) {
    final kind = SudokuHintTechnique.values.byName(technique);
    final unit = step['unit'];
    final evidence = switch (kind) {
      SudokuHintTechnique.hiddenSingle
          when unit is int && unit >= 0 && unit < 27 =>
        SudokuBoard.units[unit].where((index) => index != cell).toSet(),
      SudokuHintTechnique.nakedSingle || SudokuHintTechnique.candidates =>
        SudokuBoard.units
            .where((line) => line.contains(cell))
            .expand((line) => line)
            .where((index) => board.valueAt(index) != 0)
            .toSet(),
      _ => throw const FormatException('Invalid Sudoku hint technique'),
    };
    if (kind != SudokuHintTechnique.candidates && digits.length != 1) {
      throw const FormatException('Invalid Sudoku hint candidates');
    }
    return SudokuHint(
      technique: kind,
      targetCell: cell,
      candidates: digits.cast<int>(),
      evidenceCells: evidence,
      boardRevision: revision,
      unit: unit is int ? unit : null,
    );
  }
  throw const FormatException('Invalid Sudoku hint receipt');
}

SudokuHint? findSudokuHint(SudokuBoard board, int revision) {
  final errors = {
    ...board.conflicts,
    for (var index = 0; index < 81; index++)
      if (board.isWrong(index)) index,
  };
  if (errors.isNotEmpty) {
    final editable = errors.where((cell) => !board.isGiven(cell));
    final wrong = editable.where(board.isWrong);
    final selected = board.selected;
    final target = selected != null && wrong.contains(selected)
        ? selected
        : wrong.firstOrNull ?? editable.firstOrNull;
    if (target == null) return null;
    return SudokuHint(
      technique: SudokuHintTechnique.review,
      targetCell: target,
      candidates: const [],
      evidenceCells: errors,
      boardRevision: revision,
    );
  }

  final options = <int, List<int>>{
    if (board.selected case final selected? when board.valueAt(selected) == 0)
      selected: board.candidatesAt(selected),
    for (var index = 0; index < 81; index++)
      if (board.valueAt(index) == 0 && index != board.selected)
        index: board.candidatesAt(index),
  };
  for (final entry in options.entries) {
    if (entry.value.length == 1) {
      final seen = SudokuBoard.units
          .where((unit) => unit.contains(entry.key))
          .expand((unit) => unit);
      return SudokuHint(
        technique: SudokuHintTechnique.nakedSingle,
        targetCell: entry.key,
        candidates: entry.value,
        evidenceCells: seen.where((cell) => board.valueAt(cell) != 0).toSet(),
        boardRevision: revision,
      );
    }
  }

  for (final (index, unit) in SudokuBoard.units.indexed) {
    for (var digit = 1; digit <= 9; digit++) {
      final candidates = unit.where(
        (cell) => options[cell]?.contains(digit) ?? false,
      );
      if (candidates.length == 1) {
        final target = candidates.single;
        return SudokuHint(
          technique: SudokuHintTechnique.hiddenSingle,
          targetCell: target,
          candidates: [digit],
          evidenceCells: unit.where((cell) => cell != target).toSet(),
          boardRevision: revision,
          unit: index,
        );
      }
    }
  }
  if (options.isEmpty) return null;
  final target = options.entries.first;
  return SudokuHint(
    technique: SudokuHintTechnique.candidates,
    targetCell: target.key,
    candidates: target.value,
    evidenceCells: const {},
    boardRevision: revision,
  );
}
