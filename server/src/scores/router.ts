import { createHash } from 'node:crypto';
import express from 'express';
import type { RequestHandler } from 'express';
import type { Pool } from 'mysql2/promise';
import type { UserProfile } from '../auth/live-session.ts';
import { handleRankedError } from '../ranked/router.ts';
import { isDifficulty, isScoreGame } from '../ranked/rules.ts';
import { leaderboard, scoreHistory } from './query.ts';
import { caroEloLeaderboard, eloLeaderboard } from './elo-query.ts';
import { acceptedFriendIds } from '../friends/router.ts';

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
const changedFriends = { error: 'Danh sách bạn bè đã thay đổi. Hãy tải lại bảng xếp hạng.' };

function cutoffOf(value: unknown, now: number) {
  return value === undefined ? now :
    typeof value === 'string' && /^[0-9]{13}$/.test(value) ? Number(value) : null;
}

function versionOf(friends: string[] | null) {
  return friends === null ? null : createHash('sha256').update(friends.sort().join(',')).digest('hex');
}

export function createScoresRouter(pool: Pool, authenticate: RequestHandler) {
  const router = express.Router();
  router.get('/leaderboard/elo', noStore(), authenticate, async (request, response) => {
    const { game = 'sudoku', scope, asOf, scopeVersion } = request.query;
    const page = pageOf(request.query.page);
    if (page === null || (game !== 'sudoku' && game !== 'caro')) return response.status(400).json(invalid);
    const user: UserProfile = response.locals.user;
    if (game === 'sudoku') return response.json(await eloLeaderboard(pool, user.id, page));

    const now = Date.now();
    const cutoff = cutoffOf(asOf, now);
    if ((scope !== undefined && scope !== 'global' && scope !== 'friends') || cutoff === null || cutoff > now) {
      return response.status(400).json(invalid);
    }
    const friends = scope === 'friends' ? await acceptedFriendIds(pool, user.id, cutoff) : null;
    const { boardRevision, ...result } = await caroEloLeaderboard(pool, user.id, page, friends);
    const version = createHash('sha256').update(JSON.stringify([versionOf(friends), boardRevision])).digest('hex');
    if (page > 1 && (friends !== null || scopeVersion !== undefined) && scopeVersion !== version) {
      return response.status(409).json({ error: 'Bảng ELO đã thay đổi. Hãy tải lại bảng xếp hạng.' });
    }
    return response.json({ ...result, asOf: cutoff, scopeVersion: version });
  });

  router.get('/leaderboard', noStore(), authenticate, async (request, response) => {
    const { game, difficulty, period, page, asOf, scope = 'global', scopeVersion } = request.query;
    const number = pageOf(page);
    const now = Date.now();
    const cutoff = cutoffOf(asOf, now);
    if (!isScoreGame(game) || !isDifficulty(difficulty) || (game === 'puzzle' && difficulty === 'medium') ||
        (game === 'rubik' && difficulty !== 'medium') ||
        (period !== 'week' && period !== 'month' && period !== 'all') || number === null ||
        cutoff === null || cutoff > now || (scope !== 'global' && scope !== 'friends')) {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    const friends = scope === 'friends' ? await acceptedFriendIds(pool, user.id, cutoff) : null;
    const version = versionOf(friends);
    if (version !== null && number > 1 && scopeVersion !== version) {
      return response.status(409).json(changedFriends);
    }
    const result = await leaderboard(pool, user.id, { game, difficulty, period, page: number, asOf: cutoff, friends });
    return response.json(version === null ? result : { ...result, scopeVersion: version });
  });

  router.get('/scores/me', noStore(), authenticate, async (request, response) => {
    const { game, page, difficulty, sort } = request.query;
    const number = pageOf(page);
    if ((game !== undefined && !isScoreGame(game)) || number === null ||
        (difficulty !== undefined && !isDifficulty(difficulty)) ||
        (sort !== undefined && sort !== 'recent' && sort !== 'highScore')) {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    return response.json(await scoreHistory(pool, user.id, game ?? null, number, { difficulty, sort }));
  });
  router.use(handleRankedError);
  return router;
}
