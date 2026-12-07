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
         WHERE p.user_id = u.id AND m.game = 'sudoku' AND m.status = 'ended'
           AND r.outcome IN ('win', 'loss', 'draw')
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

export async function caroEloLeaderboard(
  pool: Pool, userId: string, page: number, friends: string[] | null,
) {
  const offset = (page - 1) * scorePageSize;
  const end = offset + scorePageSize;
  const [rows] = await pool.execute<(RatedPlayer & {
    tied: number | string; ratedMatches: number | string; totalMatches: number | string; totalPlayers: number | string;
  })[]>(
    `WITH ranked AS (
       SELECT u.id, u.display_name, u.avatar_url, c.elo, c.rated_matches AS ratedMatches,
              RANK() OVER (ORDER BY c.elo DESC) AS shared_rank,
              COUNT(*) OVER (PARTITION BY c.elo) AS tied,
              SUM(c.rated_matches) OVER () AS totalMatches,
              COUNT(*) OVER () AS totalPlayers,
              ROW_NUMBER() OVER (ORDER BY c.elo DESC, u.id ASC) AS position
       FROM caro_ratings AS c JOIN users AS u ON u.id = c.user_id
       WHERE c.rated_matches > 0
         ${friends === null ? '' : "AND c.user_id IN (SELECT cohort.id FROM JSON_TABLE(?, '$[*]' COLUMNS (id BIGINT UNSIGNED PATH '$')) AS cohort)"}
     )
     SELECT CAST(id AS CHAR) AS userId, display_name AS displayName, avatar_url AS avatarUrl,
            elo, shared_rank AS \`rank\`, position, tied, ratedMatches, totalMatches, totalPlayers
     FROM ranked
     WHERE (position > ? AND position <= ?) OR id = CAST(? AS UNSIGNED)
       OR position = (SELECT own.shared_rank - 1 FROM ranked AS own WHERE own.id = CAST(? AS UNSIGNED))
     ORDER BY position`, [
      ...(friends === null ? [] : [JSON.stringify([userId, ...friends])]),
      offset, end + 1, userId, userId,
    ],
  );

  const records = rows.map(({ userId, displayName, avatarUrl, elo, rank, position, tied, ratedMatches }) => ({
    entry: { userId, displayName, avatarUrl, elo, rank: Number(rank), tied: Number(tied) > 1, ratedMatches: Number(ratedMatches) },
    position: Number(position),
  }));
  const me = records.find(({ entry }) => entry.userId === userId)?.entry ?? null;
  return {
    entries: records.filter(({ position }) => position > offset && position <= end).map(({ entry }) => entry),
    me,
    ahead: me === null ? null : records.find(({ position }) => position === me.rank - 1)?.entry ?? null,
    nextPage: records.some(({ position }) => position === end + 1) ? page + 1 : null,
    ...(friends === null ? {} : { friendsCount: friends.length }),
    // A completed rated game increments both affected players' counters.
    boardRevision: rows.length === 0 ? '0:0' : `${rows[0].totalPlayers}:${rows[0].totalMatches}`,
  };
}
