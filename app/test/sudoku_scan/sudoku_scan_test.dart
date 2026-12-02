import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/sudoku/scan/sudoku_ocr.dart';
import 'package:game_tri_tue/sudoku/sudoku_solver.dart';

import '../support/sudoku_fixture.dart';

void main() {
  test('checks uniqueness, conflicts and the work limit', () {
    final unique = solveImportedSudoku([...solvedSudoku]..[0] = 0);
    expect(unique.status, SudokuSolveStatus.unique);
    expect(unique.solution, solvedSudoku);
    final duplicate = solveImportedSudoku([...solvedSudoku]..[0] = 2);
    expect(duplicate.status, SudokuSolveStatus.conflict);
    expect(duplicate.solution, isNull);
    expect(
      solveImportedSudoku(List.filled(81, 0)).status,
      SudokuSolveStatus.multiple,
    );
    expect(
      solveImportedSudoku(List.filled(81, 0), maxNodes: 1).status,
      SudokuSolveStatus.budget,
    );
  });

  test(
    'maps recognized digits by cell and flags ambiguous or unrecognized ink',
    () {
      final scan = mapSudokuGlyphs(
        [
          (text: '5', bounds: const Rect.fromLTWH(0.03, 0.03, 0.03, 0.05)),
          (text: '2', bounds: const Rect.fromLTWH(0.14, 0.03, 0.02, 0.05)),
          (text: '6', bounds: const Rect.fromLTWH(0.17, 0.03, 0.02, 0.05)),
          (text: '1', bounds: const Rect.fromLTWH(0.21, 0.03, 0.025, 0.05)),
        ],
        {0, 1, 2, 3},
      );
      expect(scan.values.take(4), [5, 0, 0, 0]);
      expect(scan.uncertain, {1, 2, 3});
    },
  );
}
