import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_tri_tue/badges/badge_controller.dart';
import 'package:game_tri_tue/badges/badge_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('Back keeps XP pending until the account opens again', () async {
    final api = _BadgeFixture();
    final first = _controller(api, 'first');
    await first.refresh();
    expect(first.nextAward?.eventId, 'event-1');
    await first.defer('event-1');
    expect(first.nextAward, isNull);
    expect(first.badgeXp, 0);
    await first.refresh();
    expect(api.claims, 0);
    first.dispose();

    final reopened = _controller(api, 'first');
    await reopened.refresh();
    expect(api.claims, 1);
    expect(reopened.badgeXp, 140);
    expect(reopened.nextAward, isNull);
    await reopened.refresh();
    expect(api.claims, 1);
    reopened.dispose();
  });

  test('offline cache and deferred claims stay within their account', () async {
    final api = _BadgeFixture();
    final first = _controller(api, 'first');
    await first.refresh();
    api.offline = true;
    await first.defer('event-1');
    first.dispose();

    final other = _controller(api, 'other');
    await other.refresh();
    expect(other.snapshot, isNull);
    expect(other.nextAward, isNull);
    other.dispose();

    final reopened = _controller(api, 'first');
    await reopened.refresh();
    expect(reopened.snapshot, isNotNull);
    expect(reopened.isOffline, isTrue);
    expect(api.claims, 0);
    api.offline = false;
    await reopened.refresh();
    expect(reopened.badgeXp, 140);
    expect(reopened.isOffline, isFalse);
    reopened.dispose();
  });
}

BadgeController _controller(_BadgeFixture api, String id) => BadgeController(
  userId: id,
  api: api,
  authorize: <T>(Future<T> Function(String) send) => send(id),
);

class _BadgeFixture implements BadgeApi {
  bool offline = false;
  bool deferred = false;
  int claims = 0;

  @override
  Future<BadgeSnapshot> badgeSnapshot(String token) async {
    if (offline) throw const FormatException('offline');
    return BadgeSnapshot.fromJson({
      'catalogVersion': 1,
      'catalog': [],
      'progress': [],
      'badgeXp': claims > 0 ? 140 : 0,
      'pending': [
        if (claims == 0)
          {
            'eventId': 'event-1',
            'badgeId': 'rubik_record',
            'previousTier': 0,
            'tier': 3,
            'xp': 140,
            'frameId': 'rubik_record',
            'state': deferred ? 'deferred' : 'pending',
          },
      ],
      'backfillNotice': null,
      'syncedAt': '2026-12-07T10:00:00Z',
      'equippedFrameId': null,
    });
  }

  @override
  Future<int> claimBadge(String token, String eventId) async {
    if (offline) throw const FormatException('offline');
    claims++;
    return 140;
  }

  @override
  Future<void> updateBadgePresentation(
    String token,
    String eventId,
    String action,
  ) async {
    if (offline) throw const FormatException('offline');
    deferred = true;
  }

  @override
  Future<void> equipBadgeFrame(String token, String? badgeId) async {}
}
