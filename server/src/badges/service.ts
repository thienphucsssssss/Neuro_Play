import { randomUUID } from 'node:crypto';
import type { Pool, PoolConnection, ResultSetHeader, RowDataPacket } from 'mysql2/promise';
import { transact } from '../config/transaction.ts';
import { badgeCatalog, evaluateTier, xpForTier } from './catalog.ts';
import type { BadgeTier, EarnedBadgeTier } from './catalog.ts';
import { createBadgeMetrics, readBadgeEvidence } from './read-metrics.ts';
import { readBadgeShowcases } from './showcase.ts';

const catalogVersion = 2;
const restoredBadges = new Set(['weekly_goal', 'lightning', 'eagle_eye', 'summit']);
const enabledBadges = badgeCatalog.filter(({ enabled }) => enabled);
const earnedTiers = [1, 2, 3] as const;

interface Account extends RowDataPacket {
  syncedAt: Date;
  equippedFrameId: string | null;
}

interface ProgressRow extends RowDataPacket {
  badgeId: string;
  value: number | string | null;
  tier: BadgeTier;
}

interface TierRow extends RowDataPacket {
  badgeId: string;
  tier: EarnedBadgeTier;
  unlockedAt: Date;
  claimedAt: Date | null;
  xp: number;
}

interface Presentation extends RowDataPacket {
  eventId: string;
  badgeId: string;
  previousTier: BadgeTier;
  tier: EarnedBadgeTier;
  xp: number;
  state: 'pending' | 'deferred' | 'acknowledged';
  badgeXpAfterClaim: number | null;
}

interface Unlock {
  badgeId: string;
  sourceKey: string;
  at: Date;
  previousTier: BadgeTier;
  tier: EarnedBadgeTier;
  historical: boolean;
}

export class BadgeRequestError extends Error {
  readonly status: number;

  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

async function lockBadgeAccount(connection: PoolConnection, userId: string) {
  // Match and reward finalization both lock the account before reading or modifying its ledger.
  const [[row]] = await connection.execute<RowDataPacket[]>(
    'SELECT id FROM users WHERE id = CAST(? AS UNSIGNED) FOR UPDATE', [userId],
  );
  if (!row) throw new BadgeRequestError(404, 'Không tìm thấy tài khoản.');
}

async function badgeTransaction<T>(pool: Pool, userId: string, operation: (db: PoolConnection) => Promise<T>) {
  for (let attempt = 0; ; attempt++) {
    try {
      return await transact(pool, async (db) => {
        await lockBadgeAccount(db, userId);
        return operation(db);
      });
    } catch (error) {
      if (attempt >= 2 || !(error instanceof Error) || !('code' in error) || error.code !== 'ER_LOCK_DEADLOCK') {
        throw error;
      }
    }
  }
}

async function readProgress(db: PoolConnection, userId: string) {
  const [rows] = await db.execute<ProgressRow[]>(
    `SELECT badge_id AS badgeId, metric_value AS value, tier FROM badge_progress
     WHERE user_id = CAST(? AS UNSIGNED)`, [userId],
  );
  return new Map(rows.map((row) => [row.badgeId, { tier: row.tier, value: row.value === null ? null : Number(row.value) }]));
}

async function readAccount(db: PoolConnection, userId: string) {
  const [[account]] = await db.execute<Account[]>(
    `SELECT synced_at AS syncedAt, equipped_frame_id AS equippedFrameId FROM badge_accounts
     WHERE user_id = CAST(? AS UNSIGNED)`, [userId],
  );
  return account;
}

async function recordUnlock(db: PoolConnection, userId: string, event: Unlock) {
  const { badgeId, previousTier, tier, historical, at, sourceKey } = event;
  const levels = earnedTiers.filter((level) => previousTier < level && level <= tier);
  const rows = levels.map((level) => [userId, badgeId, level, at, historical, xpForTier(level)]);
  await db.execute(
    `INSERT INTO badge_tiers (user_id, badge_id, tier, unlocked_at, claimed_at, xp)
     VALUES ${rows.map(() => '(CAST(? AS UNSIGNED), ?, ?, ?, IF(?, CURRENT_TIMESTAMP(3), NULL), ?)').join(', ')}`,
    rows.flat(),
  );
  if (!historical) {
    await db.execute(
      `INSERT INTO badge_presentations (event_id, user_id, badge_id, source_key, previous_tier, tier, xp, unlocked_at)
       VALUES (?, CAST(? AS UNSIGNED), ?, ?, ?, ?, ?, ?)`,
      [randomUUID(), userId, badgeId, sourceKey, previousTier, tier, levels.reduce((sum, level) => sum + xpForTier(level), 0), at],
    );
  }
}

async function reconcile(db: PoolConnection, userId: string, account: Account | undefined) {
  const asOf = Date.now();
  const [[work]] = await db.execute<(RowDataPacket & { dirty: number; dueAt: Date | null })[]>(
    `SELECT d.user_id IS NOT NULL AS dirty, w.due_at AS dueAt
     FROM (SELECT CAST(? AS UNSIGNED) AS user_id) u
     LEFT JOIN badge_dirty_accounts d ON d.user_id = u.user_id
     LEFT JOIN badge_weekly_goal_due w ON w.user_id = u.user_id`, [userId],
  );
  const dueAt = work.dueAt?.getTime() ?? null;
  if (account && !work.dirty && (dueAt === null || dueAt > asOf)) return;
  const [[rollout]] = await db.execute<(RowDataPacket & { cutoffAt: Date; restoredAt: Date })[]>(
    `SELECT r.cutoff_at AS cutoffAt, a.cutoff_at AS restoredAt
     FROM badge_rollout r JOIN badge_catalog_activations a ON a.version = ? WHERE r.id = 1`,
    [catalogVersion],
  );
  if (!rollout) throw new Error('Badge rollout has no cutoff.');

  const progress = await readProgress(db, userId);
  const { evidence, nextCutoff } = await readBadgeEvidence(db, userId, asOf);
  const metrics = createBadgeMetrics();
  const tiers = new Map(enabledBadges.map(({ id }) => [id, progress.get(id)?.tier ?? 0]));
  const historicalBadges = new Set<string>();
  const unlocks: Unlock[] = [];
  for (const source of evidence) {
    metrics.apply(source);
    for (const definition of enabledBadges) {
      const badgeId = definition.id;
      const previousTier = tiers.get(badgeId)!;
      if (previousTier === 3) continue;
      const tier = evaluateTier(definition, metrics.value(definition.metricKey));
      if (tier <= previousTier || tier === 0) continue;
      const cutoff = restoredBadges.has(badgeId) ? rollout.restoredAt : rollout.cutoffAt;
      const historical = source.at < cutoff.getTime();
      tiers.set(badgeId, tier);
      unlocks.push({ badgeId, sourceKey: source.key, at: new Date(source.at), previousTier, tier, historical });
      if (historical && previousTier === 0) historicalBadges.add(badgeId);
    }
  }

  await db.execute(
    `INSERT INTO badge_accounts (user_id, synced_at) VALUES (CAST(? AS UNSIGNED), CURRENT_TIMESTAMP(3))
     ON DUPLICATE KEY UPDATE synced_at = CURRENT_TIMESTAMP(3)`, [userId],
  );
  const changed: (string | number | null)[][] = [];
  for (const { id, metricKey, lowerIsBetter } of enabledBadges) {
    const before = progress.get(id);
    const next = metrics.value(metricKey);
    const tier = tiers.get(id)!;
    let value = next;
    if (before?.value != null) {
      value = next === null ? before.value : lowerIsBetter ? Math.min(before.value, next) : Math.max(before.value, next);
    }
    if (value === (before?.value ?? (lowerIsBetter ? null : 0)) && tier === (before?.tier ?? 0)) continue;
    changed.push([userId, id, value, tier]);
  }
  if (changed.length) {
    // All changed rows use the calculated value; using a row alias keeps the same
    // statement valid for a new account and an existing one.
    await db.execute(
      `INSERT INTO badge_progress (user_id, badge_id, metric_value, tier)
       VALUES ${changed.map(() => '(CAST(? AS UNSIGNED), ?, ?, ?)').join(', ')} AS new_progress
       ON DUPLICATE KEY UPDATE metric_value = new_progress.metric_value, tier = new_progress.tier`,
      changed.flat(),
    );
  }
  for (const unlock of unlocks) await recordUnlock(db, userId, unlock);
  if (historicalBadges.size) {
    await db.execute(
      `INSERT INTO badge_backfill_notices (user_id, event_id, badge_count)
       VALUES (CAST(? AS UNSIGNED), ?, ?) AS incoming
       ON DUPLICATE KEY UPDATE
         event_id = IF(badge_backfill_notices.acknowledged_at IS NULL, badge_backfill_notices.event_id, incoming.event_id),
         badge_count = incoming.badge_count + IF(badge_backfill_notices.acknowledged_at IS NULL, badge_backfill_notices.badge_count, 0),
         acknowledged_at = NULL`,
      [userId, randomUUID(), historicalBadges.size],
    );
  }
  if (nextCutoff !== null && nextCutoff !== dueAt) {
    await db.execute(
      `INSERT INTO badge_weekly_goal_due (user_id, due_at) VALUES (CAST(? AS UNSIGNED), ?) AS next_week
       ON DUPLICATE KEY UPDATE due_at = next_week.due_at`, [userId, new Date(nextCutoff)],
    );
  } else if (nextCutoff === null && dueAt !== null) {
    await db.execute('DELETE FROM badge_weekly_goal_due WHERE user_id = CAST(? AS UNSIGNED)', [userId]);
  }
  if (work.dirty) await db.execute('DELETE FROM badge_dirty_accounts WHERE user_id = CAST(? AS UNSIGNED)', [userId]);
}

function frameIdFor(badgeId: string, tier: BadgeTier) {
  return tier === 3 ? badgeId : null;
}

async function snapshot(db: PoolConnection, userId: string, account: Account) {
  const summaries = await readProgress(db, userId);
  const [tiers] = await db.execute<TierRow[]>(
    `SELECT badge_id AS badgeId, tier, unlocked_at AS unlockedAt, claimed_at AS claimedAt, xp
     FROM badge_tiers WHERE user_id = CAST(? AS UNSIGNED) ORDER BY badge_id, tier`, [userId],
  );
  const [events] = await db.execute<Presentation[]>(
    `SELECT event_id AS eventId, badge_id AS badgeId, previous_tier AS previousTier, tier, xp, state
     FROM badge_presentations WHERE user_id = CAST(? AS UNSIGNED) AND state IN ('pending', 'deferred')
     ORDER BY unlocked_at, badge_id, tier`, [userId],
  );
  const [[notice]] = await db.execute<(RowDataPacket & { eventId: string; count: number })[]>(
    `SELECT event_id AS eventId, badge_count AS count FROM badge_backfill_notices
     WHERE user_id = CAST(? AS UNSIGNED) AND acknowledged_at IS NULL`, [userId],
  );
  const showcases = await readBadgeShowcases(db, [userId]);
  return {
    catalogVersion,
    catalog: badgeCatalog,
    progress: enabledBadges.map((definition) => {
      const { id: badgeId, lowerIsBetter } = definition;
      const summary = summaries.get(badgeId);
      const badgeTiers = tiers.filter((record) => record.badgeId === badgeId);
      const unlockedAt = Object.fromEntries(badgeTiers.map((row) => [row.tier, row.unlockedAt.toISOString()]));
      return {
        badgeId, value: summary?.value ?? (lowerIsBetter ? null : 0), tier: summary?.tier ?? 0, unlockedAt,
        claimedTiers: badgeTiers.filter((row) => row.claimedAt !== null).map((row) => row.tier),
      };
    }),
    badgeXp: tiers.reduce((sum, row) => sum + (row.claimedAt === null ? 0 : row.xp), 0),
    pending: events.map(({ eventId, badgeId, previousTier, tier, xp, state }) => ({
      eventId, badgeId, previousTier, tier, xp, state, frameId: frameIdFor(badgeId, tier),
    })),
    backfillNotice: notice ? { eventId: notice.eventId, count: notice.count } : null,
    syncedAt: account.syncedAt.toISOString(),
    equippedFrameId: account.equippedFrameId,
    showcase: showcases.get(userId) ?? [],
  };
}

export function reconcileBadgeAccount(pool: Pool, userId: string) {
  return badgeTransaction(pool, userId, async (db) => reconcile(db, userId, await readAccount(db, userId)));
}

export function refreshBadgeAccount(pool: Pool, userId: string) {
  return badgeTransaction(pool, userId, async (db) => {
    await reconcile(db, userId, await readAccount(db, userId));
    return snapshot(db, userId, (await readAccount(db, userId))!);
  });
}

export function replaceBadgeShowcase(pool: Pool, userId: string, badgeIds: readonly string[]) {
  return badgeTransaction(pool, userId, async (db) => {
    if (badgeIds.length) {
      await reconcile(db, userId, await readAccount(db, userId));
      const progress = await readProgress(db, userId);
      if (badgeIds.some((id) => !progress.get(id)?.tier)) {
        throw new BadgeRequestError(409, 'Bạn chưa mở khóa một huy hiệu đã chọn.');
      }
    }
    await db.execute('DELETE FROM badge_showcase WHERE user_id = CAST(? AS UNSIGNED)', [userId]);
    if (!badgeIds.length) return { showcase: [] };
    await db.execute(
      `INSERT INTO badge_showcase (user_id, slot, badge_id)
       VALUES ${badgeIds.map(() => '(CAST(? AS UNSIGNED), ?, ?)').join(', ')}`,
      badgeIds.flatMap((badgeId, index) => [userId, index + 1, badgeId]),
    );
    const showcases = await readBadgeShowcases(db, [userId]);
    return { showcase: showcases.get(userId) ?? [] };
  });
}

function eventNotFound() {
  return new BadgeRequestError(404, 'Không tìm thấy sự kiện huy hiệu.');
}

async function getPresentation(db: PoolConnection, userId: string, eventId: string) {
  const [[event]] = await db.execute<Presentation[]>(
    `SELECT event_id AS eventId, badge_id AS badgeId, previous_tier AS previousTier, tier, xp, state,
            badge_xp_after_claim AS badgeXpAfterClaim
     FROM badge_presentations WHERE user_id = CAST(? AS UNSIGNED) AND event_id = ?`, [userId, eventId],
  );
  if (!event) throw eventNotFound();
  return event;
}

export function claimBadgeReward(pool: Pool, userId: string, eventId: string) {
  return badgeTransaction(pool, userId, async (db) => {
    const event = await getPresentation(db, userId, eventId);
    const { badgeId, tier, xp: awardedXp } = event;
    let badgeXp = event.badgeXpAfterClaim;
    if (badgeXp === null) {
      const [awarded] = await db.execute<ResultSetHeader>(
        `UPDATE badge_tiers SET claimed_at = CURRENT_TIMESTAMP(3)
         WHERE user_id = CAST(? AS UNSIGNED) AND badge_id = ? AND tier > ? AND tier <= ? AND claimed_at IS NULL`,
        [userId, badgeId, event.previousTier, tier],
      );
      if (awarded.affectedRows !== tier - event.previousTier) throw new Error('Incomplete badge reward.');
      const [[total]] = await db.execute<(RowDataPacket & { xp: string | number })[]>(
        `SELECT COALESCE(SUM(xp), 0) AS xp FROM badge_tiers
         WHERE user_id = CAST(? AS UNSIGNED) AND claimed_at IS NOT NULL`, [userId],
      );
      badgeXp = Number(total.xp);
      await db.execute(
        `UPDATE badge_presentations SET state = 'acknowledged', badge_xp_after_claim = ?
         WHERE event_id = ? AND user_id = CAST(? AS UNSIGNED)`, [badgeXp, eventId, userId],
      );
    }
    return { eventId, badgeId, tier, awardedXp, badgeXp, frameId: frameIdFor(badgeId, tier) };
  });
}

export function updateBadgePresentation(pool: Pool, userId: string, eventId: string, action: 'deferClaim' | 'ackBackfill') {
  return badgeTransaction(pool, userId, async (db) => {
    if (action === 'ackBackfill') {
      const [[notice]] = await db.execute<RowDataPacket[]>(
        'SELECT 1 FROM badge_backfill_notices WHERE user_id = CAST(? AS UNSIGNED) AND event_id = ?', [userId, eventId],
      );
      if (!notice) throw eventNotFound();
      await db.execute(
        `UPDATE badge_backfill_notices SET acknowledged_at = COALESCE(acknowledged_at, CURRENT_TIMESTAMP(3))
         WHERE user_id = CAST(? AS UNSIGNED) AND event_id = ?`, [userId, eventId],
      );
    } else {
      const event = await getPresentation(db, userId, eventId);
      if (event.state === 'pending') {
        await db.execute(
          `UPDATE badge_presentations SET state = 'deferred' WHERE user_id = CAST(? AS UNSIGNED) AND event_id = ?`,
          [userId, eventId],
        );
      }
    }
  });
}

export function equipBadgeFrame(pool: Pool, userId: string, badgeId: string | null) {
  return badgeTransaction(pool, userId, async (db) => {
    if (badgeId !== null) {
      const [[owned]] = await db.execute<RowDataPacket[]>(
        `SELECT 1 FROM badge_tiers WHERE user_id = CAST(? AS UNSIGNED)
          AND badge_id = ? AND tier = 3 AND claimed_at IS NOT NULL`, [userId, badgeId],
      );
      if (!owned) throw new BadgeRequestError(409, 'Bạn chưa nhận khung đại diện này.');
    }
    await db.execute(
      'UPDATE badge_accounts SET equipped_frame_id = ? WHERE user_id = CAST(? AS UNSIGNED)', [badgeId, userId],
    );
    return { equippedFrameId: badgeId };
  });
}
