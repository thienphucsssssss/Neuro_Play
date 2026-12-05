import 'dart:async';

import 'package:flutter/foundation.dart';

abstract interface class DailyProgressApi {
  Future<DailyProgress> dailyProgress(String token);
}

typedef DailyTask = ({String code, int completed, int target});
typedef PracticeBadge = ({
  String code,
  int progress,
  int target,
  String? earnedOn,
});

final class DailyProgress {
  factory DailyProgress.fromJson(Map<String, dynamic> data) {
    try {
      return DailyProgress._(data);
    } on TypeError {
      throw const FormatException('Invalid practice progress');
    }
  }

  DailyProgress._(Map<String, dynamic> data)
    : localDate = data['localDate'] as String,
      syncedAt = DateTime.parse(data['syncedAt'] as String),
      streak = data['streak'] as int,
      longestStreak = data['longestStreak'] as int,
      tasks = List.unmodifiable(
        (data['tasks'] as List).cast<Map<String, dynamic>>().map(
          (task) => (
            code: task['code'] as String,
            completed: task['completed'] as int,
            target: task['target'] as int,
          ),
        ),
      ),
      badges = List.unmodifiable(
        (data['badges'] as List).cast<Map<String, dynamic>>().map(
          (badge) => (
            code: badge['code'] as String,
            progress: badge['progress'] as int,
            target: badge['target'] as int,
            earnedOn: badge['earnedOn'] as String?,
          ),
        ),
      );

  final String localDate;
  final DateTime syncedAt;
  final int streak;
  final int longestStreak;
  final List<DailyTask> tasks;
  final List<PracticeBadge> badges;

  DateTime get nextDay =>
      DateTime.parse('${localDate}T00:00:00+07:00')
          .add(const Duration(days: 1));
}

final class DailyProgressController extends ChangeNotifier {
  DailyProgressController(this._load);

  final Future<DailyProgress> Function() _load;
  DailyProgress? progress;
  bool failed = false;
  bool loading = false;
  bool _disposed = false;
  Timer? _rollover;
  int _request = 0;

  Future<void> refresh() async {
    if (_disposed) return;
    final request = ++_request;
    loading = true;
    notifyListeners();
    try {
      final data = await _load();
      if (_disposed || request != _request) return;
      progress = data;
      failed = false;
      _rollover?.cancel();
      _rollover = Timer(data.nextDay.difference(data.syncedAt), refresh);
    } on Exception {
      if (_disposed || request != _request) return;
      failed = true;
    } finally {
      if (!_disposed && request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _rollover?.cancel();
    super.dispose();
  }
}
