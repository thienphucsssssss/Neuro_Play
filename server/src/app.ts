import express from 'express';
import type { Pool } from 'mysql2/promise';
import { requireLiveSession } from './auth/live-session.ts';
import { createAuthRouter } from './auth/router.ts';
import { createTokens } from './auth/tokens.ts';
import type { JwtSecrets } from './config/env.ts';
import { createSudokuRouter } from './sudoku/router.ts';
import type { makeSudokuCoach } from './sudoku/coach.ts';
import { createRankedRouter } from './ranked/router.ts';
import { createScoresRouter } from './scores/router.ts';
import { createFriendsRouter } from './friends/router.ts';
import { createRubikRouter } from './rubik/router.ts';
import type { SolveCube } from './rubik/contracts.ts';
import { createMatchesRouter } from './matches/router.ts';
import type { MatchStore } from './matches/store.ts';
import { createChatRouter } from './chat/router.ts';
import type { ChatStore } from './chat/store.ts';
import { createPracticeRouter } from './progress/router.ts';
import { createRewardsRouter } from './rewards/router.ts';
import { createProfileRouter } from './profile/router.ts';
import { createBadgesRouter } from './badges/router.ts';

interface AuthOptions {
  pool: Pool;
  jwtSecrets: JwtSecrets;
  accessTokenTtlSeconds?: number;
  solveCube?: SolveCube;
  matches?: MatchStore;
  chat?: ChatStore;
  coach?: ReturnType<typeof makeSudokuCoach>;
}

export function createApp(auth?: AuthOptions) {
  const app = express();

  app.get('/health', (_request, response) => {
    response.json({ status: 'ok' });
  });

  if (auth) {
    const tokens = createTokens(auth.jwtSecrets, auth.accessTokenTtlSeconds);
    const authenticate = requireLiveSession(auth.pool, tokens);
    app.use('/api/auth', createAuthRouter(auth.pool, tokens, authenticate));
    app.use('/api/practice', createPracticeRouter(auth.pool, authenticate));
    app.use('/api/profile', createProfileRouter(auth.pool, authenticate));
    app.use('/api/badges', createBadgesRouter(auth.pool, authenticate));
    app.use('/api/rewards', createRewardsRouter(auth.pool, authenticate));
    app.use('/api/games/sudoku', createSudokuRouter(auth.pool, authenticate, undefined, auth.coach));
    app.use('/api/games/puzzle', createRankedRouter(auth.pool, authenticate, 'puzzle'));
    app.use('/api/games/caro', createRankedRouter(auth.pool, authenticate, 'caro'));
    if (auth.solveCube) app.use('/api/games/rubik', createRubikRouter(authenticate, auth.solveCube, auth.pool));
    if (auth.matches) app.use('/api/matches', createMatchesRouter(auth.matches, authenticate));
    if (auth.chat) app.use('/api/chat', createChatRouter(auth.chat, authenticate));
    app.use('/api/friends', createFriendsRouter(auth.pool, authenticate));
    app.use('/api', createScoresRouter(auth.pool, authenticate));
  }

  return app;
}
