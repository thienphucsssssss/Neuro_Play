import express from 'express';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import type { Pool } from 'mysql2/promise';
import type { UserProfile } from '../auth/live-session.ts';
import { RankedRequestError } from './errors.ts';
import { createCaroComputer } from './computer.ts';
import type { CaroComputer } from './computer.ts';
import { isDifficulty, isSessionId } from './rules.ts';
import type { Difficulty, RankedGame } from './rules.ts';
import { applyRankedMove, caroReplay, startRanked, submitRanked } from './store.ts';

function isBody(value: unknown, ...keys: string[]): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value) &&
    Object.keys(value).length === keys.length && keys.every((key) => Object.hasOwn(value, key));
}

function validInteger(value: unknown, min: number, max: number): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= min && value <= max;
}

export const handleRankedError: ErrorRequestHandler = (error: unknown, _request, response, next) => {
  if (response.headersSent) return next(error);
  if (error instanceof RankedRequestError) return response.status(error.status).json({ error: error.message });
  if (error instanceof Error && 'status' in error &&
      (error.status === 400 || error.status === 413 || error.status === 415)) {
    return response.status(error.status).json({ error: 'Dữ liệu gửi lên không hợp lệ.' });
  }
  console.error('Ranked request failed.', error);
  return response.status(500).json({ error: 'Máy chủ gặp lỗi. Vui lòng thử lại sau.' });
};

export function createRankedRouter(
  pool: Pool, authenticate: RequestHandler, game: RankedGame,
  computer: CaroComputer = createCaroComputer(),
) {
  const router = express.Router();
  const json = express.json({ limit: '4kb' });
  const invalid = { error: 'Dữ liệu ván xếp hạng không hợp lệ.' };
  router.use((_request, response, next) => {
    response.set('Cache-Control', 'no-store');
    next();
  });

  if (game === 'caro') {
    router.get('/sessions/:sessionId/replay', authenticate, async (request, response) => {
      const { sessionId } = request.params;
      if (!isSessionId(sessionId)) return response.status(400).json(invalid);
      const user: UserProfile = response.locals.user;
      return response.json(await caroReplay(pool, user.id, sessionId));
    });
  }

  router.post('/new', authenticate, json, async (request, response) => {
    const body: unknown = request.body;
    let difficulty: Difficulty;
    if (game === 'puzzle' && isBody(body, 'size') && (body.size === 3 || body.size === 4)) {
      difficulty = body.size === 3 ? 'easy' : 'hard';
    } else if (game === 'caro' && isBody(body, 'difficulty') && isDifficulty(body.difficulty)) {
      difficulty = body.difficulty;
    } else {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    return response.status(201).json(await startRanked(pool, user.id, game, difficulty));
  });

  router.post('/move', authenticate, json, async (request, response) => {
    const body: unknown = request.body;
    if (!isBody(body, 'sessionId', 'moveNo', 'cellIndex') || !isSessionId(body.sessionId) ||
        !validInteger(body.moveNo, 1, 0xFFFFFFFF) ||
        !validInteger(body.cellIndex, 0, game === 'puzzle' ? 15 : 224)) {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    const { sessionId, moveNo, cellIndex } = body;
    return response.json(await applyRankedMove(pool, user.id, game, { sessionId, moveNo, cellIndex }, computer));
  });

  router.post('/submit', authenticate, json, async (request, response) => {
    const body: unknown = request.body;
    if (!isBody(body, 'sessionId') || !isSessionId(body.sessionId)) {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    return response.json(await submitRanked(pool, user.id, game, body.sessionId));
  });

  router.use(handleRankedError);
  return router;
}
