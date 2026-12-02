import type { Pool, RowDataPacket } from 'mysql2/promise';
import { scorePageSize } from './query.ts';

interface RatedPlayer extends RowDataPacket {
  userId: string;
  displayName: string;
  avatarUrl: string | null;
  rank: number | string;
  position: number | string;
  elo: number;
}

export async function eloLeaderboard(pool: Pool, userId: string, page: number) {
  const offset = (page - 1) * scorePageSize;
  const end = offset + scorePageSize;
  const [rows] = await pool.execute<RatedPlayer[]>(
    `WITH ranked AS (
       SELECT u.id, u.display_name, u.avatar_url, u.elo,
              RANK() OVER (ORDER BY u.elo DESC) AS shared_rank,
              ROW_NUMBER() OVER (ORDER BY u.elo DESC, u.id ASC) AS position
       FROM users AS u
       WHERE EXISTS (
         SELECT 1 FROM match_players AS p
         JOIN match_results AS r ON r.match_id = p.match_id AND r.user_id = p.user_id
         JOIN matches AS m ON m.id = p.match_id
         WHERE p.user_id = u.id AND m.status = 'ended' AND r.outcome IN ('win', 'loss', 'draw')
       )
     )
     SELECT CAST(id AS CHAR) AS userId, display_name AS displayName, avatar_url AS avatarUrl,
            elo, shared_rank AS \`rank\`, position
     FROM ranked
     WHERE (position > ? AND position <= ?) OR id = CAST(? AS UNSIGNED)
     ORDER BY position`, [offset, end + 1, userId],
  );

  const records = rows.map(({ userId, displayName, avatarUrl, elo, rank, position }) => ({
    entry: { userId, displayName, avatarUrl, elo, rank: Number(rank) }, position: Number(position),
  }));
  return {
    entries: records.filter(({ position }) => position > offset && position <= end).map(({ entry }) => entry),
    me: records.find(({ entry }) => entry.userId === userId)?.entry ?? null,
    nextPage: records.some(({ position }) => position === end + 1) ? page + 1 : null,
  };
}
