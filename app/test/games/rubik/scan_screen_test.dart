import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/games/rubik/color_scan.dart';
import 'package:game_tri_tue/games/rubik/cube.dart';
import 'package:game_tri_tue/games/rubik/scan_face_review.dart';
import 'package:game_tri_tue/games/rubik/scan_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('explains camera access and starts the guided scan with U', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: CubeScanScreen()));
    expect(find.text('Mặt 1/6 · Trên (Trắng)'), findsOneWidget);
    expect(find.text('↑ Cạnh trên giáp mặt xanh dương'), findsOneWidget);
    expect(find.text('→ Cạnh phải giáp mặt đỏ'), findsOneWidget);
    expect(find.text('Cho phép camera'), findsOneWidget);
    expect(find.text('Kiểm tra 54 ô màu'), findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Dưới'))
          .onSelected,
      isNull,
    );
  });

  testWidgets(
    'opens a specific captured face for retake and returns all samples',
    (tester) async {
      final samples = List.generate(
        6,
        (face) => List<Rgb>.filled(9, (red: face * 40, green: 0, blue: 0)),
      );
      List<List<Rgb>>? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push(
                  MaterialPageRoute<List<List<Rgb>>>(
                    builder: (_) => CubeScanScreen(initialFaces: samples),
                  ),
                );
              },
              child: const Text('Mở màn chụp'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở màn chụp'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Dưới'));
      await tester.pumpAndSettle();
      expect(find.text('Mặt 4/6 · Dưới (Vàng)'), findsOneWidget);
      expect(find.text('↑ Cạnh trên giáp mặt xanh lá'), findsOneWidget);
      await tester.ensureVisible(find.text('Kiểm tra 54 ô màu'));
      await tester.tap(find.text('Kiểm tra 54 ô màu'));
      await tester.pumpAndSettle();
      expect(result?.expand((face) => face), samples.expand((face) => face));
    },
  );

  testWidgets(
    'shows a similar center and lets the user confirm or retry on a narrow screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 540);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final samples = List<Rgb>.filled(9, (red: 34, green: 112, blue: 84));
      final choices = <bool?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  final choice = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => CubeFaceReview(
                      face: CubeFace.f,
                      samples: samples,
                      similarFaces: const [CubeFace.r],
                    ),
                  );
                  choices.add(choice);
                },
                child: const Text('Xem mẫu'),
              ),
            ),
          ),
        ),
      );
      for (final action in ['Chụp lại mặt này', 'Dùng mặt này']) {
        await tester.tap(find.text('Xem mẫu'));
        await tester.pumpAndSettle();
        expect(find.text('Kiểm tra mặt trước'), findsOneWidget);
        expect(
          find.textContaining('Màu tâm gần với mặt phải đã lưu'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text(action));
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }
      expect(choices, [false, true]);
    },
  );
}
