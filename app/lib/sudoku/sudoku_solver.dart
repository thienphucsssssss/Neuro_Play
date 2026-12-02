enum SudokuSolveStatus { unique, conflict, unsolvable, multiple, budget }

typedef SudokuSolveResult = ({SudokuSolveStatus status, List<int>? solution});

SudokuSolveResult solveImportedSudoku(
  List<int> values, {
  int maxNodes = 250000,
}) {
  if (values.length != 81 || values.any((value) => value < 0 || value > 9)) {
    throw ArgumentError('Expected 81 digits from 0 to 9.');
  }
  final board = values.toList();
  final rows = List.filled(9, 0);
  final columns = List.filled(9, 0);
  final boxes = List.filled(9, 0);
  const digits = 0x3fe;

  int boxOf(int cell) => cell ~/ 27 * 3 + cell % 9 ~/ 3;
  int usedAt(int cell) =>
      rows[cell ~/ 9] | columns[cell % 9] | boxes[boxOf(cell)];
  void mark(int cell, int bit) {
    rows[cell ~/ 9] ^= bit;
    columns[cell % 9] ^= bit;
    boxes[boxOf(cell)] ^= bit;
  }

  for (var cell = 0; cell < 81; cell++) {
    if (board[cell] == 0) continue;
    final bit = 1 << board[cell];
    if (usedAt(cell) & bit != 0) {
      return (status: SudokuSolveStatus.conflict, solution: null);
    }
    mark(cell, bit);
  }

  List<int>? first;
  var count = 0;
  var nodes = 0;
  var exhausted = false;
  void search() {
    if (++nodes > maxNodes) {
      exhausted = true;
      return;
    }
    var best = -1;
    var mask = 0;
    var fewest = 10;
    for (var cell = 0; cell < 81; cell++) {
      if (board[cell] != 0) continue;
      final available = digits & ~usedAt(cell);
      if (available == 0) return;
      var size = 0;
      for (var bits = available; bits != 0; bits &= bits - 1) {
        size++;
      }
      if (size < fewest) {
        best = cell;
        mask = available;
        fewest = size;
        if (size == 1) break;
      }
    }
    if (best < 0) {
      count++;
      first ??= board.toList();
      return;
    }
    while (mask != 0 && count < 2 && !exhausted) {
      final bit = mask & -mask;
      mask ^= bit;
      board[best] = bit.bitLength - 1;
      mark(best, bit);
      search();
      mark(best, bit);
      board[best] = 0;
    }
  }

  search();
  if (exhausted) return (status: SudokuSolveStatus.budget, solution: null);
  return switch (count) {
    0 => (status: SudokuSolveStatus.unsolvable, solution: null),
    1 => (status: SudokuSolveStatus.unique, solution: first),
    _ => (status: SudokuSolveStatus.multiple, solution: null),
  };
}
