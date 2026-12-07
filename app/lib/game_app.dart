import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'auth/auth_controller.dart';
import 'auth/auth_screens.dart';
import 'badges/badge_collection_screen.dart';
import 'badges/badge_controller.dart';
import 'badges/badge_detail_screen.dart';
import 'badges/badge_models.dart';
import 'core/neuro_theme.dart';
import 'game_home.dart';
import 'sudoku/sudoku_api.dart';
import 'scores/competition_api.dart';

class GameApp extends StatelessWidget {
  const GameApp({
    required this.checkApi,
    required this.sudokuApi,
    required this.competitionApi,
    super.key,
  });

  final Future<void> Function() checkApi;
  final SudokuApi sudokuApi;
  final CompetitionApi competitionApi;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Neuro Play',
    locale: const Locale('vi'),
    supportedLocales: const [Locale('vi')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: NeuroTheme.light(),
    debugShowCheckedModeBanner: false,
    home: _AuthGate(
      checkApi: checkApi,
      sudokuApi: sudokuApi,
      competitionApi: competitionApi,
    ),
  );
}

class _AuthGate extends StatelessWidget {
  const _AuthGate({
    required this.checkApi,
    required this.sudokuApi,
    required this.competitionApi,
  });

  final Future<void> Function() checkApi;
  final SudokuApi sudokuApi;
  final CompetitionApi competitionApi;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    return switch (auth.phase) {
      AuthPhase.signedOut => const SignInScreen(),
      AuthPhase.signedIn => _SignedInNavigator(
        key: ValueKey(auth.user!.id),
        checkApi: checkApi,
        sudokuApi: sudokuApi,
        competitionApi: competitionApi,
      ),
      AuthPhase.loading || AuthPhase.retry => Scaffold(
        appBar: AppBar(title: const Text('Neuro Play')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: auth.phase == AuthPhase.loading
                ? const CircularProgressIndicator(
                    semanticsLabel: 'Đang khôi phục phiên',
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(auth.message ?? 'Không thể khôi phục phiên.'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: auth.restore,
                        child: const Text('Thử lại'),
                      ),
                      if (auth.cachedSessionUserId case final cachedUser?)
                        _CachedBadgeAccess(
                          key: ValueKey(cachedUser),
                          userId: cachedUser,
                          auth: auth,
                        ),
                    ],
                  ),
          ),
        ),
      ),
    };
  }
}

class _CachedBadgeAccess extends StatefulWidget {
  const _CachedBadgeAccess({
    required this.userId,
    required this.auth,
    super.key,
  });

  final String userId;
  final AuthController auth;

  @override
  State<_CachedBadgeAccess> createState() => _CachedBadgeAccessState();
}

class _CachedBadgeAccessState extends State<_CachedBadgeAccess> {
  late final _cached = readBadgeCache(widget.userId);

  @override
  Widget build(BuildContext context) => FutureBuilder<BadgeSnapshot?>(
    future: _cached,
    builder: (context, result) {
      final snapshot = result.data;
      if (snapshot == null) return const SizedBox.shrink();
      final auth = widget.auth;
      return TextButton(
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (routeContext) => BadgeCollectionScreen(
              snapshot: snapshot,
              isOffline: true,
              onRefresh: () async {
                await auth.restore();
                if (routeContext.mounted && auth.phase != AuthPhase.retry) {
                  Navigator.of(routeContext).pop();
                }
              },
              onBadgeTap: (badge) => Navigator.of(routeContext).push<void>(
                MaterialPageRoute(
                  builder: (_) => BadgeDetailScreen(
                    badge: badge,
                    progress: snapshot.progressFor(badge.id),
                    readOnly: true,
                    onPlay: () {},
                    onShare: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
        child: const Text('Xem huy hiệu ngoại tuyến'),
      );
    },
  );
}

class _SignedInNavigator extends StatefulWidget {
  const _SignedInNavigator({
    required this.checkApi,
    required this.sudokuApi,
    required this.competitionApi,
    super.key,
  });

  final Future<void> Function() checkApi;
  final SudokuApi sudokuApi;
  final CompetitionApi competitionApi;

  @override
  State<_SignedInNavigator> createState() => _SignedInNavigatorState();
}

class _SignedInNavigatorState extends State<_SignedInNavigator> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => NavigatorPopHandler<Object?>(
    onPopWithResult: (result) {
      final navigator = _navigator.currentState;
      if (navigator != null) unawaited(navigator.maybePop(result));
    },
    child: Navigator(
      key: _navigator,
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => GameHome(
          sudokuApi: widget.sudokuApi,
          competitionApi: widget.competitionApi,
          health: HealthStatus(checkApi: widget.checkApi),
        ),
      ),
    ),
  );
}

class HealthStatus extends StatefulWidget {
  const HealthStatus({required this.checkApi, super.key});

  final Future<void> Function() checkApi;

  @override
  State<HealthStatus> createState() => _HealthStatusState();
}

class _HealthStatusState extends State<HealthStatus> {
  late Future<void> _status;

  @override
  void initState() {
    super.initState();
    _status = widget.checkApi();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _status,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Align(
          alignment: Alignment.centerLeft,
          child: CircularProgressIndicator(
            semanticsLabel: 'Đang kết nối máy chủ',
          ),
        );
      }
      if (snapshot.hasError) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Không kết nối được máy chủ'),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => setState(() {
                _status = widget.checkApi();
              }),
              child: const Text('Thử lại'),
            ),
          ],
        );
      }
      return const Text('Đã kết nối máy chủ');
    },
  );
}
