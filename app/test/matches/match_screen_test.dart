import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/auth/auth_controller.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/badges/badge_level_up_screen.dart';
import 'package:game_tri_tue/badges/badge_models.dart';
import 'package:game_tri_tue/core/api_client.dart';
import 'package:game_tri_tue/core/daily_progress.dart';
import 'package:game_tri_tue/core/neuro_theme.dart';
import 'package:game_tri_tue/core/rewards_api.dart';
import 'package:game_tri_tue/game_home.dart';
import 'package:game_tri_tue/matches/elo_leaderboard_screen.dart';
import 'package:game_tri_tue/matches/match_api.dart';
import 'package:game_tri_tue/matches/match_controller.dart';
import 'package:game_tri_tue/matches/match_screen.dart';
import 'package:game_tri_tue/scores/competition_api.dart';
import 'package:game_tri_tue/sudoku/sudoku_api.dart';
import 'package:game_tri_tue/sudoku/sudoku_grid.dart';
import 'package:game_tri_tue/sudoku/sudoku_puzzle.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('Source Sans 3');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/SourceSans3-$weight.ttf'));
    }
    await font.load();
  });

  testWidgets('keeps the empty puzzle metric clear of the card edge', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final games = _PracticeApi()..bestPuzzleScore = null;
    await _pumpGameHome(tester, games, textScale: 1.5);

    final puzzleCard = find.byWidgetPredicate(
      (widget) => widget is Material && widget.color == NeuroTheme.slidingFill,
    );
    final caroCard = find.byWidgetPredicate(
      (widget) => widget is Material && widget.color == NeuroTheme.caroFill,
    );
    final puzzleMetric = find.descendant(
      of: puzzleCard,
      matching: find.textContaining('Chưa có điểm'),
    );
    await tester.ensureVisible(puzzleMetric);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(puzzleCard).dy -
          tester.getBottomLeft(puzzleMetric).dy,
      greaterThanOrEqualTo(16),
    );
    const emptyMetric = 'Chưa có điểm';
    expect(find.text(emptyMetric), findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(puzzleMetric);
    expect(
      paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: emptyMetric.length),
      ),
      hasLength(1),
    );
    expect(tester.getSize(puzzleCard).height, tester.getSize(caroCard).height);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows pending badge awards one at a time from Home', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final games = _AwardPracticeApi();
    await _pumpGameHome(tester, games);

    final celebrations = find.byType(BadgeLevelUpScreen, skipOffstage: false);
    expect(celebrations, findsOneWidget);
    expect(tester.widget<BadgeLevelUpScreen>(celebrations).award.tier, 1);

    await tester.tap(find.text('Xem huy hiệu'));
    await tester.pumpAndSettle();
    final detailBack = find.text('Tất cả huy hiệu');
    expect(detailBack, findsOneWidget);
    expect(celebrations, findsOneWidget);

    await tester.tap(detailBack);
    await tester.pumpAndSettle();
    expect(tester.widget<BadgeLevelUpScreen>(celebrations).award.tier, 1);
    await tester.tap(find.text('Nhận thưởng'));
    for (var frame = 0; frame < 20; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(celebrations.evaluate().length, lessThanOrEqualTo(1));
    }
    await tester.pumpAndSettle();
    expect(celebrations, findsOneWidget);
    expect(tester.widget<BadgeLevelUpScreen>(celebrations).award.tier, 2);
    expect(games.claims, ['award-1']);

    await tester.tap(find.text('Nhận thưởng'));
    await tester.pumpAndSettle();
    expect(celebrations, findsNothing);
    expect(games.claims, ['award-1', 'award-2']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reviews a completed daily challenge from its success card', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = _Fixture();
    final games = _PracticeApi()..sudokuDone = true;
    final auth = AuthController(api: api, tokenStore: api);
    await auth.login('guest', 'test password');
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthController>.value(
        value: auth,
        child: MaterialApp(
          theme: NeuroTheme.light(),
          home: GameHome(
            sudokuApi: games,
            competitionApi: games,
            health: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sudoku · Đã hoàn thành'), findsOneWidget);
    expect(find.text('Xem'), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Xem lại'));
    await tester.pumpAndSettle();
    expect(find.text('Nhiệm vụ hôm nay'), findsOneWidget);
    expect(find.text('1/2 hoàn thành'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opens the challenge only from the Sudoku game', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final api = _Fixture();
    final games = _PracticeApi();
    final auth = AuthController(api: api, tokenStore: api);
    await auth.login('guest', 'test password');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthController>.value(value: auth),
          Provider<MatchApi>.value(value: api),
        ],
        child: MaterialApp(
          home: GameHome(
            sudokuApi: games,
            competitionApi: games,
            health: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Thách đấu Sudoku'), findsNothing);
    expect(find.text('Thách đấu 1 đấu 1'), findsNothing);
    final missionButton = find
        .ancestor(of: find.text('Nhiệm vụ'), matching: find.byType(InkWell))
        .first;
    final sudokuMission = find.text('Giải một ván Sudoku');
    final rankedMission = find.text('Hoàn thành một ván Xếp hình hoặc Caro');
    final library = find.text('Chọn trò chơi');
    final sudoku = tester.getTopLeft(find.text('Sudoku'));
    final cube = tester.getTopLeft(find.text('Rubik 3×3'));
    final puzzle = tester.getTopLeft(find.text('Xếp hình'));
    final caro = tester.getTopLeft(find.text('Cờ Caro'));
    expect(sudoku.dx, lessThan(cube.dx));
    expect(puzzle.dx, closeTo(sudoku.dx, 1));
    expect(caro.dx, closeTo(cube.dx, 1));
    expect(puzzle.dy, greaterThan(sudoku.dy));
    expect(tester.getTopLeft(library).dy, lessThan(sudoku.dy));
    final progress = find.text('Luyện tuần này');
    final challenge = find.text('Thử thách hôm nay');
    expect(find.text('Tiến độ Sudoku trên thiết bị'), findsNothing);
    expect(find.text('Bắt đầu chuỗi luyện tập'), findsNothing);
    expect(find.text('Chưa có kỷ lục'), findsOneWidget);
    expect(find.text('Cao nhất · 1.280 điểm'), findsOneWidget);
    expect(find.text('Chưa có hạng ELO'), findsOneWidget);
    expect(find.text('Mức đề xuất · Vừa'), findsOneWidget);
    expect(find.text('Chuỗi điểm danh'), findsOneWidget);
    expect(sudokuMission, findsNothing);
    expect(rankedMission, findsNothing);
    expect(
      tester.getSize(missionButton).shortestSide,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester.getTopLeft(progress).dy,
      lessThan(tester.getTopLeft(challenge).dy),
    );
    expect(
      tester.getTopLeft(challenge).dy,
      lessThan(tester.getTopLeft(library).dy),
    );

    await tester.tap(missionButton);
    await tester.pumpAndSettle();
    expect(find.text('0/2 hoàn thành'), findsOneWidget);
    expect(sudokuMission, findsOneWidget);
    expect(rankedMission, findsOneWidget);
    final closeMissions = find.byTooltip('Đóng nhiệm vụ');
    expect(
      tester.getSize(closeMissions).shortestSide,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(closeMissions);
    await tester.pumpAndSettle();
    expect(sudokuMission, findsNothing);

    await tester.tap(missionButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: rankedMission, matching: find.byType(Card)).first,
        matching: find.text('Chơi'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xếp hình · Xếp hạng'), findsOneWidget);
    expect(find.text('Cờ Caro · Xếp hạng'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(sudokuMission, findsNothing);

    await tester.tap(missionButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: sudokuMission, matching: find.byType(Card)).first,
        matching: find.text('Chơi'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chọn độ khó'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(sudokuMission, findsNothing);

    final notice = find.text('1 lời mời thách đấu');
    await tester.ensureVisible(notice);
    await tester.tap(notice);
    await tester.pumpAndSettle();
    expect(find.text('Chọn độ khó'), findsOneWidget);
    expect(find.text('ELO 1000'), findsOneWidget);

    await tester.tap(find.text('Thách đấu 1 đấu 1'));
    await tester.pumpAndSettle();
    expect(find.text('Thách đấu Sudoku'), findsOneWidget);
    expect(find.text('Chấp nhận'), findsOneWidget);
    await tester.ensureVisible(find.text('Bảng ELO'));
    await tester.tap(find.text('Bảng ELO'));
    await tester.pumpAndSettle();
    expect(find.text('Bảng xếp hạng ELO'), findsOneWidget);
    expect(find.text('Chơi một trận để có hạng'), findsOneWidget);
    expect(find.text('ELO 1000'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Chọn độ khó'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    auth.dispose();
  });

  testWidgets('shows the personal ELO rank even outside the first page', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final api = _Fixture()
      ..elo = const EloLeaderboardPage(
        entries: [
          EloLeaderboardEntry(
            userId: '1',
            displayName: 'Hà',
            rank: 1,
            elo: 1420,
          ),
        ],
        me: EloLeaderboardEntry(
          userId: '2',
          displayName: 'guest',
          rank: 23,
          elo: 1108,
        ),
        nextPage: null,
      );
    final auth = AuthController(api: api, tokenStore: api);
    await auth.login('guest', 'test password');
    final controller = MatchController(api, auth);
    await controller.connect();
    await tester.pumpWidget(
      MaterialApp(home: MatchScreen(controller: controller)),
    );
    await tester.ensureVisible(find.text('Bảng ELO'));
    await tester.tap(find.text('Bảng ELO'));
    await tester.pumpAndSettle();
    expect(find.text('#23'), findsOneWidget);
    expect(find.text('ELO 1108'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'Hạng 1.*Hà.*ELO 1420')),
      findsOneWidget,
    );
    semantics.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    auth.dispose();
  });

  testWidgets(
    'reloads page one if the personal ELO changes during pagination',
    (tester) async {
      const old = EloLeaderboardEntry(
        userId: '2',
        displayName: 'guest',
        rank: 3,
        elo: 1000,
      );
      const current = EloLeaderboardEntry(
        userId: '2',
        displayName: 'guest',
        rank: 2,
        elo: 1016,
      );
      final calls = <int>[];
      final api = _Fixture()
        ..onEloPage = (page) {
          calls.add(page);
          return switch (calls.length) {
            1 => const EloLeaderboardPage(entries: [old], me: old, nextPage: 2),
            2 => const EloLeaderboardPage(
              entries: [],
              me: current,
              nextPage: null,
            ),
            _ => const EloLeaderboardPage(
              entries: [current],
              me: current,
              nextPage: null,
            ),
          };
        };
      final auth = AuthController(api: api, tokenStore: api);
      await auth.login('guest', 'test password');
      await tester.pumpWidget(
        MaterialApp(
          home: EloLeaderboardScreen(api: api, auth: auth),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('ELO 1000'), findsNWidgets(2));
      await tester.tap(find.text('Tải thêm'));
      await tester.pumpAndSettle();
      expect(calls, [1, 2, 1]);
      expect(find.text('ELO 1016'), findsNWidgets(2));
      expect(find.text('ELO 1000'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      auth.dispose();
    },
  );

  testWidgets(
    'accepts an invitation and keeps the result after the match ends',
    (tester) async {
      final api = _Fixture();
      final auth = AuthController(api: api, tokenStore: api);
      await auth.login('guest', 'test password');
      final controller = MatchController(api, auth);
      await controller.connect();
      await tester.pumpWidget(
        MaterialApp(home: MatchScreen(controller: controller)),
      );
      expect(find.text('@host'), findsOneWidget);

      await tester.tap(find.text('Chấp nhận'));
      await tester.pumpAndSettle();
      expect(find.text('Sẵn sàng'), findsOneWidget);
      await tester.tap(find.text('Sẵn sàng'));
      await tester.pumpAndSettle();
      expect(find.text('Bạn đã sẵn sàng'), findsOneWidget);

      api.socket.push(_snapshot('ended', 4, outcome: 'win'));
      await tester.pumpAndSettle();
      expect(find.text('✓'), findsOneWidget);
      expect(find.text('Bạn thắng'), findsNothing);
      expect(find.text('Trước trận 1000'), findsOneWidget);
      expect(find.text('1016'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('+16')).style?.color,
        NeuroTheme.success,
      );

      // A late render update must not overwrite the committed result.
      api.socket.push(_snapshot('waiting', 3, ready: true));
      await tester.pump();
      expect(find.text('✓'), findsOneWidget);
      await tester.tap(find.text('Về sảnh thách đấu'));
      await tester.pumpAndSettle();
      expect(find.text('Mời bạn chơi'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      auth.dispose();
    },
  );

  testWidgets(
    'shows an accessible loss mark and a negative ELO in history and results',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final api = _Fixture(
        initial: _snapshot('ended', 3, outcome: 'loss', eloAfter: 984),
      );
      final auth = AuthController(api: api, tokenStore: api);
      await auth.login('guest', 'test password');
      final controller = MatchController(api, auth);
      await controller.connect();
      await tester.pumpWidget(
        MaterialApp(home: MatchScreen(controller: controller)),
      );

      final mark = find.text('✕');
      final delta = find.text('−16');
      await tester.ensureVisible(mark);
      expect(mark, findsOneWidget);
      expect(tester.widget<Text>(delta).style?.color, NeuroTheme.error);
      await tester.tap(mark);
      await tester.pumpAndSettle();

      expect(find.text('Bạn thua'), findsNothing);
      expect(find.text('984'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Thua')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Giảm 16 ELO')), findsWidgets);
      expect(tester.widget<Text>(delta).style?.color, NeuroTheme.error);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      auth.dispose();
      semantics.dispose();
    },
  );

  testWidgets('shows both Sudoku showcases while waiting and playing', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    final api = _Fixture(initial: _snapshot('waiting', 3, showcase: true));
    final auth = AuthController(api: api, tokenStore: api);
    await auth.login('guest', 'test password');
    final controller = MatchController(api, auth);
    await controller.connect();
    await tester.pumpWidget(
      MaterialApp(home: MatchScreen(controller: controller)),
    );
    await tester.pumpAndSettle();

    final ownBadges = find.bySemanticsLabel(RegExp('Thợ Giải.*Bạc'));
    final opponentBadges = find.bySemanticsLabel(RegExp('Kỷ Lục Gia.*Vàng'));
    expect(find.text('@guest'), findsOneWidget);
    expect(find.text('@host'), findsOneWidget);
    expect(ownBadges, findsOneWidget);
    expect(opponentBadges, findsOneWidget);
    await tester.tap(opponentBadges);
    await tester.pumpAndSettle();
    expect(find.text('Kỷ Lục Gia'), findsOneWidget);
    expect(find.text('Cấp Vàng'), findsOneWidget);
    Navigator.of(tester.element(find.text('Kỷ Lục Gia'))).pop();
    await tester.pumpAndSettle();

    api.socket.push(_snapshot('playing', 4, showcase: true));
    await tester.pumpAndSettle();
    expect(ownBadges, findsOneWidget);
    expect(opponentBadges, findsOneWidget);
    expect(find.byType(SudokuGrid), findsOneWidget);
    expect(find.textContaining('Thời gian'), findsOneWidget);
    expect(tester.takeException(), isNull);

    api.socket.push(_snapshot('playing', 5));
    await tester.pumpAndSettle();
    expect(ownBadges, findsNothing);
    expect(opponentBadges, findsNothing);
    expect(find.byType(SudokuGrid), findsOneWidget);

    semantics.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    auth.dispose();
  });

  testWidgets('clears pencil marks on a blank cell without sending a move', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 920));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _Fixture(initial: _snapshot('playing', 5));
    final auth = AuthController(api: api, tokenStore: api);
    await auth.login('guest', 'test password');
    final controller = MatchController(api, auth);
    await controller.connect();
    await tester.pumpWidget(
      MaterialApp(home: MatchScreen(controller: controller)),
    );
    await tester.tap(find.byKey(const ValueKey('sudoku-cell-0')));
    await tester.tap(find.text('Ghi chú'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sudoku-digit-1')));
    await tester.pump();
    final board = tester.widget<SudokuGrid>(find.byType(SudokuGrid)).board;
    expect(board.notesAt(0), 1 << 1);
    await tester.tap(find.byTooltip('Xóa số'));
    await tester.pump();
    expect(board.notesAt(0), 0);
    expect(controller.match('fixture')?.moveNo, 0);
    expect(api.socket.requests, ['join']);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    auth.dispose();
  });
}

MatchSnapshot _snapshot(
  String status,
  int revision, {
  bool ready = false,
  String? outcome,
  int eloAfter = 1016,
  bool showcase = false,
}) {
  Map<String, dynamic> player(String username, bool isReady) => {
    'username': username,
    'displayName': username,
    'ready': isReady,
    'correctCells': 0,
    'durationSec': null,
    'mistakes': 0,
    'score': null,
    if (showcase)
      'showcase': [
        if (username == 'guest')
          {'badgeId': 'solver', 'nameVi': 'Thợ Giải', 'icon': 'grid', 'tier': 2}
        else
          {
            'badgeId': 'record',
            'nameVi': 'Kỷ Lục Gia',
            'icon': 'bolt',
            'tier': 3,
          },
      ],
  };
  final serverNow = DateTime.now().millisecondsSinceEpoch;
  return MatchSnapshot.fromJson({
    'id': 'fixture',
    'difficulty': 'easy',
    'status': status,
    'revision': revision,
    'serverNow': serverNow,
    'role': 'guest',
    'wrongCells': <int>[],
    'moveNo': 0,
    'me': player('guest', ready),
    'opponent': player('host', false),
    if (status == 'playing') ...{
      'startsAt': serverNow,
      'puzzle': '0' * 81,
      'board': '0' * 81,
    },
    if (outcome != null)
      'result': {'outcome': outcome, 'eloBefore': 1000, 'eloAfter': eloAfter},
  });
}

class _Fixture
    implements MatchApi, AuthApi, RefreshTokenStore, EloLeaderboardApi {
  _Fixture({this.initial});

  final MatchSnapshot? initial;
  final socket = _Channel();
  EloLeaderboardPage Function(int)? onEloPage;
  EloLeaderboardPage elo = const EloLeaderboardPage(
    entries: [],
    me: null,
    nextPage: null,
  );
  static const tokens = AuthTokens(
    accessToken: 'access',
    refreshToken: 'refresh',
  );

  @override
  Future<List<MatchSnapshot>> matches(String token) async => [
    initial ?? _snapshot('invited', 1),
  ];

  @override
  Future<MatchSocket> openMatches(String token) async => socket;

  @override
  Future<EloLeaderboardPage> eloLeaderboard(String token, int page) async =>
      onEloPage?.call(page) ?? elo;

  @override
  Future<MatchSnapshot> decide(
    String token,
    String id,
    MatchDecision decision,
  ) async {
    expect(decision, MatchDecision.accept);
    return _snapshot('waiting', 2);
  }

  @override
  Future<MatchSnapshot> invite(
    String token,
    String username,
    SudokuDifficulty difficulty,
    String requestId,
  ) => throw UnimplementedError();

  @override
  Future<AuthTokens> login(String identifier, String password) async => tokens;

  @override
  Future<AuthTokens> refresh(String refreshToken) async => tokens;

  @override
  Future<AuthUser> me(String accessToken) async => const AuthUser(
    id: '2',
    username: 'guest',
    email: 'guest@example.test',
    displayName: 'guest',
    avatarUrl: null,
  );

  @override
  Future<void> logout(String refreshToken) async {}
  @override
  Future<void> register(Registration registration) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String token) async {}
}

class _Channel implements MatchSocket {
  final _updates = StreamController<MatchSnapshot>.broadcast();
  final requests = <String>[];
  bool _closed = false;

  @override
  bool get connected => !_closed;
  @override
  Stream<MatchSnapshot> get updates => _updates.stream;
  void push(MatchSnapshot match) => _updates.add(match);

  @override
  Future<MatchSnapshot> request(
    String event,
    Map<String, Object> payload,
  ) async {
    requests.add(event);
    return event == 'ready'
        ? _snapshot('waiting', 3, ready: true)
        : _snapshot('waiting', 2);
  }

  @override
  void close() {
    _closed = true;
    unawaited(_updates.close());
  }
}

Future<void> _pumpGameHome(
  WidgetTester tester,
  _PracticeApi games, {
  double textScale = 1,
}) async {
  final api = _Fixture();
  final auth = AuthController(api: api, tokenStore: api);
  addTearDown(auth.dispose);
  await auth.login('guest', 'test password');
  await tester.pumpWidget(
    ChangeNotifierProvider<AuthController>.value(
      value: auth,
      child: MaterialApp(
        theme: NeuroTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: GameHome(
          sudokuApi: games,
          competitionApi: games,
          health: const SizedBox.shrink(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _PracticeApi extends ApiClient {
  bool sudokuDone = false;
  int? bestPuzzleScore = 1280;

  @override
  Future<ScoreHistoryPage> scoreHistory(
    String token,
    ScoreGame? game,
    int page,
  ) async => ScoreHistoryPage(
    entries: const [],
    stats: [
      const GameScoreStats(
        game: ScoreGame.rubik,
        played: 0,
        bestScore: null,
        wins: 0,
      ),
      GameScoreStats(
        game: ScoreGame.puzzle,
        played: bestPuzzleScore == null ? 0 : 1,
        bestScore: bestPuzzleScore,
        wins: 0,
      ),
    ],
    nextPage: null,
  );

  @override
  Future<LeaderboardPage> caroEloLeaderboard(
    String token,
    ScoreScope scope,
    int page, {
    int? asOf,
    String? scopeVersion,
  }) async =>
      const LeaderboardPage(entries: [], me: null, nextPage: null, asOf: 0);

  @override
  Future<SudokuRecommendation> sudokuRecommendation(
    String accessToken,
    CancelToken cancel,
  ) async => const SudokuRecommendation(
    difficulty: SudokuDifficulty.medium,
    sampleCount: 4,
    reason: SudokuRecommendationReason.steady,
  );

  @override
  Future<RewardStatus> rewards(String token) async => (
    localDate: '2026-12-05',
    nextCheckInAt: DateTime.now().add(const Duration(hours: 1)),
    balance: 10,
    streak: 1,
    claimedToday: false,
    checkInPoints: 10,
    hintCost: 5,
    days: const <RewardDay>[],
    nextBonusDay: 3,
  );

  @override
  Future<DailyProgress> dailyProgress(String token) async {
    final now = DateTime.now();
    final today = now.toUtc().add(const Duration(hours: 7));
    return DailyProgress.fromJson({
      'localDate': today.toIso8601String().substring(0, 10),
      'syncedAt': now.toIso8601String(),
      'streak': 0,
      'longestStreak': 0,
      'tasks': [
        {'code': 'sudoku', 'completed': sudokuDone ? 1 : 0, 'target': 1},
        {'code': 'ranked', 'completed': 0, 'target': 1},
      ],
      'badges': [],
    });
  }
}

class _AwardPracticeApi extends _PracticeApi {
  final claims = <String>[];
  static const _catalog = [
    BadgeDefinition(
      id: 'never_tired',
      nameVi: 'Bất Tận Đế Vương',
      group: BadgeGroup.dedication,
      icon: 'hourglass',
      metricKey: 'playtime',
      thresholds: [120, 180, 300],
      unit: 'phút',
      descriptionVi: 'Chơi đủ thời gian để mở huy hiệu.',
      ctaTarget: 'sudoku',
    ),
  ];
  static const _awards = [
    BadgePendingAward(
      eventId: 'award-1',
      badgeId: 'never_tired',
      previousTier: 0,
      tier: 1,
      xp: 20,
    ),
    BadgePendingAward(
      eventId: 'award-2',
      badgeId: 'never_tired',
      previousTier: 1,
      tier: 2,
      xp: 40,
    ),
  ];

  @override
  Future<BadgeSnapshot> badgeSnapshot(String token) async => BadgeSnapshot(
    catalogVersion: 1,
    catalog: _catalog,
    progress: [
      BadgeProgress(
        badgeId: 'never_tired',
        value: 180,
        tier: 2,
        claimedTiers: [
          for (final award in _awards)
            if (claims.contains(award.eventId)) award.tier,
        ],
      ),
    ],
    badgeXp: _claimedXp,
    pending: [
      for (final award in _awards)
        if (!claims.contains(award.eventId)) award,
    ],
    syncedAt: DateTime.utc(2026, 12, 7),
  );

  int get _claimedXp => _awards
      .where((award) => claims.contains(award.eventId))
      .fold(0, (xp, award) => xp + award.xp);

  @override
  Future<int> claimBadge(String token, String eventId) async {
    claims.add(eventId);
    return _claimedXp;
  }
}
