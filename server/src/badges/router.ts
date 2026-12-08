import express from 'express';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import type { Pool } from 'mysql2/promise';
import type { UserProfile } from '../auth/live-session.ts';
import { record } from '../chat/input.ts';
import {
  BadgeRequestError, claimBadgeReward, equipBadgeFrame, refreshBadgeAccount, replaceBadgeShowcase, updateBadgePresentation,
} from './service.ts';
import { enabledBadgeById } from './showcase.ts';

const invalid = { error: 'Yêu cầu huy hiệu không hợp lệ.' };
const eventIdFormat = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

function eventIdFrom(body: unknown) {
  return record(body) && typeof body.eventId === 'string' && eventIdFormat.test(body.eventId)
    ? body.eventId : null;
}

function onlyFields(body: unknown, names: readonly string[]) {
  return record(body) && Object.keys(body).length === names.length && names.every((name) => Object.hasOwn(body, name));
}

export function createBadgesRouter(pool: Pool, authenticate: RequestHandler) {
  const router = express.Router();
  router.use((_request, response, next) => {
    response.set('Cache-Control', 'no-store');
    next();
  }, authenticate, express.json({ limit: '1kb' }));

  router.get('/me', async (_request, response) => {
    const user: UserProfile = response.locals.user;
    return response.json(await refreshBadgeAccount(pool, user.id));
  });

  router.put('/me/showcase', async (request, response) => {
    const badgeIds: unknown = request.body?.badgeIds;
    if (!onlyFields(request.body, ['badgeIds']) || !Array.isArray(badgeIds) || badgeIds.length > 3 ||
      !badgeIds.every((id): id is string => typeof id === 'string' && enabledBadgeById.has(id)) ||
      new Set(badgeIds).size !== badgeIds.length) {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    return response.json(await replaceBadgeShowcase(pool, user.id, badgeIds));
  });

  router.post('/me/claims', async (request, response) => {
    const eventId = eventIdFrom(request.body);
    if (!eventId || !onlyFields(request.body, ['eventId'])) return response.status(400).json(invalid);
    const user: UserProfile = response.locals.user;
    return response.json(await claimBadgeReward(pool, user.id, eventId));
  });

  router.post('/me/presentations', async (request, response) => {
    const eventId = eventIdFrom(request.body);
    const action: unknown = request.body?.action;
    if (!eventId || !onlyFields(request.body, ['eventId', 'action']) || (action !== 'deferClaim' && action !== 'ackBackfill')) {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    await updateBadgePresentation(pool, user.id, eventId, action);
    return response.status(204).end();
  });

  router.patch('/me/frame', async (request, response) => {
    const badgeId: unknown = request.body?.badgeId;
    if (!onlyFields(request.body, ['badgeId']) || (badgeId !== null && (typeof badgeId !== 'string' || !enabledBadgeById.has(badgeId)))) {
      return response.status(400).json(invalid);
    }
    const user: UserProfile = response.locals.user;
    return response.json(await equipBadgeFrame(pool, user.id, badgeId));
  });

  const handleError: ErrorRequestHandler = (error: unknown, _request, response, next) => {
    if (response.headersSent) return next(error);
    if (error instanceof BadgeRequestError) return response.status(error.status).json({ error: error.message });
    if (error instanceof Error && 'status' in error && (error.status === 400 || error.status === 413)) {
      return response.status(400).json(invalid);
    }
    console.error('Badge HTTP request failed.', error);
    return response.status(500).json({ error: 'Không thể đồng bộ huy hiệu. Hãy thử lại.' });
  };
  router.use(handleError);
  return router;
}
