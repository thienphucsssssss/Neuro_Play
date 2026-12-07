import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:game_tri_tue/core/daily_progress.dart';
import 'package:game_tri_tue/core/daily_progress_widgets.dart';

DailyProgress snapshot(int sudoku, String? earnedOn, {int ranked = 0}) =>
    DailyProgress.fromJson({
      'localDate': '2026-12-05',
      'syncedAt': '2026-12-05T08:00:00Z',
      'streak': 3,
      'longestStreak': 3,
      'missionXp': (sudoku + ranked) * 10,
      'chestPoints': 4,
      'chestAwarded': sudoku + ranked == 2,
      'tasks': [
        {
          'code': 'sudoku',
          'completed': sudoku,
          'target': 1,
          'rewardXp': 10,
          'rewardPoints': 3,
          'rewarded': sudoku == 1,
        },
        {
          'code': 'ranked',
          'completed': ranked,
          'target': 1,
          'rewardXp': 10,
          'rewardPoints': 3,
          'rewarded': ranked == 1,
        },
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
    Widget screen(int sudoku, {int ranked = 0}) => MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [
            DailyMissions(
              progress: snapshot(sudoku, '2026-12-05', ranked: ranked),
              onSudoku: () => sudokuOpens++,
              onRanked: () {},
            ),
            PracticeBadges(progress: snapshot(sudoku, '2026-12-05')),
          ],
        ),
      ),
    );

    await tester.pumpWidget(screen(0));
    expect(find.text('0/2 hoàn thành'), findsOneWidget);
    expect(find.text('Hoàn thành hết hôm nay'), findsNothing);
    expect(
      find.textContaining('Caro: chơi hết ván Xếp hạng với máy'),
      findsOneWidget,
    );
    expect(find.text('+10 XP'), findsNWidgets(2));
    expect(find.text('+3 điểm'), findsNWidgets(2));
    final sudoku = find.text('Giải một ván Sudoku');
    final rankedTask = find.text('Hoàn thành một ván Xếp hình hoặc Caro');
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: sudoku, matching: find.byType(Card)),
        matching: find.text('Chơi'),
      ),
    );
    expect(sudokuOpens, 1);

    await tester.pumpWidget(screen(1));
    expect(find.text('1/2 hoàn thành'), findsOneWidget);
    expect(find.text('Đã xong'), findsOneWidget);
    expect(
      tester.getTopLeft(rankedTask).dy,
      lessThan(tester.getTopLeft(sudoku).dy),
    );
    await tester.pumpWidget(screen(1, ranked: 1));
    expect(find.text('2/2 hoàn thành'), findsOneWidget);
    expect(find.text('Hoàn thành hết hôm nay'), findsOneWidget);
    expect(find.text('Rương đã mở'), findsOneWidget);
    expect(find.text('+4 điểm'), findsOneWidget);
    expect(find.text('Chơi'), findsNothing);
    await tester.ensureVisible(find.text('3 ngày liên tiếp'));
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

  test(
    'chest celebration survives a closed sheet and is consumed once',
    () async {
      var completed = false;
      final controller = DailyProgressController(
        () async => snapshot(1, null, ranked: completed ? 1 : 0),
      );
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(controller.takeChestCelebration('2026-12-05'), isFalse);
      completed = true;
      await controller.refresh();
      expect(controller.progress?.missionXp, 20);
      expect(controller.takeChestCelebration('2026-12-04'), isFalse);
      expect(controller.takeChestCelebration('2026-12-05'), isTrue);
      await controller.refresh();
      expect(controller.takeChestCelebration('2026-12-05'), isFalse);
    },
  );

  test('schedules rollover at Vietnam midnight from the server clock', () {
    final data = snapshot(0, null);
    expect(data.nextDay, DateTime.utc(2026, 12, 5, 17));
  });
}
