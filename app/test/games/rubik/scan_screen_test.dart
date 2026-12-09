import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/rubik/color_scan.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';
import 'package:game_tri_tue/games/rubik/cube_labels.dart';
import 'package:game_tri_tue/games/rubik/scan_face_review.dart';
import 'package:game_tri_tue/games/rubik/scan_orientation.dart';
import 'package:game_tri_tue/games/rubik/scan_screen.dart';
import 'package:game_tri_tue/games/rubik/scan_turn_overlay.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('starts the scan at the first slot', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: CubeScanScreen()));
    expect(find.text('Mặt 1/6'), findsOneWidget);
    expect(find.textContaining('Chọn bất kỳ mặt nào'), findsOneWidget);
    expect(find.text('Cho phép camera'), findsOneWidget);
    expect(find.text('Kiểm tra 54 ô màu'), findsNothing);
  });

  testWidgets('advances after every capture and saves solver-oriented rows', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final shots = [
      for (var i = 0; i < 6; i++)
        [for (var j = 0; j < 9; j++) (red: 42 * i + j, green: 115, blue: 67)],
    ];
    var taken = 0;
    CubeScanResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Navigator.of(context).push(
              MaterialPageRoute<CubeScanResult>(
                builder: (_) => CubeScanScreen(
                  captureSamples: () async => [
                    for (final color in shots[taken++])
                      (color: color, uncertain: false),
                  ],
                ),
              ),
            ),
            child: const Text('Mở màn chụp'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở màn chụp'));
    await _settleScreen(tester);

    for (var i = 0; i < 6; i++) {
      final button = find.text(i == 0 ? 'Chụp mặt này' : 'Chụp tiếp');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 130));
      final arrow = find.byType(ScanTurnOverlay);
      if (i < 5) {
        expect(
          tester.widget<ScanTurnOverlay>(arrow).move,
          cubeScanSteps[i].next,
        );
      } else {
        expect(arrow, findsNothing);
      }
      await _settleScreen(tester);
    }
    final finish = find.text('Kiểm tra 54 ô màu');
    await tester.ensureVisible(finish);
    await tester.tap(finish);
    await _settleScreen(tester);
    expect(taken, 6);
    for (var i = 0; i < 6; i++) {
      final step = cubeScanSteps[i];
      for (var cell = 0; cell < 9; cell++) {
        expect(
          result!.photos[step.pose.front.index][step.canonicalCell(cell)],
          shots[i][cell],
        );
      }
    }
  });

  testWidgets(
    'chooses a face from the board, edits a cell and retakes only that face',
    (tester) async {
      final samples = List.generate(
        6,
        (face) => List<Rgb>.filled(9, (red: face * 40, green: 55, blue: 88)),
      );
      final initial = CubeScanResult(
        samples,
        uncertain: {0},
        edits: {0: CubeFace.l},
      );
      CubeScanResult? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await Navigator.of(context).push(
                MaterialPageRoute<CubeScanResult>(
                  builder: (_) => CubeScanScreen(
                    initial: initial,
                    captureSamples: () async => List.generate(
                      9,
                      (_) => (
                        color: (red: 180, green: 35, blue: 36),
                        uncertain: false,
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('Mở màn chụp'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở màn chụp'));
      await _settleScreen(tester);
      final red = find.text('Mặt 3');
      await tester.ensureVisible(red);
      await tester.tap(red);
      await _settleScreen(tester);
      final button = find.widgetWithText(FilledButton, 'Chụp lại mặt này');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await _settleScreen(tester);
      expect(find.byType(ScanTurnOverlay), findsNothing);

      final finish = find.text('Kiểm tra 54 ô màu');
      await tester.ensureVisible(finish);
      await tester.tap(finish);
      await _settleScreen(tester);
      expect(result!.photos[CubeFace.r.index].first.red, 180);
      expect(result!.photos[CubeFace.u.index], samples[CubeFace.u.index]);
      expect(result!.edits, {0: CubeFace.l});
      expect(result!.uncertain, {0});
    },
  );
  testWidgets(
    'the thumbnail and detailed grid use the same fixed sticker swatches',
    (tester) async {
      const samples = <Rgb>[
        (red: 212, green: 210, blue: 3),
        (red: 67, green: 133, blue: 211),
        (red: 101, green: 147, blue: 214),
        (red: 243, green: 102, blue: 48),
        (red: 217, green: 217, blue: 208),
        (red: 205, green: 212, blue: 8),
        (red: 148, green: 140, blue: 1),
        (red: 9, green: 159, blue: 38),
        (red: 54, green: 121, blue: 206),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: CubeScanScreen(
            captureSamples: () async => [
              for (final color in samples) (color: color, uncertain: false),
            ],
          ),
        ),
      );
      await tester.ensureVisible(find.text('Chụp mặt này'));
      await tester.tap(find.text('Chụp mặt này'));
      await _settleScreen(tester);

      final face = find.bySemanticsLabel('Mặt 1, đã lưu');
      final thumbnail = tester
          .widgetList<ColoredBox>(
            find.descendant(of: face, matching: find.byType(ColoredBox)),
          )
          .map((cell) => cell.color);
      final review = tester
          .widgetList<Material>(
            find.descendant(
              of: find.byType(CubeFaceReview),
              matching: find.byType(Material),
            ),
          )
          .map((cell) => cell.color);
      for (final swatches in [thumbnail, review]) {
        expect(swatches.where((c) => c == CubeFace.d.color), hasLength(3));
        expect(swatches.where((c) => c == CubeFace.b.color), hasLength(3));
        expect(swatches.where((c) => c == CubeFace.u.color), hasLength(1));
      }
    },
  );
  testWidgets(
    'fills a blank directly on the board and deletes selected scans',
    (tester) async {
      final photos = List.generate(
        6,
        (face) =>
            List<Rgb>.filled(9, (red: 40 + face * 33, green: 65, blue: 86)),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CubeScanScreen(
            initial: CubeScanResult(photos, uncertain: {0}),
            captureSamples: () async => List.generate(
              9,
              (_) =>
                  (color: (red: 236, green: 234, blue: 221), uncertain: false),
            ),
          ),
        ),
      );
      Future<void> tap(Finder item) async {
        await tester.ensureVisible(item);
        await tester.tap(item);
        await _settleScreen(tester);
      }

      final blank = find.bySemanticsLabel('Mặt 1, hàng 1, cột 1, chưa có màu');
      await tap(blank);
      await tap(find.widgetWithText(ListTile, 'Trắng'));
      expect(
        find.bySemanticsLabel('Mặt 1, hàng 1, cột 1, Trắng'),
        findsOneWidget,
      );

      await tap(find.text('Xóa mặt này'));
      expect(find.text('Mặt 1/6'), findsOneWidget);
      expect(find.text('Kiểm tra 54 ô màu'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('Mặt 3, (đã lưu|cần kiểm tra)')),
        findsOneWidget,
      );

      await tap(find.text('Xóa tất cả ảnh quét'));
      await tap(find.text('Giữ lại'));
      expect(find.text('Xóa tất cả ảnh quét'), findsOneWidget);
      await tap(find.text('Xóa tất cả ảnh quét'));
      await tap(find.widgetWithText(FilledButton, 'Xóa tất cả'));
      expect(find.text('Xóa tất cả ảnh quét'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Mặt 3, chưa chụp')), findsOneWidget);
    },
  );
  testWidgets(
    'starts without a prescribed center color and displays a blue first capture',
    (tester) async {
      const blue = (red: 35, green: 70, blue: 210);
      await tester.pumpWidget(
        MaterialApp(
          home: CubeScanScreen(
            captureSamples: () async =>
                List.filled(9, (color: blue, uncertain: false)),
          ),
        ),
      );
      expect(find.text('Mặt 1/6'), findsOneWidget);
      expect(find.textContaining('Chọn bất kỳ mặt nào'), findsOneWidget);
      expect(find.textContaining('1 Trắng'), findsNothing);
      final button = find.text('Chụp mặt này');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await _settleScreen(tester);
      expect(find.text('Mặt 2/6'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Mặt 1, hàng 2, cột 2, Xanh dương'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'keeps the arrow visible across cycles without disabling capture',
    (tester) async {
      const sample = (red: 210, green: 209, blue: 200);
      await tester.pumpWidget(
        MaterialApp(
          home: CubeScanScreen(
            captureSamples: () async =>
                List.generate(9, (i) => (color: sample, uncertain: i == 0)),
          ),
        ),
      );
      final first = find.text('Chụp mặt này');
      await tester.ensureVisible(first);
      await tester.tap(first);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(
        tester.widget<ScanTurnOverlay>(find.byType(ScanTurnOverlay)).move,
        CubeScanTurn.up,
      );
      expect(find.byIcon(Icons.remove_rounded), findsAtLeastNWidgets(2));
      final next = find.widgetWithText(FilledButton, 'Chụp tiếp');
      expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
      final pause = find.textContaining('Tạm dừng');
      await tester.ensureVisible(pause);
      await tester.tap(pause);
      await _settleScreen(tester);
      expect(find.byType(ScanTurnOverlay), findsNothing);
      final replay = find.textContaining('Xem lại');
      await tester.ensureVisible(replay);
      await tester.tap(replay);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(ScanTurnOverlay), findsOneWidget);
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(
        tester.widget<ScanTurnOverlay>(find.byType(ScanTurnOverlay)).move,
        CubeScanTurn.left,
      );
    },
  );
}

Future<void> _settleScreen(WidgetTester tester) async {
  await tester.pump();
  if (find.byType(ScanTurnOverlay).evaluate().isNotEmpty) {
    await tester.pump(const Duration(milliseconds: 350));
  } else {
    await tester.pumpAndSettle();
  }
}
