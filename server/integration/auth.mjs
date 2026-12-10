import assert from 'node:assert/strict';
import { createHash, randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { setTimeout as delay } from 'node:timers/promises';
import { after, before, test } from 'node:test';
import bcrypt from 'bcrypt';
import express from 'express';
import jwt from 'jsonwebtoken';
import { createPool } from 'mysql2/promise';
import { encode } from 'jpeg-js';
import { createApp } from '../src/app.ts';
import { requireLiveSession } from '../src/auth/live-session.ts';
import { createTokens } from '../src/auth/tokens.ts';
import { generateSudoku } from '../src/sudoku/generator.ts';
import { createSudokuRouter } from '../src/sudoku/router.ts';
import { makeSudokuCoach, validateCoachStep } from '../src/sudoku/coach.ts';
import { createRubikSolver } from '../src/rubik/solver.ts';
import { periodStart } from '../src/scores/query.ts';
import { close, serve } from '../test-support/http.mjs';

const {
  AUTH_TEST_DB_HOST = '127.0.0.1',
  AUTH_TEST_DB_PORT = '3307',
  AUTH_TEST_DB_NAME,
  AUTH_TEST_DB_USER,
  AUTH_TEST_DB_PASSWORD,
  DB_NAME,
} = process.env;

assert.match(AUTH_TEST_DB_NAME ?? '', /^[A-Za-z0-9_]+_test$/,
  'Set AUTH_TEST_DB_NAME to a dedicated MySQL schema ending in _test.');
assert.notEqual(AUTH_TEST_DB_NAME.toLowerCase(), DB_NAME?.toLowerCase());
assert.ok(AUTH_TEST_DB_USER && AUTH_TEST_DB_PASSWORD,
  'Set AUTH_TEST_DB_USER and AUTH_TEST_DB_PASSWORD.');

const pool = createPool({
  host: AUTH_TEST_DB_HOST,
  port: Number(AUTH_TEST_DB_PORT),
  database: AUTH_TEST_DB_NAME,
  user: AUTH_TEST_DB_USER,
  password: AUTH_TEST_DB_PASSWORD,
  multipleStatements: true,
  timezone: 'Z',
  supportBigNumbers: true,
  bigNumberStrings: true,
});
const jwtSecrets = { access: randomBytes(32), refresh: randomBytes(32) };
const prefix = `t${randomBytes(8).toString('hex')}`;
let fixtureNumber = 0;
let schemaReady = false;

before(async () => {
  for (const file of [
    '001_initial.sql', '002_auth_sessions.sql', '003_sudoku_progress.sql',
    '004_ranked_games.sql', '005_realtime_matches.sql', '006_direct_chat.sql',
    '007_reward_events.sql', '008_caro_turns.sql', '009_rubik_ranked.sql',
    '010_friendships.sql', '011_caro_elo.sql', '012_profile_preferences.sql',
    '013_badges.sql', '014_badge_catalog_activation.sql', '015_badge_showcase.sql',
  ]) {
    const sql = await readFile(new URL(`../sql/${file}`, import.meta.url), 'utf8');
    await pool.query(sql);
  }
  schemaReady = true;
});

after(async () => {
  try {
    if (schemaReady) {
      await pool.execute(
        'DELETE scores FROM scores JOIN users ON users.id = scores.user_id WHERE users.username LIKE ?',
        [`${prefix}%`],
      );
      await pool.execute(
        'DELETE game_sessions FROM game_sessions JOIN users ON users.id = game_sessions.user_id WHERE users.username LIKE ?',
        [`${prefix}%`],
      );
      await pool.execute('DELETE FROM users WHERE username LIKE ?', [`${prefix}%`]);
    }
  } finally {
    await pool.end();
  }
});

async function startApi(context, app = createApp({ pool, jwtSecrets })) {
  const { server, request } = await serve(app);
  context.after(() => close(server));
  const auth = (endpoint, options) => request(`/api/auth/${endpoint}`, options);
  return { request, auth };
}

test('practice progress is account scoped and reads only committed, completed rounds', async (context) => {
  const { request, auth } = await startApi(context);
  const player = credentials();
  const other = credentials();
  const playerUser = await register(auth, player);
  await register(auth, other);
  const first = await login(auth, player);
  const second = await login(auth, other);
  const path = '/api/practice/progress';
  assert.equal((await request(path)).status, 401);
  const read = async (tokens) => {
    const result = await request(path, { accessToken: tokens.accessToken });
    assert.equal(result.status, 200);
    assert.equal(result.headers.get('cache-control'), 'no-store');
    return result.json();
  };
  const connection = await pool.getConnection();
  try {
    await connection.beginTransaction();
    for (const game of ['sudoku', 'puzzle', 'caro']) {
      const [[{ id }]] = await connection.execute('SELECT id FROM games WHERE code = ?', [game]);
      const status = game === 'caro' ? 'active' : 'completed';
      const [row] = await connection.execute(
        `INSERT INTO game_sessions (user_id, game_id, difficulty, status, finished_at)
         VALUES (?, ?, 'easy', ?, CURRENT_TIMESTAMP(3))`, [playerUser.id, id, status]);
      if (game !== 'puzzle') {
        await connection.execute(
          `INSERT INTO scores (session_id, user_id, game_id, difficulty, score, duration_sec, mistakes)
           VALUES (?, ?, ?, 'easy', ?, 0, 0)`, [row.insertId, playerUser.id, id, game === 'caro' ? 999 : 450]);
      }
    }
    const uncommitted = await read(first);
    assert.deepEqual(uncommitted.tasks.map(task => task.completed), [0, 0]);
    assert.deepEqual(uncommitted.weekPlayedDates, []);
    await connection.commit();
    const [own, separate] = await Promise.all([read(first), read(second)]);
    assert.deepEqual(own.tasks.map(task => task.completed), [1, 0]);
    assert.equal(own.streak, 1);
    assert.deepEqual(own.weekPlayedDates, [own.localDate]);
    assert.equal(own.badges[0].earnedOn, own.localDate);
    assert.deepEqual(separate.tasks.map(task => task.completed), [0, 0]);
    assert.equal(separate.streak, 0);
    assert.deepEqual(separate.weekPlayedDates, []);
    const getHistory = async (tokens) => (await request('/api/scores/me', { accessToken: tokens.accessToken })).json();
    const [ownScores, otherScores] = await Promise.all([getHistory(first), getHistory(second)]);
    assert.equal(ownScores.stats.find(stat => stat.game === 'sudoku').totalScore, 450);
    assert.equal(ownScores.stats.find(stat => stat.game === 'sudoku').latestDifficulty, 'easy');
    assert.equal(ownScores.stats.find(stat => stat.game === 'caro').totalScore, 0);
    assert.equal(ownScores.stats.find(stat => stat.game === 'caro').latestDifficulty, null);
    assert.ok(otherScores.stats.every(stat => stat.totalScore === 0));
  } finally {
    await connection.rollback();
    connection.release();
  }
});

test('profile edits and goal synchronize across sessions, and weekly stats exclude old rounds', async (context) => {
  const { request, auth } = await startApi(context);
  const player = credentials();
  const owner = await register(auth, player);
  const first = await login(auth, player);
  const second = await login(auth, player);
  const outsider = credentials();
  await register(auth, outsider);
  const third = await login(auth, outsider);
  const path = '/api/profile/me';
  const read = (token) => request(path, { accessToken: token.accessToken });
  const patch = (token, body) => request(path, { method: 'PATCH', accessToken: token.accessToken, body });
  assert.equal((await request(path)).status, 401);
  assert.equal((await read(first)).headers.get('cache-control'), 'no-store');
  const initial = await (await read(first)).json();
  assert.equal(initial.weeklyGoal, null);
  assert.equal(initial.practiceSeconds, 0);
  assert.equal(initial.weeklyPracticeSeconds, 0);
  assert.deepEqual(initial.roundsByDay, Array(7).fill(0));
  assert.deepEqual(initial.avatar, { kind: 'default' });
  assert.ok(Number.isFinite(Date.parse(initial.joinedAt)));

  const now = Date.now();
  const monday = periodStart('week', now);
  await seedSudokuScore(owner.id, 'easy', monday - 1000, 250, 35);
  await seedSudokuScore(owner.id, 'medium', monday, 300, 40);
  const saved = await patch(first, {
    displayName: '  Minh Nhật  ', avatar: { kind: 'character', id: 'robot' }, weeklyGoal: 8,
  });
  assert.equal(saved.status, 200);
  const synced = await (await read(second)).json();
  assert.equal(synced.displayName, 'Minh Nhật');
  assert.equal(synced.weeklyGoal, 8);
  assert.deepEqual(synced.avatar, { kind: 'character', id: 'robot' });
  assert.deepEqual(synced.roundsByDay, [1, 0, 0, 0, 0, 0, 0]);
  assert.equal(synced.practiceSeconds, 75);
  assert.equal(synced.weeklyPracticeSeconds, 40);
  assert.equal(synced.weekStart, new Date(monday).toISOString());
  assert.equal(Date.parse(synced.nextWeekAt), monday + 7 * 86400000);
  assert.equal((await (await auth('me', { accessToken: second.accessToken })).json()).user.displayName, 'Minh Nhật');

  const jpeg = encode({ width: 256, height: 256, data: Buffer.alloc(256 * 256 * 4, 128), comments: ['private metadata'] }, 80).data;
  const [photo, privacy] = await Promise.all([
    patch(first, { avatar: { kind: 'photo', jpeg: jpeg.toString('base64') } }),
    patch(second, { shareEnabled: false }),
  ]);
  assert.equal(photo.status, 200);
  assert.equal(privacy.status, 200);
  const updated = await (await read(first)).json();
  assert.equal(updated.avatar.kind, 'photo');
  assert.equal(Buffer.from(updated.avatar.jpeg, 'base64').includes('private metadata'), false);
  assert.equal(updated.shareEnabled, false);
  assert.equal(updated.weeklyGoal, 8);
  assert.deepEqual(updated.roundsByDay, synced.roundsByDay);

  assert.equal((await patch(first, { avatar: { kind: 'photo', jpeg: 'YWJj' } })).status, 400);
  assert.equal((await patch(first, { weeklyGoal: 0 })).status, 400);
  assert.equal((await patch(first, { id: owner.id, displayName: 'Sai' })).status, 400);
  const separate = await (await read(third)).json();
  assert.notEqual(separate.displayName, 'Minh Nhật');
  assert.deepEqual(separate.avatar, { kind: 'default' });
  assert.deepEqual(separate.roundsByDay, Array(7).fill(0));
  assert.equal(separate.weeklyGoal, null);
  assert.equal(separate.shareEnabled, true);
  assert.equal((await patch(second, { avatar: { kind: 'default' } })).status, 200);
  assert.deepEqual((await (await read(first)).json()).avatar, { kind: 'default' });
});

async function authApi(context) {
  const { auth } = await startApi(context);
  return auth;
}

function credentials(overrides = {}) {
  const username = `${prefix}${++fixtureNumber}`;
  return {
    username,
    email: `${username}@example.test`,
    password: '  Cà phê sữa đẹp  ',
    ...overrides,
  };
}

async function register(api, body) {
  const response = await api('register', { body });
  assert.equal(response.status, 201);
  const { user } = await response.json();
  return user;
}

async function login(api, body, identifier = body.username) {
  const response = await api('login', { body: { identifier, password: body.password } });
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('cache-control'), 'no-store');
  const tokens = await response.json();
  assert.deepEqual(Object.keys(tokens).sort(), ['accessToken', 'refreshToken']);
  assert.equal(typeof tokens.accessToken, 'string');
  assert.equal(typeof tokens.refreshToken, 'string');
  return tokens;
}

test('ranked Rubik records one score, charges one hint per position and lists the result', async (context) => {
  let suggested;
  const solveCube = async () => ({ moves: [suggested], durationMs: 0 });
  const { auth, request } = await startApi(context, createApp({ pool, jwtSecrets, solveCube }));
  const account = credentials();
  const user = await register(auth, account);
  const { accessToken } = await login(auth, account);
  const other = credentials();
  await register(auth, other);
  const otherToken = (await login(auth, other)).accessToken;
  const root = '/api/games/rubik/ranked';
  assert.equal((await request(root + '/new', { body: {} })).status, 401);
  const created = await request(root + '/new', { body: {}, accessToken });
  assert.equal(created.status, 201);
  const initial = await created.json();
  const route = root + '/' + initial.sessionId;
  assert.equal((await request(route, { accessToken: otherToken })).status, 404);
  assert.equal((await request(route + '/move', { body: { moveNo: 2, move: 'U' }, accessToken })).status, 409);

  const slice = { moveNo: 1, move: 'M' };
  const first = await request(route + '/move', { body: slice, accessToken });
  assert.equal(first.status, 200);
  const moved = await first.json();
  assert.equal(moved.moveNo, 1);
  assert.notEqual(moved.facelets, initial.facelets);
  const replay = await request(route + '/move', { body: slice, accessToken });
  assert.equal(replay.status, 200);
  assert.equal((await replay.json()).moveNo, 1);
  const reverse = await request(route + '/move', {
    body: { moveNo: 2, move: "M'" }, accessToken,
  });
  assert.equal(reverse.status, 200);
  const restored = await reverse.json();
  assert.equal(restored.facelets, initial.facelets);
  assert.equal(restored.moveNo, 2);

  const [[{ seed }]] = await pool.execute('SELECT seed FROM game_sessions WHERE id = ?', [initial.sessionId]);
  const solution = seed.split(' ').reverse().map(move => move.endsWith('2')
    ? move : move.endsWith("'") ? move[0] : move + "'");
  [suggested] = solution;
  const hints = await Promise.all([1, 2].map(async () =>
    (await request(route + '/hint', { body: { moveNo: restored.moveNo }, accessToken })).json()));
  assert.ok(hints.every(hint => hint.hintsUsed === 1 && hint.hintMove === suggested));

  let state = restored;
  for (const move of solution) {
    if (state.result) break;
    const body = { moveNo: state.moveNo + 1, move };
    const responses = await Promise.all([1, 2].map(() => request(route + '/move', { body, accessToken })));
    assert.ok(responses.every(response => response.status === 200));
    state = await responses[0].json();
    assert.deepEqual((await responses[1].json()).result, state.result);
  }
  assert.ok(state.result);
  const { score, durationSec, moveCount, hintsUsed } = state.result;
  assert.equal(hintsUsed, 1);
  assert.equal(score, Math.max(0, 1000 - durationSec - 5 * moveCount - 40));
  const [rows] = await pool.execute('SELECT score, duration_sec AS durationSec FROM scores WHERE session_id = ? AND user_id = ?',
    [initial.sessionId, user.id]);
  assert.deepEqual(rows, [{ score, durationSec }]);
  const history = await (await request('/api/scores/me?game=rubik', { accessToken })).json();
  assert.equal(history.entries[0].moveCount, moveCount);
  const ranking = await (await request('/api/leaderboard?game=rubik&difficulty=medium&period=week', { accessToken })).json();
  assert.equal(ranking.me.score, score);
});

test('Rubik endpoint uses live JWT sessions and returns no moves for a solved cube', async (context) => {
  const cube = createRubikSolver();
  context.after(() => cube.close());
  const { auth, request } = await startApi(context, createApp({ pool, jwtSecrets, solveCube: cube.solve }));
  const account = credentials();
  await register(auth, account);
  const tokens = await login(auth, account);
  const path = '/api/games/rubik/solve';
  const body = { facelets: 'UUUUUUUUURRRRRRRRRFFFFFFFFFDDDDDDDDDLLLLLLLLLBBBBBBBBB' };
  assert.equal((await request(path, { body })).status, 401);
  const response = await request(path, { body, accessToken: tokens.accessToken });
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { moves: [], moveCount: 0 });
  assert.equal((await auth('logout', { body: { refreshToken: tokens.refreshToken } })).status, 204);
  assert.equal((await request(path, { body, accessToken: tokens.accessToken })).status, 401);
});

test('register normalizes identity, returns the profile and rejects both duplicate keys', async (context) => {
  const api = await authApi(context);
  const account = credentials();
  const user = await register(api, {
    ...account,
    username: ` ${account.username.toUpperCase()} `,
    email: ` ${account.email.toUpperCase()} `,
    displayName: '  Người Chơi  ',
  });

  assert.match(user.id, /^[1-9][0-9]*$/);
  assert.deepEqual(user, {
    id: user.id,
    username: account.username,
    email: account.email,
    displayName: 'Người Chơi',
    avatarUrl: null,
    elo: 1000,
  });

  for (const duplicate of [credentials({ username: account.username }), credentials({ email: account.email })]) {
    const response = await api('register', { body: duplicate });
    assert.equal(response.status, 409);
    assert.deepEqual(Object.keys(await response.json()), ['error']);
  }

  const [[stored]] = await pool.execute('SELECT password_hash FROM users WHERE id = ?', [user.id]);
  assert.equal(bcrypt.getRounds(stored.password_hash), 12);
  assert.equal(await bcrypt.compare(account.password, stored.password_hash), true);
});

test('login accepts normalized username and email and returns a new session each time', async (context) => {
  const api = await authApi(context);
  const account = credentials();
  const user = await register(api, account);
  assert.equal(user.displayName, account.username);

  const first = await login(api, account, ` ${account.username.toUpperCase()} `);
  const second = await login(api, account, ` ${account.email.toUpperCase()} `);
  const access = jwt.decode(first.accessToken);
  const refresh = jwt.decode(first.refreshToken);
  assert.notEqual(refresh.sid, jwt.decode(second.refreshToken).sid);
  assert.equal(access.exp - access.iat, 15 * 60);
  assert.equal(refresh.exp - refresh.iat, 30 * 24 * 60 * 60);

  const [[session]] = await pool.execute('SELECT refresh_token_hash FROM auth_sessions WHERE id = ?', [refresh.sid]);
  assert.deepEqual(session.refresh_token_hash, createHash('sha256').update(first.refreshToken).digest());

  const me = await api('me', { accessToken: first.accessToken });
  assert.equal(me.status, 200);
  assert.deepEqual(await me.json(), { user });

  const invalid = await api('login', { body: { identifier: account.email, password: 'another long password' } });
  const missing = await api('login', { body: { identifier: 'nobody@example.test', password: account.password } });
  assert.equal(invalid.status, 401);
  assert.equal(missing.status, 401);
  assert.deepEqual(await invalid.json(), await missing.json());
});

test('register and login enforce the Unicode character minimum and UTF-8 byte cap', async (context) => {
  const api = await authApi(context);
  const account = credentials({ password: '🍀'.repeat(18) });

  for (const password of ['🍀'.repeat(14), '🍀'.repeat(19)]) {
    const response = await api('register', { body: { ...account, password } });
    assert.equal(response.status, 400);
    await response.json();
  }

  await register(api, account);
  await login(api, account);
  const truncated = await api('login', {
    body: { identifier: account.username, password: `${account.password}x` },
  });
  assert.equal(truncated.status, 400);
});

test('protected routes reject expired or wrong-type JWTs and expired database sessions', async (context) => {
  const api = await authApi(context);
  const account = credentials();
  await register(api, account);
  const tokens = await login(api, account);
  const access = jwt.decode(tokens.accessToken);
  const refresh = jwt.decode(tokens.refreshToken);

  for (const payload of [
    { ...access, exp: access.iat - 1 },
    { ...access, exp: undefined },
    { ...access, iss: 'wrong-issuer' },
    { ...access, aud: refresh.aud },
    { ...access, use: 'refresh' },
    { ...access, sid: undefined },
    { ...access, sub: undefined },
    { ...access, jti: undefined },
  ]) {
    const claims = Object.fromEntries(Object.entries(payload).filter(([, value]) => value !== undefined));
    const response = await api('me', { accessToken: jwt.sign(claims, jwtSecrets.access) });
    assert.equal(response.status, 401);
    await response.json();
  }

  const substitute = await api('me', { accessToken: tokens.refreshToken });
  assert.equal(substitute.status, 401);
  const unsupported = await api('me', { accessToken: jwt.sign(access, jwtSecrets.access, { algorithm: 'HS384' }) });
  assert.equal(unsupported.status, 401);

  const wrongType = await api('refresh', { body: { refreshToken: tokens.accessToken } });
  assert.equal(wrongType.status, 401);
  const expired = jwt.sign({ ...refresh, exp: refresh.iat - 1 }, jwtSecrets.refresh);
  const expiredRefresh = await api('refresh', { body: { refreshToken: expired } });
  assert.equal(expiredRefresh.status, 401);

  await pool.execute('UPDATE auth_sessions SET expires_at = UTC_TIMESTAMP(3) - INTERVAL 1 SECOND WHERE id = ?',
    [refresh.sid]);
  const expiredSession = await api('me', { accessToken: tokens.accessToken });
  assert.equal(expiredSession.status, 401);
  const expiredDatabaseRefresh = await api('refresh', { body: { refreshToken: tokens.refreshToken } });
  assert.equal(expiredDatabaseRefresh.status, 401);
});

test('refresh rotates the token at the same expiry and an old token revokes only its session', async (context) => {
  const api = await authApi(context);
  const account = credentials();
  await register(api, account);
  const first = await login(api, account);
  const separate = await login(api, account);

  const rotated = await api('refresh', { body: { refreshToken: first.refreshToken } });
  assert.equal(rotated.status, 200);
  const pair = await rotated.json();
  assert.deepEqual(Object.keys(pair).sort(), ['accessToken', 'refreshToken']);
  const oldClaims = jwt.decode(first.refreshToken);
  const newClaims = jwt.decode(pair.refreshToken);
  assert.equal(newClaims.exp, oldClaims.exp);
  assert.notEqual(newClaims.jti, oldClaims.jti);
  const valid = await api('me', { accessToken: pair.accessToken });
  assert.equal(valid.status, 200);

  const replay = await api('refresh', { body: { refreshToken: first.refreshToken } });
  assert.equal(replay.status, 401);
  const revokedAccess = await api('me', { accessToken: pair.accessToken });
  assert.equal(revokedAccess.status, 401);
  const revokedRefresh = await api('refresh', { body: { refreshToken: pair.refreshToken } });
  assert.equal(revokedRefresh.status, 401);
  const unaffected = await api('me', { accessToken: separate.accessToken });
  assert.equal(unaffected.status, 200);
});

test('concurrent refresh produces one rotation and commits replay revocation', async (context) => {
  const api = await authApi(context);
  const account = credentials();
  await register(api, account);
  const first = await login(api, account);

  const responses = await Promise.all([0, 1].map(() =>
    api('refresh', { body: { refreshToken: first.refreshToken } })));
  assert.deepEqual(responses.map((response) => response.status).sort(), [200, 401]);
  const pair = await responses.find((response) => response.ok).json();
  const access = await api('me', { accessToken: pair.accessToken });
  assert.equal(access.status, 401);
  const refresh = await api('refresh', { body: { refreshToken: pair.refreshToken } });
  assert.equal(refresh.status, 401);
});

test('logout with a previously rotated refresh token revokes only that session without access credentials', async (context) => {
  const api = await authApi(context);
  const account = credentials();
  await register(api, account);
  const first = await login(api, account);
  const separate = await login(api, account);
  const rotated = await api('refresh', { body: { refreshToken: first.refreshToken } });
  assert.equal(rotated.status, 200);
  const pair = await rotated.json();

  const wrongType = await api('logout', { body: { refreshToken: first.accessToken } });
  assert.equal(wrongType.status, 401);
  const logout = await api('logout', { body: { refreshToken: first.refreshToken } });
  assert.equal(logout.status, 204);
  assert.equal(await logout.text(), '');
  const revokedAccess = await api('me', { accessToken: pair.accessToken });
  assert.equal(revokedAccess.status, 401);
  const revokedRefresh = await api('refresh', { body: { refreshToken: pair.refreshToken } });
  assert.equal(revokedRefresh.status, 401);
  const unaffected = await api('refresh', { body: { refreshToken: separate.refreshToken } });
  assert.equal(unaffected.status, 200);
});

test('check-in is account-scoped and simultaneous requests award only once', async (context) => {
  const { request } = await startApi(context);
  const player = await rankedPlayer(context, request);
  const second = await rankedPlayer(context, request);
  const path = '/api/rewards';
  assert.equal((await request(path)).status, 401);
  const initialResponse = await player.call(path);
  assert.equal(initialResponse.status, 200);
  assert.equal(initialResponse.headers.get('cache-control'), 'no-store');
  const { localDate, balance, streak } = await initialResponse.json();
  assert.deepEqual([balance, streak], [0, 0]);
  const stale = await player.call(path + '/check-in', { localDate: '2000-01-01' });
  assert.equal(stale.status, 409);
  assert.equal((await stale.json()).status.localDate, localDate);
  const claims = await Promise.all([1, 2].map(() => player.call(path + '/check-in', { localDate })));
  for (const response of claims) assert.equal(response.status, 200);
  const states = await Promise.all(claims.map((response) => response.json()));
  assert.deepEqual(states.map((state) => state.claim.awarded).sort((a, b) => a - b), [0, 10]);
  for (const state of states) assert.deepEqual([state.balance, state.streak, state.claimedToday], [10, 1, true]);
  assert.equal((await (await second.call(path)).json()).balance, 0);
  const [rows] = await pool.execute('SELECT event_key, delta FROM reward_events WHERE user_id = ?', [player.user.id]);
  assert.deepEqual(rows, [{ event_key: `checkin:${localDate}`, delta: 10 }]);
});

test('check-in gives the day-three bonus and resets a broken streak without losing points', async (context) => {
  const { request } = await startApi(context);
  const continuing = await rankedPlayer(context, request);
  const returning = await rankedPlayer(context, request);
  const path = '/api/rewards';
  const { localDate } = await (await continuing.call(path)).json();
  const priorDate = (days) => new Date(Date.parse(localDate) - days * 86400000).toISOString().slice(0, 10);
  for (const [player, priorDays] of [[continuing, [2, 1]], [returning, [3, 2]]]) {
    for (const [index, days] of priorDays.entries()) {
      await pool.execute('INSERT INTO reward_events (user_id, event_key, delta, receipt) VALUES (?, ?, 10, ?)',
        [player.user.id, `checkin:${priorDate(days)}`, JSON.stringify({ streak: index + 1, bonusPoints: 0 })]);
    }
  }
  const [latest, restarted] = await Promise.all([continuing, returning].map(async (player) =>
    (await player.call(path + '/check-in', { localDate })).json()));
  assert.deepEqual([latest.streak, latest.balance, latest.claim.bonusPoints], [3, 45, 15]);
  assert.deepEqual([restarted.streak, restarted.balance, restarted.claim.bonusPoints], [1, 30, 0]);
});

function coachProof(puzzle) {
  for (const [targetCell, value] of puzzle.entries()) {
    if (value !== 0) continue;
    const row = Math.floor(targetCell / 9);
    const col = targetCell % 9;
    const seen = new Set(puzzle.filter((_, cell) => Math.floor(cell / 9) === row ||
      cell % 9 === col || Math.floor(cell / 27) === Math.floor(row / 3) && Math.floor(cell % 9 / 3) === Math.floor(col / 3)));
    const candidates = Array.from({ length: 9 }, (_, i) => i + 1).filter((i) => !seen.has(i));
    const step = { technique: candidates.length === 1 ? 'nakedSingle' : 'candidates', targetCell, candidates };
    assert.ok(validateCoachStep(puzzle, step));
    return step;
  }
  throw new Error('Generated Sudoku has no empty cells');
}

test('Sudoku Coach verifies ownership and proof, then charges once per revision', async (context) => {
  let calls = 0;
  const coach = makeSudokuCoach(async ({ choices }) => {
    calls++;
    return choices[1];
  });
  const { request, auth } = await startApi(context, createApp({ pool, jwtSecrets, coach }));
  const [owner, outsider] = [credentials(), credentials()];
  const user = await register(auth, owner);
  await register(auth, outsider);
  const { accessToken } = await login(auth, owner);
  const other = await login(auth, outsider);
  const { sessionId, puzzle } = await (await request('/api/games/sudoku/new', {
    accessToken, body: { difficulty: 'easy' },
  })).json();
  const found = coachProof(puzzle);
  const path = '/api/games/sudoku/coach';
  const body = { sessionId, moveNo: 0, ...found };
  assert.equal((await request(path, { body })).status, 401);
  assert.equal((await request(path, { body, accessToken: other.accessToken })).status, 404);
  assert.equal((await request(path, { body: { ...body, moveNo: 1 }, accessToken })).status, 409);
  assert.equal((await request(path, { body: { ...body, targetCell: puzzle.findIndex(Boolean) }, accessToken })).status, 422);
  const denied = await request(path, { body, accessToken });
  assert.equal(denied.status, 409);
  assert.equal((await denied.json()).code, 'insufficient_reward_points');
  const { localDate } = await (await request('/api/rewards', { accessToken })).json();
  assert.equal((await request('/api/rewards/check-in', { body: { localDate }, accessToken })).status, 200);
  const pair = await Promise.all([1, 2].map(async () => (await request(path, { body, accessToken })).json()));
  assert.deepEqual(pair.map((result) => result.charged).sort((a, b) => a - b), [0, 5]);
  for (const result of pair) assert.deepEqual([result.balance, result.hint.targetCell], [5, found.targetCell]);
  for (let count = 0; count < 5; count++) {
    const response = await request(path, { body, accessToken });
    assert.equal(response.status, 200);
    const result = await response.json();
    assert.deepEqual([result.source, result.charged, result.balance], ['ai', 0, 5]);
  }
  const [debits] = await pool.execute('SELECT event_key, delta FROM reward_events WHERE user_id = ? AND delta < 0', [user.id]);
  assert.deepEqual(debits, [{ event_key: `sudoku:${sessionId}:0`, delta: -5 }]);
  assert.equal(calls, 1);
  assert.equal((await request(path, { body, accessToken })).status, 429);
});

test('two Sudoku boards cannot spend the same last five points', async (context) => {
  const coach = makeSudokuCoach(async () => { throw new Error('Provider unavailable'); });
  const { request } = await startApi(context, createApp({ pool, jwtSecrets, coach }));
  const player = await rankedPlayer(context, request);
  const { localDate } = await (await player.call('/api/rewards')).json();
  await player.call('/api/rewards/check-in', { localDate });
  const games = await Promise.all([1, 2, 3].map(() => rankedNew(player.call, 'sudoku', { difficulty: 'easy' })));
  const hint = ({ sessionId, puzzle }) => player.call('/api/games/sudoku/coach', { sessionId, moveNo: 0, ...coachProof(puzzle) });
  const first = await (await hint(games[0])).json();
  assert.deepEqual([first.source, first.charged, first.balance], ['local', 5, 5]);
  const results = await Promise.all(games.slice(1).map(hint));
  assert.deepEqual(results.map((response) => response.status).sort(), [200, 409]);
  const accepted = await results.find((response) => response.ok).json();
  assert.deepEqual([accepted.source, accepted.charged, accepted.balance], ['local', 5, 0]);
  const replay = await (await hint(games[0])).json();
  assert.deepEqual([replay.source, replay.charged, replay.balance], ['local', 0, 0]);
  const [rows] = await pool.execute('SELECT delta FROM reward_events WHERE user_id = ? AND delta < 0', [player.user.id]);
  assert.deepEqual(rows.map((row) => row.delta), [-5, -5]);
});

test('Sudoku creates an active puzzle with its own authenticated user and a reproducible server seed', async (context) => {
  const { request, auth } = await startApi(context);
  const accounts = [credentials(), credentials()];
  const users = await Promise.all(accounts.map((account) => register(auth, account)));
  const tokens = await Promise.all(accounts.map((account) => login(auth, account)));
  const [[{ start }]] = await pool.query('SELECT UNIX_TIMESTAMP(CURRENT_TIMESTAMP(3)) AS start');

  const difficulties = ['easy', 'medium', 'hard'];
  const responses = await Promise.all(difficulties.map((difficulty, index) =>
    request('/api/games/sudoku/new', { body: { difficulty }, accessToken: tokens[index % tokens.length].accessToken })));
  for (const response of responses) assert.equal(response.status, 201);

  const payloads = await Promise.all(responses.map((response) => response.json()));
  assert.equal(new Set(payloads.map(({ sessionId }) => sessionId)).size, difficulties.length);
  for (const [index, payload] of payloads.entries()) {
    const difficulty = difficulties[index];
    assert.equal(responses[index].headers.get('cache-control'), 'no-store');
    assert.deepEqual(Object.keys(payload).sort(), ['difficulty', 'elapsedSec', 'puzzle', 'sessionId']);
    assert.match(payload.sessionId, /^[1-9][0-9]*$/);
    assert.equal(payload.difficulty, difficulty);
    assert.equal(payload.elapsedSec, 0);
    assert.equal(payload.puzzle.length, 81);
    assert.ok(payload.puzzle.every((digit) => Number.isInteger(digit) && digit >= 0 && digit <= 9));
    assert.equal(payload.puzzle.filter(Boolean).length, [42, 34, 28][index]);

    const [[session]] = await pool.execute(
      `SELECT CAST(game_sessions.user_id AS CHAR) AS userId, games.code, game_sessions.difficulty,
              game_sessions.seed, game_sessions.status, UNIX_TIMESTAMP(started_at) AS started,
              UNIX_TIMESTAMP(CURRENT_TIMESTAMP(3)) AS now, finished_at AS finishedAt
       FROM game_sessions JOIN games ON games.id = game_sessions.game_id
       WHERE game_sessions.id = CAST(? AS UNSIGNED)`, [payload.sessionId]);
    assert.equal(session.userId, users[index % users.length].id);
    assert.equal(session.code, 'sudoku');
    assert.equal(session.difficulty, difficulty);
    assert.equal(session.status, 'active');
    assert.equal(session.finishedAt, null);
    assert.ok(Number(session.started) >= Number(start));
    assert.ok(Number(session.started) <= Number(session.now));
    assert.match(session.seed, /^sudoku-v2:[a-f0-9]{32}$/);
    assert.deepEqual(generateSudoku(session.seed, difficulty).puzzle, payload.puzzle);

    const [[progress]] = await pool.execute(
      'SELECT board, mistakes, CAST(move_no AS CHAR) AS moveNo, solved_at AS solvedAt FROM sudoku_progress WHERE session_id = CAST(? AS UNSIGNED)',
      [payload.sessionId],
    );
    assert.deepEqual({ ...progress }, { board: payload.puzzle.join(''), mistakes: 0, moveNo: '0', solvedAt: null });
  }
});

test('Sudoku rejects missing, expired and wrong-type bearer tokens and expired or revoked MySQL sessions', async (context) => {
  const { request, auth } = await startApi(context);
  const account = credentials();
  const user = await register(auth, account);
  const first = await login(auth, account);
  const second = await login(auth, account);
  const claims = jwt.decode(first.accessToken);

  const assertUnauthorized = async (accessToken) => {
    for (const [endpoint, body] of [
      ['new', { difficulty: 'easy' }],
      ['move', { sessionId: '1', moveNo: 1, cellIndex: 0, value: 1 }],
      ['submit', { sessionId: '1', board: Array(81).fill(1) }],
    ]) {
      const response = await request(`/api/games/sudoku/${endpoint}`, { body, accessToken });
      assert.equal(response.status, 401, endpoint);
      assert.equal(response.headers.get('cache-control'), 'no-store');
      assert.deepEqual(Object.keys(await response.json()), ['error']);
    }
  };
  await assertUnauthorized(undefined);
  await assertUnauthorized('malformed');
  await assertUnauthorized(jwt.sign({ ...claims, exp: claims.iat - 1 }, jwtSecrets.access));
  await assertUnauthorized(first.refreshToken);

  await pool.execute('UPDATE auth_sessions SET expires_at = UTC_TIMESTAMP(3) - INTERVAL 1 SECOND WHERE id = ?',
    [claims.sid]);
  await assertUnauthorized(first.accessToken);

  const logout = await auth('logout', { body: { refreshToken: second.refreshToken } });
  assert.equal(logout.status, 204);
  await assertUnauthorized(second.accessToken);

  const [[{ total }]] = await pool.execute('SELECT COUNT(*) AS total FROM game_sessions WHERE user_id = ?', [user.id]);
  assert.equal(Number(total), 0);
});

test('Sudoku rejects malformed input and unsupported difficulty without creating sessions', async (context) => {
  const { request, auth } = await startApi(context);
  const account = credentials();
  const user = await register(auth, account);
  const { accessToken } = await login(auth, account);

  for (const body of ['', [], null, {}, '{broken json', { difficulty: 'expert' },
    { difficulty: 'EASY' }, { difficulty: 1 }, { difficulty: 'easy', userId: '1' }]) {
    const response = await request('/api/games/sudoku/new', { body, accessToken });
    assert.equal(response.status, 400, JSON.stringify(body));
    assert.deepEqual(Object.keys(await response.json()), ['error']);
  }

  const [[{ total }]] = await pool.execute('SELECT COUNT(*) AS total FROM game_sessions WHERE user_id = ?', [user.id]);
  assert.equal(Number(total), 0);
});

async function sudokuPlayer(context) {
  const { request, auth } = await startApi(context);
  const account = credentials();
  const user = await register(auth, account);
  const { accessToken } = await login(auth, account);
  const play = (endpoint, body) => request(`/api/games/sudoku/${endpoint}`, { body, accessToken });
  return { user, auth, request, play };
}

async function startPuzzle(play, difficulty) {
  const response = await play('new', { difficulty });
  assert.equal(response.status, 201);
  const { sessionId, puzzle } = await response.json();
  const [[{ seed }]] = await pool.execute(
    'SELECT seed FROM game_sessions WHERE id = CAST(? AS UNSIGNED)', [sessionId]);
  const { solution } = generateSudoku(seed, difficulty);
  return { sessionId, puzzle, solution };
}

async function sudokuError(response, status) {
  assert.equal(response.status, status);
  assert.deepEqual(Object.keys(await response.json()), ['error']);
}

test('Sudoku returns 503 without a session when generation exhausts its budget', async (context) => {
  const { auth } = await startApi(context);
  const account = credentials();
  const user = await register(auth, account);
  const { accessToken } = await login(auth, account);
  const app = express();
  const authenticate = requireLiveSession(pool, createTokens(jwtSecrets));
  app.use('/api/games/sudoku', createSudokuRouter(pool, authenticate,
    (seed, difficulty) => generateSudoku(seed, difficulty, 0)));
  const { request } = await startApi(context, app);

  await sudokuError(await request('/api/games/sudoku/new', { body: { difficulty: 'hard' }, accessToken }), 503);
  const [[{ total }]] = await pool.execute('SELECT COUNT(*) AS total FROM game_sessions WHERE user_id = ?', [user.id]);
  assert.equal(Number(total), 0);
});

test('Sudoku move and submit validate input, protect ownership, and reject legacy sessions', async (context) => {
  const { user, auth, request, play } = await sudokuPlayer(context);
  const { sessionId, puzzle, solution } = await startPuzzle(play, 'easy');
  const move = { sessionId, moveNo: 1, cellIndex: puzzle.indexOf(0), value: 1 };
  const submit = { sessionId, board: solution };

  for (const body of [[], null, {}, '{broken json', { ...move, sessionId: Number(sessionId) },
    { ...move, sessionId: '0' }, { ...move, moveNo: 0 }, { ...move, moveNo: 1.5 },
    { ...move, moveNo: '1' }, { ...move, moveNo: Number.MAX_SAFE_INTEGER + 1 },
    { ...move, cellIndex: -1 }, { ...move, cellIndex: 81 }, { ...move, value: '1' },
    { ...move, value: 10 }]) {
    await sudokuError(await play('move', body), 400);
  }
  for (const body of [[], null, {}, '{broken json', { ...submit, sessionId: 'x' },
    { ...submit, board: solution.slice(1) }, { ...submit, board: [0, ...solution.slice(1)] },
    { ...submit, board: ['1', ...solution.slice(1)] }]) {
    await sudokuError(await play('submit', body), 400);
  }

  const foreignAccount = credentials();
  await register(auth, foreignAccount);
  const { accessToken } = await login(auth, foreignAccount);
  const lastUnsignedId = '18446744073709551615';
  for (const [endpoint, body] of [['move', move], ['submit', submit]]) {
    await sudokuError(await request(`/api/games/sudoku/${endpoint}`, { body, accessToken }), 404);
    await sudokuError(await play(endpoint, { ...body, sessionId: lastUnsignedId }), 404);
  }
  await sudokuError(await play('move', { ...move, cellIndex: puzzle.findIndex(Boolean) }), 400);
  await sudokuError(await play('submit', submit), 422);
  await sudokuError(await play('submit', { ...submit, board: Array(81).fill(1) }), 422);

  const connection = await pool.getConnection();
  let legacyId;
  let otherGameId;
  try {
    for (const [game, seed, setId] of [
      ['sudoku', `sudoku-v1:${'0'.repeat(32)}`, (id) => { legacyId = id; }],
      ['rubik', null, (id) => { otherGameId = id; }],
    ]) {
      await connection.execute(
        `INSERT INTO game_sessions (user_id, game_id, difficulty, seed)
         SELECT CAST(? AS UNSIGNED), id, 'easy', ? FROM games WHERE code = ?`, [user.id, seed, game]);
      const [[{ id }]] = await connection.query('SELECT CAST(LAST_INSERT_ID() AS CHAR) AS id');
      setId(id);
    }
  } finally {
    connection.release();
  }
  for (const [endpoint, body] of [['move', move], ['submit', submit]]) {
    await sudokuError(await play(endpoint, { ...body, sessionId: legacyId }), 409);
    await sudokuError(await play(endpoint, { ...body, sessionId: otherGameId }), 404);
  }

  const [[{ total }]] = await pool.execute('SELECT COUNT(*) AS total FROM scores WHERE user_id = ?', [user.id]);
  assert.equal(Number(total), 0);
});

test('Sudoku move serializes simultaneous retries and counts only changes to wrong digits', async (context) => {
  const { play } = await sudokuPlayer(context);
  const { sessionId, puzzle, solution } = await startPuzzle(play, 'medium');
  const cellIndex = puzzle.indexOf(0);
  const correctDigit = solution[cellIndex];
  const incorrectDigits = [1, 2, 3].filter((digit) => digit !== correctDigit);
  const [wrong, otherWrong] = incorrectDigits;
  const first = { sessionId, moveNo: 1, cellIndex, value: wrong };
  await sudokuError(await play('move', { ...first, moveNo: 2 }), 409);

  const concurrent = await Promise.all([play('move', first), play('move', first)]);
  assert.deepEqual(concurrent.map(({ status }) => status), [200, 200]);
  const [acknowledged, replayed] = await Promise.all(concurrent.map((response) => response.json()));
  assert.deepEqual(acknowledged, { moveNo: 1, mistakes: 1, correct: false, elapsedSec: acknowledged.elapsedSec, solved: false });
  assert.ok(Number.isInteger(acknowledged.elapsedSec) && acknowledged.elapsedSec >= 0);
  assert.deepEqual(replayed, acknowledged);
  await sudokuError(await play('move', { ...first, value: otherWrong }), 409);

  await pool.execute('UPDATE game_sessions SET started_at = started_at - INTERVAL 30 SECOND WHERE id = ?', [sessionId]);
  const retry = await play('move', first);
  assert.equal(retry.status, 200);
  assert.deepEqual(await retry.json(), acknowledged);

  for (const [moveNo, value, mistakes, correct] of [
    [2, wrong, 1, false],
    [3, otherWrong, 2, false],
    [4, 0, 2, null],
    [5, 0, 2, null],
    [6, correctDigit, 2, true],
  ]) {
    const response = await play('move', { sessionId, moveNo, cellIndex, value, mistakes: 900, elapsedSec: 0 });
    assert.equal(response.status, 200);
    const result = await response.json();
    assert.ok(Number.isInteger(result.elapsedSec) && result.elapsedSec >= 30);
    assert.deepEqual(result, { moveNo, mistakes, correct, elapsedSec: result.elapsedSec, solved: false });
  }
  await sudokuError(await play('move', first), 409);
  const [[progress]] = await pool.execute(
    'SELECT board, mistakes, CAST(move_no AS CHAR) AS moveNo FROM sudoku_progress WHERE session_id = ?', [sessionId]);
  puzzle[cellIndex] = correctDigit;
  assert.deepEqual({ ...progress }, { board: puzzle.join(''), mistakes: 2, moveNo: '6' });

  const competingMoves = [wrong, otherWrong].map((value) => ({ sessionId, moveNo: 7, cellIndex, value }));
  const competing = await Promise.all(competingMoves.map((body) => play('move', body)));
  assert.deepEqual(competing.map(({ status }) => status).sort(), [200, 409]);
  const winner = competing.findIndex(({ ok }) => ok);
  const winnerResult = await competing[winner].json();
  assert.equal(winnerResult.mistakes, 3);
  const replayedWinner = await play('move', competingMoves[winner]);
  assert.equal(replayedWinner.status, 200);
  assert.deepEqual(await replayedWinner.json(), winnerResult);
});

test('Sudoku submit freezes authoritative scores for each difficulty and commits one result under concurrency', async (context) => {
  const { play, user } = await sudokuPlayer(context);
  for (const [difficulty, maximum, startOffset] of [
    ['easy', 1000, 20], ['medium', 1500, 30], ['hard', 2000, 40], ['hard', 2000, 1100],
  ]) {
    const { sessionId, puzzle, solution } = await startPuzzle(play, difficulty);
    await pool.execute(
      'UPDATE game_sessions SET started_at = CURRENT_TIMESTAMP(3) - INTERVAL ? SECOND WHERE id = ?', [startOffset, sessionId]);
    const firstBlank = puzzle.indexOf(0);
    let moveNo = 1;
    const wrongDigit = solution[firstBlank] % 9 + 1;
    const wrong = await play('move', { sessionId, moveNo, cellIndex: firstBlank, value: wrongDigit });
    assert.equal(wrong.status, 200);
    assert.equal((await wrong.json()).mistakes, 1);

    let lastMove;
    let lastAcknowledgement;
    for (const [cellIndex, given] of puzzle.entries()) {
      if (given) continue;
      lastMove = { sessionId, moveNo: ++moveNo, cellIndex, value: solution[cellIndex] };
      const response = await play('move', lastMove);
      assert.equal(response.status, 200);
      lastAcknowledgement = await response.json();
      assert.equal(lastAcknowledgement.solved, cellIndex === puzzle.lastIndexOf(0));
    }
    assert.deepEqual(lastAcknowledgement, {
      moveNo, mistakes: 1, correct: true, elapsedSec: lastAcknowledgement.elapsedSec, solved: true,
    });
    assert.ok(Number.isInteger(lastAcknowledgement.elapsedSec) && lastAcknowledgement.elapsedSec >= startOffset);
    const replay = await play('move', lastMove);
    assert.equal(replay.status, 200);
    assert.deepEqual(await replay.json(), lastAcknowledgement);
    await sudokuError(await play('move', { ...lastMove, moveNo: moveNo + 1 }), 409);
    await sudokuError(await play('submit', { sessionId, board: Array(81).fill(1) }), 422);

    if (difficulty === 'easy') await delay(1100);
    const submission = { sessionId, board: solution, durationSec: 0, mistakes: 0, score: 3000 };
    const responses = await Promise.all([play('submit', submission), play('submit', submission)]);
    const expected = {
      sessionId, difficulty, durationSec: lastAcknowledgement.elapsedSec, mistakes: 1,
      score: Math.max(0, maximum - 2 * lastAcknowledgement.elapsedSec - 50),
    };
    if (startOffset === 1100) assert.equal(expected.score, 0);
    for (const response of responses) {
      assert.equal(response.status, 200);
      assert.deepEqual(await response.json(), expected);
    }
    const completedReplay = await play('move', lastMove);
    assert.equal(completedReplay.status, 200);
    assert.deepEqual(await completedReplay.json(), lastAcknowledgement);
    await sudokuError(await play('move', { ...lastMove, value: 0 }), 409);
    await sudokuError(await play('submit', { sessionId, board: Array(81).fill(1) }), 422);

    const [results] = await pool.execute(
      `SELECT CAST(scores.user_id AS CHAR) AS userId, games.code, scores.difficulty, scores.score,
              scores.duration_sec AS durationSec, scores.mistakes, game_sessions.status,
              game_sessions.finished_at = sudoku_progress.solved_at AS finishedOnSolve,
              TIMESTAMPDIFF(SECOND, game_sessions.started_at, sudoku_progress.solved_at) AS recordedDuration,
              TIMESTAMPDIFF(SECOND, sudoku_progress.solved_at, scores.created_at) AS submissionDelay
       FROM scores JOIN game_sessions ON game_sessions.id = scores.session_id
       JOIN sudoku_progress ON sudoku_progress.session_id = scores.session_id
       JOIN games ON games.id = scores.game_id
       WHERE scores.session_id = CAST(? AS UNSIGNED)`, [sessionId]);
    assert.equal(results.length, 1);
    const [saved] = results;
    assert.equal(saved.userId, user.id);
    assert.equal(saved.code, 'sudoku');
    assert.equal(saved.difficulty, difficulty);
    assert.equal(saved.score, expected.score);
    assert.equal(saved.durationSec, expected.durationSec);
    assert.equal(saved.mistakes, 1);
    assert.equal(saved.status, 'completed');
    assert.equal(Number(saved.finishedOnSolve), 1);
    assert.equal(Number(saved.recordedDuration), expected.durationSec);
    if (difficulty === 'easy') assert.ok(Number(saved.submissionDelay) >= 1);
  }
});

async function rankedPlayer(context, request) {
  const account = credentials();
  const auth = (endpoint, options) => request('/api/auth/' + endpoint, options);
  const user = await register(auth, account);
  const { accessToken } = await login(auth, account);
  return { user, call: (path, body, method) => request(path, { body, accessToken, method }) };
}

async function rankedNew(call, game, config) {
  const response = await call('/api/games/' + game + '/new', config);
  assert.equal(response.status, 201);
  const round = await response.json();
  assert.match(round.sessionId, /^[1-9][0-9]*$/);
  return round;
}

async function placeNext(call, game, sessionId, moveNo, cellIndex) {
  return call('/api/games/' + game + '/move', { sessionId, moveNo, cellIndex });
}

async function fixtureProgress(sessionId, board, moves, seconds) {
  await pool.execute(
    `UPDATE ranked_game_progress AS p JOIN game_sessions AS s ON s.id = p.session_id
     SET p.board = ?, p.move_no = ?, s.started_at = DATE_SUB(CURRENT_TIMESTAMP(3), INTERVAL ? SECOND)
     WHERE p.session_id = CAST(? AS UNSIGNED)`,
    [JSON.stringify(board), moves, seconds, sessionId],
  );
}

test('daily mission awards share the hint balance, count once under concurrent submissions and use the finish day', async (context) => {
  const { request } = await startApi(context);
  const { user, call } = await rankedPlayer(context, request);
  const { call: other } = await rankedPlayer(context, request);
  const progress = async () => (await call('/api/practice/progress')).json();
  const balance = async () => (await (await call('/api/rewards')).json()).balance;
  const sudoku = (endpoint, body) => call('/api/games/sudoku/' + endpoint, body);
  const board = await startPuzzle(sudoku, 'easy');
  const sliding = await rankedNew(call, 'puzzle', { size: 3 });
  await sudokuError(await sudoku('submit', { sessionId: board.sessionId, board: board.solution }), 422);
  await sudokuError(await call('/api/games/puzzle/submit', { sessionId: sliding.sessionId }), 409);
  assert.equal(await balance(), 0);
  const before = await progress();
  assert.deepEqual(before.tasks.map(({ code, rewardPoints, rewardXp, rewarded }) => [code, rewardPoints, rewardXp, rewarded]),
    [['sudoku', 3, 10, false], ['ranked', 3, 10, false]]);
  assert.deepEqual([before.missionXp, before.chestPoints, before.chestAwarded], [0, 4, false]);

  const almost = [1, 2, 3, 4, 5, 6, 7, 0, 8];
  await fixtureProgress(sliding.sessionId, almost, 0, 30);
  assert.equal((await placeNext(call, 'puzzle', sliding.sessionId, 1, 8)).status, 200);
  await pool.execute(
    'UPDATE sudoku_progress SET board = ?, solved_at = CURRENT_TIMESTAMP(3) WHERE session_id = CAST(? AS UNSIGNED)',
    [board.solution.join(''), board.sessionId],
  );
  const submitSudoku = () => sudoku('submit', { sessionId: board.sessionId, board: board.solution });
  const submitPuzzle = () => call('/api/games/puzzle/submit', { sessionId: sliding.sessionId });
  for (const reply of await Promise.all([submitSudoku(), submitPuzzle(), submitSudoku(), submitPuzzle()])) {
    assert.equal(reply.status, 200, await reply.text());
  }
  const paid = await progress();
  assert.deepEqual(paid.tasks.map(task => [task.completed, task.rewarded]), [[1, true], [1, true]]);
  assert.deepEqual([paid.missionXp, paid.chestPoints, paid.chestAwarded, await balance()], [20, 4, true, 10]);
  assert.equal((await (await other('/api/practice/progress')).json()).missionXp, 0);

  const oldBoard = await startPuzzle(sudoku, 'easy');
  const midnight = Date.parse(paid.localDate + 'T00:00:00+07:00');
  await pool.execute(
    'UPDATE sudoku_progress SET board = ?, solved_at = FROM_UNIXTIME(?) WHERE session_id = CAST(? AS UNSIGNED)',
    [oldBoard.solution.join(''), (midnight - 1) / 1000, oldBoard.sessionId],
  );
  assert.equal((await sudoku('submit', { sessionId: oldBoard.sessionId, board: oldBoard.solution })).status, 200);
  const history = await progress();
  assert.deepEqual([history.missionXp, history.chestAwarded, await balance()], [30, true, 13]);
  const [events] = await pool.execute(
    'SELECT event_key,delta FROM reward_events WHERE user_id = CAST(? AS UNSIGNED) ORDER BY event_key',
    [user.id],
  );
  const yesterday = new Date(midnight + 7 * 3_600_000 - 1).toISOString().slice(0, 10);
  assert.deepEqual(events, [
    { event_key: 'mission:' + yesterday + ':sudoku', delta: 3 },
    { event_key: 'mission:' + paid.localDate + ':chest', delta: 4 },
    { event_key: 'mission:' + paid.localDate + ':ranked', delta: 3 },
    { event_key: 'mission:' + paid.localDate + ':sudoku', delta: 3 },
  ]);
});

test('ranked sliding puzzle validates ownership and records one authoritative score per solved session', async (context) => {
  const { request } = await startApi(context);
  const { user, call } = await rankedPlayer(context, request);
  const { call: other } = await rankedPlayer(context, request);
  for (const size of [3, 4]) {
    const { sessionId, difficulty, board } = await rankedNew(call, 'puzzle', { size });
    const end = size * size - 1;
    assert.equal(difficulty, size === 3 ? 'easy' : 'hard');
    assert.equal(board.length, size * size);
    assert.equal(new Set(board).size, board.length);

    await sudokuError(await placeNext(other, 'puzzle', sessionId, 1, 0), 404);
    await sudokuError(await call('/api/games/puzzle/submit', { sessionId }), 409);
    await sudokuError(await placeNext(call, 'puzzle', sessionId, 2, 0), 409);
    await sudokuError(await call('/api/games/puzzle/move', { sessionId, moveNo: 1, cellIndex: 0, durationSec: 0 }), 400);

    const almost = board.map((_, index) => (index + 1) % board.length);
    [almost[end - 1], almost[end]] = [almost[end], almost[end - 1]];
    await fixtureProgress(sessionId, almost, 0, size === 3 ? 30 : 2000);
    await sudokuError(await placeNext(call, 'puzzle', sessionId, 1, 0), 422);

    const receipts = await Promise.all(
      [0, 1].map(() => placeNext(call, 'puzzle', sessionId, 1, end)),
    );
    for (const response of receipts) assert.equal(response.status, 200);
    const [first, retry] = await Promise.all(receipts.map((response) => response.json()));
    assert.deepEqual(retry, first);
    assert.equal(first.moveCount, 1);
    assert.equal(first.outcome, 'solved');
    await sudokuError(await placeNext(call, 'puzzle', sessionId, 1, end - 1), 409);

    const submissions = await Promise.all(
      [0, 1].map(() => call('/api/games/puzzle/submit', { sessionId })),
    );
    for (const response of submissions) assert.equal(response.status, 200);
    const [a, b] = await Promise.all(submissions.map((response) => response.json()));
    assert.deepEqual(a, b);
    assert.equal(a.durationSec, first.elapsedSec);
    assert.equal(a.score, Math.max(0, (size === 3 ? 1000 : 2000) - 2 * a.durationSec - 5));
    assert.equal(a.moveCount, 1);
    assert.deepEqual(await (await placeNext(call, 'puzzle', sessionId, 1, end)).json(), first);
    const [rows] = await pool.execute(
      `SELECT s.score, s.duration_sec, g.status
       FROM scores AS s JOIN game_sessions AS g ON g.id = s.session_id
       WHERE s.session_id = CAST(? AS UNSIGNED) AND s.user_id = CAST(? AS UNSIGNED)`,
      [sessionId, user.id],
    );
    assert.deepEqual(rows, [{ score: a.score, duration_sec: a.durationSec, status: 'completed' }]);
  }
  const history = await (await call('/api/scores/me?game=puzzle')).json();
  assert.deepEqual(history.entries.map(({ difficulty, moveCount }) => [difficulty, moveCount]), [
    ['hard', 1], ['easy', 1],
  ]);
});

test('ranked Caro plays server turns for all levels, preserves outcomes, and ranks wins only', async (context) => {
  const { request } = await startApi(context);
  const { call, user } = await rankedPlayer(context, request);
  for (const difficulty of ['easy', 'medium', 'hard']) {
    const { sessionId, board } = await rankedNew(call, 'caro', { difficulty });
    assert.deepEqual(board, Array(225).fill(0));
    let played = 112;
    let response;
    if (difficulty === 'medium') {
      const results = await Promise.all([112, 113].map(async (cell) =>
        ({ cell, response: await placeNext(call, 'caro', sessionId, 1, cell) })));
      assert.deepEqual(results.map(({ response }) => response.status).sort(), [200, 409]);
      ({ cell: played, response } = results.find(({ response }) => response.status === 200));
    } else {
      response = await placeNext(call, 'caro', sessionId, 1, played);
    }
    assert.equal(response.status, 200);
    const receipt = await response.json();
    assert.equal(receipt.moveCount, 2);
    assert.equal(receipt.board[played], 1);
    assert.equal(receipt.board[receipt.computerCellIndex], 2);
    assert.deepEqual(await (await placeNext(call, 'caro', sessionId, 1, played)).json(), receipt);
    const [turns] = await pool.execute('SELECT move_no, player_cell, computer_cell FROM caro_turns WHERE session_id = ?', [sessionId]);
    assert.deepEqual(turns, [{ move_no: 1, player_cell: played, computer_cell: receipt.computerCellIndex }]);
    await sudokuError(await placeNext(call, 'caro', sessionId, 2, played), 422);
  }

  const win = Array(225).fill(0);
  const loss = Array(225).fill(0);
  for (const i of [0, 1, 2, 3]) win[i] = 1;
  for (const i of [30, 45, 60, 75]) win[i] = 2;
  for (const i of [8, 24, 41, 52]) loss[i] = 1;
  for (const i of [108, 109, 110, 111]) loss[i] = 2;
  const draw = Array.from({ length: 225 }, (_, i) => (Math.floor(i / 15) + 2 * (i % 15)) % 4 < 2 ? 1 : 2);
  draw[0] = 0;

  const saved = [];
  for (const [outcome, board, completedMoves, index] of [
    ['win', win, 4, 4], ['loss', loss, 4, 6], ['draw', draw, 112, 0],
  ]) {
    const { sessionId } = await rankedNew(call, 'caro', { difficulty: 'easy' });
    await fixtureProgress(sessionId, board, completedMoves, 20);
    const response = await placeNext(call, 'caro', sessionId, completedMoves + 1, index);
    assert.equal(response.status, 200);
    const receipt = await response.json();
    assert.equal(receipt.outcome, outcome);
    const result = await call('/api/games/caro/submit', { sessionId });
    assert.equal(result.status, 200);
    const score = await result.json();
    assert.equal(score.outcome, outcome);
    assert.equal(score.durationSec, receipt.elapsedSec);
    assert.equal(score.score, outcome === 'win' ? 1000 - 2 * score.durationSec : 0);
    saved.push(score);
  }

  const history = await (await call('/api/scores/me?game=caro')).json();
  assert.deepEqual(history.entries.slice(0, 3).map((entry) => entry.replayAvailable), [false, false, false]);
  assert.deepEqual(history.entries.slice(0, 3).map((entry) => entry.outcome), ['draw', 'loss', 'win']);
  assert.deepEqual(history.entries.slice(0, 3).map((entry) => entry.moveCount), [225, 10, 9]);
  assert.deepEqual(history.stats.find((stat) => stat.game === 'caro'), {
    game: 'caro', played: 3, bestScore: saved[0].score, wins: 1,
    totalScore: saved[0].score, latestDifficulty: 'easy',
  });
  const response = await call('/api/leaderboard?game=caro&difficulty=easy&period=all');
  assert.equal(response.status, 200);
  const board = await response.json();
  assert.equal(board.me.score, saved[0].score);
  assert.equal(board.me.userId, user.id);
  assert.equal(board.entries.filter((entry) => entry.userId === user.id).length, 1);
  const sql = 'UPDATE ranked_game_progress SET outcome = ? WHERE session_id = CAST(? AS UNSIGNED)';
  await pool.execute(sql, ['draw', saved[0].sessionId]); // Leave only non-winning scores for this player.
  const withoutWins = await (await call('/api/leaderboard?game=caro&difficulty=easy&period=all')).json();
  assert.equal(withoutWins.me, null);
});

test('Caro replay returns the original X/O order only to the owner of a saved round', async (context) => {
  const { request } = await startApi(context);
  const { call } = await rankedPlayer(context, request);
  const other = await rankedPlayer(context, request);
  const { sessionId, board } = await rankedNew(call, 'caro', { difficulty: 'easy' });
  const path = `/api/games/caro/sessions/${sessionId}/replay`;
  await sudokuError(await request(path), 401);
  await sudokuError(await other.call(path), 404);
  await sudokuError(await call(path), 409);
  const moves = [];
  for (const [index, player, computer] of [[1, 2, 45], [2, 0, 30], [3, 3, 75], [4, 1, 60]]) {
    board[player] = 1;
    board[computer] = 2;
    moves.push({ cellIndex: player, mark: 'x' }, { cellIndex: computer, mark: 'o' });
    await pool.execute('INSERT INTO caro_turns (session_id, move_no, player_cell, computer_cell) VALUES (?, ?, ?, ?)',
      [sessionId, index, player, computer]);
  }
  await fixtureProgress(sessionId, board, 4, 20);
  const finalMove = await placeNext(call, 'caro', sessionId, 5, 4);
  assert.equal((await finalMove.json()).computerCellIndex, null);
  const saved = await (await call('/api/games/caro/submit', { sessionId })).json();
  moves.push({ cellIndex: 4, mark: 'x' });
  const response = await call(path);
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('cache-control'), 'no-store');
  const replay = await response.json();
  assert.deepEqual(replay.moves, moves);
  assert.deepEqual([replay.outcome, replay.score, replay.durationSec], [saved.outcome, saved.score, saved.durationSec]);
  assert.equal((await (await call('/api/scores/me?game=caro')).json()).entries[0].replayAvailable, true);
  assert.equal((await placeNext(call, 'caro', sessionId, 5, 4)).status, 200);
  const [turns] = await pool.execute('SELECT computer_cell FROM caro_turns WHERE session_id = ? ORDER BY move_no', [sessionId]);
  assert.deepEqual(turns.map(({ computer_cell }) => computer_cell), [45, 30, 75, 60, null]);
  await pool.execute('UPDATE caro_turns SET player_cell = 14 WHERE session_id = ? AND move_no = 2', [sessionId]);
  await sudokuError(await call(path), 404);
});

test('complete Caro replays include the last O on a loss and end on X for a full-board draw', async (context) => {
  const { request } = await startApi(context);
  const { call } = await rankedPlayer(context, request);
  const loss = Array(225).fill(0);
  for (const index of [8, 24, 41, 52]) loss[index] = 1;
  for (const index of [108, 109, 110, 111]) loss[index] = 2;
  const draw = Array.from({ length: 225 }, (_, i) => (Math.floor(i / 15) + 2 * (i % 15)) % 4 < 2 ? 1 : 2);
  draw[0] = 0;
  for (const [board, closingCell, outcome, terminalMark] of [[loss, 6, 'loss', 'o'], [draw, 0, 'draw', 'x']]) {
    const { sessionId } = await rankedNew(call, 'caro', { difficulty: 'easy' });
    const x = board.flatMap((value, cell) => value === 1 ? [cell] : []);
    const o = board.flatMap((value, cell) => value === 2 ? [cell] : []);
    assert.equal(x.length, o.length);
    for (const [offset, cell] of x.entries()) {
      await pool.execute('INSERT INTO caro_turns (session_id, move_no, player_cell, computer_cell) VALUES (?, ?, ?, ?)',
        [sessionId, offset + 1, cell, o[offset]]);
    }
    await fixtureProgress(sessionId, board, x.length, 20);
    const receipt = await (await placeNext(call, 'caro', sessionId, x.length + 1, closingCell)).json();
    assert.equal(receipt.outcome, outcome);
    assert.equal((await call('/api/games/caro/submit', { sessionId })).status, 200);
    const replay = await (await call(`/api/games/caro/sessions/${sessionId}/replay`)).json();
    assert.deepEqual([replay.outcome, replay.moves.length, replay.moves.at(-1).mark],
      [outcome, receipt.moveCount, terminalMark]);
    assert.equal(replay.moves.at(-1).cellIndex, receipt.computerCellIndex ?? closingCell);
  }
});

async function seedSudokuScore(userId, difficulty, finishedAt, score, durationSec, mistakes = 0, game = 'sudoku') {
  const [session] = await pool.execute(
    `INSERT INTO game_sessions (user_id, game_id, difficulty, started_at, finished_at, status)
     SELECT CAST(? AS UNSIGNED), id, ?, FROM_UNIXTIME(?) - INTERVAL 1 MINUTE, FROM_UNIXTIME(?), 'completed'
     FROM games WHERE code = ?`,
    [userId, difficulty, finishedAt / 1000, finishedAt / 1000, game],
  );
  await pool.execute(
    `INSERT INTO scores (session_id, user_id, game_id, difficulty, score, duration_sec, mistakes, created_at)
     SELECT id, user_id, game_id, difficulty, ?, ?, ?, finished_at FROM game_sessions WHERE id = CAST(? AS UNSIGNED)`,
    [score, durationSec, mistakes, String(session.insertId)],
  );
  return String(session.insertId);
}

test('Sudoku recommendation reads only recent completed scores for the signed-in player', async (context) => {
  const { request } = await startApi(context);
  const first = await rankedPlayer(context, request);
  const newcomer = await rankedPlayer(context, request);
  const path = '/api/games/sudoku/recommendation';
  await sudokuError(await request(path), 401);
  const done = Date.now() - 1000;
  await seedSudokuScore(newcomer.user.id, 'hard', done - 31 * 86400000, 10, 900);
  for (let i = 0; i < 3; i++) await seedSudokuScore(first.user.id, 'easy', done - i * 1000, 10, 360, 1);
  await rankedNew(first.call, 'sudoku', { difficulty: 'hard' });
  const suggested = await first.call(path);
  assert.equal(suggested.status, 200);
  assert.equal(suggested.headers.get('cache-control'), 'no-store');
  assert.deepEqual(await suggested.json(), { difficulty: 'medium', sampleCount: 3, reason: 'raise' });
  assert.deepEqual(await (await newcomer.call(path)).json(), { difficulty: 'easy', sampleCount: 0, reason: 'new_player' });
  await seedSudokuScore(first.user.id, 'hard', done + 250, 10, 600);
  assert.deepEqual(await (await first.call(path)).json(), { difficulty: 'hard', sampleCount: 1, reason: 'learning' });
});

test('leaderboard ranks one best legacy Sudoku score per player and returns your rank outside page one', async (context) => {
  const { request } = await startApi(context);
  const { user, call } = await rankedPlayer(context, request);
  const done = Date.now() - 500;
  const playerIds = [];
  for (let i = 0; i < 21; i++) {
    const { username, email } = credentials();
    const [player] = await pool.execute(
      'INSERT INTO users (username, email, password_hash, display_name) VALUES (?, ?, ?, ?)',
      [username, email, 'fixture', 'Người chơi ' + i],
    );
    const id = String(player.insertId);
    playerIds.push(id);
    await seedSudokuScore(id, 'hard', done, i < 2 ? 20000 : 20000 - i, 30);
  }
  await seedSudokuScore(playerIds[0], 'hard', done + 20, 20000, 31);
  await seedSudokuScore(user.id, 'hard', done, 15000, 20);
  const path = '/api/leaderboard?game=sudoku&difficulty=hard&period=all';
  await sudokuError(await request(path), 401);
  await sudokuError(await call('/api/leaderboard?game=puzzle&difficulty=medium&period=all'), 400);
  const first = await (await call(path)).json();
  assert.equal(first.entries.length, 20);
  assert.equal(first.nextPage, 2);
  assert.deepEqual(first.entries.slice(0, 2).map((row) => row.userId), playerIds.slice(0, 2));
  assert.equal(first.entries[0].durationSec, 30);
  assert.deepEqual(first.entries.slice(0, 3).map((row) => row.rank), [1, 1, 3]);
  assert.equal(first.entries[0].tied, true);
  assert.equal(first.ahead.userId, playerIds.at(-1));
  assert.equal(first.me.userId, user.id);
  assert.equal(first.me.rank, 22);
  assert.equal(first.entries.some((row) => row.mine), false);
  assert.equal(Object.hasOwn(first.entries[0], 'email'), false);
  const second = await (await call(path + '&page=2&asOf=' + first.asOf)).json();
  assert.deepEqual(second.entries.slice(0, 2).map((row) => row.rank), [21, 22]);
  assert.deepEqual(second.me, first.me);
  assert.deepEqual(second.ahead, first.ahead);
  const own = await (await call('/api/scores/me')).json();
  assert.equal(own.entries[0].score, 15000);
  assert.equal(own.entries[0].outcome, 'solved');
  assert.equal(own.entries[0].moveCount, null);

  for (let i = 1; i <= 22; i++) {
    await seedSudokuScore(user.id, 'easy', done - i * 1000, 300 + i, 40);
  }
  const firstHistory = await (await call('/api/scores/me?game=sudoku')).json();
  const nextHistory = await (await call('/api/scores/me?game=sudoku&page=2')).json();
  assert.equal(firstHistory.entries.length, 20);
  assert.equal(firstHistory.nextPage, 2);
  assert.equal(nextHistory.entries.length, 3);
  assert.equal(nextHistory.nextPage, null);
  assert.equal(new Set([...firstHistory.entries, ...nextHistory.entries].map((row) => row.sessionId)).size, 23);
  assert.ok(firstHistory.entries.at(-1).finishedAt > nextHistory.entries[0].finishedAt);
  const filteredPath = '/api/scores/me?game=sudoku&difficulty=easy&sort=highScore';
  const highFirst = await (await call(filteredPath)).json();
  const highNext = await (await call(filteredPath + '&page=2')).json();
  assert.deepEqual([...highFirst.entries, ...highNext.entries].map(entry => entry.score),
    Array.from({ length: 22 }, (_, index) => 322 - index));
  assert.ok(highFirst.entries.every(entry => entry.difficulty === 'easy'));
  await sudokuError(await call('/api/scores/me?sort=invalid'), 400);
});

test('leaderboard ranks Rubik by quickest completed time even when a slower solve scored more', async (context) => {
  const { request } = await startApi(context);
  const fast = await rankedPlayer(context, request);
  const same = await rankedPlayer(context, request);
  const slow = await rankedPlayer(context, request);
  const done = Date.now() - 1000;
  await seedSudokuScore(fast.user.id, 'medium', done, 100, 17, 0, 'rubik');
  await seedSudokuScore(fast.user.id, 'medium', done - 3000, 800, 19, 0, 'rubik');
  await seedSudokuScore(same.user.id, 'medium', done, 150, 17, 0, 'rubik');
  await seedSudokuScore(slow.user.id, 'medium', done, 900, 21, 0, 'rubik');
  const response = await slow.call('/api/leaderboard?game=rubik&difficulty=medium&period=all');
  assert.equal(response.status, 200);
  const board = await response.json();
  const relevant = board.entries.filter((row) => [fast.user.id, same.user.id, slow.user.id].includes(row.userId));
  assert.deepEqual(relevant.map((row) => row.durationSec), [17, 17, 21]);
  assert.equal(relevant[0].rank, relevant[1].rank);
  assert.equal(relevant[0].tied, true);
  assert.equal(board.ahead.durationSec, 17);
});

test('friendships need mutual consent and restrict the leaderboard to confirmed friends', async (context) => {
  const { request } = await startApi(context);
  const alice = await rankedPlayer(context, request);
  const bob = await rankedPlayer(context, request);
  const outsider = await rankedPlayer(context, request);
  const path = '/api/leaderboard?game=sudoku&difficulty=easy&period=all';
  const done = Date.now() - 1000;
  await seedSudokuScore(alice.user.id, 'easy', done, 100, 85);
  await seedSudokuScore(bob.user.id, 'easy', done, 150, 80);
  await seedSudokuScore(outsider.user.id, 'easy', done, 200, 75);
  assert.equal((await request('/api/friends')).status, 401);
  assert.equal((await alice.call('/api/friends', { username: alice.user.username })).status, 400);
  const invites = await Promise.all([
    alice.call('/api/friends', { username: bob.user.username }),
    alice.call('/api/friends', { username: bob.user.username }),
  ]);
  assert.deepEqual(invites.map((reply) => reply.status), [204, 204]);
  assert.equal((await bob.call('/api/friends', { username: alice.user.username })).status, 204);
  const relationsOf = (player) => player.call('/api/friends').then((reply) => reply.json());
  assert.deepEqual((await relationsOf(alice)).connections.map((entry) => [entry.userId, entry.status]), [[bob.user.id, 'outgoing']]);
  assert.deepEqual((await relationsOf(bob)).connections.map((entry) => [entry.userId, entry.status]), [[alice.user.id, 'incoming']]);
  assert.deepEqual((await relationsOf(outsider)).connections, []);
  assert.equal((await alice.call('/api/friends/' + bob.user.id + '/accept', {})).status, 404);
  assert.equal((await outsider.call('/api/friends/' + alice.user.id + '/accept', {})).status, 404);
  const scoped = path + '&scope=friends';
  assert.deepEqual((await (await alice.call(scoped)).json()).entries.map((row) => row.userId), [alice.user.id]);
  assert.equal((await bob.call('/api/friends/' + alice.user.id + '/accept', {})).status, 204);
  assert.equal((await bob.call('/api/friends/' + alice.user.id + '/accept', {})).status, 204);
  assert.equal((await relationsOf(alice)).connections[0].status, 'accepted');
  assert.equal(Object.hasOwn((await relationsOf(alice)).connections[0], 'email'), false);
  const friends = await (await alice.call(scoped)).json();
  assert.deepEqual(friends.entries.map((row) => [row.userId, row.rank]), [[bob.user.id, 1], [alice.user.id, 2]]);
  assert.equal(friends.me.rank, 2);
  assert.equal(friends.ahead.userId, bob.user.id);
  const all = await (await alice.call(path)).json();
  assert.ok(all.entries.some((row) => row.userId === outsider.user.id));
  assert.equal((await alice.call(path + '&scope=unknown')).status, 400);
  const remove = (player, other, status) => player.call('/api/friends/' + other.user.id + '?status=' + status, undefined, 'DELETE');
  assert.equal((await remove(outsider, alice, 'accepted')).status, 204);
  assert.equal((await remove(alice, bob, 'outgoing')).status, 409);
  assert.equal((await relationsOf(alice)).connections[0].status, 'accepted');
  const next = scoped + '&page=2&asOf=' + friends.asOf + '&scopeVersion=' + friends.scopeVersion;
  assert.equal((await alice.call(next)).status, 200);
  assert.equal((await remove(alice, bob, 'accepted')).status, 204);
  assert.equal((await alice.call(next)).status, 409);
  assert.deepEqual((await (await alice.call(scoped)).json()).entries.map((row) => row.userId), [alice.user.id]);
  assert.equal((await alice.call('/api/friends', { username: bob.user.username })).status, 204);
  assert.equal((await remove(bob, alice, 'incoming')).status, 204);
  assert.deepEqual((await relationsOf(alice)).connections, []);
});

test('weekly movement compares shared ranks across the Vietnam Monday boundary', async (context) => {
  const { request } = await startApi(context);
  const { user, call } = await rankedPlayer(context, request);
  const players = { rising: user.id };
  for (const name of ['falling', 'leader', 'fourth', 'priorOnly', 'steady', 'newcomer']) {
    const { username, email } = credentials();
    const [id] = await pool.execute(
      'INSERT INTO users (username, email, password_hash, display_name) VALUES (?, ?, ?, ?)',
      [username, email, 'fixture', name],
    );
    players[name] = String(id.insertId);
  }
  // Monday 00:00 in Vietnam. These score windows are disjoint.
  const boundary = Date.parse('2024-07-14T17:00:00Z');
  const previous = { falling: 500, leader: 400, fourth: 300, rising: 200, priorOnly: 200, steady: 100 };
  const current = { leader: 560, rising: 450, falling: 450, fourth: 350, newcomer: 200, steady: 100 };
  for (const [name, score] of Object.entries(previous)) {
    await seedSudokuScore(players[name], 'hard', boundary - 1, score, 25);
  }
  for (const [name, score] of Object.entries(current)) {
    await seedSudokuScore(players[name], 'hard', boundary, score, 25);
  }
  const lateScore = await seedSudokuScore(players.rising, 'hard', boundary - 1000, 999, 10);
  await pool.execute('UPDATE scores SET created_at = FROM_UNIXTIME(?) WHERE session_id = CAST(? AS UNSIGNED)',
    [(boundary + 1000) / 1000, lateScore]);
  await seedSudokuScore(players.rising, 'hard', boundary - 7 * 86400000 - 1, 1000, 1);
  const get = async (period, offset, scope = 'global') => {
    const response = await call('/api/leaderboard?game=sudoku&difficulty=hard' +
      '&period=' + period + '&asOf=' + (boundary + offset) + '&scope=' + scope);
    assert.equal(response.status, 200);
    return response.json();
  };
  const before = await get('week', -1);
  assert.equal(before.me.rank, 4);
  assert.equal(before.me.tied, true);
  const atStart = await get('week', 0);
  assert.equal(atStart.me.rankDelta, 2);
  const after = await get('week', 1000);
  const marks = Object.fromEntries(after.entries.map(row => [row.userId, [row.rank, row.previousRank, row.rankDelta]]));
  assert.deepEqual(marks[players.rising], [2, 4, 2]);
  assert.deepEqual(marks[players.falling], [2, 1, -1]);
  assert.deepEqual(marks[players.steady], [6, 6, 0]);
  assert.deepEqual(marks[players.newcomer], [5, null, null]);
  assert.equal(after.me.previousRank, 4);
  assert.equal(after.me.tied, true);
  assert.deepEqual([after.ahead.rank, after.ahead.previousRank, after.ahead.rankDelta], [1, 2, 1]);
  for (const period of ['month', 'all']) {
    assert.equal((await get(period, 1000)).me.rankDelta, null);
  }
  const friends = await get('week', 1000, 'friends');
  assert.equal(friends.me.rank, 1);
  assert.equal(friends.me.previousRank, null);
  assert.equal(friends.me.rankDelta, null);
});

test('leaderboard filters by Vietnam week and month boundaries using final-move timestamp', async (context) => {
  const { request } = await startApi(context);
  const { user, call } = await rankedPlayer(context, request);
  // Monday and the first day of the month are both midnight in Vietnam.
  const boundary = Date.parse('2024-06-30T17:00:00Z');
  await seedSudokuScore(user.id, 'medium', boundary - 1000, 125, 15);
  await seedSudokuScore(user.id, 'medium', boundary, 100, 10);
  for (const period of ['week', 'month', 'all']) {
    const response = await call('/api/leaderboard?game=sudoku&difficulty=medium&period=' + period +
      '&asOf=' + (boundary + 3600000));
    assert.equal(response.status, 200);
    const board = await response.json();
    assert.equal(board.me.score, period === 'all' ? 125 : 100);
  }
});
