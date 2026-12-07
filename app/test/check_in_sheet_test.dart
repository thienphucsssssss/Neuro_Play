import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/core/neuro_theme.dart';
import 'package:game_tri_tue/core/rewards_api.dart';
import 'package:game_tri_tue/core/rewards_panel.dart';

void main() {
  testWidgets(
    'check-in action stays at the bottom and shows the next claim after receipt',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 570));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _RewardFixture();
      final controller = RewardsController(
        api,
        <T>(Future<T> Function(String) request) => request('session'),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: NeuroTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.4),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showRewardsSheet(context, controller),
                child: const Text('Mở điểm danh'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở điểm danh'));
      await tester.pumpAndSettle();

      final action = find.widgetWithText(FilledButton, 'Nhận 40 điểm');
      final before = tester.getBottomLeft(action).dy;
      expect(tester.widget<FilledButton>(action).onPressed, isNotNull);
      expect(find.text('Ngày 14 · Hôm nay'), findsOneWidget);
      expect(find.text('+25'), findsNothing);
      expect(find.byTooltip('Đóng điểm danh'), findsOneWidget);

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -270),
      );
      await tester.pumpAndSettle();
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scroll.position.pixels, greaterThan(0));
      expect(tester.getBottomLeft(action).dy, before);
      await tester.tap(action);
      await tester.pumpAndSettle();

      final received = find.widgetWithText(FilledButton, 'Đã nhận');
      final button = tester.widget<FilledButton>(received);
      expect(button.onPressed, isNull);
      final foreground = tester
          .widget<RichText>(
            find.descendant(of: received, matching: find.byType(RichText)),
          )
          .text
          .style!
          .color!;
      final background = tester
          .widget<Material>(
            find.descendant(of: received, matching: find.byType(Material)),
          )
          .color!;
      final displayed = Color.alphaBlend(foreground, background);
      expect(
        (background.computeLuminance() + .05) /
            (displayed.computeLuminance() + .05),
        greaterThanOrEqualTo(4.5),
      );
      expect(find.textContaining('đến lượt nhận tiếp'), findsOneWidget);
      expect(tester.getBottomLeft(received).dy, before);
      expect(api.requests, 1);
      expect(controller.balance, 52);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Đóng điểm danh'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
    },
  );

  testWidgets('shows day one receipt separately from the balance', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _RewardFixture(firstDay: true);
    final controller = RewardsController(
      api,
      <T>(Future<T> Function(String) request) => request('session'),
    );
    addTearDown(controller.dispose);
    await controller.refresh();

    await tester.pumpWidget(
      MaterialApp(
        theme: NeuroTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.4),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: RewardsPanel(controller: controller, details: true),
        ),
      ),
    );

    expect(find.text('1 ngày liên tiếp'), findsOneWidget);
    expect(find.text('Số dư'), findsOneWidget);
    expect(find.text('20 điểm'), findsOneWidget);
    expect(find.text('Hôm nay đã nhận'), findsOneWidget);
    expect(find.text('+10 điểm'), findsOneWidget);
    final thirdDay = find.bySemanticsLabel('Ngày 3, Sắp tới, 25 điểm');
    expect(
      find.descendant(of: thirdDay, matching: find.byIcon(Icons.card_giftcard)),
      findsOneWidget,
    );
    expect(
      tester.getCenter(find.text('Ngày 7')).dx,
      closeTo(tester.getCenter(find.text('+40 điểm')).dx, 1),
    );
    expect(tester.takeException(), isNull);
  });
}

class _RewardFixture implements RewardsApi {
  _RewardFixture({this.firstDay = false});

  final bool firstDay;
  final _next = DateTime.now().add(const Duration(hours: 5, minutes: 12));
  bool claimed = false;
  int requests = 0;

  RewardStatus get _state => (
    localDate: '2026-12-07',
    nextCheckInAt: _next,
    balance: firstDay ? 20 : (claimed ? 52 : 12),
    streak: firstDay ? 1 : (claimed ? 14 : 13),
    claimedToday: firstDay || claimed,
    checkInPoints: firstDay || claimed ? 0 : 40,
    hintCost: 5,
    days: [
      if (firstDay || claimed)
        (date: '2026-12-07', claimed: true, bonusPoints: firstDay ? 0 : 30),
    ],
    nextBonusDay: firstDay ? 3 : (claimed ? 21 : 14),
  );

  @override
  Future<RewardStatus> rewards(String token) async => _state;

  @override
  Future<RewardClaim> checkIn(String token, String localDate) async {
    requests++;
    claimed = true;
    return (status: _state, awarded: 40, bonusPoints: 30);
  }
}
