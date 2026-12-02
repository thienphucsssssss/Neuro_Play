import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/sudoku/sudoku_board.dart';
import 'package:game_tri_tue/sudoku/sudoku_coach.dart';

import 'support/sudoku_fixture.dart';

void main() {
  test('identifies a single candidate without changing the board', () {
    final givens = [...solvedSudoku]..[0] = 0;
    final board = SudokuBoard(givens);
    final hint = findSudokuHint(board, 7)!;
    expect(hint.technique, SudokuHintTechnique.nakedSingle);
    expect(hint.targetCell, 0);
    expect(hint.candidates, [1]);
    expect(hint.evidenceCells, containsAll([1, 2, 3, 4, 5, 6, 7, 8]));
    expect(hint.boardRevision, 7);
    expect(board.valueAt(0), 0);
  });

  test('finds the only place for a digit when the cell has other options', () {
    const puzzle =
        '000400009000000020009103450000000000000890000000000007'
        '000070900608912000000000600';
    final board = SudokuBoard(puzzle.split('').map(int.parse).toList());
    final hint = findSudokuHint(board, 0)!;
    expect(board.candidatesAt(14), [5, 6, 7, 8, 9]);
    expect(hint.technique, SudokuHintTechnique.hiddenSingle);
    expect(hint.targetCell, 14);
    expect(hint.unit, 1);
    expect(hint.digit, 9);
    expect(hint.evidenceCells, {9, 10, 11, 12, 13, 15, 16, 17});
  });

  test('flags a wrong entry before suggesting any digit', () {
    final board = SudokuBoard([...solvedSudoku]..[0] = 0);
    board.confirmValue(0, 2, correct: false);
    board.selected = 1;
    final hint = findSudokuHint(board, 1)!;
    expect(hint.technique, SudokuHintTechnique.review);
    expect(hint.targetCell, 0);
    expect(hint.evidenceCells, contains(1));
    expect(hint.digit, isNull);
  });

  test(
    'gives a review hint without committing to a digit on an empty board',
    () {
      final board = SudokuBoard(List.filled(81, 0))..selected = 10;
      final hint = findSudokuHint(board, 0)!;
      expect(hint.technique, SudokuHintTechnique.candidates);
      expect(hint.targetCell, 10);
      expect(hint.candidates, [1, 2, 3, 4, 5, 6, 7, 8, 9]);
      expect(hint.digit, isNull);
    },
  );
}
