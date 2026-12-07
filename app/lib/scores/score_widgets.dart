import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/neuro_theme.dart';
import 'score_paging.dart';

String scoreNumber(int value) =>
    NumberFormat.decimalPattern('vi').format(value);

class ScorePageScroll extends StatelessWidget {
  const ScorePageScroll({
    required this.onRefresh,
    required this.children,
    super.key,
  });
  final Future<void> Function() onRefresh;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    child: ListView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: children,
            ),
          ),
        ),
      ],
    ),
  );
}

class ScoreFilterField<T> extends StatelessWidget {
  const ScoreFilterField({
    required this.label,
    required this.value,
    required this.options,
    required this.title,
    required this.onChanged,
    super.key,
  });
  final String label;
  final T value;
  final List<T> options;
  final String Function(T) title;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: InputDecoration(
      labelText: label,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isExpanded: true,
        itemHeight: 48,
        items: [
          for (final option in options)
            DropdownMenuItem(
              value: option,
              child: Text(title(option), overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (next) {
          if (next != null) onChanged(next);
        },
      ),
    ),
  );
}

class ScoreAvatar extends StatelessWidget {
  const ScoreAvatar({required this.name, this.url, this.size = 40, super.key});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final fallback = CircleAvatar(
      radius: size / 2,
      backgroundColor: NeuroTheme.primaryContainer,
      foregroundColor: NeuroTheme.onPrimaryContainer,
      child: Text(
        trimmed.isEmpty
            ? '•'
            : String.fromCharCode(trimmed.runes.first).toUpperCase(),
        style: size > 48 ? Theme.of(context).textTheme.headlineMedium : null,
      ),
    );
    final uri = Uri.tryParse(url ?? '');
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return fallback;
    }
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: Image.network(
          uri.toString(),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

class ScoreListStatus<T, P> extends StatelessWidget {
  const ScoreListStatus({required this.pager, required this.empty, super.key});
  final ScorePaging<T, P> pager;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (pager.loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: CircularProgressIndicator(semanticsLabel: 'Đang tải điểm'),
        ),
      );
    }
    if (pager.error case final message?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(liveRegion: true, child: Text(message)),
          TextButton(onPressed: pager.retry, child: const Text('Thử lại')),
        ],
      );
    }
    if (pager.rows.isEmpty) return Text(empty);
    if (pager.nextPage != null) {
      return OutlinedButton(
        onPressed: pager.loadMore,
        child: const Text('Tải thêm'),
      );
    }
    return const SizedBox.shrink();
  }
}
