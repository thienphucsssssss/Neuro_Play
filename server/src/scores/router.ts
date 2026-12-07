import express from 'express';
import type { RequestHandler } from 'express';
import type { Pool } from 'mysql2/promise';
import type { UserProfile } from '../auth/live-session.ts';
import { handleRankedError } from '../ranked/router.ts';
import { isDifficulty, isScoreGame } from '../ranked/rules.ts';
import { leaderboard, scoreHistory } from './query.ts';
import { eloLeaderboard } from './elo-query.ts';

function pageOf(value: unknown) {
  if (value === undefined) return 1;
  if (typeof value !== 'string' || !/^[1-9][0-9]{0,5}$/.test(value)) return null;
  return Number(value);
}

function noStore(): RequestHandler {
  return (_request, response, next) => {
    response.set('Cache-Control', 'no-store');
    next();
  };
}

const invalid = { error: 'Bộ lọc điểm không hợp lệ.' };

export function createScoresRouter(pool: Pool, authenticate: RequestHandler) {
  const router = express.Router();
  router.get('/leaderboard/elo', noStore(), authenticate, async (request, response) => {
    const page = pageOf(request.query.page);
    if (page === null) return response.status(400).json(invalid);
    const user: UserProfile = response.locals.user;
    return response.json(await eloLeaderboard(pool, user.id, page));
  });

  router.get('/leaderboard', noStore(), authenticate, async (request, response) => {
    const { game, difficulty, period, page, asOf } = request.query;
    const number = pageOf(page);
    const now = Date.now();
    const cutoff = asOf === undefined ? now :
      typeof asOf === 'string' && /^[0-9]{13}$/.test(asOf) ? Number(asOf) : null;
    if (!isScoreGame(game) || !isDifficulty(difficulty) || (game === 'puzzle' && difficulty === 'medium') ||
        (game === 'rubik' && difficulty !== 'medium') ||
        (period !== 'week' && period !== 'month' && period !== 'all') || number === null ||
        cutoff === null || cutoff > now) {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    return response.json(await leaderboard(pool, user.id, { game, difficulty, period, page: number, asOf: cutoff }));
  });

  router.get('/scores/me', noStore(), authenticate, async (request, response) => {
    const { game, page } = request.query;
    const number = pageOf(page);
    if ((game !== undefined && !isScoreGame(game)) || number === null) {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    return response.json(await scoreHistory(pool, user.id, game ?? null, number));
  });
  router.use(handleRankedError);
  return router;
}
