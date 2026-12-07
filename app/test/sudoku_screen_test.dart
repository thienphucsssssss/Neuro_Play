import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/core/neuro_theme.dart';
import 'package:game_tri_tue/core/practice_progress.dart';
import 'package:game_tri_tue/core/rewards_api.dart';
import 'package:game_tri_tue/core/rewards_panel.dart';
import 'package:game_tri_tue/sudoku/sudoku_api.dart';
import 'package:game_tri_tue/sudoku/sudoku_coach.dart';
import 'package:game_tri_tue/sudoku/sudoku_puzzle.dart';
import 'package:game_tri_tue/sudoku/sudoku_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/sudoku_fixture.dart';

void main() {
  testWidgets(
    'check-in grants points and Sudoku reveals only an unlocked hint',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(410, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _RewardsFixture();
      final rewards = RewardsController(api, authorizeSudoku);
      await rewards.refresh();
      await tester.pumpWidget(
        MaterialApp(
          home: SudokuScreen(
            api: api,
            rewards: rewards,
            authorize: authorizeSudoku,
            initialDifficulty: SudokuDifficulty.easy,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.text('Gợi ý · 5 điểm');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Xem số'), findsNothing);
      await tester.tap(find.text('Nhận 10 điểm'));
      await tester.pump();
      expect(find.byIcon(Icons.auto_awesome), findsNWidgets(5));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.auto_awesome), findsNothing);
      expect(rewards.balance, 10);
      final claimed = find.widgetWithText(FilledButton, 'Đã nhận');
      expect(tester.widget<FilledButton>(claimed).onPressed, isNull);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(find.text('Đang mở gợi ý…'), findsOneWidget);
      expect(find.text('Xem số'), findsNothing);
      expect(
        tester.widget<PopScope<void>>(find.byType(PopScope<void>)).canPop,
        isFalse,
      );
      api.confirm();
      await tester.pumpAndSettle();
      final retry = find.text('Thử lại gợi ý');
      expect(retry, findsOneWidget);
      expect(find.text('Xem số'), findsNothing);
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(rewards.balance, 5);
      expect(find.text('Xem số'), findsOneWidget);
      await tester.ensureVisible(find.text('Xem lại gợi ý'));
      await tester.tap(find.text('Xem lại gợi ý'));
      await tester.pumpAndSettle();
      expect(api.hintRequests, 3);
      expect(rewards.balance, 5);
      await tester.pumpWidget(const SizedBox.shrink());
      rewards.dispose();
    },
  );

  testWidgets('reduced motion still announces the check-in without sparks', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 880));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final rewards = RewardsController(_RewardsFixture(), authorizeSudoku);
    await rewards.refresh();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            disableAnimations: true,
            size: Size(320, 880),
          ),
          child: Scaffold(body: RewardsPanel(controller: rewards)),
        ),
      ),
    );
    expect(find.text('Thưởng tiếp ở ngày 3'), findsNothing);
    await tester.tap(find.byTooltip('Lịch điểm danh'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Thưởng tiếp ở ngày 3'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('+10 điểm'));
    await tester.pump();
    expect(find.text('Đã nhận'), findsOneWidget);
    expect(find.text('+10 điểm thưởng'), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome), findsNothing);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    rewards.dispose();
  });

  testWidgets('loads, retries, and confirms before discarding notes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var attempts = 0;
    final api = FakeSudokuApi()
      ..load = (difficulty) async {
        if (++attempts == 1) {
          throw const AuthRequestException('Mất kết nối');
        }
        return fixtureSudoku(difficulty);
      };
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      SudokuScreen(api: api, authorize: authorizeSudoku),
                ),
              ),
              child: const Text('Mở Sudoku'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở Sudoku'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn độ khó'), findsOneWidget);
    expect(find.text('Vừa'), findsOneWidget);
    expect(find.text('Khó'), findsOneWidget);
    await tester.tap(find.text('Dễ'));
    await tester.pumpAndSettle();
    expect(find.text('Mất kết nối'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();

    final given = find.byKey(const ValueKey('sudoku-cell-0'));
    final blank = fixtureSudoku(SudokuDifficulty.easy).puzzle.indexOf(0);
    final editable = find.byKey(ValueKey('sudoku-cell-$blank'));
    final digit = find.byKey(const ValueKey('sudoku-digit-1'));
    await tester.tap(given);
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(digit).onPressed, isNull);

    await tester.tap(editable);
    await tester.tap(find.text('Ghi chú'));
    await tester.pumpAndSettle();
    await tester.tap(digit);
    await tester.pumpAndSettle();
    final note = find.descendant(of: editable, matching: find.text('1'));
    expect(note, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Rời ván Sudoku?'), findsOneWidget);
    await tester.tap(find.text('Chơi tiếp'));
    await tester.pumpAndSettle();
    expect(note, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rời ván'));
    await tester.pumpAndSettle();
    expect(find.text('Mở Sudoku'), findsOneWidget);
  });

  testWidgets(
    'daily Sudoku opens the real game and shows progress after save',
    (tester) async {
      tester.view.physicalSize = const Size(320, 880);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final puzzle = fixtureSudoku(SudokuDifficulty.medium);
      final blank = puzzle.puzzle.indexOf(0);
      final api = FakeSudokuApi()
        ..load = (difficulty) async {
          expect(difficulty, SudokuDifficulty.medium);
          return puzzle;
        }
        ..confirm = (move) async {
          return SudokuMoveReceipt(
            moveNo: move.moveNo,
            mistakes: 0,
            correct: true,
            elapsedSec: 20,
            solved: true,
          );
        }
        ..submit = (sessionId, board) async => SudokuResult(
          sessionId: sessionId,
          difficulty: SudokuDifficulty.medium,
          score: 1460,
          durationSec: 20,
          mistakes: 0,
        );
      final recorded = <SudokuResult>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: NeuroTheme.light(),
          home: SudokuScreen(
            api: api,
            authorize: authorizeSudoku,
            initialDifficulty: SudokuDifficulty.medium,
            recordPractice: (result, day) {
              recorded.add(result);
              return const PracticeProgress.empty().record(
                result.sessionId,
                day,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chọn độ khó'), findsNothing);
      final cell = find.byKey(ValueKey('sudoku-cell-$blank'));
      await tester.tap(cell);
      await tester.pumpAndSettle();
      final paidHint = find.text('Gợi ý · 5 điểm');
      await tester.ensureVisible(paidHint);
      await tester.tap(paidHint);
      await tester.pumpAndSettle();
      expect(find.text('Xem số'), findsNothing);

      await tester.ensureVisible(find.text('Phóng to'));
      await tester.tap(find.text('Phóng to'));
      await tester.pumpAndSettle();
      final enlarged = find.byKey(ValueKey('enlarged-cell-$blank'));
      expect(tester.getSize(enlarged).shortestSide, greaterThanOrEqualTo(48));
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(cell);
      await tester.tap(cell);
      await tester.pumpAndSettle();
      final digit = find.byKey(ValueKey('sudoku-digit-${solvedSudoku[blank]}'));
      await tester.ensureVisible(digit);
      await tester.tap(digit);
      await tester.pumpAndSettle();
      expect(recorded, hasLength(1));
      expect(find.text('Hoàn thành Sudoku!'), findsOneWidget);
      final score = find.text('1.460');
      final time = find.text('00:20');
      final mistakes = find.text('0');
      expect(tester.getCenter(score).dx, closeTo(160, 1));
      expect(
        tester.getBottomLeft(score).dy,
        lessThan(tester.getTopLeft(time).dy),
      );
      expect(
        tester.getBottomLeft(score).dy,
        lessThan(tester.getTopLeft(mistakes).dy),
      );
      expect(find.text('Suy luận logic'), findsOneWidget);
      expect(find.text('1 / 5 ván'), findsOneWidget);
      expect(find.text('30 / 100 XP'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

final class _RewardsFixture implements SudokuApi, SudokuCoachApi, RewardsApi {
  final _games = FakeSudokuApi();
  final _unlock = Completer<void>();
  int balance = 0;
  bool claimed = false;
  int hintRequests = 0;

  void confirm() => _unlock.complete();

  @override
  Future<RewardStatus> rewards(String token) async => (
    localDate: '2026-12-05',
    nextCheckInAt: DateTime.now().add(const Duration(hours: 5)),
    balance: balance,
    streak: claimed ? 1 : 0,
    claimedToday: claimed,
    checkInPoints: claimed ? 0 : 10,
    hintCost: 5,
    days: const <RewardDay>[],
    nextBonusDay: 3,
  );

  @override
  Future<RewardClaim> checkIn(String token, String localDate) async {
    claimed = true;
    balance = 10;
    return (status: await rewards(token), awarded: 10, bonusPoints: 0);
  }

  @override
  Future<OpenedSudokuHint> explainSudoku(
    String token,
    String sessionId,
    SudokuHint hint,
    CancelToken cancel,
  ) async {
    hintRequests++;
    if (hintRequests <= 2) {
      if (balance < 5) throw InsufficientRewardPoints(balance);
      await _unlock.future;
      balance -= 5;
      throw const AuthRequestException('Mất phản hồi');
    }
    return (
      step: hint.toJson(),
      explanation: (fromAi: false, text: 'Đối chiếu các ô.'),
      balance: balance,
    );
  }

  @override
  Future<SudokuPuzzle> newSudoku(
    String token,
    SudokuDifficulty difficulty,
  ) async {
    final givens = <int>{
      for (var i = 1; i < 9; i++) ...[i, i * 9],
    };
    for (var i = 1; givens.length < difficulty.clues; i++) {
      givens.add(i);
    }
    final board = [
      for (var i = 0; i < 81; i++) givens.contains(i) ? solvedSudoku[i] : 0,
    ];
    return SudokuPuzzle.fromJson({
      'sessionId': '1',
      'difficulty': difficulty.name,
      'elapsedSec': 0,
      'puzzle': board,
    });
  }

  @override
  Future<SudokuMoveReceipt> moveSudoku(String token, SudokuMove move) =>
      _games.moveSudoku(token, move);

  @override
  Future<SudokuResult> submitSudoku(
    String token,
    String sessionId,
    List<int> board,
  ) => _games.submitSudoku(token, sessionId, board);
}
