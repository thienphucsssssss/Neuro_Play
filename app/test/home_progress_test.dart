import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/core/home_progress.dart';
import 'package:game_tri_tue/core/neuro_theme.dart';
import 'package:game_tri_tue/core/practice_progress.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('distinguishes each weekly state on a small Android layout', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: NeuroTheme.light(),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: Scaffold(
            body: HomeProgress(
              today: DateTime(2026, 12, 10),
              practice: const PracticeProgress.empty().record(
                'sudoku',
                DateTime(2026, 12, 7),
              ),
              missionXp: 10,
              weekPlayedDates: {DateTime(2026, 12, 9)},
            ),
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Thứ 2, đã chơi'), findsOneWidget);
    expect(find.bySemanticsLabel('Thứ 3, bỏ lỡ'), findsOneWidget);
    expect(find.bySemanticsLabel('Thứ 4, đã chơi'), findsOneWidget);
    expect(find.bySemanticsLabel('Thứ 5, hôm nay, chưa chơi'), findsOneWidget);
    expect(find.bySemanticsLabel('Thứ 6, sắp tới'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.remove_rounded), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
    expect(find.byIcon(Icons.circle), findsNWidgets(3));
    expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
