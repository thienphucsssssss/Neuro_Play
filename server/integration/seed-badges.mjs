import assert from 'node:assert/strict';
import { markBadgeDirty } from '../src/badges/dirty.ts';
import { transact } from '../src/config/transaction.ts';
import { createBadgeFixturePool, registerBadgePlayer, seedCompletedRound } from '../test-support/badge-fixtures.mjs';

// Run against the local QA API after the badge migrations have been applied.
// node --env-file=.env.badges-qa integration/seed-badges.mjs <scenario>
const [scenario] = process.argv.slice(2);
assert.ok(['empty', 'showcase', 'promote', 'rubik-jump', 'multi-unlock'].includes(scenario),
  'Choose a badge fixture scenario: empty, showcase, promote, rubik-jump, or multi-unlock.');

const {
  DB_HOST = '127.0.0.1', DB_PORT, DB_NAME, DB_USER, DB_PASSWORD,
  BADGE_FIXTURE_API_URL, BADGE_FIXTURE_USERNAME, BADGE_FIXTURE_PASSWORD,
} = process.env;
const loopback = ['127.0.0.1', 'localhost', '::1', '[::1]'];
assert.ok(loopback.includes(DB_HOST), 'Use the local QA MySQL server.');
assert.match(DB_NAME ?? '', /^[a-z0-9_]+_qa$/i, 'Use a dedicated MySQL schema ending in _qa.');
assert.ok(DB_PORT && DB_USER && DB_PASSWORD, 'Configure DB_PORT, DB_USER and DB_PASSWORD for the QA schema.');
assert.match(BADGE_FIXTURE_USERNAME ?? '', /^badgeqa_[a-z0-9_]{1,24}$/,
  'Set BADGE_FIXTURE_USERNAME to a test account starting with badgeqa_.');
assert.ok(BADGE_FIXTURE_PASSWORD && [...BADGE_FIXTURE_PASSWORD].length >= 15
  && Buffer.byteLength(BADGE_FIXTURE_PASSWORD) <= 72, 'Configure BADGE_FIXTURE_PASSWORD.');
const api = new URL(BADGE_FIXTURE_API_URL ?? 'http://127.0.0.1:3000');
assert.ok(api.protocol === 'http:' && loopback.includes(api.hostname) && !api.username && !api.password,
  'Use the local QA API.');

const pool = createBadgeFixturePool({
  host: DB_HOST, port: Number(DB_PORT), database: DB_NAME, user: DB_USER, password: DB_PASSWORD,
});

function request(path, { body, accessToken } = {}) {
  const headers = {};
  if (body !== undefined) headers['content-type'] = 'application/json';
  if (accessToken !== undefined) headers.authorization = `Bearer ${accessToken}`;
  return fetch(new URL(path, api), {
    method: body === undefined ? 'GET' : 'POST', headers, body: JSON.stringify(body), redirect: 'error',
  });
}

async function readBadges(accessToken) {
  const response = await request('/api/badges/me', { accessToken });
  assert.equal(response.status, 200);
  return response.json();
}

async function seedRounds(userId, rounds) {
  await transact(pool, async (connection) => {
    const [[row]] = await connection.execute('SELECT username FROM users WHERE id = ? FOR UPDATE', [userId]);
    assert.equal(row?.username, BADGE_FIXTURE_USERNAME, 'The QA API and fixture must use the same MySQL schema.');
    for (const round of rounds) {
      const [[existing]] = await connection.execute(
        'SELECT id FROM game_sessions WHERE user_id = ? AND seed = ? LIMIT 1', [userId, round.seed],
      );
      if (!existing) await seedCompletedRound(connection, userId, round);
    }
    await markBadgeDirty(connection, userId);
  });
}

async function seedShowcase(userId) {
  const [[rollout]] = await pool.query('SELECT cutoff_at FROM badge_rollout WHERE id = 1');
  const oldTime = rollout.cutoff_at.getTime() - 86_400_000;
  await seedRounds(userId, [
    ...Array.from({ length: 5 }, (_, index) => ({
      game: 'sudoku', difficulty: 'easy', mistakes: 1, duration: 2862,
      finishedAt: new Date(oldTime - index * 3600_000), seed: `badge-qa-showcase-time-${index}`,
    })),
    {
      game: 'rubik', difficulty: 'medium', duration: 90, score: 905,
      finishedAt: new Date(oldTime), seed: 'badge-qa-showcase-record',
    },
  ]);
}

try {
  const username = BADGE_FIXTURE_USERNAME;
  const { id, accessToken } = await registerBadgePlayer(request, {
    username, email: `${username}@example.test`, password: BADGE_FIXTURE_PASSWORD, displayName: 'Kiểm thử Huy hiệu',
  }, { allowExisting: true });

  if (scenario === 'showcase' || scenario === 'promote') {
    await seedShowcase(id);
    const showcase = await readBadges(accessToken);
    const time = showcase.progress.find(entry => entry.badgeId === 'never_tired');
    if (scenario === 'promote' && time.tier < 3) {
      assert.equal(time.value, 240);
      assert.equal(time.tier, 2);
      await seedRounds(id, [{
        game: 'sudoku', difficulty: 'easy', mistakes: 1, duration: 3600,
        finishedAt: new Date(), seed: 'badge-qa-showcase-promote',
      }]);
    }
  } else if (scenario === 'rubik-jump') {
    await readBadges(accessToken);
    await seedRounds(id, [{
      game: 'rubik', difficulty: 'medium', duration: 90, score: 905,
      finishedAt: new Date(), seed: 'badge-qa-rubik-jump',
    }]);
  } else if (scenario === 'multi-unlock') {
    await readBadges(accessToken);
    const finishedAt = new Date();
    await seedRounds(id, Array.from({ length: 3 }, (_, index) => ({
      game: 'sudoku', difficulty: 'easy', duration: 90, mistakes: 0,
      finishedAt, seed: `badge-qa-multi-${index}`,
    })));
  }

  const snapshot = await readBadges(accessToken);
  const badge = id => snapshot.progress.find(entry => entry.badgeId === id);
  if (scenario === 'empty') assert.ok(snapshot.progress.every(entry => entry.tier === 0));
  if (scenario === 'showcase') {
    assert.equal(badge('never_tired').value, 240);
    assert.deepEqual(badge('never_tired').claimedTiers, [1, 2]);
    assert.equal(badge('sudoku_easy').value, 5);
    assert.deepEqual(badge('rubik_record').claimedTiers, [1, 2, 3]);
  }
  if (scenario === 'promote') assert.equal(badge('never_tired').tier, 3);
  if (scenario === 'rubik-jump') assert.equal(badge('rubik_record').tier, 3);
  if (scenario === 'multi-unlock') {
    assert.deepEqual(
      snapshot.pending.filter(event => event.state === 'pending').map(event => event.badgeId).sort(),
      ['flawless', 'sudoku_clean', 'sudoku_speed'],
    );
  }
  console.log(JSON.stringify({
    scenario,
    badgeXp: snapshot.badgeXp,
    backfillCount: snapshot.backfillNotice?.count ?? 0,
    pending: snapshot.pending.map(({ badgeId, previousTier, tier, xp, state }) => ({ badgeId, previousTier, tier, xp, state })),
  }, null, 2));
} finally {
  await pool.end();
}
