import type { Pool, RowDataPacket } from 'mysql2/promise';
import { BadgeRequestError, reconcileBadgeAccount } from './service.ts';

const batchSize = 8;
const intervalMs = 2_000;
type UserId = RowDataPacket & { id: string };

async function reconcileExistingAccount(pool: Pool, userId: string) {
  try {
    await reconcileBadgeAccount(pool, userId);
  } catch (error) {
    if (!(error instanceof BadgeRequestError && error.status === 404)) throw error;
    // A deleted account leaves no work, even if it appeared in the batch selection.
  }
}

export async function processBadgeWork(pool: Pool) {
  const [dirty] = await pool.execute<UserId[]>(
    `SELECT CAST(user_id AS CHAR) AS id FROM badge_dirty_accounts
     ORDER BY queued_at, user_id LIMIT ${batchSize}`,
  );
  for (const { id } of dirty) {
    try {
      await reconcileExistingAccount(pool, id);
    } catch (error) {
      console.error('Badge reconciliation failed.', error);
      await pool.execute(
        'UPDATE badge_dirty_accounts SET queued_at = CURRENT_TIMESTAMP(3) WHERE user_id = CAST(? AS UNSIGNED)', [id],
      );
    }
  }

  const [due] = await pool.execute<UserId[]>(
    `SELECT CAST(w.user_id AS CHAR) AS id FROM badge_weekly_goal_due w
     LEFT JOIN badge_dirty_accounts d ON d.user_id = w.user_id
     WHERE w.due_at <= CURRENT_TIMESTAMP(3) AND d.user_id IS NULL
     ORDER BY w.due_at, w.user_id LIMIT ${batchSize}`,
  );
  for (const { id } of due) {
    try {
      await reconcileExistingAccount(pool, id);
    } catch (error) {
      console.error('Badge weekly goal reconciliation failed.', error);
    }
  }

  const [[rollout]] = await pool.execute<(RowDataPacket & { cursorId: string; maxUserId: string })[]>(
    `SELECT CAST(backfill_cursor AS CHAR) AS cursorId, CAST(backfill_max_user_id AS CHAR) AS maxUserId
     FROM badge_rollout WHERE id = 1`,
  );
  if (!rollout || rollout.cursorId === rollout.maxUserId) return;
  const [remaining] = await pool.execute<UserId[]>(
    `SELECT CAST(id AS CHAR) AS id FROM users WHERE id > CAST(? AS UNSIGNED)
     AND id <= CAST(? AS UNSIGNED) ORDER BY id LIMIT ${batchSize}`,
    [rollout.cursorId, rollout.maxUserId],
  );
  const advance = async (id: string) => pool.execute(
    'UPDATE badge_rollout SET backfill_cursor = GREATEST(backfill_cursor, CAST(? AS UNSIGNED)) WHERE id = 1', [id],
  );
  for (const { id } of remaining) {
    await reconcileExistingAccount(pool, id);
    await advance(id);
  }
  if (remaining.length < batchSize) await advance(rollout.maxUserId);
}

export function startBadgeWorker(pool: Pool) {
  let stopped = false;
  let timer: NodeJS.Timeout;
  async function run() {
    try {
      await processBadgeWork(pool);
    } catch (error) {
      console.error('Badge backfill failed.', error);
    } finally {
      if (!stopped) timer = setTimeout(run, intervalMs).unref();
    }
  }
  timer = setTimeout(run, 0).unref();
  return () => {
    stopped = true;
    clearTimeout(timer);
  };
}
