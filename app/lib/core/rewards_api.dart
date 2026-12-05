import 'dart:async';

import 'package:flutter/foundation.dart';

import '../auth/auth_controller.dart';
import '../sudoku/sudoku_api.dart';

typedef RewardDay = ({String date, bool claimed, int bonusPoints});
typedef RewardClaim = ({RewardStatus status, int awarded, int bonusPoints});

typedef RewardStatus = ({
  String localDate,
  DateTime nextCheckInAt,
  int balance,
  int streak,
  bool claimedToday,
  int checkInPoints,
  int hintCost,
  List<RewardDay> days,
  int nextBonusDay,
});

RewardStatus decodeRewardStatus(Map<String, dynamic> json) {
  try {
    return (
      localDate: json['localDate'] as String,
      nextCheckInAt: DateTime.parse(json['nextCheckInAt'] as String),
      balance: json['balance'] as int,
      streak: json['streak'] as int,
      claimedToday: json['claimedToday'] as bool,
      checkInPoints: json['checkInPoints'] as int,
      hintCost: json['hintCost'] as int,
      nextBonusDay: json['nextBonusDay'] as int,
      days: List<RewardDay>.unmodifiable([
        for (final day in json['days'] as List)
          (
            date: day['date'] as String,
            claimed: day['claimed'] as bool,
            bonusPoints: day['bonusPoints'] as int,
          ),
      ]),
    );
  } on TypeError {
    throw const FormatException('Invalid rewards response');
  }
}

final class InsufficientRewardPoints implements Exception {
  const InsufficientRewardPoints(this.balance);
  final int balance;
}

abstract interface class RewardsApi {
  Future<RewardStatus> rewards(String token);
  Future<RewardClaim> checkIn(String token, String localDate);
}

final class RewardsController extends ChangeNotifier {
  RewardsController(this.api, this.authorize);

  final RewardsApi api;
  final SudokuAuthorize authorize;
  RewardStatus? status;
  int? balance;
  String? error;
  bool busy = false;
  bool _disposed = false;
  Timer? _midnight;
  DateTime? _caughtUpFor;
  bool _refreshPending = false;

  void _apply(RewardStatus next) {
    status = next;
    balance = next.balance;
    _midnight?.cancel();
    final delay = next.nextCheckInAt.difference(DateTime.now());
    if (delay > Duration.zero) {
      _midnight = Timer(delay + const Duration(milliseconds: 250), refresh);
    } else if (_caughtUpFor != next.nextCheckInAt) {
      _caughtUpFor = next.nextCheckInAt;
      _refreshPending = true;
    }
  }

  Future<void> refresh() async {
    if (busy) {
      _refreshPending = true;
      return;
    }
    await _run(() async {
      final next = await authorize(api.rewards);
      if (!_disposed) _apply(next);
    });
  }

  Future<RewardClaim?> claim() async {
    final current = status;
    if (current == null || current.claimedToday) return null;
    RewardClaim? result;
    await _run(() async {
      final claim = await authorize(
        (token) => api.checkIn(token, current.localDate),
      );
      if (!_disposed) {
        _apply(claim.status);
        result = claim;
      }
    });
    return result;
  }

  void updateBalance(int value) {
    if (_disposed) return;
    balance = value;
    notifyListeners();
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await operation();
    } on Exception catch (failure) {
      if (!_disposed) error = authErrorMessage(failure);
    } finally {
      if (!_disposed) {
        busy = false;
        notifyListeners();
        if (_refreshPending) {
          _refreshPending = false;
          unawaited(refresh());
        }
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _midnight?.cancel();
    super.dispose();
  }
}
