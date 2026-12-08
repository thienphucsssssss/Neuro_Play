import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/auth/auth_controller.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/badges/badge_controller.dart';
import 'package:game_tri_tue/badges/badge_models.dart';
import 'package:game_tri_tue/badges/badge_showcase.dart';
import 'package:game_tri_tue/core/daily_progress.dart';
import 'package:game_tri_tue/core/neuro_theme.dart';
import 'package:game_tri_tue/games/caro/caro_board.dart';
import 'package:game_tri_tue/scores/caro_leaderboard_api.dart';
import 'package:game_tri_tue/scores/competition_api.dart';
import 'package:game_tri_tue/scores/leaderboard_pane.dart';
import 'package:game_tri_tue/scores/friends_api.dart';
import 'package:game_tri_tue/scores/profile_pane.dart';
import 'package:game_tri_tue/scores/score_paging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'profile shows the new badge collection without a legacy section',
    (tester) async {
      final auth = await _authenticate();
      addTearDown(auth.dispose);
      final controller = BadgeController(
        userId: auth.user!.id,
        api: _BadgeFixture(),
        authorize: auth.requestWithSession,
      );
      addTearDown(controller.dispose);
      final daily = DailyProgressController(
        () async => DailyProgress.fromJson({
          'localDate': '2026-12-07',
          'syncedAt': '2026-12-07T10:00:00Z',
          'streak': 1,
          'longestStreak': 1,
          'tasks': [],
          'badges': [
            {
              'code': 'first-day',
              'progress': 1,
              'target': 1,
              'earnedOn': '2026-12-07',
            },
          ],
        }),
      );
      addTearDown(daily.dispose);

      await tester.pumpWidget(
        _page(
          auth,
          ProfilePane(
            api: _Competition(),
            active: true,
            badges: controller,
            progress: daily,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Xem tất cả'), findsOneWidget);
      expect(find.text('Thành tích trước đây'), findsNothing);
    },
  );

  testWidgets('profile edits and inspects the selected badge showcase', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final semantics = tester.ensureSemantics();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final auth = await _authenticate();
    addTearDown(auth.dispose);
    final api = _BadgeFixture();
    final controller = BadgeController(
      userId: auth.user!.id,
      api: api,
      authorize: auth.requestWithSession,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _page(
        auth,
        ProfilePane(api: _Competition(), active: true, badges: controller),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trang trí huy hiệu'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Chưa mở khóa'), findsNothing);
    await tester.tap(
      find.widgetWithText(ListTile, 'Danh hiệu có tên dài để kiểm tra bố cục'),
    );
    await tester.pumpAndSettle();
    final streakChoice = find.widgetWithText(ListTile, 'Chuyên cần');
    final editorList = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(Scrollable),
    );
    await tester.dragUntilVisible(
      streakChoice.hitTestable(),
      editorList,
      const Offset(0, -80),
    );
    await tester.pumpAndSettle();
    await tester.tap(streakChoice.hitTestable());
    await tester.pumpAndSettle();
    tester.state<ScrollableState>(editorList).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đưa Chuyên cần sang trái'));
    await tester.pumpAndSettle();

    api.failSave = true;
    await tester.tap(find.text('Lưu').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Chưa lưu được huy hiệu. Hãy thử lại.'), findsOneWidget);
    api.failSave = false;
    await tester.tap(find.text('Lưu').hitTestable());
    await tester.pumpAndSettle();
    expect(api.savedIds, ['streak', 'long']);
    final strip = find.byType(BadgeShowcaseStrip);
    final announce = find.bySemanticsLabel(
      RegExp('Huy hiệu trưng bày.*Chuyên cần'),
    );
    expect(announce, findsOneWidget);
    await tester.tap(announce);
    await tester.pumpAndSettle();
    expect(find.text('Cấp Bạc'), findsOneWidget);
    expect(find.text('Cấp Vàng'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trang trí huy hiệu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Bỏ Chuyên cần'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byTooltip('Bỏ Danh hiệu có tên dài để kiểm tra bố cục'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu').hitTestable());
    await tester.pumpAndSettle();
    expect(api.savedIds, isEmpty);
    expect(strip, findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  test('new filters discard a late response and later pages deduplicate displayed rows', () async {
    final old = Completer<_Page>();
    var calls = 0;
    final pager = ScorePaging<String, _Page>(
      fetch: (page) async {
        if (calls++ == 0) return old.future;
        return page == 1
            ? (items: ['new'], next: 2)
            : (items: ['new', 'next'], next: null);
      },
      items: (page) => page.items,
      next: (page) => page.next,
      id: (row) => row,
    );
    addTearDown(pager.dispose);
    final stale = pager.refresh();
    await pager.refresh(clear: true);
    old.complete((items: ['old'], next: null));
    await stale;
    expect(pager.rows, ['new']);
    await pager.loadMore();
    expect(pager.rows, ['new', 'next']);
  });

  testWidgets(
    'leaderboard shows own rank outside the first page and refreshes filters',
    (tester) async {
      final api = _Competition();
      final auth = await _authenticate();
      addTearDown(auth.dispose);
      _smallWindow(tester);
      await tester.pumpWidget(
        _page(auth, LeaderboardPane(api: api, active: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('#22  Hạng của bạn'), findsOneWidget);
      expect(find.text('Còn 51 điểm để vượt hạng #21.'), findsOneWidget);
      expect(find.text('1 · Đồng hạng'), findsNWidgets(2));
      expect(find.byType(DropdownButton<ScoreGame>), findsNothing);
      final scroll = find.byType(CustomScrollView);
      await tester.drag(scroll, const Offset(0, -110));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(scroll, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Xem bục Top 3 đầy đủ'), findsOneWidget);
      expect(find.text('#22  Hạng của bạn'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Tải thêm'),
        250,
        scrollable: find.byType(Scrollable),
      );
      await tester.tap(find.text('Tải thêm'));
      await tester.pumpAndSettle();
      expect(api.calls.last, (ScoreGame.sudoku, 2, 123));
      await tester.tap(find.byTooltip('Xem bục Top 3 đầy đủ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tuần'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng'));
      await tester.pumpAndSettle();
      expect(api.lastFilter?.period, ScorePeriod.month);
      api.failLeaderboard = true;
      await tester.drag(scroll, const Offset(0, 360));
      await tester.pumpAndSettle();
      expect(find.text('Mất kết nối'), findsOneWidget);
      expect(find.text('Đang hiển thị bảng đã tải gần nhất.'), findsOneWidget);
      api.failLeaderboard = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cờ Caro'));
      await tester.pumpAndSettle();
      expect(api.calls.last, (ScoreGame.caro, 1, null));
      expect(find.text('Bạn chưa có hạng trong bộ lọc này.'), findsOneWidget);
      final oldCount = api.calls.length;
      await tester.drag(scroll, const Offset(0, 360));
      await tester.pumpAndSettle();
      expect(api.calls.length, oldCount + 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'friends scope preserves filters and reloads after accepting a request',
    (tester) async {
      final api = _FriendsCompetition();
      final auth = await _authenticate();
      addTearDown(auth.dispose);
      _smallWindow(tester);
      await tester.pumpWidget(
        _page(auth, LeaderboardPane(api: api, active: true)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tuần'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bạn bè'));
      await tester.pumpAndSettle();
      expect(api.lastFilter?.scope, ScoreScope.friends);
      expect(api.lastFilter?.period, ScorePeriod.month);
      expect(find.text('Bạn chưa có bạn bè.'), findsOneWidget);

      await tester.tap(find.byTooltip('Quản lý bạn bè'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'thao_test');
      await tester.tap(find.text('Gửi lời mời'));
      await tester.pumpAndSettle();
      expect(api.invited, ['thao_test']);
      expect(find.text('@thao_test · Đã gửi'), findsOneWidget);
      await tester.tap(find.text('Chấp nhận'));
      await tester.pumpAndSettle();
      expect(api.connection.status, FriendStatus.accepted);
      await tester.tap(find.byTooltip('Đóng bạn bè'));
      await tester.pumpAndSettle();
      expect(find.text('Bạn chưa có bạn bè.'), findsNothing);
      expect(find.text('Phúc'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Caro uses ELO and keeps the solo leaderboard available', (
    tester,
  ) async {
    final api = _CaroRankingCompetition();
    final auth = await _authenticate();
    addTearDown(auth.dispose);
    _smallWindow(tester);
    await tester.pumpWidget(
      _page(auth, LeaderboardPane(api: api, active: true)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cờ Caro'));
    await tester.pumpAndSettle();

    expect(api.eloCalls.last, (ScoreScope.global, 1, null));
    expect(find.text('Đối kháng · ELO'), findsOneWidget);
    expect(find.text('Còn 26 ELO để vượt hạng #2.'), findsOneWidget);
    expect(find.text('2 · Đồng hạng'), findsNWidgets(2));
    expect(find.text('Kỳ xếp hạng'), findsNothing);
    expect(find.byIcon(Icons.schedule), findsNothing);

    await tester.tap(find.text('Bạn bè'));
    await tester.pumpAndSettle();
    expect(api.eloCalls.last, (ScoreScope.friends, 1, null));
    expect(find.text('Bạn chưa có bạn bè.'), findsOneWidget);
    expect(
      find.text('Chưa có hạng ELO Caro trong nhóm bạn bè.'),
      findsOneWidget,
    );
    expect(
      find.text('Chơi một trận đối kháng để có hạng ELO.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Đấu máy'));
    await tester.pumpAndSettle();
    expect(api.lastFilter?.game, ScoreGame.caro);
    expect(api.lastFilter?.scope, ScoreScope.friends);
    expect(find.text('Kỳ xếp hạng'), findsOneWidget);
    expect(find.text('Độ khó'), findsOneWidget);
    expect(find.text('Còn 26 ELO để vượt hạng #2.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Caro ELO screen restarts paging after an updated board', (
    tester,
  ) async {
    final api = _CaroRankingCompetition(stalePage: true);
    final auth = await _authenticate();
    addTearDown(auth.dispose);
    _smallWindow(tester);
    await tester.pumpWidget(_page(auth, CaroEloLeaderboardScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('ELO Cờ Caro'), findsOneWidget);
    expect(find.text('Đấu máy'), findsNothing);
    final scrollable = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Tải thêm'),
      250,
      scrollable: scrollable,
    );
    await tester.tap(find.text('Tải thêm'));
    await tester.pumpAndSettle();

    expect(api.eloCalls, [
      (ScoreScope.global, 1, null),
      (ScoreScope.global, 2, 'old'),
      (ScoreScope.global, 1, null),
    ]);
    expect(find.text('Đấu thủ mới'), findsOneWidget);
    expect(find.text('Đấu thủ đầu'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'weekly rank movement uses arrows and Vietnamese accessibility labels',
    (tester) async {
      final api = _MovementCompetition();
      final auth = await _authenticate();
      addTearDown(auth.dispose);
      _smallWindow(tester);
      await tester.pumpWidget(
        _page(auth, LeaderboardPane(api: api, active: true)),
      );
      await tester.pumpAndSettle();

      expect(find.text('↑2'), findsNWidgets(2));
      expect(find.text('↓1'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Tăng 2 hạng so với tuần trước')),
        findsWidgets,
      );
      expect(
        find.bySemanticsLabel(RegExp('Giảm 1 hạng so với tuần trước')),
        findsWidgets,
      );
      for (final label in ['+2', '-1', '↑0', '↓0']) {
        expect(find.text(label), findsNothing);
      }
      await tester.tap(find.text('Tuần'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tháng'));
      await tester.pumpAndSettle();
      expect(find.text('↑2'), findsNothing);
      expect(find.text('↓1'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'an expired weekly board reloads once and drops the old movement',
    (tester) async {
      final api = _MovementCompetition(expireFirstPage: true);
      final auth = await _authenticate();
      addTearDown(auth.dispose);
      _smallWindow(tester);
      await tester.pumpWidget(
        _page(auth, LeaderboardPane(api: api, active: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tuần đã kết thúc'), findsOneWidget);
      expect(api.requests, 1);
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(api.requests, 2);
      expect(find.text('Tuần đã kết thúc'), findsNothing);
      expect(find.text('↑2'), findsNothing);
      await tester.pump(const Duration(seconds: 15));
      expect(api.requests, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('profile renders Caro outcomes and can filter personal history', (
    tester,
  ) async {
    final api = _Competition();
    final auth = await _authenticate();
    addTearDown(auth.dispose);
    _smallWindow(tester);
    await tester.pumpWidget(_page(auth, ProfilePane(api: api, active: true)));
    await tester.pumpAndSettle();
    expect(find.text('Tổng điểm'), findsOneWidget);
    expect(find.text('Chuỗi ngày'), findsOneWidget);
    expect(find.text('Tải lại hồ sơ'), findsNothing);
    expect(find.byTooltip('Cài đặt tài khoản'), findsOneWidget);
    await tester.tap(find.byTooltip('Cài đặt tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Tên đăng nhập'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final detail = find.textContaining('Hòa · 225 nước');
    await tester.ensureVisible(detail);
    expect(detail, findsOneWidget);
    expect(find.byTooltip('Xem lại ván'), findsNothing);
    expect(find.textContaining('Lịch sử điểm'), findsOneWidget);
    expect(find.byIcon(Icons.schedule), findsOneWidget);

    final puzzle = find.widgetWithText(ChoiceChip, 'Xếp hình');
    await tester.scrollUntilVisible(
      puzzle,
      220,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(puzzle.hitTestable());
    await tester.pumpAndSettle();
    expect(api.historyFilter, ScoreGame.puzzle);
    expect(find.text('Chưa có ván đã lưu cho lựa chọn này.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile opens a saved Caro replay and can retry a failed load', (
    tester,
  ) async {
    final api = _Competition()..replayAvailable = true;
    final auth = await _authenticate();
    addTearDown(auth.dispose);
    _smallWindow(tester);
    await tester.pumpWidget(_page(auth, ProfilePane(api: api, active: true)));
    await tester.pumpAndSettle();
    final open = find.byTooltip('Xem lại ván');
    await tester.scrollUntilVisible(
      open,
      220,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(open.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Mất kết nối'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Nước 0 / 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Về cuối'));
    await tester.pumpAndSettle();
    expect(find.text('Nước 2 / 2 · O · Hàng 8, cột 9'), findsOneWidget);
    expect(api.replayRequests, ['25', '25']);
  });

  testWidgets(
    'profile limits preview to five, opens full history and keeps cached scores offline',
    (tester) async {
      final api = _Competition()..historyCount = 7;
      final auth = await _authenticate();
      addTearDown(auth.dispose);
      _smallWindow(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_page(auth, ProfilePane(api: api, active: true)));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.schedule), findsNWidgets(5));
      expect(tester.takeException(), isNull);
      final more = find.text('Xem thêm');
      await tester.scrollUntilVisible(
        more,
        360,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(more.hitTestable());
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.schedule), findsNWidgets(7));
      await tester.pageBack();
      await tester.pumpAndSettle();

      api.failHistory = true;
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();
      expect(
        find.text('Đang hiển thị dữ liệu đã tải gần nhất.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.schedule), findsNWidgets(5));
    },
  );

  testWidgets(
    'shows the same personal records and uses a compact history filter',
    (tester) async {
      final api = _ProfileHistoryCompetition();
      final auth = await _authenticate();
      addTearDown(auth.dispose);
      _smallWindow(tester);
      await tester.pumpWidget(_page(auth, ProfilePane(api: api, active: true)));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Kỷ lục điểm cá nhân theo trò'), findsOneWidget);
      expect(find.text('Không lỗi'), findsOneWidget);
      final more = find.text('Xem thêm');
      await tester.scrollUntilVisible(
        more,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(more.hitTestable());
      await tester.pumpAndSettle();
      expect(find.byTooltip('Kỷ lục điểm cá nhân theo trò'), findsOneWidget);
      expect(find.text('Không lỗi'), findsOneWidget);
      expect(find.text('Hôm qua'), findsOneWidget);
      expect(find.text('Tuần trước'), findsOneWidget);
      expect(find.text('Độ khó'), findsNothing);
      final scrollCue = find.byTooltip('Xem thêm trò chơi trong bộ lọc');
      await tester.tap(scrollCue.hitTestable());
      await tester.pumpAndSettle();
      expect(scrollCue, findsNothing);
      expect(
        find.widgetWithText(ChoiceChip, 'Rubik').hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.text('Bộ lọc'));
      await tester.pumpAndSettle();
      expect(find.text('Độ khó'), findsOneWidget);
      expect(find.text('Sắp xếp'), findsOneWidget);
      await tester.tap(find.byType(DropdownButton<ScoreHistorySort>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Điểm cao nhất').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Áp dụng'));
      await tester.pumpAndSettle();
      expect(api.sort, ScoreHistorySort.highScore);
      expect(find.text('Tuần trước'), findsNothing);
    },
  );
}

class _BadgeFixture extends Fake implements BadgeApi {
  static const _longName = 'Danh hiệu có tên dài để kiểm tra bố cục';
  static const _names = {
    'long': _longName,
    'streak': 'Chuyên cần',
    'locked': 'Chưa mở khóa',
  };
  bool failSave = false;
  List<String> savedIds = [];

  Map<String, Object> _entry(String id) => {
    'badgeId': id,
    'nameVi': _names[id]!,
    'icon': 'flame',
    'tier': id == 'long' ? 3 : 2,
  };

  @override
  Future<BadgeSnapshot> badgeSnapshot(String token) async =>
      BadgeSnapshot.fromJson({
        'catalogVersion': 1,
        'catalog': [
          for (final (id, name) in _names.entries.map(
            (entry) => (entry.key, entry.value),
          ))
            BadgeDefinition(
              id: id,
              nameVi: name,
              group: BadgeGroup.dedication,
              icon: 'flame',
              metricKey: id,
              thresholds: [1, 2, 3],
              unit: 'lần',
              descriptionVi: name,
              ctaTarget: 'sudoku',
            ).toJson(),
        ],
        'progress': [
          const BadgeProgress(badgeId: 'long', tier: 3).toJson(),
          const BadgeProgress(badgeId: 'streak', tier: 2).toJson(),
        ],
        'badgeXp': 0,
        'pending': [],
        'syncedAt': '2026-12-07T10:00:00Z',
        'equippedFrameId': 'long',
        'showcase': savedIds.map(_entry).toList(),
      });

  @override
  Future<List<BadgeShowcaseEntry>> saveBadgeShowcase(
    String token,
    List<String> badgeIds,
  ) async {
    if (failSave) throw const AuthRequestException('Mất kết nối');
    savedIds = List.of(badgeIds);
    return BadgeShowcaseEntry.listFromJson(savedIds.map(_entry).toList());
  }
}

class _CaroRankingCompetition extends _FriendsCompetition
    implements CaroLeaderboardApi {
  _CaroRankingCompetition({this.stalePage = false});

  final bool stalePage;
  final eloCalls = <(ScoreScope, int, String?)>[];

  @override
  Future<LeaderboardPage> caroEloLeaderboard(
    String token,
    ScoreScope scope,
    int page, {
    int? asOf,
    String? scopeVersion,
  }) async {
    eloCalls.add((scope, page, scopeVersion));
    if (scope == ScoreScope.friends) {
      return const LeaderboardPage(
        entries: [],
        me: null,
        nextPage: null,
        asOf: 123,
        friendsCount: 0,
        scopeVersion: 'friends',
      );
    }
    if (page == 2 && stalePage) {
      throw const AuthRequestException(
        'Bảng ELO đã thay đổi.',
        statusCode: 409,
      );
    }
    final refreshed = stalePage && eloCalls.length > 1;
    const me = LeaderboardEntry(
      userId: '1',
      displayName: 'Mai',
      avatarUrl: null,
      rank: 4,
      score: 1100,
      durationSec: 0,
      mine: true,
    );
    const ahead = LeaderboardEntry(
      userId: '3',
      displayName: 'Đồng hạng',
      avatarUrl: null,
      rank: 2,
      score: 1125,
      durationSec: 0,
      mine: false,
      tied: true,
    );
    return LeaderboardPage(
      entries: [
        LeaderboardEntry(
          userId: refreshed ? '7' : '2',
          displayName: refreshed ? 'Đấu thủ mới' : 'Đấu thủ đầu',
          avatarUrl: null,
          rank: 1,
          score: refreshed ? 1230 : 1200,
          durationSec: 0,
          mine: false,
        ),
        ahead,
        const LeaderboardEntry(
          userId: '4',
          displayName: 'An',
          avatarUrl: null,
          rank: 2,
          score: 1125,
          durationSec: 0,
          mine: false,
          tied: true,
        ),
        me,
        for (var rank = 5; stalePage && rank <= 15; rank++)
          LeaderboardEntry(
            userId: 'caro-$rank',
            displayName: 'Người chơi $rank',
            avatarUrl: null,
            rank: rank,
            score: 1090 - rank,
            durationSec: 0,
            mine: false,
          ),
      ],
      me: me,
      ahead: ahead,
      nextPage: stalePage && !refreshed ? 2 : null,
      asOf: refreshed ? 124 : 123,
      scopeVersion: refreshed ? 'new' : 'old',
    );
  }
}

typedef _Page = ({List<String> items, int? next});

void _smallWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _page(AuthController auth, Widget pane) => ChangeNotifierProvider.value(
  value: auth,
  child: MaterialApp(
    theme: NeuroTheme.light(),
    home: Scaffold(body: pane),
  ),
);

Future<AuthController> _authenticate() async {
  final controller = AuthController(api: _Auth(), tokenStore: _Store());
  await controller.login('mai', 'password-for-test');
  return controller;
}

class _Auth implements AuthApi {
  @override
  Future<AuthTokens> login(String identifier, String password) async =>
      const AuthTokens(accessToken: 'access', refreshToken: 'refresh');

  @override
  Future<AuthUser> me(String accessToken) async => const AuthUser(
    id: '1',
    username: 'mai',
    email: 'mai@example.test',
    displayName: 'Mai',
    avatarUrl: null,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Store implements RefreshTokenStore {
  @override
  Future<void> write(String token) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<String?> read() async => null;
}

class _Competition implements CompetitionApi, CaroReplayApi {
  final calls = <(ScoreGame, int, int?)>[];
  ScoreGame? historyFilter;
  ScoreFilter? lastFilter;
  bool failLeaderboard = false;
  bool replayAvailable = false;
  bool failHistory = false;
  int historyCount = 1;
  final replayRequests = <String>[];

  @override
  Future<CaroReplayRecord> caroReplay(String token, String sessionId) async {
    replayRequests.add(sessionId);
    if (replayRequests.length == 1) {
      throw const AuthRequestException('Mất kết nối');
    }
    return const CaroReplayRecord(
      difficulty: ScoreDifficulty.easy,
      outcome: RoundOutcome.draw,
      moves: [(index: 112, mark: CaroMark.x), (index: 113, mark: CaroMark.o)],
    );
  }

  @override
  Future<LeaderboardPage> leaderboard(
    String token,
    ScoreFilter filter,
    int page,
    int? asOf, {
    String? scopeVersion,
  }) async {
    calls.add((filter.game, page, asOf));
    lastFilter = filter;
    if (failLeaderboard) throw const AuthRequestException('Mất kết nối');
    if (filter.game == ScoreGame.caro) {
      return const LeaderboardPage(
        entries: [],
        me: null,
        nextPage: null,
        asOf: 123,
      );
    }
    const me = LeaderboardEntry(
      userId: '1',
      displayName: 'Mai',
      avatarUrl: null,
      rank: 22,
      score: 700,
      durationSec: 25,
      mine: true,
    );
    return LeaderboardPage(
      entries: page == 1
          ? [
              for (var i = 1; i <= 18; i++)
                LeaderboardEntry(
                  userId: 'player-$i',
                  displayName: 'Người chơi $i',
                  avatarUrl: null,
                  rank: i == 2 ? 1 : i,
                  score: 900 - i,
                  durationSec: 15 + i,
                  mine: false,
                  tied: i <= 2,
                ),
            ]
          : const [me],
      me: me,
      ahead: const LeaderboardEntry(
        userId: 'other',
        displayName: 'An',
        avatarUrl: null,
        rank: 21,
        score: 750,
        durationSec: 20,
        mine: false,
      ),
      nextPage: page == 1 ? 2 : null,
      asOf: 123,
    );
  }

  @override
  Future<ScoreHistoryPage> scoreHistory(
    String token,
    ScoreGame? game,
    int page,
  ) async {
    historyFilter = game;
    if (failHistory) throw const AuthRequestException('Mất kết nối');
    return ScoreHistoryPage(
      entries: game == ScoreGame.puzzle
          ? []
          : [
              for (var row = 0; row < historyCount; row++)
                ScoreHistoryEntry(
                  sessionId: '${25 + row}',
                  game: ScoreGame.caro,
                  difficulty: ScoreDifficulty.easy,
                  score: 0,
                  durationSec: 202,
                  mistakes: 0,
                  moveCount: 225,
                  outcome: RoundOutcome.draw,
                  finishedAt: DateTime.utc(2026, 11, 20),
                  replayAvailable: replayAvailable,
                ),
            ],
      stats: const [],
      nextPage: null,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ProfileHistoryCompetition extends _Competition
    implements FilteredScoreHistoryApi {
  ScoreHistorySort sort = ScoreHistorySort.recent;

  @override
  Future<ScoreHistoryPage> scoreHistory(
    String token,
    ScoreGame? game,
    int page,
  ) => filteredHistory(token, game, page);

  @override
  Future<ScoreHistoryPage> filteredHistory(
    String token,
    ScoreGame? game,
    int page, {
    ScoreDifficulty? difficulty,
    ScoreHistorySort sort = ScoreHistorySort.recent,
  }) async {
    this.sort = sort;
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final monday = DateTime.utc(now.year, now.month, now.day - now.weekday + 1);
    return ScoreHistoryPage(
      entries: [
        for (final (index, date) in [
          now,
          now.subtract(const Duration(days: 1)),
          monday.subtract(const Duration(days: 3)),
          monday.subtract(const Duration(days: 4)),
          monday.subtract(const Duration(days: 5)),
          monday.subtract(const Duration(days: 6)),
        ].indexed)
          ScoreHistoryEntry(
            sessionId: '${index + 1}',
            game: ScoreGame.sudoku,
            difficulty: ScoreDifficulty.easy,
            score: 950 - index,
            durationSec: 60,
            mistakes: index,
            moveCount: null,
            outcome: RoundOutcome.solved,
            finishedAt: date.subtract(const Duration(hours: 7)),
          ),
      ],
      stats: const [
        GameScoreStats(
          game: ScoreGame.sudoku,
          played: 6,
          bestScore: 950,
          wins: 0,
        ),
      ],
      nextPage: null,
    );
  }
}

class _FriendsCompetition extends _Competition implements FriendsApi {
  final invited = <String>[];
  var connection = const FriendConnection(
    userId: 'friend',
    username: 'phuc_test',
    displayName: 'Phúc',
    status: FriendStatus.incoming,
  );

  @override
  Future<List<FriendConnection>> friends(String token) async => [
    connection,
    for (final username in invited)
      FriendConnection(
        userId: username,
        username: username,
        displayName: 'Thảo',
        status: FriendStatus.outgoing,
      ),
  ];

  @override
  Future<void> inviteFriend(String token, String username) async =>
      invited.add(username);

  @override
  Future<void> acceptFriend(String token, String userId) async {
    connection = FriendConnection(
      userId: userId,
      username: connection.username,
      displayName: connection.displayName,
      status: FriendStatus.accepted,
    );
  }

  @override
  Future<void> removeFriend(
    String token,
    String userId,
    FriendStatus status,
  ) async => invited.remove(userId);

  @override
  Future<LeaderboardPage> leaderboard(
    String token,
    ScoreFilter filter,
    int page,
    int? asOf, {
    String? scopeVersion,
  }) async {
    if (filter.scope == ScoreScope.global) {
      return super.leaderboard(
        token,
        filter,
        page,
        asOf,
        scopeVersion: scopeVersion,
      );
    }
    lastFilter = filter;
    final isAccepted = connection.status == FriendStatus.accepted;
    return LeaderboardPage(
      entries: isAccepted
          ? const [
              LeaderboardEntry(
                userId: 'friend',
                displayName: 'Phúc',
                avatarUrl: null,
                rank: 1,
                score: 500,
                durationSec: 40,
                mine: false,
              ),
            ]
          : const [],
      me: null,
      nextPage: null,
      asOf: DateTime.now().millisecondsSinceEpoch,
      friendsCount: isAccepted ? 1 : 0,
    );
  }
}

class _MovementCompetition extends _Competition {
  _MovementCompetition({this.expireFirstPage = false});

  final bool expireFirstPage;
  int requests = 0;

  @override
  Future<LeaderboardPage> leaderboard(
    String token,
    ScoreFilter filter,
    int page,
    int? asOf, {
    String? scopeVersion,
  }) async {
    final first = requests++ == 0;
    final old = expireFirstPage && first;
    final compare =
        filter.period == ScorePeriod.week && (!expireFirstPage || old);
    final snapshot = DateTime.now().subtract(
      old ? const Duration(days: 8) : Duration.zero,
    );
    final me = LeaderboardEntry(
      userId: '1',
      displayName: 'Mai',
      avatarUrl: null,
      rank: 2,
      score: 750,
      durationSec: 22,
      mine: true,
      rankDelta: compare ? 2 : null,
    );
    return LeaderboardPage(
      entries: [
        LeaderboardEntry(
          userId: '97',
          displayName: 'Người dẫn đầu',
          avatarUrl: null,
          rank: 1,
          score: 800,
          durationSec: 20,
          mine: false,
          rankDelta: compare ? -1 : null,
        ),
        me,
        const LeaderboardEntry(
          userId: '98',
          displayName: 'Người giữ hạng',
          avatarUrl: null,
          rank: 3,
          score: 700,
          durationSec: 23,
          mine: false,
          rankDelta: 0,
        ),
      ],
      me: me,
      nextPage: null,
      asOf: snapshot.millisecondsSinceEpoch,
    );
  }
}
