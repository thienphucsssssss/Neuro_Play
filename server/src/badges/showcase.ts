import type { PoolConnection, RowDataPacket } from 'mysql2/promise';
import { badgeCatalog } from './catalog.ts';
import type { EarnedBadgeTier } from './catalog.ts';

export const enabledBadgeById = new Map(badgeCatalog.filter(({ enabled }) => enabled).map((badge) => [badge.id, badge]));

export interface BadgeShowcaseEntry {
  badgeId: string;
  nameVi: string;
  icon: string;
  tier: EarnedBadgeTier;
}

interface ShowcaseRow extends RowDataPacket {
  userId: string;
  badgeId: string;
  tier: EarnedBadgeTier;
}

export async function readBadgeShowcases(db: PoolConnection, userIds: readonly string[]) {
  const showcases = new Map<string, BadgeShowcaseEntry[]>();
  if (!userIds.length) return showcases;
  const [rows] = await db.execute<ShowcaseRow[]>(
    `SELECT CAST(s.user_id AS CHAR) AS userId, s.badge_id AS badgeId, p.tier
     FROM badge_showcase s JOIN badge_progress p USING (user_id, badge_id)
     WHERE s.user_id IN (${userIds.map(() => 'CAST(? AS UNSIGNED)').join(', ')}) AND p.tier > 0
     ORDER BY s.user_id, s.slot`, [...userIds],
  );
  for (const { userId, badgeId, tier } of rows) {
    const definition = enabledBadgeById.get(badgeId);
    if (!definition) continue;
    const { nameVi, icon } = definition;
    const entries = showcases.get(userId) ?? [];
    entries.push({ badgeId, nameVi, icon, tier });
    showcases.set(userId, entries);
  }
  return showcases;
}
