import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/scores/profile_api.dart';
import 'package:game_tri_tue/scores/profile_avatar.dart';
import 'package:game_tri_tue/scores/profile_share.dart';
import 'package:game_tri_tue/scores/profile_week.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/core/neuro_theme.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';

const user = AuthUser(
  id: '7',
  username: 'private_login',
  email: 'private_mail@example.test',
  displayName: 'Minh Anh',
  avatarUrl: null,
);

ProfileDetails details(
  int? goal, {
  List<int> rounds = const [2, 0, 1, 0, 0, 0, 0],
}) => ProfileDetails(
  displayName: user.displayName,
  avatar: const CharacterPortrait(ProfileCharacter.minh),
  joinedAt: DateTime.utc(2026, 10, 3),
  weeklyGoal: goal,
  weekStart: DateTime.utc(2026, 12, 6, 17),
  nextWeekAt: DateTime.utc(2026, 12, 13, 17),
  roundsByDay: rounds,
  practiceSeconds: 4260,
  weeklyPracticeSeconds: 1140,
  shareEnabled: true,
);

void main() {
  test(
    'normalizes a picked image to a square JPEG accepted by the profile API',
    () {
      final bitmap = image.Image(width: 640, height: 480);
      image.fill(bitmap, color: image.ColorRgb8(29, 89, 140));
      final jpeg = normalizeProfilePhoto(image.encodePng(bitmap));
      final decoded = image.decodeJpg(jpeg)!;
      expect((decoded.width, decoded.height), (256, 256));
      expect(jpeg.length, lessThanOrEqualTo(48 * 1024));
    },
  );

  testWidgets(
    'shows Vietnamese week bars and keeps played rounds when a goal changes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final semantics = tester.ensureSemantics();
      var goal = 5;
      await tester.pumpWidget(
        MaterialApp(
          theme: NeuroTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ProfileWeek(
                    details: details(goal),
                    now: DateTime.utc(2026, 12, 9),
                    onEditGoal: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => ProfileGoalSheet(
                        goal: goal,
                        save: (next) async => update(() => goal = next),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel('Thứ 2, 2 ván'), findsOneWidget);
      expect(find.bySemanticsLabel('Thứ 3, Chưa chơi'), findsOneWidget);
      expect(find.bySemanticsLabel('Thứ 4, Hôm nay, 1 ván'), findsOneWidget);
      expect(find.bySemanticsLabel('Chủ nhật, Sắp tới'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.text('3 / 5 ván'), findsOneWidget);
      expect(find.text('Thời gian chơi tuần này · 19 phút'), findsOneWidget);
      expect(find.text('Còn 2 ván nữa là đạt mục tiêu.'), findsOneWidget);
      await tester.tap(find.byTooltip('Đổi mục tiêu'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '0');
      await tester.tap(find.text('Lưu mục tiêu'));
      await tester.pumpAndSettle();
      expect(find.text('Nhập từ 1 đến 99 ván.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '3');
      await tester.tap(find.text('Lưu mục tiêu'));
      await tester.pumpAndSettle();
      expect(find.text('Đã đạt mục tiêu tuần'), findsOneWidget);
      expect(find.text('3 / 3 ván'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets(
    'keeps zero-day counts hidden and scales high totals without a goal',
    (tester) async {
      final semantics = tester.ensureSemantics();
      Widget view(List<int> rounds) => MaterialApp(
        theme: NeuroTheme.light(),
        home: Scaffold(
          body: ProfileWeek(
            details: details(null, rounds: rounds),
            now: DateTime.utc(2026, 12, 9),
            onEditGoal: () {},
          ),
        ),
      );
      await tester.pumpWidget(view(const [0, 0, 0, 0, 0, 0, 0]));
      expect(find.text('Đặt mục tiêu'), findsOneWidget);
      expect(find.text('Chưa có ván đã lưu trong tuần này.'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.pumpWidget(view(const [12, 0, 10000, 0, 0, 0, 0]));
      expect(find.text('10.012 ván'), findsOneWidget);
      expect(find.text('10.000'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Thứ 4, Hôm nay, 10000 ván'),
        findsOneWidget,
      );
      expect(find.text('Chưa có ván đã lưu trong tuần này.'), findsNothing);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets(
    'share preview excludes account credentials and adds only chosen stats',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NeuroTheme.light(),
          home: Scaffold(
            body: ProfileShareSheet(
              user: user,
              details: details(5),
              portrait: details(5).avatar,
              level: 2,
              streak: 4,
              totalScore: 1550,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(user.displayName), findsOneWidget);
      expect(find.text(user.email), findsNothing);
      expect(find.text(user.username), findsNothing);
      expect(find.text('Tổng điểm · 1.550'), findsNothing);
      await tester.tap(find.widgetWithText(FilterChip, 'Tổng điểm'));
      await tester.pumpAndSettle();
      expect(find.text('Tổng điểm · 1.550'), findsOneWidget);
      expect(find.text('Cấp · 2'), findsNothing);
    },
  );

  testWidgets('keeps the draft when saving a profile fails', (tester) async {
    ProfileChanges? sent;
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => EditProfileScreen(
                    user: user,
                    displayName: user.displayName,
                    portrait: details(5).avatar,
                    onSave: (changes) async {
                      sent = changes;
                      if (attempts++ == 0) {
                        throw const AuthRequestException('Mất kết nối');
                      }
                    },
                  ),
                ),
              ),
              child: const Text('Mở hồ sơ'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở hồ sơ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Minh Nhật');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Robot'));
    await tester.tap(find.text('Lưu hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Mất kết nối'), findsOneWidget);
    expect(find.text('Minh Nhật'), findsOneWidget);
    expect(sent!.avatar!.toJson(), {'kind': 'character', 'id': 'robot'});
    await tester.tap(find.text('Lưu hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Mở hồ sơ'), findsOneWidget);
    expect(sent!.displayName, 'Minh Nhật');
  });
}
