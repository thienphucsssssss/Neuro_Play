import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { test } from 'node:test';
import express from 'express';
import { createApp } from '../src/app.ts';
import { markBadgeDirty } from '../src/badges/dirty.ts';
import { processBadgeWork } from '../src/badges/worker.ts';
import { transact } from '../src/config/transaction.ts';
import {
  applyMigrations, createBadgeFixturePool, loginBadgePlayer, prepareRubikFinish, registerBadgePlayer,
  seedCompletedRound,
} from '../test-support/badge-fixtures.mjs';
import { close, serve } from '../test-support/http.mjs';

const {
  BADGES_TEST_DB_HOST = '127.0.0.1',
  BADGES_TEST_DB_PORT,
  BADGES_TEST_DB_USER,
  BADGES_TEST_DB_PASSWORD,
} = process.env;
assert.ok(BADGES_TEST_DB_USER && BADGES_TEST_DB_PASSWORD,
  'Configure BADGES_TEST_DB_USER and BADGES_TEST_DB_PASSWORD for an isolated server with CREATE and DROP privileges.');
const port = Number(BADGES_TEST_DB_PORT);
assert.ok(Number.isInteger(port) && port >= 1 && port <= 65535, 'Invalid BADGES_TEST_DB_PORT.');
const dbOptions = {
  host: BADGES_TEST_DB_HOST, port, user: BADGES_TEST_DB_USER, password: BADGES_TEST_DB_PASSWORD,
};
const badgesPath = '/api/badges/me';
const rewardPath = '/api/rewards';
const claimsPath = `${badgesPath}/claims`;
const presentationsPath = `${badgesPath}/presentations`;
const framePath = `${badgesPath}/frame`;
const recordId = 'rubik_record';

async function startBadgeApi(context, migrationPath) {
  const admin = createBadgeFixturePool(dbOptions);
  const database = `neuro_badge_${migrationPath}_${randomBytes(8).toString('hex')}_test`;
  let created = false;
  let pool;
  let server;
  context.after(async () => {
    try {
      if (server) await close(server);
    } finally {
      try {
        if (pool) await pool.end();
        if (created) await admin.query('DROP DATABASE ??', [database]);
      } finally {
        await admin.end();
      }
    }
  });
  await admin.query('CREATE DATABASE ??', [database]);
  created = true;
  pool = createBadgeFixturePool({ ...dbOptions, database });
  const app = express();
  app.use(claimsPath, (request, response, next) => {
    if (request.get('x-badge-test-drop-response') === '1') {
      const json = response.json.bind(response);
      response.json = body => response.statusCode === 200 ? response.destroy() : json(body);
    }
    next();
  });
  app.use(createApp({
    pool,
    jwtSecrets: { access: randomBytes(32), refresh: randomBytes(32) },
    solveCube: async () => ({ moves: [], durationMs: 0 }),
  }));
  const listening = await serve(app);
  server = listening.server;
  return { pool, request: listening.request };
}

function account(username) {
  return { username, email: `${username}@example.test`, password: randomBytes(24).toString('base64url') };
}

async function json(responsePromise, status = 200) {
  const response = await responsePromise;
  const body = await response.text();
  assert.equal(response.status, status, body);
  return JSON.parse(body);
}

async function readBadges(request, accessToken) {
  const response = await request(badgesPath, { accessToken });
  assert.equal(response.headers.get('cache-control'), 'no-store');
  const body = await json(response);
  assert.ok(Number.isFinite(Date.parse(body.syncedAt)));
  return body;
}

function progress(snapshot, badgeId = recordId) {
  const entry = snapshot.progress.find(item => item.badgeId === badgeId);
  assert.ok(entry, `Missing progress for ${badgeId}.`);
  return entry;
}

function claim(request, accessToken, eventId, headers) {
  return request(claimsPath, { accessToken, body: { eventId }, headers });
}

async function present(request, accessToken, eventId, action, expected = 204) {
  const response = await request(presentationsPath, { accessToken, body: { eventId, action } });
  assert.equal(response.status, expected, await response.text());
}

function equip(request, accessToken, badgeId) {
  return request(framePath, { method: 'PATCH', accessToken, body: { badgeId } });
}

test('fresh schema applies ordered migrations and keeps live badge rewards account scoped', async (context) => {
  const { pool, request } = await startBadgeApi(context, 'clean');
  await applyMigrations(pool);
  const owner = account('badge_owner');
  const { accessToken: first } = await registerBadgePlayer(request, owner);
  const second = await loginBadgePlayer(request, owner);
  const { accessToken: outsider } = await registerBadgePlayer(request, account('badge_other'));

  assert.equal((await request(badgesPath)).status, 401);
  assert.equal((await claim(request, undefined, 'missing')).status, 401);
  assert.equal((await equip(request, undefined, null)).status, 401);
  const initial = await readBadges(request, first);
  assert.ok(initial.catalogVersion);
  assert.equal(initial.catalog.length, 40);
  assert.equal(initial.catalog.filter(item => item.enabled).length, 31);
  assert.equal(initial.badgeXp, 0);
  assert.equal(initial.backfillNotice, null);
  assert.equal(initial.equippedFrameId, null);
  assert.deepEqual(initial.pending, []);
  assert.deepEqual(progress(initial), {
    badgeId: recordId, value: null, tier: 0, unlockedAt: {}, claimedTiers: [],
  });

  const { localDate } = await json(request(rewardPath, { accessToken: first }));
  const { balance } = await json(request(`${rewardPath}/check-in`, {
    accessToken: first, body: { localDate },
  }));
  assert.ok(balance > 0);

  const finish = await prepareRubikFinish(pool, request, first);
  const whilePlaying = await readBadges(request, first);
  assert.equal(progress(whilePlaying).value, null);
  assert.deepEqual(whilePlaying.pending, []);
  await finish(90);

  const unlocked = await readBadges(request, second);
  assert.equal(unlocked.badgeXp, 0);
  assert.equal(unlocked.backfillNotice, null);
  assert.equal(progress(unlocked).value, 90);
  assert.equal(progress(unlocked).tier, 3);
  assert.deepEqual(progress(unlocked).claimedTiers, []);
  assert.equal(Object.values(progress(unlocked).unlockedAt).filter(Boolean).length, 3);
  assert.equal(unlocked.pending.length, 1);
  const [event] = unlocked.pending;
  assert.ok(event.eventId && event.frameId);
  assert.deepEqual(event, {
    eventId: event.eventId, badgeId: recordId, previousTier: 0, tier: 3, xp: 140,
    frameId: event.frameId, state: 'pending',
  });

  assert.equal((await equip(request, first, recordId)).status, 409);
  assert.equal((await equip(request, outsider, recordId)).status, 409);
  assert.equal((await claim(request, outsider, event.eventId)).status, 404);
  await present(request, outsider, event.eventId, 'deferClaim', 404);
  const other = await readBadges(request, outsider);
  assert.equal(other.badgeXp, 0);
  assert.equal(progress(other).value, null);
  assert.deepEqual(other.pending, []);

  await present(request, first, event.eventId, 'deferClaim');
  await present(request, second, event.eventId, 'deferClaim');
  const deferred = await readBadges(request, second);
  assert.equal(deferred.badgeXp, 0);
  assert.deepEqual(deferred.pending, [{ ...event, state: 'deferred' }]);
  assert.equal((await request(claimsPath, {
    accessToken: first, body: { eventId: event.eventId, xp: 9999, tier: 3 },
  })).status, 400);

  await assert.rejects(claim(request, first, event.eventId, { 'x-badge-test-drop-response': '1' }), TypeError);
  const claimed = await readBadges(request, second);
  assert.equal(claimed.badgeXp, 140);
  assert.deepEqual(progress(claimed).claimedTiers, [1, 2, 3]);
  assert.deepEqual(claimed.pending, []);
  assert.equal(claimed.equippedFrameId, null);
  const receipt = await json(claim(request, second, event.eventId));
  assert.deepEqual(receipt, {
    eventId: event.eventId, badgeId: recordId, tier: 3, awardedXp: 140, badgeXp: 140, frameId: event.frameId,
  });
  assert.deepEqual(await json(claim(request, first, event.eventId)), receipt);
  assert.equal((await json(equip(request, second, recordId))).equippedFrameId, event.frameId);
  assert.equal((await readBadges(request, first)).equippedFrameId, event.frameId);
  assert.equal((await readBadges(request, outsider)).equippedFrameId, null);
  assert.equal((await json(equip(request, first, null))).equippedFrameId, null);

  // Zero and exactly 180 seconds do not count towards the strict speed rule.
  for (const duration of [0, 180, 179, 100]) {
    await (await prepareRubikFinish(pool, request, first))(duration);
  }
  const next = await readBadges(request, first);
  assert.equal(progress(next).value, 90);
  assert.equal(progress(next, 'rubik_speed').value, 3);
  assert.equal(progress(next, 'flawless').value, 0);
  assert.equal(next.badgeXp, 140);
  const [speed] = next.pending;
  assert.equal(next.pending.length, 1);
  assert.equal(speed.badgeId, 'rubik_speed');
  assert.equal(speed.xp, 20);
  const [speedReceipt, concurrentReceipt] = await Promise.all([
    json(claim(request, first, speed.eventId)),
    json(claim(request, second, speed.eventId)),
  ]);
  assert.equal(speedReceipt.badgeXp, 160);
  assert.equal(speedReceipt.awardedXp, 20);
  assert.deepEqual(concurrentReceipt, speedReceipt);
  assert.deepEqual(await json(claim(request, second, event.eventId)), receipt);
  assert.equal((await readBadges(request, second)).badgeXp, 160);
  assert.equal((await json(request(rewardPath, { accessToken: second }))).balance, balance);
});

test('upgrade from migration 012 earns historical rewards once and preserves a concurrent live unlock', async (context) => {
  const { pool, request } = await startBadgeApi(context, 'upgrade');
  await applyMigrations(pool, 1, 12);
  const gold = await registerBadgePlayer(request, account('badge_legacy_gold'));
  const silver = await registerBadgePlayer(request, account('badge_legacy_silver'));
  const finishedAt = new Date(Date.now() - 86_400_000);
  for (const { userId, duration } of [{ userId: gold.id, duration: 90 }, { userId: silver.id, duration: 120 }]) {
    await seedCompletedRound(pool, userId, { game: 'rubik', difficulty: 'medium', finishedAt, duration });
    await pool.execute(
      'INSERT INTO reward_events (user_id, event_key, delta, receipt, created_at) VALUES (?, ?, 10, ?, ?)',
      [userId, `checkin:${finishedAt.toISOString().slice(0, 10)}`,
        JSON.stringify({ streak: 1, bonusPoints: 0 }), finishedAt],
    );
  }
  await applyMigrations(pool, 13);

  const finish = await prepareRubikFinish(pool, request, silver.accessToken);
  await Promise.all([processBadgeWork(pool), finish(90)]);
  await processBadgeWork(pool);
  const historical = await readBadges(request, gold.accessToken);
  assert.equal(historical.badgeXp, 140);
  assert.equal(progress(historical).value, 90);
  assert.equal(progress(historical).tier, 3);
  assert.deepEqual(progress(historical).claimedTiers, [1, 2, 3]);
  assert.deepEqual(Object.values(progress(historical).unlockedAt), Array(3).fill(finishedAt.toISOString()));
  assert.deepEqual(historical.pending, []);
  assert.equal(historical.equippedFrameId, null);
  assert.equal(historical.backfillNotice.count, 1);
  const noticeId = historical.backfillNotice.eventId;
  assert.ok(noticeId);
  await processBadgeWork(pool);
  assert.deepEqual((await readBadges(request, gold.accessToken)).backfillNotice, historical.backfillNotice);
  await present(request, silver.accessToken, noticeId, 'ackBackfill', 404);
  await present(request, gold.accessToken, noticeId, 'ackBackfill');
  await present(request, gold.accessToken, noticeId, 'ackBackfill');
  await processBadgeWork(pool);
  const acknowledged = await readBadges(request, gold.accessToken);
  assert.equal(acknowledged.backfillNotice, null);
  assert.equal(acknowledged.badgeXp, 140);
  assert.equal((await json(request(rewardPath, { accessToken: gold.accessToken }))).balance, 10);

  const duringBackfill = await readBadges(request, silver.accessToken);
  assert.equal(duringBackfill.badgeXp, 60);
  assert.equal(duringBackfill.backfillNotice.count, 1);
  assert.deepEqual(progress(duringBackfill).claimedTiers, [1, 2]);
  assert.equal(progress(duringBackfill).tier, 3);
  assert.equal(duringBackfill.pending.length, 1);
  const [event] = duringBackfill.pending;
  assert.deepEqual([event.badgeId, event.previousTier, event.tier, event.xp], [recordId, 2, 3, 80]);
  const receipt = await json(claim(request, silver.accessToken, event.eventId));
  assert.equal(receipt.badgeXp, 140);
  assert.equal(receipt.awardedXp, 80);
  await processBadgeWork(pool);
  const refreshed = await readBadges(request, silver.accessToken);
  assert.equal(refreshed.badgeXp, 140);
  assert.deepEqual(refreshed.pending, []);
  assert.deepEqual(progress(refreshed).claimedTiers, [1, 2, 3]);
  assert.equal((await json(request(rewardPath, { accessToken: silver.accessToken }))).balance, 10);
  const [[rollout]] = await pool.query('SELECT * FROM badge_rollout WHERE id = 1');
  assert.equal(rollout.backfill_cursor, rollout.backfill_max_user_id);
  await applyMigrations(pool, 13, 13);
  const [[rerun]] = await pool.query('SELECT * FROM badge_rollout WHERE id = 1');
  assert.deepEqual(rerun, rollout);
});

test('late evidence can add a tier on an existing source without duplicating either reward', async (context) => {
  const { pool, request } = await startBadgeApi(context, 'late');
  await applyMigrations(pool);
  const { id, accessToken } = await registerBadgePlayer(request, account('badge_late'));
  const badgeId = 'never_tired';
  const [[{ cutoffAt }]] = await pool.query('SELECT cutoff_at AS cutoffAt FROM badge_rollout WHERE id = 1');
  const baseTime = cutoffAt.getTime();

  async function commitRounds(rounds) {
    await transact(pool, async (connection) => {
      await connection.execute('SELECT id FROM users WHERE id = ? FOR UPDATE', [id]);
      for (const [seconds, millisecondsAfterCutoff] of rounds) {
        await seedCompletedRound(connection, id, {
          game: 'sudoku', difficulty: 'easy', mistakes: 1,
          finishedAt: new Date(baseTime + millisecondsAfterCutoff), duration: seconds,
        });
      }
      await markBadgeDirty(connection, id);
    });
  }

  await commitRounds([[118 * 60, 1], [59 * 60, 3]]);
  const initial = await readBadges(request, accessToken);
  assert.equal(progress(initial, badgeId).value, 177);
  assert.equal(progress(initial, badgeId).tier, 1);
  assert.equal(initial.pending.length, 1);
  const [bronze] = initial.pending;
  assert.deepEqual([bronze.badgeId, bronze.previousTier, bronze.tier, bronze.xp], [badgeId, 0, 1, 20]);

  // This round is committed later, but finished before the score that unlocked Bronze.
  await commitRounds([[3 * 60, 2]]);
  const updated = await readBadges(request, accessToken);
  assert.equal(progress(updated, badgeId).value, 180);
  assert.equal(progress(updated, badgeId).tier, 2);
  assert.equal(updated.badgeXp, 0);
  assert.equal(updated.pending.length, 2);
  const [retained, silver] = updated.pending;
  assert.deepEqual(retained, bronze);
  assert.notEqual(silver.eventId, bronze.eventId);
  assert.deepEqual([silver.badgeId, silver.previousTier, silver.tier, silver.xp], [badgeId, 1, 2, 40]);
  const [sources] = await pool.execute(
    'SELECT source_key AS sourceKey, tier FROM badge_presentations WHERE user_id = ? AND badge_id = ? ORDER BY tier',
    [id, badgeId],
  );
  assert.equal(sources.length, 2);
  assert.equal(sources[0].sourceKey, sources[1].sourceKey);
  assert.deepEqual(sources.map(row => row.tier), [1, 2]);

  const silverReceipt = await json(claim(request, accessToken, silver.eventId));
  assert.deepEqual([silverReceipt.awardedXp, silverReceipt.badgeXp], [40, 40]);
  const bronzeReceipt = await json(claim(request, accessToken, bronze.eventId));
  assert.deepEqual([bronzeReceipt.awardedXp, bronzeReceipt.badgeXp], [20, 60]);
  assert.deepEqual(await json(claim(request, accessToken, bronze.eventId)), bronzeReceipt);
  assert.deepEqual(await json(claim(request, accessToken, silver.eventId)), silverReceipt);
  const settled = await readBadges(request, accessToken);
  assert.equal(settled.badgeXp, 60);
  assert.deepEqual(progress(settled, badgeId).claimedTiers, [1, 2]);
  assert.deepEqual(settled.pending, []);
});
