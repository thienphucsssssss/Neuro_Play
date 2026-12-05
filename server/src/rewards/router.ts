import express from 'express';
import type { RequestHandler } from 'express';
import type { Pool } from 'mysql2/promise';
import type { UserProfile } from '../auth/live-session.ts';
import { checkIn, getRewards } from './store.ts';

export function createRewardsRouter(pool: Pool, authenticate: RequestHandler) {
  const router = express.Router();
  router.use((_request, response, next) => {
    response.set('Cache-Control', 'no-store');
    next();
  });
  router.get('/', authenticate, async (_request, response) => {
    const user: UserProfile = response.locals.user;
    return response.json(await getRewards(pool, user.id));
  });
  router.post('/check-in', authenticate, express.json({ limit: '1kb' }), async (request, response) => {
    const date = request.body?.localDate;
    if (typeof date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(date)) {
      return response.status(400).json({ error: 'Ngày điểm danh không hợp lệ.' });
    }
    const user: UserProfile = response.locals.user;
    const result = await checkIn(pool, user.id, date);
    if (result.stale) {
      return response.status(409).json({ error: 'Đã sang ngày mới. Hãy điểm danh cho ngày hôm nay.', status: result.status });
    }
    return response.json({ ...result.status, claim: result.claim });
  });
  return router;
}
