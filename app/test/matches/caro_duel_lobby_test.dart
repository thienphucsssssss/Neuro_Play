import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/auth/auth_controller.dart';
import 'package:game_tri_tue/auth/auth_models.dart';
import 'package:game_tri_tue/core/neuro_theme.dart';
import 'package:game_tri_tue/games/caro/caro_board.dart';
import 'package:game_tri_tue/games/caro/caro_grid.dart';
import 'package:game_tri_tue/games/caro/duel/caro_duel_api.dart';
import 'package:game_tri_tue/games/caro/duel/caro_duel_lobby.dart';
import 'package:game_tri_tue/matches/match_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('invites, plays and renders Caro ELO on a narrow screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 660));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = _Fixture();
    final auth = AuthController(api: fixture, tokenStore: fixture);
    await auth.login('host', 'test');
    var leaderboardOpens = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthController>.value(
        value: auth,
        child: MaterialApp(
          theme: NeuroTheme.light(),
          home: CaroDuelLobby(
            api: fixture,
            onOpenLeaderboard: () => leaderboardOpens++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bảng ELO Caro'));
    expect(leaderboardOpens, 1);
    await tester.enterText(
      find.byKey(const ValueKey('caro-duel-username')),
      'guest',
    );
    final invite = find.text('Gửi lời mời');
    await tester.ensureVisible(invite);
    await tester.tap(invite);
    await tester.pumpAndSettle();
    expect(fixture.invited, 'guest');
    expect(find.text('Hủy lời mời'), findsOneWidget);

    fixture.publish(_snapshot(MatchStatus.waiting, revision: 2));
    await tester.pumpAndSettle();
    expect(fixture.calls, contains('join'));
    final ready = find.widgetWithText(FilledButton, 'Sẵn sàng');
    await tester.tap(ready);
    await tester.pumpAndSettle();
    expect(find.text('Đến lượt bạn'), findsOneWidget);

    final grid = tester.widget<CaroGrid>(find.byType(CaroGrid));
    grid.onTap!(CaroBoard.center);
    await tester.pumpAndSettle();
    final play = find.text('Đánh vào ô đã chọn');
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(fixture.cell, CaroBoard.center);
    expect(fixture.turnNumber, 1);
    expect(fixture.mark, 1);
    final result = find.text('Thắng trận');
    await tester.ensureVisible(result);
    expect(result, findsOneWidget);
    expect(find.text('ELO 1016'), findsOneWidget);
    expect(find.text('ELO trước trận: 1000'), findsOneWidget);

    fixture.publish(_snapshot(MatchStatus.playing, revision: 3));
    await tester.pumpAndSettle();
    expect(result, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    auth.dispose();
  });

  test('parses a real Caro board independently of the Sudoku board format', () {
    final board = List.filled(225, '0')..[112] = '1';
    final snapshot = CaroDuel.fromJson({
      'game': 'caro',
      'id': 'fixture',
      'status': 'playing',
      'role': 'guest',
      'me': {'username': 'guest', 'displayName': 'Khách', 'ready': true},
      'opponent': {'username': 'host', 'displayName': 'Chủ', 'ready': true},
      'revision': 5,
      'serverNow': 20,
      'moveNo': 1,
      'turn': 'guest',
      'board': board.join(),
      'lastCell': 112,
    });
    expect(snapshot.board!.cells[112], CaroMark.x);
    expect(snapshot.lastCell, 112);
    expect(snapshot.myTurn, isTrue);
  });
}

CaroDuel _snapshot(
  MatchStatus status, {
  required int revision,
  bool won = false,
}) => CaroDuel(
  id: 'caro-demo',
  status: status,
  role: CaroDuelRole.host,
  me: (username: 'host', displayName: 'Chủ', ready: revision >= 3),
  opponent: (username: 'guest', displayName: 'Khách', ready: revision >= 3),
  revision: revision,
  serverNow: DateTime.now().millisecondsSinceEpoch,
  moveNo: won ? 1 : 0,
  turn: status == MatchStatus.playing ? CaroDuelRole.host : null,
  board: status == MatchStatus.playing || won ? CaroBoard.empty() : null,
  rating: won
      ? MatchRating.fromJson({
          'outcome': 'win',
          'eloBefore': 1000,
          'eloAfter': 1016,
        })
      : null,
);

class _Fixture
    implements CaroDuelApi, CaroDuelSocket, AuthApi, RefreshTokenStore {
  final _updates = StreamController<CaroDuel>.broadcast();
  final calls = <String>[];
  CaroDuel? _current;
  String? invited;
  String? _stored;
  int? cell;
  int? turnNumber;
  int? mark;

  void publish(CaroDuel match) {
    _current = match;
    _updates.add(match);
  }

  @override
  Future<List<CaroDuel>> matches(String token) async => [
    ?_current,
  ];

  @override
  Future<CaroDuel> invite(
    String token,
    String username,
    String requestId,
  ) async {
    invited = username;
    return _current = _snapshot(MatchStatus.invited, revision: 1);
  }

  @override
  Future<CaroDuel> decide(
    String token,
    String id,
    MatchDecision decision,
  ) async => _current!;

  @override
  Future<CaroDuelSocket> open(String token) async => this;

  @override
  bool get connected => !_updates.isClosed;

  @override
  Stream<CaroDuel> get updates => _updates.stream;

  @override
  Future<CaroDuel> request(String event, Map<String, Object> payload) async {
    calls.add(event);
    if (event == 'ready') {
      _current = _snapshot(MatchStatus.playing, revision: 3);
    }
    if (event == 'move') {
      cell = payload['cellIndex'] as int;
      turnNumber = payload['moveNo'] as int;
      mark = payload['value'] as int;
      _current = _snapshot(MatchStatus.ended, revision: 4, won: true);
    }
    return _current!;
  }

  @override
  void close() => unawaited(_updates.close());

  @override
  Future<AuthTokens> login(String identifier, String password) async =>
      const AuthTokens(accessToken: 'access', refreshToken: 'refresh');

  @override
  Future<AuthUser> me(String accessToken) async => const AuthUser(
    id: '1',
    username: 'host',
    email: 'host@example.test',
    displayName: 'Chủ',
    avatarUrl: null,
  );

  @override
  Future<void> register(Registration registration) async {}

  @override
  Future<void> logout(String refreshToken) async {}

  @override
  Future<AuthTokens> refresh(String refreshToken) => login('', '');

  @override
  Future<void> clear() async => _stored = null;

  @override
  Future<String?> read() async => _stored;

  @override
  Future<void> write(String token) async => _stored = token;
}
