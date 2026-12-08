import 'dart:math' as math;

enum BadgeGroup {
  dedication('Chuyên cần'),
  skill('Kỹ năng'),
  sudoku('Sudoku'),
  rubik('Rubik'),
  puzzle('Xếp hình'),
  caro('Cờ Caro'),
  ranking('Xếp hạng');

  const BadgeGroup(this.label);
  final String label;
}

String badgeTierLabel(int tier) => switch (tier) {
  1 => 'Đồng',
  2 => 'Bạc',
  3 => 'Vàng',
  _ => 'Chưa mở',
};

int badgeTierXp(int tier) => switch (tier) {
  1 => 20,
  2 => 40,
  3 => 80,
  _ => 0,
};

class BadgeDefinition {
  const BadgeDefinition({
    required this.id,
    required this.nameVi,
    required this.group,
    required this.icon,
    required this.metricKey,
    required this.thresholds,
    required this.unit,
    required this.descriptionVi,
    required this.ctaTarget,
    this.lowerIsBetter = false,
    this.enabled = true,
  });

  factory BadgeDefinition.fromJson(Map<String, dynamic> json) =>
      BadgeDefinition(
        id: json['id'] as String,
        nameVi: json['nameVi'] as String,
        group: BadgeGroup.values.byName(json['group'] as String),
        icon: json['icon'] as String,
        metricKey: json['metricKey'] as String,
        thresholds: List<int>.unmodifiable(
          (json['thresholds'] as List<dynamic>).map(
            (value) => (value as num).toInt(),
          ),
        ),
        unit: json['unit'] as String,
        descriptionVi: json['descriptionVi'] as String,
        ctaTarget: json['ctaTarget'] as String,
        lowerIsBetter: json['lowerIsBetter'] as bool? ?? false,
        enabled: json['enabled'] as bool? ?? true,
      );

  final String id;
  final String nameVi;
  final BadgeGroup group;
  final String icon;
  final String metricKey;
  final List<int> thresholds;
  final String unit;
  final String descriptionVi;
  final String ctaTarget;
  final bool lowerIsBetter;
  final bool enabled;

  int thresholdFor(int tier) => thresholds[tier - 1];

  Map<String, dynamic> toJson() => {
    'id': id,
    'nameVi': nameVi,
    'group': group.name,
    'icon': icon,
    'metricKey': metricKey,
    'thresholds': thresholds,
    'unit': unit,
    'descriptionVi': descriptionVi,
    'ctaTarget': ctaTarget,
    'lowerIsBetter': lowerIsBetter,
    'enabled': enabled,
  };
}

class BadgeProgress {
  const BadgeProgress({
    required this.badgeId,
    this.value,
    this.tier = 0,
    this.unlockedAt = const {},
    this.claimedTiers = const [],
  });

  factory BadgeProgress.fromJson(Map<String, dynamic> json) => BadgeProgress(
    badgeId: json['badgeId'] as String,
    value: (json['value'] as num?)?.toInt(),
    tier: (json['tier'] as num).toInt(),
    unlockedAt: Map<int, DateTime>.unmodifiable(
      (json['unlockedAt'] as Map<String, dynamic>).map(
        (key, value) =>
            MapEntry(int.parse(key), DateTime.parse(value as String)),
      ),
    ),
    claimedTiers: List<int>.unmodifiable(
      (json['claimedTiers'] as List<dynamic>).map(
        (tier) => (tier as num).toInt(),
      ),
    ),
  );

  final String badgeId;
  final int? value;
  final int tier;
  final Map<int, DateTime> unlockedAt;
  final List<int> claimedTiers;

  int? get nextTier => tier < 3 ? tier + 1 : null;

  double fractionFor(BadgeDefinition badge, int targetTier) {
    final current = value;
    if (current == null) return 0;
    final target = badge.thresholdFor(targetTier);
    if (badge.lowerIsBetter && current <= 0) return 0;
    final fraction = badge.lowerIsBetter ? target / current : current / target;
    return fraction.clamp(0.0, 1.0);
  }

  double fractionToNext(BadgeDefinition badge) =>
      nextTier == null ? 1 : fractionFor(badge, nextTier!);

  int? remainingFor(BadgeDefinition badge, int targetTier) {
    final target = badge.thresholdFor(targetTier);
    if (badge.lowerIsBetter) {
      final current = value;
      return current == null || current <= 0
          ? null
          : math.max(0, current - target);
    }
    return math.max(0, target - (value ?? 0));
  }

  Map<String, dynamic> toJson() => {
    'badgeId': badgeId,
    'value': value,
    'tier': tier,
    'unlockedAt': {
      for (final entry in unlockedAt.entries)
        entry.key.toString(): entry.value.toIso8601String(),
    },
    'claimedTiers': claimedTiers,
  };
}

class BadgePendingAward {
  const BadgePendingAward({
    required this.eventId,
    required this.badgeId,
    required this.previousTier,
    required this.tier,
    required this.xp,
    this.frameId,
    this.state = 'pending',
  });

  factory BadgePendingAward.fromJson(Map<String, dynamic> json) =>
      BadgePendingAward(
        eventId: json['eventId'] as String,
        badgeId: json['badgeId'] as String,
        previousTier: (json['previousTier'] as num).toInt(),
        tier: (json['tier'] as num).toInt(),
        xp: (json['xp'] as num).toInt(),
        frameId: json['frameId'] as String?,
        state: json['state'] as String,
      );

  final String eventId;
  final String badgeId;
  final int previousTier;
  final int tier;
  final int xp;
  final String? frameId;
  final String state;

  Map<String, dynamic> toJson() => {
    'eventId': eventId,
    'badgeId': badgeId,
    'previousTier': previousTier,
    'tier': tier,
    'xp': xp,
    'frameId': frameId,
    'state': state,
  };
}

class BadgeBackfillNotice {
  const BadgeBackfillNotice({required this.eventId, required this.count});

  factory BadgeBackfillNotice.fromJson(Map<String, dynamic> json) =>
      BadgeBackfillNotice(
        eventId: json['eventId'] as String,
        count: (json['count'] as num).toInt(),
      );

  final String eventId;
  final int count;

  Map<String, dynamic> toJson() => {'eventId': eventId, 'count': count};
}

class BadgeShowcaseEntry {
  const BadgeShowcaseEntry({
    required this.badgeId,
    required this.nameVi,
    required this.icon,
    required this.tier,
  });

  static List<BadgeShowcaseEntry> listFromJson(Object? value) {
    if (value is! List) return const [];
    final entries = <BadgeShowcaseEntry>[];
    final ids = <String>{};
    for (final item in value) {
      if (item
          case {
            'badgeId': final String id,
            'nameVi': final String name,
            'icon': final String icon,
            'tier': final int tier,
          }
          when tier >= 1 && tier <= 3 && ids.add(id)) {
        entries.add(
          BadgeShowcaseEntry(badgeId: id, nameVi: name, icon: icon, tier: tier),
        );
        if (entries.length == 3) break;
      }
    }
    return List.unmodifiable(entries);
  }

  final String badgeId;
  final String nameVi;
  final String icon;
  final int tier;

  Map<String, dynamic> toJson() => {
    'badgeId': badgeId,
    'nameVi': nameVi,
    'icon': icon,
    'tier': tier,
  };
}

class BadgeSnapshot {
  BadgeSnapshot({
    required this.catalogVersion,
    required List<BadgeDefinition> catalog,
    required List<BadgeProgress> progress,
    required this.badgeXp,
    required List<BadgePendingAward> pending,
    required this.syncedAt,
    this.backfillNotice,
    this.equippedFrameId,
    List<BadgeShowcaseEntry> showcase = const [],
  }) : showcase = List.unmodifiable(showcase),
       catalog = List.unmodifiable(catalog),
       progress = List.unmodifiable(progress),
       pending = List.unmodifiable(pending),
       _definitionsById = {for (final badge in catalog) badge.id: badge},
       _progressById = {for (final entry in progress) entry.badgeId: entry};

  factory BadgeSnapshot.fromJson(Map<String, dynamic> json) {
    final notice = json['backfillNotice'] as Map<String, dynamic>?;
    return BadgeSnapshot(
      catalogVersion: (json['catalogVersion'] as num).toInt(),
      catalog: (json['catalog'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(BadgeDefinition.fromJson)
          .toList(),
      progress: (json['progress'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(BadgeProgress.fromJson)
          .toList(),
      badgeXp: (json['badgeXp'] as num).toInt(),
      pending: (json['pending'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(BadgePendingAward.fromJson)
          .toList(),
      backfillNotice: notice == null
          ? null
          : BadgeBackfillNotice.fromJson(notice),
      syncedAt: DateTime.parse(json['syncedAt'] as String),
      equippedFrameId: json['equippedFrameId'] as String?,
      showcase: BadgeShowcaseEntry.listFromJson(json['showcase']),
    );
  }

  final int catalogVersion;
  final List<BadgeDefinition> catalog;
  final List<BadgeProgress> progress;
  final int badgeXp;
  final List<BadgePendingAward> pending;
  final BadgeBackfillNotice? backfillNotice;
  final DateTime syncedAt;
  final String? equippedFrameId;
  final List<BadgeShowcaseEntry> showcase;
  final Map<String, BadgeDefinition> _definitionsById;
  final Map<String, BadgeProgress> _progressById;

  BadgeSnapshot withShowcase(List<BadgeShowcaseEntry> entries) => BadgeSnapshot(
    catalogVersion: catalogVersion,
    catalog: catalog,
    progress: progress,
    badgeXp: badgeXp,
    pending: pending,
    syncedAt: syncedAt,
    backfillNotice: backfillNotice,
    equippedFrameId: equippedFrameId,
    showcase: entries,
  );

  BadgeDefinition? definitionFor(String id) => _definitionsById[id];

  BadgeProgress progressFor(String id) =>
      _progressById[id] ?? BadgeProgress(badgeId: id);

  Iterable<BadgeDefinition> get enabledCatalog =>
      catalog.where((badge) => badge.enabled);

  int get totalTiers => enabledCatalog.length * 3;
  int get earnedTiers => tiersFor(enabledCatalog);

  int tiersFor(Iterable<BadgeDefinition> badges) =>
      badges.fold(0, (sum, badge) => sum + progressFor(badge.id).tier);

  Map<String, dynamic> toJson() => {
    'catalogVersion': catalogVersion,
    'catalog': catalog.map((badge) => badge.toJson()).toList(),
    'progress': progress.map((entry) => entry.toJson()).toList(),
    'badgeXp': badgeXp,
    'pending': pending.map((award) => award.toJson()).toList(),
    'backfillNotice': backfillNotice?.toJson(),
    'syncedAt': syncedAt.toIso8601String(),
    'equippedFrameId': equippedFrameId,
    'showcase': showcase.map((badge) => badge.toJson()).toList(),
  };
}
