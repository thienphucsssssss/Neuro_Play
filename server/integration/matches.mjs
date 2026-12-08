import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { after, before, test } from 'node:test';
import { createPool } from 'mysql2/promise';
import { Server as SocketServer } from 'socket.io';
import { io } from 'socket.io-client';
import { createApp } from '../src/app.ts';
import { createTokens } from '../src/auth/tokens.ts';
import { attachMatches } from '../src/matches/realtime.ts';
import { MatchStore } from '../src/matches/store.ts';
import { generateSudoku } from '../src/sudoku/generator.ts';
import { serve } from '../test-support/http.mjs';

const env = process.env;
assert.match(env.AUTH_TEST_DB_NAME ?? '', /^[A-Za-z0-9_]+_test$/);
assert.notEqual(env.AUTH_TEST_DB_NAME.toLowerCase(), env.DB_NAME?.toLowerCase());
assert.ok(env.AUTH_TEST_DB_USER && env.AUTH_TEST_DB_PASSWORD);
const pool = createPool({
  host: env.AUTH_TEST_DB_HOST ?? '127.0.0.1',
  port: Number(env.AUTH_TEST_DB_PORT ?? 3307),
  database: env.AUTH_TEST_DB_NAME,
  user: env.AUTH_TEST_DB_USER,
  password: env.AUTH_TEST_DB_PASSWORD,
  timezone: 'Z',
  supportBigNumbers: true,
  bigNumberStrings: true,
});
const jwtSecrets = { access: randomBytes(32), refresh: randomBytes(32) };
const prefix = `m${randomBytes(5).toString('hex')}`;
let fixture = 0;
const cleanupMatches = new Set();

before(async () => {
  await pool.query('SELECT elo FROM users LIMIT 0');
  await pool.query('SELECT id, game FROM matches LIMIT 0');
  await pool.query('SELECT user_id FROM caro_ratings LIMIT 0');
});

after(async () => {
  try {
    for (const id of cleanupMatches) await pool.execute('DELETE FROM matches WHERE id = ?', [id]);
    await pool.execute('DELETE FROM users WHERE username LIKE ?', [`${prefix}%`]);
  } finally {
    await pool.end();
  }
});

async function setup(context, { accessTtl } = {}) {
  let now = Date.now();
  const store = new MatchStore(pool, () => now);
  const app = createApp({ pool, jwtSecrets, matches: store, accessTokenTtlSeconds: accessTtl });
  const { request, server } = await serve(app);
  const ioServer = new SocketServer(server);
  const detach = attachMatches(ioServer, pool, createTokens(jwtSecrets, accessTtl), store);
  const clients = [];
  context.after(async () => {
    for (const client of clients) client.disconnect();
    detach();
    await ioServer.close();
  });

  async function json(path, { expected = 200, ...options } = {}) {
    const response = await request(path, options);
    const body = response.status === 204 ? null : await response.json();
    assert.equal(response.status, expected, JSON.stringify(body));
    return body;
  }

  async function account() {
    const username = `${prefix}_${++fixture}`;
    const password = 'integration test password';
    const { user } = await json('/api/auth/register', {
      body: { username, email: `${username}@example.test`, password }, expected: 201,
    });
    const { accessToken, refreshToken } = await json('/api/auth/login', {
      body: { identifier: username, password },
    });
    return { ...user, accessToken, refreshToken };
  }

  function client(user) {
    const socket = io(`http://127.0.0.1:${server.address().port}/matches`, {
      transports: ['websocket'], auth: { token: user.accessToken },
      reconnection: false, forceNew: true, autoConnect: false,
    });
    clients.push(socket);
    return socket;
  }

  async function connect(user) {
    const socket = client(user);
    await new Promise((resolve, reject) => {
      socket.once('connect', resolve).once('connect_error', reject);
      socket.connect();
    });
    return socket;
  }

  async function invite(host, guest, requestId = randomUUID(), game = 'sudoku') {
    const match = await json('/api/matches', {
      body: game === 'caro'
        ? { username: guest.username, game, requestId }
        : { username: guest.username, difficulty: 'easy', requestId },
      accessToken: host.accessToken, expected: 201,
    });
    cleanupMatches.add(match.id);
    return match;
  }

  async function accept(guest, match, expected = 200) {
    return json(`/api/matches/${match.id}/accept`, { accessToken: guest.accessToken, body: {}, expected });
  }

  async function snapshot(user, match, expected = 200) {
    return json(`/api/matches/${match.id}`, { accessToken: user.accessToken, expected });
  }

  async function advance(ms) {
    now += ms;
    await store.sweep();
  }

  return { json, account, client, connect, invite, accept, snapshot, advance, store };
}

async function event(socket, name, id) {
  const signal = AbortSignal.timeout(5_000);
  return new Promise((resolve, reject) => {
    const listener = (match) => {
      if (id && match.id !== id) return;
      signal.removeEventListener('abort', expired);
      socket.off(name, listener);
      resolve(match);
    };
    const expired = () => {
      socket.off(name, listener);
      reject(new Error(`Timed out waiting for ${name}`));
    };
    signal.addEventListener('abort', expired, { once: true });
    socket.on(name, listener);
  });
}

async function send(socket, name, id, extra, errorStatus) {
  const reply = await socket.timeout(5_000).emitWithAck(`match:${name}`, { matchId: id, ...extra });
  if (errorStatus) assert.equal(reply.status, errorStatus, JSON.stringify(reply));
  else assert.ok(reply.match, JSON.stringify(reply));
  return reply.match;
}

async function start(api, host, guest) {
  const a = await api.connect(host);
  const b = await api.connect(guest);
  const announced = event(b, 'match:invite');
  const match = await api.invite(host, guest);
  assert.equal((await announced).id, match.id);
  const waiting = await api.accept(guest, match);
  await send(a, 'join', match.id);
  await send(b, 'join', match.id);
  await send(a, 'ready', match.id);
  const countdown = await send(b, 'ready', match.id);
  assert.equal(countdown.status, 'countdown');
  assert.equal(countdown.puzzle, null);
  const begin = [event(a, 'match:start', match.id), event(b, 'match:start', match.id)];
  await api.advance(3_000);
  const [left, right] = await Promise.all(begin);
  assert.equal(left.startsAt, right.startsAt);
  assert.equal(left.puzzle, right.puzzle);
  assert.match(left.puzzle, /^[0-9]{81}$/);
  assert.equal(Object.hasOwn(left, 'seed'), false);
  assert.equal(Object.hasOwn(left.opponent, 'board'), false);
  const [[{ seed }]] = await pool.execute('SELECT seed FROM matches WHERE id = ?', [match.id]);
  const { solution } = generateSudoku(seed, 'easy');
  const blanks = [...left.puzzle].flatMap((value, cell) => value === '0' ? [cell] : []);
  return { a, b, match, waiting, solution, blanks, left, right };
}

async function solve(socket, round, startIndex = 0) {
  for (const [index, cellIndex] of round.blanks.entries()) {
    await send(socket, 'move', round.match.id, {
      cellIndex, value: round.solution[cellIndex], moveNo: index + 1 + startIndex,
    });
  }
}

test('two authenticated players receive one puzzle and concurrent finish retries settle Elo once', async (context) => {
  const api = await setup(context);
  const host = await api.account();
  const guest = await api.account();
  const outsider = await api.account();
  const ratingPath = '/api/leaderboard/elo';
  assert.equal((await api.json(ratingPath, { accessToken: host.accessToken })).me, null);
  const round = await start(api, host, guest);
  const { a, b, match, blanks, solution } = round;
  await api.snapshot(outsider, match, 404);
  const c = await api.connect(outsider);
  await send(c, 'join', match.id, {}, 404);
  const move = { cellIndex: blanks[0], value: solution[blanks[0]], moveNo: 2 };
  await send(a, 'move', match.id, move, 409);
  const first = { ...move, moveNo: 1, value: solution[blanks[0]] % 9 + 1 };
  assert.equal((await send(b, 'move', match.id, first)).me.mistakes, 1);
  assert.equal((await send(b, 'move', match.id, first)).me.mistakes, 1);
  await send(b, 'move', match.id, { ...first, value: 0 }, 409);
  await solve(a, round);
  const final = [event(a, 'match:result', match.id), event(b, 'match:result', match.id)];
  await api.advance(1_000);
  await solve(b, round, 1);
  await Promise.all([send(a, 'finish', match.id), send(b, 'finish', match.id), api.store.sweep()]);
  const [win, loss] = await Promise.all(final);
  assert.deepEqual(win.result, { outcome: 'win', eloBefore: 1000, eloAfter: 1016 });
  assert.deepEqual(loss.result, { outcome: 'loss', eloBefore: 1000, eloAfter: 984 });
  const reopened = await api.connect(guest);
  assert.deepEqual((await send(reopened, 'finish', match.id)).result, loss.result);
  assert.equal(loss.me.mistakes, 1);
  const [results] = await pool.execute(
    'SELECT outcome, score, duration_sec, mistakes, elo_after FROM match_results WHERE match_id = ? ORDER BY elo_after DESC',
    [match.id],
  );
  assert.deepEqual(results, [
    { outcome: 'win', score: 1000, duration_sec: 0, mistakes: 0, elo_after: 1016 },
    { outcome: 'loss', score: 948, duration_sec: 1, mistakes: 1, elo_after: 984 },
  ]);
  const { user } = await api.json('/api/auth/me', { accessToken: host.accessToken });
  assert.equal(user.elo, 1016);
  const board = await api.json(ratingPath, { accessToken: host.accessToken });
  const opponent = await api.json(ratingPath, { accessToken: guest.accessToken });
  assert.equal(board.me.elo, 1016);
  assert.equal(opponent.me.elo, 984);
  assert.ok(board.me.rank < opponent.me.rank);
  assert.deepEqual(await api.json('/api/games/sudoku/recommendation', { accessToken: host.accessToken }),
    { difficulty: 'easy', sampleCount: 0, reason: 'new_player' });
});

test('ELO standings share ranks, paginate by position and return the viewer outside page one', async (context) => {
  const api = await setup(context);
  const viewer = await api.account();
  const cancelled = await api.account();
  const others = [];
  const highest = 1_000_000;
  for (let i = 0; i < 21; i++) {
    const name = `${prefix}_leader${i}`;
    const [result] = await pool.execute(
      'INSERT INTO users (username, email, password_hash, display_name, elo) VALUES (?, ?, ?, ?, ?)',
      [name, `${name}@example.test`, 'fixture', `Người chơi ${i}`, highest - (i === 1 ? 0 : i)],
    );
    others.push(String(result.insertId));
  }
  await pool.execute('UPDATE users SET elo = ? WHERE id = ?', [highest - 21, viewer.id]);
  await pool.execute('UPDATE users SET elo = ? WHERE id = ?', [highest + 1, cancelled.id]);

  async function recordedMatch(ids, outcome) {
    const id = randomUUID();
    cleanupMatches.add(id);
    const puzzle = '0'.repeat(81);
    await pool.execute(
      `INSERT INTO matches (id, difficulty, seed, puzzle, status, created_at, invite_until)
       VALUES (?, 'easy', 'fixture', ?, 'ended', 0, 0)`, [id, puzzle],
    );
    for (const [index, userId] of ids.entries()) {
      await pool.execute('INSERT INTO match_players (match_id, user_id, role, board) VALUES (?, ?, ?, ?)',
        [id, userId, index === 0 ? 'host' : 'guest', puzzle]);
      await pool.execute(
        `INSERT INTO match_results (match_id, user_id, outcome, mistakes, elo_before, elo_after)
         VALUES (?, ?, ?, 0, 1000, 1000)`, [id, userId, outcome],
      );
    }
  }

  const rated = [...others, viewer.id];
  for (let i = 0; i < rated.length; i += 2) await recordedMatch(rated.slice(i, i + 2), 'draw');
  await recordedMatch([cancelled.id, viewer.id], 'cancelled');

  const path = '/api/leaderboard/elo';
  await api.json(path, { expected: 401 });
  await api.json(`${path}?page=0`, { accessToken: viewer.accessToken, expected: 400 });
  const first = await api.json(path, { accessToken: viewer.accessToken });
  assert.equal(first.entries.length, 20);
  assert.equal(first.nextPage, 2);
  assert.deepEqual(first.entries.slice(0, 3).map(({ userId, rank }) => [userId, rank]),
    [[others[0], 1], [others[1], 1], [others[2], 3]]);
  assert.deepEqual(Object.keys(first.entries[0]).sort(), ['avatarUrl', 'displayName', 'elo', 'rank', 'userId']);
  assert.equal(first.me.userId, viewer.id);
  assert.equal(first.me.rank, 22);
  assert.ok(first.entries.every(({ userId }) => userId !== viewer.id && userId !== cancelled.id));
  const second = await api.json(`${path}?page=2`, { accessToken: viewer.accessToken });
  assert.deepEqual(second.entries.slice(0, 2).map((row) => row.userId), [others.at(-1), viewer.id]);
  assert.deepEqual(second.me, first.me);
  assert.equal((await api.json(path, { accessToken: cancelled.accessToken })).me, null);
  const pastEnd = await api.json(`${path}?page=999999`, { accessToken: viewer.accessToken });
  assert.deepEqual(pastEnd, { entries: [], me: first.me, nextPage: null });
});

async function startCaro(api, host, guest) {
  const a = await api.connect(host);
  const b = await api.connect(guest);
  const invitation = event(b, 'match:invite');
  const match = await api.invite(host, guest, randomUUID(), 'caro');
  assert.equal(match.game, 'caro');
  assert.equal((await invitation).id, match.id);
  const quiet = await api.json('/api/matches', { accessToken: guest.accessToken });
  assert.ok(quiet.matches.every((row) => row.id !== match.id));
  const scoped = await api.json('/api/matches?game=caro', { accessToken: guest.accessToken });
  assert.ok(scoped.matches.some((row) => row.id === match.id));
  const waiting = await api.accept(guest, match);
  await send(a, 'join', match.id);
  await send(b, 'join', match.id);
  await send(a, 'ready', match.id);
  const countdown = await send(b, 'ready', match.id);
  assert.equal(countdown.status, 'countdown');
  assert.equal(countdown.board, '0'.repeat(225));
  assert.equal(countdown.turn, null);
  const ready = [event(a, 'match:start', match.id), event(b, 'match:start', match.id)];
  await api.advance(3_000);
  const [left, right] = await Promise.all(ready);
  assert.deepEqual([left.game, left.turn, left.moveNo, left.board], ['caro', 'host', 0, '0'.repeat(225)]);
  assert.equal(left.board, right.board);
  return { a, b, match, waiting, left, right };
}

test('Sudoku and Caro snapshots share only selected badges on HTTP and Socket.IO', async (context) => {
  const api = await setup(context);
  const host = await api.account();
  const guest = await api.account();
  await pool.execute('INSERT INTO badge_accounts (user_id, synced_at) VALUES (?, UTC_TIMESTAMP(3))', [host.id]);
  await pool.execute(
    'INSERT INTO badge_progress VALUES (?, ?, 5, 1), (?, ?, 180, 2), (?, ?, 120, 2)',
    [host.id, 'comeback', host.id, 'never_tired', host.id, 'rubik_record'],
  );
  await pool.execute(
    'INSERT INTO badge_showcase (user_id, slot, badge_id) VALUES (?, 1, ?), (?, 2, ?)',
    [host.id, 'rubik_record', host.id, 'comeback'],
  );
  const expected = [
    { badgeId: 'rubik_record', nameVi: 'Kỷ Lục Gia Thiên Hạ', icon: 'medal', tier: 2 },
    { badgeId: 'comeback', nameVi: 'Thường Triều Vương Giả', icon: 'calendar-check', tier: 1 },
  ];
  function verify(view, isHost, tier = 2) {
    const players = isHost ? [view.me, view.opponent] : [view.opponent, view.me];
    assert.deepEqual(players.map(player => player.showcase), [[{ ...expected[0], tier }, expected[1]], []]);
  }
  for (const startMatch of [start, startCaro]) {
    const { match, waiting, left, right } = await startMatch(api, host, guest);
    verify(match, true);
    assert.equal(waiting.status, 'waiting');
    verify(waiting, false);
    verify(left, true);
    verify(right, false);
    verify(await api.snapshot(guest, match), false);
    const setTier = (tier) => pool.execute('UPDATE badge_progress SET tier = ? WHERE user_id = ? AND badge_id = ?',
      [tier, host.id, 'rubik_record']);
    await setTier(3);
    const reconnected = await api.connect(guest);
    verify(await send(reconnected, 'join', match.id), false, 3);
    verify(await api.snapshot(host, match), true, 3);
    await api.json(`/api/matches/${match.id}/forfeit`, { accessToken: host.accessToken, body: {} });
    await setTier(2);
  }
});

async function caroLedger(matchId) {
  const [rows] = await pool.execute(
    `SELECT p.role, r.outcome, r.elo_before AS eloBefore, r.elo_after AS eloAfter,
            u.elo AS sudokuElo, cr.elo AS caroElo, cr.rated_matches AS ratedMatches
     FROM match_results r JOIN match_players p ON p.match_id = r.match_id AND p.user_id = r.user_id
     JOIN users u ON u.id = p.user_id LEFT JOIN caro_ratings cr ON cr.user_id = u.id
     WHERE r.match_id = ? ORDER BY FIELD(p.role, 'host', 'guest')`, [matchId]);
  return rows.map((row) => [row.role, row.outcome, row.eloBefore, row.eloAfter, row.sudokuElo, row.caroElo, row.ratedMatches]);
}

test('Caro respects the shared turn and awards separate ELO once for a board win', async (context) => {
  const api = await setup(context);
  const host = await api.account();
  const guest = await api.account();
  const outsider = await api.account();
  const { a, b, match } = await startCaro(api, host, guest);
  await api.snapshot(outsider, match, 404);
  const concurrentSudoku = await api.invite(outsider, guest);
  await api.accept(guest, concurrentSudoku, 409);
  assert.equal((await api.json('/api/leaderboard/elo?game=caro', { accessToken: host.accessToken })).me, null);

  const play = (socket, move) => socket.timeout(5_000).emitWithAck('match:move', { matchId: match.id, ...move });
  assert.ok([409, 422].includes((await play(b, { moveNo: 1, cellIndex: 0, value: 2 })).status));
  const first = { moveNo: 1, cellIndex: 112, value: 1 };
  const broadcast = event(b, 'match:progress', match.id);
  const initial = await send(a, 'move', match.id, first);
  assert.equal(initial.turn, 'guest');
  assert.equal((await broadcast).board[112], '1');
  assert.equal((await send(a, 'move', match.id, first)).moveNo, 1);
  assert.ok([409, 422].includes((await play(b, { moveNo: 2, cellIndex: 112, value: 2 })).status));
  assert.ok([400, 409, 422].includes((await play(b, { moveNo: 2, cellIndex: 0, value: 1 })).status));
  for (let i = 0; i < 4; i++) {
    await send(b, 'move', match.id, { moveNo: 2 * i + 2, cellIndex: i, value: 2 });
    if (i < 3) await send(a, 'move', match.id, { moveNo: 2 * i + 3, cellIndex: 113 + i, value: 1 });
  }

  const last = { moveNo: 9, cellIndex: 116, value: 1 };
  const settled = await Promise.all([send(a, 'move', match.id, last), send(a, 'move', match.id, last)]);
  assert.deepEqual(settled.map(row => row.result.eloAfter), [1016, 1016]);
  assert.deepEqual(settled[0].winningLine, [112, 113, 114, 115, 116]);
  assert.equal(settled[0].turn, null);
  assert.deepEqual(await caroLedger(match.id), [
    ['host', 'win', 1000, 1016, 1000, 1016, 1],
    ['guest', 'loss', 1000, 984, 1000, 984, 1],
  ]);
  const hostBoard = await api.json('/api/leaderboard/elo?game=caro', { accessToken: host.accessToken });
  assert.equal(hostBoard.me.elo, 1016);
  const guestBoard = await api.json('/api/leaderboard/elo?game=caro', { accessToken: guest.accessToken });
  assert.equal(guestBoard.me.elo, 984);
  assert.ok(guestBoard.ahead.elo > guestBoard.me.elo);
  assert.equal((await api.json('/api/leaderboard/elo', { accessToken: host.accessToken })).me, null);
});

test('Caro restores the same board on reconnect, then settles a missed lease or forfeit', async (context) => {
  const api = await setup(context);
  const host = await api.account();
  const guest = await api.account();
  const { a, b, match } = await startCaro(api, host, guest);
  await send(a, 'move', match.id, { moveNo: 1, cellIndex: 224, value: 1 });
  b.disconnect();
  await delay(50);
  await api.advance(20_000);
  const restored = await api.connect(guest);
  const state = await send(restored, 'join', match.id);
  assert.deepEqual([state.board[224], state.moveNo, state.turn], ['1', 1, 'guest']);
  await send(restored, 'move', match.id, { moveNo: 2, cellIndex: 0, value: 2 });
  await send(a, 'heartbeat', match.id);
  restored.disconnect();
  await delay(50);
  await api.advance(40_000);
  await send(a, 'heartbeat', match.id);
  await api.advance(5_001);
  const expired = await api.snapshot(host, match);
  assert.deepEqual([expired.reason, expired.result.outcome, expired.result.eloAfter], ['disconnected', 'win', 1016]);

  const other = await startCaro(api, host, guest);
  const forfeited = await api.json('/api/matches/' + other.match.id + '/forfeit',
    { body: {}, accessToken: host.accessToken });
  assert.equal(forfeited.reason, 'forfeit');
  assert.equal(forfeited.result.outcome, 'loss');
  const ledger = await caroLedger(other.match.id);
  assert.equal(ledger.length, 2);
  assert.deepEqual(ledger.map((row) => row.slice(4)).map(([sudoku, _caro, games]) => [sudoku, games]), [[1000, 2], [1000, 2]]);
});

test('a full legal Caro board draws and eligible players share ELO rank', async (context) => {
  const api = await setup(context);
  const host = await api.account();
  const guest = await api.account();
  const { a, b, match } = await startCaro(api, host, guest);
  const cells = [[], []];
  for (let index = 0; index < 225; index++) {
    const row = Math.floor(index / 15), column = index % 15;
    cells[(row + 2 * column) % 4 < 2 ? 0 : 1].push(index);
  }
  assert.deepEqual(cells.map((group) => group.length), [113, 112]);
  let final;
  for (let index = 0; index < 225; index++) {
    const player = index % 2;
    final = await send(player === 0 ? a : b, 'move', match.id, {
      moveNo: index + 1, cellIndex: cells[player][Math.floor(index / 2)], value: player + 1,
    });
    assert.equal(final.status, index === 224 ? 'ended' : 'playing');
  }
  assert.equal(final.result.outcome, 'draw');
  assert.equal(final.board.includes('0'), false);
  assert.deepEqual(await caroLedger(match.id), [
    ['host', 'draw', 1000, 1000, 1000, 1000, 1],
    ['guest', 'draw', 1000, 1000, 1000, 1000, 1],
  ]);
  const me = (await api.json('/api/leaderboard/elo?game=caro', { accessToken: host.accessToken })).me;
  const other = (await api.json('/api/leaderboard/elo?game=caro', { accessToken: guest.accessToken })).me;
  assert.equal(me.rank, other.rank);
});

test('reconnect restores a private board, accepts exact receipts and settles a missed lease', async (context) => {
  const api = await setup(context);
  const host = await api.account();
  const guest = await api.account();
  const { a, b, match, solution, blanks } = await start(api, host, guest);
  const move = { moveNo: 1, cellIndex: blanks[0], value: solution[blanks[0]] };
  await send(b, 'move', match.id, move);
  const otherDevice = await api.connect(guest);
  await send(otherDevice, 'join', match.id);
  b.disconnect();
  await api.advance(20_000);
  assert.equal((await send(otherDevice, 'heartbeat', match.id)).moveNo, 1);
  otherDevice.disconnect();
  await api.advance(20_000);
  const restored = await api.connect(guest);
  const state = await send(restored, 'join', match.id);
  assert.equal(state.board[move.cellIndex], String(move.value));
  assert.equal(state.me.correctCells, 1);
  assert.equal(state.opponent.correctCells, 0);
  await send(restored, 'move', match.id, move);
  await send(a, 'heartbeat', match.id);
  restored.disconnect();
  await api.advance(40_000);
  await send(a, 'heartbeat', match.id);
  await api.advance(5_001);
  assert.equal((await api.snapshot(host, match)).reason, 'disconnected');
  assert.equal((await api.snapshot(host, match)).result.eloAfter, 1016);
});

test('both absent cancels with no rating and concurrent accepts reserve a single active match', async (context) => {
  const api = await setup(context);
  const [a, b, c] = [await api.account(), await api.account(), await api.account()];
  const requestId = randomUUID();
  const invitation = await api.invite(a, b, requestId);
  assert.equal((await api.invite(a, b, requestId)).id, invitation.id);
  const other = await api.invite(c, b);
  const accepted = await Promise.all([invitation, other].map((entry) =>
    api.accept(b, entry).then(() => 200, (error) => {
      if (error instanceof assert.AssertionError && error.actual === 409) return 409;
      throw error;
    })));
  assert.deepEqual(accepted.sort(), [200, 409]);
  await api.advance(60_001);
  assert.equal((await api.json('/api/matches', { accessToken: b.accessToken })).matches
    .find((entry) => entry.reason === 'ready_expired').result.eloAfter, 1000);
  const round = await start(api, a, b);
  round.a.disconnect();
  round.b.disconnect();
  await delay(50);
  await api.advance(45_001);
  const result = await api.snapshot(a, round.match);
  assert.equal(result.reason, 'no_contest');
  assert.deepEqual(result.result, { outcome: 'cancelled', eloBefore: 1000, eloAfter: 1000 });
});

test('finished player stays eligible after disconnect and equal rounds draw', async (context) => {
  const api = await setup(context);
  const host = await api.account();
  const guest = await api.account();
  const draw = await start(api, host, guest);
  await Promise.all([solve(draw.a, draw), solve(draw.b, draw)]);
  assert.equal((await api.snapshot(host, draw.match)).result.outcome, 'draw');
  const next = await start(api, host, guest);
  await solve(next.a, next);
  next.a.disconnect();
  await api.advance(45_001);
  assert.equal((await api.snapshot(host, next.match)).result.outcome, 'win');
  assert.equal((await api.snapshot(guest, next.match)).result.outcome, 'loss');
});

test('the shared deadline keeps an accepted finish and freezes both results', async (context) => {
  const api = await setup(context);
  const host = await api.account();
  const guest = await api.account();
  const round = await start(api, host, guest);
  await solve(round.a, round);
  round.a.disconnect();
  for (let interval = 0; interval < 29; interval++) {
    await api.advance(40_000);
    await send(round.b, 'heartbeat', round.match.id);
  }
  await api.advance(40_000);
  const result = await api.snapshot(host, round.match);
  assert.equal(result.reason, 'deadline');
  assert.equal(result.result.outcome, 'win');
  assert.equal(result.me.durationSec, 0);
  assert.equal(result.opponent.durationSec, null);
});

test('expired invites, interrupted countdowns and declared forfeits use the right terminal state', async (context) => {
  const api = await setup(context);
  const host = await api.account();
  const guest = await api.account();
  const stale = await api.invite(host, guest);
  await api.advance(120_001);
  await api.accept(guest, stale, 409);
  assert.equal((await api.snapshot(host, stale)).reason, 'invite_expired');
  const invitation = await api.invite(host, guest);
  const declined = await api.json(`/api/matches/${invitation.id}/decline`, { accessToken: guest.accessToken, body: {} });
  assert.equal(declined.reason, 'declined');

  const match = await api.invite(host, guest);
  await api.accept(guest, match);
  const a = await api.connect(host);
  const b = await api.connect(guest);
  await send(a, 'join', match.id);
  await send(b, 'join', match.id);
  await send(a, 'ready', match.id);
  const countdown = await send(b, 'ready', match.id);
  const reset = new Promise((resolve) => {
    const listener = (update) => {
      if (update.id === match.id && update.status === 'waiting' && update.revision > countdown.revision) {
        a.off('match:progress', listener);
        resolve(update);
      }
    };
    a.on('match:progress', listener);
  });
  b.disconnect();
  const waiting = await Promise.race([reset, delay(5_000).then(() => { throw new Error('Countdown did not reset'); })]);
  assert.equal(waiting.opponent.ready, false);
  assert.equal(waiting.startsAt, null);
  assert.equal(waiting.puzzle, null);
  const resumed = await api.connect(guest);
  await send(resumed, 'join', match.id);
  await send(resumed, 'ready', match.id);
  await api.advance(3_000);
  const url = `/api/matches/${match.id}/forfeit`;
  const forfeited = await api.json(url, { accessToken: guest.accessToken, body: {} });
  assert.equal(forfeited.reason, 'forfeit');
  assert.equal(forfeited.result.eloAfter, 984);
  assert.equal((await api.json(url, { accessToken: guest.accessToken, body: {} })).result.eloAfter, 984);
  assert.equal((await api.snapshot(host, match)).result.eloAfter, 1016);
});

test('a revoked or expired access session cannot join or receive match updates', async (context) => {
  const api = await setup(context, { accessTtl: 3 });
  const host = await api.account();
  const guest = await api.account();
  const socket = await api.connect(guest);
  const match = await api.invite(host, guest);
  await api.json('/api/auth/logout', { body: { refreshToken: guest.refreshToken }, expected: 204 });
  // The server disconnects a revoked socket before acknowledging any state.
  const revoked = new Promise((resolve) => socket.once('disconnect', resolve));
  socket.emit('match:join', { matchId: match.id }, (reply) => assert.equal(reply.match, undefined));
  await revoked;
  const expiresAt = JSON.parse(Buffer.from(host.accessToken.split('.')[1], 'base64url')).exp * 1000;
  await delay(Math.max(0, expiresAt - Date.now() + 50));
  for (const user of [guest, host]) {
    const rejected = api.client(user);
    await new Promise((resolve, reject) => {
      rejected.once('connect', () => reject(new Error('Unexpected socket authentication')));
      rejected.once('connect_error', (error) => {
        assert.equal(error.data.status, 401);
        resolve();
      });
      rejected.connect();
    });
  }
});
