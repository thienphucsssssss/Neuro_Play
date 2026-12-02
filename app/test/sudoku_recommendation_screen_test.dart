import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/core/neuro_theme.dart';
import 'package:game_tri_tue/sudoku/sudoku_api.dart';
import 'package:game_tri_tue/sudoku/sudoku_puzzle.dart';
import 'package:game_tri_tue/sudoku/sudoku_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/sudoku_fixture.dart';

const beginner = SudokuRecommendation(
  difficulty: SudokuDifficulty.easy,
  sampleCount: 0,
  reason: SudokuRecommendationReason.newPlayer,
);

Future<void> openPicker(WidgetTester tester, SudokuApi api) =>
    tester.pumpWidget(
      MaterialApp(
        theme: NeuroTheme.light(),
        home: SudokuScreen(api: api, authorize: authorizeSudoku),
      ),
    );

void main() {
  testWidgets('shows a beginner suggestion and opens the recommended level', (
    tester,
  ) async {
    final api = _Api(() async => beginner);
    await openPicker(tester, api);
    await tester.pumpAndSettle();
    expect(find.text('Mức đề xuất: Dễ'), findsOneWidget);
    await tester.tap(find.text('Chơi mức đề xuất'));
    await tester.pumpAndSettle();
    expect(api.started, [SudokuDifficulty.easy]);
    expect(find.textContaining('Mức dễ'), findsOneWidget);
  });

  testWidgets('manual choice remains available when the suggestion fails', (
    tester,
  ) async {
    final api = _Api(() async => throw Exception('Unavailable'));
    await openPicker(tester, api);
    await tester.pumpAndSettle();
    expect(find.text('Chơi mức đề xuất'), findsNothing);
    await tester.tap(find.text('Khó'));
    await tester.pumpAndSettle();
    expect(api.started, [SudokuDifficulty.hard]);
  });

  testWidgets('ignores a suggestion that returns after the screen closes', (
    tester,
  ) async {
    final pending = Completer<SudokuRecommendation>();
    final api = _Api(() => pending.future);
    await openPicker(tester, api);
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(beginner);
    await tester.pump();
    expect(api.started, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancels a pending suggestion when the player picks a level', (
    tester,
  ) async {
    final api = _Api(() => Completer<SudokuRecommendation>().future);
    await openPicker(tester, api);
    await tester.pump();
    await tester.tap(find.text('Khó'));
    expect(api.request.isCancelled, isTrue);
    await tester.pumpAndSettle();
    expect(api.started, [SudokuDifficulty.hard]);
  });
}

final class _Api implements SudokuApi, SudokuRecommendationApi {
  _Api(this.loadRecommendation);

  final Future<SudokuRecommendation> Function() loadRecommendation;
  final started = <SudokuDifficulty>[];
  late CancelToken request;

  @override
  Future<SudokuRecommendation> sudokuRecommendation(
    String token,
    CancelToken cancel,
  ) {
    request = cancel;
    return Future.any([
      loadRecommendation(),
      cancel.whenCancel.then<SudokuRecommendation>((error) => throw error),
    ]);
  }

  @override
  Future<SudokuPuzzle> newSudoku(
    String token,
    SudokuDifficulty difficulty,
  ) async {
    started.add(difficulty);
    return fixtureSudoku(difficulty);
  }

  @override
  Future<SudokuMoveReceipt> moveSudoku(String token, SudokuMove move) =>
      throw StateError('Unexpected move');

  @override
  Future<SudokuResult> submitSudoku(
    String token,
    String sessionId,
    List<int> board,
  ) => throw StateError('Unexpected submit');
}
