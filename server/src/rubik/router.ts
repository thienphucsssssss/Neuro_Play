import express from 'express';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import { rateLimit } from 'express-rate-limit';
import type { UserProfile } from '../auth/live-session.ts';
import { CubeSolveError } from './contracts.ts';
import type { SolveCube } from './contracts.ts';

const faces = 'URFDLB';
const invalid = { code: 'INVALID_COLORS', error: 'Cần 54 ô, 9 ô mỗi màu và đúng màu tâm ở cả sáu mặt.' };

function validFacelets(facelets: unknown): facelets is string {
  if (typeof facelets !== 'string' || !/^[URFDLB]{54}$/.test(facelets) || facelets.length !== 54) return false;
  return [...faces].every((face, i) => facelets[i * 9 + 4] === face && facelets.split(face).length === 10);
}

export function createRubikRouter(authenticate: RequestHandler, solve: SolveCube) {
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

  const handleError: ErrorRequestHandler = (failure: unknown, _request, response, next) => {
    if (response.headersSent) return next(failure);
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
