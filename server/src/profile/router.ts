import express from 'express';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import { rateLimit } from 'express-rate-limit';
import { decode, encode } from 'jpeg-js';
import type { Pool, PoolConnection, ResultSetHeader, RowDataPacket } from 'mysql2/promise';
import type { UserProfile } from '../auth/live-session.ts';
import { normalizeDisplayName } from '../auth/input.ts';
import { markBadgeDirty } from '../badges/dirty.ts';
import { record } from '../chat/input.ts';
import { transact } from '../config/transaction.ts';
import { periodStart } from '../scores/query.ts';

const characters = ['minh', 'an', 'linh', 'robot'];
const maxPhotoBytes = 48 * 1024;
const dayMs = 86_400_000;
const invalid = { error: 'Thông tin hồ sơ hoặc ảnh đại diện không hợp lệ.' };
type Avatar = { character: string | null; jpeg: Buffer | null };
type ProfileUpdate = {
  displayName?: string; avatar?: Avatar; weeklyGoal?: number; shareEnabled?: boolean;
};

function readAvatar(value: unknown): Avatar | null {
  if (!record(value)) return null;
  if (value.kind === 'default' && Object.keys(value).length === 1) {
    return { character: null, jpeg: null };
  }
  if (value.kind === 'character' && typeof value.id === 'string' && characters.includes(value.id)) {
    return { character: value.id, jpeg: null };
  }
  if (value.kind !== 'photo' || typeof value.jpeg !== 'string' ||
      value.jpeg.length > Math.ceil(maxPhotoBytes / 3) * 4 ||
      !/^[A-Za-z0-9+/]+={0,2}$/.test(value.jpeg)) return null;
  try {
    const bytes = Buffer.from(value.jpeg, 'base64');
    if (bytes.length > maxPhotoBytes) return null;
    const { width, height, data } = decode(bytes, {
      maxResolutionInMP: 0.08, maxMemoryUsageInMB: 8, tolerantDecoding: false,
    });
    if (width !== 256 || height !== 256) return null;
    // Store only pixels, including when a direct API caller sends JPEG metadata.
    const normalized = encode({ width, height, data }, 73).data;
    return normalized.length <= maxPhotoBytes ? { character: null, jpeg: normalized } : null;
  } catch {
    return null;
  }
}

function readUpdate(body: unknown): ProfileUpdate | null {
  if (!record(body)) return null;
  const keys = Object.keys(body);
  if (!keys.length || keys.some(key => !['displayName', 'avatar', 'weeklyGoal', 'shareEnabled'].includes(key))) return null;
  const update: ProfileUpdate = {};
  if ('displayName' in body) {
    const name = normalizeDisplayName(body.displayName);
    if (name === null) return null;
    update.displayName = name;
  }
  if ('avatar' in body) {
    const avatar = readAvatar(body.avatar);
    if (avatar === null) return null;
    update.avatar = avatar;
  }
  if ('weeklyGoal' in body) {
    const goal = body.weeklyGoal;
    if (typeof goal !== 'number' || !Number.isInteger(goal) || goal < 1 || goal > 99) return null;
    update.weeklyGoal = goal;
  }
  if ('shareEnabled' in body) {
    if (typeof body.shareEnabled !== 'boolean') return null;
    update.shareEnabled = body.shareEnabled;
  }
  return update;
}

async function profile(connection: PoolConnection, userId: string, now: number) {
  const start = periodStart('week', now)!;
  const [[user]] = await connection.execute<(RowDataPacket & {
    displayName: string; joinedSeconds: number | string; avatarCharacter: string | null;
    avatarJpeg: Buffer | null; weeklyGoal: number | null; shareEnabled: number | null;
  })[]>(
    `SELECT u.display_name AS displayName, UNIX_TIMESTAMP(u.created_at) AS joinedSeconds,
            p.avatar_character AS avatarCharacter, p.avatar_jpeg AS avatarJpeg,
            p.weekly_goal AS weeklyGoal, p.share_enabled AS shareEnabled
       FROM users AS u LEFT JOIN profile_preferences AS p ON p.user_id = u.id
       WHERE u.id = CAST(? AS UNSIGNED)`,
    [userId],
  );
  const [totals] = await connection.execute<(RowDataPacket & {
    day: number; rounds: number | string; duration: number | string;
  })[]>(
    `SELECT GREATEST(-1, FLOOR((UNIX_TIMESTAMP(gs.finished_at) * 1000 - ?) / 86400000)) AS day,
            COUNT(*) AS rounds, COALESCE(SUM(s.duration_sec), 0) AS duration
       FROM scores AS s JOIN game_sessions AS gs ON gs.id = s.session_id
       JOIN games AS g ON g.id = s.game_id
       WHERE s.user_id = CAST(? AS UNSIGNED) AND gs.status = 'completed'
         AND gs.finished_at <= FROM_UNIXTIME(?)
         AND g.code IN ('sudoku', 'puzzle', 'caro', 'rubik')
       GROUP BY day`,
    [start, userId, now / 1000],
  );
  const roundsByDay = Array<number>(7).fill(0);
  let practiceSeconds = 0;
  let weeklyPracticeSeconds = 0;
  for (const { day, rounds, duration } of totals) {
    const seconds = Number(duration);
    if (day >= 0 && day < 7) {
      roundsByDay[day] = Number(rounds);
      weeklyPracticeSeconds += seconds;
    }
    practiceSeconds += seconds;
  }
  return {
    displayName: user.displayName,
    avatar: user.avatarJpeg
      ? { kind: 'photo', jpeg: user.avatarJpeg.toString('base64') }
      : user.avatarCharacter ? { kind: 'character', id: user.avatarCharacter } : { kind: 'default' },
    joinedAt: new Date(Number(user.joinedSeconds) * 1000).toISOString(),
    weeklyGoal: user.weeklyGoal,
    weekStart: new Date(start).toISOString(),
    nextWeekAt: new Date(start + 7 * dayMs).toISOString(),
    roundsByDay,
    practiceSeconds,
    weeklyPracticeSeconds,
    shareEnabled: user.shareEnabled === null || user.shareEnabled === 1,
  };
}

export function createProfileRouter(pool: Pool, authenticate: RequestHandler) {
  const router = express.Router();
  router.use((_request, response, next) => {
    response.set('Cache-Control', 'no-store');
    next();
  }, authenticate);
  router.get('/me', async (_request, response) => {
    const user: UserProfile = response.locals.user;
    return response.json(await transact(pool, connection => profile(connection, user.id, Date.now())));
  });
  router.patch('/me', rateLimit({
    windowMs: 60_000,
    limit: 20,
    keyGenerator: (_request, response) => (response.locals.user as UserProfile).id,
    message: { error: 'Bạn đang cập nhật quá nhanh. Hãy thử lại sau.' },
  }), express.json({ limit: '68kb' }), async (request, response) => {
    const user: UserProfile = response.locals.user;
    const update = readUpdate(request.body);
    if (!update) return response.status(400).json(invalid);
    const saved = await transact(pool, async connection => {
      // Use the same lock order as game/reward writes before touching the profile row.
      await connection.execute('SELECT id FROM users WHERE id = CAST(? AS UNSIGNED) FOR UPDATE', [user.id]);
      if (update.displayName !== undefined) {
        await connection.execute('UPDATE users SET display_name = ? WHERE id = CAST(? AS UNSIGNED)', [update.displayName, user.id]);
      }
      if (update.avatar || update.weeklyGoal !== undefined || update.shareEnabled !== undefined) {
        await connection.execute(
          `INSERT INTO profile_preferences (user_id) VALUES (CAST(? AS UNSIGNED))
           ON DUPLICATE KEY UPDATE user_id = profile_preferences.user_id`, [user.id],
        );
        if (update.weeklyGoal !== undefined) {
          const [history] = await connection.execute<ResultSetHeader>(
            `INSERT INTO badge_weekly_goal_history (user_id, goal)
             SELECT user_id, ? FROM profile_preferences
             WHERE user_id = CAST(? AS UNSIGNED) AND NOT (weekly_goal <=> ?)`,
            [update.weeklyGoal, user.id, update.weeklyGoal],
          );
          if (history.affectedRows) await markBadgeDirty(connection, user.id);
        }
        await connection.execute(
          `UPDATE profile_preferences SET avatar_character = IF(?, ?, avatar_character),
            avatar_jpeg = IF(?, ?, avatar_jpeg), weekly_goal = COALESCE(?, weekly_goal),
            share_enabled = COALESCE(?, share_enabled) WHERE user_id = CAST(? AS UNSIGNED)`,
          [Boolean(update.avatar), update.avatar?.character ?? null, Boolean(update.avatar), update.avatar?.jpeg ?? null,
            update.weeklyGoal ?? null, update.shareEnabled ?? null, user.id],
        );
      }
      return profile(connection, user.id, Date.now());
    });
    return response.json(saved);
  });
  const malformed: ErrorRequestHandler = (error, _request, response, next) => {
    if (error.type === 'entity.too.large') return response.status(413).json({ error: 'Ảnh đại diện quá lớn.' });
    if (error.type === 'entity.parse.failed') return response.status(400).json(invalid);
    next(error);
  };
  router.use(malformed);
  return router;
}
