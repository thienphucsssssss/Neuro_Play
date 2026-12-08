import assert from 'node:assert/strict';
import { readdir, readFile } from 'node:fs/promises';
import { createPool } from 'mysql2/promise';
import { applyRankedTurn, solvedFacelets, toCubeMove } from '../src/rubik/ranked-rules.ts';

export function createBadgeFixturePool(config) {
  const pool = createPool({
    ...config,
    multipleStatements: true,
    timezone: 'Z',
    supportBigNumbers: true,
    bigNumberStrings: true,
  });
  pool.on('connection', (connection) => connection.query("SET SESSION time_zone = '+00:00'"));
  return pool;
}

export async function applyMigrations(pool, first = 1, last = Infinity) {
  const folder = new URL('../sql/', import.meta.url);
  const migrations = (await readdir(folder)).filter(name => /^\d{3}_.+\.sql$/.test(name)).sort();
  for (const name of migrations) {
    const number = Number(name.slice(0, 3));
    if (number < first || number > last) continue;
    await pool.query(await readFile(new URL(name, folder), 'utf8'));
  }
}

export async function registerBadgePlayer(request, account, { allowExisting = false } = {}) {
  const response = await request('/api/auth/register', { body: account });
  assert.ok(response.status === 201 || (allowExisting && response.status === 409),
    `Badge fixture registration returned HTTP ${response.status}.`);
  const accessToken = await loginBadgePlayer(request, account);
  const me = await request('/api/auth/me', { accessToken });
  assert.equal(me.status, 200);
  const { user } = await me.json();
  assert.equal(user.username, account.username);
  return { id: user.id, accessToken };
}

export async function loginBadgePlayer(request, account) {
  const response = await request('/api/auth/login', {
    body: { identifier: account.username, password: account.password },
  });
  assert.equal(response.status, 200);
  const { accessToken } = await response.json();
  return accessToken;
}

export async function seedCompletedRound(connection, userId, {
  game, difficulty, finishedAt, duration, score = 300, mistakes = 0, seed = null,
}) {
  const [[{ id: gameId }]] = await connection.execute('SELECT id FROM games WHERE code = ?', [game]);
  const startedAt = new Date(finishedAt.getTime() - duration * 1000);
  const [entry] = await connection.execute(
    `INSERT INTO game_sessions (user_id, game_id, difficulty, seed, status, started_at, finished_at)
     VALUES (?, ?, ?, ?, 'completed', ?, ?)`, [userId, gameId, difficulty, seed, startedAt, finishedAt],
  );
  const sessionId = entry.insertId;
  await connection.execute(
    `INSERT INTO scores (session_id, user_id, game_id, difficulty, score, duration_sec, mistakes, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?)`, [sessionId, userId, gameId, difficulty, score, duration, mistakes, finishedAt],
  );
  if (game === 'rubik') {
    await connection.execute(
      'INSERT INTO rubik_ranked_progress (session_id, facelets, move_no) VALUES (?, ?, 1)',
      [sessionId, solvedFacelets],
    );
  }
}

export async function prepareRubikFinish(pool, request, accessToken) {
  const root = '/api/games/rubik/ranked';
  const started = await request(`${root}/new`, { body: {}, accessToken });
  assert.equal(started.status, 201);
  const { sessionId } = await started.json();
  const facelets = applyRankedTurn(solvedFacelets, toCubeMove("R'"));
  await pool.execute('UPDATE rubik_ranked_progress SET facelets = ? WHERE session_id = ?', [facelets, sessionId]);
  return async (duration) => {
    await pool.execute(
      'UPDATE game_sessions SET started_at = TIMESTAMPADD(SECOND, ?, UTC_TIMESTAMP(3)) WHERE id = ?',
      [-duration, sessionId],
    );
    const result = await request(`${root}/${sessionId}/move`, { accessToken, body: { moveNo: 1, move: 'R' } });
    assert.equal(result.status, 200);
    const round = await result.json();
    assert.equal(round.result?.durationSec, duration);
    return { round, sessionId };
  };
}
