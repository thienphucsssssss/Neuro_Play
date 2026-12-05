import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:game_tri_tue/core/daily_progress.dart';
import 'package:game_tri_tue/core/daily_progress_widgets.dart';

DailyProgress snapshot(int sudoku, String? earnedOn) => DailyProgress.fromJson({
  'localDate': '2026-12-05',
  'syncedAt': '2026-12-05T08:00:00Z',
  'streak': 3,
  'longestStreak': 3,
  'tasks': [
    {'code': 'sudoku', 'completed': sudoku, 'target': 1},
    {'code': 'ranked', 'completed': 0, 'target': 1},
  ],
  'badges': [
    {'code': 'streak-3', 'progress': 3, 'target': 3, 'earnedOn': earnedOn},
  ],
});

void main() {
  testWidgets('shows mission actions and an earned badge with its date', (
    tester,
  ) async {
    var sudokuOpens = 0;
    Widget screen(int sudoku) => MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [
            DailyMissions(
              progress: snapshot(sudoku, '2026-12-05'),
              onSudoku: () => sudokuOpens++,
              onRanked: () {},
            ),
            PracticeBadges(progress: snapshot(sudoku, '2026-12-05')),
          ],
        ),
      ),
    );

    await tester.pumpWidget(screen(0));
    expect(find.text('0/2'), findsOneWidget);
    await tester.tap(find.text('Giải một ván Sudoku'));
    expect(sudokuOpens, 1);

    await tester.pumpWidget(screen(1));
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('Đã xong'), findsOneWidget);
    await tester.tap(find.text('3 ngày liên tiếp'));
    await tester.pumpAndSettle();
    expect(find.text('Đạt ngày 05/12/2026'), findsOneWidget);
  });

  testWidgets('uses the current streak for remaining days after a break', (
    tester,
  ) async {
    final progress = DailyProgress.fromJson({
      'localDate': '2026-12-05',
      'syncedAt': '2026-12-05T08:00:00Z',
      'streak': 0,
      'longestStreak': 6,
      'tasks': [],
      'badges': [
        {'code': 'streak-7', 'progress': 6, 'target': 7, 'earnedOn': null},
      ],
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PracticeBadges(progress: progress)),
      ),
    );
    await tester.tap(find.text('7 ngày liên tiếp'));
    await tester.pumpAndSettle();
    expect(find.text('Còn 7 ngày đến mốc'), findsOneWidget);
  });

  test('schedules rollover at Vietnam midnight from the server clock', () {
    final data = snapshot(0, null);
    expect(data.nextDay, DateTime.utc(2026, 12, 5, 17));
  });
}
