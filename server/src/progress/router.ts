import express, { type RequestHandler } from 'express';
import type { Pool } from 'mysql2/promise';
import { getPracticeProgress } from './query.ts';

export function createPracticeRouter(pool: Pool, authenticate: RequestHandler) {
  const router = express.Router();

  router.get('/progress', authenticate, async (_request, response) => {
    response.setHeader('Cache-Control', 'no-store');
    response.json(await getPracticeProgress(pool, response.locals.user.id));
  });

  return router;
}
