import express from 'express';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import { rateLimit } from 'express-rate-limit';
import type { UserProfile } from '../auth/live-session.ts';
import { ChatError, record, seqNumber, validId } from './input.ts';
import type { ChatStore } from './store.ts';

function readSequence(value: unknown) {
  if (value === undefined) return undefined;
  if (typeof value === 'string' && /^\d{1,10}$/.test(value) && seqNumber(Number(value))) return Number(value);
  throw new ChatError(400, 'Con trỏ tin nhắn không hợp lệ.');
}

export function createChatRouter(store: ChatStore, authenticate: RequestHandler) {
  const router = express.Router();
  const json = express.json({ limit: '2kb' });
  router.use((_request, response, next) => {
    response.set('Cache-Control', 'no-store');
    next();
  }, authenticate);

  router.get('/conversations', async (request, response) => {
    const user: UserProfile = response.locals.user;
    const value = request.query.cursor;
    let cursor: { activity: number; id: string } | undefined;
    if (value !== undefined) {
      const match = typeof value === 'string' && /^(\d{1,15}):([1-9]\d{0,19})$/.exec(value);
      if (!match || !validId(match[2])) throw new ChatError(400, 'Con trỏ hộp thư không hợp lệ.');
      cursor = { activity: Number(match[1]), id: match[2] };
    }
    response.json(await store.inbox(user.id, cursor));
  });
  router.post('/conversations', rateLimit({
    windowMs: 60_000, limit: 30,
    keyGenerator: (_request, response) => (response.locals.user as UserProfile).id,
    message: { error: 'Bạn đang mở cuộc trò chuyện quá nhanh. Hãy thử lại sau.' },
  }), json, async (request, response) => {
    const body: unknown = request.body;
    const username = record(body) && typeof body.username === 'string' ? body.username.trim() : '';
    if (!/^[a-zA-Z0-9_]{3,32}$/.test(username)) throw new ChatError(400, 'Nhập tên tài khoản hợp lệ.');
    const user: UserProfile = response.locals.user;
    response.json(await store.open(user.id, username.toLowerCase()));
  });
  router.get('/conversations/:id/messages', async (request, response) => {
    const { id } = request.params;
    const before = readSequence(request.query.before);
    const after = readSequence(request.query.after);
    if (!validId(id) || before === 0 || (before !== undefined && after !== undefined)) {
      throw new ChatError(400, 'Yêu cầu lịch sử không hợp lệ.');
    }
    const user: UserProfile = response.locals.user;
    response.json(await store.history(user.id, id, before, after));
  });
  router.post('/conversations/:id/read', json, async (request, response) => {
    const { id } = request.params;
    const body: unknown = request.body;
    if (!validId(id) || !record(body) || !seqNumber(body.through)) {
      throw new ChatError(400, 'Mốc đã đọc không hợp lệ.');
    }
    const user: UserProfile = response.locals.user;
    response.json(await store.read(user.id, id, body.through));
  });

  const handleError: ErrorRequestHandler = (error: unknown, _request, response, next) => {
    if (response.headersSent) return next(error);
    if (error instanceof ChatError) return response.status(error.status).json({ error: error.message });
    if (error instanceof Error && 'status' in error && (error.status === 400 || error.status === 413)) {
      return response.status(error.status).json({ error: 'Dữ liệu yêu cầu không hợp lệ.' });
    }
    console.error('Chat HTTP request failed.');
    return response.status(500).json({ error: 'Máy chủ chưa xử lý được tin nhắn. Hãy thử lại.' });
  };
  router.use(handleError);
  return router;
}
