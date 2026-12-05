import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/caro/caro_analysis.dart';
import 'package:game_tri_tue/games/caro/caro_board.dart';
import 'package:game_tri_tue/games/caro/caro_grid.dart';
import 'package:game_tri_tue/games/caro/caro_replay.dart';
import 'package:material_ui/material_ui.dart';

List<CaroMove> _game(List<int> x, List<int> o) => [
  for (var i = 0; i < x.length; i++) ...[
    (index: x[i], mark: CaroMark.x),
    if (i < o.length) (index: o[i], mark: CaroMark.o),
  ],
];

void main() {
  test(
    'identifies an immediate diagonal win and stops annotating after a win',
    () {
      final moves = _game([0, 16, 32, 48, 90, 64], [15, 46, 75, 105, 123]);
      final findings = analyzeCaro(moves);
      expect(findings, [
        (
          ply: 9,
          reason: CaroReviewReason.missedWin,
          playedCell: 90,
          suggestedCell: 64,
        ),
      ]);
    },
  );

  test('suggests a real block and never calls a double threat blockable', () {
    expect(analyzeCaro(_game([30, 62, 93, 126, 151], [0, 1, 2, 3])), [
      (
        ply: 9,
        reason: CaroReviewReason.missedBlock,
        playedCell: 151,
        suggestedCell: 4,
      ),
    ]);
    expect(analyzeCaro(_game([30, 62, 93, 126, 151], [5, 6, 7, 8])), isEmpty);
  });

  test('an immediate win takes precedence over blocking', () {
    expect(analyzeCaro(_game([30, 31, 32, 33, 34], [0, 1, 2, 3])), isEmpty);
  });

  test('limits findings to three in original order within the same class', () {
    final moves = _game(
      [0, 1, 2, 3, 61, 77, 109, 125, 4],
      [30, 46, 79, 106, 137, 168, 183, 215],
    );
    expect(analyzeCaro(moves).map((finding) => finding.ply), [9, 11, 13]);
  });

  testWidgets(
    'jumps to a finding, previews the alternative, then returns to real moves',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final moves = _game([0, 16, 32, 48, 90, 64], [15, 46, 75, 105, 123]);
      await tester.pumpWidget(
        MaterialApp(
          home: CaroReplay(
            moves: moves,
            winningLine: const [0, 16, 32, 48, 64],
          ),
        ),
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('Phân tích ván'));
        await tester.pump();
        for (
          var i = 0;
          i < 40 && find.text('Bỏ lỡ nước thắng ngay').evaluate().isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
          await tester.pump();
        }
      });
      final finding = find.text('Bỏ lỡ nước thắng ngay');
      await tester.ensureVisible(finding);
      await tester.tap(finding);
      await tester.pumpAndSettle();
      expect(find.text('Trước nước 9'), findsOneWidget);
      CaroGrid grid() => tester.widget<CaroGrid>(find.byType(CaroGrid));
      expect(grid().reviewPlayed, 90);
      expect(grid().reviewSuggested, 64);
      expect(grid().board.cells[64], isNull);
      final preview = find.text('Xem nước đề xuất');
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(grid().board.cells[64], CaroMark.x);
      expect(
        find.descendant(
          of: find.byType(CaroGrid),
          matching: find.byIcon(Icons.cancel_outlined),
        ),
        findsOneWidget,
      );
      final zoom = find.text('Phóng to bàn cờ');
      await tester.ensureVisible(zoom);
      await tester.tap(zoom);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(CaroGrid).last,
          matching: find.byIcon(Icons.cancel_outlined),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      final actual = find.text('Xem nước đã đánh');
      await tester.ensureVisible(actual);
      await tester.tap(actual);
      await tester.pumpAndSettle();
      expect(grid().board.cells[64], isNull);
      expect(grid().board.cells[90], CaroMark.x);
      expect(grid().reviewSuggested, isNull);
    },
  );

  testWidgets(
    'discarding a replay during analysis leaves the replacement board untouched',
    (tester) async {
      final previous = _game([0, 16, 32, 48, 90, 64], [15, 46, 75, 105, 123]);
      final next = _game([112], [113]);
      Widget page(List<CaroMove> moves, String key) => MaterialApp(
        home: CaroReplay(
          key: ValueKey(key),
          moves: moves,
          winningLine: const [],
        ),
      );
      await tester.pumpWidget(page(previous, 'previous'));
      final analyze = find.text('Phân tích ván');
      await tester.ensureVisible(analyze);
      await tester.runAsync(() async {
        await tester.tap(analyze);
        await tester.pumpWidget(page(next, 'new account'));
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await tester.pump();
      });
      expect(find.text('Nước 0 / 2'), findsOneWidget);
      expect(find.text('Bỏ lỡ nước thắng ngay'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
