import express from 'express';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import type { UserProfile } from '../auth/live-session.ts';
import { isSudokuDifficulty, SudokuGenerationExhausted } from '../sudoku/generator.ts';
import { MatchError, MatchStore } from './store.ts';

export const isMatchId = (value: unknown): value is string => typeof value === 'string' &&
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(value);

export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

const invalidInput = { error: 'Dữ liệu thách đấu không hợp lệ.' };

export function createMatchesRouter(store: MatchStore, authenticate: RequestHandler) {
  const router = express.Router();
  router.use((_request, response, next) => {
    response.set('Cache-Control', 'no-store');
    next();
  }, authenticate);
  router.get('/', async (_request, response) => {
    const { game = 'sudoku' } = _request.query;
    if (game !== 'sudoku' && game !== 'caro') return response.status(400).json(invalidInput);
    const user: UserProfile = response.locals.user;
    return response.json({ matches: await store.list(user.id, game) });
  });
  router.get('/:id', async (request, response) => {
    const { id } = request.params;
    if (!isMatchId(id)) return response.status(400).json(invalidInput);
    const user: UserProfile = response.locals.user;
    return response.json(await store.get(user.id, id));
  });
  router.post('/', express.json({ limit: '2kb' }), async (request, response) => {
    const body: unknown = request.body;
    if (!isRecord(body)) return response.status(400).json(invalidInput);
    const { game = 'sudoku', requestId } = body;
    const difficulty = game === 'caro' ? 'medium' : body.difficulty;
    const username = typeof body.username === 'string' ? body.username.trim().toLowerCase() : '';
    if ((game !== 'sudoku' && game !== 'caro') ||
        !/^[a-z0-9_]{3,32}$/.test(username) || !isSudokuDifficulty(difficulty) || !isMatchId(requestId)) {
      return response.status(400).json(invalidInput);
    }
    const user: UserProfile = response.locals.user;
    return response.status(201).json(await store.invite(user.id, username, difficulty, requestId, game));
  });
  for (const action of ['accept', 'decline', 'cancel', 'forfeit'] as const) {
    router.post(`/:id/${action}`, async (request, response) => {
      const { id } = request.params;
      if (!isMatchId(id)) return response.status(400).json(invalidInput);
      const user: UserProfile = response.locals.user;
      return response.json(await store.command(user.id, id, action));
    });
  }
  const handleError: ErrorRequestHandler = (error: unknown, _request, response, next) => {
    if (response.headersSent) return next(error);
    if (error instanceof MatchError) return response.status(error.status).json({ error: error.message });
    if (error instanceof SudokuGenerationExhausted) {
      return response.status(503).json({ error: 'Chưa tạo được đề Sudoku. Hãy thử lại.' });
    }
    if (error instanceof SyntaxError) return response.status(400).json(invalidInput);
    console.error('Match request failed.', error);
    return response.status(500).json({ error: 'Máy chủ chưa xử lý được yêu cầu. Hãy thử lại.' });
  };
  router.use(handleError);
  return router;
}
