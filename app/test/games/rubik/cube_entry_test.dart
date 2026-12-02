import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/games/rubik/color_scan.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';
import 'package:game_tri_tue/games/rubik/cube_entry_screen.dart';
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
            photos: photos,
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
