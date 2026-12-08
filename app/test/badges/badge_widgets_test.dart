import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/badges/badge_collection_screen.dart';
import 'package:game_tri_tue/badges/badge_detail_screen.dart';
import 'package:game_tri_tue/badges/badge_icon.dart';
import 'package:game_tri_tue/badges/badge_level_up_screen.dart';
import 'package:game_tri_tue/badges/badge_models.dart';
import 'package:game_tri_tue/badges/badge_profile_section.dart';
import 'package:game_tri_tue/badges/badge_widgets.dart';
import 'package:game_tri_tue/core/neuro_theme.dart';
import 'package:material_ui/material_ui.dart';

const _playtime = BadgeDefinition(
  id: 'never_tired',
  nameVi: 'Bất Tận Đế Vương',
  group: BadgeGroup.dedication,
  icon: 'hourglass',
  metricKey: 'playtime',
  thresholds: [120, 180, 300],
  unit: 'phút',
  descriptionVi: 'Tổng thời gian chơi mọi trò chơi đạt các mốc dưới đây.',
  ctaTarget: 'sudoku',
);
const _streak = BadgeDefinition(
  id: 'enduring_flame',
  nameVi: 'Hỏa Long Bất Diệt',
  group: BadgeGroup.dedication,
  icon: 'flame',
  metricKey: 'dailyStreak',
  thresholds: [3, 7, 30],
  unit: 'ngày',
  descriptionVi: 'Duy trì chuỗi điểm danh.',
  ctaTarget: 'checkIn',
);
const _days = BadgeDefinition(
  id: 'comeback',
  nameVi: 'Thường Triều Vương Giả',
  group: BadgeGroup.dedication,
  icon: 'calendar-check',
  metricKey: 'activeDays',
  thresholds: [5, 20, 60],
  unit: 'ngày',
  descriptionVi: 'Chơi trong nhiều ngày khác nhau.',
  ctaTarget: 'sudoku',
);
const _disabled = BadgeDefinition(
  id: 'lightning',
  nameVi: 'Thiên Lôi Thần Tốc',
  group: BadgeGroup.skill,
  icon: 'zap',
  metricKey: 'fastGames',
  thresholds: [5, 25, 100],
  unit: 'ván',
  descriptionVi: 'Hoàn thành ván nhanh hơn mốc thời gian chuẩn.',
  ctaTarget: 'sudoku',
  enabled: false,
);
const _record = BadgeDefinition(
  id: 'rubik_record',
  nameVi: 'Kỷ Lục Gia Thiên Hạ',
  group: BadgeGroup.rubik,
  icon: 'medal',
  metricKey: 'rubikPb',
  thresholds: [180, 120, 90],
  unit: 'giây',
  descriptionVi: 'Giảm thời gian giải Rubik tốt nhất.',
  ctaTarget: 'rubik',
  lowerIsBetter: true,
);
const _goldAward = BadgePendingAward(
  eventId: 'award-1',
  badgeId: 'never_tired',
  previousTier: 1,
  tier: 3,
  xp: 120,
  frameId: 'never_tired',
);

BadgeSnapshot _snapshot({
  List<BadgeProgress> progress = const [],
  List<BadgeDefinition> catalog = const [
    _playtime,
    _streak,
    _days,
    _disabled,
    _record,
  ],
}) => BadgeSnapshot(
  catalogVersion: 1,
  catalog: catalog,
  progress: progress,
  badgeXp: 0,
  pending: const [_goldAward],
  backfillNotice: const BadgeBackfillNotice(eventId: 'backfill-1', count: 2),
  syncedAt: DateTime.utc(2026, 12, 7),
  equippedFrameId: 'never_tired',
);

void _surface(WidgetTester tester, Size size) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app(Widget child, {double scale = 1, bool reducedMotion = false}) =>
    MaterialApp(
      theme: NeuroTheme.light(),
      home: child,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reducedMotion,
        ),
        child: child!,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('Source Sans 3');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/SourceSans3-$weight.ttf'));
    }
    await font.load();
  });

  test('snapshot JSON preserves thresholds, claim state and timestamps', () {
    final timestamp = DateTime.utc(2026, 12, 6, 14);
    final original = _snapshot(
      progress: [
        BadgeProgress(
          badgeId: _playtime.id,
          value: 180,
          tier: 2,
          unlockedAt: {1: timestamp},
          claimedTiers: const [1],
        ),
        const BadgeProgress(badgeId: 'lightning', value: 200, tier: 3),
      ],
    );
    final json =
        jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>;
    final decoded = BadgeSnapshot.fromJson(json);
    expect(decoded.earnedTiers, 2);
    expect(decoded.totalTiers, 12);
    expect(decoded.progressFor(_playtime.id).unlockedAt[1], timestamp);
    expect(decoded.progressFor(_playtime.id).claimedTiers, [1]);
    expect(decoded.progressFor(_record.id).value, isNull);
    expect(decoded.pending.single.xp, 120);
    expect(decoded.backfillNotice?.count, 2);
    expect(decoded.equippedFrameId, 'never_tired');
    expect(decoded.toJson(), json);
  });

  test(
    'Rubik ratio and remaining time account for direction and no result',
    () {
      const blank = BadgeProgress(badgeId: 'rubik_record');
      const silver = BadgeProgress(
        badgeId: 'rubik_record',
        value: 120,
        tier: 2,
      );
      expect(blank.fractionToNext(_record), 0);
      expect(blank.remainingFor(_record, 1), isNull);
      expect(silver.fractionToNext(_record), 0.75);
      expect(silver.remainingFor(_record, 3), 30);
      expect(silver.remainingFor(_record, 2), 0);
    },
  );

  testWidgets('Profile picks enabled defaults and ranks progress before gold', (
    tester,
  ) async {
    _surface(tester, const Size(360, 740));
    final semantics = tester.ensureSemantics();
    String? opened;
    bool openedCollection = false;
    Future<void> present(BadgeSnapshot snapshot) => tester.pumpWidget(
      _app(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: BadgeProfileSection(
              snapshot: snapshot,
              onSeeAll: () => openedCollection = true,
              onBadgeTap: (badge) => opened = badge.id,
            ),
          ),
        ),
        scale: 1.5,
      ),
    );

    await present(_snapshot());
    expect(find.byType(BadgeIcon), findsNWidgets(3));
    expect(find.text(_playtime.nameVi), findsOneWidget);
    expect(find.text(_streak.nameVi), findsOneWidget);
    expect(find.text(_days.nameVi), findsOneWidget);
    expect(find.text(_disabled.nameVi), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('Bất Tận Đế Vương, chưa mở')),
      findsOneWidget,
    );

    await present(
      _snapshot(
        progress: const [
          BadgeProgress(badgeId: 'never_tired', value: 300, tier: 3),
          BadgeProgress(badgeId: 'enduring_flame', value: 6, tier: 1),
          BadgeProgress(badgeId: 'rubik_record', value: 130, tier: 1),
        ],
      ),
    );
    expect(find.text(_playtime.nameVi), findsNothing);
    expect(
      tester.getTopLeft(find.text(_record.nameVi)).dx,
      lessThan(tester.getTopLeft(find.text(_streak.nameVi)).dx),
    );
    await tester.tap(find.text(_record.nameVi));
    await tester.tap(find.text('Xem tất cả'));
    expect(opened, _record.id);
    expect(openedCollection, isTrue);
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Profile shows full names for three default or ranked badges at large text',
    (tester) async {
      _surface(tester, const Size(360, 740));
      final lightning = BadgeDefinition.fromJson({
        ..._disabled.toJson(),
        'enabled': true,
      });
      final longName = BadgeDefinition.fromJson({
        ..._days.toJson(),
        'id': 'sudoku_medium',
        'nameVi': 'Tướng Quân Trung Nguyên',
      });
      final catalog = [_playtime, _streak, _days, lightning, longName];

      for (final width in [360.0, 390.0]) {
        tester.view.physicalSize = Size(width, 740);
        for (final (scale, ranked) in [
          (1.0, false),
          (1.5, false),
          (1.5, true),
        ]) {
          final snapshot = _snapshot(
            catalog: catalog,
            progress: ranked
                ? const [BadgeProgress(badgeId: 'sudoku_medium', value: 2)]
                : const [],
          );
          await tester.pumpWidget(
            _app(
              Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: BadgeProfileSection(
                    snapshot: snapshot,
                    onSeeAll: () {},
                    onBadgeTap: (_) {},
                  ),
                ),
              ),
              scale: scale,
            ),
          );

          expect(find.byType(BadgeIcon), findsNWidgets(3));
          expect(find.text(_days.nameVi), findsNothing);
          for (final badge in [
            _playtime,
            _streak,
            ranked ? longName : lightning,
          ]) {
            final label = find.text(badge.nameVi);
            final text = tester.widget<Text>(label);
            expect(text.maxLines, lessThanOrEqualTo(3));
            final paragraph = tester.renderObject<RenderParagraph>(label);
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason: '${badge.nameVi} at $width dp and ${scale * 100}%',
            );
          }
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'Collection filters group and accented or unaccented text without changing totals',
    (tester) async {
      _surface(tester, const Size(360, 740));
      final snapshot = _snapshot(
        progress: const [
          BadgeProgress(badgeId: 'never_tired', value: 300, tier: 3),
          BadgeProgress(badgeId: 'enduring_flame', value: 10, tier: 2),
        ],
      );
      await tester.pumpWidget(
        _app(
          BadgeCollectionScreen(
            snapshot: snapshot,
            isOffline: true,
            onBadgeTap: (_) {},
            onRefresh: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('5 / 12 cấp'), findsOneWidget);
      expect(find.text('Chưa đồng bộ'), findsOneWidget);
      expect(find.text('Chuyên cần · 5/9'), findsOneWidget);
      expect(find.text(_disabled.nameVi), findsNothing);

      await tester.ensureVisible(find.text('Kỹ năng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kỹ năng'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có huy hiệu'), findsOneWidget);
      await tester.ensureVisible(find.text('Tất cả'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tất cả'));

      for (final query in [
        'bat tan de vuong',
        'BẤT TẬN ĐẾ VƯƠNG',
        'Ba\u0302\u0301t Tận',
      ]) {
        await tester.enterText(find.byType(TextField), query);
        await tester.pumpAndSettle();
        expect(find.text(_playtime.nameVi), findsOneWidget);
        expect(find.text(_streak.nameVi), findsNothing);
        expect(find.text('5 / 12 cấp'), findsOneWidget);
        expect(find.text('Chuyên cần · 5/9'), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Xóa tìm kiếm'));
      await tester.pumpAndSettle();
      expect(find.text(_streak.nameVi), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Collection adapts the grid and skeleton to 360dp and larger text',
    (tester) async {
      _surface(tester, const Size(360, 740));
      Widget collection({BadgeSnapshot? data, bool loading = false}) =>
          BadgeCollectionScreen(
            snapshot: data,
            isLoading: loading,
            onBadgeTap: (_) {},
            onRefresh: () async {},
          );

      await tester.pumpWidget(_app(collection(loading: true)));
      final skeletonGrid = tester.widget<SliverGrid>(find.byType(SliverGrid));
      expect(skeletonGrid.delegate.estimatedChildCount, 12);
      expect(tester.widget<BadgeIcon>(find.byType(BadgeIcon).first).size, 72);

      await tester.pumpWidget(_app(collection(data: _snapshot()), scale: 1.5));
      final largeGrid = tester.widget<SliverGrid>(
        find.byType(SliverGrid).first,
      );
      final largeLayout =
          largeGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(largeLayout.crossAxisCount, 2);
      expect(find.text('0 / 12 cấp'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Collection lays out full-size icons and 13sp labels', (
    tester,
  ) async {
    _surface(tester, const Size(360, 740));
    final quest = BadgeDefinition.fromJson({
      ..._days.toJson(),
      'id': 'quest_warrior',
      'nameVi': 'Kỵ Sĩ Sứ Mệnh',
    });
    final snapshot = _snapshot(
      catalog: [_playtime, _streak, _days, quest],
      progress: const [
        BadgeProgress(badgeId: 'never_tired', value: 180, tier: 2),
      ],
    );
    for (final (width, scale, iconSize, columns) in [
      (360.0, 1.0, 72.0, 3),
      (390.0, 1.0, 84.0, 3),
      (390.0, 1.3, 84.0, 2),
      (360.0, 1.5, 72.0, 2),
    ]) {
      tester.view.physicalSize = Size(width, 740);
      await tester.pumpWidget(
        _app(
          BadgeCollectionScreen(
            snapshot: snapshot,
            onBadgeTap: (_) {},
            onRefresh: () async {},
          ),
          scale: scale,
        ),
      );
      final first = find.byKey(ValueKey(_playtime.id));
      final secondRow = find.byKey(
        ValueKey(columns == 3 ? quest.id : _days.id),
      );
      final emblem = find.descendant(
        of: first,
        matching: find.byType(BadgeIcon),
      );
      expect(tester.getSize(emblem), Size.square(iconSize));
      final label = find.text(_playtime.nameVi);
      final paragraph = tester.renderObject<RenderParagraph>(label);
      expect(paragraph.text.style?.fontSize, 13);
      expect(paragraph.textScaler.scale(13), closeTo(13 * scale, 0.01));
      final transform = paragraph.getTransformTo(null);
      expect(transform.entry(0, 0), 1);
      expect(transform.entry(1, 1), 1);
      expect(tester.getTopLeft(secondRow).dx, tester.getTopLeft(first).dx);
      expect(
        tester.getTopLeft(secondRow).dy - tester.getBottomLeft(first).dy,
        closeTo(22, 0.01),
      );
      final firstStatus = find.descendant(
        of: first,
        matching: find.byType(BadgeTierStatus),
      );
      final nextEmblem = find.descendant(
        of: secondRow,
        matching: find.byType(BadgeIcon),
      );
      expect(
        tester.getTopLeft(nextEmblem).dy - tester.getBottomLeft(firstStatus).dy,
        closeTo(22, 3),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Collection without cached data exposes retry', (tester) async {
    var refreshed = 0;
    await tester.pumpWidget(
      _app(
        BadgeCollectionScreen(
          isOffline: true,
          onBadgeTap: (_) {},
          onRefresh: () async {
            refreshed++;
          },
        ),
      ),
    );
    expect(find.text('Chưa tải được huy hiệu.'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    expect(refreshed, 1);
  });

  testWidgets(
    'Detail keeps its action fixed and highlights the next milestone',
    (tester) async {
      _surface(tester, const Size(360, 680));
      final semantics = tester.ensureSemantics();
      var plays = 0;
      var shares = 0;
      Future<void> show(BadgeDefinition badge, BadgeProgress progress) =>
          tester.pumpWidget(
            _app(
              BadgeDetailScreen(
                badge: badge,
                progress: progress,
                onPlay: () => plays++,
                onShare: () => shares++,
              ),
              scale: 1.5,
            ),
          );

      await show(
        _playtime,
        const BadgeProgress(badgeId: 'never_tired', value: 180, tier: 2),
      );
      expect(find.text('Cấp Bạc'), findsOneWidget);
      expect(find.text('Tới cấp Vàng'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.6,
      );
      final action = find.widgetWithText(FilledButton, 'Chơi ngay');
      final position = tester.getBottomLeft(action);
      expect(tester.getSize(action).height, greaterThanOrEqualTo(52));
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Mốc kế tiếp')), findsOneWidget);
      expect(find.text('Còn 120'), findsOneWidget);
      expect(tester.getBottomLeft(action), position);
      await tester.tap(action);
      expect(plays, 1);

      await show(_record, const BadgeProgress(badgeId: 'rubik_record'));
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text('Chưa mở'), findsOneWidget);
      expect(find.text('Hoàn thành một ván để ghi kỷ lục.'), findsOneWidget);

      await show(
        _playtime,
        const BadgeProgress(badgeId: 'never_tired', value: 300, tier: 3),
      );
      expect(find.text('Bạn đã đạt cấp cao nhất'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.tap(find.text('Chia sẻ'));
      expect(shares, 1);
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Rubik detail keeps the personal best through gold', (
    tester,
  ) async {
    _surface(tester, const Size(390, 840));
    for (final (seconds, tier, expected) in [
      (125, 1, 'Kỷ lục của bạn: 02:05'),
      (90, 3, 'Kỷ lục của bạn: 01:30'),
    ]) {
      await tester.pumpWidget(
        _app(
          BadgeDetailScreen(
            badge: _record,
            progress: BadgeProgress(
              badgeId: _record.id,
              value: seconds,
              tier: tier,
            ),
            onPlay: () {},
            onShare: () {},
          ),
        ),
      );
      expect(find.text(expected).hitTestable(), findsOneWidget);
      final tierLabel = tester.widget<Text>(
        find.text(tier == 3 ? 'Cấp Vàng' : 'Cấp Đồng'),
      );
      expect(tierLabel.style?.fontSize, 15);
      expect(tester.widget<Text>(find.text('+20 XP')).style?.fontSize, 13);
    }
  });

  testWidgets('Level up keeps the claim close to its rewards in portrait', (
    tester,
  ) async {
    _surface(tester, const Size(390, 844));
    await tester.pumpWidget(
      _app(
        BadgeLevelUpScreen(
          badge: _playtime,
          award: _goldAward,
          onClaim: () async => true,
          onDefer: () async {},
          onViewBadge: () async {},
        ),
        reducedMotion: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Khung avatar vàng'), findsNothing);
    final reward = find.text('+120 XP');
    final claim = find.widgetWithText(FilledButton, 'Nhận thưởng');
    expect(reward.hitTestable(), findsOneWidget);
    final gap = tester.getTopLeft(claim).dy - tester.getBottomLeft(reward).dy;
    expect(gap, inInclusiveRange(8, 32));
    expect(tester.widget<Text>(find.text('Đồng → Vàng')).style?.fontSize, 15);
    expect(tester.widget<Text>(reward).style?.fontSize, 13);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Level up paints a halo outside the emblem during reduced motion',
    (tester) async {
      _surface(tester, const Size(390, 844));
      const frame = Duration(milliseconds: 1600);
      final screen = BadgeLevelUpScreen(
        badge: _playtime,
        award: _goldAward,
        onClaim: () async => true,
        onDefer: () async {},
        onViewBadge: () async {},
      );
      final emblem = find.byType(BadgeIcon);
      final halo = find
          .ancestor(
            of: emblem,
            matching: find.byWidgetPredicate((widget) {
              return widget is DecoratedBox &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration as BoxDecoration).shape == BoxShape.circle;
            }),
          )
          .first;

      Color glowColor() {
        final decoration =
            tester.widget<DecoratedBox>(halo).decoration as BoxDecoration;
        return (decoration.gradient! as RadialGradient).colors[1];
      }

      await tester.pumpWidget(_app(screen));
      expect(
        tester.getSize(halo).width - tester.getSize(emblem).width,
        greaterThanOrEqualTo(48),
      );
      final startingGlow = glowColor();
      await tester.pump();
      await tester.pump(frame);
      expect(glowColor().a, greaterThan(startingGlow.a));

      await tester.pumpWidget(_app(screen, reducedMotion: true));
      final reducedGlow = glowColor();
      expect(reducedGlow.a, greaterThan(0.3));
      await tester.pump(frame);
      expect(glowColor(), reducedGlow);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Level up honors reduced motion and waits to claim after viewing',
    (tester) async {
      _surface(tester, const Size(740, 360));
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final navigator = GlobalKey<NavigatorState>();
      var claims = 0;
      var defers = 0;
      var views = 0;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: Text('Trang chủ')),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5),
              disableAnimations: true,
            ),
            child: child!,
          ),
        ),
      );

      Future<void> openAward() async {
        navigator.currentState!.push<void>(
          MaterialPageRoute(
            builder: (_) => BadgeLevelUpScreen(
              badge: _playtime,
              award: _goldAward,
              onClaim: () async {
                claims++;
                return claims > 1;
              },
              onDefer: () async {
                defers++;
              },
              onViewBadge: () async {
                views++;
                await navigator.currentState!.push<void>(
                  MaterialPageRoute(
                    builder: (_) => const Scaffold(body: Text('Chi tiết')),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await openAward();
      expect(
        tester.getSize(find.widgetWithText(FilledButton, 'Nhận thưởng')).height,
        greaterThanOrEqualTo(52),
      );
      final emblem = find.byType(BadgeIcon);
      expect(
        find.ancestor(of: emblem, matching: find.byType(Opacity)),
        findsWidgets,
      );
      expect(
        calls.where((call) => call.method == 'HapticFeedback.vibrate'),
        isEmpty,
      );
      await tester.tap(find.text('Xem huy hiệu'));
      await tester.pumpAndSettle();
      expect(find.text('Chi tiết'), findsOneWidget);
      expect(views, 1);
      expect(claims, 0);
      expect(defers, 0);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nhận thưởng'));
      await tester.pumpAndSettle();
      expect(
        find.text('Chưa nhận được thưởng. Vui lòng thử lại.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Nhận thưởng'));
      await tester.pumpAndSettle();
      expect(find.text('Trang chủ'), findsOneWidget);
      expect(claims, 2);
      expect(defers, 0);
      await openAward();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(defers, 1);
      expect(find.text('Trang chủ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
