import type { PoolConnection, ResultSetHeader } from 'mysql2/promise';

// Result writers hold the users row first, in the same order as badge reconciliation.
export async function markBadgeDirty(connection: PoolConnection, userId: string) {
  await connection.execute(
    `INSERT INTO badge_dirty_accounts (user_id) VALUES (CAST(? AS UNSIGNED))
     ON DUPLICATE KEY UPDATE queued_at = badge_dirty_accounts.queued_at`, [userId],
  );
}

export async function recordBadgeFriendship(connection: PoolConnection, [low, high]: readonly string[]) {
  const [result] = await connection.execute<ResultSetHeader>(
    `INSERT INTO badge_friend_history (user_id, friend_user_id, first_accepted_at)
     SELECT user_low, user_high, accepted_at FROM friendships
       WHERE user_low = CAST(? AS UNSIGNED) AND user_high = CAST(? AS UNSIGNED) AND accepted_at IS NOT NULL
     UNION ALL
     SELECT user_high, user_low, accepted_at FROM friendships
       WHERE user_low = CAST(? AS UNSIGNED) AND user_high = CAST(? AS UNSIGNED) AND accepted_at IS NOT NULL
     ON DUPLICATE KEY UPDATE first_accepted_at = badge_friend_history.first_accepted_at`,
    [low, high, low, high],
  );
  if (result.affectedRows) {
    await markBadgeDirty(connection, low);
    await markBadgeDirty(connection, high);
  }
}
