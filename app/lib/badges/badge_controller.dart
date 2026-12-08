import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'badge_models.dart';

abstract interface class BadgeApi {
  Future<BadgeSnapshot> badgeSnapshot(String token);
  Future<int> claimBadge(String token, String eventId);
  Future<void> updateBadgePresentation(
    String token,
    String eventId,
    String action,
  );
  Future<List<BadgeShowcaseEntry>> saveBadgeShowcase(
    String token,
    List<String> badgeIds,
  );
}

typedef BadgeAuthorize = Future<T> Function<T>(
  Future<T> Function(String) request,
);

String _cacheKey(String userId) => 'neuro_play_badges_v1_$userId';

Future<BadgeSnapshot?> readBadgeCache(String userId) async {
  try {
    final raw = await const FlutterSecureStorage().read(key: _cacheKey(userId));
    if (raw == null) return null;
    if (jsonDecode(raw) case {'snapshot': final Map<String, dynamic> cached}) {
      return BadgeSnapshot.fromJson(cached);
    }
  } catch (_) {
    // A damaged or missing cache cannot be used without a live session.
  }
  return null;
}

class BadgeController extends ChangeNotifier {
  BadgeController({
    required this.userId,
    required this._api,
    required this._authorize,
    this._storage = const FlutterSecureStorage(),
  });

  final String userId;
  final BadgeApi _api;
  final BadgeAuthorize _authorize;
  final FlutterSecureStorage _storage;
  final _deferredHere = <String>{};
  final _recover = <String>{};
  final _completedHere = <String>{};
  final _claiming = <String>{};
  final _shownBackfills = <String>{};
  Future<void> _storageWrites = Future<void>.value();
  Future<void>? _startup;
  Future<void>? _refreshing;
  bool _firstOnlineRead = true;
  bool _disposed = false;
  int _confirmedXp = 0;
  bool _savingShowcase = false;

  BadgeSnapshot? snapshot;
  bool isLoading = false;
  bool isOffline = false;

  String get _key => _cacheKey(userId);

  int get badgeXp => math.max(_confirmedXp, snapshot?.badgeXp ?? 0);

  BadgePendingAward? get nextAward {
    if (isOffline || _firstOnlineRead) return null;
    for (final award in snapshot?.pending ?? const <BadgePendingAward>[]) {
      if (award.state == 'pending' &&
          !_deferredHere.contains(award.eventId) &&
          !_recover.contains(award.eventId) &&
          !_completedHere.contains(award.eventId)) {
        return award;
      }
    }
    return null;
  }

  Future<void> _restore() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || _disposed) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['snapshot'] case final Map<String, dynamic> cached) {
        snapshot = BadgeSnapshot.fromJson(cached);
      }
      _recover.addAll(
        (data['deferred'] as List? ?? const []).whereType<String>(),
      );
      isOffline = snapshot != null;
      notifyListeners();
    } catch (_) {
      // A local read failure still allows the account to synchronize online.
    }
  }

  Future<void> _persist() {
    final encoded = jsonEncode({
      'snapshot': snapshot?.toJson(),
      'deferred': {..._recover, ..._deferredHere}.toList(),
    });
    return _storageWrites = _storageWrites.then((_) async {
      try {
        await _storage.write(key: _key, value: encoded);
      } on Exception {
        // Online requests and the server receipt remain available.
      }
    });
  }

  Future<void> refresh() {
    if (_disposed) return Future<void>.value();
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh() async {
    isLoading = true;
    notifyListeners();
    try {
      await (_startup ??= _restore());
      if (_disposed) return;
      var next = await _authorize(_api.badgeSnapshot);
      if (_disposed) return;
      if (_firstOnlineRead) {
        _recover.addAll(
          next.pending
              .where((entry) => entry.state == 'deferred')
              .map((entry) => entry.eventId),
        );
        _firstOnlineRead = false;
      }
      final pendingIds = next.pending.map((entry) => entry.eventId).toSet();
      _recover.removeWhere((id) => !pendingIds.contains(id));
      _deferredHere.removeWhere((id) => !pendingIds.contains(id));
      if (_recover.isNotEmpty) {
        for (final id in _recover.toList()) {
          try {
            final xp = await _authorize((token) => _api.claimBadge(token, id));
            if (_disposed) return;
            _confirmedXp = math.max(_confirmedXp, xp);
            _recover.remove(id);
            _completedHere.add(id);
          } on Exception {
            // Retain the claim for the next successful synchronization.
          }
        }
        next = await _authorize(_api.badgeSnapshot);
      }
      if (_disposed) return;
      snapshot = next;
      isOffline = false;
      await _persist();
    } catch (_) {
      if (!_disposed) isOffline = true;
    } finally {
      if (!_disposed) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> claim(String id) async {
    if (_disposed || !_claiming.add(id)) return false;
    try {
      _recover.add(id);
      await _persist();
      if (_disposed) return false;
      final xp = await _authorize((token) => _api.claimBadge(token, id));
      if (_disposed) return false;
      _confirmedXp = math.max(_confirmedXp, xp);
      _completedHere.add(id);
      _recover.remove(id);
      _deferredHere.remove(id);
      await refresh();
      return true;
    } on Exception {
      return false;
    } finally {
      _claiming.remove(id);
    }
  }

  Future<void> defer(String id) async {
    if (_disposed || !_deferredHere.add(id)) return;
    _recover.remove(id);
    await _persist();
    if (_disposed) return;
    try {
      await _authorize(
        (token) => _api.updateBadgePresentation(token, id, 'deferClaim'),
      );
    } on Exception {
      // The request can be claimed after the next launch with the same server ID.
    }
  }

  BadgeBackfillNotice? takeBackfillNotice() {
    final notice = snapshot?.backfillNotice;
    if (isOffline || notice == null || !_shownBackfills.add(notice.eventId)) {
      return null;
    }
    return notice;
  }

  Future<void> acknowledgeBackfill(String id) async {
    try {
      await _authorize(
        (token) => _api.updateBadgePresentation(token, id, 'ackBackfill'),
      );
    } on Exception {
      // Keep the pending notification on the server for the next launch.
    }
  }

  Future<bool> saveShowcase(List<String> badgeIds) async {
    if (_disposed || _savingShowcase || snapshot == null) return false;
    _savingShowcase = true;
    try {
      final entries = await _authorize(
        (token) => _api.saveBadgeShowcase(token, badgeIds),
      );
      // A refresh in flight can still contain the previous selection.
      await _refreshing;
      if (_disposed) return false;
      snapshot = snapshot!.withShowcase(entries);
      notifyListeners();
      await _persist();
      return true;
    } on Exception {
      return false;
    } finally {
      _savingShowcase = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
