import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/games/rubik/color_scan.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';
import 'package:game_tri_tue/games/rubik/cube_entry_screen.dart';
import 'package:game_tri_tue/games/rubik/cube_web_view.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('manual entry starts empty and counts a color change live', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(
      MaterialApp(home: CubeEntryScreen(solve: (_) async => [])),
    );
    await tester.tap(find.text('Luyện tập 3×3'));
    await tester.pumpAndSettle();
    expect(find.text('Số nước: 0'), findsOneWidget);
    expect(find.text('Xoay thuận'), findsNothing);
    await tester.ensureVisible(find.text('Ký hiệu xoay'));
    await tester.tap(find.text('Ký hiệu xoay'));
    await tester.pumpAndSettle();
    expect(find.text('Xoay thuận'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhập màu bằng tay'));
    await tester.pumpAndSettle();
    expect(find.text('Còn 54 ô chưa điền.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Giải'))
          .onPressed,
      isNull,
    );
    await _color(tester, 'Mặt trên, hàng 1, cột 1, chưa có màu', 'Trắng');
    expect(find.text('Còn 53 ô chưa điền.'), findsOneWidget);
    expect(find.text('Trắng 1/9'), findsOneWidget);
  });

  testWidgets(
    'blocks incorrect scan counts, allows correction, and preserves colors after an API error',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const palette = <Rgb>[
        (red: 235, green: 232, blue: 220),
        (red: 208, green: 35, blue: 41),
        (red: 32, green: 165, blue: 82),
        (red: 242, green: 222, blue: 46),
        (red: 246, green: 125, blue: 27),
        (red: 36, green: 67, blue: 203),
      ];
      final photos = [for (final color in palette) List<Rgb>.filled(9, color)];
      photos[0][0] = palette[1];
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: CubeReviewScreen(
            scan: CubeScanResult(photos),
            solve: (cube) async {
              expect(cube.facelets, CubeState.solvedFacelets);
              if (++calls == 1) {
                throw const AuthRequestException('Máy chủ quá thời gian.');
              }
              return [];
            },
          ),
        ),
      );
      expect(find.text('Trắng 8/9'), findsOneWidget);
      expect(find.text('Đỏ 10/9 · Thừa'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Giải'))
            .onPressed,
        isNull,
      );
      await _color(tester, 'Mặt trên, hàng 1, cột 1, đỏ', 'Trắng');
      expect(find.text('Trắng 9/9'), findsOneWidget);
      await tester.ensureVisible(find.text('Giải'));
      await tester.tap(find.text('Giải'));
      await tester.pumpAndSettle();
      expect(find.text('Máy chủ quá thời gian.'), findsOneWidget);
      await tester.ensureVisible(find.text('Thử giải lại'));
      await tester.tap(find.text('Thử giải lại'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('Lời giải 3D'), findsOneWidget);
    },
  );
  testWidgets('keeps an uncertain sticker blank until a color is picked', (
    tester,
  ) async {
    const palette = <Rgb>[
      (red: 235, green: 232, blue: 220),
      (red: 208, green: 35, blue: 41),
      (red: 32, green: 165, blue: 82),
      (red: 242, green: 222, blue: 46),
      (red: 246, green: 125, blue: 27),
      (red: 36, green: 67, blue: 203),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: CubeReviewScreen(
          scan: CubeScanResult(
            [for (final c in palette) List<Rgb>.filled(9, c)],
            uncertain: {0},
          ),
          solve: (_) async => [],
        ),
      ),
    );
    expect(find.text('Còn 1 ô chưa điền.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Giải'))
          .onPressed,
      isNull,
    );
    await _color(tester, 'Mặt trên, hàng 1, cột 1, chưa có màu', 'Trắng');
    expect(find.text('Đã điền đủ 54 ô.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Giải'))
          .onPressed,
      isNotNull,
    );
  });
  testWidgets('solves a scan beginning on blue and uses the observed palette', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const physical = <Rgb>[
      (red: 235, green: 232, blue: 220),
      (red: 208, green: 35, blue: 41),
      (red: 32, green: 165, blue: 82),
      (red: 242, green: 222, blue: 46),
      (red: 246, green: 125, blue: 27),
      (red: 36, green: 67, blue: 203),
    ];
    const mounting = [
      CubeFace.b,
      CubeFace.r,
      CubeFace.u,
      CubeFace.f,
      CubeFace.l,
      CubeFace.d,
    ];
    const move = CubeMove(CubeFace.r);
    final state = CubeState.solved.apply(move);
    final photos = [
      for (final face in CubeFace.values)
        [
          for (final sticker in state.stickers.skip(face.index * 9).take(9))
            physical[mounting[sticker.index].index],
        ],
    ];
    CubeState? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: CubeReviewScreen(
          scan: CubeScanResult(photos),
          solve: (cube) async {
            submitted = cube;
            return [move.inverse];
          },
        ),
      ),
    );
    final solve = find.text('Giải');
    await tester.ensureVisible(solve);
    await tester.tap(solve);
    await tester.pumpAndSettle();
    expect(submitted?.facelets, state.facelets);
    final view = tester.widget<CubeWebView>(find.byType(CubeWebView));
    expect(view.colorFaces[CubeFace.u], CubeFace.b);
    expect(view.colorFaces[CubeFace.f], CubeFace.u);
  });
}

Future<void> _color(WidgetTester tester, String cell, String color) async {
  final semantics = tester.ensureSemantics();
  try {
    final tile = find.bySemanticsLabel(cell);
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, color));
    await tester.pumpAndSettle();
  } finally {
    semantics.dispose();
  }
}
