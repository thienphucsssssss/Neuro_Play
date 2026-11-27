import 'package:flutter/foundation.dart';

import '../auth/auth_controller.dart';

final class ScorePaging<Row, Page> extends ChangeNotifier {
  ScorePaging({
    required this.fetch,
    required this.items,
    required this.next,
    required this.id,
  });

  final Future<Page> Function(int) fetch;
  final List<Row> Function(Page) items;
  final int? Function(Page) next;
  final String Function(Row) id;

  List<Row> rows = const [];
  Page? latest;
  bool loading = false;
  String? error;
  int? nextPage;
  int _failedPage = 1;
  int _revision = 0;
  bool _disposed = false;

  Future<void> refresh({bool clear = false}) {
    _revision++;
    if (clear) {
      rows = const [];
      latest = null;
      nextPage = null;
    }
    return _load(1);
  }

  Future<void> loadMore() async {
    final page = nextPage;
    if (page != null && !loading) await _load(page);
  }

  Future<void> retry() async {
    if (!loading) await _load(_failedPage);
  }

  Future<void> _load(int page) async {
    final revision = _revision;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await fetch(page);
      if (_disposed || revision != _revision) return;
      final byId = <String, Row>{
        if (page > 1)
          for (final row in rows) id(row): row,
        for (final row in items(result)) id(row): row,
      };
      rows = List.unmodifiable(byId.values);
      latest = result;
      nextPage = next(result);
    } on Exception catch (failure) {
      if (_disposed || revision != _revision) return;
      _failedPage = page;
      error = authErrorMessage(failure);
    } finally {
      if (!_disposed && revision == _revision) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
