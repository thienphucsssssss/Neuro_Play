import express from 'express';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import { rateLimit } from 'express-rate-limit';
import type { Pool, ResultSetHeader, RowDataPacket } from 'mysql2/promise';
import type { UserProfile } from '../auth/live-session.ts';
import { recordBadgeFriendship } from '../badges/dirty.ts';
import { record, validId } from '../chat/input.ts';
import { transact } from '../config/transaction.ts';
import { lockRewardAccount } from '../rewards/store.ts';

interface Relation extends RowDataPacket {
  userId: string;
  username: string;
  displayName: string;
  status: 'incoming' | 'outgoing' | 'accepted';
}

export async function acceptedFriendIds(pool: Pool, userId: string, asOf: number) {
  const [rows] = await pool.execute<(RowDataPacket & { id: string })[]>(
    `SELECT CAST(user_high AS CHAR) AS id FROM friendships
       WHERE user_low = CAST(? AS UNSIGNED) AND accepted_at <= FROM_UNIXTIME(?)
     UNION ALL
     SELECT CAST(user_low AS CHAR) AS id FROM friendships
       WHERE user_high = CAST(? AS UNSIGNED) AND accepted_at <= FROM_UNIXTIME(?)`,
    [userId, asOf / 1000, userId, asOf / 1000],
  );
  return rows.map(({ id }) => id);
}

function pair(userId: string, otherId: string) {
  const byLow = BigInt(userId) < BigInt(otherId);
  return { ids: byLow ? [userId, otherId] : [otherId, userId], byLow };
}

const byPair = 'user_low = CAST(? AS UNSIGNED) AND user_high = CAST(? AS UNSIGNED)';
const invalid = { error: 'Yêu cầu kết bạn không hợp lệ.' };

export function createFriendsRouter(pool: Pool, authenticate: RequestHandler) {
  const router = express.Router();
  router.use((_request, response, next) => {
    response.set('Cache-Control', 'no-store');
    next();
  }, authenticate);

  router.get('/', async (_request, response) => {
    const user: UserProfile = response.locals.user;
    const [connections] = await pool.execute<Relation[]>(
      `WITH connected AS (
         SELECT user_high AS other_id, requested_by_low AS outgoing, accepted_at FROM friendships WHERE user_low = CAST(? AS UNSIGNED)
         UNION ALL
         SELECT user_low AS other_id, NOT requested_by_low AS outgoing, accepted_at FROM friendships WHERE user_high = CAST(? AS UNSIGNED)
       )
       SELECT CAST(u.id AS CHAR) AS userId, u.username, u.display_name AS displayName,
              CASE WHEN c.accepted_at IS NOT NULL THEN 'accepted'
                   WHEN c.outgoing THEN 'outgoing' ELSE 'incoming' END AS status
       FROM connected AS c JOIN users AS u ON u.id = c.other_id
       ORDER BY (c.accepted_at IS NOT NULL), c.outgoing, u.display_name, u.id`,
      [user.id, user.id],
    );
    return response.json({ connections });
  });

  router.post('/', rateLimit({
    windowMs: 60_000, limit: 20,
    keyGenerator: (_request, response) => (response.locals.user as UserProfile).id,
    message: { error: 'Bạn gửi lời mời quá nhanh. Hãy thử lại sau.' },
  }), express.json({ limit: '2kb' }), async (request, response) => {
    const user: UserProfile = response.locals.user;
    const body: unknown = request.body;
    const username = record(body) && typeof body.username === 'string' ? body.username.trim().toLowerCase() : '';
    if (!/^[a-z0-9_]{3,32}$/.test(username) || username === user.username.toLowerCase()) {
      return response.status(400).json(invalid);
    }
    const [[other]] = await pool.execute<(RowDataPacket & { id: string })[]>(
      'SELECT CAST(id AS CHAR) AS id FROM users WHERE username = ?', [username],
    );
    if (!other) return response.status(404).json({ error: 'Không tìm thấy tài khoản này.' });
    if (other.id === user.id) return response.status(400).json(invalid);
    const { ids, byLow } = pair(user.id, other.id);
    await transact(pool, async (connection) => {
      for (const id of ids) await lockRewardAccount(connection, id);
      await connection.execute(
        `INSERT INTO friendships (user_low, user_high, requested_by_low)
         VALUES (CAST(? AS UNSIGNED), CAST(? AS UNSIGNED), ?)
         ON DUPLICATE KEY UPDATE requested_by_low = requested_by_low`,
        [...ids, byLow],
      );
    });
    return response.status(204).end();
  });

  router.post('/:userId/accept', async (request, response) => {
    const user: UserProfile = response.locals.user;
    const { userId } = request.params;
    if (!validId(userId) || userId === user.id) return response.status(400).json(invalid);
    const { ids, byLow } = pair(user.id, userId);
    const accepted = await transact(pool, async (connection) => {
      for (const id of ids) await lockRewardAccount(connection, id);
      const [updated] = await connection.execute<ResultSetHeader>(
        `UPDATE friendships SET accepted_at = CURRENT_TIMESTAMP(3)
         WHERE ${byPair} AND requested_by_low = ? AND accepted_at IS NULL`,
        [...ids, !byLow],
      );
      if (updated.affectedRows > 0) {
        await recordBadgeFriendship(connection, ids);
        return true;
      }
      const [[existing]] = await connection.execute<RowDataPacket[]>(
        `SELECT 1 FROM friendships WHERE ${byPair} AND requested_by_low = ? AND accepted_at IS NOT NULL`,
        [...ids, !byLow],
      );
      return Boolean(existing);
    });
    if (!accepted) {
      return response.status(404).json({ error: 'Lời mời kết bạn đã thay đổi.' });
    }
    return response.status(204).end();
  });

  router.delete('/:userId', async (request, response) => {
    const user: UserProfile = response.locals.user;
    const { userId } = request.params;
    const { status } = request.query;
    if (!validId(userId) || userId === user.id || (status !== 'incoming' && status !== 'outgoing' && status !== 'accepted')) {
      return response.status(400).json(invalid);
    }
    const { ids, byLow } = pair(user.id, userId);
    const accepted = status === 'accepted';
    const expected = accepted ? 'accepted_at IS NOT NULL' : 'accepted_at IS NULL AND requested_by_low = ?';
    const [removed] = await pool.execute<ResultSetHeader>(
      `DELETE FROM friendships WHERE ${byPair} AND ${expected}`,
      accepted ? ids : [...ids, status === 'outgoing' ? byLow : !byLow],
    );
    if (removed.affectedRows === 0) {
      const [[changed]] = await pool.execute<RowDataPacket[]>(`SELECT 1 FROM friendships WHERE ${byPair}`, ids);
      if (changed) return response.status(409).json({ error: 'Trạng thái bạn bè đã thay đổi. Hãy tải lại danh sách.' });
    }
    return response.status(204).end();
  });

  const handleError: ErrorRequestHandler = (error: unknown, _request, response, next) => {
    if (response.headersSent) return next(error);
    if (error instanceof Error && 'status' in error && (error.status === 400 || error.status === 413)) {
      return response.status(400).json(invalid);
    }
    console.error('Friends HTTP request failed.');
    return response.status(500).json({ error: 'Không thể cập nhật danh sách bạn bè. Hãy thử lại.' });
  };
  router.use(handleError);
  return router;
}
