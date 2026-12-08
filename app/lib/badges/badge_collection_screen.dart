import 'package:material_ui/material_ui.dart';

import 'badge_icon.dart';
import 'badge_models.dart';
import 'badge_theme.dart';
import 'badge_widgets.dart';

class BadgeCollectionScreen extends StatefulWidget {
  const BadgeCollectionScreen({
    this.snapshot,
    this.isLoading = false,
    this.isOffline = false,
    required this.onRefresh,
    required this.onBadgeTap,
    super.key,
  });

  final BadgeSnapshot? snapshot;
  final bool isLoading;
  final bool isOffline;
  final Future<void> Function() onRefresh;
  final ValueChanged<BadgeDefinition> onBadgeTap;

  @override
  State<BadgeCollectionScreen> createState() => _BadgeCollectionScreenState();
}

class _BadgeCollectionScreenState extends State<BadgeCollectionScreen> {
  final _search = TextEditingController();
  BadgeGroup? _group;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Widget> _badgeGroups(BadgeSnapshot data, int columns, double iconSize) {
    final sections = <Widget>[];
    for (final group in BadgeGroup.values) {
      if (_group != null && _group != group) continue;
      final groupBadges = data.enabledCatalog
          .where((badge) => badge.group == group)
          .toList();
      final matches = groupBadges.indexed
          .where((entry) => badgeSearchText(entry.$2.nameVi).contains(_query))
          .toList();
      if (matches.isEmpty) continue;

      matches.sort((a, b) {
        final progressA = data.progressFor(a.$2.id);
        final progressB = data.progressFor(b.$2.id);
        final tierOrder = progressB.tier.compareTo(progressA.tier);
        if (tierOrder != 0) return tierOrder;
        if (progressA.tier == 0) {
          final fractionOrder = progressB
              .fractionToNext(b.$2)
              .compareTo(progressA.fractionToNext(a.$2));
          if (fractionOrder != 0) return fractionOrder;
        }
        return a.$1.compareTo(b.$1);
      });

      sections.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              NeuroBadgeTheme.gutter,
              12,
              NeuroBadgeTheme.gutter,
              10,
            ),
            child: Semantics(
              header: true,
              child: Text(
                '${group.label} · ${data.tiersFor(groupBadges)}/${groupBadges.length * 3}',
                style: const TextStyle(
                  color: NeuroBadgeTheme.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
      sections.add(
        _BadgeGrid(
          columns: columns,
          iconSize: iconSize,
          itemCount: matches.length,
          itemBuilder: (context, index) {
            final badge = matches[index].$2;
            return _BadgeTile(
              key: ValueKey(badge.id),
              size: iconSize,
              badge: badge,
              progress: data.progressFor(badge.id),
              onTap: () {
                FocusScope.of(context).unfocus();
                widget.onBadgeTap(badge);
              },
            );
          },
        ),
      );
    }
    return sections;
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.snapshot;
    final total = data?.totalTiers ?? 0;
    final earned = data?.earnedTiers ?? 0;
    return Scaffold(
      backgroundColor: NeuroBadgeTheme.background,
      appBar: AppBar(
        backgroundColor: NeuroBadgeTheme.background,
        foregroundColor: NeuroBadgeTheme.ink,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        leading: const BackButton(),
        title: Row(
          children: [
            const Expanded(
              child: Text(
                'Huy hiệu',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              ),
            ),
            if (data != null)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(right: NeuroBadgeTheme.gutter),
                  child: Text(
                    '$earned / $total cấp',
                    style: const TextStyle(
                      color: NeuroBadgeTheme.primary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: NeuroBadgeTheme.maxContentWidth,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
                final columns = scale >= 1.3 || constraints.maxWidth < 330
                    ? 2
                    : 3;
                final iconSize = constraints.maxWidth <= 360 ? 72.0 : 84.0;
                final sections = data == null
                    ? const <Widget>[]
                    : _badgeGroups(data, columns, iconSize);
                return RefreshIndicator(
                  onRefresh: widget.onRefresh,
                  color: NeuroBadgeTheme.primary,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            NeuroBadgeTheme.gutter,
                            4,
                            NeuroBadgeTheme.gutter,
                            8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.isOffline && data != null) ...[
                                const BadgeSyncBanner(),
                                const SizedBox(height: 12),
                              ],
                              ExcludeSemantics(
                                child: BadgeProgressBar(
                                  value: total == 0 ? 0 : earned / total,
                                ),
                              ),
                              const SizedBox(height: 10),
                              _GroupFilters(
                                selected: _group,
                                onChanged: (group) =>
                                    setState(() => _group = group),
                              ),
                              const SizedBox(height: 8),
                              _searchBox(),
                            ],
                          ),
                        ),
                      ),
                      if (data == null && widget.isLoading) ...[
                        SliverToBoxAdapter(
                          child: Semantics(
                            label: 'Đang tải huy hiệu',
                            liveRegion: true,
                            child: SizedBox(height: 8),
                          ),
                        ),
                        _BadgeGrid(
                          columns: columns,
                          iconSize: iconSize,
                          itemCount: 12,
                          itemBuilder: (context, index) =>
                              _BadgeTile(size: iconSize),
                        ),
                      ] else if (data == null)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: BadgeLoadError(onRetry: widget.onRefresh),
                          ),
                        )
                      else if (sections.isEmpty)
                        const SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Padding(
                              padding: EdgeInsets.all(NeuroBadgeTheme.gutter),
                              child: Text(
                                'Chưa có huy hiệu',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: NeuroBadgeTheme.muted,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        ...sections,
                      const SliverToBoxAdapter(child: SizedBox(height: 24)),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _searchBox() => TextField(
    controller: _search,
    textInputAction: TextInputAction.search,
    onChanged: (query) => setState(() => _query = badgeSearchText(query)),
    style: const TextStyle(color: NeuroBadgeTheme.ink),
    decoration: InputDecoration(
      labelText: 'Tìm huy hiệu',
      labelStyle: const TextStyle(color: NeuroBadgeTheme.secondaryInk),
      filled: true,
      fillColor: NeuroBadgeTheme.card,
      isDense: true,
      prefixIcon: const Icon(Icons.search, color: NeuroBadgeTheme.primary),
      prefixIconConstraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      suffixIcon: _search.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Xóa tìm kiếm',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () {
                _search.clear();
                setState(() => _query = '');
              },
              icon: const Icon(Icons.close, color: NeuroBadgeTheme.primary),
            ),
      border: _searchBorder,
      enabledBorder: _searchBorder,
      focusedBorder: _searchBorder.copyWith(
        borderSide: const BorderSide(color: NeuroBadgeTheme.primary, width: 2),
      ),
    ),
  );
}

const _searchBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(12)),
  borderSide: BorderSide(color: NeuroBadgeTheme.rule),
);

class _GroupFilters extends StatefulWidget {
  const _GroupFilters({required this.selected, required this.onChanged});

  final BadgeGroup? selected;
  final ValueChanged<BadgeGroup?> onChanged;

  @override
  State<_GroupFilters> createState() => _GroupFiltersState();
}

class _GroupFiltersState extends State<_GroupFilters> {
  final _scroll = ScrollController();
  bool _canScrollRight = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateFade);
  }

  void _updateFade() {
    if (!mounted ||
        !_scroll.hasClients ||
        !_scroll.position.hasContentDimensions) {
      return;
    }
    final canScroll = _scroll.position.extentAfter > 1;
    if (_canScrollRight != canScroll) {
      setState(() => _canScrollRight = canScroll);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.centerRight,
    children: [
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (_) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _updateFade());
          return false;
        },
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final group in <BadgeGroup?>[
                null,
                ...BadgeGroup.values,
              ]) ...[
                if (group != null) const SizedBox(width: 8),
                _FilterChip(
                  label: group?.label ?? 'Tất cả',
                  selected: widget.selected == group,
                  onTap: () => widget.onChanged(group),
                ),
              ],
            ],
          ),
        ),
      ),
      if (_canScrollRight)
        const Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: 22,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.transparent, NeuroBadgeTheme.background],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            child: Ink(
              decoration: BoxDecoration(
                color: selected
                    ? NeuroBadgeTheme.selected
                    : NeuroBadgeTheme.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected
                      ? NeuroBadgeTheme.primary
                      : NeuroBadgeTheme.rule,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 24),
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected
                          ? NeuroBadgeTheme.primary
                          : NeuroBadgeTheme.secondaryInk,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _BadgeGrid extends StatelessWidget {
  const _BadgeGrid({
    required this.columns,
    required this.iconSize,
    required this.itemCount,
    required this.itemBuilder,
  });

  final int columns;
  final double iconSize;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(
        NeuroBadgeTheme.gutter,
        0,
        NeuroBadgeTheme.gutter,
        6,
      ),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          const columnGap = 8.0;
          final tileWidth =
              (constraints.crossAxisExtent - columnGap * (columns - 1)) /
              columns;
          final tierSize = scaler.scale(12);
          final tierLineHeight = (tierSize * 1.2).ceilToDouble();
          // Leave room for the status to wrap only if the text and pips are tight.
          final tierHeight = tileWidth < tierSize * 3.8 + 34
              ? tierLineHeight * 2 + 2
              : tierLineHeight;
          return SliverGrid.builder(
            itemCount: itemCount,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: columnGap,
              mainAxisSpacing: 22,
              mainAxisExtent:
                  iconSize + 6 + scaler.scale(13) * 2.5 + tierHeight,
            ),
            itemBuilder: itemBuilder,
          );
        },
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({
    required this.size,
    this.badge,
    this.progress,
    this.onTap,
    super.key,
  });

  final double size;
  final BadgeDefinition? badge;
  final BadgeProgress? progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final definition = badge;
    final record = progress;
    final scaler = MediaQuery.textScalerOf(context);
    final content = Column(
      children: [
        BadgeIcon(
          size: size,
          tier: record?.tier ?? 0,
          icon: definition?.icon ?? '',
          skeleton: definition == null,
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: scaler.scale(13) * 2.5,
          child: Center(
            child: definition == null
                ? const BadgeSkeletonLine(66, 10)
                : Text(
                    definition.nameVi,
                    style: const TextStyle(
                      color: NeuroBadgeTheme.ink,
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
        ),
        const SizedBox(height: 2),
        if (record == null)
          const BadgeSkeletonLine(26, 7)
        else
          BadgeTierStatus(tier: record.tier),
      ],
    );

    if (definition == null || record == null) {
      return ExcludeSemantics(child: content);
    }
    return MergeSemantics(
      child: Semantics(
        button: true,
        label: badgeSemantics(definition, record),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: ExcludeSemantics(child: content),
          ),
        ),
      ),
    );
  }
}
