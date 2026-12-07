import express from 'express';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import { rateLimit } from 'express-rate-limit';
import type { Pool } from 'mysql2/promise';
import { RankedRequestError } from '../ranked/errors.ts';
import { isSessionId } from '../ranked/rules.ts';
import { hintRankedCube, moveRankedCube, readRankedCube, startRankedCube } from './ranked-store.ts';
import type { UserProfile } from '../auth/live-session.ts';
import { CubeSolveError } from './contracts.ts';
import type { SolveCube } from './contracts.ts';

const faces = 'URFDLB';
const invalid = { code: 'INVALID_COLORS', error: 'Cần 54 ô, 9 ô mỗi màu và đúng màu tâm ở cả sáu mặt.' };

function validFacelets(facelets: unknown): facelets is string {
  if (typeof facelets !== 'string' || !/^[URFDLB]{54}$/.test(facelets) || facelets.length !== 54) return false;
  return [...faces].every((face, i) => facelets[i * 9 + 4] === face && facelets.split(face).length === 10);
}

export function createRubikRouter(authenticate: RequestHandler, solve: SolveCube, pool?: Pool) {
  const router = express.Router();
  const limit = rateLimit({
    windowMs: 60_000,
    limit: 10,
    standardHeaders: 'draft-8',
    legacyHeaders: false,
    keyGenerator: (_request, response) => (response.locals.user as UserProfile).id,
    message: { code: 'RATE_LIMIT', error: 'Bạn đã gửi nhiều yêu cầu giải. Hãy thử lại sau một phút.' },
  });

  router.post('/solve', authenticate, limit, express.json({ limit: '1kb' }), async (request, response) => {
    response.set('Cache-Control', 'no-store');
    const body: unknown = request.body;
    if (typeof body !== 'object' || body === null || Array.isArray(body) ||
        Object.keys(body).length !== 1 || !('facelets' in body) || !validFacelets(body.facelets)) {
      return response.status(400).json(invalid);
    }
    const { moves, durationMs } = await solve(body.facelets);
    response.set('Server-Timing', `cube;dur=${durationMs.toFixed(2)}`);
    return response.json({ moves, moveCount: moves.length });
  });

  if (pool) {
    const ranked = express.Router();
    ranked.use(authenticate, (_request, response, next) => {
      response.set('Cache-Control', 'no-store');
      next();
    });
    const json = express.json({ limit: '1kb' });
    ranked.param('sessionId', (_request, _response, next, value: string) => {
      next(isSessionId(value) ? undefined : new RankedRequestError(400, 'Mã ván Rubik không hợp lệ.'));
    });
    const startLimit = rateLimit({
      windowMs: 60_000,
      limit: 10,
      standardHeaders: 'draft-8',
      legacyHeaders: false,
      keyGenerator: (_request, response) => (response.locals.user as UserProfile).id,
      message: { error: 'Bạn đã mở nhiều ván Rubik. Hãy thử lại sau một phút.' },
    });
    ranked.post('/new', startLimit, async (_request, response) => {
      const user: UserProfile = response.locals.user;
      response.status(201).json(await startRankedCube(pool, user.id));
    });
    ranked.get('/:sessionId', async (request, response) => {
      const user: UserProfile = response.locals.user;
      response.json(await readRankedCube(pool, user.id, request.params.sessionId));
    });
    ranked.post<{ sessionId: string }>('/:sessionId/move', json, async (request, response) => {
      const user: UserProfile = response.locals.user;
      const { moveNo, move } = request.body ?? {};
      if (!Number.isInteger(moveNo) || moveNo < 1 || moveNo > 0xFFFFFFFF || typeof move !== 'string') {
        throw new RankedRequestError(400, 'Dữ liệu nước Rubik không hợp lệ.');
      }
      response.json(await moveRankedCube(pool, user.id, request.params.sessionId, moveNo, move));
    });
    ranked.post<{ sessionId: string }>('/:sessionId/hint', limit, json, async (request, response) => {
      const user: UserProfile = response.locals.user;
      const { moveNo } = request.body ?? {};
      if (!Number.isInteger(moveNo) || moveNo < 0 || moveNo > 0xFFFFFFFF) {
        throw new RankedRequestError(400, 'Số thứ tự nước Rubik không hợp lệ.');
      }
      response.json(await hintRankedCube(pool, user.id, request.params.sessionId, moveNo, solve));
    });
    router.use('/ranked', ranked);
  }

  const handleError: ErrorRequestHandler = (failure: unknown, _request, response, next) => {
    if (response.headersSent) return next(failure);
    if (failure instanceof RankedRequestError) {
      return response.status(failure.status).json({ error: failure.message });
    }
    if (failure instanceof CubeSolveError) {
      const status = failure.code === 'UNSOLVABLE_STATE' ? 400 : failure.code === 'SOLVER_TIMEOUT' ? 504 : 503;
      return response.status(status).json({ code: failure.code, error: failure.message });
    }
    if (typeof failure === 'object' && failure !== null && 'status' in failure &&
        (failure.status === 400 || failure.status === 413 || failure.status === 415)) {
      return response.status(failure.status).json(invalid);
    }
    console.error('Cube endpoint failed:', failure);
    return response.status(500).json({ code: 'SOLVER_UNAVAILABLE', error: 'Bộ giải đang gặp lỗi. Hãy thử lại.' });
  };
  router.use(handleError);
  return router;
}
